-- ============================================================================
-- SmartHatch — V2 group-testing, post-change READ-ONLY verification
-- ============================================================================
-- STATUS: LOCAL REVIEW DRAFT. NOT APPROVED. Read-only by construction.
-- TARGET: main `suopuhgtwyqkpupzvdng` / "egg incubator".
--
-- This file contains SELECT statements only (plus a read-only transaction
-- wrapper). It creates, alters, grants and deletes nothing. If any statement
-- here would write, the transaction is in READ ONLY mode and will refuse.
--
-- Run it after Stage C (01), before Stage D (02), and again after Stage D.
-- Section 6 is the single go/no-go table; a frontend may read it top-down.
-- ============================================================================

begin transaction read only;

-- ----------------------------------------------------------------------------
-- 1. TARGET CONTEXT (compare by eye against the dashboard project name/ref)
-- ----------------------------------------------------------------------------
select current_database()                as database_name,
       current_user                      as role,
       current_setting('server_version') as server_version,
       current_setting('TimeZone')       as server_timezone,
       now()                             as checked_at;

-- ----------------------------------------------------------------------------
-- 2. OBJECT INVENTORY
-- ----------------------------------------------------------------------------
-- 2.1 Public tables and RLS state.
select c.relname                     as table_name,
       c.relkind                     as kind,
       c.relrowsecurity              as rls_enabled,
       c.relforcerowsecurity         as rls_forced
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public'
  and c.relkind in ('r', 'p')
order by c.relname;

-- 2.2 Expected columns on the reconciled tables (16 rows expected).
select table_name, column_name, data_type, is_nullable, column_default
from information_schema.columns
where table_schema = 'public'
  and table_name in ('incubator_sessions', 'active_settings')
order by table_name, ordinal_position;

-- 2.3 Indexes that carry the invariants.
select tablename, indexname, indexdef
from pg_indexes
where schemaname = 'public'
  and tablename in ('incubator_sessions', 'active_settings',
                    'device_batch_links', 'incubation_memberships',
                    'incubation_results', 'incubation_notifications')
order by tablename, indexname;

-- 2.4 Triggers installed by Stage C.
select c.relname       as table_name,
       t.tgname        as trigger_name,
       p.proname       as function_name,
       t.tgenabled     as enabled,
       pg_get_triggerdef(t.oid) as definition
from pg_trigger t
join pg_class c on c.oid = t.tgrelid
join pg_namespace n on n.oid = c.relnamespace
join pg_proc p on p.oid = t.tgfoid
where n.nspname = 'public'
  and not t.tgisinternal
order by c.relname, t.tgname;

-- ----------------------------------------------------------------------------
-- 3. POLICIES: PREDICATES MUST BE OWNER/MONITOR, NOT `true`
-- ----------------------------------------------------------------------------
-- The three production `*_select_authenticated` names and the legacy
-- `Anyone can ...` write/read policies must be gone.
select tablename, policyname, cmd, permissive, roles, qual, with_check
from pg_policies
where schemaname = 'public'
  and tablename in ('incubator_sessions', 'active_settings', 'sensor_readings',
                    'incubator_presets', 'trusted_devices',
                    'device_batch_links', 'incubation_sensor_readings',
                    'ingest_nonces', 'incubation_ownership',
                    'incubation_memberships', 'incubation_results',
                    'incubation_notifications', 'incubation_access_audit')
order by tablename, policyname;

-- 3.1 Any read-all policy left on a batch-scoped table is a defect.
select tablename, policyname, cmd, qual
from pg_policies
where schemaname = 'public'
  and cmd = 'SELECT'
  and qual = 'true'
  and tablename in ('incubator_sessions', 'active_settings', 'trusted_devices',
                    'device_batch_links', 'incubation_sensor_readings',
                    'ingest_nonces', 'incubation_ownership',
                    'incubation_memberships', 'incubation_results',
                    'incubation_notifications', 'incubation_access_audit')
order by tablename, policyname;

-- 3.2 The three production policy names specifically.
select p.tablename, p.policyname
from pg_policies p
where p.schemaname = 'public'
  and p.policyname in ('trusted_devices_select_authenticated',
                       'device_batch_links_select_authenticated',
                       'incubation_sensor_readings_select_authenticated')
order by p.policyname;

-- ----------------------------------------------------------------------------
-- 4. FUNCTIONS: PRESENCE, SECURITY, EXECUTE GRANTS
-- ----------------------------------------------------------------------------
-- 4.1 Reviewed functions that must exist on MAIN after Stage C.
select p.oid::regprocedure::text            as signature,
       p.prosecdef                          as security_definer,
       p.provolatile                        as volatility,
       p.proconfig                          as fixed_settings
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
order by signature;

