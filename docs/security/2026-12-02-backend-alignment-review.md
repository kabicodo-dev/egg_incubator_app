# Backend alignment/security review — local only

Scope: branch based on `32d8411`; original checkout and existing worktrees not
edited. No hosted reads/writes, Auth operations, accounts deleted, deployment,
cloud transfer or hardware access in this lane. Main identity supplied by the
coordinator: `suopuhgtwyqkpupzvdng`; never inferred from `.env`.

D33 in `docs/shared-instructions-20261202-sol` supersedes test-first destination
for planning only. No shared instruction register is edited by this lane.

## Inventory corrections and provenance

The coordinator supplied an earlier **browser read-only** main-project inventory:
four legacy tables; sessions 1 (Completed), readings 0, settings 1, presets 3;
public functions/triggers 0; migration ledger 0; **single-active unique INDEX
exists**; Auth users 66 (65 anonymous, 1 confirmed); open RLS. No new hosted
verification was attempted. Zero triggers does not mean the index is absent.

The old report's "no database connection available" must not negate that earlier
browser inventory. Its assertion that an empty ledger proves manual schema
creation is unsupported: the ledger alone does not establish provenance. Its
"no substantial data" wording does not authorize discarding the completed batch,
accounts, settings or presets. Accounts/records/access transfer remains D33 scope.
Do not conflate this completed cloud row with the separately owner-reported
standalone batch, guess an owner, reconstruct Start, or duplicate either.

## Review of the withdrawn hardening candidate

| Finding | Consequence / local correction |
|---|---|
| Table REVOKE leaves independent column grants | Revoke SELECT/INSERT/UPDATE/REFERENCES per column as well as table ACLs, including PUBLIC; revoke related sequence access too |
| Verified-anyone settings/readings grants | Contradict SHARE-01 §§2/4/8 and D32: monitor cannot change settings or write telemetry and strangers cannot read other batches; deny these unscoped tables until mappings exist |
| Session UPDATE can rewrite `owner_user_id`; mirror only maintained on INSERT | Attribution drift despite ownership helper authorization; remove all direct client mutations; reject preexisting mirror conflict, never "repair" by guessing |
| Owner DELETE cascades memberships/results/audit | Audit/history are not append-only if parent deletion is allowed; deny direct client DELETE |
| Identity helper not wired to every RPC/policy | Accept/inbox/mark and raw linked-user policy branches can evade complete verified-identity gating; authoritative `auth.users.is_anonymous` also matters, not just a missing/default-false JWT claim |
| Maintenance expiry helper has no caller authorization | Exposed SECURITY DEFINER cross-session mutation; no replacement scheduler/admin path invented |
| Claim helper accepts arbitrary existing owner and silently ignores mirror conflict | Privileged reassignment without verified ownership proof, audit or transaction preconditions; no claim/transfer helper in containment |
| Active-only approval + unique approved result | Disables contract §2.1 completed-result corrections and changes lifecycle; not an unambiguous security fix |
| Duplicated session completion in trigger and submit/review RPCs | Security edits must not silently make the legacy API into manual-result 0.2 |
| Rollback omits changed functions/policies/grants/dependencies | Not a restore plan; reopening legacy public policies is not a safe rollback |

The unapplied hardening SQL was removed from automatic migration discovery and
preserved unchanged under `supabase/drafts/shared-access-review/`. Older applied/
historical migration bytes, names and locations are untouched.

`containment.sql` is a **non-deployable local containment candidate**, not a
replacement feature migration. It restores verified scoped read access only and
disables **all shared RPCs**, including inbox/list/invite/submit/review. This closes
incomplete RPC identity wiring by denial, not by pretending every RPC was repaired.
It intentionally breaks write/product flows. No row, owner, result, session status,
end date or single-active index is altered. No hosted enforcement is claimed.

## Approved answers and implementation slice — received 2026-12-02

Kath's explicit answers relayed by the coordinator:

1. **Reserve pending slots:** unexpired pending + active memberships together
   occupy at most five slots. Expired pending invitations free a slot. This
   resolves the earlier pending-versus-active wording question; do not ask again.
2. **Batch-specific settings:** each established batch owns its saved settings.
   Choices for a new batch remain a separate draft until that batch is established.
   No new physical-unit-level settings model is selected.

**Lifecycle clarification (not a new approval):** SHARE-01 v0.2 §3 lines 74–90
already intends batch Completed after owner approval, pending remains Active.
The SQL draft implements that legacy cloud status/end_date transition; its
existing partial unique index consequently no longer counts the completed row.
This is not physical Stop, hardware Start permission, source-evidence release,
or a DB02-MANUAL-RESULT-0.2 receipt. That separate result-only interface retains
its own unchanged semantics (§7 lines 210–211; DB-02 delta lines 21–28).
My initial question treating SHARE-01 completion as undecided is withdrawn.

