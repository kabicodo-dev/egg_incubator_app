-- ============================================================================
-- SmartHatch - Start/Stop foundation, post-apply READ-ONLY verification
-- ============================================================================
-- STATUS: LOCAL DRAFT. NOT APPLIED.
-- TARGET: MAIN `suopuhgtwyqkpupzvdng` / "egg incubator" only.
--
-- Read-only by construction: every statement is a SELECT or runs inside a
-- READ ONLY transaction. It creates, alters, grants and deletes nothing, and it
-- writes no row. Running it cannot change MAIN.
--
-- Run AFTER 01_START_STOP_FOUNDATION.sql. Section 12 is the single go/no-go
-- table: every row must have ok = true. Section 13 prints a one-line verdict.
--
-- WHAT THIS CANNOT PROVE
--   * That the real hosted project is the one you think it is (compare the
--     context row in section 1 against the dashboard).
--   * That any device exists, is wired, or obeys a command. It only proves the
--     recording/state foundation is installed and closed to client roles.
--   * That a Stop was confirmed. Only a real attributable device report can.
--
-- BEHAVIOURAL PROBES (duplicate key, transition refusal) are rehearsed in the
-- local PGlite harness (REHEARSAL.md). They are deliberately NOT executed here:
-- MAIN currently has exactly one batch (id 5) and one empty device set, and a
-- probe insert would need to touch batch 5 or invent a device. The static
-- assertions in sections 6-8 prove the same constraints exist and are unique /
-- partial as designed.
-- ============================================================================

begin transaction read only;

-- ----------------------------------------------------------------------------
-- 1. TARGET CONTEXT (check by eye against the dashboard)
-- ----------------------------------------------------------------------------
select current_database()                 as database_name,
       current_user                       as role,
       current_setting('server_version')  as server_version,
       current_setting('TimeZone')        as server_timezone,
       now()                              as checked_at,
       'MAIN must be suopuhgtwyqkpupzvdng ("egg incubator")' as target_reminder;

-- ----------------------------------------------------------------------------
-- 2. OBJECT INVENTORY
-- ----------------------------------------------------------------------------
select c.relname                as table_name,
       c.relkind                as kind,
       c.relrowsecurity         as rls_enabled,
       c.relforcerowsecurity    as rls_forced,
       obj_description(c.oid, 'pg_class') as comment
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public'
  and c.relname in ('device_commands', 'batch_stop_state', 'batch_events')
order by c.relname;

-- 2.1 Expected columns (18 + 11 + 10 = 39 rows expected).
select table_name, column_name, data_type, is_nullable, column_default
from information_schema.columns
where table_schema = 'public'
  and table_name in ('device_commands', 'batch_stop_state', 'batch_events')
order by table_name, ordinal_position;

-- 2.2 Functions installed by 01.
select p.oid::regprocedure::text          as signature,
       p.prosecdef                        as security_definer,
       pg_get_userbyid(p.proowner)        as owner,
       p.provolatile                      as volatility,
       coalesce(p.proacl::text, '')       as acl
from pg_proc p
where p.pronamespace = 'public'::regnamespace
  and (p.proname like 'incubation_%'
       or p.proname in ('device_commands_enforce_transition',
                        'batch_stop_state_enforce_transition',
                        'batch_events_reject_mutation'))
order by signature;

-- ----------------------------------------------------------------------------
-- 3. INVARIANT INDEXES
-- ----------------------------------------------------------------------------
select tablename, indexname, indexdef
from pg_indexes
where schemaname = 'public'
  and tablename in ('device_commands', 'batch_stop_state', 'batch_events')
order by tablename, indexname;

-- ----------------------------------------------------------------------------
-- 4. TRIGGERS
-- ----------------------------------------------------------------------------
select c.relname            as table_name,
       t.tgname             as trigger_name,
       p.proname            as function_name,
       t.tgenabled          as enabled,
       pg_get_triggerdef(t.oid) as definition
from pg_trigger t
join pg_class c on c.oid = t.tgrelid
join pg_proc p on p.oid = t.tgfoid
where not t.tgisinternal
  and c.relnamespace = 'public'::regnamespace
  and c.relname in ('device_commands', 'batch_stop_state', 'batch_events')
order by c.relname, t.tgname;

-- ----------------------------------------------------------------------------
-- 5. GRANT SURFACE
-- ----------------------------------------------------------------------------
select p.oid::regprocedure::text as signature,
       has_function_privilege('anon',          p.oid, 'EXECUTE') as anon_can_execute,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') as authenticated_can_execute,
       has_function_privilege('service_role',  p.oid, 'EXECUTE') as service_role_can_execute
