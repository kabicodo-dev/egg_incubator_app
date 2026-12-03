# SmartHatch Master Review Checklist
**Updated: November 30, 2026**

This is the authoritative master checklist for the SmartHatch project. Update this same file as tasks and phases progress. Do not create replacement master checklists.

## Status legend

- [x] Completed and supported by available evidence.
- [ ] Pending, in progress, awaiting coordination, or not yet verified.

**Important maintenance rules:**
- Mark a task complete only when there is evidence that it was actually completed.
- A proposed solution or approved design does not mean implementation is complete.
- Implementation does not mean testing or final verification is complete.
- Database changes require separate explicit approval.
- Preserve completed tasks and historical progress when updating this file.
- Keep `docs/SECURITY-IMPLEMENTATION-TRACKER.md` as a separate supporting document.
- Do not close GitHub issues solely because checklist tasks are complete.

---

## Phase A — Documentation and architecture

- [x] Review SmartHatch objectives and scope.
- [x] Review the existing system architecture.
- [x] Identify the chicken, duck, and quail incubation scope.
- [x] Document the shared physical incubator/global-batch architecture.
- [x] Establish the decision to retain MAIN's four legacy tables.
- [x] Identify TEST-only structures that should not be migrated wholesale.
- [ ] Reconcile remaining inconsistencies between older documentation and current implementation.
- [x] Finalize the architecture/security decision record.

## Phase A.1 — Evidence verification

- [x] Review historical database permission changes.
- [x] Verify C-4 sensor-reading INSERT restriction.
- [x] Verify MAIN session DELETE restriction.
- [x] Verify MAIN active-settings DELETE restriction.
- [x] Verify MAIN preset write restrictions.
- [x] Review backup artifacts and reported hash verification.
- [x] Reconcile available SEC-02 through SEC-07 evidence.
- [ ] Resolve remaining backup and restore evidence discrepancies.
- [ ] Consolidate verified findings into one authoritative report.

**Important:** Backup hash verification is complete, but an actual restore rehearsal has not been completed.

## Phase B — Backend source inspection

**Status: Complete**

- [x] Review Supabase service methods.
- [x] Review table usage and query patterns.
- [x] Identify direct database operations.
- [x] Identify missing server-side authorization.
- [x] Identify session creation and completion behavior.
- [x] Review existing authentication service drafts.
- [x] Identify the absence of ownership mapping.

## Phase C — Database and migration review

- [x] Review MAIN and TEST table structures.
- [x] Review existing RLS policies.
- [x] Verify RLS enablement.
- [x] Review effective table privileges.
- [x] Review indexes and constraints.
- [x] Confirm one-active-session partial unique index.
- [x] Identify overly permissive PUBLIC policies.
- [x] Confirm anonymous and registered Auth users share the `authenticated` PostgreSQL role.
- [x] Confirm `sensor_readings` INSERT privilege restriction.
- [x] Design verified-registered-user authorization.
- [x] Design restricted public current-status access.
- [x] Design trusted hardware identity authorization.
- [ ] Reconcile remaining B1, B4, B5, and B7 concerns.
- [ ] Finalize a safe TEST validation plan.
- [ ] Reconcile backup and restore limitations.

**Important:** No new RLS policies, functions, views, grants, or migrations have been authorized or implemented as part of this design review.

## Phase D — Flutter source and test review

**Status: Source review complete**

- [x] Inspect application startup.
- [x] Inspect Supabase initialization.
- [x] Inspect authentication service.
- [x] Inspect AuthGate.
- [x] Inspect AccountAccessScreen.
- [x] Review logout implementation.
- [x] Review Supabase service calls.
- [x] Review session creation and completion.
- [x] Review relevant existing tests.
- [x] Document gaps between existing authentication code and production navigation.
- [ ] Review the updated frontend structure after Kath's push.
- [ ] Reconcile old test assumptions with the new frontend.

