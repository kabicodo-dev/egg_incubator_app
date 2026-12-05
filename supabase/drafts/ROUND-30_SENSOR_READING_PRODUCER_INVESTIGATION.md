# ROUND-30 — SmartHatch Sensor-Reading Producer Investigation
## Determining whether any existing component writes to `public.sensor_readings`

Date: 2026-11-26 · Round: 30 · Type: local repository investigation (read-only, documentation-only)
Target table: `public.sensor_readings` (MAIN `egg incubator`, `suopuhgtwyqkpupzvdng`)
Purpose: resolve or narrow **U1** from Round-29
Status: **INVESTIGATION COMPLETE — NO CONFIRMED OPERATIONAL WRITER FOUND IN THE REPOSITORY**

---

## 1. Executive Summary

**No component in this repository was found to insert into `public.sensor_readings`.** The only verified access to that table from application code is a **read**: `SupabaseService.getLatestReading()` (`lib/services/supabase_service.dart:287–296`). Every `sensor_readings` write found in the checkout is either:

- a **disabled SQL draft** (`supabase/drafts/db-v1-machine-centric/*`) that is explicitly not applied, or
- a **TEST-only synthetic probe** (`docs/integration/cha-execution/run-approved-security-test.cjs`, `probe.sql`) that runs inside a transaction with an unconditional `ROLLBACK` and uses negative fixture IDs.

The Arduino sketches **produce** temperature/humidity readings locally and emit them over USB serial, but they have **no networking stack** — no Wi-Fi, no HTTP, no Supabase client. The Flutter app receives telemetry over serial into `ArduinoController._onTelemetry` (`lib/controllers/arduino_controller.dart:265–275`) and **keeps it in memory**; it never forwards it to Supabase.

The local bridge (`supabase/functions/_shared/bridge-sync-core.mjs`, `bridge-sync-supabase.mjs`, `supabase/functions/bridge-sync/index.ts`, `supabase/dev/serve-bridge-sync.mjs`) is a **candidate** cloud path. It can validate `submit_reading` telemetry, but:

- its default source adapter is **hard-disabled** (`unavailableSourceAdapter`, `bridge-sync-core.mjs:181–183`);
- its persistence target is a set of **draft RPCs** (`bridge_sync_ingest_v1`, etc.) that are **not deployed** (`DB-IMP-01_bridge_sync_rpcs_draft.sql:1–13`);
- those draft RPCs **do not reference `sensor_readings`** at all;
- the HTTP adapter **refuses the MAIN project** (`bridge-sync-supabase.mjs:21`) and requires a **non-anonymous verified user** (`:50`).

**Implication for Round-29 U1 / C-4:** revoking `INSERT` on `sensor_readings` from `anon` and `authenticated` would **not break any writer present in this repository**. It remains **conditionally safe** only because a producer outside the repository (manual SQL, an uncommitted script, a future ESP32 bridge) cannot be ruled out from local evidence alone. U1 is therefore **resolved for the codebase, not proven for the live project**.

**No hosted project was accessed. No SQL was executed. No file was modified.**

---

## 2. Scope and Authorization Boundaries

**Authorized and performed (read-only, local only):**

| Activity | Status |
|---|---|
| Read `supabase/drafts/ROUND-28_MAIN_AUTH_RLS_READ_ONLY_INSPECTION.md` | Done |
| Read `supabase/drafts/ROUND-29_LEAST_PRIVILEGE_SECURITY_DESIGN.md` | Done |
| Repository-wide searches for sensor-reading operations | Done |
| Open and read candidate source files | Done |
| Read local schema/migration/policy SQL | Done |
| Read local documentation (data-flow contract, hardware summary, backend guide) | Done |
| Write this one Markdown report | Done |

**Not authorized and not performed:** connecting to MAIN or TEST; running SQL or migrations; PostgREST requests; inspecting `.env`/`.temp`/credentials/keys/tokens; starting Docker/PostgreSQL/Supabase; connecting to or flashing Arduino hardware; changing Flutter/backend/firmware/config; installing packages; integration testing; changing permissions; Git commit/push/merge/deploy.

