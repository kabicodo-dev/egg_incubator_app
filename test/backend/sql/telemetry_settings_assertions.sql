-- BEHAVIORAL SQL TESTS for admin-managed settings + device settings read.
-- Disposable local database only. Synthetic rows are fixtures, not evidence of
-- a hosted deployment, trust in a device, or a physical Start.
--
-- Run after:
--   shared_access_fixture.sql
--   20261107120000_shared_incubation_access.sql
--   shared_access_seed.sql
--   telemetry_settings_test_state.sql        (TEST per-batch emulation)
--   20261204000000_sec06_batch_scoped_sensor_readings.sql
--   20261208000000_hardware_ingest_v2.sql
--   20261210090000_incubation_admin_catalog.sql
--   20261210090100_per_batch_settings_on_active_settings.sql
--   20261210090200_device_settings_and_start.sql
--   20261210090300_seed_incubation_catalog.sql

create function public.test_assert(ok boolean, label text)
returns void language plpgsql as $$
begin
  if ok is distinct from true then
    raise exception 'assertion_failed: %', label;
  end if;
end;
$$;

create function public.test_expect_error(statement text, expected text)
returns void language plpgsql as $$
declare
  caught boolean := false;
begin
  begin
    execute statement;
  exception when others then
    caught := true;
    if position(expected in sqlerrm) = 0 then
      raise exception 'wrong_error: wanted %, got %', expected, sqlerrm;
    end if;
  end;
  if not caught then
    raise exception 'expected_error_not_raised: %', expected;
  end if;
end;
$$;

select set_config('request.jwt.claims', '{}', false);

-- Test-only emulation of the 6-parameter start_incubation already present on
-- TEST. The migrations neither replace nor drop it; this lets the local chain
-- assert that the new 8-parameter overload coexists with it. If the function
-- already exists (for example, if these assertions are ever run on a database
-- that has the real one), it is left untouched.
do $emulate$
begin
  if to_regprocedure('public.start_incubation(text,integer,timestamp,numeric,numeric,integer)') is null then
    execute $ddl$
      create function public.start_incubation(
        p_egg_type text,
        p_egg_quantity integer,
        p_start_date timestamp,
        p_target_temperature numeric,
        p_target_humidity numeric,
        p_incubation_days integer
      )
      returns jsonb
      language plpgsql
      security definer
      set search_path = public, pg_temp
      as $body$
      begin
        raise exception 'legacy 6-parameter start is not executed by this fixture';
      end;
      $body$
    $ddl$;
  end if;
end
$emulate$;

-- ---------------------------------------------------------------------------
-- 1. Structure, seed and privileges
-- ---------------------------------------------------------------------------
select public.test_assert(
  to_regclass('public.incubation_admin_users') is not null,
  'admin table exists');
select public.test_assert(
  to_regclass('public.incubation_batch_settings') is null,
  'no second settings table was created');
select public.test_assert(
  to_regprocedure('public.incubation_is_admin(text)') is not null,
  'admin scope helper exists');
select public.test_assert(
  to_regprocedure('public.incubation_settings_version(numeric,numeric,integer,integer,integer,timestamptz)') is not null,
  'settings version helper exists');
select public.test_assert(
  to_regprocedure('public.read_device_settings_v2(text,text,text,timestamptz)') is not null,
  'device settings RPC exists');
select public.test_assert(
  to_regprocedure('public.start_incubation(text,integer,timestamp,numeric,numeric,integer,integer,integer)') is not null,
  '8-parameter start RPC exists');
select public.test_assert(
  to_regprocedure('public.start_incubation(text,integer,timestamp,numeric,numeric,integer)') is not null,
  'existing 6-parameter start RPC preserved');
select public.test_assert(
  (select count(*) from pg_proc
    where pronamespace = 'public'::regnamespace
      and proname = 'start_incubation') = 2,
  'exactly two start_incubation overloads');
select public.test_assert(
  to_regprocedure('public.start_incubation(text,integer,timestamp,numeric,numeric,integer,integer)') is null,
  'no unintended 7-parameter start overload');
select public.test_assert(
  to_regprocedure('public.shared_save_batch_settings(bigint,numeric,numeric,integer,integer,integer,text)') is not null,
  'save settings RPC exists');
select public.test_assert(
  to_regprocedure('public.shared_get_batch_settings(bigint)') is not null,
  'get settings RPC exists');

select public.test_assert(
  exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and table_name = 'active_settings'
      and column_name in ('turning_interval_hours', 'lockdown_day', 'updated_by', 'updated_at')
    group by table_name
    having count(*) = 4),
  'active_settings gained the additive settings columns');
