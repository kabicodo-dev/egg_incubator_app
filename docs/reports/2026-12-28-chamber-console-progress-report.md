# SmartHatch Chamber Console — Progress Report

Date: 2026-12-28
Scope: Flutter frontend preparation for the Incubator + Brooder control restructure
Status: UI structure, models, controller, reusable components, preview data and widget tests prepared; production command binding remains pending contract approval.

## 1. Completed work

### 1.1 Separate Incubator and Brooder interfaces

Added a new operator **Hardware Console** with two clearly separated sections.

**Incubator Control**
- Temperature and humidity readings with explicit `CURRENT`, `UNKNOWN`, `STALE` and `FAULT` presentation.
- Target temperature and target humidity range.
- Incubation lifecycle indicator.
- Actuator status rows for:
  - Incubator bulb.
  - Circulation fan.
  - Exhaust fan — shown only when confirmed by the hardware capability contract.
  - Humidifier.
  - Egg turning, including schedule detail.
- Automatic vs manual operating-mode badge.

**Brooder Control**
- Brooder temperature and humidity readings with the same honest reading states.
- Configurable brooder temperature target, capability-gated.
- Actuator status rows for:
  - Brooder bulb.
  - Brooder fan — hidden unless mapping is confirmed; no fan pin or installation is assumed.
  - Brooder humidifier — hidden unless supported by capability.
- Brooder lifecycle status and brooder day (`—` when not established).
- Automatic vs manual operating-mode badge.
- Explicit lifecycle controls.

### 1.2 Brooder lifecycle contract in the UI

Implemented all seven explicit lifecycle states:

- `IDLE` — Brooder has not started.
- `STARTING` — Start request is being processed.
- `BROODING` — Device has acknowledged the lifecycle transition.
- `STOPPING` — Stop request is being processed.
- `STOPPED` — Brooder has stopped.
- `FAULT` — A brooder-related fault exists.
- `UNKNOWN` — Device state cannot be established.

Behaviour:
- The brooder is independent of the incubator; there is no mutually exclusive Incubator/Brooder toggle.
- Start requires an explicit **Confirm physical transfer** dialog with a checkbox before the request is sent.
- No automatic start from the incubation countdown.
- Start/Stop show pending `STARTING`/`STOPPING` states while waiting for acknowledgement.
- Command failure moves the lifecycle to `FAULT` and shows an error notice.

### 1.3 Actuator status presentation

Reusable actuator presentation supports all five required observed states:

- `ON`
- `OFF`
- `UNKNOWN`
- `STALE`
- `FAULT`

Safeguards in the UI/model:
- Missing telemetry maps to `UNKNOWN`, never to `OFF`.
- Requested state is displayed separately from observed state.
- Command acknowledgement updates only requested/command state; it does not change observed state.
- Acknowledgement copy explicitly says `Acknowledged — physical state not verified`.
- Conflicting requested and observed states are called out.

### 1.4 Manual override controls

Prepared capability-gated manual-override UI and policy:
- Manual override is allow-listed per actuator and is empty by default until the approved firmware contract enables it.
- Operator must explicitly enable manual override.
- Active override is visibly labelled `MANUAL OVERRIDE ACTIVE` and explains that automatic control is overridden.
- Clear `Return to automatic` action.
- Sensor `FAULT` readings block manual enable/change.
- Blocking safety interlocks and actuator faults block manual enable/change.
- Returning to automatic remains available when connected, even during a fault.
- Manual command failure is reported and leaves observed state unchanged.
- Widgets call controller intents only; no serial commands are written in widgets.

### 1.5 Connection, loading and fault presentation

Reusable indicators cover:
- Loading device state.
- Connected.
- Disconnected.
- Stale data.
- Connection fault.
- Explicit preview data.
- Persistent chamber fault/interlock notices.
- Action feedback notices for successes and command failures.

### 1.6 Architecture and code organisation

Added:
- `lib/models/chamber_console_models.dart` — chamber, lifecycle, actuator, reading, capability, fault and manual-override policy models.
- `lib/controllers/chamber_console_controller.dart` — ChangeNotifier state/controller.
- `lib/services/chamber_control_port.dart` — transport-agnostic command seam and in-memory preview port.
- `lib/screens/hardware/chamber_console_page.dart` — operator console screen.
- `lib/chamber_console_preview.dart` — isolated UI preview entry with no Supabase, credentials, serial or hardware access.
- Reusable widgets under `lib/widgets/hardware/`:
  - `actuator_status_tile.dart`
  - `brooder_control_panel.dart`
  - `brooder_lifecycle_controls.dart`
  - `chamber_reading_tile.dart`
  - `chamber_section_card.dart`
  - `chamber_status_pill.dart`
  - `connection_status_banner.dart`
  - `fault_indicator_card.dart`
  - `incubator_control_panel.dart`
  - `manual_override_controls.dart`
  - `operating_mode_badge.dart`