*Physical hardware validation remains separate and has not been performed.*

## Phase E — Kath's frontend changes

**Status: Waiting for Kath**

- [ ] Receive Kath's response to our consolidated questions.
- [ ] Obtain her latest frontend structure.
- [ ] Confirm which files and features changed.
- [ ] Confirm unfinished changes and known issues.
- [ ] Wait for her push to `development`.
- [ ] Record the branch and commit information.
- [ ] Inspect the changes before any pull, merge, or rebase.
- [ ] Identify frontend/backend integration conflicts.

## Phase F — Frontend/backend integration

**Status: Waiting for Phase E**

- [ ] Reconcile frontend navigation with backend services.
- [ ] Confirm registration and login flow.
- [ ] Confirm email-verification flow.
- [ ] Confirm logout and session expiration behavior.
- [ ] Confirm protected-screen navigation.
- [ ] Confirm public monitoring screen behavior.
- [ ] Confirm only verified registered users can perform protected batch operations.
- [ ] Confirm simulator operations remain separate from real saved batches.
- [ ] Confirm hardware operations require trusted hardware identity.
- [ ] Review integration tests and regression risks.

## Phase G — Security review and final reconciliation

**Status: In progress**

### SEC-01 — Authentication and email verification

**Status: Implemented — Static Review Accepted — Local Flutter Validation Complete — Live Supabase Verification Pending.**

**Authentication implementation status:** Source implementation is complete — synchronous authentication concurrency protection, shared sign-in/sign-up exclusion, anonymous-session local sign-out before explicit authentication, valid registered-session replacement protection, expired and null-expiry session handling, failed-authentication recovery, unverified-account restrictions, anonymous protected-screen restrictions, and additional automated test coverage. Static code review was **ACCEPTED** (no critical findings; no product-code warnings; minor optional test-hardening suggestions only). Local Flutter validation was subsequently executed on November 30, 2026 (recorded below). Real Supabase authentication behavior was **not verified**, and live Supabase verification remains pending.

#### Source inspection completed

- [x] Inspect `main.dart` anonymous sign-in behavior.
- [x] Inspect `AccountAuthService`.
- [x] Inspect `AuthGate`.
- [x] Inspect `AccountAccessScreen`.
- [x] Confirm AuthGate is not wired into production navigation (historical pre-implementation finding; Revision 3 subsequently wired AuthGate into production navigation).
- [x] Confirm no production logout path.
- [x] Inspect Supabase email provider settings.
- [x] Inspect email confirmation setting.
- [x] Inspect Site URL and redirect allowlist.
- [x] Inspect confirmation email template.
- [x] Inspect Android deep-link configuration.
- [x] Inspect iOS deep-link configuration.
- [x] Inspect Flutter callback handling.
- [x] Confirm `signUp()` does not provide `redirectTo`.

#### Pending decisions and validation

- [ ] Coordinate with Kath about the new frontend structure.
- [ ] Choose custom URL scheme versus HTTPS App Links/Universal Links.
- [ ] Choose and validate the actual redirect URL.
- [ ] Verify email confirmation and callback behavior.
- [ ] Verify trusted server-side identification of verified registered users.
- [ ] Verify JWT claims without exposing tokens.
- [ ] Design safe handling of existing anonymous users.
- [ ] Plan Supabase configuration changes.
- [ ] Prepare implementation and testing sequence.

#### Implementation — app-level authentication (static review accepted; local Flutter validation complete; live Supabase verification pending)

- [x] Integrate AuthGate.
- [x] Remove automatic anonymous sign-in when the new flow is ready.
- [x] Implement registration/login/logout integration.
- [ ] Implement deep-link callback handling.
- [ ] Implement verified-user server-side enforcement.
- [ ] Implement restricted public status access.
- [ ] Validate everything in TEST before MAIN changes.

#### Local Flutter validation (November 30, 2026)

Local Flutter validation is complete. It is distinct from static review and from live Supabase verification, which remains pending.

