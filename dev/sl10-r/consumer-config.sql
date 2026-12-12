-- DEV-only administrative feature gate. No client writes. Replaces the initial
-- bootstrap environment flag for this isolated endpoint. Off by default.
CREATE TABLE public.sl10r_dev_consumer_config(id boolean PRIMARY KEY CHECK(id),enabled boolean NOT NULL DEFAULT false,expires_at timestamptz);
ALTER TABLE public.sl10r_dev_consumer_config ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.sl10r_dev_consumer_config FROM PUBLIC,anon,authenticated,service_role;
INSERT INTO public.sl10r_dev_consumer_config(id) VALUES(true);
CREATE FUNCTION public.sl10r_dev_consumer_active() RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
 SELECT coalesce((SELECT enabled AND expires_at>clock_timestamp() FROM public.sl10r_dev_consumer_config WHERE id),false)
$$;
REVOKE ALL ON FUNCTION public.sl10r_dev_consumer_active() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.sl10r_dev_consumer_active() TO service_role;
-- Capture the data-only correction applied after the first canonical live probe.
UPDATE aria_internal.quota_registry q SET status='available',source_type='execution',evidence_ref='ARIA_DEV sl10_provider_probe 2026-12-12T04:01:46Z',updated_at=clock_timestamp() WHERE q.quota_id='quota_openrouter_nvidia_nemotron_35_lightning_free' AND q.status='unknown' AND EXISTS(SELECT 1 FROM public.sl10_provider_probe p WHERE p.id AND p.result->>'ok'='true' AND p.result->>'model'=q.model_id AND p.result->>'cost_verified'='true' AND p.result->>'answer_verified'='true');
