# Main rollout review — 6 December 2026

**LOCAL REVIEW ONLY; NOT READY FOR HOSTED EXECUTION.** Base `feb6b7a`.
Target is main `suopuhgtwyqkpupzvdng` / egg incubator, never historical test.
This lane made **no hosted request** of its own; the coordinating session ran
the read-only preflight recorded below (no hosted write, account change or
hardware connection).
The user requested a test APK and approved backend preparation for tomorrow;
that is not approval to execute this newly assembled SQL manifest.

## Current evidence and concrete gaps

- **Hosted read-only preflight RAN and CONFIRMED the expected shape.** The
  coordinating session executed `supabase/preflight/main_project_readonly_20261206.sql`
  (parent's integration worktree; this lane neither edited nor ran it) against
  live main `suopuhgtwyqkpupzvdng` ("egg incubator"), read-only, reported
  2026-12-07. Verified ground truth for this record:
  - PostgreSQL 17.11, database `postgres`, timezone UTC; migration ledger table
    EXISTS with row_count 0.
  - Exactly 4 public tables, 22 columns total; types match `preconditions.sql`
    exactly: `incubator_sessions` (id bigint identity BY DEFAULT NOT NULL,
    egg_type text, start_date timestamp WITHOUT time zone with default, status
    text with default, egg_quantity integer NOT NULL with default, end_date
    timestamptz, eggs_hatched integer with default, temperature numeric),
    `active_settings` 5 cols, `sensor_readings` 4 cols, `incubator_presets`
    5 cols.
  - Zero public functions, zero user triggers.
  - Unique partial index `incubator_sessions_single_active` ON (status) WHERE
    (status = 'Active'::text), valid, indisready.
  - `auth.users.is_anonymous` boolean column EXISTS.
  - RLS enabled but NOT forced on all 4 tables; 12 permissive policies (open
    public INSERT/SELECT/UPDATE on sessions/settings/readings, public SELECT on
    presets); broad anon+authenticated grants (34 table grants, 148 column
    grants) — exactly the permissive exposure `containment.sql` is meant to
    close.
  - 6 indexes total, 4 PK constraints, no FK/check constraints, no storage
    buckets.
  - Row counts: active_settings 1, incubator_presets 3, incubator_sessions 1
    (id 4, status Completed, unowned), sensor_readings 0.
  - Auth dashboard settings: user signups ENABLED, anonymous sign-ins ENABLED,
    confirm email DISABLED, Email provider ENABLED, all other providers disabled.
- The preflight confirms the guarded subset only. It is a dated snapshot, **not**
  the full protected catalog audit under "Main schema reconciliation gate"
  below (default privileges, role memberships, extensions/publications, routine
  ACL, sequences/current values and Auth helper behavior still need operator
  comparison), not ongoing verification, and not authorization to execute
  anything on main. Parent also reports its two static tests and local PGlite
  syntax PASS. This lane still makes no hosted request of its own.
- Historical `20260929070513_remote_schema.sql` creates already-existing tables,
  identity sequences/constraints and open policies; restores broad table,
  sequence, function/default grants; changes extensions/publication ownership.
  Never replay it. The second September snapshot is empty here. Zero ledger
  is not permission to replay history or mark migrations applied.
- The November shared migration is explicitly historical test-only and enables
  old RPC/direct write paths. Drafts require its base objects, absent in the
  dated main inventory. Do not run the whole migration even temporarily.
- `workspace_read.sql` requires legacy `start_date` **timestamp without time
  zone**. A different main type must stop execution, not trigger a timestamp cast.
  Unknown original timezone stays null; no verified elapsed day is manufactured.
- Main-compatible bootstrap below selects additive schema/helper/trigger
  definitions only. Replaced legacy trigger/helper bodies exist only within one
  transaction; historical client RPCs/policies/grants are never installed.
- Original containment omitted presets; batch draft revoked preset table ACL but
  not separate column/sequence ACL. `finalize.sql` closes that gap and replaces
  preset policies with read-only reference access. Preset values are unchanged.
- Existing broad default privileges are **not** changed globally. New objects'
  final ACL are explicitly restricted before commit. Future DDL needs the same
  review. Service-role/bypass-RLS/operator credentials remain privileged; client
  permission tests do not protect against administrator misuse.
- Current legacy session 4 is Completed, not proof of the occupied physical batch.
  Candidate yields an empty workspace for unassigned verified users. Therefore
  it cannot honestly deliver a populated owner/admin test account without a
  separately approved evidence-based mapping/provisioning decision.

## Exact candidate and review manifest

No migration files are modified or moved. `assemble.mjs` is a deterministic,
read-only SQL assembler, **not a deployment tool**:

```powershell
node supabase/drafts/main-rollout-review/assemble.mjs --manifest
node supabase/drafts/main-rollout-review/assemble.mjs --print
```

`--print` emits the exact UTF-8/LF SQL bytes (no extra newline). Candidate:
**64,623 bytes**, SHA-256
`3531432f9f9e4a69a63580e842d02218858b5627ff92c499ec1055da5467e31e`.
Inputs and their source hashes use UTF-8 with CRLF normalized to LF, making
review stable across Windows/Git checkout line-ending conversion.
`MANIFEST.json` pins the recorded inputs/order. Any content change requires
regeneration, rerun and renewed review; the assembler is not a hash verifier.

Order inside **one BEGIN/COMMIT**, with 5-second lock and 60-second statement
timeouts:

1. `preconditions.sql`: local-only opt-in, four-table/22-column expected shape,
   known column types, no public functions/user triggers, compatible unique
   Active index, required Auth anonymous flag.
2. November base subset: first `alter table public.incubator_sessions` through
   internal audit helper, before section 6; owner nullable column/index, five
   shared tables/indexes, helpers and triggers only. No backfill.
3. `containment.sql`: table/column/sequence ACL cleanup and scoped read policies.
4. `batch_access.sql`: scoped settings/readings schema, approved reservation cap,
   hardened mutation/read RPCs and immutable ownership/result protection.
5. `workspace_read.sql`: account-scoped string-ID workspace/session projection,
   pending invitations, own-incubation administration capabilities.
6. `access_history_read.sql`: owner-only sanitized audit and notification IDs.
7. `finalize.sql`: read-only presets, including independent column/sequence ACL.

All four existing draft opt-in checks remain in the assembled transaction.
`smarthatch.disposable_local_review=yes` is a local test flag, **not hosted
authorization**. Do not set it on main, remove guards, or execute printed SQL
there. A hosted-ready copy must be explicitly reviewed with new target-bound
preconditions and hash, not silently repurpose these local safeguards.
`restrictive_recovery.sql` is a separately reviewed restriction option, not
part of forward order and not authorization to execute.

## Main schema reconciliation gate

Parent/operator must privately retain a dated metadata snapshot, not private
rows in Git. Compare: full column order/type/nullability/default/identity,
PK/unique/FK/check constraints, actual index definition/predicate/validity,
table owners/RLS/force-RLS, table **and column** ACL, sequences/ACL/current values,
all policies/roles, routines/signatures/owners/search paths/ACL, user triggers,
extensions and publications, default privileges and role memberships, migration
ledger, and Auth helper compatibility (`auth.uid()`, `auth.jwt()`, verified-email
and `is_anonymous` columns). Inspect extra schemas exposed through PostgREST.
Use public catalog metadata/fingerprints for review; private row/account
identifiers and raw policy/function bodies need not be publicly disclosed.
Protected operator review may compare exact catalog definitions privately.
The executable guard is a conservative subset, **not the full metadata audit**.
Unexpected catalog objects or differences require a revised candidate and tests.

Record aggregate row/status/ownership counts and protected consistency hashes
at cutover; preserve session 4 and all four legacy tables byte-for-byte except
the additive null owner column. Do not remap global settings/readings to a batch.
Preserve preset numerical content; any approved correction is a separate change.
Retain existing index, IDs, sequence values and timestamps. No repair, account
deduplication, ledger stamping, test-data transfer or legacy session claim.

## Protected backup and restore — gate, not completed work

Before hosted writes, an explicitly authorized operator must:

1. Identify backup custodian, encrypted storage/access policy, retention and
   restore target. Never commit dumps, Auth rows, emails, tokens, connection
   strings, `.env`, CLI link metadata or privileged keys. Share hashes/counts,
   not dump content. Do not put credentials in command arguments or logs.
2. Establish a maintenance/cutover window and pause relevant application writes
   **without touching Arduino/hardware**. Confirm no privileged integration will
   write concurrently. If this cannot be guaranteed, stop.
3. Take a consistent recoverable main backup covering legacy/shared public data,
   catalog/ACL/policies/functions/triggers/default grants, sequence state and
   migration ledger. Auth identities/bindings must be recoverable through the
   platform-supported protected backup procedure; ordinary public-schema export
   is not an Auth backup. Record platform backup/PITR availability and restore
   limitations; do not assume a free-plan snapshot exists.
4. Hash encrypted artifacts and record time/project/custodian. Take a separate
   schema/catalog snapshot; never treat CSV exports alone as a full backup.
5. Rehearse restore into a **separately authorized protected isolated target**,
   with outbound email/jobs/webhooks disabled and no real hardware/client access.
   Check IDs, all legacy values, ownership/result/audit relationships, Auth
   identity continuity, sequence positions, indexes and ACL. Do not copy real
   data into the synthetic developer fixture or historical test project.
6. Run exact candidate against a compatible isolated schema, complete native
   multi-connection races, and retain restore timing/results. Missing protected
   backup/rehearsal is BLOCKED, not a reason to skip data preservation.

No backup was taken, real-data restore rehearsed or hosted change made here.

## Future cutover and narrow recovery

Only after updated catalog review + protected backup rehearsal + exact
candidate approval: verify main target through trusted operator tooling,
capture before evidence, apply the newly reviewed target-bound transaction
with stop-on-error and no automatic retries. SQL error before COMMIT means
ROLLBACK; lost connection/ambiguous COMMIT means inspect catalog and transaction
outcome before retrying. This bootstrap intentionally fails on second application
instead of treating partial state as safe.

Post-commit, compare protected legacy data/sequence/index evidence, ACL/policies
and function signatures. Refresh PostgREST schema cache only under the approved
execution scope. Keep clients gated until acceptance is verified. Never repair
breakage by replaying `remote_schema` or restoring permissive access.

On exposure/failure, stop client rollout and obtain incident permission for a
target-bound version of `restrictive_recovery.sql`: revoke client table/column/
sequence access and shared/internal RPC EXECUTE, retaining rows/definitions/
policies/indexes and private operator access. It produces a closed unavailable
workspace, not previous open access. Its local synthetic rehearsal passes;
hosted recovery approval and real backup/restore rehearsal remain outstanding.
Do not DROP new tables/owner column or delete results/audit/notifications. Never
reverse a real approved completion to Active merely to restore a unique-index
slot. Repair forward with reviewed SQL or use protected restore after separate
approval; reconcile any post-backup writes first. Auth restore/deletion and
physical Stop are never implicit recovery steps.

## Account, invitation and result acceptance

- Website and APK use one main Auth system, public URL/public client key only.
  Missing config fails closed; no `.env`/test-project fallback, anonymous
  bootstrap, signup-selected admin role or browser-local role grant.
- Confirm verified/unverified/anonymous/unassigned behavior, login/logout/account
  switching, cache isolation and both ordinary/Admin entry. Admin derives only
  from verified own-incubation bindings, not entry intent or metadata.
- Obtain explicit user decision on legitimate legacy account/record mapping,
  conflicts and whether tomorrow's scope is account-only/empty workspace or
  separately authorized data provisioning. Never infer the one confirmed account
  owns session 4 or that session 4 is the running batch.
- Auth/SMTP/redirect/callback/recovery settings and sender/delivery choices need
  their own decision/execution scope. Existing deferred email-return choice is
  not solved here. SQL persists invitations/in-app inbox; **it sends no invitation
  email**. Ask whether an in-app invitation discovered after verified signup/
  login is the accepted initial delivery path, or a separate email lane is needed.
- On synthetic/local accounts: owner invite, duplicate invite, seven-day expiry,
  five **unexpired pending + active** cap, concurrent invite/accept/revoke races,
  verified matching-email acceptance and revocation immediately denying access.
  Stranger/unverified/anonymous/monitor cannot claim/transfer/start or edit.
- Monitor count must be integer 0..original positive egg quantity. Submission
  stays provisional/Active; owner return preserves prior result and permits new
  submission; owner approval atomically makes cloud Completed and stores final
  count/notifications/audit. Replays/races cannot overwrite final results.
  Completed corrections remain unavailable. Cloud completion is **not Stop**.
- Inspect owner-only sanitized access history, string-safe bigint IDs, private
  notifications, account-scoped reads and direct table/RPC bypass denial.
  Hosted integration testing needs explicit account/data write permission; never
  upload local simulator accounts/history or create synthetic cloud batches.
- No source-ingestion API/grant, new-session client write, physical Start/Stop,
  hardware bridge or trusted telemetry is enabled by this candidate.

## Local verification actually run (Node v22.19.0)

Rerun 2026-12-07 in this worktree; all three PASS again with the same results:

```powershell
node --test test/backend/main_rollout_review_test.mjs
node test/backend/main_rollout_wasm_sql.mjs --run-disposable-local --runtime C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-pglite-0.3.14\package
node test/backend/shared_access_wasm_sql.mjs --run-disposable-local --runtime C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-pglite-0.3.14\package
```

PASS: static assembly test; guarded synthetic-main atomic application,
missing-opt-in and catalog-drift failure before DDL; unchanged legacy data/Auth/
sequences/index; unowned session 4; empty unassigned workspace; preset independent
ACL cleanup. Separate synthetic post-check scenarios pass five-slot cap,
acceptance, monitor restriction, count bounds, provisional return/resubmit/
approval with retained results and immediate revocation. Restrictive recovery
PASS: owner table/RPC denial, with all legacy/Auth/index/sequence state and
results/audit/notifications preserved.

Existing sequential regression PASS: fixture, historical local base/seed,
containment + assertions, batch + assertions, workspace + assertions, history +
assertions on PostgreSQL 17.5/PGlite 0.3.14. That regression deliberately uses
the historical migration **only in its disposable fixture**, not in main order.

**NOT RUN:** native independent-connection concurrency, hosted API/RLS/JWT/
email integration (only the read-only hosted catalog preflight ran; see
"Current evidence"), protected real backup/restore, Android installation/runtime,
hardware.
No download/install performed; already-available reviewed WASM runtime reused.
Initial assembly test exposed Windows CRLF extraction mismatch; normalization
was fixed and both final rehearsals passed. No stale result is called a new PASS.

## Remaining explicit approvals

1. Protected full metadata reconciliation against the dated preflight snapshot
   (see "Main schema reconciliation gate"; the preflight confirmed the guarded
   subset, not every catalog field) and conflict review. Dashboard access stays
   with the parent; no passwords/keys in chat.
2. Protected backup/custody/retention/restore procedure and execution window.
3. Revised exact hosted-bound forward/restriction hashes and SQL write approval.
4. Account/record mapping or explicit acceptance of an empty account-only scope;
   any account provisioning, assignment, migration/deletion is separate.
5. Needed email/callback/redirect/Auth choices and hosted acceptance-test scope.
6. APK and backend integration acceptance; no native/hardware success inferred.
