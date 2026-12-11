-- ARIA_DEV only. Scoped SimpleLife QA count inference; no production mission authority.
create table public.sl10_dev_device_credential (
  id uuid primary key default gen_random_uuid(),
  token_hash text not null unique check (token_hash ~ '^[0-9a-f]{64}$'),
  model_sha256 text not null check (model_sha256 ~ '^[0-9a-f]{64}$'),
  enabled boolean not null default false,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  check (expires_at > created_at and expires_at <= created_at + interval '30 days')
);

create table public.sl10_dev_count_job (
  id uuid primary key default gen_random_uuid(),
  ticket_hash text not null unique check (ticket_hash ~ '^[0-9a-f]{64}$'),
  scope text not null check (scope in ('tasks','goals','areas','projects','habits')),
  source_count integer not null check (source_count between 0 and 100),
  status text not null default 'queued' check (status in ('queued','claimed','completed','failed','canceled')),
  answer text check (answer is null or length(answer) <= 16),
  accepted boolean,
  error_code text check (error_code is null or error_code in ('invalid_answer','model_unavailable','transport_error','expired')),
  device_id uuid references public.sl10_dev_device_credential(id),
  model_sha256 text check (model_sha256 is null or model_sha256 ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '5 minutes'),
  claimed_at timestamptz,
  finished_at timestamptz,
  check (expires_at > created_at and expires_at <= created_at + interval '5 minutes 5 seconds'),
  constraint sl10_count_job_state check (
    (status='queued' and device_id is null and claimed_at is null and finished_at is null and answer is null and accepted is null and error_code is null and model_sha256 is null)
    or (status='claimed' and device_id is not null and claimed_at is not null and finished_at is null and answer is null and accepted is null and error_code is null and model_sha256 is null)
    or (status='completed' and device_id is not null and claimed_at is not null and finished_at is not null and answer is not null and accepted=true and error_code is null and model_sha256 is not null)
    or (status='failed' and device_id is not null and claimed_at is not null and finished_at is not null and accepted=false and error_code is not null)
    or (status='canceled' and finished_at is not null and accepted=false)
  )
);

create index sl10_dev_count_job_queue_idx on public.sl10_dev_count_job(created_at) where status='queued';
alter table public.sl10_dev_device_credential enable row level security;
alter table public.sl10_dev_count_job enable row level security;
revoke all on public.sl10_dev_device_credential from public, anon, authenticated;
revoke all on public.sl10_dev_count_job from public, anon, authenticated;
grant select, insert, update on public.sl10_dev_device_credential to service_role;
grant select, insert, update on public.sl10_dev_count_job to service_role;
comment on table public.sl10_dev_count_job is 'ARIA_DEV SimpleLife QA count-only model queue; no text, user ID, tools, or missions';