select public.test_assert(
  exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and table_name = 'incubator_presets'
      and column_name in ('turning_interval_hours', 'lockdown_day', 'device_code', 'updated_by', 'updated_at')
    group by table_name
    having count(*) = 5),
  'preset catalog gained the additive columns');
select public.test_assert(
  not exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and table_name = 'incubator_presets'
      and column_name = 'settings_version'),
  'settings_version is computed, not stored on presets');

select public.test_assert(
  exists (select 1 from pg_indexes
          where schemaname = 'public'
            and indexname = 'incubator_presets_egg_type_uidx'),
  'case-insensitive preset unique index exists');
select public.test_assert(
  exists (select 1 from pg_policies
          where schemaname = 'public'
            and tablename = 'active_settings'
            and policyname = 'active_settings_select_batch'),
  'batch-scoped active_settings SELECT policy exists');

select public.test_assert(
  not has_table_privilege('authenticated', 'public.incubation_admin_users', 'SELECT,INSERT,UPDATE,DELETE'),
  'admin table closed to clients');
select public.test_assert(
  not has_table_privilege('anon', 'public.incubation_admin_users', 'SELECT,INSERT,UPDATE,DELETE'),
  'admin table closed to anon');
select public.test_assert(
  has_table_privilege('authenticated', 'public.incubator_presets', 'SELECT'),
  'presets readable by authenticated');
select public.test_assert(
  not has_table_privilege('authenticated', 'public.incubator_presets', 'INSERT,UPDATE,DELETE,TRUNCATE'),
  'presets write-closed to authenticated');
select public.test_assert(
  has_table_privilege('authenticated', 'public.active_settings', 'SELECT'),
  'active_settings readable by authenticated');
select public.test_assert(
  not has_table_privilege('authenticated', 'public.active_settings', 'INSERT,UPDATE,DELETE,TRUNCATE'),
  'active_settings write-closed to authenticated');
select public.test_assert(
  not has_column_privilege('authenticated', 'public.active_settings', 'target_temperature', 'UPDATE'),
  'active_settings column update revoked');

select public.test_assert(
  has_function_privilege('authenticated',
    'public.admin_upsert_incubator_preset(text,numeric,numeric,integer,integer,integer,text,text)',
    'EXECUTE'),
  'preset RPC executable by authenticated');
select public.test_assert(
  not has_function_privilege('anon',
    'public.admin_upsert_incubator_preset(text,numeric,numeric,integer,integer,integer,text,text)',
    'EXECUTE'),
  'preset RPC closed to anon');
select public.test_assert(
  has_function_privilege('authenticated',
    'public.shared_save_batch_settings(bigint,numeric,numeric,integer,integer,integer,text)',
    'EXECUTE'),
  'save settings RPC executable by authenticated');
select public.test_assert(
  not has_function_privilege('anon',
    'public.shared_save_batch_settings(bigint,numeric,numeric,integer,integer,integer,text)',
    'EXECUTE'),
  'save settings RPC closed to anon');
select public.test_assert(
  has_function_privilege('authenticated',
    'public.start_incubation(text,integer,timestamp,numeric,numeric,integer,integer,integer)',
    'EXECUTE'),
  '8-parameter start RPC executable by authenticated');
select public.test_assert(
  not has_function_privilege('anon',
    'public.start_incubation(text,integer,timestamp,numeric,numeric,integer,integer,integer)',
    'EXECUTE'),
  '8-parameter start RPC closed to anon');
select public.test_assert(
  has_function_privilege('service_role',
    'public.read_device_settings_v2(text,text,text,timestamptz)',
    'EXECUTE'),
  'device settings RPC executable by service_role');
select public.test_assert(
  not has_function_privilege('authenticated',
    'public.read_device_settings_v2(text,text,text,timestamptz)',
    'EXECUTE'),
  'device settings RPC closed to authenticated');
select public.test_assert(
  not has_function_privilege('anon',
    'public.read_device_settings_v2(text,text,text,timestamptz)',
    'EXECUTE'),
  'device settings RPC closed to anon');

-- Seed content: three approved profiles with the cited values.
select public.test_assert(
  (select count(*) from public.incubator_presets) = 3,
  'preset seed inserted three rows');
select public.test_assert(
  (select target_temperature = 37.5
          and target_humidity = 55
          and incubation_days = 21
          and turning_interval_hours = 4
          and lockdown_day = 18
     from public.incubator_presets
    where lower(btrim(egg_type)) = 'chicken'),
  'chicken seed values');
