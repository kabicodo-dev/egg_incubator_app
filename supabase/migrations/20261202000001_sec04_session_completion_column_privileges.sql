-- ============================================================================
-- SEC-04 — Session completion column-level UPDATE privileges
-- ============================================================================
-- STATUS: PENDING — not yet applied to MAIN or TEST. Requires explicit
--         hosted-database approval before execution.
--
-- PURPOSE
--   Close the verified field-rewrite gap in session completion. The pending
--   RLS policy migration
--   20261130100700_incubator_sessions_update_guard.sql restricts UPDATE to
--   Active -> Completed transitions via:
--       USING (status = 'Active') WITH CHECK (status = 'Completed')
--   but does not prevent a direct UPDATE from rewriting egg_type,
--   egg_quantity, start_date, or temperature alongside the status transition.
--   Column-level UPDATE privilege restricts every column named in SET:
--   clients that lack UPDATE privilege on a column cannot include it in SET.
--
-- DESIGN
--   1. REVOKE UPDATE (table-level) on incubator_sessions from anon and
--      authenticated. Both roles currently hold GRANT ALL on the table
--      (remote_schema.sql:428-430).
--   2. GRANT UPDATE (status, end_date, eggs_hatched) on incubator_sessions
--      to authenticated ONLY. These are exactly the three columns the Flutter
--      completeSession() sets (lib/services/supabase_service.dart:273-277).
--      anon receives NO UPDATE privilege on any column.
--   3. Column-level privilege + RLS transition guard compose: an authenticated
--      client can only UPDATE rows where current status = 'Active', setting
--      only status/end_date/eggs_hatched, and new status must be 'Completed'.
--      anon cannot UPDATE any column at all.
--
-- COMPATIBILITY
--   - completeSession() is the only Dart code path that UPDATEs
--     incubator_sessions; it sets exactly status, end_date, eggs_hatched
--     (supabase_service.dart:266-285). No Flutter code changes required IF the
--     Flutter client authenticates as a verified registered user whose JWT is
--     mapped to the authenticated PostgreSQL role.
--   - CRITICAL COMPATIBILITY CONCERN: completeSession() currently uses the
--     Supabase anon key (lib/main.dart:37-40, supabase_config.dart). The anon
--     key maps to the anon PostgreSQL role, which receives NO UPDATE privilege
--     under this migration. If completeSession() continues to use the anon key,
--     session completion will FAIL with a permission error until the Flutter
--     client is updated to authenticate as a verified registered user whose JWT
--     resolves to the authenticated role.
--   - service_role is unaffected (BYPASSRLS + GRANT ALL, server-side only).
--   - egg_type, egg_quantity, start_date, temperature cannot be included in
--     SET by anon/authenticated clients after REVOKE.
--   - Works on fresh migrations and existing MAIN/TEST projects.
--   - No triggers, no functions, no service_role credentials in Flutter.
--
-- PREREQUISITE
--   The RLS transition guard migration
--   20261130100700_incubator_sessions_update_guard.sql must be applied
--   (same batch or earlier) so the Active->Completed transition guard is
--   active. Column-level privilege alone would still permit updating
--   protected fields without the status transition guard.
--
-- ============================================================================

-- STEP 1 — Read-only pre-checks (run before applying)
-- Expected before: anon/authenticated hold table-level UPDATE on
-- incubator_sessions (from GRANT ALL at remote_schema.sql:428-430).
SELECT has_table_privilege('anon',      'public.incubator_sessions', 'UPDATE')  AS anon_incubator_sessions_update_before;
SELECT has_table_privilege('authenticated', 'public.incubator_sessions', 'UPDATE') AS authenticated_incubator_sessions_update_before;
-- Expected before: anon/authenticated hold column-level UPDATE on the three
-- completion columns? Should be false (no column-level grants exist yet).
SELECT has_column_privilege('anon',      'public.incubator_sessions', 'status',      'UPDATE') AS anon_status_update_before;
SELECT has_column_privilege('anon',      'public.incubator_sessions', 'end_date',    'UPDATE') AS anon_end_date_update_before;
SELECT has_column_privilege('anon',      'public.incubator_sessions', 'eggs_hatched','UPDATE') AS anon_eggs_hatched_update_before;
SELECT has_column_privilege('authenticated', 'public.incubator_sessions', 'status',      'UPDATE') AS authenticated_status_update_before;
SELECT has_column_privilege('authenticated', 'public.incubator_sessions', 'end_date',    'UPDATE') AS authenticated_end_date_update_before;
SELECT has_column_privilege('authenticated', 'public.incubator_sessions', 'eggs_hatched','UPDATE') AS authenticated_eggs_hatched_update_before;