`supabase/drafts/shared-access-review/batch_access.sql` layers a reviewed subset
over containment in the disposable harness, never automatic migrations:

- New `incubation_batch_settings` and `incubation_batch_readings` reference
  existing bigint sessions with restrictive FKs. No global legacy row is copied,
  relinked, updated or removed. New batch drafts are not persisted by this API.
- Only verified owner/accepted-monitor scoped reads. Settings mutation is an
  owner-only audited RPC on an existing Active session. Numeric shape/finite
  checks are not adoption of safety limits or species-profile authority.
- Readings have **no client write grants or ingestion RPC**, including for
  verified owners. Synthetic privileged inserts exist only in the test fixture.
  Source/session trust, source-evidence schema and acquisition provenance remain
  unimplemented; `received_at` is never represented as acquisition time.
- Six redefined RPCs initialize via the verified-identity helper: settings save,
  invite, accept, revoke, submit, review. Other existing shared RPCs remain
  disabled; this is NOT complete application compatibility. Inbox/read lists
  can be inspected through scoped tables in the harness; frontend wiring is absent.
- Pending expiry is lazy on owner invite, with persistent owner notification and
  audit. Five-slot enforcement excludes expired pending rows. Session locks
  serialize invitation/accept/revoke, settings, submission and review operations.
- Ownership is immutable, direct table/column writes and sequence access remain
  denied to PUBLIC/anon/authenticated, and legacy assignments are not enabled.
- Legacy presets keep existing reference-read visibility, but table/column writes,
  TRUNCATE and sequence privileges are revoked too; catalog rows are preserved.
- Result counts require known positive session quantity and bounded integer
  counts. Provisional submissions do not complete sessions. Returns preserve
  original submissions; approval completes the cloud record once, with audit.
  Final results cannot be modified by this initial model.

## Remaining gates — not reopened design questions

- **Legacy mapping/assignment:** identify exact verified account/record mappings
  and separately authorize an attributable assignment procedure. No guess from
  the lone confirmed account, latest Active, dates or owner/admin wording.
  Unassigned history and legacy global settings/readings remain preserved and
  unavailable through normal client roles, not deleted or falsely attributed.
- **Authoritative ingestion:** future mapping must validate session/source identity;
  owner login alone is insufficient. Ingestion remains disabled; no hardware work.
- **Completed-result corrections:** owner capability is already approved in
  SHARE-01 §2.1, but revision/readback/idempotency implementation is deferred.
  Its absence is an explicit initial-release limitation, not a reason to reopen
  approval or block the initial immutable recording/approval model.
- Outbound email/provider, frontend compatibility for new tables/RPCs, missing
  list/inbox/mark RPC repair, selected profile provenance, local SQL/concurrency
  execution, backup/conflict/transfer plan, restricted restore rehearsal and
  separately authorized hosted cutover remain implementation/execution gates.
  No automatic ledger repairs or anonymous account deletion are in scope.

No unresolved settings-scope, slot-reservation or approval-completion product
choice is being invented by this draft.

## Verification (this lane)

- Node version: `v22.19.0`.
- `node --check test/backend/shared_access_local_sql.mjs`: PASS.
- Git blob of quarantined file matches original: `3c57f459ec039ff7c0300fd7d7113ee78b173da7`.
- `node --test test/backend/shared_access_review_static_test.mjs`: 8/8 PASS
  after correcting its initial Windows CRLF/blob comparison failure (7/8).
  Initial containment commit only; expanded batch-draft static checks are
  separately reported in the follow-up handoff. These are source safety checks,
  not PostgreSQL parsing or RLS behavior.
- Follow-up expanded static suite: `node --test test/backend/shared_access_review_static_test.mjs`
  **15/15 PASS**. `node --check` on `shared_access_local_sql.mjs` and
  `shared_access_concurrency.mjs`: PASS. `git diff --check`: PASS.
- `node test/backend/shared_access_local_sql.mjs --run-disposable-local --batch-access`:
  **BLOCKED** at local Docker context preflight. No PostgreSQL assertions or
  multi-connection races executed; no download/install/hosted fallback.
- `Get-Command docker,psql,postgres,initdb,node,python -ErrorAction SilentlyContinue`:
  only Node/Python found. Common Docker/PostgreSQL install paths also absent.
- Disposable runner: **BLOCKED**, no local Docker executable/context; no install
  or download attempted. SQL/RLS/transaction/concurrency tests **NOT RUN**.
- Flutter/website/firmware tests: NOT RUN (outside this SQL/backend-docs lane).

The repeatable harness and its exact boundaries are documented in
[`supabase/drafts/shared-access-review/README.md`](../../supabase/drafts/shared-access-review/README.md).
