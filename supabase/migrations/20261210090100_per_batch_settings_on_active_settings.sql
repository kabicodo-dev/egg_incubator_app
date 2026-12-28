-- ============================================================================
-- Per-batch settings on the existing active_settings table
-- ============================================================================
-- STATUS: Local repository content only. NOT applied to TEST or MAIN by this
--         change and not deployed.
--
-- VERIFIED TEST STATE THIS MIGRATION TARGETS (read-only preflight, 2026-12-10)
--   * active_settings already has session_id and owner_user_id, and the
--     active_settings_select_batch SELECT policy using
--     incubation_can_read(session_id). The per-batch model is already applied.
--   * incubator_presets exists with zero rows and only the base columns.
--   * No incubation_batch_settings table exists.
-- Therefore this migration does NOT create a settings table. It extends
-- active_settings additively and routes all writes through one RPC.
--
-- WHY NOT incubation_batch_settings
--   An earlier local draft of this branch created a second table before the
--   TEST state was verified. That table does not exist on TEST and is not
--   created here; using active_settings avoids a split-brain settings store
--   and leaves the already-applied per-batch row usable.
--
-- ADDITIVE CHANGES
--   active_settings gains turning_interval_hours, lockdown_day, updated_by and
--   updated_at. Existing rows are preserved; no row is backfilled, moved or
--   deleted. Constraints apply only to the new nullable columns.
--
-- AUTHORIZATION
--   * SELECT: the existing active_settings_select_batch policy (owner or
--     accepted monitor). Table-level SELECT is granted to authenticated.
--   * WRITE: RPC only. Table and column write grants are revoked from public,
--     anon and authenticated; known legacy write policies are dropped.
--   * shared_save_batch_settings: owner OR incubation_is_admin('operations'),
--     verified non-anonymous caller, an owned Active batch, row locked, finite
--     ranges, and a mandatory reason (10..500 chars) in the audit detail.
--   * shared_get_batch_settings: owner, monitor, or operations admin.
--   * settings_version is computed on read as md5(values + updated_at), so a
--     write always yields a new token and identical polls dedupe.
--
-- PREREQUISITE
--   20261210090000_incubation_admin_catalog.sql and the verified TEST
--   per-batch active_settings columns (session_id, owner_user_id).
--
-- ROLLBACK (manual, emergency only)
--   drop function if exists public.shared_get_batch_settings(bigint);
--   drop function if exists public.shared_save_batch_settings(bigint,numeric,numeric,integer,integer,integer,text);
--   drop function if exists public.incubation_effective_settings(bigint);
--   alter table public.active_settings
--     drop column if exists turning_interval_hours,
--     drop column if exists lockdown_day,
--     drop column if exists updated_by,
--     drop column if exists updated_at;
--   Re-apply the prior active_settings grants before reopening the app.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 0. Fail closed if the verified per-batch model is absent.
-- ---------------------------------------------------------------------------
do $guard$
begin
  if to_regclass('public.active_settings') is null
     or to_regclass('public.incubator_sessions') is null
     or to_regprocedure('public.incubation_can_read(bigint)') is null
     or to_regprocedure('public.incubation_is_owner(bigint)') is null
     or to_regprocedure('public.incubation_write_audit(bigint,text,uuid,jsonb)') is null
     or to_regprocedure('public.incubation_is_verified_user()') is null
     or to_regprocedure('public.incubation_is_admin(text)') is null
     or to_regprocedure('public.incubation_settings_version(numeric,numeric,integer,integer,integer,timestamptz)') is null then
    raise exception
      'per-batch settings require the SHARE-01 baseline and 20261210090000_incubation_admin_catalog.sql.';
  end if;

  if not exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'active_settings'
      and column_name in ('session_id', 'owner_user_id')
    group by table_name
    having count(*) = 2
  ) then
    raise exception
      'active_settings does not have the verified per-batch columns (session_id, owner_user_id). Resolve the target schema before applying.';
  end if;
end
$guard$;

-- ---------------------------------------------------------------------------
-- 1. Additive columns and constraints
-- ---------------------------------------------------------------------------
alter table public.active_settings
  add column if not exists turning_interval_hours integer,
  add column if not exists lockdown_day integer,
  add column if not exists updated_by uuid references auth.users (id),
  add column if not exists updated_at timestamptz not null default now();

