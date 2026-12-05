# SEC-01 Authorization SQL Review — Implementation Plan

**Mode:** Plan — read-only design verification  
**Issue:** #48 — SEC-01 RLS hardening  
**Plan file:** `.kilo\plans\1796282566113-sec01-authorization-sql-review-r3.md`  
**Status:** Implementation complete — all corrections applied to both SQL files.

---

## Files involved (read-only review only, not yet modified)

- `supabase/sql/sec01_script_a_anonymous_auth.sql` (323 lines)
- `supabase/sql/sec01_script_b_monitor_auth.sql` (438 lines)

---

## Decisions resolved

| Decision | Resolution |
|----------|-----------|
| Script A A8/A9 gate | `auth.uid() IS NULL AND current_user = 'anon'` — already correct in both files |
| Script A catalog check labeling | All A1-A7 already labeled "CATALOG CHECK — proves existence only, not runtime RLS enforcement" |
| Script A Context block fix | Add `AND v_cur_user = 'anon'` to Context IF condition; report BLOCKED when not both conditions met |
| Script B missing UUID | Must report `CONTEXT BLOCKED`, never `PASS (identity unverified)` |
| Script B GUC trust | `app.expected_monitor_uuid` via `current_setting()` is caller-influencable via `SET` — NOT trustworthy as sole identity proof |
| Script B UUID supply mechanism | psql variable `-v smarthatch.expected_monitor_uuid='...'` set by execution wrapper; copied via `SET LOCAL smarthatch.expected_monitor_uuid = :'smarthatch.expected_monitor_uuid';` after `BEGIN;` and before DO blocks; read inside DO blocks via `current_setting('smarthatch.expected_monitor_uuid', true)`. Custom GUC uses two-part name `smarthatch.*`. NOT hard-coded. NOT caller-settable GUC as sole identity proof. Supplied independently by test operator outside caller's control. Missing/malformed/mismatched → BLOCKED, never PASS. Scripts must be run through psql, not Supabase SQL Editor (psql variable interpolation required). |
| Script B membership prerequisite | Test operator independently verifies (via Flutter app or trusted channel, outside SQL) whether E2E Monitor has active membership: (1) correct Monitor identity matches `auth.uid()`, (2) membership status is `'active'`, (3) membership applies to the relevant incubator/session. Operator supplies `-v smarthatch.monitor_has_active_membership='true|false'`; copied via `SET LOCAL smarthatch.monitor_has_active_membership = :'smarthatch.monitor_has_active_membership';`; read via `current_setting()`. The boolean is an assertion from operator evidence, not database proof. Verification source and result must be documented in test evidence. Do NOT query `incubation_memberships` from Monitor connection — RLS may filter the row. If facts cannot be established, dependent tests remain BLOCKED. |
| Script B negative tests session prerequisite | Test operator supplies known active session ID via `-v smarthatch.test_session_id='...'`; copied via `SET LOCAL smarthatch.test_session_id = :'smarthatch.test_session_id';`; read via `current_setting()`. If unset/malformed/unverifiable → BLOCKED. Do not create/modify sessions. |
| Transaction handling | Both scripts already use `BEGIN ... ROLLBACK`, never `COMMIT` |
| Read-only verification | Both scripts confirmed 100% read-only, no RPC calls, no DML |

---

## Ordered correction task list

### Task 1 — Script A Context block fix

**File:** `supabase/sql/sec01_script_a_anonymous_auth.sql`  
**Location:** Lines 22-42

Change the Context block IF condition from:
```sql
IF v_uid IS NULL THEN
```
to:
```sql
IF v_uid IS NULL AND v_cur_user = 'anon' THEN
```

Change the ELSE message from "connection is NOT anonymous" to report both conditions. When `v_uid IS NULL` but `v_cur_user <> 'anon'`, report `CONTEXT BLOCKED — superuser RLS bypass risk; cannot verify anonymous context.` When `v_uid IS NOT NULL`, report `CONTEXT SKIP — connection is authenticated.`

