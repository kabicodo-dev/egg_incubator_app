# `bulb_fa_humifier.ino` — source review and questions for Ally

Recorded: 2026-11-09. Received from Kath in conversation, who attributes the file
to Ally and states her understanding that **this image was already flashed** onto
the controller. That is an attributed report, not a matched controller identity,
upload record or physical test.

No controller, app, database or equipment operation was performed to prepare this
record. This is a static source read only.

## Received artifact

| Field | Value |
| --- | --- |
| Original filename | `bulb_fa_humifier.ino` |
| Preserved copy | [`received/bulb_fa_humifier.ino`](received/bulb_fa_humifier.ino) |
| Size | 2917 bytes |
| Lines | 100 |
| SHA-256 | `62EDAED3BCB0ABCAB78CE61C9224435E4A82871FE2884C694EF0B56B5256AD0B` |
| Stated purpose (file header) | "SMARTHATCH - COMBINED RELAY TEST" |

The copy was checked against the supplied file in Downloads when recorded. What was
reviewed is this byte sequence; any later edit is a different artifact.

## Evidence boundary

- **Observed:** the source text above. Line numbers below refer to the preserved copy.
- **Not established:** that this is the image on the occupied incubator; the physical
  wiring of the running build; relay polarity; sensor presence; any thermal cutoff;
  whether the appliance was ever bench-tested.
- A source read cannot rule out a connection-triggered reset. It is also not a
  hardware PASS and not a safety clearance.
- Project rules still apply: do not connect, reset, reflash, power-cycle, rewire or
  send commands to the occupied controller to answer these questions.

## What the sketch does

Declared pins (lines 11–13), all active-LOW (line 16):

| Pin | Declared function | Observed behaviour |
| --- | --- | --- |
| D12 | Incubator fan | ON 60 s per loop, otherwise OFF |
| D6 | Incubator humidifier | ON ~31 min, OFF 5 min per loop |
| D10 | "Brooder bulb" | Switched ON once in `setup()`, never switched OFF |

`setup()` (lines 30–58): all relays OFF, 1 s wait, humidifier ON, D10 ON.

`loop()` (lines 60–100) is one sequential cycle, so the delays add up:

| Step | Line | Duration |
| --- | --- | --- |
| Fan ON | 65–69 | 60 s |
| Fan OFF | 74–78 | 600 s |
| Humidifier OFF | 83–86 | 300 s |
| Humidifier ON | 91–94 | 1200 s |
| D10 ON (already on) | 99 | 0 s |

Steady state per iteration: **2160 s = 36 min**.

Derived duty cycles, which differ from the comments in the file:

- **Fan: ON 60 s / OFF 2100 s → ~2.8 % duty.** The header says "Timed ON/OFF"
  without stating this; 35 minutes without circulation in a forced-air incubator
  allows heat stratification.
- **Humidifier: ON 1860 s / OFF 300 s → ~86 % duty.** The banner (line 55) says
  "ON 20 min / OFF 1 min"; the constants (lines 19–20) say 20 min / 5 min; the
  actual on-time includes the 11 minutes of fan steps that run before its OFF
  command.

## Findings

Severity is "risk if this image is the running image", not a confirmed fault of the
live appliance.

| ID | Severity | Finding |
| --- | --- | --- |
| F1 | **Blocking** | The sketch reads **no sensors**. It never calls any DHT read, so it cannot regulate temperature or humidity. Both outputs are open-loop timers. |
| F2 | **Blocking (wiring-dependent)** | **D10 is held ON for the whole run with no software cutoff.** In the project wiring (`arduino/SmartHatch_Uno`, `arduino/SmartHatch_Combined`, `lib/services/arduino_protocol.dart`) **D10 is the incubator heater** and D11 is the brooder bulb. If this image is running on that wiring, the incubator heater never de-energises and the only limit is whatever independent thermal protection exists, if any. This must be resolved with Ally before any further operation. |
| F3 | High | Fan runs ~2.8 % of the time (F-table above), so the forced-air assumption does not hold. |
| F4 | High | Humidifier runs ~86 % of the time with no humidity feedback, so the chamber can be over-humidified without any automatic stop. |
| F5 | High | `loop()` spends ~31 of every 36 minutes inside `delay()`. The Uno does not service serial during that time and its RX buffer is 64 bytes, so it cannot receive commands or emit telemetry. The app's ACK timeout is 3 s (`lib/services/arduino_serial_service.dart`) and its heartbeat timeout is 6 s (`docs/hardware/hardware_readiness.md`), so it would stay "not ready" indefinitely. |
| F6 | Blocking (for app use) | There is **no protocol**. Output is human log text (`"Incubator Fan: ON"`). `parseArduinoLine()` would classify every line as `ArduinoMalformedMessage`; no `telemetry` frame would ever arrive. |
| F7 | Blocking for incubation | No egg turning, no day counter, no species profile, no lockdown, no EEPROM persistence, no over-temperature cutoff, no sensor-failure behaviour, no buzzer. |
| F8 | Low | Comment/code inconsistencies (F4) and the header calling a 3-relay test "combined". Arduino also requires `bulb_fa_humifier/bulb_fa_humifier.ino`; opening it directly from Downloads will prompt the IDE to create that folder. |

