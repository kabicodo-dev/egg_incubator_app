# Uno sensor fail-safe correction — 2026-12-27

## Authorization and boundaries

Kath explicitly requested the stable/advanced Uno corrections described in the
preceding chat, compilation, software tests, a PR and merge after checks pass.
Kath and Cha are the current coding contacts. This task does not connect a board,
open a serial port, flash, reset, rewire, energize loads or access either database.
Physical safety prerequisites remain outstanding. The team will separately decide
the image and permitted hardware intervention; source names do not identify the
image currently on a board.

Base: `origin/main` at `213a38a` (merged PR #89).

## Source changes

### Stable Uno

`docs/firmware/arduino-v20-stable/src/main.cpp`:

- Sensor failure now commands heater OFF, clears `incubatorBulbIsON`, clears
  invalid readings and reports the OFF state rather than ON.
- Heater/humidifiers stay OFF until a first valid sensor sample. Startup is
  explicitly unvalidated, not a valid reading or proof of physical sensor failure.
- Inactive relay levels are loaded before OUTPUT mode and before peripheral
  delays, reducing the software-origin active-low initialization glitch.
  Reset-time floating inputs and external electrical behavior are not solved by
  source alone.
- Humidifier state tracks shutdown; normal timed humidification resumes only
  after a valid sample using the existing recovery path.
- Existing fan timing, servo attach/home behavior, relay pins/polarity and numeric
  control thresholds are unchanged. Those behaviors are not safety-certified.

### Advanced Uno

`docs/firmware/arduino-smarthatch/src/main.cpp`:

- `FAULT_KEEP_BULB_HUMIDIFIER_ON = false`.
- `FORCE_HUMIDIFIER_FAN_ON = false`.
- The existing sensor-fault shutdown path is therefore no longer bypassed by
  those forced-on defaults.
- The existing **three-consecutive-failure** policy is preserved: during the first
  two failed attempts, previous values/output states can remain; on the third,
  fault handling shuts down the controlled loads and invalidates measurements.
  This is not immediate shutdown on every missed frame. The policy still needs
  hardware-safety review, not an invented new timing approval.

Both variants reject non-finite sensor readings (NaN/infinity). No new numeric
profile targets, plausibility bounds, UART messages, EEPROM formats, species
durations or turning schedules are selected by this fix.

## Software verification

Commands/results are recorded below as they complete. Pending is not PASS.

- Actual-sketch host regression harness: pending.
- Stable Uno AVR compile: pending.
- Advanced Uno AVR compile: pending.
- GitHub full CI on the final PR head: pending.
- Hardware, physical relay output, power/reset behavior, sensor calibration,
  independent cutoff, Android integration and hosted TEST: **NOT RUN**.

The host harness includes each production sketch with fake Arduino/DHT/relay/
LCD/serial/EEPROM dependencies. It is not a replacement implementation of the
control policy. It tests source-level behavior without accessing any real port.
AVR compilation separately checks the real Arduino dependency/toolchain build.

## What Cha's AI may and may not do while connected

Editing a source file does not update the executing firmware. Uploading a sketch
normally resets the controller; opening USB serial can also reset an Uno.
A connected cable is not blanket consent for agent commands.

Keep automatic upload/monitor tasks disabled. Before any physical intervention,
agree the exact board, selected source/build hash, allowed operation, supervision
and safe load/power arrangement. Have a competent person review the independent
overtemperature cutoff and electrical protection. Do not rely solely on the DHT22,
software relay state or an AI's successful compilation as the protective layer.
No powered procedure or safety clearance is granted by this record.