do $settings_constraints$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.active_settings'::regclass
      and conname = 'active_settings_turning_interval_chk'
  ) then
    alter table public.active_settings
      add constraint active_settings_turning_interval_chk
      check (turning_interval_hours is null
             or turning_interval_hours between 1 and 24);
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.active_settings'::regclass
      and conname = 'active_settings_lockdown_day_chk'
  ) then
    alter table public.active_settings
      add constraint active_settings_lockdown_day_chk
      check (
        lockdown_day is null
        or (
          lockdown_day >= 1
          and (incubation_days is null or lockdown_day < incubation_days)
        )
      );
  end if;
end
$settings_constraints$;

-- ---------------------------------------------------------------------------
-- 2. RPC-only writes; keep the batch-scoped SELECT policy
-- ---------------------------------------------------------------------------
drop policy if exists "active_settings_select_batch" on public.active_settings;
create policy "active_settings_select_batch"
  on public.active_settings
  for select
  to authenticated
  using (
    session_id is not null
    and public.incubation_can_read(session_id)
  );

drop policy if exists "active_settings_select_verified" on public.active_settings;
drop policy if exists "active_settings_insert_owner" on public.active_settings;
drop policy if exists "active_settings_update_owner" on public.active_settings;
drop policy if exists "Anyone can insert active settings" on public.active_settings;
drop policy if exists "Anyone can read active settings" on public.active_settings;
drop policy if exists "Anyone can update active settings" on public.active_settings;
drop policy if exists "Authenticated users can insert settings" on public.active_settings;
drop policy if exists "Authenticated users can read settings" on public.active_settings;
drop policy if exists "Authenticated users can update settings" on public.active_settings;

-- A table REVOKE does not remove independently granted column privileges, and
-- the legacy table granted ALL to anon/authenticated. Revoke both levels.
do $active_settings_acl$
declare
  c record;
  seq text;
begin
  execute 'revoke all on table public.active_settings from public, anon, authenticated';

  for c in
    select attname
    from pg_attribute
    where attrelid = 'public.active_settings'::regclass
      and attnum > 0
      and not attisdropped
  loop
    execute format(
      'revoke select (%I), insert (%I), update (%I), references (%I) on table public.active_settings from public, anon, authenticated',
      c.attname, c.attname, c.attname, c.attname);
  end loop;

  execute 'grant select on table public.active_settings to authenticated';
  execute 'grant all on table public.active_settings to service_role';

  seq := pg_get_serial_sequence('public.active_settings', 'id');
  if seq is not null then
    execute format('revoke all on sequence %s from public, anon, authenticated', seq);
    execute format('grant usage, select on sequence %s to service_role', seq);
  end if;
end
$active_settings_acl$;

-- ---------------------------------------------------------------------------
-- 3. Effective settings — single precedence implementation
--    active_settings row for this session > species preset > none.
--    Internal helper: not granted to clients.
-- ---------------------------------------------------------------------------
create or replace function public.incubation_effective_settings(p_session_id bigint)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $function$
declare
  v_egg_type text;
  v_override public.active_settings%rowtype;
  v_preset   public.incubator_presets%rowtype;
begin
  select s.egg_type
    into v_egg_type
    from public.incubator_sessions s
   where s.id = p_session_id;

  if not found then
    return null;
  end if;

  select a.*
    into v_override
    from public.active_settings a
   where a.session_id = p_session_id
     and a.target_temperature is not null
     and a.target_humidity is not null
     and a.incubation_days is not null;

  if found then
    return jsonb_build_object(
      'settings_source', 'batch_override',
      'target_temperature', v_override.target_temperature,
      'target_humidity', v_override.target_humidity,
      'incubation_days', v_override.incubation_days,
      'turning_interval_hours', v_override.turning_interval_hours,
      'lockdown_day', v_override.lockdown_day,
      'settings_version', public.incubation_settings_version(
        v_override.target_temperature,
        v_override.target_humidity,
        v_override.incubation_days,
        v_override.turning_interval_hours,
        v_override.lockdown_day,
        v_override.updated_at
      ),
      'settings_updated_at', v_override.updated_at
    );
  end if;

  select p.*
    into v_preset
    from public.incubator_presets p
   where v_egg_type is not null
     and lower(btrim(p.egg_type)) = lower(btrim(v_egg_type))
   order by p.updated_at desc nulls last, p.id desc
   limit 1;

  if found then
    return jsonb_build_object(
      'settings_source', 'species_preset',
      'target_temperature', v_preset.target_temperature,
      'target_humidity', v_preset.target_humidity,
      'incubation_days', v_preset.incubation_days,
      'turning_interval_hours', v_preset.turning_interval_hours,
      'lockdown_day', v_preset.lockdown_day,
      'settings_version', public.incubation_settings_version(
        v_preset.target_temperature,
        v_preset.target_humidity,
        v_preset.incubation_days,
        v_preset.turning_interval_hours,
        v_preset.lockdown_day,
        v_preset.updated_at
      ),
      'settings_updated_at', v_preset.updated_at
    );
  end if;

  return jsonb_build_object(
    'settings_source', 'none',
    'target_temperature', null,
    'target_humidity', null,
    'incubation_days', null,
    'turning_interval_hours', null,
    'lockdown_day', null,
    'settings_version', null,
    'settings_updated_at', null
  );
