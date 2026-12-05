-- ============================================================================
-- SEC-01 — Add user_id column to incubator_sessions for row ownership
-- ============================================================================
-- STATUS: PENDING - not yet applied to MAIN or TEST.
--
-- PURPOSE
--   Add a user_id column to incubator_sessions so RLS policies can enforce
--   row ownership: only the verified user who owns a session may modify it.
--   Without this column, auth.uid() can only distinguish anonymous vs verified
--   users, not which user owns which session.
--
-- SCOPE
--   Single ALTER TABLE adding a nullable user_id column (uuid) to
--   public.incubator_sessions. Nullable to avoid breaking existing rows that
--   have no known owner; backfill and NOT NULL enforcement are separate steps.
--
-- RATIONALE
--   The approved SmartHatch authorization model requires verified registered
--   users for session operations. Row-level ownership requires a column to
--   reference. service_role is unaffected (bypasses RLS).
--
-- PRE-CHECKS (read-only — run these first against MAIN):
-- ----------------------------------------------------------------------------
-- 1a. Confirm incubator_sessions has no user_id column:
SELECT column_name, data_type, is_nullable
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'incubator_sessions'
ORDER BY ordinal_position;

-- 1b. Confirm no existing user_id column exists under any name:
SELECT column_name
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'incubator_sessions'
  AND column_name ILIKE '%user%';

-- ----------------------------------------------------------------------------
-- STEP 2 — FORWARD (the only statements that change the database)
-- ----------------------------------------------------------------------------
-- IF NOT EXISTS keeps this migration idempotent: re-running it, or running it
-- against a database that already has the column, is a safe no-op instead of an
-- error. The read-only pre-checks above are still the primary guard.

ALTER TABLE public.incubator_sessions
  ADD COLUMN IF NOT EXISTS user_id uuid;

-- ----------------------------------------------------------------------------
-- STEP 3 — POST-CHECKS (read-only — run these after applying)
-- ----------------------------------------------------------------------------
-- 3a. Verify user_id column exists:
SELECT column_name, data_type, is_nullable
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'incubator_sessions'
  AND column_name = 'user_id';

-- 3b. Verify row count unchanged (no data loss):
SELECT count(*) AS row_count FROM public.incubator_sessions;

-- ----------------------------------------------------------------------------
-- ROLLBACK (documented as SQL comments; not part of the forward path)
-- ----------------------------------------------------------------------------
-- ALTER TABLE public.incubator_sessions DROP COLUMN user_id;
--
-- NOTE: Rollback drops the column entirely. Any data written to user_id after
-- applying this migration will be lost. Do not roll back after applications
-- depend on user_id being populated.
-- ============================================================================
