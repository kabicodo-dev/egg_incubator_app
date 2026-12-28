# V2 database-and-app preparation plan

Status: WORKING PLAN / NOT FINAL SQL / NOT APPROVED FOR EXECUTION.
Source: Kath's explicit correction and preparation request, 7 December 2026.

## Protected record and scope

- Production target: egg incubator, `suopuhgtwyqkpupzvdng`.
- Id `4` was deleted with Kath's approval; previous assignment plans are obsolete.
- Preserve existing id `5`: Completed, Chicken, 6 incubated, 4 hatched,
  26 October–18 November 2026. These dates/results are owner-reported history,
  not reconstructed hardware evidence.
- No new batch, replayed Start, invented readings or automatic ownership write.
- Preparation and local APK build only. No deployment, database/Auth/RLS change,
  account provisioning, hardware connection, reset, flash or powered testing.
- Preserve the delivered v1 APK. V2 is a partial testing build until its real
  integrations have attributable end-to-end verification.

## Corrections to prior claims

Database installation does not establish a functioning Start path, automatic
turning, live monitoring, or correctly assigned historical ownership.
Supabase dashboard credentials are not automatically an app Auth account.
Successful app login is evidence about Auth, not data/RPC availability.
The old preflight is historical; it is not a current production inventory.
No current account-row lookup or new production schema inspection has completed.

## Evidence and comparison gates before final SQL

1. Pin Cha's latest reviewed branch/commit and exact relevant files. Distinguish
   a cached remote-tracking reference from a currently confirmed remote head.
2. Inventory current production tables, columns, constraints, policies, grants,
   functions, triggers, migration ledger and relevant counts read-only. Confirm
   id 5's existing metadata and id 4's absence without changing either.
3. Compare each purpose across production, Cha's work, local rollout drafts and
   app calls. Reuse one authoritative representation per purpose; do not add
   parallel ownership, device mapping, telemetry or command tables by assumption.
4. Compare the exact supplied Uno/ESP32 files and hashes with Cha's ingest
   handler, validation and device/batch binding. Ally confirms no newer firmware.
5. Send the consolidated differences and contract questions to Cha for one
   shared plan. Record actual response and revision; do not invent agreement.
6. Only after these comparisons and coordination prepare final SQL for review.
   Applying it requires a separate authorization, reviewed target/hash, backup
   custody and successful restore rehearsal. No row-count-only backup substitute.

## Required behavior and acceptance evidence

| Area | Required behavior | Evidence before claiming completion |
| --- | --- | --- |
| Record changes | Server-enforced permission and validation; saving/pending/saved/failed feedback; matching stored readback; preserve retry identity | Local failure tests then authorized hosted readback and concurrent/retry tests |
| Historical batch | Preserve id 5 and provenance; assignment separately reviewed; never Start it | Fresh read-only comparison before/after any separately approved assignment |
| Readings | Bind trusted source to correct incubator and batch; retain source measurement time, receipt time and time-quality separately | Actual Uno sample through ESP32 ingest to stored batch and app, including wrong-binding rejection |
| Monitoring | Show actual values and measurement time; unavailable/unknown distinct from normal; stale or missing reports visible | Missing, delayed, reordered, duplicate and resumed uploads; no generated readings in real mode |
| Start | Owner-authorized request, stable idempotency identity and server-side duplicate protection; saved request is not Running | Entire app/backend/ESP32/Uno path, retries and recovery safely tested with attributable hardware state |
| Hardware feedback | Distinguish requested, rejected, accepted, started and current running state; retain unknown/timeout honestly | Matching command/batch/device acknowledgements and trustworthy physical state evidence |
| Warnings | Sensor faults, unavailable data, uncertain clock, stopped reports and rejected commands visible; no invented thresholds | Agreed warning/freshness rules and boundary tests |
| Permissions | Owner manages own incubations/invites/settings/result approval; monitor only explicitly shared records and provisional results | Server-enforced allowed/denied tests including cross-account access |

