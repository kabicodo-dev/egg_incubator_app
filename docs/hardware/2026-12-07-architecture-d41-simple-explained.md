# SmartHatch — Current Architecture, Explained Simply

**Date:** 2026-12-07 · **For:** Kath, Cha, Ally · **Status:** matches decision
**D41** in `docs/instructions/DECISIONS.md`. Plain-language explainer; the
formal reference is `docs/instructions/ARCHITECTURE.md`.

---

## The one-sentence version

> **The hardware talks to the database, and the app talks to the database —
> the app and the hardware never talk to each other directly.**

---

## The map (decision D41)

```
┌────────────── INSIDE THE INCUBATOR ──────────────┐
│  Sensors (temp/humidity) + bulb, fan, humidifier  │
│                      ↕                            │
│          ARDUINO UNO — "the local brain"          │
│          (controls everything by itself)          │
│                      ↕  wired cable (UART)        │
│              ESP32 — "the messenger"              │
│              (has Wi-Fi, no control)              │
└──────────────────────┬───────────────────────────┘
                       │  Wi-Fi / internet
                       ▼
          ╔══════════ SUPABASE DATABASE ═══════════╗
          ║  the one central notebook for everyone  ║
          ╚════════════════╦══════════════════════╝
                           │  internet
                           ▼
                 PHONE APP (the APK)
                 "a window to look through"
```

## Who does what

| Piece | Its job | It never… |
|---|---|---|
| **Arduino Uno** | The brain: reads sensors, switches bulb/fan/humidifier, keeps the incubator alive **even if Wi-Fi dies**. Safety stays here. | Talks to your phone |
| **ESP32** | The messenger: grabs readings from the Uno over a wire and sends them to the database. Also gives the Uno the correct time. | Controls anything |
| **Database** | The central notebook: readings, batches, accounts, History. Two copies exist — **production** (egg incubator, real use) and **test** (experiments). | Knows what is physically happening by itself |
| **App** | A window: shows what is in the notebook (login, History, readings, warnings). | Touches the hardware |
| **Edge Function (sensor-ingest)** | The guarded door: only signed uploads from a registered device get written as readings. | Talks to the app or hardware directly |

## The four flows, with today's status

| Flow | Meaning | Status today |
|---|---|---|
| Hardware → database | ESP32 uploads readings | ❌ Not yet — waiting on Ally's corrected firmware, Cha's deployed upload function, device keys, Kath's approval |
| Database → app | App displays stored data | ✅ Working — login + History tested 2026-12-07 |
| App → database | App saves batches, results, accounts | ✅ Working |
| Database → hardware | Remote commands | 🚫 **Does not exist — by design (D41).** The supplied firmware has no remote Start. Control and safety stay inside the Uno. |

## Start button status

The app **has** an "Start Incubation" button, but it is deliberately
switched off in code (`onPressed: null`) until a safe, authorized chain of
four links exists:

1. **Hardware (Ally):** firmware that listens for commands and answers back
   honestly ("received" *and* "actually running"), plus the independent
   over-temp safety device.
2. **Database (Cha):** a command notebook (each press = one row:
   pending → sent → confirmed) and per-device keys.
3. **App:** the button wired to that chain with honest states
   ("sending… / waiting for incubator… / confirmed running / no answer").
4. **Kath's approvals** after the safety checks.

The completed October batch proves the **record-keeping** side works; it
does not build the control side — that batch ran on Ally's standalone
programming with the app never connected.

## Why the three pictures sent on 2026-12-07 are not all correct

| Picture | What it describes | Verdict |
|---|---|---|
| "What works right now": App ↔ USB ↔ Arduino | The **Windows desktop debugging tool**. The USB-serial code is desktop-only (`arduino_serial_stub.dart`: "only supported on the Windows desktop build"). The phone app has no USB link to the Uno. | ❌ Not the architecture — a developer test bench |
| "Data flows": `start_incubation()` RPC, app sends heater ON via USB | The RPC **does not exist in this repository** (searched all branches), the app sends no heater commands, and the Start button is disabled. | ❌ Describes something that does not exist |
| "Mental model": App ↔ database, ESP32 ↔ database, never directly | **Correct shape — this is D41.** Two wrong details: "target settings down" (database → hardware) is not built, and "run the SEC-06 migration in SQL Editor" must not be done: TEST already has the tables, and applying to production is paused pending Kath's explicit approval. | ✅ Right shape, wrong details |

## SEC-06 sensor tables — current truth

- The three SEC-06 tables (`incubation_sensor_readings`, `trusted_devices`,
  `ingest_nonces`) **exist on the test database only** (applied by Cha
  2026-12-06; ratified by Kath 2026-12-07 with an ask-first rule going
  forward). Evidence: `docs/hardware/2026-12-07-sec06-test-verification.md`.
- **Production has none of them.** The app reads production, so readings
  features stay out of the current APK until the tables exist where the app
  reads — which needs Kath's separate approval (production apply is paused,
  D33–D40).
- **Nothing needs to be run in any SQL editor right now.**

## What is still needed to make hardware + database + app fully work

**From Ally:** corrected Uno + ESP32 files with build logs and version
match · proof that real readings reach the database · a command listener
(Start/Stop/Status + honest confirmation) · warning signals (over-temp,
sensor dead, power lost) · independent over-temp protection and power
review · the real warning thresholds.

**From Cha:** push her branch and the three missing evidence files to the
shared repository · fix the test's line-5 comment (agreed) · command
notebook table for Start · per-device keys · readings tables on production
**only after approval** · Edge Function deploy to TEST **only after
approval** · agreement on tie-handling and clock rules · a Deno test
environment.

**From Kath:** approvals for stage 2 (Cha's slice) and stage 3 (hardware
after Ally's files + safety checks). *(Done 2026-12-07: History row 5
corrected to 6 eggs / 4 hatched and the 31-October test row id 4 removed via
owner-run dashboard SQL, read-back verified.)*