select public.test_assert(
  (select target_temperature = 37.5
          and target_humidity = 65
          and incubation_days = 28
          and turning_interval_hours = 4
          and lockdown_day = 25
     from public.incubator_presets
    where lower(btrim(egg_type)) = 'duck'),
  'duck seed values');
select public.test_assert(
  (select target_temperature = 37.5
          and target_humidity = 58
          and incubation_days = 18
          and turning_interval_hours = 4
          and lockdown_day = 15
     from public.incubator_presets
    where lower(btrim(egg_type)) = 'quail'),
  'quail seed values');
select public.test_assert(
  (select count(*) from public.incubation_admin_users) = 0,
  'conditional TEST admin seed skips a missing auth account');

-- ---------------------------------------------------------------------------
-- 2. Synthetic admin grants (server-side rows, never client-created)
-- ---------------------------------------------------------------------------
insert into auth.users values
  ('00000000-0000-0000-0000-000000000007', 'catalog-admin@example.invalid', now(), false),
  ('00000000-0000-0000-0000-000000000008', 'ops-admin@example.invalid', now(), false);

insert into public.incubation_admin_users (user_id, scope, granted_by) values
  ('00000000-0000-0000-0000-000000000007', 'catalog', '00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-000000000008', 'operations', '00000000-0000-0000-0000-000000000001');

set role authenticated;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000007"}', false);
select public.test_assert(public.incubation_is_admin('catalog'), 'catalog admin granted');
select public.test_assert(not public.incubation_is_admin('operations'), 'catalog is not operations');
select public.test_expect_error(
  $$select public.incubation_is_admin('bogus')$$, 'invalid_admin_scope');
select public.test_expect_error(
  $$select * from public.incubation_admin_users$$, 'permission denied');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000008"}', false);
select public.test_assert(public.incubation_is_admin('catalog'), 'operations includes catalog');
select public.test_assert(public.incubation_is_admin('operations'), 'operations admin granted');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000001"}', false);
select public.test_assert(not public.incubation_is_admin('catalog'), 'owner without grant is not admin');
select public.test_expect_error(
  $$select public.admin_upsert_incubator_preset('Chicken',37.5,55,21,4,18,'CHK01','review fixture reason')$$,
  'not_authorized');

-- ---------------------------------------------------------------------------
-- 3. Admin preset upsert
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000007"}', false);

create temporary table preset_response as
select public.admin_upsert_incubator_preset(
  'Chicken', 37.5, 55, 21, 4, 18, 'CHK01', 'Initial catalog setup'
) as body;

select public.test_assert(
  (select body->>'egg_type' from preset_response) = 'Chicken',
  'preset response egg type');
select public.test_assert(
  (select body->>'settings_version' from preset_response) ~ '^[0-9a-f]{32}$',
  'preset response carries a version');
select public.test_assert(
  (select target_temperature = 37.5
          and target_humidity = 55
          and incubation_days = 21
          and turning_interval_hours = 4
          and lockdown_day = 18
          and device_code = 'CHK01'
     from public.incubator_presets
    where lower(btrim(egg_type)) = 'chicken'),
  'admin preset saved');

reset role;

-- Audit rows are owner-scoped for authenticated callers; read them as the
-- migration owner instead.
select public.test_assert(
  (select count(*) from public.incubation_access_audit
    where action = 'preset_saved'
      and session_id is null
      and detail->>'reason' = 'Initial catalog setup') = 1,
  'preset save audited with the reason');

-- The returned version must equal the hash of the stored row state.
select public.test_assert(
  (select (body->>'settings_version')
     from preset_response) =
  (select public.incubation_settings_version(
            target_temperature, target_humidity, incubation_days,
            turning_interval_hours, lockdown_day, updated_at)
     from public.incubator_presets
    where lower(btrim(egg_type)) = 'chicken'),
  'preset settings_version is deterministic');

set role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000007"}', false);

-- Case/space-insensitive upsert updates the same catalog row.
select public.admin_upsert_incubator_preset(
  '  chicken ', 37.6, 56, 21, 4, 18, 'CHK02', 'Correct the catalog values');
select public.test_assert(
  (select count(*) from public.incubator_presets
    where lower(btrim(egg_type)) = 'chicken') = 1,
  'case-insensitive upsert keeps one row');
select public.test_assert(
  (select device_code = 'CHK02'
     from public.incubator_presets
    where lower(btrim(egg_type)) = 'chicken'),
  'admin preset updated');

