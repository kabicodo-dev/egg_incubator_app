-- ============================================================================
-- Incubation admin catalog — admin-managed species presets
-- ============================================================================
-- STATUS: Local repository content only. NOT applied to TEST or MAIN by this
--         change and not deployed. Adding this file is not a hosted change.
--
-- PURPOSE
--   Give a verified, non-anonymous account an explicit admin scope so an
--   operator can maintain species presets (setpoints, turning interval,
--   lockdown day, device profile code) without a dashboard SQL session.
--
-- SCOPE MODEL (recorded in docs/instructions/DECISIONS.md)
--   incubation_admin_users.scope:
--     * 'catalog'    — may save species presets.
--     * 'operations' — includes 'catalog' and may also override one batch's
--                      settings through shared_save_batch_settings (migration
--                      20261210090100).
--   A row is active only while revoked_at is null. Grants are never
--   self-assigned: there is no client grant on incubation_admin_users and no
--   RPC that inserts into it. An operator creates/revokes rows with service
--   role / dashboard SQL.
--
-- NOT CHANGED
--   * active_settings is left untouched (legacy global table).
--   * incubator_presets stays SELECT-only for clients: no INSERT/UPDATE/
--     DELETE/TRUNCATE grant and no write policy. Writes happen only through
--     admin_upsert_incubator_preset (SECURITY DEFINER, admin-checked).
--   * Every admin write requires a reason (10..500 characters) that is stored
--     in the same audit row as the change (incubation_access_audit.detail).
--   * settings_version is a deterministic md5 over the five settings values
--     plus the row's updated_at. It changes on every write (even an identical
--     re-save) and is stable between writes, so a device can dedupe polls.
--     It is computed on read, not stored, which avoids a second source of
--     truth.
--
-- PREREQUISITE
--   SHARE-01 baseline: incubation_ownership, incubation_is_owner(bigint),
--   incubation_write_audit(bigint, text, uuid, jsonb), incubator_presets.
--
-- ROLLBACK (manual, emergency only)
--   drop function if exists public.admin_upsert_incubator_preset(text,numeric,numeric,integer,integer,integer,text,text);
--   drop function if exists public.incubation_settings_version(numeric,numeric,integer,integer,integer,timestamptz);
--   drop function if exists public.incubation_is_admin(text);
--   drop function if exists public.incubation_is_verified_user();
--   drop index if exists public.incubator_presets_egg_type_uidx;
--   alter table public.incubator_presets
--     drop column if exists turning_interval_hours,
--     drop column if exists lockdown_day,
--     drop column if exists device_code,
--     drop column if exists updated_by,
--     drop column if exists updated_at;
--   drop table if exists public.incubation_admin_users;
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 0. Fail closed if the SHARE-01 baseline is absent.
-- ---------------------------------------------------------------------------
do $guard$
begin
  if to_regclass('public.incubator_presets') is null
     or to_regclass('public.incubation_ownership') is null
     or to_regprocedure('public.incubation_is_owner(bigint)') is null
     or to_regprocedure('public.incubation_write_audit(bigint,text,uuid,jsonb)') is null then
    raise exception
      'admin catalog requires the SHARE-01 baseline (incubator_presets, incubation_ownership, incubation_is_owner, incubation_write_audit).';
  end if;
end
$guard$;

-- ---------------------------------------------------------------------------
-- 1. Admin grant table — server-side authority only
-- ---------------------------------------------------------------------------
create table if not exists public.incubation_admin_users (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  scope      text not null
             constraint incubation_admin_users_scope_check
             check (scope in ('catalog', 'operations')),
  granted_by uuid references auth.users (id),
  granted_at timestamptz not null default now(),
  revoked_at timestamptz,
  revoked_by uuid references auth.users (id)
);

alter table public.incubation_admin_users enable row level security;

-- No client policy grants access. The explicit deny policy is defence in
-- depth on top of the revoked table privileges below.
drop policy if exists "incubation_admin_users_select_none" on public.incubation_admin_users;
create policy "incubation_admin_users_select_none"
  on public.incubation_admin_users
  for select
  to authenticated
  using (false);

revoke all on public.incubation_admin_users from public, anon, authenticated;
grant select on public.incubation_admin_users to service_role;

-- ---------------------------------------------------------------------------
-- 2. Verified-account helper
--    SECURITY DEFINER because callers must not need SELECT on auth.users.
--    Anonymous accounts, unverified emails and subjectless JWTs fail.
-- ---------------------------------------------------------------------------
create or replace function public.incubation_is_verified_user()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $function$
  select exists (
    select 1
    from auth.users u
    where u.id = auth.uid()
      and u.email is not null
      and btrim(u.email) <> ''
      and u.email_confirmed_at is not null
      and u.is_anonymous is false
  )
  and coalesce(auth.jwt() ->> 'is_anonymous', 'false') = 'false';
$function$;

revoke all on function public.incubation_is_verified_user()
  from public, anon;
