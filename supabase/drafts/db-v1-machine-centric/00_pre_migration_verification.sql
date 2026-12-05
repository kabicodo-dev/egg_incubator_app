-- ============================================================================
-- SmartHatch DB v1 — PRE-MIGRATION VERIFICATION   *** DRAFT / READ-ONLY ***
-- ============================================================================
-- PURPOSE: capture the production baseline and prove this IS the production
--          project BEFORE any migration attempt. Safe to run any number of
--          times: everything runs inside BEGIN TRANSACTION READ ONLY / ROLLBACK.
--
-- TARGET — two distinct invocations; the guards below apply UNCHANGED to both:
--   (A) PROPOSED SCRATCH PATH — PENDING SEPARATE AUTHORIZATION (local stack,
--       per 09 Option A1); the stack must already be restored to the production
--       baseline (08 §4) so every guard passes honestly:
--           supabase db query -f <this file>   (DEFAULT target = LOCAL; no flags —
--           --local is deprecated v3/removed v4; Target-line + CLI-version notes:
--           README §Safety guards)
--       Scratch commands carry NO project ref and never name a hosted target.
--   (B) FUTURE PRODUCTION INVOCATION — NOT approved, NOT executed; requires
--       separate written authorization plus the full README readiness gates:
--           supabase db query --linked --project-ref suopuhgtwyqkpupzvdng -f <this file>
--       (explicit production ref on every production command only)
--          (The CLI returns only the LAST result set of a multi-statement
--           request, so this file aggregates everything into ONE json payload.)
--
-- OUTPUT:  save the payload (sanitized, no credentials) as the pre-migration
--          baseline; 03_post_migration_verification.sql re-emits the same
--          measures for manual side-by-side comparison.
-- ============================================================================

BEGIN TRANSACTION READ ONLY;
SET LOCAL statement_timeout = '60s';

-- Fail-closed baseline guards — MIRRORS Step 0 of 01_migration.sql one-for-one
-- (guards A, B, C, C2, C3, D, D2, E), so a passing preflight proves the
-- migration's own guards will pass too. Conditions test the production
-- BASELINE (shared with a restored scratch, 08 §4); failure messages keep
-- their original wording. Read-only: raising here changes nothing.
DO $pre$
BEGIN
  IF to_regnamespace('supabase_migrations') IS NULL THEN
    RAISE EXCEPTION 'PRE-GUARD A FAILED: not the production project (supabase_migrations absent).';
  END IF;
  IF to_regclass('public.incubators') IS NOT NULL
     OR to_regclass('public.incubation_memberships') IS NOT NULL
     OR to_regclass('public.incubation_results') IS NOT NULL THEN
    RAISE EXCEPTION 'PRE-GUARD B FAILED: migration objects already present (already applied or wrong project).';
  END IF;
  IF (SELECT count(*) FROM public.incubator_sessions
       WHERE id = 4 AND status = 'Completed' AND egg_type = 'Chicken'
         AND egg_quantity = 6 AND eggs_hatched = 5) <> 1 THEN
    RAISE EXCEPTION 'PRE-GUARD C FAILED: session id=4 baseline mismatch — STOP and re-review.';
  END IF;
  IF (SELECT count(*) FROM public.incubator_sessions) < 1
     OR (SELECT count(*) FROM public.incubator_presets) <> 3
     OR (SELECT count(*) FROM public.active_settings) <> 1 THEN
    RAISE EXCEPTION 'PRE-GUARD C2 FAILED: row-count baseline mismatch (sessions>=1, presets=3, settings=1 expected).';
  END IF;
  IF (SELECT count(*) FROM auth.users) < 65 THEN
    RAISE EXCEPTION 'PRE-GUARD C3 FAILED: auth.users below production baseline — wrong project?';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='public'
                   AND indexname = 'incubator_sessions_single_active') THEN
    RAISE EXCEPTION 'PRE-GUARD D FAILED: global one-active index missing.';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='public'
               AND indexname = 'incubator_sessions_single_active_per_owner') THEN
    RAISE EXCEPTION 'PRE-GUARD D2 FAILED: per-owner active index present — does not match approved design.';
  END IF;
  IF (SELECT count(*) FROM pg_policies
       WHERE schemaname = 'public' AND tablename = 'incubator_sessions'
         AND policyname IN ('Allow all for authenticated users','Anyone can insert sessions',
                            'Anyone can read sessions','Anyone can update sessions')) <> 4 THEN
    RAISE EXCEPTION 'PRE-GUARD E FAILED: legacy session policies not as expected.';
  END IF;
END
$pre$;

