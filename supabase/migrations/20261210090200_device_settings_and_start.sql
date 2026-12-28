-- ============================================================================
-- Device settings read v2 + atomic Start
-- ============================================================================
-- STATUS: Local repository content only. NOT applied to TEST or MAIN by this
--         change and not deployed.
--
-- WHY
--   20261208000000_hardware_ingest_v2.sql revoked direct client INSERT on
--   incubator_sessions. The app therefore cannot start a batch the old way;
--   this migration restores a supported, atomic path through start_incubation
--   (SECURITY DEFINER, authenticated execute) instead of reopening the table.
--
--   20261208000000 also introduced read_device_settings_v2's sibling,
--   ingest_sensor_reading_v2. A board that uploads readings needs a matching
--   authenticated way to read the batch's effective setpoints. This function
--   performs authentication, authorization, replay protection and the read in
--   one transaction, exactly like the ingestion RPC, and returns a flat,
--   secret-free JSON object.
--
-- PREREQUISITE
--   20261204000000_sec06_batch_scoped_sensor_readings.sql,
--   20261208000000_hardware_ingest_v2.sql,
--   20261210090000_incubation_admin_catalog.sql,
--   20261210090100_per_batch_settings_on_active_settings.sql
--   (active_settings per-batch columns + incubation_effective_settings).
--
-- SECURITY NOTES
--   * read_device_settings_v2 is service_role only. The Edge Function is a
--     thin proxy; the device key never reaches a client database role.
--   * No secrets, internal device UUIDs, owner ids or nonces are returned.
--   * A settings poll consumes a nonce in public.ingest_nonces, so a captured
--     request cannot be replayed.
--   * settings_version is the deterministic md5 of the effective values. It is
--     stable across identical polls and changes with any settings edit, so the
--     ESP32 can skip unchanged config without trusting timestamps.
--
-- ROLLBACK (manual, emergency only)
--   drop function if exists public.read_device_settings_v2(text,text,text,timestamptz);
--   drop function if exists public.start_incubation(text,integer,timestamp,numeric,numeric,integer,integer,integer);
--   Direct client INSERT on incubator_sessions remains revoked; do not reopen
--   it as a rollback.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 0. Fail closed if the prerequisite chain is absent.
-- ---------------------------------------------------------------------------
do $guard$
begin
  if to_regclass('public.trusted_devices') is null
     or to_regclass('public.device_batch_links') is null
     or to_regclass('public.ingest_nonces') is null
     or to_regprocedure(
          'public.ingest_sensor_reading_v2(text,text,bigint,text,numeric,numeric,text,text,timestamptz,text,text,text,timestamptz)'
        ) is null then
    raise exception
      'device settings require the SEC-06 ingestion chain (trusted_devices, device_batch_links, ingest_nonces, ingest_sensor_reading_v2).';
  end if;

  if to_regprocedure('public.incubation_effective_settings(bigint)') is null
     or to_regclass('public.active_settings') is null then
    raise exception
      'device settings require 20261210090100_per_batch_settings_on_active_settings.sql.';
  end if;

  if not exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'active_settings'
      and column_name in ('turning_interval_hours', 'lockdown_day', 'updated_at')
    group by table_name
    having count(*) = 3
  ) then
    raise exception
      'device settings require active_settings.turning_interval_hours, lockdown_day and updated_at (apply 20261210090100 first).';
  end if;

  if not exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'incubator_presets'
      and column_name = 'device_code'
  ) then
    raise exception
      'device settings require incubator_presets.device_code (apply 20261210090000 first).';
  end if;
end
$guard$;