grant execute on function public.incubation_is_verified_user()
  to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 3. Admin scope check
--    'operations' is the higher scope and also satisfies 'catalog'. A
--    'catalog' grant alone never authorizes batch overrides.
-- ---------------------------------------------------------------------------
create or replace function public.incubation_is_admin(p_scope text default 'catalog')
returns boolean
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $function$
begin
  if p_scope is null or p_scope not in ('catalog', 'operations') then
    raise exception 'invalid_admin_scope';
  end if;

  if not public.incubation_is_verified_user() then
    return false;
  end if;

  return exists (
    select 1
    from public.incubation_admin_users a
    where a.user_id = auth.uid()
      and a.revoked_at is null
      and (
        a.scope = p_scope
        or (p_scope = 'catalog' and a.scope = 'operations')
      )
  );
end;
$function$;

revoke all on function public.incubation_is_admin(text)
  from public, anon, authenticated;
grant execute on function public.incubation_is_admin(text)
  to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 4. Deterministic settings version
--    md5 over all five values plus the row's updated_at, rendered in UTC so
--    the hash does not depend on the caller's TimeZone. The same row state
--    always produces the same token; any write produces a new one.
--    Internal helper: no client execute grant.
-- ---------------------------------------------------------------------------
create or replace function public.incubation_settings_version(
  p_target_temperature     numeric,
  p_target_humidity        numeric,
  p_incubation_days        integer,
  p_turning_interval_hours integer,
  p_lockdown_day           integer,
  p_updated_at             timestamptz
)
returns text
language sql
stable
set search_path = public, pg_temp
as $function$
  select md5(
    coalesce(p_target_temperature::text, '~') || '|' ||
    coalesce(p_target_humidity::text, '~') || '|' ||
    coalesce(p_incubation_days::text, '~') || '|' ||
    coalesce(p_turning_interval_hours::text, '~') || '|' ||
    coalesce(p_lockdown_day::text, '~') || '|' ||
    coalesce(to_char(p_updated_at at time zone 'utc',
                     'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'), '~')
  );
$function$;

revoke all on function public.incubation_settings_version(
  numeric, numeric, integer, integer, integer, timestamptz
) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 5. Extend the preset catalog (additive, nullable columns)
-- ---------------------------------------------------------------------------
alter table public.incubator_presets
  add column if not exists turning_interval_hours integer,
  add column if not exists lockdown_day integer,
  add column if not exists device_code text,
  add column if not exists updated_by uuid references auth.users (id),
  add column if not exists updated_at timestamptz not null default now();

-- Constraints are added separately so this migration is re-runnable and also
-- tolerates a catalog that already gained one of the columns manually.
do $preset_constraints$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.incubator_presets'::regclass
      and conname = 'incubator_presets_turning_interval_chk'
  ) then
    alter table public.incubator_presets
      add constraint incubator_presets_turning_interval_chk
      check (turning_interval_hours is null
             or turning_interval_hours between 1 and 24);
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.incubator_presets'::regclass
      and conname = 'incubator_presets_lockdown_day_chk'
  ) then
    alter table public.incubator_presets
      add constraint incubator_presets_lockdown_day_chk
      check (lockdown_day is null or lockdown_day between 1 and 60);
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.incubator_presets'::regclass
      and conname = 'incubator_presets_device_code_chk'
  ) then
    alter table public.incubator_presets
      add constraint incubator_presets_device_code_chk
      check (device_code is null or device_code ~ '^[A-Z0-9]{1,7}$');
  end if;
end
$preset_constraints$;

-- Case/space-insensitive uniqueness. Fail closed on pre-existing duplicates:
-- choosing a winner automatically would silently change reference data.
do $preset_preflight$
declare
  v_key text;
begin
  select lower(btrim(p.egg_type))
    into v_key
    from public.incubator_presets p
   where p.egg_type is null or btrim(p.egg_type) = ''
   limit 1;

  if found then
    raise exception
      'preset preflight failed: blank egg_type present; resolve manually before applying this migration';
  end if;

  select lower(btrim(p.egg_type))
    into v_key
    from public.incubator_presets p
   group by lower(btrim(p.egg_type))
  having count(*) > 1
   limit 1;

  if found then
    raise exception
      'preset preflight failed: duplicate egg_type "%" (case/space-insensitive); resolve manually before applying this migration',
      v_key;
  end if;
end
$preset_preflight$;

create unique index if not exists incubator_presets_egg_type_uidx
  on public.incubator_presets (lower(btrim(egg_type)));

-- Clients keep SELECT only; the catalog no longer carries any write or
-- sequence privilege for anon/authenticated.
revoke all on public.incubator_presets
  from public, anon, authenticated;
grant select on public.incubator_presets to authenticated;
grant all on public.incubator_presets to service_role;

do $preset_sequence$
begin
  if to_regclass('public.incubator_presets_id_seq') is not null then
    execute 'revoke all on sequence public.incubator_presets_id_seq from public, anon, authenticated';
    execute 'grant usage, select on sequence public.incubator_presets_id_seq to service_role';
  end if;
