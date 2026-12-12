-- SL10-R: ARIA DEV bootstrap only. No production data or credentials copied.
-- Five registry table definitions from canonical catalog metadata; quota
-- functions from 20261102000000 without historical PROD mission backfill.
CREATE SCHEMA aria_internal;
REVOKE ALL ON SCHEMA aria_internal FROM PUBLIC,anon,authenticated;
GRANT USAGE ON SCHEMA aria_internal TO service_role;
CREATE TABLE aria_internal.provider_registry (
provider_id text NOT NULL,
display_name text NOT NULL,
status text NOT NULL,
enabled boolean DEFAULT true NOT NULL,
priority integer DEFAULT 100 NOT NULL,
integration_status text DEFAULT 'not_connected'::text NOT NULL,
interface_types jsonb DEFAULT '[]'::jsonb NOT NULL,
interfaces jsonb DEFAULT '[]'::jsonb NOT NULL,
authentication_types jsonb DEFAULT '[]'::jsonb NOT NULL,
metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
notes text,
created_at timestamp with time zone DEFAULT now() NOT NULL,
updated_at timestamp with time zone DEFAULT now() NOT NULL,
CONSTRAINT provider_registry_integration_status_check CHECK ((integration_status = ANY (ARRAY['connected'::text, 'not_connected'::text, 'partial'::text, 'unknown'::text]))),
CONSTRAINT provider_registry_pkey PRIMARY KEY (provider_id),
CONSTRAINT provider_registry_status_check CHECK ((status = ANY (ARRAY['available'::text, 'unavailable'::text, 'degraded'::text, 'disabled'::text, 'unknown'::text])))
);
ALTER TABLE aria_internal.provider_registry ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON aria_internal.provider_registry FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON aria_internal.provider_registry TO service_role;
CREATE TABLE aria_internal.account_registry (
account_id text NOT NULL,
provider_id text NOT NULL,
display_name text NOT NULL,
status text NOT NULL,
enabled boolean DEFAULT true NOT NULL,
credential_type text DEFAULT 'unknown'::text NOT NULL,
interface_type text DEFAULT 'unknown'::text NOT NULL,
account_kind text DEFAULT 'unknown'::text NOT NULL,
scope jsonb DEFAULT '[]'::jsonb NOT NULL,
models jsonb DEFAULT '[]'::jsonb NOT NULL,
capabilities jsonb DEFAULT '[]'::jsonb NOT NULL,
priority integer DEFAULT 100 NOT NULL,
quota jsonb,
rate_limit jsonb,
credential_ref text,
secret_present boolean DEFAULT true NOT NULL,
metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
notes text,
created_at timestamp with time zone DEFAULT now() NOT NULL,
updated_at timestamp with time zone DEFAULT now() NOT NULL,
CONSTRAINT account_registry_account_kind_check CHECK ((account_kind = ANY (ARRAY['model'::text, 'tool'::text, 'infra'::text, 'unknown'::text]))),
CONSTRAINT account_registry_pkey PRIMARY KEY (account_id),
CONSTRAINT account_registry_provider_id_fkey FOREIGN KEY (provider_id) REFERENCES aria_internal.provider_registry(provider_id),
CONSTRAINT account_registry_status_check CHECK ((status = ANY (ARRAY['available'::text, 'unavailable'::text, 'degraded'::text, 'disabled'::text, 'unknown'::text])))
);
ALTER TABLE aria_internal.account_registry ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON aria_internal.account_registry FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON aria_internal.account_registry TO service_role;
CREATE TABLE aria_internal.model_registry (
model_id text NOT NULL,
display_name text NOT NULL,
provider_id text NOT NULL,
upstream_provider_id text,
status text NOT NULL,
enabled boolean DEFAULT true NOT NULL,
integration_status text DEFAULT 'not_connected'::text NOT NULL,
interface_type text DEFAULT 'unknown'::text NOT NULL,
model_family text,
context_window bigint,
output_limit bigint,
capabilities jsonb DEFAULT '[]'::jsonb NOT NULL,
pricing jsonb DEFAULT '{}'::jsonb NOT NULL,
n8n_evidence jsonb DEFAULT '{}'::jsonb NOT NULL,
metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
notes text,
created_at timestamp with time zone DEFAULT now() NOT NULL,
updated_at timestamp with time zone DEFAULT now() NOT NULL,
CONSTRAINT model_registry_integration_status_check CHECK ((integration_status = ANY (ARRAY['connected'::text, 'not_connected'::text, 'partial'::text, 'unknown'::text]))),
CONSTRAINT model_registry_interface_type_check CHECK ((interface_type = ANY (ARRAY['api'::text, 'mcp'::text, 'http'::text, 'openrouter'::text, 'unknown'::text]))),
CONSTRAINT model_registry_pkey PRIMARY KEY (model_id),
CONSTRAINT model_registry_provider_id_fkey FOREIGN KEY (provider_id) REFERENCES aria_internal.provider_registry(provider_id),
CONSTRAINT model_registry_status_check CHECK ((status = ANY (ARRAY['available'::text, 'unavailable'::text, 'degraded'::text, 'disabled'::text, 'unknown'::text])))
);
ALTER TABLE aria_internal.model_registry ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON aria_internal.model_registry FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON aria_internal.model_registry TO service_role;
CREATE TABLE aria_internal.capability_matrix (
model_id text NOT NULL,
capability_id text NOT NULL,
status text NOT NULL,
evidence_type text DEFAULT 'unknown'::text NOT NULL,
evidence_ref text,
verified_at timestamp with time zone,
notes text,
metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
updated_at timestamp with time zone DEFAULT now() NOT NULL,
CONSTRAINT capability_matrix_evidence_type_check CHECK ((evidence_type = ANY (ARRAY['workflow'::text, 'provider'::text, 'documentation'::text, 'execution'::text, 'unknown'::text]))),
CONSTRAINT capability_matrix_model_id_fkey FOREIGN KEY (model_id) REFERENCES aria_internal.model_registry(model_id),
CONSTRAINT capability_matrix_pkey PRIMARY KEY (model_id, capability_id),
CONSTRAINT capability_matrix_status_check CHECK ((status = ANY (ARRAY['verified'::text, 'unverified'::text, 'unknown'::text, 'unsupported'::text])))
);
ALTER TABLE aria_internal.capability_matrix ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON aria_internal.capability_matrix FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON aria_internal.capability_matrix TO service_role;
CREATE TABLE aria_internal.quota_registry (
quota_id text NOT NULL,
account_id text NOT NULL,
provider_id text NOT NULL,
model_id text,
status text DEFAULT 'unknown'::text NOT NULL,
limits_requests bigint,
limits_tokens_input bigint,
limits_tokens_output bigint,
limits_tokens_total bigint,
limits_period text,
usage_requests bigint,
usage_tokens_input bigint,
usage_tokens_output bigint,
usage_tokens_total bigint,
usage_period_start timestamp with time zone,
usage_period_end timestamp with time zone,
rate_limit_requests bigint,
rate_limit_tokens bigint,
rate_limit_window text,
source_type text DEFAULT 'unknown'::text NOT NULL,
evidence_ref text,
metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
notes text,
updated_at timestamp with time zone DEFAULT now() NOT NULL,
CONSTRAINT quota_registry_account_id_fkey FOREIGN KEY (account_id) REFERENCES aria_internal.account_registry(account_id),
CONSTRAINT quota_registry_model_id_fkey FOREIGN KEY (model_id) REFERENCES aria_internal.model_registry(model_id),
CONSTRAINT quota_registry_pkey PRIMARY KEY (quota_id),
CONSTRAINT quota_registry_provider_id_fkey FOREIGN KEY (provider_id) REFERENCES aria_internal.provider_registry(provider_id),
CONSTRAINT quota_registry_source_type_check CHECK ((source_type = ANY (ARRAY['provider'::text, 'account'::text, 'execution'::text, 'configuration'::text, 'documentation'::text, 'unknown'::text]))),
CONSTRAINT quota_registry_status_check CHECK ((status = ANY (ARRAY['available'::text, 'exhausted'::text, 'degraded'::text, 'unknown'::text, 'disabled'::text])))
);
ALTER TABLE aria_internal.quota_registry ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON aria_internal.quota_registry FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON aria_internal.quota_registry TO service_role;
INSERT INTO aria_internal.provider_registry(provider_id,display_name,status,enabled) VALUES('openrouter','OpenRouter DEV','unknown',false);
INSERT INTO aria_internal.account_registry(account_id,provider_id,display_name,status,enabled,credential_ref,secret_present) VALUES('acct_openrouter_primary','openrouter','Dedicated DEV free route','unknown',false,'aria_openrouter_primary',false);
INSERT INTO aria_internal.model_registry(model_id,display_name,provider_id,status,enabled,interface_type) VALUES('nvidia/nemotron-3.5-lightning:free','Nemotron Lightning Free (DEV candidate)','openrouter','unknown',false,'openrouter');
INSERT INTO aria_internal.capability_matrix(model_id,capability_id,status) VALUES('nvidia/nemotron-3.5-lightning:free','text_generation','unverified');
INSERT INTO aria_internal.quota_registry(quota_id,account_id,provider_id,model_id,status) VALUES('quota_openrouter_nvidia_nemotron_35_lightning_free','acct_openrouter_primary','openrouter','nvidia/nemotron-3.5-lightning:free','unknown');
CREATE TABLE IF NOT EXISTS aria_internal.quota_request_reservations_v1 (
  reservation_key text PRIMARY KEY CHECK (length(reservation_key) BETWEEN 1 AND 240),
  provider_id text NOT NULL REFERENCES aria_internal.provider_registry(provider_id),
  account_id text NOT NULL REFERENCES aria_internal.account_registry(account_id),
  model_id text NOT NULL REFERENCES aria_internal.model_registry(model_id),
  model_quota_id text NOT NULL REFERENCES aria_internal.quota_registry(quota_id),
  account_quota_id text REFERENCES aria_internal.quota_registry(quota_id),
  model_period_start timestamptz,
  account_period_start timestamptz,
  status text NOT NULL DEFAULT 'reserved'
    CHECK (status IN ('reserved', 'succeeded', 'failed', 'unknown')),
  provider_status integer,
  prompt_tokens bigint CHECK (prompt_tokens IS NULL OR prompt_tokens >= 0),
  completion_tokens bigint CHECK (completion_tokens IS NULL OR completion_tokens >= 0),
  total_tokens bigint CHECK (total_tokens IS NULL OR total_tokens >= 0),
  provider_response_id text,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  reserved_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  settled_at timestamptz
);

