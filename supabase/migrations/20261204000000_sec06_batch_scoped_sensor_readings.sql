-- ============================================================================
-- SEC-06 / Batch-Scoped Sensor Ingestion
-- ============================================================================
-- PURPOSE: Add tables for trusted device ingestion with device-to-batch
-- authorization, durable nonce dedup, and batch-scoped sensor readings.
-- This preserves public.sensor_readings as a legacy read-only archive.
--
-- STATUS: Written, not applied. Requires explicit hosted-database approval
--         before execution. No deployment follows from creating this file.
--
-- RETENTION: ingest_nonces rows are written once per accepted request and are
--         never deleted by this migration. An operator must schedule a cleanup
--         (for example, delete rows older than the reviewed replay window) or
--         the table will grow without bound.
-- ============================================================================

-- STEP 0 — Fail closed if SHARE-01 baseline is absent.
do $guard$
begin
  if to_regclass('public.incubation_ownership') is null
     or to_regprocedure('public.incubation_is_owner(bigint)') is null
     or to_regprocedure('public.incubation_is_active_monitor(bigint)') is null then
    raise exception
      'SEC-06 requires SHARE-01 baseline (incubation_ownership, incubation_is_owner, incubation_is_active_monitor).';
  end if;
end
$guard$;

-- ---------------------------------------------------------------------------
-- 1. Registered devices — hardware identity for ingestion authentication
--    NOTE: hardware_key_hash is reserved for a future per-device credential
--    (C-03 §4). The current Edge Function authenticates with one global
--    HARDWARE_INGEST_KEY and does not read this column. It is deliberately
--    excluded from client grants below.
-- ---------------------------------------------------------------------------
create table if not exists public.trusted_devices (
  id uuid primary key default gen_random_uuid(),
  device_id text not null unique
    check (char_length(device_id) between 1 and 128),
  hardware_key_hash text not null,
  enabled boolean not null default true,
  firmware_version text
    check (firmware_version is null or char_length(firmware_version) <= 64),
  created_at timestamptz not null default now(),
  disabled_at timestamptz,
  disabled_by uuid references auth.users(id)
);

create index if not exists trusted_devices_enabled_idx on public.trusted_devices (enabled) where enabled;

-- ---------------------------------------------------------------------------
-- 2. Device-to-batch authorization link — explicit "this device may report
--    for this batch" record, with authority and revocation history
-- ---------------------------------------------------------------------------
create table if not exists public.device_batch_links (
  id uuid primary key default gen_random_uuid(),
  device_id uuid not null references public.trusted_devices(id),
  session_id bigint not null references public.incubator_sessions(id),
  authorized_at timestamptz not null default now(),
  authorized_by uuid not null references auth.users(id),
  revoked_at timestamptz,
  revoked_by uuid references auth.users(id)
);

-- One active (non-revoked) link per device/batch. PostgreSQL does not accept a
-- partial predicate on a table UNIQUE constraint, so this is a partial unique
-- index. Re-linking after revocation remains possible (the old row keeps its
-- revoked_at value and is excluded from the index).
create unique index if not exists device_batch_links_active_uniq
  on public.device_batch_links (device_id, session_id)
  where revoked_at is null;

create index if not exists device_batch_links_session_idx on public.device_batch_links (session_id);
create index if not exists device_batch_links_device_idx on public.device_batch_links (device_id);

-- ---------------------------------------------------------------------------
-- 3. Batch-scoped sensor readings — new ingestion target for trusted devices
--    Replaces legacy public.sensor_readings for new device uploads.
--    Legacy table remains intact as read-only archive.
-- ---------------------------------------------------------------------------
create table if not exists public.incubation_sensor_readings (
  id bigserial primary key,
  session_id bigint not null references public.incubator_sessions(id),
  device_id uuid not null references public.trusted_devices(id),
  sample_id text not null
    check (char_length(sample_id) between 1 and 128),
  temperature_c numeric,
  humidity_percent numeric,
  temperature_status text not null default 'unavailable'
    check (temperature_status in ('valid', 'fault', 'unavailable')),
  humidity_status text not null default 'unavailable'
    check (humidity_status in ('valid', 'fault', 'unavailable')),
  measured_at timestamptz,
  clock_status text not null default 'unknown'
    check (clock_status in ('synced', 'unsynced', 'unknown')),
  firmware_version text
    check (firmware_version is null or char_length(firmware_version) <= 64),
  received_at timestamptz not null default now(),
  unique (device_id, sample_id),
  constraint incubation_sensor_readings_temperature_chk check (
    (
      temperature_status = 'valid'
      and temperature_c is not null
      and temperature_c::text not in ('NaN', 'Infinity', '-Infinity')
    )
    or (temperature_status <> 'valid' and temperature_c is null)
  ),
  constraint incubation_sensor_readings_humidity_chk check (
    (
      humidity_status = 'valid'
      and humidity_percent is not null
      and humidity_percent::text not in ('NaN', 'Infinity', '-Infinity')
      and humidity_percent between 0 and 100
    )
    or (humidity_status <> 'valid' and humidity_percent is null)
  )
);