**Backend instruction compliance:** `supabase/AGENTS.md` points to `docs/instructions/BACKEND.md`, which was read. It independently states the same guardrails used here — no service-role credential in Flutter or firmware (`:104`), missing RPC/registry fails closed (`:95–97`), and migration/draft presence does not prove deployment (`:62–63`). No instruction in those docs expanded this round's authorization.

---

## 3. Reference Findings from Rounds 28 and 29

| Ref | Finding | Status |
|---|---|---|
| R28-F8 | `sensor_readings` has a `PUBLIC` INSERT policy with `WITH CHECK (true)` | VERIFIED (Round-28) |
| R28-F9 | `sensor_readings` has a `PUBLIC` SELECT policy with `USING (true)` | VERIFIED (Round-28) |
| R28-F4 | `anon` and `authenticated` hold all seven table privileges, including INSERT | VERIFIED (Round-28) |
| R28-F5 | Anonymous sign-ins carry the `authenticated` role | VERIFIED (Round-28) |
| R28-F11 | The Flutter app never inserts sensor readings | VERIFIED (Round-28 source) |
| R28-F14 | The sensor-reading producer is unknown | NOT VERIFIED (Round-28) |
| R29-U1 | "Who/what inserts `sensor_readings`?" blocks the C-4 revocation | Open decision |
| R29-§9.2 | Client should be SELECT-only; INSERT reserved for a trusted producer | Proposal only |

This round does not re-query the hosted database. All Round-28 hosted facts are taken as reported evidence.

---

## 4. Repository Search Method

Searches were run across the whole repository (including `lib/`, `supabase/`, `arduino/`, `docs/`, `test/`, and root scripts), then every candidate file was opened and read. Search terms included:

- `sensor_readings`, `current_temperature`, `current_humidity`, `recorded_at`
- `.from(`, `.insert(`, `.upsert(`, `.rpc(`
- `insert into sensor_readings` (case-insensitive)
- `temperature`, `humidity`, `DHT`
- `WiFi`, `ESP8266`, `ESP32`, `Ethernet`, `HTTP`, `supabase`
- `service_role`, `SUPABASE_SERVICE`, `serviceRole`
- `toSyncPayload`, `SupabaseService`, `getLatestReading`
- `Timer`, `periodic`, `saveReading`, `persistReading`, `logReading`, `recordReading`
- `/rest/v1`, `rest/v1`, `PostgrestClient`, `createClient`

Directories checked: `lib/`, `lib/services/`, `lib/controllers/`, `supabase/`, `supabase/migrations/`, `supabase/functions/`, `supabase/functions/_shared/`, `supabase/functions/bridge-sync/`, `supabase/dev/`, `supabase/drafts/`, `arduino/`, `arduino/SmartHatch_Uno/`, `arduino/SmartHatch_Combined/`, `docs/`, `docs/integration/cha-execution/`, `test/`, `.github/`, and the repository root.

No `.github/` workflow files exist. No `scripts/`, `tools/`, or `bin/` directories exist. No Dart code calls a raw `rest/v1` endpoint.

---

## 5. Candidate Producer Inventory

