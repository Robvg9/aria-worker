BEGIN;
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM aria_internal.model_registry WHERE enabled) OR EXISTS(SELECT 1 FROM aria_internal.account_registry WHERE enabled) OR EXISTS(SELECT 1 FROM aria_internal.provider_registry WHERE enabled) OR EXISTS(SELECT 1 FROM aria_internal.capability_matrix WHERE status='verified') THEN RAISE EXCEPTION 'premature provider activation';END IF;
 IF has_schema_privilege('authenticated','aria_internal','USAGE') OR has_schema_privilege('anon','aria_internal','USAGE') OR has_function_privilege('authenticated','public.read_aria_credential_secret(text)','EXECUTE') OR has_function_privilege('anon','public.read_aria_credential_secret(text)','EXECUTE') OR has_function_privilege('authenticated','aria_internal.quota_reserve_model_request_v1(text,text,text,text,bigint,bigint)','EXECUTE') THEN RAISE EXCEPTION 'authority leak';END IF;
 IF public.read_aria_credential_secret('unrelated') IS NOT NULL THEN RAISE EXCEPTION 'unexpected credential scope';END IF;
END $$;
SET LOCAL ROLE service_role;
DO $$ DECLARE j jsonb; BEGIN
 j=aria_internal.quota_reserve_model_request_v1('sl10r-fixture-denied','openrouter','acct_openrouter_primary','nvidia/nemotron-3.5-lightning:free',NULL,NULL);
 IF coalesce((j->>'allowed')::boolean,false) THEN RAISE EXCEPTION 'missing provider snapshot accepted';END IF;
END $$;
RESET ROLE;
SELECT 'SL10R registry bootstrap PASS' AS status;
ROLLBACK;