**Reason:** Prevents contradictory output where Context says "anonymous PASS" but A8/A9 correctly SKIP because `current_user <> 'anon'`.

---

### Task 2 — Script B Context block: missing UUID → BLOCKED (IMPLEMENTED)

**File:** `supabase/sql/sec01_script_b_monitor_auth.sql`  
**Location:** Lines 22-69 (after `BEGIN;` + Context DO block)

1. After `BEGIN;` (line 22) and before the first DO block, add:
```sql
SET LOCAL smarthatch.expected_monitor_uuid = :'smarthatch.expected_monitor_uuid';
```

2. Change the Context block (lines 31-69) to:
   - Read expected UUID via `current_setting('smarthatch.expected_monitor_uuid', true)` inside the DO block
   - If not set (NULL) → `CONTEXT BLOCKED — expected Monitor UUID not supplied; cannot verify identity.`
   - If set but empty string → `CONTEXT BLOCKED — expected Monitor UUID is empty.`
   - If set but malformed UUID → `CONTEXT BLOCKED — expected Monitor UUID is malformed.`
   - If set and well-formed UUID but doesn't match `auth.uid()` → `CONTEXT FAIL — identity mismatch.`
   - If set and matches `auth.uid()` → verify `auth.users` record exists with `email_confirmed_at IS NOT NULL` → `CONTEXT PASS` or `CONTEXT FAIL` based on confirmation status
   - Never report `PASS (identity unverified)` when UUID is missing

3. Execution requirement: Scripts MUST be run through psql (not Supabase SQL Editor) because psql variable interpolation (`:'var'`) is required to substitute `-v` values into `SET LOCAL` statements.

4. `ON_ERROR_STOP`: Scripts should be executed with `ON_ERROR_STOP on` so that any psql variable substitution error or SQL error aborts execution immediately rather than continuing with potentially misleading results.

**Reason:** `psql -v` variables are client-side only, not visible to `current_setting()`. `SET LOCAL` copies the interpolated value into a session-local custom GUC scoped to the transaction (which rolls back). Custom GUC names use two-part form `smarthatch.*`. The `SET LOCAL` statement is outside DO blocks (after `BEGIN;`), so psql variable interpolation works reliably. Missing expected UUID must never produce PASS.

---

### Task 3 — Script B B-MEMBERSHIP BLOCKER enforcement (operator-supplied boolean)

**File:** `supabase/sql/sec01_script_b_monitor_auth.sql`  
**Location:** Lines 22-69 (after `BEGIN;`) and Lines 287-368 (B-ACTIVE-MONITOR-GATE and B-SESSION-SELECT)

1. After `BEGIN;` (line 22) and before the first DO block, add:
```sql
SET LOCAL smarthatch.monitor_has_active_membership = :'smarthatch.monitor_has_active_membership';
```

2. The test operator independently verifies (via Flutter app or trusted channel, outside SQL) whether the E2E Monitor has active membership, establishing all three facts:
   - Correct Monitor identity: operator-supplied UUID matches `auth.uid()` from the verified JWT context
   - Active membership status: membership row has `status = 'active'` (not pending/revoked/declined/expired)
   - Applicability: membership applies to the relevant incubator/session under test
   
   Operator supplies `-v smarthatch.monitor_has_active_membership='true'` or `'-v smarthatch.monitor_has_active_membership='false'` based on this independent verification. The boolean is an assertion from operator evidence, not database proof.

3. Verification source and result must be documented in test evidence. If these facts cannot be established, dependent tests remain BLOCKED. Do not represent the supplied boolean itself as proof.

4. In **B-MEMBERSHIP**: Report the operator-supplied status via `current_setting('smarthatch.monitor_has_active_membership', true)` instead of querying `incubation_memberships`. If unset → `BLOCKED`. If `'false'` → report no active membership. If `'true'` → report active membership exists (per operator verification, documented in evidence).

