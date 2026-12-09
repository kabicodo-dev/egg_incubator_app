# Firmware handoff for Ally — 8 December 2026

Purpose: one page Ally can work from. Source-review only; nothing here is a
compile, flash, wiring or physical-test result.

## What we verified about your files

| File | SHA-256 (first 12) | Verdict |
| --- | --- | --- |
| `arduino (1).ino` | `3f9540860cba` | Same as the earlier `arduino.ino` baseline |
| `esp32.ino` | `c86cbc61aeb1` | **Older** variant — retry/heartbeat/diagnostics removed |
| `esp32-fixed (1).ino` | `c361f4091422` | Identical to the 3 Dec hardened ESP32 |
| `arduino-fixed.ino` | `f52a5000c18a` | **New** — fixes the sensor-fault heater issue |

Certificate: the new Uno file switches the heater **OFF** on sensor failure
(previously ON forever) and drives the humidifier from humidity (55 % target,
53.5/55 deadband) instead of a fixed timer. Good fixes — please confirm which
files are actually flashed, plus board selections and build logs.

## Do now (no dependency on the cloud contract)

1. **Confirm flashed versions** for both boards and send build logs/library
   versions.
2. **Uno — Start command (proposed, pending contract review):**
   - Receive over UART2 at 9600 baud, newline-terminated:
     `START,<batch_id>`
   - Reply:
     `ACK,STARTED,<batch_id>` or `ERROR,<code>,<batch_id>`
     codes: `ALREADY_RUNNING`, `SENSOR_FAULT`, `INVALID_SESSION`, `UNKNOWN`
   - Never restart heating or reset the original start time on a repeated
     START. Reject while already running.
3. **Uno — telemetry context:** extend the 30-second line with batch and time
   context, e.g. `{"t1":36.80,"h1":55.20,"sid":5,"ts":"...Z","clk":"synced"}`
   (`ts` omitted, `clk:"unknown"` when the clock is not trusted).
4. **Uno — fan:** today it switches ON and OFF in the same call; give it a real
   run time or remove the pulse so the log is honest.
5. **ESP32 — credentials:** move Wi-Fi and Supabase values to a non-shared
   secrets file; never send or commit files containing them.
6. **Safety:** keep local control independent of the internet; do not test the
   fault path on occupied eggs. Independent over-temperature protection remains
   outstanding.

## Interface spec (merged — use this)

The device-facing contract is **merged** in
`docs/hardware/2026-12-08-ally-device-interface.md` (PR #76). Use it as the
reference. Its §9 open decisions (DR-1…DR-14) still apply, including the
credential scheme and the missing Start-result routine.

The `START,<batch_id>` frame in item 2 above is **illustrative only — not the
agreed contract**. PR #76 F4/DR-10 requires the full settings envelope with
CRC/hash and atomic apply; DR-7 records that no Start-result routine exists yet.
Do not implement the simple frame as final.

The current ESP32 posts `{"current_temperature","current_humidity"}` to the
legacy `sensor_readings` table — that is not the final path.

## After the spec (expected work, not final)

- ESP32: re-point uploads to the guarded ingestion path; include batch, device,
  sample id, measured time and clock status; keep the retry queue; pin the TLS
  certificate.
- ESP32: claim pending commands on a schedule and report Start/Stop outcomes.
- Uno: keep safe local regulation; turning schedule only after approval.

## Questions for Ally

1. Which exact files are flashed on each board right now?
2. Board selections, core/library versions, and build logs?
3. What is the real purpose of the current fan pulse in the machine?
4. Is automatic egg turning implemented in any build you have?
