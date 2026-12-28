-- ============================================================================
-- READ-ONLY preflight / verification for the incubation settings backend
-- ============================================================================
-- Checks table, column, function, policy, index and grant existence plus
-- preset seed rows and key duplicates. It performs SELECTs only: no
-- INSERT/UPDATE/DELETE, no DDL, no SET, no temporary objects, no functions
-- created.
--
-- Run before applying 20261210090000 / 090100 / 090200 / 090300 to see what
-- is missing, and again afterwards. Expected status is PASS on every schema /
-- grant row after applying; before applying, the new functions, columns,
-- policies and the preset seed are expected FAIL/INFO. Preset duplicate/blank
-- rows are FAIL rows whenever present.
--
-- Verified TEST baseline this expects (2026-12-10): active_settings already
-- has session_id and owner_user_id; incubator_presets is empty with base
-- columns only; the 6-parameter start_incubation already exists.
--
-- This does not prove hosted application, deployment or device operation.
-- ============================================================================

-- 1. Tables -----------------------------------------------------------------
select 'table' as kind,
       t.name as object_name,
       to_regclass('public.' || t.name) is not null as present,
       case when t.name = 'incubation_batch_settings'
            then case when to_regclass('public.' || t.name) is null
                      then 'PASS' else 'FAIL' end
            else case when to_regclass('public.' || t.name) is not null
                      then 'PASS' else 'FAIL' end
       end as status
from (values
  ('active_settings'),
  ('incubator_presets'),
  ('incubator_sessions'),
  ('incubation_ownership'),
  ('incubation_admin_users'),
  ('incubation_batch_settings'),
  ('trusted_devices'),
  ('device_batch_links'),
  ('ingest_nonces')
) as t(name)
order by t.name;

-- 2. Columns ----------------------------------------------------------------
with expected(table_name, column_name) as (values
  ('active_settings', 'session_id'),
  ('active_settings', 'owner_user_id'),
  ('active_settings', 'turning_interval_hours'),
  ('active_settings', 'lockdown_day'),
  ('active_settings', 'updated_by'),
  ('active_settings', 'updated_at'),
  ('incubation_admin_users', 'user_id'),
  ('incubation_admin_users', 'scope'),
  ('incubation_admin_users', 'granted_by'),
  ('incubation_admin_users', 'granted_at'),
  ('incubation_admin_users', 'revoked_at'),
  ('incubation_admin_users', 'revoked_by'),
  ('incubator_presets', 'turning_interval_hours'),
  ('incubator_presets', 'lockdown_day'),
  ('incubator_presets', 'device_code'),
  ('incubator_presets', 'updated_by'),
  ('incubator_presets', 'updated_at')
)
select 'column' as kind,
       e.table_name || '.' || e.column_name as object_name,
       c.column_name is not null as present,
       case when c.column_name is not null then 'PASS' else 'FAIL' end as status
from expected e
left join information_schema.columns c
  on c.table_schema = 'public'
 and c.table_name = e.table_name
 and c.column_name = e.column_name
order by object_name;

-- 3. Functions --------------------------------------------------------------
with expected(signature) as (values
  ('public.incubation_is_verified_user()'),
  ('public.incubation_is_admin(text)'),
  ('public.incubation_settings_version(numeric,numeric,integer,integer,integer,timestamptz)'),
  ('public.incubation_effective_settings(bigint)'),
  ('public.admin_upsert_incubator_preset(text,numeric,numeric,integer,integer,integer,text,text)'),
  ('public.shared_save_batch_settings(bigint,numeric,numeric,integer,integer,integer,text)'),
  ('public.shared_get_batch_settings(bigint)'),
  ('public.start_incubation(text,integer,timestamp,numeric,numeric,integer)'),
  ('public.start_incubation(text,integer,timestamp,numeric,numeric,integer,integer,integer)'),
  ('public.read_device_settings_v2(text,text,text,timestamptz)')
)
select 'function' as kind,
       e.signature as object_name,
       to_regprocedure(e.signature) is not null as present,
       case when to_regprocedure(e.signature) is not null
            then 'PASS' else 'FAIL' end as status
from expected e
order by e.signature;

-- The 4-argument review-draft overload must not exist next to the adopted one.
select 'function' as kind,
       'public.shared_save_batch_settings(bigint,numeric,numeric,integer) [review draft]' as object_name,
       to_regprocedure('public.shared_save_batch_settings(bigint,numeric,numeric,integer)') is not null as present,
       case when to_regprocedure('public.shared_save_batch_settings(bigint,numeric,numeric,integer)') is null
            then 'PASS' else 'FAIL' end as status;

-- 4. Policies ---------------------------------------------------------------
with expected(table_name, policy_name) as (values
  ('incubation_admin_users', 'incubation_admin_users_select_none'),
  ('active_settings', 'active_settings_select_batch')
)
select 'policy' as kind,
       e.table_name || '.' || e.policy_name as object_name,
       p.policyname is not null as present,
       case when p.policyname is not null then 'PASS' else 'FAIL' end as status
from expected e
left join pg_policies p
  on p.schemaname = 'public'
 and p.tablename = e.table_name
 and p.policyname = e.policy_name
order by object_name;

-- No client write policy may exist on active_settings.
select 'policy' as kind,
       'active_settings write policies (must be none)' as object_name,
       count(*) as present,
       case when count(*) = 0 then 'PASS' else 'FAIL' end as status
from pg_policies
where schemaname = 'public'
  and tablename = 'active_settings'
  and cmd in ('INSERT', 'UPDATE', 'DELETE', 'ALL');

