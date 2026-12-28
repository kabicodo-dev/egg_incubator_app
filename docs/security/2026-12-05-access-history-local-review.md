# Owner access-history — local review evidence, 2026-12-05

Worktree: `smarthatch-backend-access-history-20261205`;
branch `work/backend-access-history-20261205`, base `c1dac4f`.
Scope: D42 own-incubation access-history read draft and existing notification
decimal-string session-ID consistency only. No frontend, firmware, automatic
migration, central backlog or decision-register edits.

## Implementation

- `supabase/drafts/shared-access-review/access_history_read.sql`: verified
  owner-only `shared_list_access_history(bigint)`, `api_version: 1`, existing
  durable audit rows, canonical decimal audit/session IDs, stable oldest-first
  ordering. Closed fields preserve stored nullable UUID attribution and recorded
  database time; no invented events or original occurrence-time claims.
- Raw audit `detail` and arbitrary action text are not exposed. Known actions
  are allowlisted; unknown action text becomes `other`. Raw table and column
  SELECT grants are revoked; no audit-writing capability is granted.
- `batch_access.sql`: both notification list/mark top-level `session_id`
  projections now use `::text`. Recipient scope, envelopes, UUID notification
  identity, type and payload/result UUID are unchanged.
- Exact client-facing contract:
  [Access-history read v1](../contracts/SmartHatch_Access_History_Read_v1_LOCAL_REVIEW.md).
  SQL ownership is not granted by an admin navigation entry or metadata.

## Fresh checks

Executed from this worktree:

```powershell
node --test test/backend/shared_access_review_static_test.mjs
node test/backend/shared_access_wasm_sql.mjs --run-disposable-local --runtime C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-pglite-0.3.14\package
```

- Static: **22 passed, 0 failed/skipped/cancelled**.
- `git diff --check`: passed (only Windows LF/CRLF checkout warnings).
- WASM: **all 11 SQL files passed**, PostgreSQL **17.5**, reviewed temporary
  `@electric-sql/pglite@0.3.14`, fresh in-memory synthetic database. Includes
  existing containment/batch/workspace tests and new history/notification checks.
- New assertions cover exact closed shape, bigint IDs above JavaScript's safe
  integer range, deterministic timestamp ties, null attribution, private detail
  and unknown-action sanitization, raw audit/sequence/helper denial,
  owner/foreign-owner/unassigned/null/nonexistent/accepted/pending/revoked monitor
  scope, unverified/anonymous/missing identity, forged admin claim, RLS defense
  under a temporary hypothetical grant, real persisted invite/submit audit
  attribution, notification recipient isolation, unchanged actual result UUID,
  large notification session IDs and nullable notification scope.
- History also executes in a SQL `begin read only` transaction: no audit-read
  logging, lazy expiry mutation or fabricated history is needed.

During development an initial SQL assertion exposed the earlier fixture's
intentionally revoked monitor; the new test now explicitly establishes active
membership before testing monitor submissions. An initial static read-only
regex matched the word UPDATE inside a REVOKE, corrected to target DML.
Final commands above were rerun successfully. Some other shell invocations
returned harness `opencode-pty request timed out` without command output; these
are not counted as successful executions.

## Boundaries / remaining verification

**LOCAL REVIEW ONLY / NOT DEPLOYABLE.** Sequential SQL does not establish
independent-connection concurrency or concurrent ownership-revocation
serialization. Native/Docker concurrency, real Supabase Auth/JWT/RLS deployment,
PostgREST bigint request coercion/error wrapping, Flutter/website SDK wiring,
hosted configuration, email delivery and hardware are **NOT RUN**.
The historical schema permits privileged audit mutation/cascade deletion; this
read projection is not a tamper-evident retention system. Clients gain no audit
mutation, ownership-assignment, global-admin or physical capability.

No hosted calls, migrations/deployments, account/ownership assignments,
configuration changes, tooling downloads/installations or hardware operations
were performed. Synthetic SQL inserts/grants exist only inside the disposable
test transaction and are rolled back.
