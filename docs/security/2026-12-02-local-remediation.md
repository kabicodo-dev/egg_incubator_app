# Local security remediation — partial, not deployed

## Scope

- #51: Flutter completion now filters by both session ID and Active status.
  The ownership characterization test now asserts the intended guard.
- #51: candidate migration `20261202120000_legacy_write_guards.sql` adds a
  constant-expression unique index for settings and a completed-record guard.
  Duplicate settings cause migration failure; no automatic cleanup occurs.
- #52: the candidate removes the known public telemetry INSERT policy and
  revokes client table INSERT and sequence access. SELECT is unchanged.

## Remaining gates

This is not a complete fix for #48, #50, #51, #52 or #56.
The existing broad SELECT/UPDATE authorization is not repaired here.
The owner/monitor design must replace historical installation-peer assumptions
in the final access matrix. Do not deploy the obsolete pairing design.

Before executing any SQL, audit actual policies and column-level grants:
additional INSERT policies or grants may exist outside the checked-in baseline.
Test on the separately authorized smarthatch-test target, including:

1. Reject duplicate settings during concurrent first insert; preserve existing rows.
2. Complete an Active record once; reject repeat/concurrent result overwrites.
3. Reject completed-row edits through direct requests, not just Flutter.
4. Deny anonymous/authenticated telemetry INSERT, including explicit IDs.
5. Verify permitted reads and any separately approved trusted ingestion path.
6. Confirm the stricter immutable-history trigger's maintenance implications.

The candidate intentionally blocks completed-record maintenance too.
Recovery must be reviewed separately; never restore permissive telemetry grants
as an automatic rollback.

