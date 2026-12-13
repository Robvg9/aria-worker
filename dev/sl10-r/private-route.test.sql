BEGIN;
DO $$ BEGIN
 IF public.sl10r_dev_route() IS DISTINCT FROM '[]'::jsonb THEN RAISE EXCEPTION 'candidate exposed';END IF;
 IF public.sl10r_dev_claim_runtime(gen_random_uuid(),'invalid','nvidia/nemotron-3.5-lightning:free','wrong') THEN RAISE EXCEPTION 'previous model accepted';END IF;
 IF (public.sl10r_dev_quota_reserve('invalid','openrouter','acct_openrouter_primary','meta/muse-ember-1.1:free',1,50)->>'allowed')::boolean IS DISTINCT FROM false THEN RAISE EXCEPTION 'unclaimed quota';END IF;
 IF has_function_privilege('authenticated','public.sl10r_dev_route()','EXECUTE') THEN RAISE EXCEPTION 'public route';END IF;
END $$;
SELECT 'SL10R private route disabled PASS' AS status;
ROLLBACK;
