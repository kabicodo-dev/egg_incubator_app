-- ============================================================================
-- SEC-04 Proposal 2 — Enforce active_settings as a singleton
-- ============================================================================
-- STATUS: PENDING — not yet applied to MAIN or TEST.
--
-- WHY THIS MIGRATION EXISTS
--   The `public.active_settings` table has a primary key on `id` only and no
--   singleton constraint. Without one, concurrent first-time writes can both
--   pass the `limit(1)` probe and INSERT, creating multiple rows (gap G2).
--   Once the unique index exists, `lib/services/supabase_service.dart`
--   catches SQLSTATE 23505 on INSERT and recovers by rereading the winner
--   row and applying the update to it instead of crashing.
--
-- EFFECTS (what this migration does)
--   * Forward statement is `CREATE UNIQUE INDEX IF NOT EXISTS`, so if the
--     index already exists it is a NO-OP: zero rows read, zero rows written,
--     no lock taken, no notice of change.
--   * If the index is missing it is created as a partial unique index on
--     `((1))`, which permits at most one row in `active_settings` regardless
--     of column values.
--   * If MORE THAN ONE row already exists the statement FAILS and changes
--     nothing — resolve duplicates manually first. The MAIN row count was
--     previously verified as 1 (min_id=1, max_id=1), so this precondition
--     is satisfied.
--   * NO row is inserted, updated or deleted by this migration.
--   * NO RLS policy, grant, column, function, trigger, or application code
--     is changed.
--
-- ROLLBACK (documented here, kept out of the forward path):
--     DROP INDEX IF EXISTS public.active_settings_singleton;
--   Restores the pre-migration state. The application-level singleton race
--   recovery in lib/services/supabase_service.dart continues to work.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- STEP 1 — PRE-CHECKS (read-only). Run these FIRST. Do not proceed to Step 2
--          until the output is reviewed.
-- ----------------------------------------------------------------------------

-- 1a. Confirm active_settings contains zero or one row. STOP if more than one
--     row exists — duplicates must be resolved manually before the unique
--     index can be created.
--
SELECT count(*) AS row_count,
       min(id) AS minimum_id,
       max(id) AS maximum_id
FROM public.active_settings;

-- 1b. Confirm the singleton index does not already exist. If a matching row
--     appears, the safeguard is already live and Step 2 becomes a no-op.
--
SELECT schemaname, tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'public'
  AND tablename = 'active_settings'
  AND indexname = 'active_settings_singleton';

-- ----------------------------------------------------------------------------
-- STEP 2 — FORWARD (the only statement that changes the database)
-- ----------------------------------------------------------------------------

CREATE UNIQUE INDEX IF NOT EXISTS active_settings_singleton
    ON public.active_settings ((1));

-- ----------------------------------------------------------------------------
-- STEP 3 — VERIFY
-- ----------------------------------------------------------------------------

--     SELECT schemaname, tablename, indexname, indexdef
--     FROM pg_indexes
--     WHERE schemaname = 'public'
--       AND tablename = 'active_settings'
--       AND indexname = 'active_settings_singleton';
--
-- Expected definition:
--     CREATE UNIQUE INDEX active_settings_singleton
--         ON public.active_settings USING btree ((1));
-- ----------------------------------------------------------------------------