- [x] Run `flutter analyze --no-pub`.
- [x] Run the authentication unit tests: `flutter test --no-pub test/account_auth_service_test.dart` (29/29 passed).
- [x] Run the admin preview tests: `flutter test --no-pub test/admin_preview_test.dart` (4/4 passed).
- [x] Run the hardware console simulation tests: `flutter test --no-pub test/hardware_console_sim_test.dart` (11/11 passed).
- [x] Run the complete Flutter test suite: `flutter test --no-pub` (589/589 passed).

**Analyzer result:** `flutter analyze --no-pub` reported 10 informational findings, all in two archived Dart review files under `docs/integration/cha-execution/`. No warnings and no errors were reported. Informational findings are distinct from warnings and errors; the analyzer did not report zero issues.

**Regression-test resolution:** The admin preview now uses `bypassAuthGate: true` in `lib/admin_preview.dart`, and the hardware console simulation test fake PATCH response now returns HTTP 200 with an ID representation row, matching the `.select('id')` response expectation. These resolutions are recorded here; this documentation update modified no Dart source or test files.

**Scope note:** The 589/589 passing tests are the complete Flutter test suite, not authentication tests alone. Local Flutter validation does not verify live Supabase authentication, registration, email verification, session handoff, or database enforcement.

### SEC-02 — Git and credential exposure reconciliation

- [ ] Review historical Git exposure and repository access.
- [ ] Identify potentially exposed credentials without printing their values.
- [ ] Inspect configuration references and deployment history.
- [ ] Determine whether any privileged credentials were exposed.
- [ ] Document remediation requirements.
- [ ] Reconcile findings with the security issue acceptance criteria.

### SEC-03 — Exposed key classification and rotation assessment

**Status: Investigation complete — repository exposure assessment finalized (P-1–P-5 resolved); rotation decision and approvals remain outstanding.**

- [x] Confirm the historical anon/publishable key exposure.
- [x] Establish that the anon/publishable key is a public client key, not a service-role secret.
- [x] Identify the historical shared commit containing the key.
- [x] Complete repository and deployment exposure assessment (see `.kilo/plans/1796092666651-smarthatch-repository-exposure-assessment.md`; P-1–P-5 resolved, no credential confirmed; deployment workflow inspected — no hardcoded secrets; confirming GitHub Actions secrets are set/scoped remains approval-gated).
- [ ] Assess the impact of the current RLS configuration.
- [ ] Decide whether rotation is necessary.
- [ ] Coordinate the decision with the team.
- [ ] Complete SEC-01 implementation and verification before final rotation.
- [ ] Obtain explicit approval before rotating any hosted key.
- [ ] Verify application functionality after any approved rotation.

### SEC-04 — Session lifecycle and database state-transition protections

**Status: Proposal 1 and Proposal 2 implemented and verified (34/34 targeted tests passed).**

#### Proposal 1 — Prevent repeated session completion

**Investigation and implementation review**

- [x] Inspect `completeSession()` in `supabase_service.dart`.
- [x] Identify the missing `status = 'Active'` condition.
- [x] Inspect the finish-batch dialog's pre-check and readback behavior.
- [x] Identify the risk of repeated completion and concurrent requests.
- [x] Identify the relevant existing tests.
- [x] Prepare the implementation plan.
- [x] Review the conditional update and returned-row handling.
- [x] Review the `SessionNotActiveException` implementation.
- [x] Verify Supabase API compatibility for the update and `.select('id')` pattern.
- [x] Confirm the existing dialog's generic error handling remains compatible.
- [x] Complete the read-only post-implementation review.
- [x] Confirm no application correction was recommended by the review.

**Implementation**

- [x] Add the conditional completion update requiring the requested session ID and `status = 'Active'`.
- [x] Retrieve affected rows using `.select('id')`.
- [x] Detect an empty returned result.
- [x] Throw `SessionNotActiveException(sessionId)` when the session does not exist or is no longer Active.
- [x] Preserve the atomic update of status, end date, and hatch count.
- [x] Preserve the existing dialog pre-check and readback verification.

