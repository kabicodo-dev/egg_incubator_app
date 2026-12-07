# SmartHatch architecture — selected direction and observed code

Updated: 2026-12-07. Orientation only; owner review is pending for firmware and
backend sections. This does not freeze a wire schema or adopt a new API.

## Selected responsibility flow

**Selected route — supplied Uno/ESP32 direction, received 2026-12-03:** for the
supplied Uno/ESP32 implementation, telemetry flows
**Uno -> UART -> ESP32 -> Wi-Fi -> Supabase**. This supersedes D01's HC-05/
Android bridge selection; Bluetooth is **not** a requirement for this path.

> **Decision-numbering note (unresolved).** The main checkout records this
> direction as **D41** in `DECISIONS.md`. This branch independently used **D41**
> for "one cross-platform account system" and carries D33–D40, which the main
> checkout does not. The two `D41` entries collide on merge and the owner must
> choose the final numbering, so this file cites the direction **by date, not by
> number**. Do not renumber either register silently.

```text
Sensors / relays <-> Arduino Uno ==UART== ESP32 --Wi-Fi--> authorized Supabase
   (local control loop)                                      ^
                                                             |
                                       Android Flutter app (farmer UI;
                                       reads batch data from Supabase; the
                                       supplied firmware has no app-to-
                                       controller Start/settings interface)
```

**Current deployment is not the complete diagram above:** Kath reports an
occupied standalone Arduino incubator, programmed by Ally, with the app still
disconnected and RTC/Bluetooth physical tests pending. See the
[live-batch context](../handoff/2026-11-01/running-batch/README.md). Candidate compile/
host evidence does not identify the previously uploaded image; a review's
NOT FLASHED status does not mean the running board was never programmed.

Do not connect/start/reset it to make the implementation match the architecture.
Cha's proposed reconciliation concerns this same existing batch; it does not
authorize new Start/registration writes or reconstruct original evidence from
a current-state observation. Existing safety concerns require owner review, not
development experiments on the occupied incubator.

### Historical route (D01, superseded by the 2026-12-03 selection)

```text
Sensors / actuators <-> Arduino Uno --HC-05 Classic SPP--> Android Flutter bridge -> authorized Supabase
```

Sources: [species reference §5](../reference/SmartHatch_Final_Species_Reference.md),
[remaining-input directions](../planning/SmartHatch_Remaining_NonSpecies_Inputs.md)
and [closure response](../reviews/flutter/Kath-Remaining-Task-Closure-Response-2026-10-31.md).
Older documents describing ESP8266-first, Windows-authoritative or HC-05/Android
operation remain historical; they do not reopen this selected direction.

| Component | Responsibility boundary | Not proof of |
| --- | --- | --- |
| Uno | Local sensor/control loop, actuation, turning, fault/recovery behavior under selected approved contracts | Correct flashed image, safe electrical loads or completed physical tests |
| ESP32 | Forwards Uno readings over Wi-Fi and sends RTC messages to Uno (supplied code) | App control of the controller, real sensor delivery to Supabase, or a verified flashed image |
| Android Flutter | Farmer UI, presentation, Supabase reads when connected | Autonomous safety authority, app control of the controller, fresh source data from a recent receipt, or Running from ACK |
| Supabase | Authorized storage/access and backend API behavior; the sensor-ingest Edge Function is written, not deployed | Physical Running/Stop, acquisition timestamps or deployed RLS from local SQL alone |
| HC-05 | Historical transport under superseded D01; not part of the selected telemetry path | Application authorization, agreed lifecycle schema or successful integration |

Ally reviews controller/transport boundaries. Kath owns future backend identity,
authorization and persistence work following her explicit 2026-11-04 acceptance;
Cha's previous contributions remain attributed. See
[responsibility acceptance](../handoff/2026-11-04/backend-responsibility-acceptance.md).
Shared contracts require matching revisions and
actual owner dispositions, not implicit translation between old/new protocols.

## Current telemetry work — SEC-06 (written, not applied)

Cha's batch-scoped ingestion direction is written locally and **not accepted as
final, applied or deployed**:

- Proposed tables: `trusted_devices`, `device_batch_links`,
  `incubation_sensor_readings`, `ingest_nonces`; legacy
  `public.sensor_readings` stays a read-only archive.
- Upload path: ESP32 -> `supabase/functions/sensor-ingest` Edge Function ->
  service-role insert. Migration `20261204000000_sec06_batch_scoped_sensor_readings.sql`
  is **not applied** to TEST/MAIN; the function is **not deployed** and has no
  executed function/database tests.
- Known blocking defect (2026-12-06 review): the function declares `sampleId`
  but uses bare `sample_id` at lines 594 and 671, so a fresh upload cannot reach
  the insert path.