Approved shared-access constraints remain: seven-day invites, verified email
before monitor access, at most five active accepted plus unexpired pending slots,
batch-specific settings, owner confirmation before provisional results complete
the cloud record. Completion of a cloud record never proves physical Stop.
Monitors cannot Start, change settings, assign records or control hardware.

## Firmware and app release gates

Start remains disabled: do not enable it because a database row can be saved.
Current supplied firmware is not evidence of a Start/settings receiver or
completed automatic turning. The exact-file review must list Ally's changes:
request parsing/validation, authorized ESP32 delivery, Uno acceptance/rejection,
idempotency/restart behavior, real state feedback, identity/time-aware uploads,
turn scheduling/lockdown/status and fault handling as applicable.
No clock thresholds, wire schema, electrical safety clearance or turning success
is silently adopted by this plan.

UI-only changes and SmartHatch launcher icons can proceed independently.
Coordinator must review behavior-preserving diffs, run tests, build V2 once the
source is stable, verify target/identity/signature/hash, and publish a release
note listing every unsupported feature. No full-system readiness claim.

## Independent production snapshot — captured 2026-12-07

Authorized read-only dashboard query (`BEGIN TRANSACTION READ ONLY` …
`ROLLBACK`) against egg incubator / `suopuhgtwyqkpupzvdng` / `main PRODUCTION`,
role `postgres`, PostgreSQL 17.11. Stored outside Git at
`…\smarthatch-v2-feedback\PRODUCTION_READONLY_SNAPSHOT_20261207.json`.

| Evidence | Result |
|---|---|
| Public relations | **8 tables**: legacy 4 + `trusted_devices`, `device_batch_links`, `incubation_sensor_readings`, `ingest_nonces` |
| Columns / constraints / indexes / policies | 52 / 28 / 20 / 16 |
| Public routines | **0** (no `start_incubation`, `update_incubation_settings`, `shared_*`, helper predicates) |
| Triggers / views | **0 / 0** |
| Migration ledger | present, **0 rows** |
| Row counts | settings 1 · presets 3 · sessions 1 · legacy readings 40 · devices 0 · links 0 · SEC-06 readings 0 · nonces 0 |
| Protected batch | id **5** only: Completed, Chicken, 6 eggs, 4 hatched, 2026-10-26 → 2026-11-18. **id 4 absent.** |
| `incubator_sessions` | no `owner_user_id`; global `incubator_sessions_single_active` on `(status) WHERE status='Active'` |
| `active_settings` | no `session_id`; global `active_settings_singleton` on `((1))` |
| SEC-06 read policies | `*_select_authenticated` with `USING (true)` — **not batch-scoped** |
| Legacy `sensor_readings` | public INSERT policy and `anon` column INSERT still open (SEC-05 not applied) |
| `trusted_devices.hardware_key_hash` | authenticated has **no** SELECT (column-level grant list excludes it) |

Cha's design v1.1 and coordination plan independently report the same shape;
the coordinator's snapshot is the primary evidence. Neither document is approved
SQL or execution permission.

## Owner direction recorded 2026-12-07

Kath states the app-side code is treated as the contract and that Ally's firmware
will be adjusted to match it, with hardware testing planned for 2026-12-08.

Recorded as owner direction, with these factual qualifications, because they
change what can honestly be tested tomorrow:

- The app today does **not** yet transmit a Start request or a versioned settings
  snapshot, and the live incubation screen reads **local controller telemetry**
  rather than batch-scoped cloud readings. These are app-side gaps, not only
  firmware gaps.
- The supplied Uno energises the bulb on sensor fault and has no automatic
  turning. No app-side contract can make that behaviour safe; firmware and
  safety review are required regardless of who defines the message format.
- "Hardware adjusts to the app" is acceptable as a *design* direction for the
  wire format. It does not replace: an agreed settings payload, duplicate-start
  protection on the physical unit, hardware acceptance/state reporting, and
  verified real-reading upload.