**Test updates — completed and verified**

- [x] Update `test/session_ownership_audit_test.dart` to verify the new guarded completion behavior.
- [x] Update the fake API to model both session ID and status filters.
- [x] Update the fake API to model `.select('id')` returned rows.
- [x] Add a test confirming an Active session can be completed successfully.
- [x] Add a test confirming an already-Completed session cannot be completed again.
- [x] Add a test confirming a nonexistent session ID produces `SessionNotActiveException`.
- [x] Add a test for a session becoming Completed between the dialog's pre-check and submission.
- [x] Verify the dialog displays its existing failure message when completion is rejected.
- [x] Preserve existing validation, zero-hatch, double-submit, cancellation, readback, overdue, success, and failure-handling coverage.
- [x] Review the test-file diff before test execution.

**Test execution and final verification**

- [x] Obtain separate approval before executing tests.
- [x] Run the approved relevant tests.
- [x] Resolve any genuine test or implementation failures.
- [x] Review final test results.
- [x] Record implementation and verification evidence.

**Limitation:** Targeted tests (34/34 passed) run against a fake Supabase REST API, not live MAIN or TEST databases. Production database verification remains outstanding for Proposal 1. For Proposal 2, the singleton index was applied to MAIN and post-migration verification confirmed `active_settings_singleton` exists. Test evidence is user-reported; Kilo did not independently execute these tests. TEST database was not migrated.

**2026-12-03 update — TEST database verification:** Proposal 1 and Proposal 2 were subsequently applied and verified on `smarthatch-test` (`zbwntspdecngnicllwlw`) only, under the approved SHARE-01 v0.2 / D32 owner-only completion model. The 14-case rollback-only matrix, before/after privilege state, and full-suite results are recorded in `docs/security/2026-12-03-test-owner-authorization.md`. MAIN remains unmodified.

#### Proposal 2 — Protect `active_settings` as a singleton

**Read-only investigation**

- [x] Inspect `updateActiveSettings()` behavior.
- [x] Identify the select-then-update-or-insert pattern.
- [x] Identify the absence of a production singleton constraint in the reviewed schema.
- [x] Identify that the existing draft index is not an applied migration.
- [x] Perform a separate authorized, read-only MAIN row-count and data inspection.
- [x] Check whether existing data satisfies a singleton constraint.

**Planning and implementation — completed**

- [x] Determine appropriate application and database protections.
- [x] Prepare a separate migration plan.
- [x] Review the effect of a singleton constraint on existing application behavior.
- [x] Obtain explicit approval before SQL or hosted database changes.
- [x] Verify the result after separately approved implementation.

**Important:** Proposal 1 and Proposal 2 are separate. The unknown MAIN `active_settings` row count must not delay Proposal 1.

### SEC-05 — Database permissions and RLS consistency

- [x] Review existing table privileges and policies.
- [x] Complete C-4 sensor-reading INSERT restriction on MAIN and TEST.
- [x] Review historical session, settings, and preset permission restrictions.
- [x] Reconcile policy behavior with the approved authentication model (TEST).
- [x] Verify public access is denied on TEST; there is no anonymous table access.
- [x] Verify historical readings and batch history require verified registered users (TEST).
- [x] Verify session creation and completion require verified registered users (TEST).
- [x] Verify settings changes require verified registered users and the owner (TEST).
- [x] Verify anonymous Auth users cannot bypass registered-user restrictions (TEST matrix).
- [x] Prepare a per-table RLS policy matrix: `docs/security/RLS-POLICY-MATRIX.md`.
- [x] Prepare exact migration proposals: `20261107120000`, `20261130092600`, `20261202000001`, `20261203000000`, `20261203000100`.
- [x] Validate the DB-level matrix in TEST after approval (14-case rollback matrix; baseline replay 7/7).
- [ ] Obtain explicit approval before MAIN changes.
- [x] MAIN privilege hardening executed manually: TRUNCATE revoked from anon and authenticated on all four legacy tables (active_settings, incubator_presets, incubator_sessions, sensor_readings); DELETE revoked from anon and authenticated on sensor_readings.
- [x] Post-application verification: all eight TRUNCATE checks false; both DELETE checks false; service_role DELETE and TRUNCATE true on all four tables; SELECT/INSERT/UPDATE unchanged.
- [x] SQL statements manually executed on MAIN only (project suopuhgtwyqkpupzvdng) via the Supabase SQL Editor; migration file not applied through the migration system; TEST untouched; no application source code changed.
- [ ] Remaining UPDATE permissions require separate RLS and authorization review.