CREATE INDEX IF NOT EXISTS idx_quota_request_reservations_account_period
  ON aria_internal.quota_request_reservations_v1 (account_id, account_period_start DESC);

ALTER TABLE aria_internal.quota_request_reservations_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE aria_internal.quota_request_reservations_v1 FROM PUBLIC, anon, authenticated, service_role;

-- OpenRouter's free-model daily limit belongs to the API key/account, not to a
-- single model row. Keep it separate from per-model telemetry and seed it as
-- UNKNOWN until execution runtime refreshes it from GET /api/v1/key.
UPDATE aria_internal.quota_registry
SET
  status = CASE WHEN status = 'disabled' THEN status ELSE 'unknown' END,
  limits_requests = 50,
  limits_period = 'day',
  usage_requests = COALESCE(usage_requests, 0),
  usage_period_start = NULL,
  usage_period_end = NULL,
  source_type = 'execution',
  evidence_ref = 'https://openrouter.ai/docs/api/api-reference/api-keys/get-current-api-key',
  metadata = metadata || jsonb_build_object(
    'quota_scope', 'account_free_model_daily',
    'provider_usage_authority', 'GET /api/v1/key data.free_model_daily_requests',
    'atomic_reservations', true,
    'catalog_confirmed_at', '2026-11-02'
  ),
  notes = COALESCE(notes, '') || ' | Account-level free-model daily quota is refreshed from the provider before every inference; local reservations are atomic.'
