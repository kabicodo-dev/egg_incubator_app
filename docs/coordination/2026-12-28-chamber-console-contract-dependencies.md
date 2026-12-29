# Chamber Console frontend — contract dependencies and coordination record

Date: 2026-12-28
Scope: Flutter frontend preparation only. No firmware, hardware map, database
schema, Supabase function, migration or deployed endpoint is changed by this
work. No physical/board/cloud operation or verification is claimed.

## What was prepared

The existing Flutter app now contains an additive **Hardware Console** for
independent **Incubator Control** and **Brooder Control** sections:

- `lib/models/chamber_console_models.dart` — transport-agnostic chamber,
  lifecycle, actuator-observation, reading-status, capability, fault and
  manual-override policy models.
- `lib/controllers/chamber_console_controller.dart` — ChangeNotifier
  application state for lifecycle, target temperature and manual-override
  intents. It consumes only `ChamberControlPort`.
- `lib/services/chamber_control_port.dart` — abstract command seam plus an
  explicitly labelled in-memory `PreviewChamberControlPort`. **No production
  adapter is bound and no serial/protocol import exists here.**
- `lib/screens/hardware/chamber_console_page.dart` — new operator console.
- `lib/widgets/hardware/` — reusable connection banner, fault card, chamber
  status pill, reading tile, actuator status tile, operating-mode badge,
  manual-override controls, brooder lifecycle status/controls, and the two
  chamber panels.
- `lib/screens/profile/account_settings_screen.dart` — `Hardware diagnostics`
  opens the new console; the previous simulator screen is kept as
  `Hardware simulator (legacy preview)`.

The console is wired behind Account → Hardware diagnostics as a **preview using
sample data** until the contracts below are approved and implemented. The
preview banner says "Preview data — not connected to hardware". The legacy
`IncubatorDashboardPage` and farmer Home/Species/History flows were left intact.

Widget tests under `test/hardware/` cover all seven brooder lifecycle states,
explicit physical-transfer confirmation, STARTING/STOPPING pending states,
command failure, ON/OFF/UNKNOWN/STALE/FAULT actuator rendering, unknown/stale/
fault telemetry, capability-gated optional hardware, preview vs loading/
disconnected/stale/fault connection indicators, requested vs observed state and
the non-verification meaning of command acknowledgement, target edit success/
failure/disabled states, manual override enable/return/blocked/failure states,
sensor-fault protection and blocking safety interlocks.

## Not done / intentionally blocked

- No actuator, lifecycle or target command is sent to real hardware.
- No firmware, pin map, hardware-capability source, protocol parser/envelope or
  backend snapshot source was invented.
- The optional exhaust fan, brooder fan and brooder humidifier are capability
  flags; they render only when their capability is true. The brooder fan is
  **not** assumed installed or mapped.
- Manual override is allow-listed per actuator and is empty by default.
- No manual override can bypass a sensor fault or a blocking interlock.

## Dependencies on the firmware/hardware agent

Please confirm from the approved hardware map and controller design:

1. **Actuator inventory and ids**
   - Incubator bulb, incubator circulation fan, incubator humidifier and egg
     turning are in the current UI structure.
   - Is the **exhaust/intake fan** installed and part of the approved hardware
     map? It is hidden while `ChamberHardwareCapabilities.exhaustFan` is false.
   - Is a **brooder fan** installed? No pin or id is assumed. It is hidden
     until `brooderFan` is explicitly confirmed; do not treat its presence in
     the model as a pin/installation decision.
   - Is the **brooder humidifier** supported? It is hidden while
     `brooderHumidifier` is false.
   - Provide the stable actuator ids/labels the protocol will use (the preview
     uses `incubatorBulb`, `incubatorFan`, `exhaustFan`,
     `incubatorHumidifier`, `eggTurningServo`, `brooderBulb`, `brooderFan`,
     `brooderHumidifier`).
