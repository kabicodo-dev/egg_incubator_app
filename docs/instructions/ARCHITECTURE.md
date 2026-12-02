# SmartHatch architecture — selected direction and observed code

Updated: 2026-12-02. Orientation only; owner review is pending for firmware and
backend sections. This does not freeze a wire schema or adopt a new API.

## Selected responsibility flow

**Current deployment is not the complete diagram below:** Kath reports an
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

```text
Sensors / actuators <-> Arduino Uno autonomous control
                                |
                         HC-05 Classic SPP
                                |
                       Android Flutter bridge
                                |
                       authorized Supabase
```

Sources: [species reference §5](../reference/SmartHatch_Final_Species_Reference.md),
[remaining-input directions](../planning/SmartHatch_Remaining_NonSpecies_Inputs.md)
and [closure response](../reviews/flutter/Kath-Remaining-Task-Closure-Response-2026-10-31.md).
Older documents describing ESP8266-first or Windows-authoritative operation
remain historical; they do not reopen this selected direction.

| Component | Responsibility boundary | Not proof of |
| --- | --- | --- |
| Uno | Local sensor/control loop, actuation, turning, fault/recovery behavior under selected approved contracts | Correct flashed image, safe electrical loads or completed physical tests |
| HC-05 | Selected local communications transport | Application authorization, agreed lifecycle schema or successful integration |
| Android Flutter | Farmer UI, presentation, selected bridge/recording/reconciliation duties when implemented | Autonomous safety authority, fresh source data from a recent receipt, or Running from ACK |
| Supabase | Authorized storage/access and selected backend API behavior when implemented | Physical Running/Stop, acquisition timestamps or deployed RLS from local SQL alone |

Ally reviews controller/transport boundaries. Kath owns future backend identity,
authorization and persistence work following her explicit 2026-11-04 acceptance;
Cha's previous contributions remain attributed. See
[responsibility acceptance](../handoff/2026-11-04/backend-responsibility-acceptance.md).
Shared contracts require matching revisions and
actual owner dispositions, not implicit translation between old/new protocols.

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
implementation evidence. Do not add speculative protocol adapters to bridge the gap.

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
