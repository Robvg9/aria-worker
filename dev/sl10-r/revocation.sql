-- ARIA_DEV only. Existing grants are unchanged. Renewals must use a new grant ID.
ALTER TABLE public.aria_simplelife_grant_v1
 ADD COLUMN revoked_at timestamptz,
 ADD COLUMN revocation_request_id uuid UNIQUE,
 ADD CONSTRAINT sl10r_revoked_inactive CHECK (revoked_at IS NULL OR NOT active);
CREATE FUNCTION public.aria_simplelife_revoke_v1(p_grant_id uuid,p_subject text,p_request_id uuid,p_expires_at timestamptz)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE g public.aria_simplelife_grant_v1%ROWTYPE; t timestamptz;
BEGIN
 SELECT * INTO g FROM public.aria_simplelife_grant_v1 WHERE grant_id=p_grant_id FOR UPDATE;
 t=clock_timestamp();
 IF NOT FOUND OR g.subject IS DISTINCT FROM p_subject OR p_request_id IS NULL OR p_expires_at IS NULL
    OR p_expires_at<=t OR p_expires_at>t+interval '60 seconds' THEN RETURN false; END IF;
 IF g.revoked_at IS NOT NULL THEN RETURN true; END IF;
 UPDATE public.aria_simplelife_grant_v1 SET active=false,revoked_at=t,revocation_request_id=p_request_id WHERE grant_id=g.grant_id;
 RETURN FOUND;
END $$;
REVOKE ALL ON FUNCTION public.aria_simplelife_revoke_v1(uuid,text,uuid,timestamptz) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.aria_simplelife_revoke_v1(uuid,text,uuid,timestamptz) TO service_role;