WHERE provider_id = 'openrouter'
  AND account_id = 'acct_openrouter_primary'
  AND model_id IS NULL;

INSERT INTO aria_internal.quota_registry (
  quota_id, account_id, provider_id, model_id, status,
  limits_requests, limits_period, usage_requests,
  source_type, evidence_ref, metadata, notes
)
SELECT
  'quota_openrouter_account_free_daily',
  'acct_openrouter_primary',
  'openrouter',
  NULL,
  'unknown',
  50,
  'day',
  NULL,
  'execution',
  'https://openrouter.ai/docs/api/api-reference/api-keys/get-current-api-key',
  jsonb_build_object(
    'quota_scope', 'account_free_model_daily',
    'provider_usage_authority', 'GET /api/v1/key data.free_model_daily_requests',
    'period_timezone', 'UTC',
    'atomic_reservations', true,
    'catalog_confirmed_at', '2026-11-02'
  ),
  'Account-wide daily free-model request cap. Usage is unknown until the live API key snapshot is read; never infer zero from missing provider data.'
WHERE NOT EXISTS (
  SELECT 1
  FROM aria_internal.quota_registry q
  WHERE q.provider_id = 'openrouter'
    AND q.account_id = 'acct_openrouter_primary'
    AND q.model_id IS NULL
);