select public.test_expect_error(
  $$select public.admin_upsert_incubator_preset('Duck',99,55,28,4,25,'DCK01','review fixture reason')$$,
  'invalid_temperature');
select public.test_expect_error(
  $$select public.admin_upsert_incubator_preset('Duck',37.5,5,28,4,25,'DCK01','review fixture reason')$$,
  'invalid_humidity');
select public.test_expect_error(
  $$select public.admin_upsert_incubator_preset('Duck',37.5,55,0,4,25,'DCK01','review fixture reason')$$,
  'invalid_incubation_days');
select public.test_expect_error(
  $$select public.admin_upsert_incubator_preset('Duck',37.5,55,28,0,25,'DCK01','review fixture reason')$$,
  'invalid_turning_interval');
select public.test_expect_error(
  $$select public.admin_upsert_incubator_preset('Duck',37.5,55,28,4,28,'DCK01','review fixture reason')$$,
  'invalid_lockdown_day');
select public.test_expect_error(
  $$select public.admin_upsert_incubator_preset('Duck',37.5,55,28,4,25,'bad code','review fixture reason')$$,
  'invalid_device_code');
select public.test_expect_error(
  $$select public.admin_upsert_incubator_preset('',37.5,55,28,4,25,'DCK01','review fixture reason')$$,
  'invalid_species');
select public.test_expect_error(
  $$select public.admin_upsert_incubator_preset('Duck',37.5,55,28,4,25,'DCK01','short')$$,
  'invalid_reason');
select public.test_expect_error(
  $$update public.incubator_presets set target_temperature = 1 where egg_type = 'Chicken'$$,
  'permission denied');

-- Operations scope also satisfies the catalog check.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000008"}', false);
select public.admin_upsert_incubator_preset(
  'Duck', 37.5, 60, 28, 4, 25, 'DCK01', 'Add the duck catalog profile');

reset role;

-- Duplicate catalog identity is blocked by the expression index, even for a
-- privileged writer.
select public.test_expect_error(
  $$insert into public.incubator_presets (egg_type) values ('CHICKEN')$$,
  'duplicate key');

set role authenticated;

-- ---------------------------------------------------------------------------
-- 4. Batch settings authorization (active_settings)
-- ---------------------------------------------------------------------------
-- Monitor of session 1: may read, may not write.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000002"}', false);
select public.test_expect_error(
  $$select public.shared_save_batch_settings(1,37.5,55,21,4,18,'review fixture reason')$$,
  'not_authorized');
select public.test_assert(
  (select public.shared_get_batch_settings(1)->>'settings_source') = 'species_preset',
  'monitor reads the preset fallback');
select public.test_assert(
  (select public.shared_get_batch_settings(1)->>'settings_version')
    ~ '^[0-9a-f]{32}$',
  'monitor reads the settings version');

-- Stranger, anonymous and unverified accounts are refused.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000003"}', false);
select public.test_expect_error(
  $$select public.shared_get_batch_settings(1)$$, 'not_authorized');
select public.test_expect_error(
  $$select public.shared_save_batch_settings(1,37.5,55,21,4,18,'review fixture reason')$$,
  'not_authorized');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000005"}', false);
select public.test_expect_error(
  $$select public.shared_save_batch_settings(1,37.5,55,21,4,18,'review fixture reason')$$,
  'not_authorized');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000004"}', false);
select public.test_expect_error(
  $$select public.shared_save_batch_settings(1,37.5,55,21,4,18,'review fixture reason')$$,
  'not_authorized');

select set_config('request.jwt.claims', '{}', false);
select public.test_expect_error(
  $$select public.shared_save_batch_settings(1,37.5,55,21,4,18,'review fixture reason')$$,
  'not_authorized');

-- Catalog admin cannot override a batch it does not own.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000007"}', false);
select public.test_expect_error(
  $$select public.shared_save_batch_settings(1,37.5,55,21,4,18,'review fixture reason')$$,
  'not_authorized');
select public.test_expect_error(
  $$select public.shared_get_batch_settings(1)$$, 'not_authorized');

-- Operations admin may override an owned Active batch. A motive is mandatory.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000008"}', false);
select public.test_expect_error(
  $$select public.shared_save_batch_settings(1,38,60,22,6,19,'short')$$,
  'invalid_reason');
select public.shared_save_batch_settings(
  1, 38, 60, 22, 6, 19, 'Operations override for review');

reset role;

select public.test_assert(
  (select count(*) from public.active_settings where session_id = 1) = 1,
  'admin override inserted one scoped row');