Navigation/update:
- `Account → Hardware diagnostics` now opens the new console.
- Previous simulator page remains available as `Hardware simulator (legacy preview)`.
- Legacy farmer Home/Species/History flows remain unchanged.
- `docs/instructions/PROJECT_STRUCTURE.md` updated with the new locations.

### 1.7 Tests and verification

Added widget tests under `test/hardware/` covering:
- All seven brooder lifecycle states.
- Explicit physical-transfer confirmation and cancellation.
- `STARTING` / `STOPPING` pending states.
- Start, stop, target edit and manual command failures.
- `ON`/`OFF`/`UNKNOWN`/`STALE`/`FAULT` actuator rendering.
- Unknown, stale and fault telemetry.
- Requested vs observed state and non-verification meaning of acknowledgement.
- Capability gating for exhaust fan, brooder fan, brooder humidifier and target editing.
- Manual override unsupported, explicit enable, return to automatic, sensor-fault and safety-interlock blocking, disconnected state and failure handling.
- Loading, disconnected, stale and connection-fault states.
- Narrow 320 px / 2× text-scale layout and confirmation dialog usability.
- Account → Hardware diagnostics navigation.

Recorded results (clean PR branch from `origin/main` plus these changes):
- `flutter analyze --no-pub lib test` — no issues found.
- `flutter test --no-pub test/hardware test/incubator_only_ui_test.dart` — 62/62 passed.
- `flutter test --no-pub` — 1027/1027 passed.
- `flutter build web -t lib/chamber_console_preview.dart` — web preview build succeeded before the clean-branch verification.
- The existing brooder-free farmer-screen audit in `test/incubator_only_ui_test.dart` was scoped to exclude the new hardware-diagnostics directory; legacy/farmer tests still pass.

## 2. Safety and scope boundaries respected

- No firmware files modified.
- No database schemas, migrations, RPCs or Supabase functions modified.
- No hardware pin, brooder fan installation or hardware capability invented.
- No production actuator/lifecycle/target command adapter bound.
- Console currently runs on explicitly labelled preview/sample data and an in-memory port.
- No claim of physical verification, hardware connection or hosted deployment.

## 3. Pending work and next steps

### 3.1 UI/UX alignment with the existing app/APK

**Improvement needed:** The new console UI/UX still needs to be refined and aligned with the existing APK/app UI/UX.

The current console reuses the existing SmartHatch colour tokens and general card style, but it should receive a dedicated UI/UX alignment pass before being treated as the final production interface:
- Align spacing, typography, card treatment, headers, icon style and controls with the current APK/app screens.
- Review visual hierarchy and density so the console feels like part of the existing SmartHatch app rather than a separate diagnostics screen.
- Ensure the final polished design still keeps the two independent chambers, honest status states and non-crowded actuator presentation.
- Re-run responsive/large-text checks after the visual refinement.

### 3.2 Contract dependencies with firmware/hardware and protocol agents

Detailed dependency list:
`docs/coordination/2026-12-28-chamber-console-contract-dependencies.md`

Outstanding confirmations:
- Approved hardware map and actuator ids/availability:
  - Exhaust fan.
  - Brooder fan (not assumed installed).
  - Brooder humidifier.
  - Manual-override allow-list and interlock rules.
- Brooder lifecycle transition authority and day semantics.
- Brooder target configuration support and validation ownership.
- Observed vs requested telemetry fields and fault/interlock reporting.
- Approving the protocol envelope, acknowledgements, rejection/timeout behaviour and freshness/staleness rules.
- Approved read-model/backend shape if state is consumed through Supabase.

### 3.3 Integration and release work

- Implement a production `ChamberControlPort` adapter once contracts are approved.
- Implement/connect the approved snapshot or telemetry source to populate `HardwareConsoleSnapshot`.
- Connect real device/controller state without moving transport logic into widgets.
- Verify against authorized test integration and physical device conditions.
- Rebuild and distribute an APK/installable build after UI alignment and integration approval.
- Update decision/contract records only when owners approve the matching contract revisions.

## 4. Recommended immediate order

1. Complete the UI/UX alignment pass with the existing app/APK design.
2. Obtain/confirm the approved hardware map, lifecycle contract and protocol specification.
3. Bind the production controller/protocol adapter to `ChamberControlPort` and the snapshot source.
4. Re-run full UI, integration and device verification.
5. Rebuild the distributable app/APK.
