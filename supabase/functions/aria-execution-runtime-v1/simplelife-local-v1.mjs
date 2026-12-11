// ARIA_DEV-only count inference transport. Ordinary mission execution stays paused.
const DEV_URL = 'https://kooelfiycieuarlgjonz.supabase.co';
const MODEL_SHA = 'd2387ca2dbfee2ffabce7120d3770dadca0b293052bc2f0e138fdc940d9bc7b5';
const scopes = new Set(['tasks', 'goals', 'areas', 'projects', 'habits']);
const errors = new Set(['model_unavailable', 'transport_error']);
const response = (body, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { 'content-type': 'application/json', 'cache-control': 'no-store' },
});
const hex64 = value => typeof value === 'string' && /^[0-9a-f]{64}$/.test(value);
const uuid = value => typeof value === 'string' && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(value);
const exact = (value, keys) => value && typeof value === 'object' && !Array.isArray(value) &&
  Object.keys(value).length === keys.length && keys.every(key => Object.hasOwn(value, key));

function equalSecret(a, b) {
  const left = new TextEncoder().encode(a);
  const right = new TextEncoder().encode(b);
  if (left.length !== right.length) return false;
  let difference = 0;
  for (let i = 0; i < left.length; i++) difference |= left[i] ^ right[i];
  return difference === 0;
}

async function digest(text) {
  const bytes = new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text)));
  return Array.from(bytes, byte => byte.toString(16).padStart(2, '0')).join('');
}

async function bodyOf(request) {
  if (!request.headers.get('content-type')?.startsWith('application/json') || !request.body) return null;
  const reader = request.body.getReader();
  let size = 0;
  const chunks = [];
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      size += value.byteLength;
      if (size > 768) { await reader.cancel(); return null; }
      chunks.push(value);
    }
  } finally { reader.releaseLock(); }
  const bytes = new Uint8Array(size);
  let offset = 0;
  for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.byteLength; }
  try {
    const value = JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(bytes));
    return value && typeof value === 'object' && !Array.isArray(value) ? value : null;
  } catch { return null; }
}