create index if not exists incubation_sensor_readings_session_idx
  on public.incubation_sensor_readings (session_id, received_at desc);
create index if not exists incubation_sensor_readings_device_idx
  on public.incubation_sensor_readings (device_id, received_at desc);
create index if not exists incubation_sensor_readings_sample_idx
  on public.incubation_sensor_readings (device_id, sample_id);

-- ---------------------------------------------------------------------------
-- 4. Durable nonce dedup — replaces Edge Function in-memory cache
--    Enables exactly-once delivery across restarts and instances.
-- ---------------------------------------------------------------------------
create table if not exists public.ingest_nonces (
  device_id uuid not null references public.trusted_devices(id),
  nonce text not null
    check (char_length(nonce) between 8 and 64),
  consumed_at timestamptz not null default now(),
  primary key (device_id, nonce)
);

create index if not exists ingest_nonces_consumed_at_idx on public.ingest_nonces (consumed_at);

-- ---------------------------------------------------------------------------
-- 5. Row Level Security — owner/monitor batch-scoped read access only
-- ---------------------------------------------------------------------------
alter table public.trusted_devices enable row level security;
alter table public.device_batch_links enable row level security;
alter table public.incubation_sensor_readings enable row level security;
alter table public.ingest_nonces enable row level security;

-- Policy names are stable; drop-if-exists keeps the migration re-runnable
-- without PostgreSQL's unsupported "CREATE POLICY IF NOT EXISTS" syntax.
drop policy if exists "trusted_devices_select_owner_or_monitor" on public.trusted_devices;
create policy "trusted_devices_select_owner_or_monitor"
  on public.trusted_devices
  for select
  to authenticated
  using (
    exists (
      select 1 from public.device_batch_links l
      where l.device_id = trusted_devices.id
        and l.revoked_at is null
        and (
          public.incubation_is_owner(l.session_id)
          or public.incubation_is_active_monitor(l.session_id)
        )
    )
  );

drop policy if exists "device_batch_links_select_owner_or_monitor" on public.device_batch_links;
create policy "device_batch_links_select_owner_or_monitor"
  on public.device_batch_links
  for select
  to authenticated
  using (
    public.incubation_is_owner(session_id)
    or public.incubation_is_active_monitor(session_id)
  );

drop policy if exists "incubation_sensor_readings_select_owner_or_monitor" on public.incubation_sensor_readings;
create policy "incubation_sensor_readings_select_owner_or_monitor"
  on public.incubation_sensor_readings
  for select
  to authenticated
  using (
    public.incubation_is_owner(session_id)
    or public.incubation_is_active_monitor(session_id)
  );

drop policy if exists "ingest_nonces_select_none" on public.ingest_nonces;
create policy "ingest_nonces_select_none"
  on public.ingest_nonces
  for select
  to authenticated
  using (false);

-- ---------------------------------------------------------------------------
-- 6. Grants — clients get SELECT only; all writes go through service_role
-- ---------------------------------------------------------------------------
-- Revoke PUBLIC as well as the named client roles. Table REVOKE is not a
-- universal reset, so the sequence is handled explicitly too.
revoke all on public.trusted_devices,
             public.device_batch_links,
             public.incubation_sensor_readings,
             public.ingest_nonces
  from public;
revoke all on public.trusted_devices,
             public.device_batch_links,
             public.incubation_sensor_readings,
             public.ingest_nonces
  from anon, authenticated;
revoke all on sequence public.incubation_sensor_readings_id_seq
  from public, anon, authenticated;

-- Column-level grants only. Table-level SELECT would also expose
-- trusted_devices.hardware_key_hash (a backend-only credential verifier) and
-- the admin uuid columns on device_batch_links to every authenticated client.
-- Do not add hardware_key_hash to any client grant.
grant select (id, device_id, enabled, firmware_version, created_at, disabled_at)
  on public.trusted_devices to authenticated;
grant select (id, device_id, session_id, authorized_at, revoked_at)
  on public.device_batch_links to authenticated;
grant select on public.incubation_sensor_readings to authenticated;

grant all on public.trusted_devices to service_role;
grant all on public.device_batch_links to service_role;
grant all on public.incubation_sensor_readings to service_role;
grant all on public.ingest_nonces to service_role;
grant usage, select on sequence public.incubation_sensor_readings_id_seq to service_role;

-- ============================================================================
-- ROLLBACK (emergency manual only)
-- Once readings exist, use a reviewed data-preserving recovery plan. Do not
-- drop these tables as a routine rollback. Legacy public.sensor_readings is
-- unaffected.
-- ============================================================================