Credential rotation and repository access review (#50) remain separate,
following verified authorization hardening. No credentials were inspected or
rotated in this work. No hosted operations or hardware actions were performed.

## Verification

`flutter test --no-pub test/session_ownership_audit_test.dart` — BLOCKED:
Flutter reports no flutter_test/test dependency despite flutter_test being
declared in pubspec.yaml. Dependency-resolution state needs investigation;
no dependency installation or generated-config replacement was attempted.

PostgreSQL execution/concurrency tests — NOT RUN (psql unavailable).
No migration is claimed deployed or verified; do not close the issues yet.

## Isolated first PR candidate review — 2026-12-02

Prepared on branch `candidate/legacy-write-guards-20261202-1`, from local
`origin/development` at `7469fec4df3d88921c06f5654be181e42dc28d59`.
No fetch, staging, commit, push, PR creation, dependency installation, hosted
operation or hardware action was performed. The original checkout was not edited.
Only this document, the existing migration, completion filter and corresponding
test changes are included. Baseline startup/Auth/pubspec files remain unchanged.

The migration was copied byte-for-byte from the original checkout. SHA-256:
`f4f625172d1bee9214be1fbcd6454bd7f12713fbf4aaec40cd8f9d21da52523d`.
The test's security-document path already existed on the fresh baseline; it is
not an additional change in this candidate.

### SQL interaction review and decisions still required

Reviewed all three baseline migrations: `20260929070513_remote_schema.sql`,
empty `20260929204930_remote_schema.sql`, and
`20261012090000_incubator_sessions_single_active.sql`.
The unrelated local shared-access migration was not ported.

- The settings index enforces at most one row, not exactly one or ownership.
  Existing duplicates abort the entire transaction, including later guards.
  Index construction can block writes; existing object-name conflicts also fail.
- The trigger coexists with the single-Active partial unique index. Completion
  still releases that legacy cloud Active slot; this is not result-only receipt
  semantics, owner approval, physical Stop or permission to start another batch.
- All UPDATEs to Completed rows, including no-op and privileged maintenance
  updates, are rejected. User review must accept that restriction or separately
  define a correction procedure before deployment; no procedure is invented here.
- **This is not complete immutable-history protection.** INSERTs already marked
  Completed bypass the UPDATE-only trigger. Authenticated DELETE remains allowed
  by the baseline all-operations policy; baseline table grants also include
  TRUNCATE, which RLS does not protect. Privileged deletion remains possible.
  Decide separately whether/how to restrict these paths; SQL is unchanged here.
- Broad session/settings authorization remains. The completion filter provides
  no owner check, and a zero-row UPDATE can resolve without an error; it is not
  proof of a saved result or a SQL concurrency test.
- Telemetry INSERT revocation matches the baseline policy and sequence names,
  and leaves service-role ingestion and SELECT unchanged. This intentionally
  disables anon/authenticated ingestion, including clients using explicit IDs.
  Actual column grants, inherited grants, other policies and privileged RPC
  writers require a separately authorized deployment audit.
- Baseline default function privileges grant directly to anon/authenticated and
  service_role. Revoking PUBLIC alone does not remove those direct grants on
  the new trigger function. It is not SECURITY DEFINER and trigger functions
  cannot be invoked as ordinary functions; no privileged RPC is introduced.

### Checks run in this isolated worktree

- `git diff --check` — PASS (only Git LF/CRLF conversion warnings).
- `dart analyze lib test` — exit 1, 10,373 issues; unresolved package imports
  with no `.dart_tool/package_config.json`. Not a verified code-analysis pass.
- `flutter test --no-pub test/session_ownership_audit_test.dart test/one_active_batch_test.dart`
  — exit 1, blocked before test execution: Flutter reports no resolved
  flutter_test/test dependency. No package/configuration files were copied or
  generated to work around this, and no dependencies were installed.
- `Get-Command flutter,dart,psql -ErrorAction SilentlyContinue | Select-Object Name,Source`
  — Flutter/Dart available; psql unavailable. PostgreSQL execution, rollback,
  concurrency, policy and integration tests NOT RUN.
- `Get-FileHash` on source and candidate migration — matching SHA-256 above.

Ready for user review as an explicitly partial local candidate, **not ready for
deployment or security-issue closure**. Maintenance and history-protection policy
limits above require explicit disposition; no broader policy changes were made.

### Authorized dependency restore and verification follow-up — 2026-12-02

The user subsequently explicitly authorized `flutter pub get` in this isolated
worktree. The earlier no-installation statement and blocked checks describe the
initial preparation only; these new results supersede the dependency blockers.

- `flutter pub get` — exit 0, dependencies restored. No intentional upgrade
  command was run. Flutter reported 32 newer incompatible package versions;
  those notices were not acted on.
- `git diff -- pubspec.lock pubspec.yaml` and
  `git diff --exit-code -- pubspec.lock pubspec.yaml` — no changes, exit 0.
- `dart analyze lib test` — exit 0, **No issues found!**
- `flutter test --no-pub test/session_ownership_audit_test.dart test/one_active_batch_test.dart`
  — **all 15 tests passed** (7 ownership characterization, 8 single-active
  service/widget checks). The command exceeded the tool's foreground timeout,
  continued in the background, and subsequently reported successful completion.
  These are local mocked/service/widget checks, not PostgreSQL tests.
- `git diff --check` — PASS, with Git LF/CRLF conversion warnings only.
- Restore regenerated eight tracked plugin files under `linux/flutter/`,
  `windows/flutter/` and `macos/Flutter/GeneratedPluginRegistrant.swift`.
  `git status --short` lists them as modified, but `git diff --` for those paths
  is empty and `git ls-files --eol` reports index LF/worktree LF for each:
  generated line-ending-only churn relative to the CRLF checkout, no semantic
  diff. These files were preserved, not discarded or staged.
- `git diff --cached --stat` — empty; nothing staged.

Original checkout remains untouched. No cloud/database/hardware operations,
commit, push or PR creation occurred. PostgreSQL/policy/concurrency verification
and the documented policy decisions remain outstanding; the candidate is still
for user review, not deployment or security-issue closure.

### Publication preparation — subsequently authorized 2026-12-02

The user subsequently authorized committing/pushing only these four candidate
paths and opening a PR targeting development. Earlier no-publication statements
describe the earlier authorization boundary, not this follow-up.

- `git fetch origin` succeeded; `git log --oneline HEAD..origin/development`
  was empty. Development remains at the candidate's original baseline.
- Additional command:
  `flutter test --no-pub test/active_batch_finish_test.dart test/egg_quantity_session_test.dart test/history_egg_quantity_test.dart test/history_result_labels_test.dart`
  — exit 0, **36 tests passed**. Combined with the focused run: 51 passing tests,
  not a full-suite run.
- Read-only review of the original checkout's unported
  `supabase/migrations/20261107120000_shared_incubation_access.sql`:
  its approval trigger and submit/review RPCs UPDATE sessions only while Active.
  Their redundant UPDATE after trigger completion matches zero rows, rather than
  attempting to edit Completed rows. This is static reasoning only, not SQL
  execution/concurrency verification.
- That shared-access candidate does not replace the broad baseline session
  policies. Combining the candidates would still allow direct legacy completion
  without owner review. It also permits owner-approved result entries for a
  non-Active session while its session UPDATE matches no rows; the guard does not
  reconcile those records. Owner assignment via a session-column UPDATE on
  Completed history would be rejected, although independent ownership-table
  assignment is not directly affected. Integration needs separate policy and
  maintenance review; this PR does not resolve or port shared-access behavior.
- Migration bytes remain unchanged. SQL execution, grants/RLS behavior and
  concurrency remain NOT RUN. No migration/deployment is authorized by publishing.
- Intended PR status: **draft / partial**, pending disposition of the SQL policy,
  completed-history maintenance and shared-access integration limitations above.