export function createSimpleLifeLocalHandler({ db, projectUrl, serviceKey }) {
  return async request => {
    const operation = request.headers.get('x-sl10-local-operation');
    if (!operation) return null;
    if (projectUrl !== DEV_URL || !serviceKey) return response({ error: 'dev_environment_required' }, 503);
    if (request.method !== 'POST') return response({ error: 'method_not_allowed' }, 405);
    const internal = ['create', 'status', 'cancel'].includes(operation);
    let device = null;
    if (internal) {
      const bearer = request.headers.get('authorization') ?? '';
      if (!equalSecret(bearer, `Bearer ${serviceKey}`)) return response({ error: 'unauthorized' }, 401);
    } else if (['device_claim', 'device_complete', 'device_fail'].includes(operation)) {
      const token = request.headers.get('x-sl10-device-token');
      if (!hex64(token)) return response({ error: 'unauthorized' }, 401);
      const hash = await digest(token);
      const { data, error } = await db.from('sl10_dev_device_credential')
        .select('id,model_sha256').eq('token_hash', hash).eq('enabled', true)
        .gt('expires_at', new Date().toISOString()).maybeSingle();
      if (error) return response({ error: 'storage_unavailable' }, 503);
      if (!data) return response({ error: 'unauthorized' }, 401);
      device = data;
    } else return response({ error: 'invalid_operation' }, 400);

    const body = await bodyOf(request);
    if (!body) return response({ error: 'invalid_body' }, 400);
    const now = new Date().toISOString();

    if (operation === 'create') {
      if (!exact(body, ['ticket_hash', 'scope', 'count', 'truncated', 'authorization', 'policy', 'route']) ||
          !hex64(body.ticket_hash) || !scopes.has(body.scope) || !Number.isInteger(body.count) ||
          body.count < 0 || body.count > 100 || body.truncated !== false ||
          !exact(body.authorization, ['status', 'risk_class', 'evidence_ref']) ||
          body.authorization.status !== 'approved' || body.authorization.risk_class !== 'READ' ||
          body.authorization.evidence_ref !== 'simplelife-dev-context-ticket-v1' ||
          !exact(body.policy, ['read_only', 'tool_use', 'simplelife_dev_count_only']) ||
          body.policy.read_only !== true || body.policy.tool_use !== false ||
          body.policy.simplelife_dev_count_only !== true ||
          !exact(body.route, ['provider_id', 'model_id', 'capability']) ||
          body.route.provider_id !== 'robvg_local_dev' || body.route.model_id !== 'qwen3-1.7b-q4_k_m' ||
          body.route.capability !== 'text_generation') return response({ error: 'scope_denied' }, 403);
      const { data, error } = await db.from('sl10_dev_count_job')
        .insert({ ticket_hash: body.ticket_hash, scope: body.scope, source_count: body.count })
        .select('id,status,expires_at').single();
      if (error?.code === '23505') return response({ error: 'ticket_already_used' }, 409);
      if (error || !data) return response({ error: 'storage_unavailable' }, 503);
      return response({ environment: 'ARIA_DEV', route: 'simplelife_dev_count_only', ...data }, 202);
    }

    if (operation === 'status' || operation === 'cancel') {
      if (!exact(body, ['ticket_hash', 'job_id']) || !hex64(body.ticket_hash) || !uuid(body.job_id))
        return response({ error: 'invalid_body' }, 400);
      if (operation === 'cancel') {
        const { error } = await db.from('sl10_dev_count_job')
          .update({ status: 'canceled', accepted: false, finished_at: now })
          .eq('id', body.job_id).eq('ticket_hash', body.ticket_hash)
          .in('status', ['queued', 'claimed']);
        if (error) return response({ error: 'storage_unavailable' }, 503);
      }
      const { data, error } = await db.from('sl10_dev_count_job')
        .select('id,status,source_count,answer,accepted,error_code,expires_at')
        .eq('id', body.job_id).eq('ticket_hash', body.ticket_hash).maybeSingle();
      if (error) return response({ error: 'storage_unavailable' }, 503);
      if (!data) return response({ error: 'capability_unavailable' }, 403);
      if (new Date(data.expires_at) <= new Date())
        return response({ error: 'capability_unavailable' }, 403);
      return response({ status: data.status, count: data.source_count,
        answer: data.status === 'completed' && data.accepted ? data.answer : null,
        accepted: data.accepted, error_code: data.error_code });
    }

    if (operation === 'device_claim') {
      if (!exact(body, [])) return response({ error: 'invalid_body' }, 400);
      const { data: pending, error } = await db.from('sl10_dev_count_job')
        .select('id,scope,source_count').eq('status', 'queued').gt('expires_at', now)
        .order('created_at').limit(1).maybeSingle();
      if (error) return response({ error: 'storage_unavailable' }, 503);
      if (!pending) return response({ job: null });
      const { data: claimed, error: claimError } = await db.from('sl10_dev_count_job')
        .update({ status: 'claimed', device_id: device.id, claimed_at: now })
        .eq('id', pending.id).eq('status', 'queued').gt('expires_at', now)
        .select('id,scope,source_count').maybeSingle();
      if (claimError) return response({ error: 'storage_unavailable' }, 503);
      return response({ job: claimed ?? null });
    }

    if (operation === 'device_complete') {
      if (!exact(body, ['job_id', 'answer', 'model_sha256']) || !uuid(body.job_id) ||
          typeof body.answer !== 'string' || body.answer.length > 16 ||
          body.model_sha256 !== MODEL_SHA || device.model_sha256 !== MODEL_SHA)
        return response({ error: 'invalid_result' }, 400);
      const { data: job, error } = await db.from('sl10_dev_count_job')
        .select('id,source_count').eq('id', body.job_id).eq('status', 'claimed')
        .eq('device_id', device.id).gt('expires_at', now).maybeSingle();
      if (error) return response({ error: 'storage_unavailable' }, 503);
      if (!job) return response({ error: 'job_unavailable' }, 403);
      const accepted = /^(?:0|[1-9][0-9]?|100)$/.test(body.answer) && Number(body.answer) === job.source_count;
      const { data, error: updateError } = await db.from('sl10_dev_count_job')
        .update({ status: accepted ? 'completed' : 'failed', answer: body.answer,
          accepted, error_code: accepted ? null : 'invalid_answer',
          model_sha256: MODEL_SHA, finished_at: now })
        .eq('id', job.id).eq('status', 'claimed').eq('device_id', device.id).gt('expires_at', now)
        .select('status,accepted').maybeSingle();
      if (updateError) return response({ error: 'storage_unavailable' }, 503);
      if (!data) return response({ error: 'job_unavailable' }, 403);
      return response(data);
    }

    if (operation === 'device_fail') {
      if (!exact(body, ['job_id', 'error_code']) || !uuid(body.job_id) || !errors.has(body.error_code))
        return response({ error: 'invalid_body' }, 400);
      const { data, error } = await db.from('sl10_dev_count_job')
        .update({ status: 'failed', accepted: false, error_code: body.error_code, finished_at: now })
        .eq('id', body.job_id).eq('status', 'claimed').eq('device_id', device.id)
        .select('status').maybeSingle();
      if (error) return response({ error: 'storage_unavailable' }, 503);
      if (!data) return response({ error: 'job_unavailable' }, 403);
      return response(data);
    }
    return response({ error: 'invalid_operation' }, 400);
  };
}

