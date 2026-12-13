CREATE OR REPLACE FUNCTION public.aria_simplelife_finish_v1(p_request_id uuid,p_success boolean) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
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
