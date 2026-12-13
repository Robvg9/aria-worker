BEGIN;
INSERT INTO auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0a10','00000000-0000-0000-0000-000000000000','authenticated','authenticated','sl10r-fixture@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}');
INSERT INTO public.aria_simplelife_grant_v1(grant_id,aria_user_id,subject,scopes,model_id,consent_ref,privacy_policy_verified,active,expires_at,daily_limit) VALUES('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbb0a10','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0a10',repeat('a',64),ARRAY['tasks'],'fixture:free','synthetic-rollback-test',true,true,clock_timestamp()+interval '1 hour',2);
SET LOCAL ROLE service_role;
DO $$ DECLARE g uuid='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbb0a10';r uuid='cccccccc-cccc-4ccc-8ccc-cccccccc0a10';t timestamptz=clock_timestamp()+interval '30 seconds';BEGIN
 IF public.aria_simplelife_claim_v1(g,repeat('b',64),r,'tasks','fixture:free',t) IS NOT NULL OR public.aria_simplelife_claim_v1(g,repeat('a',64),r,'goals','fixture:free',t) IS NOT NULL OR public.aria_simplelife_claim_v1(g,repeat('a',64),r,'tasks','paid',t) IS NOT NULL THEN RAISE EXCEPTION 'unauthorized claim';END IF;
 IF public.aria_simplelife_claim_v1(g,repeat('a',64),r,'tasks','fixture:free',t) IS DISTINCT FROM 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0a10'::uuid THEN RAISE EXCEPTION 'valid claim rejected';END IF;
 IF public.aria_simplelife_claim_v1(g,repeat('a',64),r,'tasks','fixture:free',t) IS NOT NULL THEN RAISE EXCEPTION 'replay accepted';END IF;
 IF NOT public.aria_simplelife_finish_v1(r,true) OR public.aria_simplelife_finish_v1(r,false) THEN RAISE EXCEPTION 'finish not one-use';END IF;
 IF public.aria_simplelife_claim_v1(g,repeat('a',64),'dddddddd-dddd-4ddd-8ddd-dddddddd0a10','tasks','fixture:free',t) IS NULL THEN RAISE EXCEPTION 'second claim failed';END IF;
 IF public.aria_simplelife_claim_v1(g,repeat('a',64),'eeeeeeee-eeee-4eee-8eee-eeeeeeee0a10','tasks','fixture:free',t) IS NOT NULL THEN RAISE EXCEPTION 'budget bypass';END IF;
END $$;
RESET ROLE;
DO $$ BEGIN IF has_function_privilege('authenticated','public.aria_simplelife_claim_v1(uuid,text,uuid,text,text,timestamptz)','execute') OR has_function_privilege('anon','public.aria_simplelife_finish_v1(uuid,boolean)','execute') OR has_table_privilege('authenticated','public.aria_simplelife_grant_v1','SELECT') THEN RAISE EXCEPTION 'public authority';END IF;END $$;
SET LOCAL ROLE service_role;
DO $$ DECLARE g uuid='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbb0a10'; r uuid=gen_random_uuid(); t timestamptz=clock_timestamp()+interval '40 seconds';
BEGIN
 IF has_function_privilege('authenticated','public.aria_simplelife_revoke_v1(uuid,text,uuid,timestamptz)','execute') OR has_function_privilege('anon','public.aria_simplelife_revoke_v1(uuid,text,uuid,timestamptz)','execute') THEN RAISE EXCEPTION 'public revoke'; END IF;
 IF public.aria_simplelife_revoke_v1(g,repeat('b',64),r,t) OR public.aria_simplelife_revoke_v1(g,repeat('a',64),r,clock_timestamp()) THEN RAISE EXCEPTION 'invalid revoke'; END IF;
 IF NOT public.aria_simplelife_revoke_v1(g,repeat('a',64),r,t) OR NOT public.aria_simplelife_revoke_v1(g,repeat('a',64),gen_random_uuid(),t) THEN RAISE EXCEPTION 'retry failed';END IF;
END $$;
RESET ROLE;
UPDATE public.aria_simplelife_grant_v1 SET daily_limit=5 WHERE grant_id='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbb0a10';
DO $$ BEGIN
 IF public.aria_simplelife_finish_v1('dddddddd-dddd-4ddd-8ddd-dddddddd0a10',true)
 OR NOT public.aria_simplelife_finish_v1('dddddddd-dddd-4ddd-8ddd-dddddddd0a10',false)
 THEN RAISE EXCEPTION 'in-flight revocation failed';END IF;
END $$;
SET LOCAL ROLE service_role;
DO $$ BEGIN IF public.aria_simplelife_claim_v1('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbb0a10',repeat('a',64),'eeeeeeee-eeee-4eee-8eee-eeeeeeee0a10','tasks','fixture:free',clock_timestamp()+interval '30 seconds') IS NOT NULL THEN RAISE EXCEPTION 'revocation bypass';END IF;END $$;
RESET ROLE;
SELECT 'SL10R grants rollback PASS' AS status;
ROLLBACK;
