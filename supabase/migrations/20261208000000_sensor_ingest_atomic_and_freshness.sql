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
--
-- Freshness policy:
--   2 minutes, applied to measured_at with server time.
--   - measured_at null              -> unknown / no_measured_at
--   - clock_status <> 'synced'      -> unknown / clock_unsynced
--   - measured_at > now() + 2 min   -> unknown / future_measured_at
--   - measured_at < now() - 2 min   -> stale   / older_than_threshold
--   - otherwise                     -> fresh   / null
-- ============================================================================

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
  if p_device_id is null or p_sample_id is null or p_nonce is null then
    raise exception using errcode = '22023', message = 'INVALID_REQUEST';
  end if;
  if p_token_hash is null or p_token_hash !~ '^[0-9a-f]{64}$' then
    raise exception using errcode = '22023', message = 'INVALID_REQUEST';
  end if;
  if p_batch_id is null or p_batch_id !~ '^[1-9][0-9]{0,18}$' then
    raise exception using errcode = '22023', message = 'INVALID_REQUEST';
  end if;
  v_batch_id := p_batch_id::bigint;

  -- Device identity and bearer-token verifier in one lookup. The hash column
  -- holds SHA-256 hex; the Edge Function already lowercases its digest.
  select d.id
    into v_device_uuid
    from public.trusted_devices d
   where d.device_id = p_device_id
     and d.enabled = true
     and d.hardware_key_hash = lower(p_token_hash);

  if v_device_uuid is null then
    raise exception using errcode = '28000',
      message = 'AUTHENTICATION_REQUIRED';
  end if;

  -- The device must have an active link to this exact batch.
  if not exists (
    select 1
      from public.device_batch_links l
     where l.device_id = v_device_uuid
       and l.session_id = v_batch_id
       and l.revoked_at is null
  ) then
    raise exception using errcode = '42501', message = 'FORBIDDEN';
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

-- ============================================================================
-- ROLLBACK (manual only, and only if no readings depend on it)
-- ============================================================================
-- drop function if exists public.ingest_sensor_reading(
--   text, text, text, text, numeric, numeric, text, text, timestamptz, text, text, text
-- );
-- drop function if exists public.latest_reading(bigint);
-- ============================================================================