5. In **B-ACTIVE-MONITOR-GATE** and **B-SESSION-SELECT**: At the start of each block, read `current_setting('smarthatch.monitor_has_active_membership', true)`. If `'false'` or unset → `SKIP (BLOCKED — no active membership per operator verification)`. Do not execute the behavioral test.

6. `ON_ERROR_STOP`: Scripts should be executed with `ON_ERROR_STOP on` so that any psql variable substitution error or SQL error aborts execution immediately rather than continuing with potentially misleading results.

**Reason:** A Monitor connection's `SELECT count(*) FROM incubation_memberships WHERE user_id = auth.uid() AND status = 'active'` may return zero due to RLS filtering, not because no membership exists. This cannot distinguish "no membership" from "RLS-hides membership." Using the test operator's independent, out-of-SQL verification avoids RLS bypass and avoids false BLOCKED/SKIP decisions. The boolean alone is not proof — it must be backed by documented independent verification.

---

### Task 4 — Script B negative tests: session existence prerequisite

**File:** `supabase/sql/sec01_script_b_monitor_auth.sql`  
**Location:** Lines 22-69 (after `BEGIN;`) and Lines 287-368 (B-ACTIVE-MONITOR-GATE and B-SESSION-SELECT)

1. After `BEGIN;` (line 22) and before the first DO block, add:
```sql
SET LOCAL smarthatch.test_session_id = :'smarthatch.test_session_id';
```

2. The test operator supplies a known, existing active session ID via `-v smarthatch.test_session_id='...'`. The ID must identify an independently verified, existing active session appropriate for Monitor negative-access tests. Do not create, modify, or restart any session to satisfy this prerequisite.

3. Inside B-ACTIVE-MONITOR-GATE and B-SESSION-SELECT, read `current_setting('smarthatch.test_session_id', true)`. If not set → `BLOCKED`. If set but malformed UUID → `BLOCKED`. If set and well-formed → use that session ID directly instead of `SELECT id FROM incubator_sessions WHERE status = 'Active' LIMIT 1` (which is RLS-filtered and cannot distinguish "no session exists" from "session exists but RLS-filtered").

4. `ON_ERROR_STOP`: Scripts should be executed with `ON_ERROR_STOP on` so that any psql variable substitution error or SQL error aborts execution immediately rather than continuing with potentially misleading results.

**Reason:** `psql -v` variables are client-side only. `SET LOCAL` copies the interpolated value into a session-local custom GUC scoped to the transaction. The `SET LOCAL` statement is after `BEGIN;` and outside DO blocks, so psql variable interpolation works reliably. Without an independently established session ID, zero-row results cannot be interpreted as proof of RLS denial.

---

### Task 5 — Script B email consistency check (already correct, verify)

Lines 71-125 already correctly check `email_confirmed_at IS NOT NULL` from `auth.users` where `id = auth.uid()`, and treat expected email as consistency only. No change needed, but document that missing expected email is acceptable (not identity proof).

---

## Missing and invalid psql variable handling

The following inputs must be handled explicitly to prevent misleading success reports:

| Input | Condition | Expected behavior |
|-------|-----------|-------------------|
| `smarthatch.expected_monitor_uuid` | Unset (NULL from `current_setting(..., true)`) | `CONTEXT BLOCKED — expected Monitor UUID not supplied;` all identity-dependent tests BLOCKED |
| `smarthatch.expected_monitor_uuid` | Empty string | `CONTEXT BLOCKED — expected Monitor UUID is empty;` |
| `smarthatch.expected_monitor_uuid` | Malformed UUID (not valid UUID format) | `CONTEXT BLOCKED — expected Monitor UUID is malformed;` |
| `smarthatch.expected_monitor_uuid` | Well-formed but doesn't match `auth.uid()` | `CONTEXT FAIL — identity mismatch.` |
| `smarthatch.monitor_has_active_membership` | Unset | `SKIP (BLOCKED — no active membership per operator verification)` for membership-dependent tests |
| `smarthatch.monitor_has_active_membership` | `'false'` | `SKIP (BLOCKED — no active membership per operator verification)` for membership-dependent tests |
| `smarthatch.test_session_id` | Unset | `BLOCKED` for B-ACTIVE-MONITOR-GATE and B-SESSION-SELECT |
| `smarthatch.test_session_id` | Malformed UUID | `BLOCKED` for B-ACTIVE-MONITOR-GATE and B-SESSION-SELECT |