-- 5. Indexes ----------------------------------------------------------------
with expected(index_name) as (values
  ('incubator_presets_egg_type_uidx'),
  ('active_settings_session_uidx'),
  ('device_batch_links_one_active_per_device_idx')
)
select 'index' as kind,
       e.index_name as object_name,
       i.indexname is not null as present,
       case when i.indexname is not null then 'PASS' else 'FAIL' end as status
from expected e
left join pg_indexes i
  on i.schemaname = 'public'
 and i.indexname = e.index_name
order by e.index_name;

-- 6. Preset seed and key duplicates -----------------------------------------
-- Informational: values the seed migration should provide.
select 'seed' as kind,
       'incubator_presets rows' as object_name,
       count(*) as present,
       'INFO' as status
from public.incubator_presets;

select 'seed' as kind,
       'chicken/duck/quail rows' as object_name,
       count(*) as present,
       case when count(*) = 3 then 'PASS' else 'FAIL' end as status
from public.incubator_presets
where lower(btrim(egg_type)) in ('chicken', 'duck', 'quail');

-- Informational: the TEST operator grant after 20261210090300.
select 'seed' as kind,
       'incubation_admin_users rows' as object_name,
       count(*) as present,
       'INFO' as status
from public.incubation_admin_users;

-- Case/space-insensitive duplicates block the unique index and require manual
-- review; this script does not choose a winner or modify data.
select 'preset_duplicate_key' as kind,
       lower(btrim(egg_type)) as object_name,
       count(*) as present,
       'FAIL' as status
from public.incubator_presets
group by lower(btrim(egg_type))
having count(*) > 1;

select 'preset_blank_key' as kind,
       'incubator_presets.egg_type' as object_name,
       count(*) as present,
       case when count(*) = 0 then 'PASS' else 'FAIL' end as status
from public.incubator_presets
where egg_type is null or btrim(egg_type) = '';

-- 7. Grants -----------------------------------------------------------------
select 'grant' as kind,
       'authenticated EXECUTE admin_upsert_incubator_preset' as object_name,
       has_function_privilege('authenticated',
         'public.admin_upsert_incubator_preset(text,numeric,numeric,integer,integer,integer,text,text)',
         'EXECUTE') as present,
       case when has_function_privilege('authenticated',
         'public.admin_upsert_incubator_preset(text,numeric,numeric,integer,integer,integer,text,text)',
         'EXECUTE') then 'PASS' else 'FAIL' end as status;

select 'grant' as kind,
       'authenticated EXECUTE shared_save_batch_settings' as object_name,
       has_function_privilege('authenticated',
         'public.shared_save_batch_settings(bigint,numeric,numeric,integer,integer,integer,text)',
         'EXECUTE') as present,
       case when has_function_privilege('authenticated',
         'public.shared_save_batch_settings(bigint,numeric,numeric,integer,integer,integer,text)',
         'EXECUTE') then 'PASS' else 'FAIL' end as status;

select 'grant' as kind,
       'authenticated EXECUTE 8-parameter start_incubation' as object_name,
       has_function_privilege('authenticated',
         'public.start_incubation(text,integer,timestamp,numeric,numeric,integer,integer,integer)',
         'EXECUTE') as present,
       case when has_function_privilege('authenticated',
         'public.start_incubation(text,integer,timestamp,numeric,numeric,integer,integer,integer)',
         'EXECUTE') then 'PASS' else 'FAIL' end as status;

select 'grant' as kind,
       'anon EXECUTE 8-parameter start_incubation (must be false)' as object_name,
       has_function_privilege('anon',
         'public.start_incubation(text,integer,timestamp,numeric,numeric,integer,integer,integer)',
         'EXECUTE') as present,
       case when has_function_privilege('anon',
         'public.start_incubation(text,integer,timestamp,numeric,numeric,integer,integer,integer)',
         'EXECUTE') then 'FAIL' else 'PASS' end as status;

select 'grant' as kind,
       'service_role EXECUTE read_device_settings_v2' as object_name,
       has_function_privilege('service_role',
         'public.read_device_settings_v2(text,text,text,timestamptz)',
         'EXECUTE') as present,
       case when has_function_privilege('service_role',
         'public.read_device_settings_v2(text,text,text,timestamptz)',
         'EXECUTE') then 'PASS' else 'FAIL' end as status;

select 'grant' as kind,
       'authenticated EXECUTE read_device_settings_v2 (must be false)' as object_name,
       has_function_privilege('authenticated',
         'public.read_device_settings_v2(text,text,text,timestamptz)',
         'EXECUTE') as present,
       case when has_function_privilege('authenticated',
         'public.read_device_settings_v2(text,text,text,timestamptz)',
         'EXECUTE') then 'FAIL' else 'PASS' end as status;

select 'grant' as kind,
       'authenticated write on incubator_presets (must be false)' as object_name,
       has_table_privilege('authenticated', 'public.incubator_presets',
         'INSERT,UPDATE,DELETE,TRUNCATE') as present,
       case when has_table_privilege('authenticated', 'public.incubator_presets',
         'INSERT,UPDATE,DELETE,TRUNCATE') then 'FAIL' else 'PASS' end as status;

select 'grant' as kind,
       'authenticated write on active_settings (must be false)' as object_name,
       has_table_privilege('authenticated', 'public.active_settings',
         'INSERT,UPDATE,DELETE,TRUNCATE') as present,
       case when has_table_privilege('authenticated', 'public.active_settings',
         'INSERT,UPDATE,DELETE,TRUNCATE') then 'FAIL' else 'PASS' end as status;

select 'grant' as kind,
       'authenticated column UPDATE on active_settings (must be false)' as object_name,
       has_column_privilege('authenticated', 'public.active_settings',
         'target_temperature', 'UPDATE') as present,
       case when has_column_privilege('authenticated', 'public.active_settings',
         'target_temperature', 'UPDATE') then 'FAIL' else 'PASS' end as status;