-- 4.2 Client EXECUTE matrix. Expected: authenticated true for policy helpers and
-- reviewed RPCs; authenticated false and anon false for internal helpers;
-- start/update (if present at all) service_role only.
select p.oid::regprocedure::text                                       as signature,
       has_function_privilege('anon', p.oid, 'EXECUTE')                as anon_execute,
       has_function_privilege('authenticated', p.oid, 'EXECUTE')       as authenticated_execute,
       has_function_privilege('service_role', p.oid, 'EXECUTE')        as service_role_execute
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
order by signature;

-- 4.3 Any shared/incubation function still executable by anon or PUBLIC is a
-- defect.
select p.oid::regprocedure::text as signature
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and has_function_privilege('anon', p.oid, 'EXECUTE')
order by signature;

-- ----------------------------------------------------------------------------
-- 5. PROTECTED DATA AND COUNTS
-- ----------------------------------------------------------------------------
select s.id, s.egg_type, s.egg_quantity, s.eggs_hatched, s.status,
       s.start_date, s.end_date, s.temperature,
       (s.owner_user_id is not null) as has_owner
from public.incubator_sessions s
order by s.id;

select count(*) filter (where id = 4)  as id4_rows,
       count(*) filter (where id = 5)  as id5_rows,
       count(*) filter (where status = 'Active') as active_rows,
       count(*)                        as total_rows
from public.incubator_sessions;

select (select count(*) from public.active_settings)              as active_settings_rows,
       (select count(*) from public.active_settings where session_id is not null) as linked_settings_rows,
       (select count(*) from public.incubator_presets)            as preset_rows,
       (select count(*) from public.sensor_readings)              as legacy_readings_rows,
       (select count(*) from public.incubation_ownership)         as ownership_rows,
       (select count(*) from public.incubation_memberships)       as membership_rows,
       (select count(*) from public.incubation_results)           as result_rows,
       (select count(*) from public.incubation_notifications)     as notification_rows,
       (select count(*) from public.incubation_access_audit)      as audit_rows,
       (select count(*) from public.trusted_devices)              as trusted_device_rows,
       (select count(*) from public.device_batch_links)           as link_rows,
       (select count(*) from public.incubation_sensor_readings)   as reading_rows,
       (select count(*) from public.ingest_nonces)                as nonce_rows;