-- ---------------------------------------------------------------------------
-- 1. Device settings read — service_role only
-- ---------------------------------------------------------------------------
create or replace function public.read_device_settings_v2(
  p_device_id          text,
  p_device_key         text,
  p_nonce              text,
  p_request_timestamp  timestamptz
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
declare
  v_device_uuid  uuid;
  v_device_name  text;
  v_enabled      boolean;
  v_link_count   integer;
  v_session_id   bigint;
  v_status       text;
  v_egg_type     text;
  v_start_date   timestamp;
  v_settings     jsonb;
  v_profile_code text;
  v_derived_code text;
begin
  -- Input validation mirrors ingest_sensor_reading_v2 before any lookup.
  if p_device_id is null
     or p_device_id !~ '^[A-Za-z0-9_-]{1,128}$' then
    raise exception 'invalid_device_id';
  end if;

  if p_device_key is null or length(p_device_key) < 32 then
    raise exception 'authentication_failed';
  end if;

  if p_nonce is null or p_nonce !~ '^[0-9a-fA-F]{8,64}$' then
    raise exception 'invalid_nonce';
  end if;

  if p_request_timestamp is null
     or abs(extract(epoch from (now() - p_request_timestamp))) > 900 then
    raise exception 'replay_window';
  end if;

  select d.id, d.device_id, d.enabled
    into v_device_uuid, v_device_name, v_enabled
    from public.trusted_devices d
   where d.device_id = p_device_id
     and d.hardware_key_hash = encode(extensions.digest(p_device_key, 'sha256'), 'hex');

  if not found then
    raise exception 'authentication_failed';
  end if;

  if not v_enabled then
    raise exception 'device_disabled';
  end if;

  -- Exactly one active link: zero means "not authorized", more than one is a
  -- broken invariant and must fail closed rather than pick a batch.
  select count(*)
    into v_link_count
    from public.device_batch_links l
   where l.device_id = v_device_uuid
     and l.revoked_at is null;

  if v_link_count <> 1 then
    raise exception 'forbidden';
  end if;

  select l.session_id, s.status, s.egg_type, s.start_date
    into v_session_id, v_status, v_egg_type, v_start_date
    from public.device_batch_links l
    join public.incubator_sessions s on s.id = l.session_id
   where l.device_id = v_device_uuid
     and l.revoked_at is null;

  if not found then
    raise exception 'forbidden';
  end if;

  if v_status <> 'Active' then
    raise exception 'session_not_active';
  end if;

  begin
    insert into public.ingest_nonces (device_id, nonce)
    values (v_device_uuid, p_nonce);
  exception
    when unique_violation then
      raise exception 'replay';
  end;

  -- Precedence is implemented once, in incubation_effective_settings:
  -- batch override > species preset > none.
  v_settings := public.incubation_effective_settings(v_session_id);

  -- Device profile code: the catalog's device_code when present and valid,
  -- otherwise the uppercased alphanumeric egg type when it is 1..7 chars.
  select nullif(upper(btrim(p.device_code)), '')
    into v_profile_code
    from public.incubator_presets p
   where v_egg_type is not null
     and lower(btrim(p.egg_type)) = lower(btrim(v_egg_type))
   order by p.updated_at desc nulls last, p.id desc
   limit 1;

  if v_profile_code is null or v_profile_code !~ '^[A-Z0-9]{1,7}$' then
    v_derived_code := upper(regexp_replace(coalesce(v_egg_type, ''), '[^A-Za-z0-9]', '', 'g'));
    if char_length(v_derived_code) between 1 and 7 then
      v_profile_code := v_derived_code;
    else
      v_profile_code := null;
    end if;
  end if;

  return jsonb_build_object(
    'api_version', 2,
    'device_id', v_device_name,
    'batch_id', v_session_id::text,
    'batch_status', v_status,
    'egg_type', v_egg_type,
    'profile_code', v_profile_code,
    'profile_code_valid', v_profile_code is not null,
    'start_date', case
      when v_start_date is null then null
      else to_char(v_start_date, 'YYYY-MM-DD')
    end,
    'target_temperature', v_settings -> 'target_temperature',
    'target_humidity', v_settings -> 'target_humidity',
    'incubation_days', v_settings -> 'incubation_days',
    'turning_interval_hours', v_settings -> 'turning_interval_hours',
    'lockdown_day', v_settings -> 'lockdown_day',
    'settings_source', v_settings ->> 'settings_source',
    'settings_version', v_settings -> 'settings_version',
    'settings_updated_at', v_settings -> 'settings_updated_at',
    'server_time', to_char(
      now() at time zone 'utc',
      'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'
    ),
    'poll_after_seconds', 60
  );
end;
$function$;

revoke all on function public.read_device_settings_v2(
  text, text, text, timestamptz
) from public, anon, authenticated;
grant execute on function public.read_device_settings_v2(
  text, text, text, timestamptz
) to service_role;

-- ---------------------------------------------------------------------------
-- 2. Atomic Start — 8-parameter overload
--    The existing 6-parameter public.start_incubation(text, integer, timestamp,
--    numeric, numeric, integer) is NOT dropped and NOT replaced. A six-argument
--    call keeps resolving to it. This overload adds turning/lockdown and writes
--    the same per-batch active_settings row shape used by
--    shared_save_batch_settings.
--
--    The last two parameters deliberately have NO defaults: a 6-key RPC call
--    must match only the existing 6-parameter function, and an 8-key call must
--    match only this one, so PostgREST cannot report an overload ambiguity.
--
--    TEST has several Active sessions, so this overload does NOT require a
--    project-wide single Active batch. It enforces one Active batch per owner,
--    matching the existing start_incubation behavior, and serializes starts per
--    user with a transaction advisory lock (there is no per-owner unique index
--    to rely on). No global single-active index is created.
--
--    Adapted from origin/cha-branch2's start_incubation, with these changes:
--      * 1..24 eggs, per the owner decision recorded 2026-12-09 in
--        test/egg_quantity_validation_test.dart (the candidate's 6..12 is
--        superseded for this overload).
--      * Settings are written to active_settings with session_id and the
--        session owner, not to a second settings table.
--      * Ownership is inserted explicitly (idempotent with the SHARE-01
--        trigger) so the records are created by this function itself.
-- ---------------------------------------------------------------------------
create or replace function public.start_incubation(
  p_egg_type             text,
  p_egg_quantity         integer,
  p_start_date           timestamp,
  p_target_temperature   numeric,
  p_target_humidity      numeric,
  p_incubation_days      integer,
  p_turning_interval_hours integer,
  p_lockdown_day         integer
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
declare
  v_uid              uuid := auth.uid();
  v_egg_type         text := btrim(coalesce(p_egg_type, ''));
  v_start            timestamp := coalesce(p_start_date, now()::timestamp);
  v_turning          integer := p_turning_interval_hours;
  v_lockdown         integer := p_lockdown_day;
  v_preset_turning   integer;
  v_preset_lockdown  integer;
  v_updated_at       timestamptz := now();
  v_session_id       bigint;
begin
  if v_uid is null or not public.incubation_is_verified_user() then
    raise exception 'not_authorized';
  end if;

  if v_egg_type = '' or char_length(v_egg_type) > 40 then
    raise exception 'invalid_species';
  end if;

  -- Owner decision 2026-12-09: the incubator holds 24 eggs and a batch needs
  -- at least one, so the accepted range is 1..24.
  if p_egg_quantity is null
     or p_egg_quantity < 1
     or p_egg_quantity > 24 then
    raise exception 'invalid_quantity';
  end if;

  if p_incubation_days is null
     or p_incubation_days < 2
     or p_incubation_days > 60 then
    raise exception 'invalid_incubation_days';
  end if;

  if p_target_temperature is null
     or p_target_temperature::text in ('NaN', 'Infinity', '-Infinity')
     or p_target_temperature < 20
     or p_target_temperature > 45 then
    raise exception 'invalid_temperature';
  end if;

  if p_target_humidity is null
     or p_target_humidity::text in ('NaN', 'Infinity', '-Infinity')
     or p_target_humidity < 20
     or p_target_humidity > 90 then
    raise exception 'invalid_humidity';
  end if;

  if p_start_date is not null
     and p_start_date > now()::timestamp + interval '5 minutes' then
    raise exception 'invalid_start_date';
  end if;

  -- Serialize concurrent starts by the same account.
  perform pg_advisory_xact_lock(
    hashtextextended('start_incubation:' || v_uid::text, 0)
  );

  -- One Active batch per owner (TEST has several Active sessions, so a
  -- project-wide check would block every start).
  if exists (
    select 1
    from public.incubator_sessions s
    where s.owner_user_id = v_uid
      and s.status = 'Active'
  ) then
    raise exception 'active_batch_exists';
  end if;

  -- Optional turning/lockdown values fall back to the matching species preset
  -- when the caller does not supply them. No value is invented.
  if v_turning is null or v_lockdown is null then
    select p.turning_interval_hours, p.lockdown_day
      into v_preset_turning, v_preset_lockdown
      from public.incubator_presets p
     where lower(btrim(p.egg_type)) = lower(btrim(v_egg_type))
     order by p.updated_at desc nulls last, p.id desc
     limit 1;

    v_turning  := coalesce(v_turning, v_preset_turning);
    v_lockdown := coalesce(v_lockdown, v_preset_lockdown);
  end if;

  if v_turning is not null
     and (v_turning < 1 or v_turning > 24) then
    raise exception 'invalid_turning_interval';
  end if;

  if v_lockdown is not null
     and (v_lockdown < 1 or v_lockdown >= p_incubation_days) then
    raise exception 'invalid_lockdown_day';
  end if;

  begin
    insert into public.incubator_sessions (
      egg_type,
      start_date,
      egg_quantity,
      temperature,
      status,
      owner_user_id
    ) values (
      v_egg_type,
      v_start,
      p_egg_quantity,
      p_target_temperature,
      'Active',
      v_uid
    )
    returning id into v_session_id;
  exception
    when unique_violation then
      -- A legacy global single-active index, where it still exists, is the
      -- final race guard.
      raise exception 'active_batch_exists';
  end;

  insert into public.incubation_ownership (session_id, owner_user_id)
  values (v_session_id, v_uid)
  on conflict (session_id) do nothing;

  begin
    insert into public.active_settings (
      session_id,
      owner_user_id,
      egg_type,
      target_temperature,
      target_humidity,
      incubation_days,
      turning_interval_hours,
      lockdown_day,
      updated_by,
      updated_at
    ) values (
      v_session_id,
      v_uid,
      v_egg_type,
      p_target_temperature,
      p_target_humidity,
      p_incubation_days,
      v_turning,
      v_lockdown,
      v_uid,
      v_updated_at
    );
  exception
    when unique_violation then
      raise exception 'settings_conflict';
  end;

  perform public.incubation_write_audit(
    v_session_id,
    'batch_started',
    v_uid,
    jsonb_build_object(
      'egg_type', v_egg_type,
      'egg_quantity', p_egg_quantity,
      'start_date', to_char(v_start, 'YYYY-MM-DD'),
      'target_temperature', p_target_temperature,
      'target_humidity', p_target_humidity,
      'incubation_days', p_incubation_days,
      'turning_interval_hours', v_turning,
      'lockdown_day', v_lockdown
    )
  );

  return jsonb_build_object(
    'status', 'Active',
    'session_id', v_session_id,
    'egg_type', v_egg_type,
    'egg_quantity', p_egg_quantity,
    'start_date', to_char(v_start, 'YYYY-MM-DD'),
    'settings_source', 'batch_override',
    'settings_version', public.incubation_settings_version(
      p_target_temperature,
      p_target_humidity,
      p_incubation_days,
      v_turning,
      v_lockdown,
      v_updated_at
    ),
    'turning_interval_hours', v_turning,
    'lockdown_day', v_lockdown
  );
end;
$function$;

revoke all on function public.start_incubation(
  text, integer, timestamp, numeric, numeric, integer, integer, integer
) from public, anon, authenticated;
grant execute on function public.start_incubation(
  text, integer, timestamp, numeric, numeric, integer, integer, integer
) to authenticated;

notify pgrst, 'reload schema';

commit;
