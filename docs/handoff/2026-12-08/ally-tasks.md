# Ally — task sheet

**Date:** 8 December 2026  
**Role:** firmware/hardware  
**Status:** Working checklist. No flashing, wiring, power test or hardware
operation is authorized by this sheet.  
**Read first:** `incubator_sessions.id = 5` is the first and only completed
batch. Do not use it as a live batch. The app cannot read legacy
`sensor_readings` as batch-scoped data.

---

## 1. Current gap

The attached sketches:

- post to legacy `sensor_readings`;
- use an anon key;
- use `setInsecure()`;
- do not send `device_id`, `batch_id`, `sample_id`, `measured_at` or
  `clock_status`;
- have no per-device token;
- have no Start/Stop listener or acknowledgement;
- have no automatic turning schedule.

So the current device cannot feed the new app path.

---

## Status reported by Ally (2026-12-08)

- **A1 partial:** supplied files identified and hashed; actual flashed versions
  not confirmed.
- **A8 partial (source level):** `arduino-fixed.ino` corrects heater-on-sensor-
  fault and implements humidity-feedback humidifier control; **not physically
  verified**.
- **A2–A7, A9:** not started.
- **Reported flashed pair:** Uno `arduino (1).ino` (`3f954086…`), ESP32
  `esp32.ino` (`c86cbc61…`). `arduino-fixed.ino` (`f52a5000…`) and
  `esp32-fixed` (`c361f409…`) are **not confirmed flashed**.
- **Open contract detail:** this sheet says `X-Device-Token`; merged PR #76
  proposes `X-Hardware-Key` + `X-Device-Id` (DR-1/DR-2 undecided). Do not
  implement either until the decision is recorded.
- Ally will not flash, power-test, rewire or operate boards without separate
  authorization; Start/Stop and turning stay separate until approved.

## 2. Do these

| # | Task | Done when |
|---|---|---|
| A1 | Confirm firmware branch/commit and what is actually flashed | File names, SHA-256 and flash state reported |
| A2 | Post to the new `sensor-ingest` endpoint, not legacy `sensor_readings` | New URL implemented |
| A3 | Send a per-device token and the agreed payload fields (**proposed in PR #77; not deployed or decided — see #76 DR-1/DR-2**) | Endpoint accepts one real reading |
| A4 | Enable TLS verification; remove `setInsecure()` | Verified build |
| A5 | Add durable retry/queue | No silent overwrite or loss |
| A6 | Start/Stop listener and acknowledgement | Only after contract and safety review |
| A7 | Automatic turning | Schedule, lockdown stop, completed-turn evidence |
| A8 | Fix heater-on-sensor-failure, fan and humidifier behavior | Safety review |
| A9 | Independent over-temperature protection and power review | Before any powered test |

---

## 3. Do not do

- Do not flash, power or connect hardware without separate authorization.
- Do not use batch 5 as a live batch.
- Do not create a batch.
- Do not claim a real reading until one reaches the new endpoint and the app.
- Do not put a service-role key in firmware.
- Do not keep `setInsecure()` and call the upload trusted.

---

## 4. Paste-ready message for your OpenCode
Paste this into Ally’s OpenCode session:

```text
Please confirm the current firmware status and what remains for the app to
receive real readings. Do not flash, power-test or connect hardware without
separate authorization.

Current gap:
- The attached sketches post to legacy sensor_readings with an anon key and
  setInsecure(), not the new ingest path.
- The app cannot read legacy sensor_readings as batch-scoped data.

Needed for real telemetry:
1. Post to the new sensor-ingest endpoint.
2. Send a per-device token (proposed in PR #77; the final header/credential
   scheme is still undecided per #76 DR-1/DR-2 — never the global key).
3. Send device_id, batch_id, sample_id, measured_at, clock_status, temperature
   and humidity statuses.
4. Enable TLS verification; remove setInsecure().
5. Add durable retry/queue.
6. Keep Start/Stop out until the command contract and safety review are done.

Please reply with:
- firmware branch/commit and SHA-256,
- what is actually flashed vs unflashed,
- which of the six items are implemented,
- what is blocked,
- whether the current device can send one real reading to the new endpoint.

Do not use batch 5 as a live batch, do not create a batch, and do not claim
telemetry success without a real end-to-end reading.
```

---

## 5. Definition of done

- Firmware status is clear.
- One real reading reaches the new endpoint and the app.
- Token, TLS and payload fields verified.
- Start/Stop and automatic turning remain separate until approved.
- Safety items are not skipped.