select public.test_assert(
  (select owner_user_id = '00000000-0000-0000-0000-000000000001'
     from public.active_settings where session_id = 1),
  'admin override keeps the session owner, not the admin');
select public.test_assert(
  (select target_temperature = 38 and incubation_days = 22
     from public.active_settings where session_id = 1),
  'operations admin override stored');

set role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000008"}', false);
select public.test_assert(
  (select public.shared_get_batch_settings(1)->>'settings_source') = 'batch_override',
  'override takes precedence');

-- Owner may save its own batch; the update reuses the same row.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000001"}', false);
select public.shared_save_batch_settings(
  1, 37.5, 55, 21, 4, 18, 'Owner correction for review');
select public.test_assert(
  (select count(*) from public.active_settings where session_id = 1) = 1,
  'owner save updates, does not duplicate');
select public.test_assert(
  (select target_temperature = 37.5 and target_humidity = 55
     from public.active_settings where session_id = 1),
  'owner override stored');
select public.test_assert(
  (select (public.shared_get_batch_settings(1)->>'target_temperature')::numeric) = 37.5,
  'owner reads its override');
select public.test_assert(
  not exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and table_name = 'active_settings'
      and column_name = 'settings_version'),
  'no stored version column on active_settings');

-- Completed batches are frozen.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000008"}', false);
select public.test_expect_error(
  $$select public.shared_save_batch_settings(2,37.5,55,21,4,18,'review fixture reason')$$,
  'invalid_state');
select public.test_expect_error(
  $$select public.shared_save_batch_settings(999,37.5,55,21,4,18,'review fixture reason')$$,
  'not_found');

-- Invalid ranges are refused for owner and admin alike.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000001"}', false);
select public.test_expect_error(
  $$select public.shared_save_batch_settings(1,99,55,21,4,18,'review fixture reason')$$,
  'invalid_settings');
select public.test_expect_error(
  $$select public.shared_save_batch_settings(1,37.5,5,21,4,18,'review fixture reason')$$,
  'invalid_settings');
select public.test_expect_error(
  $$select public.shared_save_batch_settings(1,37.5,55,0,4,18,'review fixture reason')$$,
  'invalid_settings');
select public.test_expect_error(
  $$select public.shared_save_batch_settings(1,37.5,55,21,0,18,'review fixture reason')$$,
  'invalid_settings');
select public.test_expect_error(
  $$select public.shared_save_batch_settings(1,37.5,55,21,4,21,'review fixture reason')$$,
  'invalid_settings');
select public.test_expect_error(
  $$select public.shared_save_batch_settings(1,'NaN'::numeric,55,21,4,18,'review fixture reason')$$,
  'invalid_settings');
select public.test_expect_error(
  $$select public.shared_save_batch_settings(1,37.5,55,21,4,18,'short')$$,
  'invalid_reason');
select public.test_expect_error(
  $$insert into public.active_settings(session_id,egg_type) values(1,'Chicken')$$,
  'permission denied');
select public.test_expect_error(
  $$update public.active_settings set target_temperature = 99 where session_id = 1$$,
  'permission denied');
select public.test_expect_error(
  $$delete from public.active_settings where session_id = 1$$,
  'permission denied');

reset role;

-- Audit rows are owner-scoped for authenticated callers; read as the owner.
select public.test_assert(
  exists (select 1 from public.incubation_access_audit
           where session_id = 1
             and action = 'batch_settings_saved'
             and (detail->>'via_admin')::boolean is true
             and detail->>'reason' = 'Operations override for review'),
  'admin override audited with the reason');

-- The legacy unlinked settings row is preserved untouched.
select public.test_assert(
  (select count(*) from public.active_settings) = 2,
  'legacy settings row plus one scoped row');
select public.test_assert(
  (select session_id is null
          and target_temperature = 37.5
          and target_humidity = 55
          and incubation_days = 21
     from public.active_settings where id = 1),
  'legacy active_settings row preserved and unlinked');

-- ---------------------------------------------------------------------------
-- 5. Device authentication, replay and response secrecy
-- ---------------------------------------------------------------------------
insert into public.trusted_devices (device_id, hardware_key_hash, enabled) values
  ('smarthatch-test-device',
   encode(extensions.digest(repeat('a',64),'sha256'),'hex'), true),
  ('smarthatch-disabled-device',
   encode(extensions.digest(repeat('b',64),'sha256'),'hex'), false),
  ('smarthatch-unlinked-device',
   encode(extensions.digest(repeat('c',64),'sha256'),'hex'), true),
  ('smarthatch-completed-device',
   encode(extensions.digest(repeat('d',64),'sha256'),'hex'), true);