| # | Candidate | Path | Role for `sensor_readings` | Classification |
|---|---|---|---|---|
| 1 | `SupabaseService.getLatestReading()` | `lib/services/supabase_service.dart:287–296` | SELECT only | **Read-only consumer** |
| 2 | `SupabaseService` other methods | `lib/services/supabase_service.dart:56–283` | No sensor access; writes settings/sessions only | **Read-only consumer** (for sensor table) |
| 3 | `ArduinoController._onTelemetry` | `lib/controllers/arduino_controller.dart:265–275` | Stores telemetry in memory; no DB call | **Hardware-only producer** (local display path) |
| 4 | `IncubatorController.toSyncPayload()` | `lib/controllers/incubator_controller.dart:575–600` | Map builder; **no caller** | **Prototype / abandoned** |
| 5 | Arduino Uno sketch | `arduino/SmartHatch_Uno/SmartHatch_Uno.ino` | Emits DHT values over serial; no network | **Hardware-only producer** |
| 6 | Arduino Combined sketch | `arduino/SmartHatch_Combined/SmartHatch_Combined.ino` | Emits JSON telemetry over serial; no network | **Hardware-only producer** |
| 7 | USB serial monitor | `arduino/arduino_usb_monitor.py` | Prints serial lines; no DB | **Prototype tool / read-only** |
| 8 | `bridge-sync-core.mjs` | `supabase/functions/_shared/bridge-sync-core.mjs` | Validates `submit_reading`; persists only via disabled port | **Implemented but not operational** |
| 9 | `bridge-sync-supabase.mjs` | `supabase/functions/_shared/bridge-sync-supabase.mjs` | HTTP adapter to draft RPCs; refuses MAIN; requires non-anonymous user | **Implemented but not operational** |
| 10 | `bridge-sync/index.ts` | `supabase/functions/bridge-sync/index.ts` | Candidate Edge entrypoint; **NOT deployed** | **Implemented but not operational** |
| 11 | `serve-bridge-sync.mjs` | `supabase/dev/serve-bridge-sync.mjs` | Loopback HTTP harness; not deployed | **Prototype tool** |
| 12 | Bridge-sync RPC draft | `supabase/drafts/DB-IMP-01_bridge_sync_rpcs_draft.sql` | Draft RPCs; no `sensor_readings` reference; **not executed** | **Prototype / abandoned** |
| 13 | Machine-centric migration draft | `supabase/drafts/db-v1-machine-centric/01_migration.sql` | *Revokes* sensor writes; **not executed** | **Prototype / abandoned** (paused package) |
| 14 | TEST security probe | `docs/integration/cha-execution/run-approved-security-test.cjs`, `.../probe.sql` | Inserts synthetic rows in a rolled-back transaction | **Test/probe artifact** |
| 15 | Test auth harness | `lib/services/test_backend_configuration.dart`, `test_account_client.dart` | TEST-only auth; no DB writes | **Prototype tool** |

**No candidate met the definition of a "Confirmed operational writer."**

---

## 6. Detailed Source-Code Evidence

### 6.1 Flutter — read-only by construction

`lib/services/supabase_service.dart:287–296`:

```dart
Future<Map<String, dynamic>?> getLatestReading() async {
  final response = await _client
      .from('sensor_readings')
      .select()
      .order('recorded_at', ascending: false)
      .limit(1)
      .maybeSingle();
  return response;
}
```

This is a `SELECT` with no write. A full-file read (`:1–323`) confirms the only `.insert(` calls are on `active_settings` (`:89`) and `incubator_sessions` (`:148`). There is no `.delete()`, `.upsert()`, or `.rpc()` anywhere in the file.

Repository-wide, the only `.from()` calls in `lib/` are in `supabase_service.dart` (13 calls). `lib/screens/admin/admin_preview_screen.dart:52` uses `_events.insert(0, ...)`, which is a **Dart `List.insert`**, not a database write.

### 6.2 Flutter — telemetry is held in memory only

`lib/controllers/arduino_controller.dart:265–275`:

```dart
void _onTelemetry(ArduinoTelemetry reading) {
  _telemetry = reading;
  _telemetryReceived = true;
  for (final entry in reading.actuators.entries) {
    if (commandStatus(entry.key) != ActuatorCommandStatus.pending) {
      _actuatorStates[entry.key] = entry.value;
    }
  }
  _notify();
}
```

No `SupabaseService` call, no HTTP call, no persistence. The only timers in this controller (`:253–263`) call `notifyListeners()` for UI freshness; they do not write to a database. `IncubatorController`'s ticker (`:295–297`) is likewise a UI clock.

### 6.3 Flutter — dead sync payload

`lib/controllers/incubator_controller.dart:575–600` defines `toSyncPayload()`, a `Map` builder. A repository-wide search for `toSyncPayload` found **only its declaration and documentary references** — **no caller**. It builds no HTTP request and writes nothing.

### 6.4 Arduino firmware — local sensing, no network

`arduino/SmartHatch_Uno/SmartHatch_Uno.ino`:
- `#include <DHT.h>` (`:1`), DHT11 sensors (`:15`, `:48–57`).
- Reads temperature/humidity and prints a `STATUS,...` line over `Serial` (`:484–507`), e.g. `INC_T=`, `INC_H=`, `BROODER_T=`, `BROODER_H=`.
- `Serial.begin(9600)` and `READY,SMARTHATCH,9600` (`:536–537`).

