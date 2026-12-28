# SmartHatch project context

Updated: 2026-12-27. Source-grounded orientation, not a new contract/adoption record.

## Backend environments

Kath confirmed **smarthatch-test** is testing only and the separate **egg
incubator** project is final/production. She supplied test reference
`zbwntspdecngnicllwlw` (standard API URL
`https://zbwntspdecngnicllwlw.supabase.co`). On 2026-12-07 she supplied the
final/production reference: **`suopuhgtwyqkpupzvdng`** (standard API URL
`https://suopuhgtwyqkpupzvdng.supabase.co`), named *egg incubator* in her
Supabase dashboard. The local `.env` points at this production project, so
normal `main.dart` app builds talk to production; `.env.test` and the separate
`lib/backend_test.dart` launcher are locked to the test project.
See the [dated execution record](../handoff/2026-11-06/hardware-readiness/README.md).

The separate `lib/backend_test.dart` launcher is restricted to that test URL and
has no .env/global-session fallback. It reuses the existing account form with a
standalone memory-only client; login does not enter record/admin/hardware routes.
Normal startup/frontend remain unchanged. Local tests do not establish hosted
email/Auth/RLS behavior or hardware readiness. Test client key setup, actual
hosted test scope, environment-asset migration and native prerequisites remain
separate gates; no test data or accounts have been created by this execution.

## Current operating situation — read before planning

Kath reports the standalone incubation batch on the Arduino **completed on
18 November 2026, hatching 4 of 6 eggs** (owner-reported, received
2026-12-07), and clarifies that **Ally programmed the controller**. The app
was never connected; RTC and Bluetooth modules have not been physically tested.
Automatic temperature, humidity and turning were reported by Kath based on
Ally's assurance, not newly independently verified by this documentation task.

Read the [dated context correction and received responses](../handoff/2026-11-01/running-batch/README.md).
Do not confuse a candidate review's "not flashed" with a claim that the board
was never programmed. Which uploaded version ran remains to be matched from
existing records; do not ask who programmed it again. The batch is no longer
running, but physical intervention on the controller still requires separately
authorized scope and the outstanding safety prerequisites.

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
| All coding, including Flutter, backend and firmware/hardware work | Kath and Cha | Kath's explicit 2026-12-27 answer; no internal division or Cha personal acceptance inferred |
| Historical Arduino programming | Ally | Preserve the completed-batch programming attribution and dated reports; not the current working/approval contact |
| Previous backend contributions and reference | Cha/Mary | Preserve historical attribution; older paper-only guidance is superseded |
| Cross-component contracts | Relevant owners together | A review ACCEPT is not joint adoption or execution permission |

See DECISIONS.md OWN-20261227 for current precedence and the
[2026-11-04 responsibility acceptance](../handoff/2026-11-04/backend-responsibility-acceptance.md)
for its historical scope. Route current work/review questions to Kath and Cha,
not Ally. Older owner-specific review prompts are historical where they conflict.
This is not blanket PR/contract acceptance, permission to act on anyone's behalf,
or new physical clearance; separately scoped safety/operational gates remain.

## Selected design versus this checkout

The selected direction (D41, 2026-12-03) is **supplied Uno -> UART -> ESP32 ->
Wi-Fi -> authorized Supabase**. This supersedes D01's HC-05/Android bridge
selection; the Bluetooth bridge and older ESP8266/Windows-first proposals are
historical alternatives, not the current selection. See
[architecture](ARCHITECTURE.md) for evidence and implementation differences and
[`../hardware/`](../hardware/) for the current hardware/telemetry reviews.

In the inspected checkout:

- `lib/main.dart` initializes Flutter/environment/Supabase, anonymously signs in
  if no session exists, then starts the app. This is observed code, not proof of
  approved provisioning or least-privilege authorization.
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