SELECT json_build_object(
  'observed_at', now(),
  'read_only', current_setting('transaction_read_only'),
  'database', current_database(),

  -- Row baselines (compare with post-migration; must be IDENTICAL afterwards)
  'row_counts', (SELECT json_agg(x) FROM (
      SELECT 'incubator_sessions' AS tbl, count(*) AS n, min(id) AS min_id, max(id) AS max_id
      FROM public.incubator_sessions
      UNION ALL SELECT 'active_settings', count(*), min(id), max(id) FROM public.active_settings
      UNION ALL SELECT 'incubator_presets', count(*), min(id), max(id) FROM public.incubator_presets
      UNION ALL SELECT 'sensor_readings',  count(*), min(id), max(id) FROM public.sensor_readings) x),

  -- Content fingerprints: post-migration values must match these EXACTLY
  -- (the migration may add columns, but no existing value may change).
  'content_fingerprint', (SELECT json_agg(x) FROM (
      SELECT 'incubator_sessions' AS tbl,
             coalesce(md5(string_agg(row(id, egg_type, start_date, status, egg_quantity,
                                         end_date, eggs_hatched, temperature)::text,
                                      E'\n' ORDER BY id)), 'EMPTY') AS md5
      FROM public.incubator_sessions
      UNION ALL
      SELECT 'active_settings',
             coalesce(md5(string_agg(row(id, egg_type, target_temperature, target_humidity,
                                         incubation_days)::text, E'\n' ORDER BY id)), 'EMPTY')
      FROM public.active_settings
      UNION ALL
      SELECT 'incubator_presets',
             coalesce(md5(string_agg(row(id, egg_type, target_temperature, target_humidity,
                                         incubation_days)::text, E'\n' ORDER BY id)), 'EMPTY')
      FROM public.incubator_presets) x),

  -- The preserved production record, verbatim
  'session4', (SELECT json_agg(x) FROM (
      SELECT id, egg_type, status, start_date, end_date, egg_quantity, eggs_hatched, temperature
      FROM public.incubator_sessions WHERE id = 4) x),

  'settings_row', (SELECT json_agg(x) FROM (
      SELECT id, egg_type, target_temperature, target_humidity, incubation_days
      FROM public.active_settings ORDER BY id) x),

  'preset_rows', (SELECT json_agg(x) FROM (
      SELECT id, egg_type, target_temperature, target_humidity, incubation_days
      FROM public.incubator_presets ORDER BY id) x),

  -- Legacy policies (their verbatim DDL is the rollback restore source)
  'legacy_policies', (SELECT json_agg(x) FROM (
      SELECT tablename, policyname, roles::text AS roles, cmd, qual, with_check
      FROM pg_policies WHERE schemaname = 'public'
      ORDER BY tablename, policyname) x),

  'indexes', (SELECT json_agg(x) FROM (
      SELECT indexname, indexdef FROM pg_indexes
      WHERE schemaname = 'public' ORDER BY indexname) x),

  'constraints', (SELECT json_agg(x) FROM (
      SELECT conrelid::regclass::text AS rel, conname, pg_get_constraintdef(oid) AS def
      FROM pg_constraint WHERE connamespace = 'public'::regnamespace
      ORDER BY 1, 2) x),

  'functions_with_acl', (SELECT json_agg(x) FROM (
      SELECT p.proname, pg_get_function_identity_arguments(p.oid) AS args,
             coalesce(p.proacl::text, '<default>') AS acl,
             coalesce(p.proconfig::text, '<none>') AS search_path_config
      FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname = 'public' ORDER BY 1, 2) x),

  'event_triggers', (SELECT json_agg(x) FROM (
      SELECT evtname, evtevent, evtowner::regrole::text AS owner
      FROM pg_event_trigger ORDER BY 1) x),

  'sensor_grants_before', (SELECT json_agg(x) FROM (
      SELECT grantee, privilege_type FROM information_schema.table_privileges
      WHERE table_schema='public' AND table_name='sensor_readings'
      ORDER BY grantee, privilege_type) x),

  -- COMPLETE legacy ACL baseline BEFORE migration (review item 2).
  -- information_schema.table_privileges was insufficient for exact restoration:
  -- it omits MAINTAIN (PG17) and information_schema.sequence_privileges does
  -- not exist at all. This uses aclexplode over relacl instead: exact privilege
  -- sets (incl. MAINTAIN 'm'), GRANTOR, and grant-option bits for every legacy
  -- table AND sequence. Mode B's B3 assertions are written against THIS shape.
  'legacy_acl_before', (SELECT json_agg(x) FROM (
      SELECT c.relname AS object,
             CASE c.relkind WHEN 'r' THEN 'table' ELSE 'sequence' END AS kind,
             gr.rolname AS grantor, r.rolname AS grantee,
             a.privilege_type, a.is_grantable
      FROM pg_class c
      CROSS JOIN LATERAL aclexplode(
               coalesce(c.relacl, acldefault(CASE c.relkind WHEN 'r' THEN 'r' ELSE 'S' END, c.relowner)))
             AS a(grantor, grantee, privilege_type, is_grantable)
      JOIN pg_roles r  ON r.oid  = a.grantee
      JOIN pg_roles gr ON gr.oid = a.grantor
      WHERE c.relnamespace = 'public'::regnamespace
        AND c.relkind IN ('r','S')
      ORDER BY 1, 5, 4, 6) x),

  -- Platform default ACLs BEFORE migration: 01's grant logic assumes production-
  -- equivalent defaults (it REVOKEs from defaults but never blanket-GRANTs
  -- function EXECUTE). The scratch restore VERIFIES this instead of blanket-
  -- revoking defaults (rationale in 08 §4.3).
  'default_acls_before', (SELECT json_agg(x) FROM (
      SELECT n.nspname AS schema, d.defaclobjtype AS obj_type, d.defaclacl::text AS acl
      FROM pg_default_acl d
      JOIN pg_namespace n ON n.oid = d.defaclnamespace
      ORDER BY 1, 2) x),

  'auth_users_count', (SELECT count(*) FROM auth.users),

  'baseline_note', 'Values recorded by 00_pre_migration_verification.sql; compare with 03_post_migration_verification.sql output.'
) AS payload;

ROLLBACK;