insert into public.device_batch_links (device_id, session_id, authorized_by)
select d.id, 1, '00000000-0000-0000-0000-000000000001'
from public.trusted_devices d where d.device_id = 'smarthatch-test-device';

insert into public.device_batch_links (device_id, session_id, authorized_by)
select d.id, 2, '00000000-0000-0000-0000-000000000001'
from public.trusted_devices d where d.device_id = 'smarthatch-completed-device';

set role service_role;

select public.test_expect_error(
  $$select public.read_device_settings_v2('bad id',repeat('a',64),'a1b2c3d4e5f6a7b8',now())$$,
  'invalid_device_id');
select public.test_expect_error(
  $$select public.read_device_settings_v2('smarthatch-test-device',repeat('f',64),'a1b2c3d4e5f6a7b8',now())$$,
  'authentication_failed');
select public.test_expect_error(
  $$select public.read_device_settings_v2('smarthatch-disabled-device',repeat('b',64),'a1b2c3d4e5f6a7b8',now())$$,
  'device_disabled');
select public.test_expect_error(
  $$select public.read_device_settings_v2('smarthatch-unlinked-device',repeat('c',64),'a1b2c3d4e5f6a7b8',now())$$,
  'forbidden');
select public.test_expect_error(
  $$select public.read_device_settings_v2('smarthatch-completed-device',repeat('d',64),'a1b2c3d4e5f6a7b8',now())$$,
  'session_not_active');
select public.test_expect_error(
  $$select public.read_device_settings_v2('smarthatch-test-device',repeat('a',64),'xyz',now())$$,
  'invalid_nonce');
select public.test_expect_error(
  $$select public.read_device_settings_v2('smarthatch-test-device',repeat('a',64),'a1b2c3d4e5f6a7b8',null)$$,
  'replay_window');
select public.test_expect_error(
  $$select public.read_device_settings_v2('smarthatch-test-device',repeat('a',64),'e1b2c3d4e5f6a7b8',now()-interval '1 hour')$$,
  'replay_window');

create temporary table device_settings_response as
select public.read_device_settings_v2(
  'smarthatch-test-device', repeat('a',64), 'a1b2c3d4e5f6a7b8', now()
) as body;

select public.test_assert(
  (select (body->>'api_version')::int from device_settings_response) = 2,
  'device api_version 2');
select public.test_assert(
  (select body->>'batch_id' from device_settings_response) = '1',
  'batch id is a decimal string');
select public.test_assert(
  (select body->>'batch_status' from device_settings_response) = 'Active',
  'batch status reported');
select public.test_assert(
  (select (body->>'target_temperature')::numeric from device_settings_response) = 37.5,
  'override precedence in device read');
select public.test_assert(
  (select (body->>'turning_interval_hours')::int from device_settings_response) = 4,
  'turning interval returned');
select public.test_assert(
  (select (body->>'lockdown_day')::int from device_settings_response) = 18,
  'lockdown day returned');
select public.test_assert(
  (select body->>'settings_source' from device_settings_response) = 'batch_override',
  'settings source batch_override');
select public.test_assert(
  (select body->>'settings_version' from device_settings_response) ~ '^[0-9a-f]{32}$',
  'device settings_version format');
select public.test_assert(
  (select body->>'profile_code' from device_settings_response) = 'CHK02'
  and (select (body->>'profile_code_valid')::boolean from device_settings_response),
  'profile code from catalog');
select public.test_assert(
  (select body->>'start_date' from device_settings_response)
    = to_char((select start_date from public.incubator_sessions where id = 1), 'YYYY-MM-DD'),
  'start date is YYYY-MM-DD');
select public.test_assert(
  (select (body->>'poll_after_seconds')::int from device_settings_response) = 60,
  'poll interval');
select public.test_assert(
  (select body->>'server_time' from device_settings_response)
    ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3}Z$',
  'server time is UTC ISO-8601');
select public.test_assert(
  not ((select body from device_settings_response)
       ?| array['hardware_key_hash','hardware_key','owner_user_id','user_id','device_uuid','nonce']),
  'device response has no secret or owner keys');
select public.test_assert(
  strpos((select body::text from device_settings_response), repeat('a',64)) = 0,
  'device key is not echoed');
select public.test_assert(
  strpos((select body::text from device_settings_response),
         '00000000-0000-0000-0000-000000000001') = 0,
  'owner id is not exposed');
