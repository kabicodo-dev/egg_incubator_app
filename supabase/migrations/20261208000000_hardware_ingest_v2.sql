-- SEC-06 / hardware ingestion v2 — TEST-only remediation
-- Per-device bearer credential over TLS, atomic ingestion RPC, direct client
-- session insert revoked, completion integrity trigger, one active link/device.

begin;

-- 1. One active device-to-session link per device.
create unique index if not exists device_batch_links_one_active_per_device_idx
  on public.device_batch_links (device_id)
  where revoked_at is null;

-- 2. Direct authenticated session INSERT is not the supported path.
drop policy if exists "incubator_sessions_insert" on public.incubator_sessions;
revoke insert on table public.incubator_sessions from anon, authenticated;
revoke insert (id, egg_type, start_date, status, egg_quantity, end_date, eggs_hatched, temperature, owner_user_id)
  on public.incubator_sessions from anon, authenticated;
revoke usage, update on sequence public.incubator_sessions_id_seq from anon, authenticated;

-- 3. Completion integrity: 0 <= eggs_hatched <= egg_quantity; no reopen.
create or replace function public.incubator_sessions_validate_completion()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
begin
  if new.status = 'Completed' then
    if new.eggs_hatched is null
       or new.eggs_hatched < 0
       or new.eggs_hatched > new.egg_quantity then
      raise exception 'invalid_quantity';
    end if;
  end if;

  if tg_op = 'UPDATE' then
    if old.status = 'Completed' and new.status <> 'Completed' then
      raise exception 'invalid_state';
    end if;
    if old.status = 'Active' and new.status not in ('Active', 'Completed') then
      raise exception 'invalid_state';
    end if;
  end if;

  return new;
end;
$function$;

drop trigger if exists incubator_sessions_validate_completion_trg on public.incubator_sessions;
create trigger incubator_sessions_validate_completion_trg
  before insert or update of status, eggs_hatched on public.incubator_sessions
  for each row execute function public.incubator_sessions_validate_completion();

-- 4. Atomic per-device ingestion. The Edge Function is a thin proxy; this
--    function performs authentication, authorization, replay protection and
--    persistence in one transaction.
create or replace function public.ingest_sensor_reading_v2(
  p_device_id text,
  p_device_key text,
  p_session_id bigint,
  p_sample_id text,
  p_temperature_c numeric,
  p_humidity_percent numeric,
  p_temperature_status text,
  p_humidity_status text,
  p_measured_at timestamptz,
  p_clock_status text,
  p_firmware_version text,
  p_nonce text,
  p_request_timestamp timestamptz
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
declare
  v_device_id uuid;
  v_enabled boolean;
  v_inserted_id bigint;
  v_existing public.incubation_sensor_readings%rowtype;
begin
  if p_device_id is null
     or p_device_id !~ '^[A-Za-z0-9_-]{1,128}$' then
    raise exception 'invalid_device_id';
  end if;

  if p_device_key is null or length(p_device_key) < 32 then
    raise exception 'authentication_failed';
  end if;

  if p_session_id is null or p_session_id <= 0 then
    raise exception 'invalid_batch_id';
  end if;

  if p_sample_id is null
     or p_sample_id !~ '^[A-Za-z0-9_-]{1,128}$' then
    raise exception 'invalid_sample_id';
  end if;

  if p_nonce is null or p_nonce !~ '^[0-9a-fA-F]{8,64}$' then
    raise exception 'invalid_nonce';
  end if;

  if p_request_timestamp is null
     or abs(extract(epoch from (now() - p_request_timestamp))) > 900 then
    raise exception 'replay_window';
  end if;

  if p_temperature_status not in ('valid', 'fault', 'unavailable') then
    raise exception 'invalid_temperature_status';
  end if;
  if p_humidity_status not in ('valid', 'fault', 'unavailable') then
    raise exception 'invalid_humidity_status';
  end if;

  if p_temperature_status = 'valid' then
    if p_temperature_c is null or p_temperature_c < -20 or p_temperature_c > 60 then
      raise exception 'invalid_temperature';
    end if;
  elsif p_temperature_c is not null then
    raise exception 'invalid_temperature';
  end if;

  if p_humidity_status = 'valid' then
    if p_humidity_percent is null or p_humidity_percent < 0 or p_humidity_percent > 100 then
      raise exception 'invalid_humidity';
    end if;
  elsif p_humidity_percent is not null then
    raise exception 'invalid_humidity';
  end if;

  if p_measured_at is not null and p_measured_at > now() + interval '5 minutes' then
    raise exception 'invalid_measured_at';
  end if;

  if p_clock_status not in ('synced', 'unsynced', 'unknown') then
    raise exception 'invalid_clock_status';
  end if;

  if p_firmware_version is not null and length(p_firmware_version) > 64 then
    raise exception 'invalid_firmware_version';
  end if;

  select d.id, d.enabled
    into v_device_id, v_enabled
    from public.trusted_devices d
   where d.device_id = p_device_id
     and d.hardware_key_hash = encode(extensions.digest(p_device_key, 'sha256'), 'hex');

  if not found then
    raise exception 'authentication_failed';
  end if;

  if not v_enabled then
    raise exception 'device_disabled';
  end if;

  if not exists (
    select 1
      from public.device_batch_links l
     where l.device_id = v_device_id
       and l.session_id = p_session_id
       and l.revoked_at is null
  ) then
    raise exception 'forbidden';
  end if;

  if not exists (
    select 1
      from public.incubator_sessions s
     where s.id = p_session_id
       and s.status = 'Active'
  ) then
    raise exception 'session_not_active';
  end if;

  begin
    insert into public.ingest_nonces (device_id, nonce)
    values (v_device_id, p_nonce);
  exception
    when unique_violation then
      raise exception 'replay';
  end;

  insert into public.incubation_sensor_readings (
    session_id, device_id, sample_id,
    temperature_c, humidity_percent,
    temperature_status, humidity_status,
    measured_at, clock_status, firmware_version
  ) values (
    p_session_id, v_device_id, p_sample_id,
    p_temperature_c, p_humidity_percent,
    p_temperature_status, p_humidity_status,
    p_measured_at, p_clock_status, p_firmware_version
  )
  on conflict (device_id, sample_id) do nothing
  returning id into v_inserted_id;

  if v_inserted_id is not null then
    return jsonb_build_object('status', 'created', 'reading_id', v_inserted_id);
  end if;

  select *
    into v_existing
    from public.incubation_sensor_readings r
   where r.device_id = v_device_id
     and r.sample_id = p_sample_id;

  if not found then
    raise exception 'commit_failed';
  end if;

  if v_existing.session_id = p_session_id
     and v_existing.temperature_c is not distinct from p_temperature_c
     and v_existing.humidity_percent is not distinct from p_humidity_percent
     and v_existing.temperature_status = p_temperature_status
     and v_existing.humidity_status = p_humidity_status
     and v_existing.measured_at is not distinct from p_measured_at
     and v_existing.clock_status = p_clock_status
     and v_existing.firmware_version is not distinct from p_firmware_version then
    return jsonb_build_object('status', 'already_stored', 'reading_id', v_existing.id);
  end if;

  raise exception 'conflict';
end;
$function$;

revoke all on function public.ingest_sensor_reading_v2(
  text, text, bigint, text, numeric, numeric, text, text, timestamptz, text, text, text, timestamptz
) from public, anon, authenticated;

grant execute on function public.ingest_sensor_reading_v2(
  text, text, bigint, text, numeric, numeric, text, text, timestamptz, text, text, text, timestamptz
) to service_role;

notify pgrst, 'reload schema';

commit;
