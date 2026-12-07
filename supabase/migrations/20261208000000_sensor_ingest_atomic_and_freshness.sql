-- ============================================================================
-- SEC-06 follow-up — atomic per-device ingestion + server freshness
-- ============================================================================
-- STATUS: local candidate only. NOT APPLIED to MAIN or TEST and NOT deployed.
--         Requires explicit hosted-database approval before execution.
--
-- Scope:
--   1. `latest_reading(p_session_id)` — security-invoker read RPC that keeps
--      the existing account/batch RLS scope and adds server-owned freshness.
--   2. `ingest_sensor_reading(...)` — security-definer write RPC that performs
--      per-device bearer-token verification, device/batch authorization, nonce
--      replay protection and reading insertion in one transaction.
--
-- Credential format:
--   `trusted_devices.hardware_key_hash` stores the lowercase hex SHA-256 of the
--   per-device bearer token. The Edge Function hashes the presented
--   X-Device-Token and passes that hash to the RPC. No raw token is stored.
--   The SQL equality check is not a constant-time comparison; the accepted
--   design is a high-entropy bearer token over TLS plus nonce replay defense.
--
-- Freshness policy (requested 2-minute policy; do not change without the
-- owner's decision):
--   2 minutes, applied to measured_at with server time. Freshness here is
--   time-only: callers must also inspect temperature_status/humidity_status,
--   so a current timestamp is not presented as a valid sensor value by itself.
--   - measured_at null              -> unknown / no_measured_at
--   - clock_status <> 'synced'      -> unknown / clock_unsynced
--   - measured_at > now() + 2 min   -> unknown / future_measured_at
--   - measured_at < now() - 2 min   -> stale   / older_than_threshold
--   - otherwise                     -> fresh   / null
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 0. Fail closed unless the reviewed batch-scoped prerequisites are present.
--    This migration does not re-apply Stage C or SEC-06; it only refuses to
--    install an RPC whose authorization assumptions are missing.
-- ---------------------------------------------------------------------------
do $guard$
begin
  if to_regclass('public.incubation_sensor_readings') is null
     or to_regclass('public.device_batch_links') is null
     or to_regclass('public.ingest_nonces') is null
     or to_regclass('public.trusted_devices') is null
     or to_regclass('public.incubator_sessions') is null then
    raise exception 'sensor ingest requires the SEC-06 tables and incubator_sessions';
  end if;

  if to_regprocedure('public.incubation_is_owner(bigint)') is null
     or to_regprocedure('public.incubation_is_active_monitor(bigint)') is null then
    raise exception 'latest_reading requires the owner/monitor helper functions (Stage C/SHARE-01)';
  end if;

  -- If the old permissive MAIN policy is still present, the read RPC would not
  -- be batch-scoped. Refuse rather than silently widening access.
  if exists (
    select 1
      from pg_policies
     where schemaname = 'public'
       and tablename = 'incubation_sensor_readings'
       and policyname = 'incubation_sensor_readings_select_authenticated'
  ) then
    raise exception 'permissive incubation_sensor_readings policy still present; reconcile Stage C first';
  end if;

  if not exists (
    select 1
      from pg_index i
     where i.indrelid = 'public.incubation_sensor_readings'::regclass
       and i.indisunique
       and pg_get_indexdef(i.indexrelid) ilike '%(device_id, sample_id)%'
  ) then
    raise exception 'incubation_sensor_readings lacks UNIQUE(device_id, sample_id)';
  end if;

  if not exists (
    select 1
      from pg_constraint
     where conrelid = 'public.ingest_nonces'::regclass
       and contype = 'p'
  ) then
    raise exception 'ingest_nonces lacks its (device_id, nonce) primary key';
  end if;

  if exists (
    select 1
      from public.device_batch_links
     where revoked_at is null
     group by device_id
    having count(*) > 1
  ) then
    raise exception 'a device has more than one active batch link; resolve before applying';
  end if;
end
$guard$;

-- One device may report for at most one active batch. On MAIN this index is
-- already part of Stage C, so this is a no-op there.
create unique index if not exists device_batch_links_one_active_per_device
  on public.device_batch_links (device_id)
  where revoked_at is null;

-- ---------------------------------------------------------------------------
-- 1. Read RPC: latest batch-scoped reading plus server freshness
-- ---------------------------------------------------------------------------
-- security invoker is deliberate: the caller's existing SELECT grant and RLS
-- on incubation_sensor_readings remain the authorization boundary. This
-- function does not broaden access.
create or replace function public.latest_reading(p_session_id bigint)
returns table (
  id bigint,
  session_id bigint,
  temperature_c numeric,
  humidity_percent numeric,
  temperature_status text,
  humidity_status text,
  measured_at timestamptz,
  clock_status text,
  received_at timestamptz,
  firmware_version text,
  freshness_state text,
  freshness_reason text,
  freshness_checked_at timestamptz
)
language sql
stable
security invoker
set search_path = public, pg_temp
as $$
  select
    r.id,
    r.session_id,
    r.temperature_c,
    r.humidity_percent,
    r.temperature_status,
    r.humidity_status,
    r.measured_at,
    r.clock_status,
    r.received_at,
    r.firmware_version,
    case
      when r.measured_at is null then 'unknown'
      when r.clock_status <> 'synced' then 'unknown'
      when r.measured_at > now() + interval '2 minutes' then 'unknown'
      when r.measured_at < now() - interval '2 minutes' then 'stale'
      else 'fresh'
    end as freshness_state,
    case
      when r.measured_at is null then 'no_measured_at'
      when r.clock_status <> 'synced' then 'clock_unsynced'
      when r.measured_at > now() + interval '2 minutes' then 'future_measured_at'
      when r.measured_at < now() - interval '2 minutes' then 'older_than_threshold'
      else null
    end as freshness_reason,
    now() as freshness_checked_at
  from public.incubation_sensor_readings r
  where r.session_id = p_session_id
  order by r.measured_at desc nulls last, r.received_at desc, r.id desc
  limit 1;
$$;

comment on function public.latest_reading(bigint) is
  'Latest batch-scoped reading with server-owned 2-minute freshness. Security invoker: existing RLS still applies.';

revoke all on function public.latest_reading(bigint)
  from public, anon;
grant execute on function public.latest_reading(bigint)
  to authenticated, service_role;

-- Back the latest_reading ordering so live polling stays a single-row lookup
-- as a batch accumulates readings.
create index if not exists incubation_sensor_readings_session_measured_idx
  on public.incubation_sensor_readings
  (session_id, measured_at desc nulls last, received_at desc, id desc);

-- ---------------------------------------------------------------------------
-- 2. Atomic write RPC: auth + batch link + nonce + reading
-- ---------------------------------------------------------------------------
-- security definer is required because client roles cannot write the SEC-06
-- tables. Execute is revoked from public/anon/authenticated and granted only
-- to service_role, which the Edge Function uses server-side.
create or replace function public.ingest_sensor_reading(
  p_device_id text,
  p_token_hash text,
  p_batch_id text,
  p_sample_id text,
  p_temperature_c numeric,
  p_humidity_percent numeric,
  p_temperature_status text,
  p_humidity_status text,
  p_measured_at timestamptz,
  p_clock_status text,
  p_firmware_version text,
  p_nonce text
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_device_uuid uuid;
  v_batch_id bigint;
  v_reading_id bigint;
  v_existing public.incubation_sensor_readings%rowtype;
begin
  if p_device_id is null
     or p_device_id !~ '^[A-Za-z0-9_-]{1,128}$' then
    raise exception using errcode = '22023', message = 'INVALID_REQUEST';
  end if;
  if p_sample_id is null
     or p_sample_id !~ '^[A-Za-z0-9_-]{1,128}$' then
    raise exception using errcode = '22023', message = 'INVALID_REQUEST';
  end if;
  if p_token_hash is null or p_token_hash !~ '^[0-9a-f]{64}$' then
    raise exception using errcode = '22023', message = 'INVALID_REQUEST';
  end if;
  if p_nonce is null or p_nonce !~ '^[0-9a-fA-F]{8,64}$' then
    raise exception using errcode = '22023', message = 'INVALID_REQUEST';
  end if;
  if p_batch_id is null
     or p_batch_id !~ '^[1-9][0-9]{0,18}$'
     or p_batch_id::numeric > 9223372036854775807 then
    raise exception using errcode = '22023', message = 'INVALID_REQUEST';
  end if;
  if p_temperature_status is null
     or p_temperature_status not in ('valid', 'fault', 'unavailable') then
    raise exception using errcode = '22023', message = 'INVALID_REQUEST';
  end if;
  if p_humidity_status is null
     or p_humidity_status not in ('valid', 'fault', 'unavailable') then
    raise exception using errcode = '22023', message = 'INVALID_REQUEST';
  end if;
  if p_clock_status is null
     or p_clock_status not in ('synced', 'unsynced', 'unknown') then
    raise exception using errcode = '22023', message = 'INVALID_REQUEST';
  end if;
  if p_firmware_version is not null
     and length(p_firmware_version) > 64 then
    raise exception using errcode = '22023', message = 'INVALID_REQUEST';
  end if;
  v_batch_id := p_batch_id::bigint;

  -- Device identity and bearer-token verifier in one lookup. The hash column
  -- holds SHA-256 hex; the Edge Function already lowercases its digest. The
  -- row lock makes a concurrent disable/credential change wait for this
  -- transaction instead of committing between authorization and insert.
  select d.id
    into v_device_uuid
    from public.trusted_devices d
   where d.device_id = p_device_id
     and d.enabled = true
     and lower(d.hardware_key_hash) = lower(p_token_hash)
   for share;

  if v_device_uuid is null then
    raise exception using errcode = '28000',
      message = 'AUTHENTICATION_REQUIRED';
  end if;

  -- The device must have an active link to this exact batch. Lock the link so
  -- revocation serializes with ingestion.
  perform 1
    from public.device_batch_links l
   where l.device_id = v_device_uuid
     and l.session_id = v_batch_id
     and l.revoked_at is null
   for share;
  if not found then
    raise exception using errcode = '42501', message = 'FORBIDDEN';
  end if;

  -- A link alone is not enough: a completed/archived batch must not keep
  -- accepting live readings. Lock the session so completion serializes with
  -- ingestion.
  perform 1
    from public.incubator_sessions s
   where s.id = v_batch_id
     and s.status = 'Active'
   for share;
  if not found then
    raise exception using errcode = 'P0001', message = 'SESSION_NOT_ACTIVE';
  end if;

  -- Durable nonce reservation. A replay rolls back the whole function.
  begin
    insert into public.ingest_nonces (device_id, nonce)
    values (v_device_uuid, p_nonce);
  exception
    when unique_violation then
      raise exception using errcode = 'P0001',
        message = 'REPLAY_DETECTED';
  end;

  -- Insert the reading. A same-device/same-sample retry is idempotent when the
  -- canonical content matches; changed content is a conflict.
  begin
    insert into public.incubation_sensor_readings (
      session_id,
      device_id,
      sample_id,
      temperature_c,
      humidity_percent,
      temperature_status,
      humidity_status,
      measured_at,
      clock_status,
      firmware_version
    ) values (
      v_batch_id,
      v_device_uuid,
      p_sample_id,
      p_temperature_c,
      p_humidity_percent,
      p_temperature_status,
      p_humidity_status,
      p_measured_at,
      p_clock_status,
      p_firmware_version
    )
    returning id into v_reading_id;
  exception
    when unique_violation then
      select *
        into v_existing
        from public.incubation_sensor_readings
       where device_id = v_device_uuid
         and sample_id = p_sample_id;

      if not found then
        raise;
      end if;

      if v_existing.session_id = v_batch_id
         and v_existing.temperature_c is not distinct from p_temperature_c
         and v_existing.humidity_percent is not distinct from p_humidity_percent
         and v_existing.temperature_status = p_temperature_status
         and v_existing.humidity_status = p_humidity_status
         and v_existing.measured_at is not distinct from p_measured_at
         and v_existing.clock_status = p_clock_status
         and v_existing.firmware_version is not distinct from p_firmware_version
      then
        return jsonb_build_object(
          'accepted', true,
          'already_stored', true,
          'sample_id', p_sample_id,
          'reading_id', v_existing.id
        );
      end if;

      raise exception using errcode = 'P0001', message = 'CONFLICT';
  end;

  return jsonb_build_object(
    'accepted', true,
    'already_stored', false,
    'sample_id', p_sample_id,
    'reading_id', v_reading_id
  );
end;
$$;

comment on function public.ingest_sensor_reading(
  text, text, text, text, numeric, numeric, text, text, timestamptz, text, text, text
) is
  'Atomic per-device sensor ingestion: token hash, device enablement, batch link, nonce and reading insert in one transaction. service_role only.';

revoke all on function public.ingest_sensor_reading(
  text, text, text, text, numeric, numeric, text, text, timestamptz, text, text, text
) from public, anon, authenticated;
grant execute on function public.ingest_sensor_reading(
  text, text, text, text, numeric, numeric, text, text, timestamptz, text, text, text
) to service_role;

-- In-transaction ACL postflight: a failed revoke/grant rolls the whole
-- migration back instead of leaving a security-definer function callable by a
-- client role.
do $post$
begin
  if has_function_privilege(
       'anon',
       'public.ingest_sensor_reading(text,text,text,text,numeric,numeric,text,text,timestamptz,text,text,text)',
       'EXECUTE')
     or has_function_privilege(
       'authenticated',
       'public.ingest_sensor_reading(text,text,text,text,numeric,numeric,text,text,timestamptz,text,text,text)',
       'EXECUTE') then
    raise exception 'ACL postflight failed: a client role can execute ingest_sensor_reading';
  end if;
  if not has_function_privilege(
       'service_role',
       'public.ingest_sensor_reading(text,text,text,text,numeric,numeric,text,text,timestamptz,text,text,text)',
       'EXECUTE') then
    raise exception 'ACL postflight failed: service_role cannot execute ingest_sensor_reading';
  end if;
  if has_function_privilege('anon', 'public.latest_reading(bigint)', 'EXECUTE') then
    raise exception 'ACL postflight failed: anon can execute latest_reading';
  end if;
  if not has_function_privilege('authenticated', 'public.latest_reading(bigint)', 'EXECUTE') then
    raise exception 'ACL postflight failed: authenticated cannot execute latest_reading';
  end if;
end
$post$;

notify pgrst, 'reload schema';

commit;

-- ============================================================================
-- ROLLBACK (manual only, and only if no readings depend on it)
-- ============================================================================
-- drop function if exists public.ingest_sensor_reading(
--   text, text, text, text, numeric, numeric, text, text, timestamptz, text, text, text
-- );
-- drop function if exists public.latest_reading(bigint);
-- If this migration created the indexes, drop them only after confirming no
-- other object depends on them:
-- drop index if exists public.device_batch_links_one_active_per_device;
-- drop index if exists public.incubation_sensor_readings_session_measured_idx;
-- ============================================================================
