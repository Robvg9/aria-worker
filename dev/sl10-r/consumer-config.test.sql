BEGIN;
DO $$ BEGIN IF public.sl10r_dev_consumer_active() OR has_function_privilege('authenticated','public.sl10r_dev_consumer_active()','execute') OR has_table_privilege('service_role','public.sl10r_dev_consumer_config','update') THEN RAISE EXCEPTION 'default or authority invalid';END IF;END $$;
UPDATE public.sl10r_dev_consumer_config SET enabled=true,expires_at=clock_timestamp()+interval '5 minutes' WHERE id;
DO $$ BEGIN IF NOT public.sl10r_dev_consumer_active() THEN RAISE EXCEPTION 'activation missing';END IF;END $$;
UPDATE public.sl10r_dev_consumer_config SET expires_at=clock_timestamp()-interval '1 second' WHERE id;
DO $$ BEGIN IF public.sl10r_dev_consumer_active() THEN RAISE EXCEPTION 'expiry ignored';END IF;END $$;
SELECT 'SL10R ARIA gate PASS' AS status;
ROLLBACK;
