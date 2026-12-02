# Shared access preservation candidate — 2026-12-02

**DRAFT: preservation/review only; do not merge or apply SQL.**
Base: freshly fetched `origin/development` at `7469fec`.

## Scope and evidence

Selectively preserves existing shared-access models/service, five screens and
controller/contract files, two widgets, three test files, and Profile entry points.
The Profile diff is shared-access integration only. Upstream login gate,
account/Auth implementation, environment configuration and CI are unchanged.
No firmware, unrelated dirty changes, media, or broad documentation moves.

The exact supplied
`contracts/SmartHatch_Shared_Incubator_Access_AGREEMENT_v0.2.md`
is retained as the approved design reference, including its historical status
section. That section reports a 2026-11-09 test-project apply; the SQL header
says NOT APPLIED. These are conflicting historical claims, not newly verified
hosted state. This preparation made no database connection or hosted change.
Do not resolve the contradiction by rewriting either source.

The supplied `20261107120000_shared_incubation_access.sql` is copied byte-for-byte;
historical upstream migrations are unchanged. No new policy decisions are adopted.
The narrow `.gitattributes` entry disables newline conversion for this migration
only; the staged blob was verified identical to the supplied 58,321-byte file.

## Blocking static review findings

- Existing September policies/grants allow broad session/readings/settings
  access. The shared migration adds helpers and new-table RLS but does not
  replace these legacy policies. An uninvited/anonymous caller is not thereby
  denied legacy access. Upstream account login is not server-side authorization.
- Membership table INSERT/UPDATE/DELETE grants permit owner writes outside the
  audited RPCs, including hard deletion and arbitrary membership fields. Result
  direct INSERT/review paths similarly bypass RPC validation/notification/audit.
  The header's assertion that all writes use RPCs is not enforced.
- The owner-assignment trigger preserves an explicitly supplied owner id even
  for ordinary callers; legacy insert policy/grants do not constrain it.
  Anonymous Auth identities are not explicitly excluded by `auth.uid()`.
- SQL result validation lacks an upper bound against original egg quantity.
  Owner corrections create approved result rows but do not update a Completed
  session's stored count, so the two representations can disagree.
- Five pending+active memberships reserve slots, stricter than the agreement's
  five active monitors. This remains an unapproved candidate interpretation.
- Profile resolves a globally selected active session and notification navigation
  opens the existing active-incubation screen, not a role-aware monitor route.
  Monitor view exists but is not end-to-end integrated; loading prior result
  state, shared-only History/readings, invitation discovery for new accounts,
  revocation/cache refresh and notification completeness remain incomplete.
- Approval updates lifecycle status/end_date and releases the existing single
  Active guard. This is not a physical Stop and must not silently adopt the
  separate manual-result 0.2 result-only contract. Reconcile explicitly before
  enablement; do not infer controller readiness or permission for a second Start.

## Migration order and draft PR #68

Order is September baseline, October single-Active guard, November shared
candidate, then December `20261202120000_legacy_write_guards.sql` if separately
adopted. The December candidate is reviewed from the original checkout but is
NOT included or assumed merged here (#68 is draft).

The December candidate freezes all Completed session updates, permits only
Active-to-Completed transitions, denies client sensor ingestion and adds a
settings singleton index. Shared approval's `status = 'Active'` filters should
avoid rewriting Completed rows, but correction semantics remain unresolved.
It does not repair shared access RLS or enforce monitor command/settings bans.
Singleton index creation can fail on existing duplicates; neither candidate
authorizes cleanup or hosted execution. Test the combined order, rollback,
negative authorization and concurrent submissions in separately authorized
isolation before considering application.

## Verification

- `flutter pub get`: PASS; generated platform registrant changes are not staged.
- `dart analyze lib test`: PASS, no issues.
- `flutter test --no-pub test/shared_incubation_access_service_test.dart test/shared_access_owner_ui_test.dart test/shared_access_monitor_ui_test.dart test/profile_display_name_test.dart`:
  PASS, 58 tests (50 shared + 8 profile).
- `flutter test --no-pub`: PASS, all 617 tests.
- `git -c core.whitespace=cr-at-eol diff --cached --check`: PASS (preserved SQL
  uses CRLF). Scoped staged-file scan for private-key
  headers, secret-key prefixes and JWT-shaped tokens: no matches. No `.env`,
  credentials or generated registrants are staged.
- SQL execution, local database/RLS integration, hosted/Auth/email, native,
  hardware and deployment verification: NOT RUN. Static review and mocked Dart
  tests do not establish security or migration correctness.

No production configuration change, hosted SQL, account provisioning,
hardware action, deployment or merge is authorized by this candidate.