-- Preserve the model row for route eligibility and model/token telemetry. Its
-- old per-model 50/day cap is no longer authoritative: OpenRouter reports the
-- enforced free-model daily counter at API-key scope.
UPDATE aria_internal.quota_registry
SET
  limits_requests = NULL,
  limits_period = NULL,
  usage_period_start = NULL,
  usage_period_end = NULL,
  metadata = metadata || jsonb_build_object(
    'request_quota_scope', 'account_free_model_daily',
    'request_quota_authority', 'quota_openrouter_account_free_daily'
  ),
  notes = COALESCE(notes, '') || ' | Per-model request limit disabled; account-wide OpenRouter daily free-model quota is authoritative.'
WHERE quota_id = 'quota_openrouter_nvidia_nemotron_35_lightning_free';

CREATE OR REPLACE FUNCTION aria_internal.quota_reserve_model_request_v1(
  p_reservation_key text,
  p_provider_id text,
  p_account_id text,
  p_model_id text,
  p_provider_used bigint DEFAULT NULL,
  p_provider_limit bigint DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_now timestamptz := clock_timestamp();
  v_day_start timestamptz := date_trunc('day', timezone('UTC', clock_timestamp())) AT TIME ZONE 'UTC';
  v_day_end timestamptz := (date_trunc('day', timezone('UTC', clock_timestamp())) + interval '1 day') AT TIME ZONE 'UTC';
  v_model_quota_id text;
  v_account_quota_id text;
  v_model_count integer;
  v_account_count integer := 0;
  v_model_row aria_internal.quota_registry%ROWTYPE;
  v_account_row aria_internal.quota_registry%ROWTYPE;
  v_model_usage bigint;
  v_account_usage bigint;
  v_model_period_start timestamptz;
  v_account_period_start timestamptz;
  v_inserted integer;
BEGIN
  IF p_reservation_key IS NULL OR length(p_reservation_key) NOT BETWEEN 1 AND 240
     OR p_provider_id IS NULL OR p_account_id IS NULL OR p_model_id IS NULL THEN
    RETURN jsonb_build_object('allowed', false, 'reason', 'invalid_reservation_identity');
  END IF;

  SELECT count(*), min(q.quota_id)
  INTO v_model_count, v_model_quota_id
  FROM aria_internal.quota_registry q
  WHERE q.provider_id = p_provider_id
    AND q.account_id = p_account_id
    AND q.model_id = p_model_id;

  IF v_model_count <> 1 THEN
    RETURN jsonb_build_object('allowed', false, 'reason', 'model_quota_missing_or_ambiguous');
  END IF;

  IF p_provider_id = 'openrouter' AND p_account_id = 'acct_openrouter_primary'
     AND right(p_model_id, 5) = ':free' THEN
    SELECT count(*), min(q.quota_id)
    INTO v_account_count, v_account_quota_id
    FROM aria_internal.quota_registry q
    WHERE q.provider_id = p_provider_id
      AND q.account_id = p_account_id
      AND q.model_id IS NULL;

    IF v_account_count <> 1 THEN
      RETURN jsonb_build_object('allowed', false, 'reason', 'account_free_daily_quota_missing_or_ambiguous');
    END IF;

    IF p_provider_used IS NULL OR p_provider_limit IS NULL
       OR p_provider_used < 0 OR p_provider_limit <= 0
       OR p_provider_used > p_provider_limit THEN
      RETURN jsonb_build_object('allowed', false, 'reason', 'provider_free_daily_quota_unverified');
    END IF;
  END IF;

  -- All reservations for one account/model lock both rows in stable order.
  -- Concurrent workers therefore cannot reserve the same remaining request.
  PERFORM q.quota_id
  FROM aria_internal.quota_registry q
  WHERE q.quota_id = v_model_quota_id
     OR q.quota_id = v_account_quota_id
  ORDER BY q.quota_id
  FOR UPDATE;

  SELECT * INTO v_model_row
  FROM aria_internal.quota_registry
  WHERE quota_id = v_model_quota_id;

  IF v_model_row.status <> 'available' THEN
    RETURN jsonb_build_object('allowed', false, 'reason', 'model_quota_not_available');
  END IF;

  IF v_account_quota_id IS NOT NULL THEN
    SELECT * INTO v_account_row
    FROM aria_internal.quota_registry
    WHERE quota_id = v_account_quota_id;

    IF v_account_row.status = 'disabled' THEN
      RETURN jsonb_build_object('allowed', false, 'reason', 'account_free_daily_quota_disabled');
    END IF;

    IF v_account_row.usage_period_start IS DISTINCT FROM v_day_start THEN
      v_account_usage := p_provider_used;
    ELSE
      v_account_usage := GREATEST(COALESCE(v_account_row.usage_requests, p_provider_used), p_provider_used);
    END IF;

    UPDATE aria_internal.quota_registry
    SET
      limits_requests = p_provider_limit,
      limits_period = 'day',
      usage_requests = v_account_usage,
      usage_period_start = v_day_start,
      usage_period_end = v_day_end,
      status = CASE WHEN v_account_usage >= p_provider_limit THEN 'exhausted' ELSE 'available' END,
      metadata = metadata || jsonb_build_object(
        'provider_usage_synced_at', v_now,
        'provider_usage_source', 'GET /api/v1/key data.free_model_daily_requests',
        'provider_daily_used', p_provider_used,
        'provider_daily_limit', p_provider_limit
      ),
      updated_at = v_now
    WHERE quota_id = v_account_quota_id;

    IF v_account_usage >= p_provider_limit THEN
      RETURN jsonb_build_object(
        'allowed', false,
        'reason', 'account_free_daily_quota_exhausted',
        'used', v_account_usage,
        'limit', p_provider_limit
      );
    END IF;

    v_account_period_start := v_day_start;
  END IF;

  IF v_model_row.limits_requests IS NOT NULL AND v_account_quota_id IS NULL THEN
    IF v_model_row.limits_period = 'day'
       AND v_model_row.usage_period_end IS NOT NULL
       AND v_model_row.usage_period_end <= v_now THEN
      v_model_usage := 0;
      v_model_period_start := v_day_start;
    ELSE
      v_model_usage := v_model_row.usage_requests;
      v_model_period_start := v_model_row.usage_period_start;
      IF v_model_usage IS NULL THEN
        RETURN jsonb_build_object('allowed', false, 'reason', 'model_quota_usage_unknown');
      END IF;
    END IF;

    IF v_model_usage >= v_model_row.limits_requests THEN
      RETURN jsonb_build_object(
        'allowed', false,
        'reason', 'model_quota_exhausted',
        'used', v_model_usage,
        'limit', v_model_row.limits_requests
      );
    END IF;
  ELSE
    v_model_usage := COALESCE(v_model_row.usage_requests, 0);
    IF v_model_row.limits_period = 'day' THEN
      IF v_model_row.usage_period_end IS NULL OR v_model_row.usage_period_end <= v_now THEN
        v_model_usage := 0;
      END IF;
      v_model_period_start := v_day_start;
    ELSE
      v_model_period_start := v_model_row.usage_period_start;
    END IF;
  END IF;

  INSERT INTO aria_internal.quota_request_reservations_v1 (
    reservation_key, provider_id, account_id, model_id,
    model_quota_id, account_quota_id,
    model_period_start, account_period_start,
    status, metadata
  )
  VALUES (
    p_reservation_key, p_provider_id, p_account_id, p_model_id,
    v_model_quota_id, v_account_quota_id,
    v_model_period_start, v_account_period_start,
    'reserved',
    jsonb_build_object('reservation_version', 'aria-quota-reservation-v1')
  )
  ON CONFLICT (reservation_key) DO NOTHING;

  GET DIAGNOSTICS v_inserted = ROW_COUNT;
  IF v_inserted = 0 THEN
    RETURN jsonb_build_object('allowed', false, 'reason', 'duplicate_reservation_key');
  END IF;

  UPDATE aria_internal.quota_registry
  SET
    usage_requests = v_model_usage + 1,
    usage_period_start = CASE WHEN limits_period = 'day' THEN v_day_start ELSE usage_period_start END,
    usage_period_end = CASE WHEN limits_period = 'day' THEN v_day_end ELSE usage_period_end END,
    updated_at = v_now
  WHERE quota_id = v_model_quota_id;

  IF v_account_quota_id IS NOT NULL THEN
    UPDATE aria_internal.quota_registry
    SET
      usage_requests = v_account_usage + 1,
      status = CASE WHEN v_account_usage + 1 >= p_provider_limit THEN 'exhausted' ELSE 'available' END,
      updated_at = v_now
    WHERE quota_id = v_account_quota_id;
  END IF;

  RETURN jsonb_build_object(
    'allowed', true,
    'reservation_key', p_reservation_key,
    'provider_id', p_provider_id,
    'account_id', p_account_id,
    'model_id', p_model_id,
    'account_daily_used_after_reserve', CASE WHEN v_account_quota_id IS NULL THEN NULL ELSE v_account_usage + 1 END,
    'account_daily_limit', p_provider_limit
  );
END;
$function$;

CREATE OR REPLACE FUNCTION aria_internal.quota_settle_model_request_v1(
  p_reservation_key text,
  p_outcome text,
  p_provider_status integer DEFAULT NULL,
  p_prompt_tokens bigint DEFAULT NULL,
  p_completion_tokens bigint DEFAULT NULL,
  p_total_tokens bigint DEFAULT NULL,
  p_provider_response_id text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_reservation aria_internal.quota_request_reservations_v1%ROWTYPE;
  v_rows integer;
  v_total bigint;
BEGIN
  IF p_reservation_key IS NULL OR length(p_reservation_key) NOT BETWEEN 1 AND 240
     OR p_outcome NOT IN ('succeeded', 'failed', 'unknown')
     OR p_prompt_tokens < 0 OR p_completion_tokens < 0 OR p_total_tokens < 0 THEN
    RETURN jsonb_build_object('settled', false, 'reason', 'invalid_settlement');
  END IF;

  v_total := p_total_tokens;
  IF v_total IS NULL AND p_prompt_tokens IS NOT NULL AND p_completion_tokens IS NOT NULL THEN
    v_total := p_prompt_tokens + p_completion_tokens;
  END IF;

  UPDATE aria_internal.quota_request_reservations_v1
  SET
    status = p_outcome,
    provider_status = p_provider_status,
    prompt_tokens = p_prompt_tokens,
    completion_tokens = p_completion_tokens,
    total_tokens = v_total,
    provider_response_id = NULLIF(left(COALESCE(p_provider_response_id, ''), 240), ''),
    settled_at = clock_timestamp()
  WHERE reservation_key = p_reservation_key
    AND status = 'reserved'
  RETURNING * INTO v_reservation;

  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows = 0 THEN
    SELECT * INTO v_reservation
    FROM aria_internal.quota_request_reservations_v1
    WHERE reservation_key = p_reservation_key;

    RETURN jsonb_build_object(
      'settled', false,
      'already_settled', FOUND,
      'reason', CASE WHEN FOUND THEN 'reservation_already_settled' ELSE 'reservation_not_found' END
    );
  END IF;

  UPDATE aria_internal.quota_registry
  SET
    usage_tokens_input = CASE WHEN p_prompt_tokens IS NULL THEN usage_tokens_input ELSE COALESCE(usage_tokens_input, 0) + p_prompt_tokens END,
    usage_tokens_output = CASE WHEN p_completion_tokens IS NULL THEN usage_tokens_output ELSE COALESCE(usage_tokens_output, 0) + p_completion_tokens END,
    usage_tokens_total = CASE WHEN v_total IS NULL THEN usage_tokens_total ELSE COALESCE(usage_tokens_total, 0) + v_total END,
    updated_at = clock_timestamp()
  WHERE quota_id = v_reservation.model_quota_id
    AND usage_period_start IS NOT DISTINCT FROM v_reservation.model_period_start;

  IF v_reservation.account_quota_id IS NOT NULL THEN
    UPDATE aria_internal.quota_registry
    SET
      usage_tokens_input = CASE WHEN p_prompt_tokens IS NULL THEN usage_tokens_input ELSE COALESCE(usage_tokens_input, 0) + p_prompt_tokens END,
      usage_tokens_output = CASE WHEN p_completion_tokens IS NULL THEN usage_tokens_output ELSE COALESCE(usage_tokens_output, 0) + p_completion_tokens END,
      usage_tokens_total = CASE WHEN v_total IS NULL THEN usage_tokens_total ELSE COALESCE(usage_tokens_total, 0) + v_total END,
      updated_at = clock_timestamp()
    WHERE quota_id = v_reservation.account_quota_id
      AND usage_period_start IS NOT DISTINCT FROM v_reservation.account_period_start;
  END IF;

  RETURN jsonb_build_object(
    'settled', true,
    'reservation_key', p_reservation_key,
    'status', p_outcome,
    'provider_status', p_provider_status
  );
END;
$function$;

REVOKE ALL ON FUNCTION aria_internal.quota_reserve_model_request_v1(text, text, text, text, bigint, bigint) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION aria_internal.quota_settle_model_request_v1(text, text, integer, bigint, bigint, bigint, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION aria_internal.quota_reserve_model_request_v1(text, text, text, text, bigint, bigint) TO service_role;
GRANT EXECUTE ON FUNCTION aria_internal.quota_settle_model_request_v1(text, text, integer, bigint, bigint, bigint, text) TO service_role;

-- Backfill the single confirmed live inference from Gate 3. This is idempotent
-- evidence reconciliation, not an estimate: the mission result itself records
-- Nemotron Free, provider response ID and token usage. Provider API usage is
-- still refreshed before every future free-model request.

-- The runtime may retrieve only the dedicated DEV credential; never expose
-- decrypted secrets or allow other vault names through this RPC.
CREATE FUNCTION public.read_aria_credential_secret(p_name text) RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
 SELECT CASE WHEN p_name='aria_openrouter_primary' THEN (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name='aria_openrouter_primary' LIMIT 1) ELSE NULL END
$$;
REVOKE ALL ON FUNCTION public.read_aria_credential_secret(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.read_aria_credential_secret(text) TO service_role;
