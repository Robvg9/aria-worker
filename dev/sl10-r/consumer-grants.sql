-- DEV-only candidate. Do not place in canonical production migrations.
CREATE TABLE public.aria_simplelife_grant_v1(
 grant_id uuid PRIMARY KEY,
 aria_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
 subject text NOT NULL CHECK(subject ~ '^[a-f0-9]{64}$'),
 scopes text[] NOT NULL CHECK(cardinality(scopes)>0 AND scopes <@ ARRAY['none','tasks','goals','areas','projects','habits','agenda']::text[]),
 model_id text NOT NULL CHECK(model_id LIKE '%:free'),
 consent_ref text NOT NULL CHECK(length(btrim(consent_ref)) BETWEEN 1 AND 200),
 privacy_policy_verified boolean NOT NULL DEFAULT false,
 active boolean NOT NULL DEFAULT false,
 expires_at timestamptz NOT NULL,
 daily_limit integer NOT NULL DEFAULT 5 CHECK(daily_limit BETWEEN 1 AND 5),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
ALTER TABLE public.aria_simplelife_grant_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.aria_simplelife_grant_v1 FROM PUBLIC,anon,authenticated,service_role;
CREATE TABLE public.aria_simplelife_request_v1(
 request_id uuid PRIMARY KEY,
 grant_id uuid NOT NULL REFERENCES public.aria_simplelife_grant_v1(grant_id) ON DELETE CASCADE,
 scope text NOT NULL,
 model_id text NOT NULL,
 claimed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 status text NOT NULL DEFAULT 'claimed' CHECK(status IN('claimed','succeeded','failed')),
 finished_at timestamptz
);
CREATE INDEX aria_simplelife_request_grant_day ON public.aria_simplelife_request_v1(grant_id,claimed_at);
ALTER TABLE public.aria_simplelife_request_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.aria_simplelife_request_v1 FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION public.aria_simplelife_claim_v1(p_grant_id uuid,p_subject text,p_request_id uuid,p_scope text,p_model_id text,p_expires_at timestamptz) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE g public.aria_simplelife_grant_v1%ROWTYPE;t timestamptz;used bigint;
BEGIN
 SELECT * INTO g FROM public.aria_simplelife_grant_v1 WHERE grant_id=p_grant_id FOR UPDATE;
 t=clock_timestamp();
 IF NOT FOUND OR NOT g.active OR NOT g.privacy_policy_verified OR g.expires_at<=t OR g.subject IS DISTINCT FROM p_subject OR NOT coalesce(p_scope=ANY(g.scopes),false) OR g.model_id IS DISTINCT FROM p_model_id OR p_expires_at IS NULL OR p_expires_at<=t OR p_expires_at>t+interval '60 seconds' OR p_request_id IS NULL THEN RETURN NULL;END IF;
 SELECT count(*) INTO used FROM public.aria_simplelife_request_v1 WHERE grant_id=g.grant_id AND claimed_at>=date_trunc('day',t AT TIME ZONE 'UTC') AT TIME ZONE 'UTC';
 IF used>=g.daily_limit THEN RETURN NULL;END IF;
 INSERT INTO public.aria_simplelife_request_v1(request_id,grant_id,scope,model_id) VALUES(p_request_id,g.grant_id,p_scope,p_model_id) ON CONFLICT DO NOTHING;
 IF NOT FOUND THEN RETURN NULL;END IF;
 RETURN g.aria_user_id;
END $$;
REVOKE ALL ON FUNCTION public.aria_simplelife_claim_v1(uuid,text,uuid,text,text,timestamptz) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.aria_simplelife_claim_v1(uuid,text,uuid,text,text,timestamptz) TO service_role;
CREATE FUNCTION public.aria_simplelife_finish_v1(p_request_id uuid,p_success boolean) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
BEGIN
 IF p_success IS NULL THEN RETURN false;END IF;
 IF p_success THEN
  PERFORM 1 FROM public.aria_simplelife_request_v1 r
    JOIN public.aria_simplelife_grant_v1 g ON g.grant_id=r.grant_id
    WHERE r.request_id=p_request_id AND r.status='claimed' AND g.active
    AND g.privacy_policy_verified AND g.expires_at>clock_timestamp()
    AND g.model_id=r.model_id AND r.scope=ANY(g.scopes)
    FOR SHARE OF g;
  IF NOT FOUND THEN RETURN false;END IF;
 END IF;
 UPDATE public.aria_simplelife_request_v1 SET status=CASE WHEN p_success THEN 'succeeded' ELSE 'failed' END,finished_at=clock_timestamp() WHERE request_id=p_request_id AND status='claimed';
 RETURN FOUND;
END $$;
REVOKE ALL ON FUNCTION public.aria_simplelife_finish_v1(uuid,boolean) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.aria_simplelife_finish_v1(uuid,boolean) TO service_role;