select public.test_assert(
  strpos((select body::text from device_settings_response),
         (select id::text from public.trusted_devices
           where device_id = 'smarthatch-test-device')) = 0,
  'internal device uuid is not exposed');
select public.test_assert(
  strpos((select body::text from device_settings_response), 'a1b2c3d4e5f6a7b8') = 0,
  'nonce is not echoed');

-- The same settings must produce the same version on the next poll.
create temporary table device_repeat_response as
select public.read_device_settings_v2(
  'smarthatch-test-device', repeat('a',64), 'f1b2c3d4e5f6a7b8', now()
) as body;
select public.test_assert(
  (select body->>'settings_version' from device_repeat_response)
    = (select body->>'settings_version' from device_settings_response),
  'settings_version is stable across identical polls');

select public.test_expect_error(
  $$select public.read_device_settings_v2('smarthatch-test-device',repeat('a',64),'a1b2c3d4e5f6a7b8',now())$$,
  'replay');

reset role;

select public.test_assert(
  (select (body->>'settings_version') from device_settings_response)
    = (select public.incubation_settings_version(
              target_temperature, target_humidity, incubation_days,
              turning_interval_hours, lockdown_day, updated_at)
         from public.active_settings where session_id = 1),
  'device settings_version is the row hash');

-- Preset fallback when the batch has no settings row.
delete from public.active_settings where session_id = 1;

set role service_role;
create temporary table device_preset_response as
select public.read_device_settings_v2(
  'smarthatch-test-device', repeat('a',64), 'b1b2c3d4e5f6a7b8', now()
) as body;
select public.test_assert(
  (select body->>'settings_source' from device_preset_response) = 'species_preset',
  'preset fallback source');
select public.test_assert(
  (select (body->>'target_temperature')::numeric from device_preset_response) = 37.6,
  'preset fallback value');
select public.test_assert(
  (select body->>'settings_version' from device_preset_response) ~ '^[0-9a-f]{32}$'
  and (select body->>'settings_version' from device_preset_response)
      <> (select body->>'settings_version' from device_settings_response),
  'settings_version changes with the effective settings');
reset role;

-- Derived profile code when the catalog has no device_code.
update public.incubator_presets set device_code = null
where lower(btrim(egg_type)) = 'chicken';

set role service_role;
create temporary table device_derived_response as
select public.read_device_settings_v2(
  'smarthatch-test-device', repeat('a',64), 'c1b2c3d4e5f6a7b8', now()
) as body;
select public.test_assert(
  (select body->>'profile_code' from device_derived_response) = 'CHICKEN'
  and (select (body->>'profile_code_valid')::boolean from device_derived_response),
  'derived profile code from egg type');
reset role;

-- A derived code longer than 7 characters is reported invalid, not truncated.
update public.incubator_sessions set egg_type = 'Guinea Fowl' where id = 1;

set role service_role;
create temporary table device_invalid_profile_response as
select public.read_device_settings_v2(
  'smarthatch-test-device', repeat('a',64), 'd1b2c3d4e5f6a7b8', now()
) as body;
select public.test_assert(
  (select body->>'profile_code' from device_invalid_profile_response) is null
  and (select (body->>'profile_code_valid')::boolean from device_invalid_profile_response) is false,
  'overlong profile code is invalid');
select public.test_assert(
  (select body->>'settings_source' from device_invalid_profile_response) = 'none',
  'no matching preset reported as none');
reset role;

update public.incubator_sessions set egg_type = 'Chicken' where id = 1;

-- ---------------------------------------------------------------------------
-- 6. Atomic Start (8-parameter overload)
-- ---------------------------------------------------------------------------
set role authenticated;
select set_config('request.jwt.claims', '{}', false);
select public.test_expect_error(
  $$select public.start_incubation('Chicken',6,now()::timestamp,37.5,55,21,null,null)$$,
  'not_authorized');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000004"}', false);
select public.test_expect_error(
  $$select public.start_incubation('Chicken',6,now()::timestamp,37.5,55,21,null,null)$$,
  'not_authorized');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000001"}', false);

-- Session 1 is still Active for this owner: no second batch, no partial rows.
select public.test_expect_error(
  $$select public.start_incubation('Chicken',6,now()::timestamp,37.5,55,21,4,18)$$,
  'active_batch_exists');
select public.test_assert(
  (select count(*) from public.incubator_sessions) = 2,
  'no session created when the caller already has an Active batch');
select public.test_assert(
  (select count(*) from public.active_settings where session_id is not null) = 0,
  'no settings created when the caller already has an Active batch');