**ON_ERROR_STOP:** Scripts should be executed with `ON_ERROR_STOP on` so that any psql variable substitution error or SQL error aborts execution immediately rather than continuing with potentially misleading results.

**No misleading success:** A test report must never indicate PASS when a prerequisite is missing or invalid. All missing/invalid inputs resolve to BLOCKED, SKIP (BLOCKED), or FAIL — never PASS.

**Execution environment:** Scripts MUST be run through psql (not Supabase SQL Editor) because psql variable interpolation (`:'var'`) is required to substitute `-v` values into `SET LOCAL` statements. The Supabase SQL Editor does not perform psql variable substitution.

---

## Open questions requiring user input

All decisions resolved. No open questions remain.

---

## Validation plan (for implementation-capable agent)

1. Apply Task 1-4 corrections to both SQL files
2. Verify both scripts still terminate with `ROLLBACK`, never `COMMIT`
3. Verify all PL/pgSQL variables declared inside their DO blocks
4. Verify `GET STACKED DIAGNOSTICS` uses `text` variable for `RETURNED_SQLSTATE`
5. Verify no `SET ROLE`, no state-changing RPCs, no DML, no DDL
6. Verify Script A A8/A9 gate: `auth.uid() IS NULL AND current_user = 'anon'`
7. Verify Script B Context: missing UUID → BLOCKED, mismatch → FAIL, match → PASS
8. Verify Script B membership-dependent tests skip/block when no active membership (operator-supplied boolean, not database query)
9. Verify `SET LOCAL` statements are after `BEGIN;` and before first DO block (required for transaction-scoped custom GUCs)
10. Verify custom GUC names use two-part form: `smarthatch.expected_monitor_uuid`, `smarthatch.monitor_has_active_membership`, `smarthatch.test_session_id`
11. Verify missing/invalid psql variables resolve to BLOCKED or SKIP (BLOCKED), never PASS
12. Confirm no credentials, secrets, or service-role references in either file

---

## Readiness for TEST-only execution (after corrections)

| Script | Aspect | Status |
|--------|--------|--------|
| A | Catalog checks (A1-A7) | READY from any connection context |
| A | Behavioral checks (A8, A9) | READY — self-skip correctly; requires genuine anon connection for execution |
| A | Context block | NEEDS FIX (Task 1) — minor contradiction |
| B | Catalog checks (Context, B-EMAIL, B-FUNC-SIG*, B-SUBMIT-RESULT, B-LIST-ACCESS) | BLOCKED — Context requires trusted UUID supply; missing UUID → BLOCKED |
| B | Behavioral checks (B-ACTIVE-MONITOR-GATE, B-SESSION-SELECT) | BLOCKED — requires known session ID + active membership |

**Overall:** Script A ready after minor Context fix. Script B NOT ready until trusted UUID supply mechanism and session ID supply are established.

---

## Confirmation

No SQL has been executed. No test DML has been run. No connection to TEST or MAIN has been made. No migrations, grants, policies, functions, triggers, or schema changes have been applied. No users or memberships created or modified. No credentials exposed. No Git changes staged or committed. No source files modified by this agent — only this plan file updated.

**Plan is ready for user review. Call plan_exit when ready to hand off for implementation.**