-- ----------------------------------------------------------------------------
-- 6. GO / NO-GO TABLE (single result set)
-- ----------------------------------------------------------------------------
select check_name, ok, detail
from (
  select 1 as ord, 'global_one_active_guard' as check_name,
         exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
                 where n.nspname = 'public' and c.relname = 'incubator_sessions_single_active') as ok,
         'unique partial index on (status) WHERE status = ''Active''' as detail
  union all
  select 2, 'per_owner_active_guard',
         exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
                 where n.nspname = 'public' and c.relname = 'incubator_sessions_one_active_per_owner'),
         'reconstructed per-owner partial unique index (confirm against TEST)'
  union all
  select 3, 'owner_column',
         exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'incubator_sessions'
                   and column_name = 'owner_user_id'),
         'incubator_sessions.owner_user_id'
  union all
  select 4, 'per_batch_settings',
         exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'active_settings'
                   and column_name = 'session_id')
         and not exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
                         where n.nspname = 'public' and c.relname = 'active_settings_singleton'),
         'session_id present, global singleton index dropped'
  union all
  select 5, 'production_policy_names_dropped',
         not exists (select 1 from pg_policies
                     where schemaname = 'public'
                       and policyname in ('trusted_devices_select_authenticated',
                                          'device_batch_links_select_authenticated',
                                          'incubation_sensor_readings_select_authenticated',
                                          'Anyone can read sessions',
                                          'Anyone can insert sessions',
                                          'Only complete active sessions',
                                          'Anyone can read active settings',
                                          'Anyone can insert active settings',
                                          'Anyone can update active settings',
                                          'Authenticated users can read settings',
                                          'Authenticated users can insert settings',
                                          'Authenticated users can update settings',
                                          'Anyone can insert sensor readings')),
         'all permissive production policy names absent'
  union all
  select 6, 'no_read_all_policy',
         not exists (select 1 from pg_policies
                     where schemaname = 'public' and cmd = 'SELECT' and qual = 'true'
                       and tablename in ('incubator_sessions', 'active_settings',
                                         'trusted_devices', 'device_batch_links',
                                         'incubation_sensor_readings', 'ingest_nonces',
                                         'incubation_ownership', 'incubation_memberships',
                                         'incubation_results', 'incubation_notifications',
                                         'incubation_access_audit')),
         'no USING (true) SELECT policy on batch-scoped tables'
  union all
  select 7, 'session_scope_policy_is_owner_or_monitor',
         exists (select 1 from pg_policies
                 where schemaname = 'public' and tablename = 'incubator_sessions'
                   and cmd = 'SELECT'
                   and qual like '%incubation_can_read%'),
         'incubator_sessions SELECT uses incubation_can_read'
  union all
  select 8, 'readings_scope_policy_is_owner_or_monitor',
         exists (select 1 from pg_policies
                 where schemaname = 'public' and tablename = 'incubation_sensor_readings'
                   and cmd = 'SELECT'
                   and qual like '%incubation_is_owner%'),
         'readings SELECT uses owner/monitor predicates'
  union all
  select 9, 'helper_functions_present',
         (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public'
            and p.proname in ('incubation_is_verified_user',
                              'incubation_current_verified_email',
                              'incubation_is_owner',
                              'incubation_is_active_monitor',
                              'incubation_can_read')) = 5,
         'verified-account + ownership helpers'
  union all
  select 10, 'invitation_rpcs_present',
         (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public'
            and p.proname in ('shared_list_my_invitations',
                              'shared_invite_monitor',
                              'shared_accept_invitation',
                              'shared_revoke_monitor',
                              'shared_list_access')) = 5,
         'invitation discovery + accept + access list'
  union all
  select 11, 'start_absent_or_service_only',
         not exists (
           select 1 from pg_proc p
           join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname = 'start_incubation'
             and (has_function_privilege('anon', p.oid, 'EXECUTE')
                  or has_function_privilege('authenticated', p.oid, 'EXECUTE'))
         ),
         'clients cannot call Start'
  union all
  select 12, 'settings_rpc_absent_or_service_only',
         not exists (
           select 1 from pg_proc p
           join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname = 'update_incubation_settings'
             and (has_function_privilege('anon', p.oid, 'EXECUTE')
                  or has_function_privilege('authenticated', p.oid, 'EXECUTE'))
         ),
         'clients cannot call settings update'
  union all
  select 13, 'legacy_sensor_insert_closed',
         not has_table_privilege('anon', 'public.sensor_readings', 'INSERT')
         and not has_table_privilege('authenticated', 'public.sensor_readings', 'INSERT'),
         'no client INSERT on legacy sensor_readings'
  union all
  select 14, 'client_session_insert_closed',
         not has_table_privilege('anon', 'public.incubator_sessions', 'INSERT')
         and not has_table_privilege('authenticated', 'public.incubator_sessions', 'INSERT'),
         'no client INSERT on incubator_sessions'
  union all
  select 15, 'client_settings_write_closed',
         not has_table_privilege('anon', 'public.active_settings', 'INSERT')
         and not has_table_privilege('anon', 'public.active_settings', 'UPDATE')
         and not has_table_privilege('authenticated', 'public.active_settings', 'INSERT')
         and not has_table_privilege('authenticated', 'public.active_settings', 'UPDATE'),
         'settings are read-only for clients'
  union all
  select 16, 'owner_column_not_client_writable',
         not exists (
           select 1 from information_schema.column_privileges
           where table_schema = 'public' and table_name = 'incubator_sessions'
             and column_name = 'owner_user_id'
             and grantee in ('anon', 'authenticated')
             and privilege_type = 'UPDATE'
         ),
         'ownership attribution is server-only'
  union all
  select 17, 'device_link_index',
         exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
                 where n.nspname = 'public' and c.relname = 'device_batch_links_one_active_per_device'),
         'one active link per device'
  union all
  select 18, 'hardware_key_hash_hidden',
         not exists (
           select 1 from information_schema.column_privileges
           where table_schema = 'public' and table_name = 'trusted_devices'
             and column_name = 'hardware_key_hash'
             and grantee in ('anon', 'authenticated')
             and privilege_type = 'SELECT'
         ),
         'credential verifier not client-readable'
  union all
  select 19, 'batch5_facts_unchanged',
         exists (select 1 from public.incubator_sessions s
                 where s.id = 5 and s.egg_type = 'Chicken' and s.egg_quantity = 6
                   and s.eggs_hatched = 4 and s.status = 'Completed'
                   and s.start_date = timestamp '2026-10-26 00:00:00'
                   and s.end_date = timestamptz '2026-11-18 00:00:00+00'),
         'id 5 preserved exactly'
  union all
  select 20, 'id4_absent',
         not exists (select 1 from public.incubator_sessions where id = 4),
         'deleted test artifact not recreated'
  union all
  select 21, 'single_session_row',
         (select count(*) from public.incubator_sessions) = 1,
         'no batch was created'
  union all
  select 22, 'no_active_batch',
         not exists (select 1 from public.incubator_sessions where status = 'Active'),
         'Stage C/D must not leave an Active batch'
  union all
  select 23, 'legacy_settings_unlinked',
         not exists (select 1 from public.active_settings where session_id is not null),
         'global settings row stays archived'
  union all
  select 24, 'legacy_readings_archive_present',
         (select count(*) from public.sensor_readings) = 40,
         '40-row archive preserved (baseline 40 at 2026-12-07); any difference requires investigation'
  union all
  select 25, 'batch5_owner_claimed',
         (select count(*) from public.incubation_ownership where session_id = 5) = 1
         and exists (select 1 from public.incubator_sessions s
                     where s.id = 5 and s.owner_user_id is not null),
         'Stage D result; expected false before 02 runs'
) checks
order by ord;

commit;