## Why this cannot be added to the app or website

The app already defines a wire contract in `lib/services/arduino_protocol.dart`
(newline-delimited JSON at 9600 baud). The repository contains three unrelated
encodings, and the attached file is a fourth, empty one:

| Source | Telemetry | Command | Acknowledgement |
| --- | --- | --- | --- |
| `lib/services/arduino_protocol.dart` (what the app parses) | `{"type":"telemetry","incubator":{"temperature":…},"actuators":{"incubatorBulb":…},"turning":{…}}` | `{"type":"command","id":…,"actuator":…,"state":…}` | `{"type":"ack","id":…,"success":…}` |
| `arduino/SmartHatch_Uno` | `STATUS,EGG=…,INC_T=…` (plain text) | `PING`, `EGG:CHICKEN`, `INCUBATION_DAY:8`, `BROODER_START` | `PONG,SMARTHATCH`, `ACK,CHICKEN` |
| `arduino/SmartHatch_Combined` | JSON, but `incubator.temperature_c`, `valid`, `bulb_on` | `{"id":101,"cmd":"STATUS"}` | `{"type":"ack","id":101,"cmd":"STATUS","status":"accepted"}` |
| `bulb_fa_humifier.ino` | none | none | none |

Additional gaps relevant to "whatever is tapped in the app runs on the hardware":

- **There is no Start command in the app contract.** `ArduinoController` exposes only
  `setActuator()` and `sendLcdUpdate()`. Tapping Start currently writes a Supabase
  row; it does not send anything to a controller.
- No screen sends `PING` or `EGG:…`, so the text firmware is not driven by the app
  either.
- `lib/services/classic_spp_byte_transport.dart` is documented as a future seam with
  no production caller. There is no implemented Android HC-05 bridge in this checkout.
- A website cannot reach an HC-05 Classic SPP device: Web Bluetooth does not support
  Classic SPP, and Web Serial is desktop Chromium only. The selected route in
  `docs/instructions/ARCHITECTURE.md` is Uno → HC-05 → Android Flutter → Supabase.

## Questions for Ally

Grouped so she can answer by number. Q1–Q3 are time-sensitive; Q4–Q8 are the
integration contract.

1. **Identity.** Is `bulb_fa_humifier.ino` the image on the occupied incubator, or a
   bench test? If it is a test, which sketch/HEX and upload date is running?
2. **D10.** In the real build, what load is physically wired to D10 and D11? Was this
   test written for different wiring than `SmartHatch_Uno` / `SmartHatch_Combined`?
3. **Independent protection.** Does the running build have any hardware thermostat,
   thermal fuse or independent over-temperature cutoff? We need to know whether F2 is
   mitigated by something outside the sketch.
4. **Selected firmware.** Which file is intended to be production: `SmartHatch_Uno`
   (text), `SmartHatch_Combined` (JSON v6), or a new image written against
   `lib/services/arduino_protocol.dart`?
5. **Protocol evidence.** Can you supply one captured read-only sample of the bytes the
   running board emits (file, not a live connection from this side), plus the firmware
   version if known?
6. **Serial framing.** At 9600 baud, do the telemetry frames include the fields the app
   needs: `incubator.temperature`, `incubator.humidity`, `brooder.temperature`,
   `brooder.humidity`, `actuators.<name>`, `turning.*`?
7. **Commands.** Does the intended image accept `{"type":"command","id":…,"actuator":…,"state":…}`
   and answer `{"type":"ack","id":…,"success":…}`? If not, which side should adapt?
8. **Lifecycle.** Which command starts a batch, which reports the day/stage, and which
   one stops? None of these exist in the app contract today.

## Recommended handling

- Treat this file as **bench evidence**, not as the production firmware, and keep it
  labelled that way. It is preserved here unmodified.
- Do **not** flash it onto, or connect to, the occupied controller. Whether the current
  batch should continue unchanged is Ally's call; if there is any sign of overheating,
  that needs her and qualified guidance, not an app-side workaround.
- Keep app/web work on a separate track: do not write a parser for plain-text logs and
  do not add a fourth wire format.
- Once Q1–Q3 are answered, decide one contract and adapt one side deliberately. Do not
  auto-detect between text and JSON.
- Any physical verification (lamps instead of eggs, temperature/humidity cutoff,
  sensor-failure behaviour, turning, lockdown) needs separately authorised scope from
  Ally.

## Explicitly not claimed

This review does not select or approve a firmware, adopt a wire contract, certify the
appliance as safe, establish that the attached image is running, or produce a physical
test result. It changes no decision in `docs/instructions/DECISIONS.md`. The live batch
must still not be connected, reset, reflashed or commanded for development purposes.

The forwardable summary for Ally is in [`MESSAGE_FOR_ALLY.md`](MESSAGE_FOR_ALLY.md).