end;
$function$;

revoke all on function public.incubation_effective_settings(bigint)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 4. Save batch settings — owner or operations admin, owned Active batch
-- ---------------------------------------------------------------------------
create or replace function public.shared_save_batch_settings(
  p_session_id             bigint,
  p_target_temperature     numeric,
  p_target_humidity        numeric,
  p_incubation_days        integer,
  p_turning_interval_hours integer,
  p_lockdown_day           integer,
  p_reason                 text
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
declare
  v_uid          uuid := auth.uid();
  v_status       text;
  v_egg_type     text;
  v_owner        uuid;
  v_is_admin     boolean := false;
  v_reason       text := btrim(coalesce(p_reason, ''));
  v_updated_at   timestamptz := now();
  v_settings     public.active_settings%rowtype;
begin
  if v_uid is null or not public.incubation_is_verified_user() then
    raise exception 'not_authorized';
  end if;

  if p_session_id is null or p_session_id <= 0 then
    raise exception 'invalid_batch_id';
  end if;

  if char_length(v_reason) < 10 or char_length(v_reason) > 500 then
    raise exception 'invalid_reason';
  end if;

  v_is_admin := public.incubation_is_admin('operations');

  if not (public.incubation_is_owner(p_session_id) or v_is_admin) then
    raise exception 'not_authorized';
  end if;

  -- Lock the batch so a concurrent completion cannot slip between the state
  -- check and the settings write.
  select s.status, s.egg_type
    into v_status, v_egg_type
    from public.incubator_sessions s
   where s.id = p_session_id
   for update;

  if not found then
    raise exception 'not_found';
  end if;

  -- Re-check under the lock; grants and ownership are server-side state.
  v_is_admin := public.incubation_is_admin('operations');
  if not (public.incubation_is_owner(p_session_id) or v_is_admin) then
    raise exception 'not_authorized';
  end if;

  if v_status <> 'Active' then
    raise exception 'invalid_state';
  end if;

  -- Settings belong to an established, owned batch. An admin override writes
  -- the session owner's row, never the admin's own attribution.
  select o.owner_user_id
    into v_owner
    from public.incubation_ownership o
   where o.session_id = p_session_id;

  if v_owner is null then
    raise exception 'not_authorized';
  end if;

  if p_target_temperature is null
     or p_target_humidity is null
     or p_incubation_days is null
     or p_turning_interval_hours is null
     or p_lockdown_day is null then
    raise exception 'invalid_settings';
  end if;

  if p_target_temperature::text in ('NaN', 'Infinity', '-Infinity')
     or p_target_temperature < 20
     or p_target_temperature > 45 then
    raise exception 'invalid_settings';
  end if;

  if p_target_humidity::text in ('NaN', 'Infinity', '-Infinity')
     or p_target_humidity < 20
     or p_target_humidity > 90 then
    raise exception 'invalid_settings';
  end if;

  if p_incubation_days < 2 or p_incubation_days > 60 then
    raise exception 'invalid_settings';
  end if;

  if p_turning_interval_hours < 1 or p_turning_interval_hours > 24 then
    raise exception 'invalid_settings';
  end if;

  if p_lockdown_day < 1 or p_lockdown_day >= p_incubation_days then
    raise exception 'invalid_settings';
  end if;

  -- Update first: the unique index on active_settings(session_id) is partial
  -- (WHERE session_id IS NOT NULL), so ON CONFLICT (session_id) inference is
  -- not guaranteed. The session row lock serializes concurrent writers.
  update public.active_settings a
     set egg_type               = v_egg_type,
         target_temperature     = p_target_temperature,
         target_humidity        = p_target_humidity,
         incubation_days        = p_incubation_days,
         turning_interval_hours = p_turning_interval_hours,
         lockdown_day           = p_lockdown_day,
         updated_by             = v_uid,
         updated_at             = v_updated_at
   where a.session_id = p_session_id;

  if not found then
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
        p_session_id,
        v_owner,
        v_egg_type,
        p_target_temperature,
        p_target_humidity,
        p_incubation_days,
        p_turning_interval_hours,
        p_lockdown_day,
        v_uid,
        v_updated_at
      );
    exception
      when unique_violation then
        -- A legacy global singleton index or another unique constraint still
        -- applies. Do not overwrite unrelated settings silently.
        raise exception 'settings_conflict';
    end;
  end if;

  select a.*
    into v_settings
    from public.active_settings a
   where a.session_id = p_session_id;

  perform public.incubation_write_audit(
    p_session_id,
    'batch_settings_saved',
    v_uid,
    jsonb_build_object(
      'via_admin', v_is_admin,
      'target_temperature', v_settings.target_temperature,
      'target_humidity', v_settings.target_humidity,
      'incubation_days', v_settings.incubation_days,
      'turning_interval_hours', v_settings.turning_interval_hours,
      'lockdown_day', v_settings.lockdown_day,
      'settings_version', public.incubation_settings_version(
        v_settings.target_temperature,
        v_settings.target_humidity,
        v_settings.incubation_days,
        v_settings.turning_interval_hours,
        v_settings.lockdown_day,
        v_settings.updated_at
      ),
      'reason', v_reason
    )
  );

  return jsonb_build_object(
    'session_id', p_session_id::text,
    'settings_source', 'batch_override',
    'target_temperature', v_settings.target_temperature,
    'target_humidity', v_settings.target_humidity,
    'incubation_days', v_settings.incubation_days,
    'turning_interval_hours', v_settings.turning_interval_hours,
    'lockdown_day', v_settings.lockdown_day,
    'settings_version', public.incubation_settings_version(
      v_settings.target_temperature,
      v_settings.target_humidity,
      v_settings.incubation_days,
      v_settings.turning_interval_hours,
      v_settings.lockdown_day,
      v_settings.updated_at
    ),
    'updated_at', v_settings.updated_at
  );
