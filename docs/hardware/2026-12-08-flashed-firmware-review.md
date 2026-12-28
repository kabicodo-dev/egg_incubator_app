# Flashed-firmware review — 8 December 2026

Read-only source review of the two files Ally says are flashed. Not a compile,
flashing, wiring or physical test. No credentials copied into this repository.

## Files and identity

| File supplied | SHA-256 | Matches earlier baseline? |
| --- | --- | --- |
| `Downloads/arduino (1).ino` (659 lines) | `3f9540860cbad7a0fcba78fd785d7d62d1af64e8337b5fbc535651d51b0f8eba` | **Yes** — byte-identical to `Downloads/arduino.ino` reviewed 2026-12-03 |
| `Downloads/esp32.ino` (289 lines) | `c86cbc61aeb16282e788393e1346cc94eaf68b8fadedf8343ae9327b03834afd` | **No** — differs from `Downloads/esp32-fixed.ino` (`c361f409…`) |

The ESP32 file is the **older, pre-hardening variant**: compared with
`esp32-fixed.ino` it removes the retry queue, the 10-second status heartbeat,
the diagnostic counters, the tolerant number parser and the multi-line drain
(245 lines changed: 48 insertions, 197 deletions). If the "fixed" version was
ever flashed, this file is not it.

## What the code does (observed)

- **Uno:** DHT22 every 4 s; bulb ON at ≤37.0 °C, OFF at ≥39.0 °C; humidifier
  20 min ON / 5 min OFF (starts ON at boot); fan relay pulsed ON then
  immediately OFF every 10 min; buzzer beeps on sensor fault; servo attached
  and parked at 90° — **never moved**; sends `{"t1","h1"}` to ESP32 every 30 s;
  receives `RTC,…` lines from ESP32.
- **ESP32:** DS1307 on I2C; sends time to Uno every 5 s; parses
  `{"t1","h1"}` and POSTs `{"current_temperature","current_humidity"}` to the
  legacy `public.sensor_readings` table with the production anon key;
  `setInsecure()` (no certificate check); single attempt, reading dropped if
  Wi-Fi is down.

## Findings

| Severity | Evidence | Finding |
| --- | --- | --- |
| Critical | Uno 358–374 | DHT failure forces the **bulb ON indefinitely** (`relayON(BULB)`), contradicting the file header and boot text that say bulb OFF. A failed sensor becomes a heating fault. No independent over-temperature cutoff exists in this design. |
| High | Uno 90–91 vs 25–29 | Actual thresholds are 37.0/39.0 °C; comments claim 35.5/37.8. Hardcoded, not the approved species preset (Chicken 37.5). |
| High | Uno 517–539 | Fan is switched ON and OFF in the same call — no sustained circulation; repeat timer only. |
| High | Uno 450–509, 589–594 | Humidifier runs on a fixed 20/5-minute cycle regardless of measured humidity and starts before a valid reading. |
| High | Uno 581–582 | Servo attaches at boot but no turning schedule, no completed-turn evidence, no lockdown logic — automatic egg turning is absent. |
| High | Uno loop (628–659) | Heater and humidifier activate automatically at power-on. No Start command, no batch/session awareness. |
| High | ESP32 24–29 | Real Wi-Fi password and production anon key hardcoded. Never share or commit this file as-is; move to a non-committed secrets file and rotate the Wi-Fi password if it has been shared. |
| High | ESP32 90–111 | `setInsecure()` disables certificate validation; POSTs carry only the anon key — no device identity or signing. |
| High | ESP32 52, 114–137 | Writes the legacy global table with only temperature/humidity. The app reads batch-scoped `incubation_sensor_readings`; these rows can never appear per batch. |
| High | ESP32 278–288 | No batch id, sample id, measured_at, clock_status or firmware version; one attempt per reading, dropped on Wi-Fi loss. |
| Medium | ESP32 (whole) | No command channel from backend/app (no polling, no listener) — app cannot start, stop or confirm the hardware. |
| Medium | Uno 346–355 | Interrupts masked during DHT read; side effects on SoftwareSerial/Servo timing depend on pinned library versions. |

## Consequence for APK v2

- The hardware can run as an independent incubator (heat/humidity cycling,
  buzzer) but **cannot feed the app's monitoring** (wrong table, no batch
  association, no acquisition time) and **cannot be started from the app**
  (no command path, no acknowledgement).
- Monitoring requires at minimum: ESP32 re-pointed to the guarded ingestion
  path with batch/device/sample identity, measured time, clock status and
  retry; Uno must emit batch context.
- Start requires both boards to implement the agreed request/reply contract
  and to keep safe local control.

## Verification limits

Source reading only. No compile (no toolchain found), no flashing, no serial
port, no hardware, cloud or database operation. Line numbers refer to the
supplied files.

## Update — 8 December 2026: Ally's "fixed" files

| File supplied | SHA-256 | Identity |
| --- | --- | --- |
| `Downloads/arduino-fixed.ino` (701 lines) | `f52a5000c18a8eede82bf6f0affa6ebef07efc529f81b9b4b02cceef7b3be36` | **New** — differs from the flashed baseline (`3f954086…`) |
| `Downloads/esp32-fixed (1).ino` (438 lines) | `c361f4091422693ac7df6fcb759469237e85810ccfcb75d9d32284d73aaacabd` | **Identical** to `esp32-fixed.ino` reviewed 3 Dec — no change |

### Fixed in the new Uno file

- **Sensor failure now switches the heater OFF** (lines 398–401) and matches
  the header/boot banner. The critical heating fault from the previous review
  is resolved in source (not yet proven on hardware).
- Humidifier is now **humidity-feedback controlled** (ON ≤ 53.5 %, OFF ≥ 55 %
  with a 1.5-point deadband) instead of the fixed 20 min / 5 min cycle, and
  starts OFF at boot.
- DHT reads retry three times with 2 s spacing; the manual interrupt masking
  was removed in favour of the library's own interrupt lock.

### Still open (unchanged or not addressed)

- Automatic egg turning: servo is still attached and parked; nothing moves it.
- Fan: still switched ON and OFF in the same call — no real circulation.
- Heating/humidity control still starts automatically at power-on; no Start
  command, batch or session awareness.
- Telemetry is still `{"t1","h1"}` only and the ESP32 still writes the legacy
  global `sensor_readings` table with the anon key — the app's batch-scoped
  readings table is not fed, so monitoring in the app cannot work yet.
- No device identity, sample id, measured_at or clock_status in uploads.
- TLS certificate verification still disabled; Wi-Fi password and key still
  embedded in the ESP32 source (do not share as-is).
- Retry remains a single overwriteable RAM slot (lost on reset; last reading
  wins).
- Thresholds remain hardcoded 37.0/39.0 °C and header comments still quote
  35.5/37.8 — stale comments, real values are 37/39.
- Simulated/target values (55 % humidity) are Ally's implementation choice, not
  adoption of an approved species profile.

### Open question for Ally

Yesterday's message presented `esp32.ino` (older variant, `c86cbc61…`) as the
flashed code; today's file is the hardened `c361f409…`. Please state which exact
files are currently on the boards and whether the new Uno file has been flashed.

