# SmartHatch architecture — selected direction and observed code

Updated: 2026-12-27. Orientation only; current responsibility is recorded below,
not completed firmware/backend review. This does not freeze a wire schema or adopt a new API.

## Selected responsibility flow

**Selected route — D41 (2026-12-03):** for the supplied Uno/ESP32
implementation, telemetry flows **Uno -> UART -> ESP32 -> Wi-Fi -> Supabase**.
This supersedes D01's HC-05/Android bridge selection; Bluetooth is not a
requirement for this path. See [DECISIONS.md](DECISIONS.md) D41.

```text
Sensors / relays <-> Arduino Uno ==UART== ESP32 --Wi-Fi--> authorized Supabase
   (local control loop)                                      ^
                                                             |
                                       Android Flutter app (farmer UI;
                                       reads batch data from Supabase; the
                                       supplied firmware has no app-to-
                                       controller Start/settings interface)
```

**Batch status (owner-reported, received 2026-12-07):** the standalone Arduino
batch, programmed by Ally, **completed on 18 November 2026, hatching 4 of 10
eggs**; the app was never connected and RTC/Bluetooth physical tests are
pending. See the [live-batch context](../handoff/2026-11-01/running-batch/README.md).
Candidate compile/host evidence does not identify the previously uploaded image;
a review's NOT FLASHED status does not mean the board was never programmed.

The batch is no longer running, so running-batch physical protections are
historical for it. Do not connect/start/reset hardware to make the
implementation match the architecture: Cha's proposed reconciliation concerns
this completed batch and does not authorize new Start/registration writes or
reconstructed original evidence. Physical intervention still requires separately
authorized scope, current maintainer coordination and the outstanding safety
prerequisites (independent overtemperature protection, power-arrangement review).

### Historical route (D01, superseded by D41)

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
| ESP32 | Forwards Uno readings over Wi-Fi and sends RTC messages to Uno (D41 supplied code) | App control of the controller, real sensor delivery to Supabase, or a verified flashed image |
| Android Flutter | Farmer UI, presentation, Supabase reads when connected | Autonomous safety authority, app control of the controller, fresh source data from a recent receipt, or Running from ACK |
| Supabase | Authorized storage/access and backend API behavior; the sensor-ingest Edge Function is written, not deployed | Physical Running/Stop, acquisition timestamps or deployed RLS from local SQL alone |
| HC-05 | Historical transport under superseded D01; not part of the selected telemetry path | Application authorization, agreed lifecycle schema or successful integration |

Current precedence (Kath's explicit answer, 2026-12-27; DECISIONS.md
OWN-20261227): Kath and Cha now do all coding, including firmware/hardware
work. Coordinate controller/transport and backend/app questions with them, not
Ally as a current working/approval contact. No duty split or Cha personal
acceptance is inferred. Preserve Ally's prior programming, Cha/Mary's
contributions and the historical
[responsibility acceptance](../handoff/2026-11-04/backend-responsibility-acceptance.md).
This change grants no physical clearance or deployment permission.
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
- Open before any hosted rollout: per-device credentials (the current global key
  is a documented limitation), atomic authorization + nonce + sample save,
  current-reading selection for delayed samples, executable ingest tests, and
  freshness rules (the 30-second and 24-hour rules are NOT agreed).
- Reviews and exact findings:
  [`../hardware/2026-12-05-cha-ally-alignment-review.md`](../hardware/2026-12-05-cha-ally-alignment-review.md),
  [`../hardware/2026-12-06-follow-up-for-cha-and-ally.md`](../hardware/2026-12-06-follow-up-for-cha-and-ally.md)
  and the team handoff
  [`../hardware/2026-12-03-uno-esp32-team-handoff.md`](../hardware/2026-12-03-uno-esp32-team-handoff.md).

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
implementation evidence (that route is historical under D41). Do not add
speculative protocol adapters to bridge the gap.

Startup currently waits on environment/Supabase and may anonymously sign in.
The service has existing direct settings/session operations. Those observations
are not the proposed protected offline bootstrap, durable outbox, result-only
API or verified secure installation architecture.

`arduino/SmartHatch_Uno/` and `arduino/SmartHatch_Combined/` both exist. Do not
choose the production/flashed image by filename or delete one as redundant.
`supabase/migrations/` is local migration history, not a live schema/policy audit.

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
