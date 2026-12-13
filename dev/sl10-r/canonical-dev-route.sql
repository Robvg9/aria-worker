-- ARIA DEV only; verified provider evidence, no production secrets or data.
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.sl10_provider_probe WHERE id AND result->>'ok'='true' AND result->>'model'='nvidia/nemotron-3.5-lightning:free' AND result->>'cost_verified'='true' AND result->>'answer_verified'='true') THEN RAISE EXCEPTION 'provider evidence missing';END IF;
END $$;
UPDATE aria_internal.provider_registry SET enabled=true,status='available',integration_status='connected' WHERE provider_id='openrouter';
UPDATE aria_internal.account_registry SET enabled=true,status='available',secret_present=true WHERE account_id='acct_openrouter_primary';
UPDATE aria_internal.model_registry SET enabled=true,status='available',integration_status='connected',pricing='{"prompt":"0","completion":"0"}'::jsonb WHERE model_id='nvidia/nemotron-3.5-lightning:free';
UPDATE aria_internal.capability_matrix SET status='verified',evidence_type='execution',evidence_ref='ARIA_DEV sl10_provider_probe 2026-12-12T04:01:46Z',verified_at='2026-12-12T04:01:46Z' WHERE model_id='nvidia/nemotron-3.5-lightning:free' AND capability_id='text_generation';
ALTER TABLE public.aria_simplelife_request_v1 ADD COLUMN runtime_claimed_at timestamptz;
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM vault.secrets WHERE name='aria_sl10r_dev_runtime_internal_v1') THEN RAISE EXCEPTION 'existing credential'; END IF;
 PERFORM vault.create_secret(encode(extensions.gen_random_bytes(32),'hex'),'aria_sl10r_dev_runtime_internal_v1','Isolated SimpleLife DEV conversational runtime only');
END $$;
CREATE FUNCTION public.sl10r_dev_runtime_key() RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
 SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name='aria_sl10r_dev_runtime_internal_v1' LIMIT 1
$$;
CREATE FUNCTION public.sl10r_dev_route() RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
 SELECT coalesce(jsonb_agg(jsonb_build_object('provider_id',m.provider_id,'account_id',a.account_id,'model_id',m.model_id,'capability_status',c.status,'score',100)),'[]'::jsonb)
 FROM aria_internal.model_registry m JOIN aria_internal.account_registry a ON a.provider_id=m.provider_id JOIN aria_internal.capability_matrix c ON c.model_id=m.model_id JOIN aria_internal.provider_registry p ON p.provider_id=m.provider_id
 WHERE m.model_id='nvidia/nemotron-3.5-lightning:free' AND m.provider_id='openrouter' AND a.account_id='acct_openrouter_primary' AND m.enabled AND a.enabled AND p.enabled AND m.status='available' AND a.status='available' AND p.status='available' AND c.capability_id='text_generation' AND c.status='verified'
$$;
CREATE FUNCTION public.sl10r_dev_claim_runtime(p_request_id uuid,p_execution_id text,p_model_id text,p_token text) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE t timestamptz=clock_timestamp();k text;
BEGIN
 k=public.sl10r_dev_runtime_key();
 IF k IS NULL OR p_token IS NULL OR p_token<>k OR p_model_id<>'nvidia/nemotron-3.5-lightning:free' OR p_request_id IS NULL OR p_execution_id IS NULL OR split_part(p_execution_id,':',1)<>p_request_id::text OR p_execution_id !~ '^[0-9a-f-]{36}:[0-9a-f-]{36}$' THEN RETURN false;END IF;
 UPDATE public.aria_simplelife_request_v1 r SET runtime_claimed_at=t FROM public.aria_simplelife_grant_v1 g WHERE r.request_id=p_request_id AND r.grant_id=g.grant_id AND r.status='claimed' AND r.runtime_claimed_at IS NULL AND r.claimed_at>t-interval '60 seconds' AND r.model_id=p_model_id AND g.model_id=p_model_id AND g.active AND g.privacy_policy_verified AND g.expires_at>t AND r.scope=ANY(g.scopes);
 RETURN FOUND;
END $$;
-- Narrow public-schema wrappers; no need to expose aria_internal in Data API.
CREATE FUNCTION public.sl10r_dev_quota_reserve(p_reservation_key text,p_provider_id text,p_account_id text,p_model_id text,p_provider_used bigint,p_provider_limit bigint) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
BEGIN
 IF p_provider_id IS DISTINCT FROM 'openrouter' OR p_account_id IS DISTINCT FROM 'acct_openrouter_primary' OR p_model_id IS DISTINCT FROM 'nvidia/nemotron-3.5-lightning:free' OR p_reservation_key IS NULL OR p_reservation_key !~ '^[0-9a-f-]{36}:[0-9a-f-]{36}$' OR NOT EXISTS(SELECT 1 FROM public.aria_simplelife_request_v1 r JOIN public.aria_simplelife_grant_v1 g ON g.grant_id=r.grant_id WHERE r.request_id::text=split_part(p_reservation_key,':',1) AND r.status='claimed' AND r.runtime_claimed_at>clock_timestamp()-interval '60 seconds' AND g.active AND g.expires_at>clock_timestamp()) THEN RETURN '{"allowed":false,"reason":"dev_scope_denied"}'::jsonb;END IF;
 RETURN aria_internal.quota_reserve_model_request_v1(p_reservation_key,p_provider_id,p_account_id,p_model_id,p_provider_used,p_provider_limit);
END $$;
CREATE FUNCTION public.sl10r_dev_quota_settle(p_reservation_key text,p_outcome text,p_provider_status integer,p_prompt_tokens bigint,p_completion_tokens bigint,p_total_tokens bigint,p_provider_response_id text) RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $$
 SELECT aria_internal.quota_settle_model_request_v1(p_reservation_key,p_outcome,p_provider_status,p_prompt_tokens,p_completion_tokens,p_total_tokens,p_provider_response_id)
$$;
REVOKE ALL ON FUNCTION public.sl10r_dev_runtime_key() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.sl10r_dev_runtime_key() TO service_role;
REVOKE ALL ON FUNCTION public.sl10r_dev_route() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.sl10r_dev_route() TO service_role;
REVOKE ALL ON FUNCTION public.sl10r_dev_claim_runtime(uuid,text,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.sl10r_dev_claim_runtime(uuid,text,text,text) TO service_role;
REVOKE ALL ON FUNCTION public.sl10r_dev_quota_reserve(text,text,text,text,bigint,bigint) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.sl10r_dev_quota_reserve(text,text,text,text,bigint,bigint) TO service_role;
REVOKE ALL ON FUNCTION public.sl10r_dev_quota_settle(text,text,integer,bigint,bigint,bigint,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.sl10r_dev_quota_settle(text,text,integer,bigint,bigint,bigint,text) TO service_role;