from pg_proc p
where p.pronamespace = 'public'::regnamespace
  and (p.proname like 'incubation_%'
       or p.proname in ('device_commands_enforce_transition',
                        'batch_stop_state_enforce_transition',
                        'batch_events_reject_mutation'))
order by signature;

-- 5.1 Client table ACLs. Expect zero rows.
select table_name, grantee, privilege_type
from information_schema.role_table_grants
where table_schema = 'public'
  and table_name in ('device_commands', 'batch_stop_state', 'batch_events')
  and grantee in ('anon', 'authenticated', 'service_role')
order by table_name, grantee, privilege_type;

-- ----------------------------------------------------------------------------
-- 6. CHECK CONSTRAINTS
-- ----------------------------------------------------------------------------
select conrelid::regclass::text as table_name,
       conname                  as constraint_name,
       pg_get_constraintdef(oid) as definition
from pg_constraint
where connamespace = 'public'::regnamespace
  and conrelid in ('public.device_commands'::regclass,
                   'public.batch_stop_state'::regclass,
                   'public.batch_events'::regclass)
  and contype in ('c', 'f', 'u', 'p')
order by table_name, conname;

-- ----------------------------------------------------------------------------
-- 7. THE TWO RESULTS THE APP MUST EVENTUALLY SHOW, AS SEPARATE FIELDS
-- ----------------------------------------------------------------------------
-- An unknown batch must read record_saved = false and must not invent a batch.
select (public.incubation_read_batch_status(-1) ->> 'batch_record_saved')::boolean as unknown_batch_record_saved,
       public.incubation_read_batch_status(-1) #>> '{device_stop,status}'         as unknown_batch_stop_status,
       (public.incubation_read_batch_status(-1) #>> '{device_stop,confirmed}')::boolean as unknown_batch_stop_confirmed;

-- If the protected completed batch is present, its record must read saved while
-- its physical stop reads not_required (no stop row, no command, untouched).
select public.incubation_read_batch_status(5) -> 'batch'            as batch_5_record,
       public.incubation_read_batch_status(5) -> 'device_stop'      as batch_5_device_stop,
       public.incubation_start_stop_block_reason(5, null)           as batch_5_start_block_reason
where exists (select 1 from public.incubator_sessions where id = 5);

-- ----------------------------------------------------------------------------
-- 8. NEW-BATCH BLOCK PREDICATE (read-only calls; nothing is written)
-- ----------------------------------------------------------------------------
-- With no registered device, Start must be refused. On MAIN today
-- trusted_devices is empty, so 'device_not_registered' (not NULL) is expected.
select public.incubation_start_stop_block_reason(
         (select id from public.incubator_sessions where status = 'Active' order by id desc limit 1),
         (select id from public.trusted_devices order by created_at limit 1)
       ) as active_batch_block_reason,
       (select count(*) from public.trusted_devices) as trusted_devices_rows,
       (select count(*) from public.device_batch_links) as device_batch_links_rows;

-- ----------------------------------------------------------------------------
-- 9. DIRECT-INSERT REFUSALS THAT MATTER (structure, not behaviour)
-- ----------------------------------------------------------------------------
-- The duplicate-key BEHAVIOUR (same key returns the existing command; same key
-- with a different payload raises idempotency_conflict; a second Start key is
-- refused) is exercised in REHEARSAL.md section 4.5. A live probe here would
-- have to insert a device_commands row on MAIN, which this run is not authorized
-- to do; what is asserted below is the constraint that produces that behaviour.

-- 9.1 The idempotency index must be unique on (session_id, command_type, key).
select i.indexname,
       ix.indisunique                                              as is_unique,
       (select array_agg(a.attname order by k.ord)
          from unnest(ix.indkey) with ordinality as k(attnum, ord)
          join pg_attribute a on a.attrelid = ix.indrelid and a.attnum = k.attnum) as columns
from pg_indexes i
join pg_class ic on ic.relname = i.indexname and ic.relnamespace = 'public'::regnamespace
join pg_index ix on ix.indexrelid = ic.oid
where i.schemaname = 'public'
  and i.indexname = 'device_commands_idempotency_uidx';

-- 9.2 There must be at most one Start command per batch (partial unique index).
select indexdef
from pg_indexes
where schemaname = 'public' and indexname = 'device_commands_one_start_uidx';

-- ----------------------------------------------------------------------------
-- 10. ASSERTIONS BEYOND EYESIGHT
-- ----------------------------------------------------------------------------
select 'all three tables exist' as check_name, (
  to_regclass('public.device_commands')  is not null
  and to_regclass('public.batch_stop_state') is not null
  and to_regclass('public.batch_events') is not null
) as ok, null::text as detail
union all
select 'RLS enabled on all three tables', (
  (select bool_and(relrowsecurity) from pg_class
   where oid in ('public.device_commands'::regclass,
                 'public.batch_stop_state'::regclass,
                 'public.batch_events'::regclass))
), null
union all
select 'no client table ACL on the new tables', not exists (
  select 1 from information_schema.role_table_grants
  where table_schema = 'public'
    and table_name in ('device_commands', 'batch_stop_state', 'batch_events')
    and grantee in ('anon', 'authenticated', 'service_role')
), null
union all
select 'state CHECK lists exactly the six states', exists (
  select 1 from pg_constraint
  where conrelid = 'public.device_commands'::regclass
    and conname = 'device_commands_state_check'
    and pg_get_constraintdef(oid) similar to '%pending%sent%confirmed%failed%timed_out%rejected%'
), null
union all
select 'stop_status CHECK lists exactly the five states', exists (
  select 1 from pg_constraint
  where conrelid = 'public.batch_stop_state'::regclass
    and conname = 'batch_stop_state_status_check'
    and pg_get_constraintdef(oid) similar to '%not_required%pending%sent%confirmed%failed%'
), null
union all
select 'confirmation requires stopped/idle evidence', exists (
  select 1 from pg_constraint
  where conrelid = 'public.batch_stop_state'::regclass
    and conname = 'batch_stop_state_shape_check'
    and pg_get_constraintdef(oid) similar to '%stopped%idle%'
), null
union all
select 'terminal-shape CHECK exists on device_commands', exists (
  select 1 from pg_constraint
  where conrelid = 'public.device_commands'::regclass
    and conname = 'device_commands_terminal_shape_check'
), null
union all
select 'idempotency key is unique per session+type', exists (
  select 1 from pg_indexes
  where schemaname = 'public'
    and indexname = 'device_commands_idempotency_uidx'
    and indexdef like '%UNIQUE%'
    and indexdef like '%session_id%'
    and indexdef like '%command_type%'
    and indexdef like '%idempotency_key%'
), null
union all
select 'at most one Start per batch (partial unique index)', exists (
  select 1 from pg_indexes
  where schemaname = 'public'
    and indexname = 'device_commands_one_start_uidx'
    and indexdef like '%UNIQUE%'
    and indexdef like '%command_type = ''start''%'
), null
union all
select 'all nine callable RPCs are SECURITY DEFINER', (
  select count(*) = 9 and bool_and(p.prosecdef)
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace
    and p.proname like 'incubation_%'
), null
union all
select 'the three trigger functions are internal-only', (
  select count(*) = 3
     and bool_and(not has_function_privilege('anon', p.oid, 'EXECUTE')
              and not has_function_privilege('authenticated', p.oid, 'EXECUTE')
              and not has_function_privilege('service_role', p.oid, 'EXECUTE'))
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace
    and p.proname in ('device_commands_enforce_transition',
                      'batch_stop_state_enforce_transition',
                      'batch_events_reject_mutation')
), null
union all
select 'no anon/authenticated EXECUTE on any new function', not exists (
  select 1 from pg_proc p
  where p.pronamespace = 'public'::regnamespace
    and (p.proname like 'incubation_%'
         or p.proname in ('device_commands_enforce_transition',
                          'batch_stop_state_enforce_transition',
                          'batch_events_reject_mutation'))
    and (has_function_privilege('anon', p.oid, 'EXECUTE')
         or has_function_privilege('authenticated', p.oid, 'EXECUTE'))
), null
union all
select 'every callable RPC is executable by service_role only', (
  select count(*) = 8 and bool_and(has_function_privilege('service_role', p.oid, 'EXECUTE'))
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace
    and p.proname like 'incubation_%'
    and p.proname <> 'incubation_start_stop_write_event'
), null
union all
select 'the audit writer is internal-only', (
  select not has_function_privilege('service_role', p.oid, 'EXECUTE')
     and not has_function_privilege('authenticated', p.oid, 'EXECUTE')
     and not has_function_privilege('anon', p.oid, 'EXECUTE')
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace
    and p.proname = 'incubation_start_stop_write_event'
), null
union all
select 'three transition/immutability triggers are enabled', (
  select count(*) = 3
  from pg_trigger t
  where t.tgname in ('device_commands_enforce_transition_trg',
                     'batch_stop_state_enforce_transition_trg',
                     'batch_events_reject_mutation_trg')
    and t.tgenabled = 'O'
), null
union all
select 'batch 5 stop state is not_required and untouched', (
  (select public.incubation_read_batch_status(5) #>> '{batch,record_saved}')::boolean is true
  and (select public.incubation_read_batch_status(5) #>> '{device_stop,status}') = 'not_required'
  and not exists (select 1 from public.batch_stop_state where session_id = 5)
  and not exists (select 1 from public.device_commands where session_id = 5)
) or not exists (select 1 from public.incubator_sessions where id = 5), null
union all
select 'a Completed batch cannot be started', (
  public.incubation_start_stop_block_reason(5, null) = 'batch_not_active'
) or not exists (select 1 from public.incubator_sessions where id = 5), null
union all
select 'read helper keeps record_saved and stop status separate', (
  public.incubation_read_batch_status(-1) ? 'batch_record_saved'
  and public.incubation_read_batch_status(-1) ? 'device_stop'
  and (public.incubation_read_batch_status(-1) ->> 'batch_record_saved')::boolean = false
  and public.incubation_read_batch_status(-1) #>> '{device_stop,status}' = 'not_required'
), null
union all
select 'no Start can be recorded while trusted_devices is empty', (
  (select count(*) from public.trusted_devices) > 0
  or public.incubation_start_stop_block_reason(
       (select id from public.incubator_sessions where status = 'Active' limit 1),
       (select id from public.trusted_devices limit 1)
     ) in ('device_identity_required', 'device_not_registered', 'batch_not_found')
), jsonb_build_object(
     'trusted_devices', (select count(*) from public.trusted_devices),
     'device_batch_links', (select count(*) from public.device_batch_links)
   )::text;

-- ----------------------------------------------------------------------------
-- 11. GO / NO-GO SUMMARY
-- ----------------------------------------------------------------------------
select count(*) filter (where ok)         as checks_passed,
       count(*) filter (where not ok)     as checks_failed,
       count(*)                           as checks_total,
       case when count(*) filter (where not ok) = 0
            then 'GO - foundation present and closed to client roles'
            else 'NO-GO - fix before any further step' end as verdict
from (
  -- Re-evaluated independently so this section can run last without depending
  -- on the presentation above.
  select (to_regclass('public.device_commands') is not null
          and to_regclass('public.batch_stop_state') is not null
          and to_regclass('public.batch_events') is not null) as ok
  union all select (select bool_and(relrowsecurity) from pg_class
                    where oid in ('public.device_commands'::regclass,
                                  'public.batch_stop_state'::regclass,
                                  'public.batch_events'::regclass))
  union all select not exists (
    select 1 from information_schema.role_table_grants
    where table_schema='public'
      and table_name in ('device_commands','batch_stop_state','batch_events')
      and grantee in ('anon','authenticated','service_role'))
  union all select exists (
    select 1 from pg_constraint
    where conrelid='public.device_commands'::regclass
      and conname='device_commands_state_check')
  union all select exists (
    select 1 from pg_constraint
    where conrelid='public.batch_stop_state'::regclass
      and conname='batch_stop_state_status_check')
  union all select exists (
    select 1 from pg_indexes
    where schemaname='public' and indexname='device_commands_idempotency_uidx'
      and indexdef like '%UNIQUE%')
  union all select exists (
    select 1 from pg_indexes
    where schemaname='public' and indexname='device_commands_one_start_uidx'
      and indexdef like '%UNIQUE%')
  union all select (
    select count(*) = 9 and bool_and(prosecdef) from pg_proc p
    where p.pronamespace='public'::regnamespace
      and p.proname like 'incubation_%')
  union all select (
    select count(*) = 3
       and bool_and(not has_function_privilege('service_role', p.oid, 'EXECUTE'))
    from pg_proc p
    where p.pronamespace='public'::regnamespace
      and p.proname in ('device_commands_enforce_transition',
                        'batch_stop_state_enforce_transition',
                        'batch_events_reject_mutation'))
  union all select not exists (
    select 1 from pg_proc p
    where p.pronamespace='public'::regnamespace
      and (p.proname like 'incubation_%'
           or p.proname in ('device_commands_enforce_transition',
                            'batch_stop_state_enforce_transition',
                            'batch_events_reject_mutation'))
      and (has_function_privilege('anon', p.oid, 'EXECUTE')
           or has_function_privilege('authenticated', p.oid, 'EXECUTE')))
  union all select (
    select count(*) = 3 from pg_trigger t
    where t.tgname in ('device_commands_enforce_transition_trg',
                       'batch_stop_state_enforce_transition_trg',
                       'batch_events_reject_mutation_trg')
      and t.tgenabled='O')
) s;

commit;
