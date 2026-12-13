BEGIN;
DO $$ BEGIN
 IF jsonb_array_length(public.sl10r_dev_route())<>1 THEN RAISE EXCEPTION 'route missing';END IF;
 IF length(public.sl10r_dev_runtime_key())<>64 THEN RAISE EXCEPTION 'key missing';END IF;
 IF has_function_privilege('authenticated','public.sl10r_dev_runtime_key()','EXECUTE') OR has_function_privilege('anon','public.sl10r_dev_claim_runtime(uuid,text,text,text)','EXECUTE') OR has_function_privilege('authenticated','public.sl10r_dev_quota_reserve(text,text,text,text,bigint,bigint)','EXECUTE') THEN RAISE EXCEPTION 'public authority';END IF;
 IF public.sl10r_dev_claim_runtime('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa:bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','nvidia/nemotron-3.5-lightning:free','wrong') THEN RAISE EXCEPTION 'invalid claim';END IF;
 IF (public.sl10r_dev_quota_reserve('invalid','openrouter','acct_openrouter_primary','nvidia/nemotron-3.5-lightning:free',1,50)->>'allowed')::boolean THEN RAISE EXCEPTION 'unclaimed quota';END IF;
END $$;
SELECT 'SL10R canonical route bridge PASS' AS status;
ROLLBACK;
