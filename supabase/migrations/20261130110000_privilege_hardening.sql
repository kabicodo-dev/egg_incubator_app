-- ============================================================================
-- SmartHatch MAIN — Legacy Table Privilege Hardening
-- ============================================================================
-- STATUS: PENDING - not yet applied to MAIN or TEST.
--
-- PURPOSE
--   Reduce the blast radius of the Supabase client roles (anon, authenticated)
--   on the four existing MAIN legacy tables by revoking destructive table
--   privileges that are not required by the Flutter application.
--
-- SCOPE (exactly two REVOKE operations; no GRANTs added):
--
--   A. Revoke TRUNCATE from anon and authenticated on all four legacy tables:
--      public.active_settings, public.incubator_presets,
--      public.incubator_sessions, public.sensor_readings
--
--   B. Revoke DELETE from anon and authenticated on public.sensor_readings
--      (session history / sensor history).
--
-- RATIONALE
--   The Flutter app never truncates tables and never deletes sensor readings
--   through the client-facing Supabase client. TRUNCATE and DELETE on
--   sensor_readings are unnecessary destructive capabilities for client roles.
--   This migration does not modify service_role grants. service_role is
--   unaffected by these REVOKE statements; this migration does not independently
--   verify every possible service_role privilege configuration.
--
-- PRE-CHECKS (read-only — run these first against MAIN):
-- ----------------------------------------------------------------------------
-- 1a. Effective table privileges per role on the four legacy tables:
SELECT table_name, grantee, privilege_type
FROM information_schema.role_table_grants
WHERE table_schema = 'public'
  AND table_name IN (
    'active_settings', 'incubator_presets',
    'incubator_sessions', 'sensor_readings'
  )
  AND grantee IN ('anon', 'authenticated', 'service_role')
ORDER BY table_name, grantee, privilege_type;

-- 1b. Confirm TRUNCATE is currently grantable/revocable (observed direct grants):
SELECT table_name, grantee, privilege_type
FROM information_schema.role_table_grants
WHERE table_schema = 'public'
  AND table_name = 'sensor_readings'
  AND grantee IN ('anon', 'authenticated')
  AND privilege_type = 'DELETE';

-- 1c. Effective privilege verification via has_table_privilege() (pre-apply):
--     Expected before applying: all ten checks return true, based on the
--     previously observed MAIN privileges.
--     Expected after applying: all ten checks return false.
SELECT has_table_privilege('anon', 'public.active_settings', 'TRUNCATE')   AS anon_active_settings_truncate;
SELECT has_table_privilege('anon', 'public.incubator_presets', 'TRUNCATE') AS anon_incubator_presets_truncate;
SELECT has_table_privilege('anon', 'public.incubator_sessions', 'TRUNCATE') AS anon_incubator_sessions_truncate;
SELECT has_table_privilege('anon', 'public.sensor_readings', 'TRUNCATE')   AS anon_sensor_readings_truncate;
SELECT has_table_privilege('authenticated', 'public.active_settings', 'TRUNCATE')   AS authenticated_active_settings_truncate;
SELECT has_table_privilege('authenticated', 'public.incubator_presets', 'TRUNCATE') AS authenticated_incubator_presets_truncate;
SELECT has_table_privilege('authenticated', 'public.incubator_sessions', 'TRUNCATE') AS authenticated_incubator_sessions_truncate;
SELECT has_table_privilege('authenticated', 'public.sensor_readings', 'TRUNCATE')   AS authenticated_sensor_readings_truncate;
SELECT has_table_privilege('anon', 'public.sensor_readings', 'DELETE')        AS anon_sensor_readings_delete;
SELECT has_table_privilege('authenticated', 'public.sensor_readings', 'DELETE')     AS authenticated_sensor_readings_delete;

-- ----------------------------------------------------------------------------
-- STEP 2 — FORWARD (the only statements that change privileges)
-- ----------------------------------------------------------------------------

-- A. Revoke TRUNCATE from both client roles on all four legacy tables.
REVOKE TRUNCATE ON TABLE
    public.active_settings,
    public.incubator_presets,
    public.incubator_sessions,
    public.sensor_readings
FROM anon, authenticated;

-- B. Revoke DELETE from both client roles on sensor_readings history.
REVOKE DELETE ON TABLE public.sensor_readings
FROM anon, authenticated;

-- ----------------------------------------------------------------------------
-- STEP 3 — POST-CHECKS (read-only — run these after applying)
-- ----------------------------------------------------------------------------
-- 3a. Verify TRUNCATE is no longer held by anon or authenticated on any of
--     the four tables (rows should not appear for those roles/privileges):
SELECT table_name, grantee, privilege_type
FROM information_schema.role_table_grants
WHERE table_schema = 'public'
  AND table_name IN (
    'active_settings', 'incubator_presets',
    'incubator_sessions', 'sensor_readings'
  )
  AND grantee IN ('anon', 'authenticated')
  AND privilege_type = 'TRUNCATE'
ORDER BY table_name, grantee;

-- 3b. Verify DELETE is no longer held by anon or authenticated on
--     sensor_readings:
SELECT table_name, grantee, privilege_type
FROM information_schema.role_table_grants
WHERE table_schema = 'public'
  AND table_name = 'sensor_readings'
  AND grantee IN ('anon', 'authenticated')
  AND privilege_type = 'DELETE';

-- 3c. Confirm service_role grants are unmodified by this migration:
--     This migration does not modify service_role grants; this query is
--     informational only and does not independently verify every possible
--     service_role privilege configuration.
SELECT table_name, grantee, privilege_type
FROM information_schema.role_table_grants
WHERE table_schema = 'public'
  AND table_name IN (
    'active_settings', 'incubator_presets',
    'incubator_sessions', 'sensor_readings'
  )
  AND grantee = 'service_role'
ORDER BY table_name, privilege_type;

-- ----------------------------------------------------------------------------
-- ROLLBACK (documented as SQL comments; not part of the forward path)
-- ----------------------------------------------------------------------------
-- Restores the observed direct grants on the four legacy tables:
--
-- GRANT TRUNCATE ON TABLE
--     public.active_settings,
--     public.incubator_presets,
--     public.incubator_sessions,
--     public.sensor_readings
-- TO anon, authenticated;
--
-- GRANT DELETE ON TABLE public.sensor_readings
-- TO anon, authenticated;
--
-- NOTE: Rollback restores the observed direct grants only. It does not
-- reconstruct any inherited, PUBLIC, or role-default privilege configuration
-- that may have existed outside of these direct grants.
-- ============================================================================