### SEC-06 — Hardware identity and trusted bridge authorization

- [ ] Receive Ally's confirmation of the actual hardware communication architecture.
- [ ] Identify the actual sensor-reading ingestion path.
- [ ] Confirm whether ESP32, Arduino USB serial, Bluetooth, or another transport is used in the current design.
- [ ] Identify the trusted hardware identity mechanism.
- [ ] Separate hardware authorization from ordinary user authentication.
- [ ] Review sensor write permissions and bridge operations.
- [ ] Design the secure hardware ingestion workflow.
- [ ] Prepare implementation and validation plans.
- [ ] Obtain approval before application, database, or hardware changes.
- [ ] Validate without interrupting the live incubator.

### SEC-07 — Backup, restore, and recovery readiness

- [x] Complete the MAIN logical backup.
- [x] Verify the recorded backup hashes.
- [x] Preserve backup files outside the repository.
- [x] Review MAIN managed-backup/PITR status.
- [x] Complete restore-rehearsal feasibility assessment.
- [x] Document why the restore rehearsal was postponed.
- [ ] Revisit restore rehearsal when sufficient system resources are available.
- [ ] Obtain explicit approval before starting containers or performing restoration.
- [ ] Perform controlled restore validation.
- [ ] Document recovery evidence and limitations.

#### Remaining security review

- [ ] Consolidate all security findings and remediation priorities.
- [ ] Cross-check each SEC issue against its GitHub acceptance criteria.
- [ ] Update the central Security Implementation Tracker.
- [ ] Reconcile any remaining discrepancies in the evidence.

## Phase H — Approved implementation and validation

**Status: Not started as a complete phase. Individual approved tasks may be underway separately.**

### H.1 — Implementation readiness

- [ ] Review all outstanding investigation reports.
- [ ] Review the updated Master Review Checklist.
- [ ] Review the Security Implementation Tracker.
- [ ] Confirm team-dependent architecture decisions.
- [ ] Confirm the target branch and commit state.
- [ ] Confirm the working tree is safe and existing work is preserved.
- [ ] Obtain approval for each implementation task.

### H.2 — Application implementation

- [ ] Implement approved session lifecycle protections.
- [ ] Implement approved authentication and navigation integration.
- [ ] Implement approved frontend/backend integration.
- [ ] Implement approved hardware authorization changes.
- [ ] Update tests alongside the corresponding changes.
- [ ] Review each diff before moving to another task.

### H.3 — Database implementation

- [ ] Prepare and review approved migrations.
- [ ] Validate migrations in TEST first.
- [ ] Verify existing data compatibility.
- [ ] Verify RLS and effective privileges.
- [ ] Verify indexes, constraints, and state-transition protections.
- [ ] Obtain separate approval before MAIN deployment.
- [ ] Record migration and verification evidence.

### H.4 — Regression and security verification