## Current coordination and verification status

- Parallel reviews launched: Cha/backend comparison, exact Ally firmware
  capability review, and recovery/testing of interrupted UI-only changes.
- Supabase dashboard check redirected to sign-in. Fresh production inspection:
  BLOCKED pending owner dashboard sign-in; no query or mutation executed.
- GitHub CLI is unavailable. Latest remote-head verification and actual Cha
  coordination remain pending; local branch evidence alone is not agreement.
- Detailed review reports are being prepared outside Git under
  `C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-apk-verify-20261207\`.
- Final SQL: NOT PREPARED. Deployment: NOT RUN. Hardware integration: NOT RUN.

## Received Cha draft and device feedback — subsequent review

Kath supplied `C:\Users\ACER\Downloads\APK-v2-consolidated-db-backend-design.md`,
identifying `cha-branch2` revision `3969c79`. This is review input, NOT approved
SQL, an approved wire contract, current hosted evidence or authority to execute.
Its TEST-state claims are attributed to Cha pending independent verification.
It explicitly reports additional uncommitted work, which cannot be inferred
from the named commit alone.

Required matching-plan corrections before final SQL:

- Separate exact supplied firmware identification from proof of the installed
  board image. Draft section 1's "installed/supplied" wording conflicts with its
  own F1 "not confirmed" status. No board intervention is authorized to resolve it.
- A Start/batch id alone cannot deliver selected settings. Agree a versioned
  settings snapshot and safe Uno validation/application semantics, bound to
  the same request/batch/incubator identity. Do not invent payloads or settings.
- One active batch per owner is not mutual exclusion for one physical
  incubator. Review a single authoritative physical-incubator reservation and
  release/recovery model alongside existing guards, not a competing session table.
- Atomically persist the authorized intended request, settings snapshot,
  ownership and reservation or none of them. Ambiguous transport outcomes
  require reconciliation using the same idempotency identity, not a new batch.
- Request receipt/acceptance is not physical Start or current Running.
  Draft section 3.4's Running-from-acknowledgment wording must be corrected.
- Android live monitoring must use authorized batch/incubator-specific cloud
  measurements through one agreed service, not remain local-controller-only.
- Preserve actual acquisition versus receipt time, clock quality, delayed sample
  ordering and missing-report warnings. Thresholds and retry policy are unresolved.
- Do not adopt the proposed global hardware key or non-atomic ingest as accepted
  production risks. Resolve device impersonation, revocation and transaction
  boundaries with Cha/Ally before enablement.
- Sensor-fault bulb-ON behavior is a safety finding, not safety certification.
  Offline autonomous operation alone does not establish safe fault handling.
- Wire examples naming completed id 5 must never be executed or used as live
  command fixtures. Use separate fictional/local fixtures for command tests.
- Reuse existing reviewed shared-access, telemetry and notification purposes
  where compatible; do not silently assume a new warning type is accepted by
  current functions/constraints or create a parallel store.

Kath's filled checklist was parsed as data only (no attachment script execution).
All 21 checks are marked passed, with three additional requested UI revisions:
normal launcher label SmartHatch; remove ordinary Account heading and bottom
sign-in disclaimer while preserving Back, plus independent confirmation-password
visibility; move existing Sign out to Profile's bottom. These are local app tasks,
not authorization to change Auth, database assignments, Start or hardware.

Parallel lanes are implementing the bounded UI revisions and reviewing this
received draft. Current production inspection remains BLOCKED: OpenCode's
dashboard browser redirects to sign-in despite Kath's separate Chrome session.
The separate read-only inspection file is prepared outside Git:
`C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-v2-feedback\V2_PRODUCTION_READONLY_INSPECTION.sql`.
No inspection query has yet been run in this follow-up. Existing ownership,
grants, policies, functions and sensor tables must remain UNKNOWN CURRENT STATE
until the fresh result is obtained.
