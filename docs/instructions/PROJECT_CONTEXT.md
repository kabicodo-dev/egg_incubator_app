# SmartHatch project context

Updated: 2026-12-02. Source-grounded orientation, not a new contract/adoption record.

## Backend environments

Kath confirmed **smarthatch-test** is testing only and the separate **egg
incubator** project is final/production. She supplied test reference
`zbwntspdecngnicllwlw` (standard API URL
`https://zbwntspdecngnicllwlw.supabase.co`). This is the historical test target.
See the [dated execution record](../handoff/2026-11-06/hardware-readiness/README.md).

**Update 2026-12-02:** Kath directed that accounts, records and owner/monitor
access move toward the separate main production project and that the test database
become historical. She subsequently supplied main reference
`suopuhgtwyqkpupzvdng`, URL `https://suopuhgtwyqkpupzvdng.supabase.co`.
Disregard the test database as transfer target, but keep its isolated launcher
until deliberate retirement. Backup/conflict handling, schema/data procedures and
execution authorization remain gates. Only read-only hosted inventory was
approved; no more hosted activity now. No transfer or production mutation is
claimed. See D33–D36 and the [consolidated backlog](../planning/CONSOLIDATED_BACKLOG.md).

The separate `lib/backend_test.dart` launcher is restricted to that test URL and
has no .env/global-session fallback. It reuses the existing account form with a
standalone memory-only client; login does not enter record/admin/hardware routes.
That launcher's isolation does not describe normal startup. Local tests do not establish hosted
email/Auth/RLS behavior or hardware readiness. Test client key setup, actual
hosted test scope, environment-asset migration and native prerequisites remain
separate gates; no test data or accounts have been created by this execution.

**Update 2026-12-06 (D43):** Kath requested a real test APK and approved-backend
preparation, including the offered bounded read-only main-project preflight.
The main target remains the named **egg incubator** project above. This reopens
metadata/settings/aggregate inspection only, not hosted mutation or deployment.
The dashboard session is expired; no fresh database preflight result exists yet.
The exact rollout/backup/restore and ownership/Auth decisions still require review.

## Current operating situation — read before planning

Kath reports an **existing standalone incubation batch** on the Arduino and
clarifies that **Ally programmed the controller**. The app has not been connected;
RTC and Bluetooth modules have not been physically tested. Automatic temperature,
humidity and turning are reported by Kath based on Ally's assurance, not newly
independently verified by this documentation task.

Read the [dated context correction and received responses](../handoff/2026-11-01/running-batch/README.md).
Do not confuse a candidate review's "not flashed" with a claim that the running
board was never programmed. Which uploaded version is running remains to be
matched from existing records; do not ask who programmed it again or disturb the
occupied controller to obtain the answer.

Continue app work separately. Do not send a second Start or create a duplicate
batch to make the app catch up. Cha's existing-batch reconciliation proposal does
not itself implement/approve registration. Preserve operator-reported start and
metadata with provenance/uncertainty; no verified day or controller identity is
invented. This update is not proof of safety clearance or completed integration.

## Product and scope

SmartHatch is an automated multi-species egg-incubator project with a Flutter
farmer interface, Arduino controller and Supabase records. The UI retains
Chicken, Philippine Mallard Duck/Itik and Japanese Quail/Pugo content. The
physical pilot remains Chicken-first and subject to separate safety/readiness
authorization. New batches use fresh, fertile eggs only, not transferred or
previously incubated eggs. Prior SmartHatch batches remain available in History.

Species content is already approved per Kath. Quail duration is confirmed as
18 days. Identifying/transcribing the previously approved numeric source is not
a request to approve the same species again. See the
[species reference](../reference/SmartHatch_Final_Species_Reference.md).

## Who maintains what