end
$preset_sequence$;

-- ---------------------------------------------------------------------------
-- 6. Admin preset upsert
--    Bounds are defensive server-side envelopes, not species advice:
--    temperature 20..45 C, humidity 20..90 %, incubation 2..60 days,
--    turning 1..24 h, lockdown before the hatch day, device code 1..7
--    uppercase alphanumerics. A reason of 10..500 characters is mandatory and
--    is written to the audit detail in the same transaction.
-- ---------------------------------------------------------------------------
create or replace function public.admin_upsert_incubator_preset(
  p_egg_type             text,
  p_target_temperature   numeric,
  p_target_humidity      numeric,
  p_incubation_days      integer,
  p_turning_interval_hours integer,
  p_lockdown_day         integer,
  p_device_code          text,
  p_reason               text
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
declare
  v_uid         uuid := auth.uid();
  v_egg_type    text := btrim(coalesce(p_egg_type, ''));
  v_device_code text := nullif(upper(btrim(coalesce(p_device_code, ''))), '');
  v_reason      text := btrim(coalesce(p_reason, ''));
  v_updated_at  timestamptz := now();
  v_version     text;
  v_preset      public.incubator_presets%rowtype;
begin
  if not public.incubation_is_admin('catalog') then
    raise exception 'not_authorized';
  end if;

  if char_length(v_reason) < 10 or char_length(v_reason) > 500 then
    raise exception 'invalid_reason';
  end if;

  if v_egg_type = '' or char_length(v_egg_type) > 40 then
    raise exception 'invalid_species';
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

  if p_incubation_days is null
     or p_incubation_days < 2
     or p_incubation_days > 60 then
    raise exception 'invalid_incubation_days';
  end if;

  if p_turning_interval_hours is null
     or p_turning_interval_hours < 1
     or p_turning_interval_hours > 24 then
    raise exception 'invalid_turning_interval';
  end if;

  if p_lockdown_day is null
     or p_lockdown_day < 1
     or p_lockdown_day >= p_incubation_days then
    raise exception 'invalid_lockdown_day';
  end if;

  if v_device_code is not null and v_device_code !~ '^[A-Z0-9]{1,7}$' then
    raise exception 'invalid_device_code';
  end if;

  v_version := public.incubation_settings_version(
    p_target_temperature,
    p_target_humidity,
    p_incubation_days,
    p_turning_interval_hours,
    p_lockdown_day,
    v_updated_at
  );

  insert into public.incubator_presets as p (
    egg_type,
    target_temperature,
    target_humidity,
    incubation_days,
    turning_interval_hours,
    lockdown_day,
    device_code,
    updated_by,
    updated_at
  ) values (
    v_egg_type,
    p_target_temperature,
    p_target_humidity,
    p_incubation_days,
    p_turning_interval_hours,
    p_lockdown_day,
    v_device_code,
    v_uid,
    v_updated_at
  )
  on conflict (lower(btrim(egg_type))) do update
    set egg_type               = excluded.egg_type,
        target_temperature     = excluded.target_temperature,
        target_humidity        = excluded.target_humidity,
        incubation_days        = excluded.incubation_days,
        turning_interval_hours = excluded.turning_interval_hours,
        lockdown_day           = excluded.lockdown_day,
        device_code            = excluded.device_code,
        updated_by             = excluded.updated_by,
        updated_at             = excluded.updated_at
  returning * into v_preset;

  perform public.incubation_write_audit(
    null,
    'preset_saved',
    null,
    jsonb_build_object(
      'preset_id', v_preset.id,
      'egg_type', v_preset.egg_type,
      'target_temperature', v_preset.target_temperature,
      'target_humidity', v_preset.target_humidity,
      'incubation_days', v_preset.incubation_days,
      'turning_interval_hours', v_preset.turning_interval_hours,
      'lockdown_day', v_preset.lockdown_day,
      'device_code', v_preset.device_code,
      'settings_version', v_version,
      'reason', v_reason
    )
  );

  return jsonb_build_object(
    'preset_id', v_preset.id,
    'egg_type', v_preset.egg_type,
    'target_temperature', v_preset.target_temperature,
    'target_humidity', v_preset.target_humidity,
    'incubation_days', v_preset.incubation_days,
    'turning_interval_hours', v_preset.turning_interval_hours,
    'lockdown_day', v_preset.lockdown_day,
    'device_code', v_preset.device_code,
    'settings_version', v_version,
    'updated_at', v_preset.updated_at
  );
end;
$function$;

revoke all on function public.admin_upsert_incubator_preset(
  text, numeric, numeric, integer, integer, integer, text, text
) from public, anon, authenticated;
grant execute on function public.admin_upsert_incubator_preset(
  text, numeric, numeric, integer, integer, integer, text, text
) to authenticated;

notify pgrst, 'reload schema';

commit;