- [ ] Obtain approval before executing tests.
- [ ] Run approved unit and integration tests.
- [ ] Verify authentication and authorization boundaries.
- [ ] Verify public monitoring restrictions.
- [ ] Verify batch lifecycle behavior.
- [ ] Verify sensor ingestion and trusted hardware authorization.
- [ ] Verify existing application functionality remains intact.
- [ ] Record failures, limitations, and unresolved risks.

### H.5 — Final documentation and closure

- [ ] Update the Master Review Checklist.
- [ ] Update `docs/SECURITY-IMPLEMENTATION-TRACKER.md`.
- [ ] Consolidate implementation and test evidence.
- [ ] Reconcile all GitHub security issues.
- [ ] Confirm acceptance criteria are satisfied before closing issues.
- [ ] Obtain team agreement on final security status.
- [ ] Document any remaining deferred work.

---

## 2026-12-03 — TEST verification record (SEC-01 / SEC-04)

**Target:** `smarthatch-test` (`zbwntspdecngnicllwlw`) only. MAIN was not modified.

- Owner-only completion is enforced: verified owner, `Active -> Completed`, no `egg_type`/`egg_quantity`/`start_date`/`temperature`/`owner_user_id` rewrite, no client DELETE, no `Completed -> Active` reopen.
- Monitor results stay `pending_owner_confirmation`; monitor approval is denied (`not_authorized`); owner approval completes the batch and copies `eggs_hatched`.
- `active_settings` is owner-owned with the `active_settings_singleton` unique index; non-owner and anonymous writes are denied.
- Settings, readings, presets, and notifications are verified-only; unverified reads return zero rows.
- 14-case rollback-only matrix passed; Flutter analyzer clean; full suite 591/591 passed.
- Full evidence: `docs/security/2026-12-03-test-owner-authorization.md`.

**Baseline reconstructed (2026-12-03):** the SHARE-01 baseline
(`20261107120000_shared_incubation_access.sql`) is now in the repository. A
rolled-back TEST replay matched the captured pre-hardening catalog 7/7
(columns, indexes, policies, triggers, function identities, grants, function
ACLs). The applied TEST chain and per-table matrix are recorded in
`docs/security/RLS-POLICY-MATRIX.md`. Pending/superseded candidates
`20261130100700` and `20261130120000` are not part of the TEST chain.

**Remaining gaps:** MAIN still uses the legacy permissive profile; hosted Auth
settings (anonymous sign-ins off, confirmations on) are dashboard-only and
unchanged; the real app end-to-end flow against TEST has not been exercised.
A read-only 2026-12-03 check found TEST already requires email confirmation but
still allows anonymous sign-ins, and only one confirmed account exists, so a
second verified monitor account is needed before monitor E2E. The current
workspace has no Flutter SDK.

## Current immediate priority

**SEC-01 — Authentication live Supabase verification**

App-level authentication (Revision 3) is implemented; its static review is accepted and local Flutter validation is complete (analyzer clean; complete Flutter test suite 591/591 passed). Database authorization enforcement is now verified on TEST. Still pending: exercise the real end-to-end Auth flow (registration, email confirmation delivery, session handoff) against TEST and confirm the hosted Auth settings.

SEC-04 (Proposal 1 and Proposal 2) is implemented and verified on TEST, and the full suite passes. MAIN rollout remains deferred. The missing SHARE-01 baseline has been reconstructed and validated on TEST; remaining SEC-01 work is the real app end-to-end flow and the hosted Auth settings. MAIN is still out of scope.

## Important project-wide restrictions

- Preserve all existing modified and untracked repository files.
- Do not inspect or expose credentials, API keys, tokens, or `.env` contents.
- Do not modify MAIN or TEST databases without explicit approval.
- Do not execute migrations or SQL without explicit approval.
- Do not perform Git operations that alter repository state without explicit approval.
- Do not interrupt, reset, reflash, or otherwise operate the physical incubator during software review.
- Treat Kath's and Ally's architecture confirmations as dependencies where applicable.
- Keep the four-table MAIN architecture decision intact unless a separately reviewed and approved change is made.