end;
$function$;

revoke all on function public.shared_save_batch_settings(
  bigint, numeric, numeric, integer, integer, integer, text
) from public, anon, authenticated;
grant execute on function public.shared_save_batch_settings(
  bigint, numeric, numeric, integer, integer, integer, text
) to authenticated;

-- ---------------------------------------------------------------------------
-- 5. Read batch settings — owner, monitor, or operations admin
-- ---------------------------------------------------------------------------
create or replace function public.shared_get_batch_settings(p_session_id bigint)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $function$
declare
  v_egg_type text;
  v_status   text;
  v_settings jsonb;
begin
  if auth.uid() is null or not public.incubation_is_verified_user() then
    raise exception 'not_authorized';
  end if;

  if p_session_id is null or p_session_id <= 0 then
    raise exception 'invalid_batch_id';
  end if;

  if not (
    public.incubation_can_read(p_session_id)
    or public.incubation_is_admin('operations')
  ) then
    raise exception 'not_authorized';
  end if;

  select s.egg_type, s.status
    into v_egg_type, v_status
    from public.incubator_sessions s
   where s.id = p_session_id;

  if not found then
    raise exception 'not_found';
  end if;

  v_settings := public.incubation_effective_settings(p_session_id);

  return coalesce(v_settings, '{}'::jsonb) || jsonb_build_object(
    'session_id', p_session_id::text,
    'batch_status', v_status,
    'egg_type', v_egg_type,
    'server_time', to_char(
      now() at time zone 'utc',
      'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'
    )
  );
end;
$function$;

revoke all on function public.shared_get_batch_settings(bigint)
  from public, anon, authenticated;
grant execute on function public.shared_get_batch_settings(bigint)
  to authenticated;

notify pgrst, 'reload schema';

commit;
