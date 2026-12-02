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

## Narrow decisions/blockers — ask, do not choose

1. **Lifecycle compatibility:** SHARE-01 v0.2 §§3/7 explicitly says owner approval
   shows Completed, keeps pending Active, and leaves manual-result 0.2 compatibility
   separate. D07 says result-only receipts must not set Completed/end_date or
   release the Active guard. Keep these as distinct APIs unless explicitly
   superseded. For this cutover, should owner approval change legacy session
   `status`/`end_date` (thereby releasing its unique Active guard), or should
   Completed be result/History presentation only with session release separate?
   This does not reopen approval of provisional results or owner review.
2. **Completed-result correction contract:** already approved in SHARE-01 §2.1.
   What append-only correction/version and readback/idempotency rules apply?
   Do not ship Active-only approval/one-approved-ever as a substitute.
3. **Legacy ownership and resource scope:** what explicitly verified mapping links
   preserved records/accounts and unscoped readings/settings to their batch/unit?
   Who may perform that separately authorized, audited assignment? No guess from
   the lone confirmed account, latest Active, record dates or owner/admin wording.
4. **Monitor slots:** the agreement says five active and refuses sixth invites;
   implementation reserves pending+active slots. Confirm whether pending invites
   reserve slots (and expiry notification behavior); do not merely relabel UI.

Already settled: verified monitor email, seven-day **invitation** expiry, five
monitors, provisional submissions, owner-only approval/settings/Start and no
ownership transfer in v0.2. No new accepted-membership expiry requirement inferred.
SMTP/provider, main backup/conflict/transfer order, restricted recovery rehearsal,
per-operation authorization and attribution, client compatibility, local SQL/
concurrency testing and separately authorized hosted cutover remain gates.
Anonymous account deletion is NOT part of this work or a routine deploy step.

## Verification (this lane)

- Node version: `v22.19.0`.
- `node --check test/backend/shared_access_local_sql.mjs`: PASS.
- Git blob of quarantined file matches original: `3c57f459ec039ff7c0300fd7d7113ee78b173da7`.
- `node --test test/backend/shared_access_review_static_test.mjs`: 8/8 PASS
  after correcting its initial Windows CRLF/blob comparison failure (7/8).
  Checks source safety properties only, not PostgreSQL parsing or RLS behavior.
- `Get-Command docker,psql,postgres,initdb,node,python -ErrorAction SilentlyContinue`:
  only Node/Python found. Common Docker/PostgreSQL install paths also absent.
- Disposable runner: **BLOCKED**, no local Docker executable/context; no install
  or download attempted. SQL/RLS/transaction/concurrency tests **NOT RUN**.
- Flutter/website/firmware tests: NOT RUN (outside this SQL/backend-docs lane).

The repeatable harness and its exact boundaries are documented in
[`supabase/drafts/shared-access-review/README.md`](../../supabase/drafts/shared-access-review/README.md).
