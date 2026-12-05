-- ============================================================================
-- SmartHatch MAIN/TEST — SEC-05 Trusted Sensor Ingestion
-- ============================================================================
-- STATUS: PENDING — not yet applied to MAIN or TEST. Requires explicit
--         hosted-database approval before execution.
--
-- PURPOSE
--   Close the verified weakness that any anon or authenticated Supabase client
--   can INSERT arbitrary rows into public.sensor_readings (the Flutter app and
--   verified users never insert sensor readings; only trusted hardware should).
--
--   The permissive RLS policy "Anyone can insert sensor readings"
--   (WITH CHECK (true)) is dropped, and INSERT/DELETE/TRUNCATE on
--   sensor_readings are revoked from the client roles (anon, authenticated).
--   SELECT is left intact so the Flutter app's getLatestReading() and
--   verified-user history reads keep working.
--
--   This migration does NOT create a hardware credential, a trusted_devices
--   table, or a device_id column. Those are required follow-ups owned by the
--   hardware/Ally workstream: the ESP32 firmware (external to this repo) must
--   be changed to stop using the anon key, stop using client.setInsecure(), and
--   authenticate with a dedicated hardware identity before sensor ingestion can
--   be re-opened through a controlled path. Until then, no client role can
--   insert sensor_readings — which is the intended secure state.
--
-- RELATED
--   supabase/migrations/20261130110000_privilege_hardening.sql
--     Already revokes TRUNCATE (all four legacy tables) and DELETE
--     (sensor_readings) from anon/authenticated; still pending hosted apply.
--     This SEC-05 migration adds the INSERT revocation and the permissive
--     INSERT policy removal. REVOKE is idempotent, so applying both is safe.
--
-- ============================================================================

-- STEP 1 — Read-only pre-checks (run before applying)
-- These checks record the actual current privileges. Results may differ
-- depending on whether the sibling migration
-- 20261130110000_privilege_hardening.sql has already been applied; do not
-- assume any particular privilege is held before running this migration.
SELECT has_table_privilege('anon',      'public.sensor_readings', 'INSERT')  AS anon_sensor_readings_insert_before;
SELECT has_table_privilege('authenticated', 'public.sensor_readings', 'INSERT') AS authenticated_sensor_readings_insert_before;
SELECT has_table_privilege('anon',      'public.sensor_readings', 'DELETE')  AS anon_sensor_readings_delete_before;
SELECT has_table_privilege('authenticated', 'public.sensor_readings', 'DELETE') AS authenticated_sensor_readings_delete_before;
SELECT has_table_privilege('anon',      'public.sensor_readings', 'TRUNCATE')  AS anon_sensor_readings_truncate_before;
SELECT has_table_privilege('authenticated', 'public.sensor_readings', 'TRUNCATE') AS authenticated_sensor_readings_truncate_before;
SELECT has_table_privilege('anon',      'public.sensor_readings', 'SELECT')  AS anon_sensor_readings_select_before;
SELECT has_table_privilege('authenticated', 'public.sensor_readings', 'SELECT') AS authenticated_sensor_readings_select_before;

-- Existing permissive INSERT policy names targeted for removal:
--   "Anyone can insert sensor readings" (20260929070513_remote_schema.sql:174)
--   WITH CHECK (true) grants insert to any anon/authenticated client.

-- STEP 2 — Forward (the only statements that change database state)

-- Remove the open INSERT policy so no client role can insert via RLS.
DROP POLICY IF EXISTS "Anyone can insert sensor readings"
  ON public.sensor_readings;

-- Revoke table-level INSERT on sensor_readings from client roles.
-- (DELETE and TRUNCATE are already revoked by the sibling
--  20261130110000_privilege_hardening.sql; repeated here for defense in depth
--  and because both migrations are pending with no guaranteed apply order.)
REVOKE INSERT, DELETE, TRUNCATE ON TABLE public.sensor_readings
  FROM anon, authenticated;

-- STEP 3 — Read-only post-checks (run after applying)
-- Expected after: anon/authenticated hold no INSERT/DELETE/TRUNCATE on
-- sensor_readings, but still hold SELECT.
SELECT has_table_privilege('anon',      'public.sensor_readings', 'INSERT')  AS anon_sensor_readings_insert_after;
SELECT has_table_privilege('authenticated', 'public.sensor_readings', 'INSERT') AS authenticated_sensor_readings_insert_after;
SELECT has_table_privilege('anon',      'public.sensor_readings', 'DELETE')  AS anon_sensor_readings_delete_after;
SELECT has_table_privilege('authenticated', 'public.sensor_readings', 'DELETE') AS authenticated_sensor_readings_delete_after;
SELECT has_table_privilege('anon',      'public.sensor_readings', 'TRUNCATE')  AS anon_sensor_readings_truncate_after;
SELECT has_table_privilege('authenticated', 'public.sensor_readings', 'TRUNCATE') AS authenticated_sensor_readings_truncate_after;
SELECT has_table_privilege('anon',      'public.sensor_readings', 'SELECT')  AS anon_sensor_readings_select_after;
SELECT has_table_privilege('authenticated', 'public.sensor_readings', 'SELECT') AS authenticated_sensor_readings_select_after;

-- Confirm no permissive INSERT policy remains on sensor_readings.
-- PostgreSQL pg_policy.polcmd: 'a' = INSERT, 'r' = SELECT, 'w' = UPDATE,
-- 'd' = DELETE. We check for INSERT policies ('a') and their WITH CHECK
-- expression (polwithcheck).
SELECT polname, polcmd, polwithcheck::text AS with_check
FROM pg_policy
WHERE polrelid = 'public.sensor_readings'::regclass
  AND polcmd = 'a'   -- a = INSERT policy kind
ORDER BY polname;

-- ============================================================================
-- ROLLBACK (documented as SQL comments; not part of the forward path)
-- Restores only the SEC-05 INSERT policy and the client-role INSERT
-- privilege on public.sensor_readings. It intentionally does not restore
-- DELETE or TRUNCATE (those remain revoked as intended). Executing this
-- rollback reintroduces the unauthorized sensor-ingestion weakness.
-- ============================================================================
-- CREATE POLICY "Anyone can insert sensor readings" ON public.sensor_readings
--   FOR INSERT WITH CHECK (true);
-- GRANT INSERT ON TABLE public.sensor_readings TO anon, authenticated;
-- ============================================================================
