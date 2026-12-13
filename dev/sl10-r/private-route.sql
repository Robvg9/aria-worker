-- ARIA_DEV after canonical-dev-route.sql and consumer-config.sql.
-- Preserve historical evidence. Do not transfer a previous model's certification.
DO $$ BEGIN
 IF NOT EXISTS (SELECT 1 FROM public.sl10r_dev_consumer_config WHERE id AND NOT enabled)
 OR EXISTS(SELECT 1 FROM public.aria_simplelife_grant_v1 WHERE active)
 THEN RAISE EXCEPTION 'stop consumer and revoke active grants first'; END IF;
END $$;
INSERT INTO aria_internal.model_registry(model_id,display_name,provider_id,status,enabled,interface_type) VALUES('meta/muse-ember-1.1:free','Muse Ember 1.1 Free (DEV candidate)','openrouter','unknown',false,'openrouter');
INSERT INTO aria_internal.capability_matrix(model_id,capability_id,status) VALUES('meta/muse-ember-1.1:free','text_generation','unverified');
INSERT INTO aria_internal.quota_registry(quota_id,account_id,provider_id,model_id,status) VALUES('quota_openrouter_meta_muse_ember_11_free','acct_openrouter_primary','openrouter','meta/muse-ember-1.1:free','unknown');
CREATE OR REPLACE FUNCTION public.sl10r_dev_route() RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
 SELECT coalesce(jsonb_agg(jsonb_build_object('provider_id',m.provider_id,'account_id',a.account_id,'model_id',m.model_id,'capability_status',c.status,'score',100)),'[]'::jsonb)
 FROM aria_internal.model_registry m JOIN aria_internal.account_registry a ON a.provider_id=m.provider_id JOIN aria_internal.capability_matrix c ON c.model_id=m.model_id JOIN aria_internal.provider_registry p ON p.provider_id=m.provider_id
 WHERE m.model_id='meta/muse-ember-1.1:free' AND m.provider_id='openrouter' AND a.account_id='acct_openrouter_primary' AND m.enabled AND a.enabled AND p.enabled AND m.status='available' AND a.status='available' AND p.status='available' AND c.capability_id='text_generation' AND c.status='verified'
$$;
CREATE OR REPLACE FUNCTION public.sl10r_dev_claim_runtime(p_request_id uuid,p_execution_id text,p_model_id text,p_token text) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE t timestamptz=clock_timestamp();k text;
BEGIN
 k=public.sl10r_dev_runtime_key();
 IF k IS NULL OR p_token IS NULL OR p_token<>k OR p_model_id<>'meta/muse-ember-1.1:free' OR p_request_id IS NULL OR p_execution_id IS NULL OR split_part(p_execution_id,':',1)<>p_request_id::text OR p_execution_id !~ '^[0-9a-f-]{36}:[0-9a-f-]{36}$' THEN RETURN false;END IF;
 UPDATE public.aria_simplelife_request_v1 r SET runtime_claimed_at=t FROM public.aria_simplelife_grant_v1 g WHERE r.request_id=p_request_id AND r.grant_id=g.grant_id AND r.status='claimed' AND r.runtime_claimed_at IS NULL AND r.claimed_at>t-interval '60 seconds' AND r.model_id=p_model_id AND g.model_id=p_model_id AND g.active AND g.privacy_policy_verified AND g.expires_at>t AND r.scope=ANY(g.scopes);
 RETURN FOUND;
END $$;
-- Narrow public-schema wrappers; no need to expose aria_internal in Data API.
CREATE OR REPLACE FUNCTION public.sl10r_dev_quota_reserve(p_reservation_key text,p_provider_id text,p_account_id text,p_model_id text,p_provider_used bigint,p_provider_limit bigint) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
BEGIN
 IF p_provider_id IS DISTINCT FROM 'openrouter' OR p_account_id IS DISTINCT FROM 'acct_openrouter_primary' OR p_model_id IS DISTINCT FROM 'meta/muse-ember-1.1:free' OR p_reservation_key IS NULL OR p_reservation_key !~ '^[0-9a-f-]{36}:[0-9a-f-]{36}$' OR NOT EXISTS(SELECT 1 FROM public.aria_simplelife_request_v1 r JOIN public.aria_simplelife_grant_v1 g ON g.grant_id=r.grant_id WHERE r.request_id::text=split_part(p_reservation_key,':',1) AND r.status='claimed' AND r.runtime_claimed_at>clock_timestamp()-interval '60 seconds' AND r.model_id=p_model_id AND g.model_id=p_model_id AND g.privacy_policy_verified AND r.scope=ANY(g.scopes) AND g.active AND g.expires_at>clock_timestamp()) THEN RETURN '{"allowed":false,"reason":"dev_scope_denied"}'::jsonb;END IF;
 RETURN aria_internal.quota_reserve_model_request_v1(p_reservation_key,p_provider_id,p_account_id,p_model_id,p_provider_used,p_provider_limit);
END $$;