`arduino/SmartHatch_Combined/SmartHatch_Combined.ino`:
- DHT reads (`:243–250`), `SENSOR_READ_INTERVAL_MS = 2500` (`:57`).
- Emits JSON telemetry: `{"type":"telemetry","uptime_ms":...` (`:359–361`).

A targeted search for `WiFi|ESP8266|ESP32|Ethernet|HTTP|supabase|Client|connect(` in `arduino/` returned **no networking code** — only the `connect()`/`disconnect()` functions of the Python serial monitor. The sketches have **no network stack**.

### 6.5 USB serial monitor — display only

`arduino/arduino_usb_monitor.py:92–112` (`read_serial`) reads lines from the serial port and appends them to a Tkinter text widget. There is no database, HTTP, or Supabase import anywhere in the file.

### 6.6 Bridge — candidate, disabled, and not aimed at `sensor_readings`

`supabase/functions/_shared/bridge-sync-core.mjs`:
- `submit_reading` validation exists (`:112–123`), including `current_temperature`, `current_humidity`, `temperature_valid`, `humidity_valid`.
- Persistence is delegated to `ports.ingest(identity, {body, core, hash})` (`:260`). The handler **opens no connection** itself (`:2`).
- The default source adapter is `unavailableSourceAdapter` (`:181–183`), which always throws `CONTRACT_NOT_ENABLED`.

`supabase/functions/_shared/bridge-sync-supabase.mjs`:
- `if (base.hostname === MAIN_PROJECT + '.supabase.co') throw new Error('MAIN_PROJECT_DISABLED_FOR_LOCAL_INTEGRATION');` (`:21`) — **MAIN is refused by the adapter**.
- `authenticate` requires `user.is_anonymous !== false` to fail, i.e. it **rejects anonymous users** (`:50`).
- Writes go only to `bridge_sync_ingest_v1` (`:61`), a draft RPC.

`supabase/functions/bridge-sync/index.ts:1–2`: *"Candidate Edge entrypoint. NOT deployed. Active source adapters and PostgreSQL RPCs are not enabled/created by adding this file."*

`supabase/drafts/DB-IMP-01_bridge_sync_rpcs_draft.sql:1–13`: *"DRAFT — NOT APPROVED — DO NOT APPLY … No SQL in this file has been executed, parsed or applied."* The file **contains no reference to `sensor_readings`** — its drafts target an event ledger/receipt model, not the sensor table.

### 6.7 The only literal `INSERT INTO sensor_readings` — a rolled-back TEST probe

`docs/integration/cha-execution/run-approved-security-test.cjs:1–2`:

```js
// Explicitly approved TEST-only PostgreSQL role/RLS probe. No credentials are read/logged.
// All fixture writes use explicit negative IDs, one transaction and unconditional ROLLBACK.
```

The probe targets **`zbwntspdecngnicllwlw` (TEST)** and explicitly forbids the MAIN ref (`:8`). It inserts synthetic rows with negative IDs inside `BEGIN … ROLLBACK` (`:49`, `:73–74`, and the rollback at the end of the transaction). This is a **permission test**, not a data producer.

### 6.8 No service-role credential in app or firmware

`.env.example:6`: *"Only these two public client values belong here. Never add a service_role or …"*. `lib/config/supabase_config.dart:8` and `lib/screens/startup/missing_config_screen.dart:79` repeat the prohibition. No Flutter or Arduino file contains a service-role/secret key. (This round did not inspect `.env` or any secret value.)

---

## 7. SmartHatch Sensor Data-Flow Assessment

Proposed path from the task: **DHT22 → Arduino → serial/Bluetooth → Flutter → Supabase**.