| Area | Owner / review contact | Boundary |
| --- | --- | --- |
| Flutter, farmer wording, UI/UX | Kath | Screens, presentation and app integration |
| Arduino and hardware | Ally | Firmware, wire/source evidence, hardware validation |
| Future Supabase/backend development | Kath | Explicit responsibility acceptance on 2026-11-04; implementation/deployment scope remains separate |
| Previous backend contributions and reference | Cha/Mary | Cha now focuses on the paper; preserve historical attribution |
| Cross-component contracts | Relevant owners together | A review ACCEPT is not joint adoption or execution permission |

See [Kath's responsibility acceptance](../handoff/2026-11-04/backend-responsibility-acceptance.md).
This supersedes older pending-responsibility statements only, not blanket PR or
contract acceptance. This is not a grant of permission to act on someone's behalf. Have Ally and
Cha review their [instruction sections](INSTRUCTION_REVIEW.md).

## Selected design versus this checkout

The selected direction is **autonomous Uno -> HC-05 Classic SPP -> Android
Flutter -> authorized Supabase**. Older ESP8266/Windows-first proposals are
historical alternatives, not the current selection. See
[architecture](ARCHITECTURE.md) for evidence and implementation differences.

In the inspected checkout:

- At locally recorded `origin/development` `7469fec`, `lib/main.dart` uses build-time
  Supabase settings (not a bundled `.env`) but still signs in anonymously if no
  session exists. PR 66 merged a tested login-gate component, not complete
  production startup wiring. The auth-entry lane is in progress; no merged fix
  or hosted Auth verification is claimed.
- Screens are split under `lib/screens/`; controllers, services and presentation
  models/widgets are separate. Use the [code lookup](PROJECT_STRUCTURE.md).
- Serial code and protocol parsing exist. `ClassicSppByteTransport` explicitly
  describes a future driver seam, not an implemented production Bluetooth bridge.
- Two firmware directories and local Supabase migrations exist. Their presence
  does not identify the selected/flashed image or prove deployed database state.
- Some source adapters and integration policies remain open. Do not turn a UI
  test, source inspection or mock connection into a physical-readiness claim.

These observations must be rechecked after merges; they are not assertions about
Ally's or Cha's separate checkout.

**Later 2026-12-02 coordinator handoff:** auth source `28a4498` is locally
implemented (154 targeted tests passed, clean analysis reported); shared source
`49dc779` has 66 targeted passes but full-suite **557 passed / 68 failed**.
Regression repair is in progress on integrated `ad556fd`; no integrated full
PASS is claimed. Backend `03df097` quarantines unsafe SQL; execution remains
blocked without Docker/Postgres. Website `6a2b113` + `eea4ed1` prepares an
isolated adapter and approved self-hosted SDK, not real page wiring/sync/admin.
These are coordinator-reported lane results, not tests rerun by this docs lane.
D37–D38 record the newly answered capacity/settings/SDK scope and deferred
email-return page; the backlog holds current verification gates.

## Read in this order

1. [Decision register](DECISIONS.md): settled answers, qualifications and sources.
2. [Architecture](ARCHITECTURE.md): responsibilities and current gaps.
3. [Design guide](DESIGN_GUIDE.md) for UI work.
4. [Remaining-input checklist](../planning/SmartHatch_Remaining_NonSpecies_Inputs.md)
   for older open items, **then check newer reviews before repeating a request**.
5. [Manual-result 0.2 delta review](../review-evidence/manual-result-02-2026-10-31/RESPONSE.md):
   newer scoped findings, including M08 approval and exact 0.2 version pinning.

## Evidence vocabulary

- **Recorded/approved:** an attributed answer exists for that exact scope.
- **Proposed/review-accepted:** candidate design or scoped review disposition;
  not automatically adopted, implemented or deployable.
- **Implemented:** actual source exists in the identified checkout/revision.
- **Local/mock tested:** only the stated local test boundary was exercised.
- **Integration/physical verified:** requires actual attributable results for the
  named system/image/device and allowed operations; never infer from the above.

This documentation task runs no cloud/hardware operations and changes no app,
firmware, schema, safety clearance or whole-task acceptance status.