2. **Observed vs requested state**
   - How does the device report observed relay/fan state separately from the
     last requested state? What does it report when telemetry is missing,
     stale or a relay/sensor faults?
   - Confirm which faults/interlocks must block manual override and how they
     are reported. The UI currently blocks manual enable/change when any
     chamber sensor reading is `FAULT`, any reported fault sets
     `blocksManualOverride`, or the actuator itself is in `FAULT`.
3. **Brooder lifecycle contract**
   - Confirm authoritative meaning/transitions for `IDLE`, `STARTING`,
     `BROODING`, `STOPPING`, `STOPPED`, `FAULT`, `UNKNOWN`.
   - Which telemetry/ACK transitions to `BROODING` and `STOPPED`? The UI
     currently treats a successful start/stop command acknowledgement as the
     transition to `BROODING`/`STOPPED` (as requested in the brief), and shows
     `FAULT` on command failure.
   - Is `Stop` allowed from `FAULT` (currently offered as the safe-direction
     request) and in any other state?
   - Who resets brooder day, what day is reported after `BROODER_START`, and
     what is reported when the brooder has never started (`null` → `—`, never
     Day 1)?
   - Confirm the incubator lifecycle states/labels the UI should display.
4. **Brooder target configuration**
   - Is a configurable brooder temperature target supported by the approved
     controller contract? What range/validation belongs to the firmware vs
     UI? The UI currently rejects non-finite/non-positive/≥100 °C as basic
     input sanity only and does not claim a safety limit.
5. **Manual override**
   - Which actuators (if any) are allow-listed for manual override, and what
     command/interlock rules apply? The UI default allow-list is empty.
   - How does automatic control resume when the operator selects "Return to
     automatic"? The UI sends an explicit request and shows automatic mode only
     after acknowledgement.
6. **Freshness and staleness**
   - Provide the approved freshness/validity rule and source acquisition time.
     The UI has explicit `STALE` states but no invented timeout. Receipt time
     must not be presented as acquisition time.

## Dependencies on the protocol agent

1. **Selected transport and envelope**
   - Confirm the approved app ↔ controller path under D41 (`Uno -> UART ->
     ESP32 -> Wi-Fi -> Supabase`) and the exact message/command family.
   - The repository currently contains an older JSON-lines protocol
     (`lib/services/arduino_protocol.dart`) and the Uno source uses text
     commands (`PING`, `EGG:`, `BROODER_START`, `BROODER_STOP`, `BROODER_DAY:`).
     They are not assumed to be the approved app contract and neither is bound
     to this console.
2. **Commands required by `ChamberControlPort`**
   - `startBrooder()` — request/envelope, acknowledgement, rejection and
     timeout semantics, and whether the ACK carries a brooder day.
   - `stopBrooder()` — same.
   - `setBrooderTargetTemperature(celsius)` — whether supported, target units,
     ACK/rejection format.
   - `setManualOverride(actuatorId, enabled)` — enable/disable override and
     acknowledgement format.
   - `requestActuatorState(actuatorId, on)` — accepted only while override is
     active; ack is command confirmation only, never physical verification.
3. **Snapshot/telemetry fields needed to populate `HardwareConsoleSnapshot`**
   - Incubator and brooder temperature/humidity readings with validity/fault
     indicators, source acquisition timestamp and stale classification.
   - Incubator and brooder lifecycle state, brooder day, target temperature,
     target humidity range (incubator).
   - Per-actuator observed state, requested state, command phase/error,
     manual-override-active flag, optional schedule detail.
   - Fault/interlock list with chamber id, severity, message and
     `blocksManualOverride`.
   - Concrete failure/timeout text mapping; no automatic command retry is
     implemented by this UI.
4. **Read model / backend**
   - If the app receives device state through Supabase rather than directly,
     provide the approved read RPC/view/table shape and freshness field. No
     database schema or migration is assumed or modified by this frontend
     preparation.

## Integration handoff once contracts are approved

Implement a production `ChamberControlPort` adapter and a snapshot source
(protocol/controller or backend) that maps approved device data into
`HardwareConsoleSnapshot`, then pass a `ChamberConsoleController` into
`ChamberConsolePage`. No widget changes should be needed for command binding;
widgets already call controller intents only.