-- Direct insert remains revoked; the RPC is the supported path.
select public.test_expect_error(
  $$insert into public.incubator_sessions
    (egg_type,start_date,egg_quantity,temperature,status,owner_user_id)
    values('Chicken',now(),6,37.5,'Active',auth.uid())$$,
  'permission denied');

reset role;
update public.incubator_sessions
   set status = 'Completed', end_date = now(), eggs_hatched = 0
 where id = 1;
set role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000001"}', false);

select public.test_expect_error(
  $$select public.start_incubation('',6,now()::timestamp,37.5,55,21,4,18)$$,
  'invalid_species');
select public.test_expect_error(
  $$select public.start_incubation('Chicken',0,now()::timestamp,37.5,55,21,4,18)$$,
  'invalid_quantity');
select public.test_expect_error(
  $$select public.start_incubation('Chicken',25,now()::timestamp,37.5,55,21,4,18)$$,
  'invalid_quantity');
select public.test_expect_error(
  $$select public.start_incubation('Chicken',6,now()::timestamp,99,55,21,4,18)$$,
  'invalid_temperature');
select public.test_expect_error(
  $$select public.start_incubation('Chicken',6,now()::timestamp,37.5,5,21,4,18)$$,
  'invalid_humidity');
select public.test_expect_error(
  $$select public.start_incubation('Chicken',6,now()::timestamp,37.5,55,0,4,18)$$,
  'invalid_incubation_days');
select public.test_expect_error(
  $$select public.start_incubation('Chicken',6,now()::timestamp,37.5,55,21,4,21)$$,
  'invalid_lockdown_day');
select public.test_expect_error(
  $$select public.start_incubation('Chicken',6,(now()+interval '1 day')::timestamp,37.5,55,21,4,18)$$,
  'invalid_start_date');
select public.test_expect_error(
  $$select public.start_incubation('Chicken',6,now()::timestamp,'NaN'::numeric,55,21,4,18)$$,
  'invalid_temperature');

create temporary table start_response as
select public.start_incubation(
  'Chicken', 24, now()::timestamp, 37.5, 55, 21, null, null
) as body;

select public.test_assert(
  (select body->>'status' from start_response) = 'Active',
  'start returns Active');
select public.test_assert(
  (select (body->>'session_id')::bigint from start_response)
    = (select id from public.incubator_sessions where owner_user_id = auth.uid() and status = 'Active'),
  'start response matches the new session');
select public.test_assert(
  (select count(*) from public.incubator_sessions) = 3,
  'start created exactly one session');
select public.test_assert(
  (select count(*) from public.incubator_sessions where status = 'Active') = 1,
  'one Active batch after start');
select public.test_assert(
  (select owner_user_id = '00000000-0000-0000-0000-000000000001'
     from public.incubator_sessions where status = 'Active'),
  'new session owned by the caller');
select public.test_assert(
  exists (
    select 1
    from public.incubation_ownership o
    join public.incubator_sessions s on s.id = o.session_id
    where s.status = 'Active'
      and o.owner_user_id = '00000000-0000-0000-0000-000000000001'),
  'ownership row created by start');
select public.test_assert(
  exists (
    select 1
    from public.active_settings a
    join public.incubator_sessions s on s.id = a.session_id
    where s.status = 'Active'
      and a.owner_user_id = '00000000-0000-0000-0000-000000000001'
      and a.target_temperature = 37.5
      and a.target_humidity = 55
      and a.incubation_days = 21
      and a.turning_interval_hours = 4
      and a.lockdown_day = 18),
  'settings row created atomically with preset fallback');
select public.test_assert(
  (select count(*) from public.incubation_access_audit
    where action = 'batch_started') = 1,
  'start audited');
select public.test_assert(
  (select (body->>'settings_version') from start_response)
    = (select public.shared_get_batch_settings(
                (select id from public.incubator_sessions
                  where owner_user_id = auth.uid() and status = 'Active')
              )->>'settings_version'),
  'start settings_version matches the stored row');
select public.test_assert(
  (select (body->>'settings_version') from start_response) ~ '^[0-9a-f]{32}$',
  'start settings_version format');
select public.test_assert(
  (select (body->>'turning_interval_hours')::int from start_response) = 4
  and (select (body->>'lockdown_day')::int from start_response) = 18,
  'start reports the preset fallback values');

select public.test_expect_error(
  $$select public.start_incubation('Chicken',6,now()::timestamp,37.5,55,21,4,18)$$,
  'active_batch_exists');

reset role;

select 'PASS: telemetry settings and atomic start SQL assertions' as result;