- Open before any hosted rollout: per-device credentials (the current global
  HARDWARE_INGEST_KEY is a documented limitation), atomic authorization + nonce
  + sample save, current-reading selection for delayed samples, executable
  ingest tests, and freshness rules (the 30-second and 24-hour rules are **NOT
  agreed**).
- Reviews: [`../hardware/2026-12-05-cha-ally-alignment-review.md`](../hardware/2026-12-05-cha-ally-alignment-review.md),
  [`../hardware/2026-12-06-follow-up-for-cha-and-ally.md`](../hardware/2026-12-06-follow-up-for-cha-and-ally.md)
  and [`../hardware/2026-12-03-uno-esp32-team-handoff.md`](../hardware/2026-12-03-uno-esp32-team-handoff.md).

## Observed Flutter layout

- `lib/main.dart`: startup and existing cloud bootstrap.
- `lib/app.dart`: Material app, Poppins theme and initial route.
- `lib/screens/`, `navigation/`, `dialogs/`: pages and flows.
- `lib/controllers/`: coordination/application state; inspect each controller's
  actual scope before assuming it owns production control.
- `lib/services/`: Supabase access, legacy serial/protocol handling and preparation seams.
- `lib/models/`, `widgets/`: data/presentation models and reusable UI.
- `lib/theme/app_theme.dart`: design tokens.

Use [PROJECT_STRUCTURE.md](PROJECT_STRUCTURE.md) for exact screen locations.
New code should import the owning file, not grow the compatibility barrel.

## Important gaps in this checkout

`classic_spp_byte_transport.dart` explicitly describes a future Android driver
seam and no production caller. `arduino_serial_factory.dart` selects an existing
libserialport-backed implementation or unsupported stub; this is not HC-05
implementation evidence (that route is historical under the 2026-12-03
selection). **No Android SPP driver is required for the selected telemetry
path** — the phone only reads batch data from Supabase. Do not add speculative
protocol adapters to bridge the gap.

At locally recorded `origin/development` `7469fec`, startup uses build-time
Supabase configuration and still signs in anonymously when no session exists.
The merged login-gate component is not complete startup integration. Auth-entry,
shared-routing/scoping and backend alignment lanes remain in progress; see the
[consolidated backlog](../planning/CONSOLIDATED_BACKLOG.md).
The service has existing direct settings/session operations. Those observations
are not the proposed protected offline bootstrap, durable outbox, result-only
API or verified secure installation architecture.

Later 2026-12-02 lane reports advance local implementation only: auth `28a4498`,
shared `49dc779`, backend quarantine `03df097`, website adapter/vendor
`6a2b113` + `eea4ed1`. Shared full-suite failures remain open (557 pass / 68
fail); regression repair is on integrated `ad556fd`, not a full PASS.
Batch-specific settings and combined pending/accepted five-slot capacity are
now approved semantics (D37), with backend draft implementation in progress.
SHARE-01 owner approval sets cloud Completed, not physical Stop. Approved
self-hosted JS 2.120.0 local/mock preparation (D38) is not website page wiring,
cloud sync/admin, callback/recovery approval or hosted redirect configuration.

`arduino/SmartHatch_Uno/` and `arduino/SmartHatch_Combined/` both exist. Do not
choose the production/flashed image by filename or delete one as redundant.
`supabase/migrations/` is local migration history, not a live schema/policy audit.
The supplied 2026-12-02 read-only hosted inventory reports a single-active
**unique index exists**; no missing-trigger inference is warranted. A zero-row
migration ledger does not prove the schema was built by hand. No hosted operation
is permitted now; D33–D36 distinguish target, evidence and deferred operations.

## Evidence and state boundaries

- Target/profile configuration != actual measurement.
- Source acquisition time != phone receipt != cloud persistence time.
- Connection != authority/readiness; ACK != confirmed current Running.
- Historical Start != current operation; cloud Active != device Running.
- A saved hatch result != physical Stop or automatic release of a batch guard.
- Same-batch recovery preserves original identity/Start; it is not a new Start.
- Mock readings, USB/simulator demos and review fixtures remain explicitly labeled.

The [manual-result 0.2 review](../review-evidence/manual-result-02-2026-10-31/RESPONSE.md)
advances scoped review findings only. Do not transplant its model into production
or migrate old outbox data under this documentation task.

## Cross-component change checklist

Identify the exact selected contract/source revision, affected owners and current
implementation first. Preserve identities and evidence. Test local boundaries,
then obtain separately authorized integration/physical evidence. Document what
was not tested. No automatic hardware retry, guessed source/clock authority,
schema change or production action follows from editing this guide.