-- Check for inherited or PUBLIC UPDATE privileges that could undermine the
-- restriction. PUBLIC privileges apply to all roles including anon and
-- authenticated unless explicitly revoked per-role/per-column.
SELECT grantee, privilege_type, column_name
FROM information_schema.role_column_grants
WHERE table_schema = 'public'
  AND table_name   = 'incubator_sessions'
  AND privilege_type = 'UPDATE'
ORDER BY grantee, column_name;

-- STEP 2 — Forward (the only statements that change database state)

-- Revoke table-level UPDATE from client roles on incubator_sessions.
REVOKE UPDATE ON TABLE public.incubator_sessions
  FROM anon, authenticated;

-- Grant column-level UPDATE only on the three completion fields, to
-- authenticated only. anon receives no UPDATE privilege on any column.
GRANT UPDATE (status, end_date, eggs_hatched) ON TABLE public.incubator_sessions
  TO authenticated;

-- STEP 3 — Read-only post-checks (run after applying)
-- Expected after: anon holds NO UPDATE privilege on any column.
-- Expected after: authenticated holds NO table-level UPDATE, but column-level
-- UPDATE on status, end_date, eggs_hatched only -- NOT on id or any protected
-- column.
SELECT has_table_privilege('anon',      'public.incubator_sessions', 'UPDATE')  AS anon_incubator_sessions_update_after;
SELECT has_table_privilege('authenticated', 'public.incubator_sessions', 'UPDATE') AS authenticated_incubator_sessions_update_after;

-- anon: column-level UPDATE must be false on ALL columns.
SELECT has_column_privilege('anon',      'public.incubator_sessions', 'status',      'UPDATE') AS anon_status_update_after;
SELECT has_column_privilege('anon',      'public.incubator_sessions', 'end_date',    'UPDATE') AS anon_end_date_update_after;
SELECT has_column_privilege('anon',      'public.incubator_sessions', 'eggs_hatched','UPDATE') AS anon_eggs_hatched_update_after;
SELECT has_column_privilege('anon',      'public.incubator_sessions', 'egg_type',    'UPDATE') AS anon_egg_type_update_after;
SELECT has_column_privilege('anon',      'public.incubator_sessions', 'egg_quantity','UPDATE') AS anon_egg_quantity_update_after;
SELECT has_column_privilege('anon',      'public.incubator_sessions', 'start_date',  'UPDATE') AS anon_start_date_update_after;
SELECT has_column_privilege('anon',      'public.incubator_sessions', 'temperature', 'UPDATE') AS anon_temperature_update_after;
SELECT has_column_privilege('anon',      'public.incubator_sessions', 'id',          'UPDATE') AS anon_id_update_after;

-- authenticated: column-level UPDATE true on the three completion fields only.
SELECT has_column_privilege('authenticated', 'public.incubator_sessions', 'status',      'UPDATE') AS authenticated_status_update_after;
SELECT has_column_privilege('authenticated', 'public.incubator_sessions', 'end_date',    'UPDATE') AS authenticated_end_date_update_after;
SELECT has_column_privilege('authenticated', 'public.incubator_sessions', 'eggs_hatched','UPDATE') AS authenticated_eggs_hatched_update_after;
-- authenticated: column-level UPDATE false on all other columns including id.
SELECT has_column_privilege('authenticated', 'public.incubator_sessions', 'id',          'UPDATE') AS authenticated_id_update_after;
SELECT has_column_privilege('authenticated', 'public.incubator_sessions', 'egg_type',    'UPDATE') AS authenticated_egg_type_update_after;
SELECT has_column_privilege('authenticated', 'public.incubator_sessions', 'egg_quantity','UPDATE') AS authenticated_egg_quantity_update_after;
SELECT has_column_privilege('authenticated', 'public.incubator_sessions', 'start_date',  'UPDATE') AS authenticated_start_date_update_after;
SELECT has_column_privilege('authenticated', 'public.incubator_sessions', 'temperature', 'UPDATE') AS authenticated_temperature_update_after;

-- Confirm no PUBLIC/inherited UPDATE column privileges remain that could
-- undermine the per-role restriction.
SELECT grantee, privilege_type, column_name
FROM information_schema.role_column_grants
WHERE table_schema = 'public'
  AND table_name   = 'incubator_sessions'
  AND privilege_type = 'UPDATE'
ORDER BY grantee, column_name;

-- ============================================================================
-- ROLLBACK (documented as SQL comments; not part of the forward path)
-- WARNING: Restoring table-level UPDATE for anon and authenticated re-introduces
-- the SEC-04 field-rewrite weakness: any client can UPDATE any column on any
-- row, including rewriting egg_type, egg_quantity, start_date, temperature and
-- reactivating Completed sessions. Only for emergency reversal.
-- GRANT UPDATE ON TABLE public.incubator_sessions TO anon, authenticated;
-- REVOKE UPDATE (status, end_date, eggs_hatched) ON TABLE public.incubator_sessions
--   FROM authenticated;
-- ============================================================================