| Transition | Evidence | Classification |
|---|---|---|
| DHT sensor → Arduino firmware | `DHT.h`, `readTemperature()`, `readHumidity()` (`SmartHatch_Combined.ino:243–250`; `SmartHatch_Uno.ino:56–57`) | **Verified in source** (note: sketches declare **DHT11**, not DHT22 — see §11) |
| Arduino → USB serial | `Serial.begin(9600)`, `Serial.println(...)` (`SmartHatch_Uno.ino:484–507, 536`; `SmartHatch_Combined.ino:359–361`) | **Verified in source** |
| Serial → Flutter | `LibSerialPortArduinoService` / `ArduinoController` parse telemetry; `_onTelemetry` (`arduino_controller.dart:265–275`) | **Verified in source (desktop)**; physical/Android operation **not verified** |
| Flutter → Supabase (sensor write) | No insert/upsert/rpc anywhere in `lib/` | **Not present in the checkout** |
| Bridge → Supabase (sensor write) | Disabled adapter, draft RPCs, MAIN refused, no `sensor_readings` target | **Not operational** |
| ESP32 → Supabase | Only a proposed next step (`SmartHatch_Hardware_Architecture_Summary.md:26, 37, 44`) | **Not present / not implemented** |
| Bluetooth (HC-05) → Supabase | Proposed direction only; no writer code | **Not verified** |

**Conclusion:** sensor readings are **produced locally and displayed/held in memory**. They are **not persisted to Supabase by any code in this repository**. The hardware summary states directly: *"The ESP32-to-Supabase and cloud-to-app paths still need implementation and testing"* and *"This is a proposed architecture, not confirmation that the integration has been implemented or tested"* (`SmartHatch_Hardware_Architecture_Summary.md:26, 44`).

The data-communication contract makes the same statement: *"no `sensor_readings` insert/upsert or settings-to-serial forwarding call found in `lib/`"* (`docs/SmartHatch_Data_Communication_Contract_DRAFT_v0.1.md:279`).

---

## 8. Authentication and Credential-Category Assessment

| Component | Credential category | Evidence | Status |
|---|---|---|---|
| Flutter app | Public anon key + **anonymous sign-in** → JWT role `authenticated` | `lib/main.dart:30–38`; Round-28 F5 | VERIFIED (source) / role VERIFIED (Round-28) |
| Flutter app — sensor access | `authenticated` SELECT | `supabase_service.dart:287–296` | VERIFIED (source) |
| Arduino firmware | **No credential, no network** | No `WiFi`/`HTTP`/client code in `arduino/` | VERIFIED (source) |
| USB monitor | None | `arduino_usb_monitor.py` | VERIFIED (source) |
| Bridge Edge/adapter | Publishable/anon key + **verified non-anonymous user**; **MAIN refused** | `bridge-sync-supabase.mjs:21, 50` | VERIFIED (source) |
| Bridge persistence | Draft RPCs, not deployed | `DB-IMP-01_bridge_sync_rpcs_draft.sql:1–13` | VERIFIED (source) |
| Any `service_role` writer | **None found** | Repo-wide search; `.env.example:6` | VERIFIED (no match in source) |

**Critical nuance:** the app's anonymous identity is `authenticated`, not `anon` (Round-28). If a future producer were to reuse the app's anonymous identity, revoking `anon` INSERT alone would not stop it — but **no such producer exists in this checkout**.

---

## 9. Sensor INSERT Permission Risk Assessment

Direct answers:

1. **Does the Flutter application insert sensor readings?** **No.** `getLatestReading()` is SELECT-only (`supabase_service.dart:287–296`); no other `.from('sensor_readings')` exists.
2. **Does any local backend component insert them?** **No operational one.** The bridge validates readings but cannot persist (disabled adapter, undeployed draft RPCs) and refuses MAIN.
3. **Is there a confirmed trusted producer?** **No.** No writer exists in the repository, and no credential category for one is defined.
4. **Could revoking INSERT from `anon`/`authenticated` break an existing process?** **Not any process in this repository.** An external/undocumented process cannot be excluded from local evidence alone.
5. **Can current evidence safely support SELECT-only client access?** **Yes for the codebase.** The app only reads; no client write path exists.
6. **What additional evidence is needed before reserving INSERT for a trusted producer?**
   - Identify the actual writer (service, script, firmware bridge, manual process).
   - Confirm its credential category and that it does not depend on `anon`/`authenticated`.
   - Define provenance fields (`recorded_at`, validity, source) — the current table has no source/validity columns.
   - Rehearse the revocation in TEST and confirm row growth stops/changes as expected.

**What is safe to conclude now:** the repository contains **no client or local writer**, so client-side INSERT is **excess privilege** relative to verified application behavior.

