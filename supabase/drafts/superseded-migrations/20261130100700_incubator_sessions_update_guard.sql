-- ============================================================================
-- SEC-04 G5 — Restrict incubator_sessions UPDATE to Active → Completed only
-- ============================================================================
-- STATUS: PENDING - not yet applied to MAIN or TEST.
--
-- WHY THIS MIGRATION EXISTS
--   The existing policy "Anyone can update sessions" allows any client with
--   the anon key to UPDATE any incubator_sessions row to any values,
--   including reactivating Completed sessions or modifying Completed session
--   values (gap G5 in SEC-04 / issue #51).
--   The Flutter application's completeSession() already requires status = 'Active'
--   as a pre-check and sets status = 'Completed'. This migration enforces the
--   same rule at the database layer via RLS, so the guard cannot be bypassed
--   by direct Supabase REST requests.
--
-- EFFECTS (what this migration does)
--   * Drops "Anyone can update sessions" (FOR UPDATE, USING true, WITH CHECK
--     none) — removes unrestricted UPDATE for all roles.
--   * Drops "Allow all for authenticated users" (FOR ALL, USING true,
--     WITH CHECK true) — removes unrestricted all-command access for
--     authenticated role. SELECT and INSERT remain covered by "Anyone can
--     read sessions" and "Anyone can insert sessions"; DELETE remains
--     default-denied (no DELETE policy).
--   * Creates "Only complete active sessions" (FOR UPDATE, USING status =
--     'Active', WITH CHECK status = 'Completed') — permits UPDATE only when
--     the row is currently Active and the new status is Completed.
--
-- ROLLBACK (documented here, kept out of the forward path):
--   DROP POLICY "Only complete active sessions" ON "public"."incubator_sessions";
--   CREATE POLICY "Anyone can update sessions" ON "public"."incubator_sessions"
--     FOR UPDATE USING (true);
--   CREATE POLICY "Allow all for authenticated users" ON "public"."incubator_sessions"
--     TO "authenticated" USING (true) WITH CHECK (true);
--   Restores the pre-G5 state. Application-level pre-check in
--   lib/services/supabase_service.dart continues to work but database-level
--   protection against bypass is lost.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- STEP 1 — PRE-CHECKS (read-only). Run these FIRST. Do not proceed to Step 2
--          until the output is reviewed.
-- ----------------------------------------------------------------------------

-- 1a. List existing RLS policies on incubator_sessions:
SELECT polname, polcmd, rolname::text AS role
FROM pg_policy
JOIN pg_roles ON pg_policy.polrole = pg_roles.oid
WHERE polrelid = 'public.incubator_sessions'::regclass
ORDER BY polcmd, polname;

-- 1b. Verify current session status distribution:
SELECT status, count(*) AS row_count
FROM public.incubator_sessions
GROUP BY status;

-- ----------------------------------------------------------------------------
-- STEP 2 — FORWARD (the only statements that change the database)
-- ----------------------------------------------------------------------------

DROP POLICY "Anyone can update sessions" ON "public"."incubator_sessions";
DROP POLICY "Allow all for authenticated users" ON "public"."incubator_sessions";

CREATE POLICY "Only complete active sessions" ON "public"."incubator_sessions"
  FOR UPDATE
  USING (status = 'Active')
  WITH CHECK (status = 'Completed');

-- ----------------------------------------------------------------------------
-- STEP 3 — VERIFY
-- ----------------------------------------------------------------------------

--     SELECT polname, polcmd, rolname::text AS role,
--            pg_get_expr(polqual, polrelid) AS using_expr,
--            pg_get_expr(polwithcheck, polrelid) AS with_check_expr
--     FROM pg_policy
--     JOIN pg_roles ON pg_policy.polrole = pg_roles.oid
--     WHERE polrelid = 'public.incubator_sessions'::regclass
--     ORDER BY polcmd, polname;
--
-- Expected result:
--   Anyone can insert sessions   | INSERT  | (all roles)           | (null)                | true
--   Anyone can read sessions     | SELECT  | (all roles)           | true                  | (null)
--   Only complete active sessions| UPDATE  | authenticated, anon   | status = 'Active'     | status = 'Completed'
--
-- No DELETE policy should exist (default deny).
