# SmartHatch Security Implementation Tracker

**Purpose:** Central documentation tracker for all SmartHatch security implementation work (GitHub issues #48–#56). This file is documentation only. It does not implement any security fixes and does not modify application or database functionality.

**Scope:** Read-only planning and tracking. No implementation authorization is granted by this document.

---

## A. Overall Status

**Status:** IN PROGRESS — TEST schema implemented and verified through 2026-12-06 (SHARE-01, SEC-01, SEC-04, SEC-05, per-batch settings, SEC-06 tables). MAIN remains legacy and unapplied. App-level authentication Revision 3 is implemented; live Supabase authentication and end-to-end app verification remain pending.

- All five GitHub issues (#48, #50, #51, #52, #56) remain open per existing reconciliation evidence.
- **Superseded statement (kept for history):** earlier revisions said no security implementation had been executed against TEST. That is no longer true: TEST now has SHARE-01, the December SEC-01/SEC-04/SEC-05 hardening, the per-batch settings migration, and the SEC-06 tables. The MAIN privilege-hardening REVOKE statements remain manual-only; the migration file was not applied through the migration mechanism.
- App-level authentication source changes (Revision 3) have been made. TEST database enforcement is applied; hosted Auth settings, app E2E, monitor end-to-end and MAIN remain pending.
- The migration file `supabase/migrations/20261130110000_privilege_hardening.sql` exists but was not applied through the migration system; its two REVOKE statements were manually executed on MAIN; this document records that work.
- The November 30, 2026 authorization model is a design approval only, not implementation authorization.
- Authentication Revision 3 (app-level auth service, AuthGate wiring, anonymous-session handling, concurrency protection, and tests) is Implemented — Static Review Accepted — Local Flutter Validation Complete — Live Supabase Verification Pending. Local Flutter analysis and tests were executed on November 30, 2026 (analyzer: 10 informational findings only, no warnings or errors; complete Flutter test suite 589/589 passed). Real Supabase authentication behavior was not verified; live Supabase verification remains pending.

---

## B. Per-Issue Implementation Tracking

### #48 — SEC-01 RLS hardening

| Field | Value |
|-------|-------|
| Status | IN PROGRESS - TEST baseline reconstructed and validated, policy matrix recorded, DB matrix verified; app E2E, hosted Auth and MAIN pending |
| Corresponding task | SEC-01 |
| Scope | RLS hardening across MAIN legacy tables |
| Approved design | 7-point verified-account + trusted-hardware authorization model (November 30, 2026) |

**Evidence (read-only, completed):**

- 13 permissive RLS policies individually verified in historical migration `supabase/migrations/20260929070513_remote_schema.sql` (lines 166–214).
- Policy #1 on `incubator_sessions` applies to ALL commands and has `USING (true)` and `WITH CHECK (true)`.
- Other policies have their own individual roles, commands, and conditions. No inspected policy references `auth.uid()` or ownership.
- Individual policy expressions were not invented or generalized beyond what was inspected.
- RLS enable (lines 218–227) and `GRANT ALL` (lines 404–448) documented in the same migration.
- Defense-in-depth table-level privilege revocations previously executed:
  - C-4: `sensor_readings` INSERT revoked for `anon` and `authenticated` on MAIN and TEST.
  - Round 44: `incubator_sessions` DELETE revoked on MAIN.
  - Round 46: `active_settings` DELETE and `incubator_presets` INSERT/UPDATE/DELETE revoked on MAIN.
- Live privilege changes are NOT migration changes unless a corresponding migration is verified.
- RLS policies remain 100% permissive; `service_role` bypasses RLS but not table privileges.

**2026-12-03 — TEST implementation (owner-only):**

- Applied `20261203000000_sec04_owner_completion_guard.sql` and
  `20261203000100_sec01_authorization_hardening.sql` to `smarthatch-test`
  (both in one transaction with `20261202000001_..._column_privileges.sql`).
- Owner identity now requires a confirmed email; session INSERT/SELECT require a
  verified owner or active monitor; `active_settings` is owner-owned and
  owner-writable; settings/readings/presets/notifications are verified-only.
- 14-case rollback-only matrix passed: owner completes; non-owner and anonymous
  are denied; protected field rewrites and DELETE are denied; reopening is
  denied; monitor submission stays provisional; monitor approval is denied;
  owner approval completes the batch; unverified reads return zero rows.
- Flutter: `flutter analyze --no-pub lib test` clean; full suite 591/591 passed.
- Evidence: `docs/security/2026-12-03-test-owner-authorization.md`.

**Baseline reconstructed (2026-12-03).** The SHARE-01 baseline
(`20261107120000_shared_incubation_access.sql`) is now in the repository. It was
rebuilt from the live TEST catalog and replayed in a rolled-back TEST
transaction; columns, indexes, policies, triggers, function identities, table
grants and function ACLs matched the captured pre-hardening catalog 7/7. A
full-chain replay then matched the current TEST policies, table grants, column
grants and 25 of 26 function ACLs; the single difference is the intentional
revoke of client `EXECUTE` on the `incubator_sessions_lock_owner()` trigger
function. The applied TEST chain is recorded in `docs/security/RLS-POLICY-MATRIX.md`. The
superseded candidates `20261130100700_incubator_sessions_update_guard.sql`
and `20261130120000_sec01_user_id_column.sql` are not part of that chain; they
were relocated to `supabase/drafts/superseded-migrations/` on 2026-12-05 so a
bare `supabase db push` cannot replay them. MAIN remains on the legacy permissive
profile until a separately scoped production change with backup/rollback.

**Still open for #48:** end-to-end app verification against TEST (registration,
start/finish, settings, presets, history) and the hosted Auth settings (anonymous
sign-ins off, confirmations on, redirect URLs). The DB-level matrix is verified
and the per-table matrix is recorded.

Scope decisions recorded 2026-12-03:

- Hosted Auth: email confirmation is required on TEST (`mailer_autoconfirm =
  false`). Anonymous sign-ins remain **enabled** (`external.anonymous_users =
  true`) by explicit project decision; do not change without separate approval.
  The RLS layer still denies anonymous users: a read-only audit found **zero**
  table grants for `anon` on the nine tables and all 13 policies target
  `authenticated` only.
- Monitor authorization is accepted at the RPC/database level. Monitor UI
  implementation and UI E2E are tracked separately and are not a blocker for
  backend authorization closure.
- Synthetic TEST accounts are not created yet. They require explicit approval
  and must be stored only in a Git-ignored local file (`.env.*` is ignored).

Flutter preflight (2026-12-03): SDK `C:\EggIncubator\flutter` (3.47.2 stable,
Dart 3.13.2). `flutter analyze --no-pub lib test` clean; `flutter test --no-pub`
591/591 passed; `flutter build web --no-pub` succeeded; `flutter devices`
reports Windows, Chrome 158 and Edge 158. Web uses the serial stub via a
conditional import, so Chrome is viable for auth/records E2E; hardware serial is
desktop-only.

### #50 — SEC-03 key exposure and rotation

| Field | Value |
|-------|-------|
| Status | PLANNING — repository exposure assessment complete; rotation decision pending |
| Corresponding task | SEC-03 |
| Scope | Historical credential exposure assessment; key rotation decision and execution |

**Completed (read-only):**

- Historical exposure assessment: commit `0d25b17` (Sep 28, 2026) added SUPABASE_URL and SUPABASE_ANON_KEY to `.env`. The `.env` file is untracked in Git (`git ls-files .env` → empty) but exists on disk. `.env.example` is tracked and contains the public anon key and project URL.
- SEC-02 confirmed resolved: `.env` is already untracked; `docs/SECURITY-TASKS.md` line 35 is out of date claiming `.env` is tracked.
- Project ID: `suopuhgtwyqkpupzvdng`. Key type confirmed (P-5, high confidence) as `anon` (public key) via base64-value search — not full payload decode; no signature/current-validity test performed.
- Repository exposure assessment finalized (`.kilo/plans/1796092666651-smarthatch-repository-exposure-assessment.md`): P-1–P-5 resolved; historical `.env` JWT classified high-confidence `anon` (public key); no `service_role` value detected, privileged-key exposure not confirmed; LOW severity; no rotation required solely on this evidence.

**Workstream dependency (Correction B):**

- Repository-access review and historical exposure assessment may proceed independently.
- The final rotate-or-accept decision and any actual key rotation follow SEC-01 implementation and verification, together with the required team decision.
- Repository-access review does NOT wait for SEC-01.

### #51 — SEC-04 session/settings integrity — completeSession() guard

| Field | Value |
|-------|-------|
| Status | VERIFIED — Proposal 1 and Proposal 2 both implemented and verified |
| Corresponding task | SEC-04 |
| Scope | `completeSession()` application-level completion guard + `active_settings` singleton integrity |

**Evidence (read-only, completed):**

- `completeSession()` at `lib/services/supabase_service.dart:241-255` now filters by session ID and `status = 'Active'`, uses `.select('id')` to retrieve affected rows, and throws `SessionNotActiveException(sessionId)` when no row is returned.
- `SessionNotActiveException` defined at `lib/services/supabase_service.dart:309-315`.
- `finish_batch_dialog.dart` catches the exception generically (line 109) and shows "Save not confirmed" without falsely confirming completion.
- `updateActiveSettings()` at `lib/services/supabase_service.dart:88-121` catches `PostgrestException` with code `23505` on INSERT, rereads the winner row, and applies the update to it by ID.
- Four settings fields preserved during recovery: `egg_type`, `target_temperature`, `target_humidity`, `incubation_days`.
- Unrelated `23505` violations also trigger recovery (documented limitation — constraint-specific matching not verifiable from installed package source).
- Targeted tests: `test/session_ownership_audit_test.dart` 13 passed, 0 failed; `test/active_batch_finish_test.dart` 21 passed, 0 failed. Combined 34/34.
- Tests run against a fake Supabase REST API, not live MAIN or TEST databases. Production database verification remains outstanding for Proposal 1. For Proposal 2, the singleton index was applied to MAIN and post-migration verification confirmed `active_settings_singleton` exists.
- Test evidence is user-reported; Kilo did not independently execute these tests.

**Separation (Correction C):**

- Item 1: `completeSession()` application-level completion guard and prevention of repeated completion or overwriting completed results — addressed here under #51 (Proposal 1 verified).
- Item 2: `active_settings` singleton integrity — addressed here under #51 (Proposal 2 verified — MAIN migration applied).

**Proposal 1 and Proposal 2 both implemented and verified under SEC-04 / issue #51.**

**2026-12-03 — live TEST verification (post-application):**

- Applied `20261202000001_sec04_session_completion_column_privileges.sql` and
  `20261203000000_sec04_owner_completion_guard.sql` to `smarthatch-test`.
- Completion now requires the verified owner and an `Active -> Completed`
  transition. `egg_type`, `egg_quantity`, `start_date`, `temperature` and
  `owner_user_id` cannot be rewritten by a client; client DELETE is denied.
- `Completed -> Active` is rejected (0 rows). `active_settings` now has the
  `active_settings_singleton` unique index on TEST and cannot hold two rows.
- The stale G2 characterization test was rewritten to assert the new contract
  (one INSERT, one PATCH, one stored row) instead of the old two-row gap.
- `flutter analyze --no-pub lib test` clean; full suite 591/591 passed.
- Evidence: `docs/security/2026-12-03-test-owner-authorization.md`.

**2026-12-06 — per-batch settings supersede Proposal 2 (APPLIED to TEST):**

- The global `active_settings_singleton` index is incompatible with SEC-01:
  it allows exactly one settings row for the whole database, while SEC-01 makes
  settings owner-owned and owner-writable. A second verified owner can neither
  insert nor update its own setpoints.
- New forward migration
  `supabase/migrations/20261205000000_per_batch_settings_and_start_incubation.sql`
  adds `active_settings.session_id`, drops the global singleton, adds a unique
  index on `session_id`, and scopes reads through `incubation_can_read`.
- Settings writes become RPC-only: `start_incubation(...)` creates the session,
  ownership row and settings row in one transaction (verified identity, 6–12
  eggs, one active batch per owner); `update_incubation_settings(...)` edits only
  the caller-owned batch.
- `createSession` / `updateActiveSettings` in Flutter are replaced by
  `startIncubation` / session-scoped `updateActiveSettings`; the obsolete
  singleton-recovery path and its characterization tests were removed.
- The same migration ports the reviewed result guards: owner-only approval,
  one completion of an `Active` batch, and `eggs_hatched <= egg_quantity`.
- This formally supersedes the "one global settings row" part of SEC-04
  Proposal 2. The completion guard (Proposal 1) is unchanged.

**2026-12-06 — applied to TEST (`smarthatch-test`, `zbwntspdecngnicllwlw`):**

- Applied with `supabase db query -f <file> --project-ref zbwntspdecngnicllwlw`,
  **not** `supabase db push` (hosted migration history is absent/empty).
- Applied file hash (SHA-256):
  `D9F454DB4BFAE78BD497CA9EA1CE692AE5D3A9AE6DE67FF21ADC6A1CBA542FD4`.
- Read-only post-apply checks: `active_settings.session_id` present;
  `active_settings_singleton` gone; `active_settings_session_uidx` present;
  only `active_settings_select_batch` remains
  (`session_id IS NOT NULL AND incubation_can_read(session_id)`);
  `authenticated` has column `SELECT` only (no INSERT/UPDATE, including the
  SEC-01 column grants); `anon` has no table or column privileges;
  `service_role` keeps full access. `incubation_claim_legacy_session` is
  executable only by `postgres`/`service_role`; the other new helpers are
  executable by `authenticated`/`service_role`.
- Rollback-only two-user test passed with no committed rows: two verified users
  each started a batch; each saw exactly its own settings row (1) and none of
  the other's (0); a second active start for user 1 was refused with
  `active_batch_exists`; user 1's cross-owner `update_incubation_settings` was
  refused with `not_authorized`.
- Post-test data check unchanged: 0 `active_settings` rows, 1 active session,
  0 rows in `incubation_sensor_readings` / `trusted_devices` /
  `device_batch_links` / `ingest_nonces`.
- MAIN is still unapplied; the Flutter branch is not pushed.
- Evidence: `docs/security/2026-12-06-per-batch-settings-apply-plan.md`.

### #52 — SEC-05 sensor-ingestion security

| Field | Value |
|-------|-------|
| Status | IN PROGRESS — SEC-06 schema applied to TEST; Edge Function not deployed; MAIN unapplied |
| Corresponding task | SEC-05 |
| Scope | Sensor-ingestion security |

**Evidence (read-only, completed):**

- `C-4` revoked `INSERT` on `public.sensor_readings` for `anon` and `authenticated` on both MAIN and TEST.
- C-4 is a defense-in-depth table-level privilege revocation, NOT proof that SEC-05 is complete.
- A trusted sensor-ingestion path remains an outstanding design/implementation concern.

**Limitations:**

- Trusted hardware identity, device attribution, and secure ingestion bridge status: not recovered from existing tracker evidence — requires confirmation.
- Do not claim that hardware authentication, device attribution, or a secure ingestion bridge is implemented.
- Do not claim a particular original status, gate identifier, or acceptance criterion for #52 unless it can be recovered from existing evidence.

**2026-12-05 — SEC-06 candidate (written, not applied):**

- Added `supabase/migrations/20261204000000_sec06_batch_scoped_sensor_readings.sql`
  (`trusted_devices`, `device_batch_links`, `incubation_sensor_readings`,
  `ingest_nonces`) and `supabase/functions/sensor-ingest/index.ts`, plus the
  batch-scoped Flutter read in `getLatestReading(sessionId:)`.
- Remediated before review: invalid partial UNIQUE-in-`CREATE TABLE`,
  unsupported `CREATE POLICY IF NOT EXISTS`, client grants that exposed
  `hardware_key_hash`, duplicate-sample 200/409 handling, missing
  `Content-Type` check, non-numeric `batch_id`, and auth-vs-infrastructure
  error mapping.
- Verification: `flutter analyze --no-pub lib test` clean; `flutter test --no-pub`
  591/591 passed; `node --check` on the Edge Function passed.
- **NOT applied to TEST or MAIN, NOT deployed, no Deno type-check or live RLS
  test.** Design decisions still open: payload contract (C-02 vs SEC-06),
  per-device credential vs global `HARDWARE_INGEST_KEY`, atomic
  authorization+insert, MAIN applicability (SHARE-01 is TEST-only), and
  `ingest_nonces` retention.
- Evidence: `supabase/drafts/ROUND-49_SEC06_IMPLEMENTATION_REVIEW.md`.

**2026-12-06 — SEC-06 schema applied to TEST (Edge Function still undeployed):**

- Applied
  `supabase/migrations/20261204000000_sec06_batch_scoped_sensor_readings.sql`
  to `smarthatch-test` with `supabase db query -f`, after the per-batch
  settings migration. Applied file hash (SHA-256):
  `0BFD9C935B1AD39C51F54C7AE00847C6560402E12F846FB39F27148C87A5964A`.
  This hash covers the working-tree file as applied; the uncommitted
  SEC-06/sensor-messaging edits present at apply time are part of it.
- Read-only post-apply checks: `trusted_devices`, `device_batch_links`,
  `incubation_sensor_readings` and `ingest_nonces` exist with RLS enabled;
  `authenticated` can `SELECT` `incubation_sensor_readings` but cannot
  `INSERT`; `authenticated` cannot read `trusted_devices.hardware_key_hash`;
  `anon` cannot read `incubation_sensor_readings`; `service_role` can insert.
- **The `sensor-ingest` Edge Function was not deployed.** Until it is deployed
  with the SEC-06 configuration/secrets, no trusted ingestion writes occur and
  the new tables stay empty. That deployment requires separate approval.
- MAIN remains unapplied; SHARE-01 is TEST-only.

**Erratum (2026-12-07):** Migration
`supabase/migrations/20261204000000_sec06_batch_scoped_sensor_readings.sql`
lines 127–128 state that durable nonce storage "Enables exactly-once delivery
across restarts and instances." This claim is inaccurate. The Edge Function
(`supabase/functions/sensor-ingest/index.ts`, lines 78–85) correctly documents
weaker guarantees: no exactly-once delivery beyond database-level `sample_id`
uniqueness, and authorization read / nonce insert / reading insert are separate
PostgREST calls, not one atomic transaction. The migration file is not edited
because it has already been applied to TEST (hash
`0BFD9C935B1AD39C51F54C7AE00847C6560402E12F846FB39F27148C87A5964A`);
this erratum record is the authoritative correction. If SEC-06 is later applied
to MAIN, the comment should be corrected at that time.

### #56 — SEC-01 architecture and authorization design

| Field | Value |
|-------|-------|
| Status | PLANNING (design approved) |
| Corresponding task | SEC-05 (per reconciliation), SEC-01 authorization model |
| Scope | Authorization model and architecture decisions |

**Approved November 30, 2026 (design decisions only):**

1. Public users may read only explicitly selected current incubator status information.
2. Historical sensor readings and batch history require a verified registered account.
3. Starting an incubation session requires a verified registered account.
4. Changing incubation settings requires a verified registered account.
5. Completing an incubation session requires a verified registered account.
6. Recording hatch counts requires a verified registered account.
7. Hardware commands and sensor ingestion require a trusted hardware identity, not merely a signed-in user.

**Preserved constraints:**

- Anonymous Supabase Auth users do not qualify as verified registered users.
- Login does not automatically assign incubator ownership or authorize hardware.
- Shared global-batch architecture remains unchanged.
- Ownership columns, ownership assignment, multiple active batches, and machine-centric architecture are not approved.
- MAIN retains its four legacy tables: `active_settings`, `incubator_presets`, `incubator_sessions`, and `sensor_readings`.
- Do not migrate the five TEST-only `incubation_*` tables wholesale.

**Not yet implemented:** Any RLS policy or database constraint reflecting these decisions. App-level auth wiring is implemented (Revision 3 — Static Review Accepted — Local Flutter Validation Complete; Live Supabase Verification Pending); RLS enforcement remains outstanding.

---

## C. Approved Authorization Model

Same seven rules and seven preserved constraints as listed under #56 above. These are design approvals only, not implementation authorization.

**Auth state observed in source (read-only, Revision 3):**

- Status: **Implemented — Static Review Accepted — Local Flutter Validation Complete — Live Supabase Verification Pending.**
- `AuthGate` is wired into production startup via `lib/app.dart` (gated content; the missing-configuration path bypasses the gate).
- Automatic anonymous sign-in is removed; `AccountAuthService` is wired in `lib/main.dart`.
- `signUp`/`signIn`/`signOut` are implemented in `lib/services/account_auth_service.dart` with synchronous concurrency protection (`_beginAuth`), shared sign-in/sign-up exclusion, anonymous-session local sign-out (`SignOutScope.local`) before explicit authentication, valid registered-session replacement protection, and expired/null-expiry session handling.
- Static review ACCEPTED (no critical findings; no product-code warnings; minor optional test-hardening suggestions only). Local Flutter validation was executed on November 30, 2026: `flutter analyze --no-pub` reported 10 informational findings (all in two archived Dart review files under `docs/integration/cha-execution/`), with no warnings or errors; the complete Flutter test suite passed 589/589. Real Supabase authentication behavior was NOT verified; live Supabase verification remains pending.

---

## D. Workstream Dependencies

**Corrected dependency diagram (Correction E):**

```
#56 ──→ #48
#50 (repository-access review) ── independent, may proceed independently
#50 (rotation decision + execution) ──→ follows SEC-01 implementation + verification + team decision
#51 ── independent workstream
#52 ── independent workstream, subject to Ally's hardware architecture confirmation
```

**Key corrections:**

- #56 informs #48.
- #51 is an independent workstream (does not depend on #48).
- #52 is an independent workstream, subject to Ally's hardware architecture confirmation (does not depend on #48).
- #50 rotation follows SEC-01 implementation and verification plus the team decision.
- #50 repository-access review may proceed independently.

**Outstanding external inputs:**

- Kath's frontend response (verified account UI, registration, email verification, AuthGate wiring).
- Ally's hardware architecture response (trusted hardware identity, command authorization, transport architecture).

---

## E. Outstanding Targeted Checks

1. **`getLatestReading()` exact query inspection** — exact selected columns unresolved until verified. Actual database columns: `current_temperature`, `current_humidity`, `recorded_at`. UI lookup keys previously identified: `temperature`/`temp` and `humidity`/`relative_humidity`. Potential mismatch requires targeted source inspection. Do not claim the mismatch is conclusively confirmed without verifying the exact query.

2. **Existing `active_settings` rows and dependencies** — read-only inspection required before proposing a singleton constraint.

3. **Read-only Git working-tree inspection before future modifications** — verify working tree state before any implementation begins.

4. **Kath's frontend response** — verified account UI, registration, email verification, AuthGate wiring.

5. **Ally's hardware architecture response** — trusted hardware identity, command authorization, transport architecture.

---

## F. Implementation Approval Gates

| Gate | Prerequisite | Status |
|------|-------------|--------|
| G-1 | Read-only `getLatestReading()` query inspection completed | Pending |
| G-2 | Read-only `active_settings` rows + dependencies inspection completed | Pending |
| G-3 | Read-only Git working-tree inspection completed | Pending |
| G-4 | Kath frontend input received (verified account UI, registration, email verification, AuthGate wiring) | Pending |
| G-5 | Ally hardware architecture input received (trusted hardware identity, command authorization, transport) | Pending |
| G-6 | SEC-01 RLS policy rewrite designed against approved authorization model | Pending |
| G-7 | SEC-01 RLS implementation authorized | Pending |
| G-8 | SEC-03 rotate-or-accept team decision (after SEC-01 implementation + verification) | Pending |
| G-9 | SEC-04 `completeSession()` guard implemented | Implemented and verified — Proposal 1 targeted tests passed (30/30: `session_ownership_audit_test.dart` 9/9, `active_batch_finish_test.dart` 21/21) |
| G-10 | SEC-04 `active_settings` singleton constraint | SUPERSEDED 2026-12-06 — the global singleton is replaced by per-batch `active_settings.session_id`; applied to TEST, MAIN pending. Original Proposal 2 had been applied to MAIN. |

**Rule:** Approval to investigate does not authorize implementation. Each gate requires explicit user/go-ahead before implementation begins.

---

## G. Central Progress Table

| Issue | Task | Status | Evidence Basis | Next Gate |
|-------|------|--------|----------------|-----------|
| #48 | SEC-01 RLS hardening | IN PROGRESS - TEST verified 2026-12-03 | TEST owner-only matrix applied: verified-email owner checks, owner-only completion, owner-owned `active_settings`, verified-only reads. MAIN not migrated; SHARE-01 baseline missing from repo. | G-6, G-7 |
| #50 | SEC-03 key exposure and rotation | PLANNING — exposure assessment complete | Historical exposure documented (commit `0d25b17`, untracked `.env`, tracked `.env.example`); finalized assessment P-1–P-5 resolved, anon key, no privileged exposure confirmed (see .kilo/plans/1796092666651-smarthatch-repository-exposure-assessment.md) | G-8 |
| #51 | SEC-04 `completeSession()` guard | VERIFIED for Proposal 1; Proposal 2 (global singleton) SUPERSEDED 2026-12-06 | `completeSession()` requires `status = 'Active'`; throws `SessionNotActiveException` on zero affected rows. TEST: verified-owner + `Active -> Completed` policy, column-level UPDATE grants, DELETE denied, reopen denied. The global `active_settings_singleton` is replaced by per-batch `active_settings.session_id`, applied to TEST 2026-12-06; MAIN pending. Full suite 640/640; analyzer clean. | G-9, G-10 |
| #52 | SEC-05 sensor-ingestion security | IN PROGRESS — SEC-06 schema applied to TEST; Edge Function undeployed; trusted ingestion design still outstanding | `C-4` revoked `INSERT` on `public.sensor_readings` for `anon` and `authenticated` on MAIN and TEST — a mitigation, not proof of completion. SEC-06 tables (`trusted_devices`, `device_batch_links`, `incubation_sensor_readings`, `ingest_nonces`) now exist on TEST and client writes are denied, but `sensor-ingest` is not deployed and MAIN is unapplied. | Deployment approval; MAIN plan |
| #56 | SEC-01 architecture + authorization design | PLANNING (design approved); app-level auth Implemented — Static Review Accepted — Local Flutter Validation Complete — Live Supabase Verification Pending | 7-point model approved Nov 30, 2026; Revision 3 auth static review accepted; local Flutter validation complete (analyzer: 10 informational findings only, no warnings/errors; complete suite 589/589 passed); live Supabase verification pending | G-6 |

---

## Evidence-Based Completed Work (do not repeat)

- SEC-02: `.env` untracked confirmed; `.env` on disk confirmed; `.gitignore` lines 2–4 verified; `.env.example` tracked confirmed.
- SEC-03 historical exposure: commit `0d25b17` credential addition documented; rotation order documented (after SEC-01); finalized in `.kilo/plans/1796092666651-smarthatch-repository-exposure-assessment.md` (P-1–P-5 resolved).
- SEC-01 full RLS audit report and corrected addendum produced.
- Flutter query inspection: all 6 methods in `supabase_service.dart` documented.
- Authentication implementation inspection (historical, pre-Revision 3): AuthGate was not wired; anonymous sign-in was the default; verified users were identical to anonymous under the then-current policies. Superseded by Revision 3.
- Authentication integration readiness review (historical): previously NOT READY FOR INTEGRATION PLANNING. Superseded by Revision 3 — app-level authentication is now Implemented — Static Review Accepted — Local Flutter Validation Complete — Live Supabase Verification Pending; RLS/database enforcement remains outstanding.
- Local Flutter validation (November 30, 2026): `flutter analyze --no-pub` → 10 informational findings (all in two archived Dart review files under `docs/integration/cha-execution/`), no warnings or errors; `test/account_auth_service_test.dart` 29/29; `test/admin_preview_test.dart` 4/4 (preview uses `bypassAuthGate: true`); `test/hardware_console_sim_test.dart` 11/11 (fake PATCH returns HTTP 200 with an ID representation row matching `.select('id')`); complete suite `flutter test --no-pub` 589/589. Local validation only — live Supabase behavior not verified.
- Deep-link and email verification redirect inspection: NOT READY FOR REDIRECT IMPLEMENTATION PLANNING.
- Phase A documentation reconciliation: full inventory and reconciliation table completed.
- Phase A.1 external backup verification: backup exists externally at `C:\EggIncubator\backups\main_20261127_012259\`, SHA-256 verified; no restore performed.
- GitHub Security Issues Reconciliation: all five issues analyzed; all remain open per existing evidence.
- MAIN privilege hardening: The REVOKE statements from `supabase/migrations/20261130110000_privilege_hardening.sql` were manually executed against MAIN (project suopuhgtwyqkpupzvdng) via the Supabase SQL Editor. Revoked TRUNCATE from anon and authenticated on all four legacy tables (active_settings, incubator_presets, incubator_sessions, sensor_readings); revoked DELETE from anon and authenticated on sensor_readings. Post-application verification: all eight TRUNCATE checks false; both DELETE checks false; service_role DELETE and TRUNCATE true on all four tables; SELECT/INSERT/UPDATE unchanged. TEST untouched. No application source code changed.

---

## Backup and Recovery Qualifications

**External logical backup:** `C:\EggIncubator\backups\main_20261127_012259\`

- Logical backup files and SHA-256 checks were verified.
- Restore rehearsal was blocked by insufficient available RAM.
- No production restore validation was completed.
- Do not move, modify, or restore the backup.

---

## Limitations Preserved

- GitHub issue acceptance criteria were not retrieved through the API in the Kilo report. This limitation does NOT mean the issue pages were never reviewed by other means.
- Exact columns selected by `getLatestReading()` not fully verified — reader mismatch partially verified only.
- SEC-04 Proposal 1 targeted tests (30/30 passed) run against a fake Supabase REST API, not live MAIN or TEST databases. Production database verification (real PostgREST `.update().eq().select()` behavior under concurrency and network failure) remains outstanding.
- SEC-04 Proposal 2: `updateActiveSettings()` catches any `23505` unique-violation error code, not exclusively the `active_settings_singleton` constraint. Constraint-specific identification was not verifiable from the installed package source. Acceptable for current schema (only one insert-conflict constraint exists), but would need revisiting if additional unique constraints are added to `active_settings`.
- TEST database was not migrated. The complete Flutter test suite passed 589/589 locally on November 30, 2026 (`flutter test --no-pub`); this does not verify live Supabase behavior.
- Key type in `.env` history confirmed (P-5, high confidence) as `anon` via base64-value search, not full payload decode; no signature/current-validity test performed.
- Authentication Revision 3: source implemented and static review accepted; local Flutter analysis and tests executed on November 30, 2026 (analyzer: 10 informational findings only, no warnings or errors; complete Flutter test suite 589/589 passed). Real Supabase authentication behavior not verified. Live Supabase verification pending.

---

*End of tracker. Documentation only — no implementation performed.*