**What remains conditional:** whether an external process writes to MAIN today. Revoking INSERT is therefore **safe by source evidence but requires a pre-change observation** (e.g., checking recent `sensor_readings` growth/timestamps) before applying to MAIN.

**What must not be done:** keep broad anonymous INSERT merely because the producer is unknown. The correct posture is to **remove the unneeded privilege** and require the producer (if one exists) to be identified and granted narrowly.

---

## 10. Resolution of Decision U1

**U1 — "Who/what inserts `sensor_readings`?"**

**Status: PARTIALLY RESOLVED.**

- **Resolved:** within this repository, **no component writes** to `sensor_readings`. All writes found are disabled drafts or a rolled-back TEST probe.
- **Unresolved:** whether an **external, non-repository process** (manual SQL Editor use, an uncommitted script, a future ESP32 bridge) writes to the live MAIN table. Local inspection cannot prove a negative about the hosted project.

**Consequence for Round-29 C-4 (revoke sensor INSERT):**

- C-4 is **compatible with all verified application code**.
- C-4 should be preceded by a **read-only observation** of MAIN `sensor_readings` (row count / `max(recorded_at)` sampled twice over a known interval) under separate authorization, to detect an undocumented producer.
- If that observation shows no growth, revoking INSERT is the correct least-privilege action. If it shows growth, the writer must be identified first.
- The revocation does **not** address fabricated *historical* rows or the missing provenance columns; it only closes future client inserts.

---

## 11. Remaining Evidence Gaps

| # | Gap | Why it matters |
|---|---|---|
| G1 | Live MAIN `sensor_readings` growth not observed | Cannot prove no external writer; needs read-only monitoring |
| G2 | No `session_id` / source / validity columns on `sensor_readings` | Provenance and batch attribution cannot be established |
| G3 | Firmware declares **DHT11**, while the task text says DHT22 | Sensor model mismatch should be confirmed with Ally |
| G4 | Physical serial/Bluetooth path not verified | Desktop code exists; Android/native serial operation unproven |
| G5 | No deployed ESP32/bridge path | Cloud ingestion is proposed, not implemented |
| G6 | No service-role producer exists in source | Any future trusted producer must be designed and credentialed |
| G7 | Whether the running batch's controller is uploading anything | Backend guide says the app is disconnected; cannot confirm from local source |

These gaps are **evidence gaps**, not contradictions of the finding that no repository writer exists.

---

## 12. Recommended Next Steps

All of the following require **separate authorization**; none was performed.

1. **Adopt the finding:** treat `sensor_readings` as **client read-only** in the security design.
2. **Pre-change observation (read-only):** sample MAIN `sensor_readings` count and `max(recorded_at)` twice over a defined interval to detect an undocumented writer.
3. **If no growth:** apply Round-29 C-4 (revoke INSERT from `anon`/`authenticated`, grant SELECT only) in **TEST first**, then MAIN under the approved change process.
4. **If growth:** identify and document the writer before any revocation; do not guess.
5. **Record U1 as partially resolved** in the decision register, with the external-writer caveat.
6. **Do not** invent an ESP32/bridge producer or grant it INSERT; that requires a separate architecture and credential decision.
7. **Do not** treat this report as authorization to change policies or grants.

---

## 13. Final Operation-Boundary Confirmation

**Explicit confirmation:** no hosted project was accessed; no SQL or migration was executed; no database, application, configuration, firmware, or hardware change was made.

- MAIN/TEST connection: **NONE**
- SQL execution: **NONE**
- Migration/package execution: **NONE**
- DDL/DML/policy/grant/role/auth change: **NONE**
- PostgREST request: **NONE**
- Credential/`.env`/`.temp`/secret inspection: **NONE**
- Docker/PostgreSQL/Supabase startup: **NONE**
- Arduino connection/flashing/hardware operation: **NONE**
- Flutter/backend/firmware/config change: **NONE**
- Integration tests/backup/restore: **NONE**
- Git commit/push/merge/deploy: **NONE**
- Files written: **only this report**

**STOP** — investigation and documentation only. Awaiting explicit review and separate authorization before any hosted inspection, permission change, or further work.
