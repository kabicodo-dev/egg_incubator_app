# SmartHatch — Automated Poultry Egg Incubator System

Flutter Android app + Supabase (TEST) backend + ESP32/Uno controller firmware.

This repository is the consolidated working snapshot for the SmartHatch system. It is **public for collaboration**, but the code is **proprietary** — see [License](#license). Do not reuse, redistribute, or publish outside the project without written permission.

**Last consolidated snapshot:** 2026-12-28
**Full commit history (development branches):** `https://github.com/J-Akiru5/egg_incubator_app` branch `feat/smarthatch-consolidated-20261228`

> **Integration and safety notice (2026-12-27):** imported from
> `J-Akiru5/SmartHatch` revision `46351aaad89eaccd13917c247b272334b0d1c817`.
> The dated snapshot and hosted/physical results below are upstream reports,
> not independently rerun by this merge. This effort is **smarthatch-test only**;
> the production **egg incubator** database is out of scope.
> **Do not treat either Uno variant as cleared for powered testing:**
> the source has now been corrected so stable Uno turns its heater OFF on
> invalid sensor readings, holds heater/humidifiers OFF until its first valid
> reading, and preloads inactive relay outputs before initialization delays.
> Both advanced Uno forced-on bench overrides are now disabled. Neither change
> updates an already-flashed board. Advanced Uno retains its existing policy:
> the first two failed sensor attempts retain the prior output state; the third
> consecutive failure enters shutdown. This is not immediate shutdown on every
> missed frame. Kath and Cha must review that retry policy, the power arrangement
> and independent overtemperature protection before supervised powered trials.
> See the [intake and readiness review](docs/reviews/SmartHatch_Upstream_Intake_2026-12-27.md).
> Merging source does not deploy a backend, flash a board or verify hardware.

### Firmware changes: build/test first, upload deliberately

Kath and Cha are the current coding/firmware contacts. The source fail-safe
correction changes no pins, relay polarity, species targets, turning schedule,
UART schema or cloud configuration. Non-finite DHT22 readings (NaN/infinity) are
rejected; after a fault, an in-band temperature does not restore an old heater-ON
state. Stable timed humidification resumes only after a valid reading. Its fan
timing and servo-at-boot behavior are unchanged and are not safety-validated here.

Local checks (no connected board required):

```powershell
python test/firmware/uno_failsafe/run_tests.py
python -m platformio run --project-dir docs/firmware/arduino-v20-stable --environment uno
python -m platformio run --project-dir docs/firmware/arduino-smarthatch --environment uno
```

The host test runner requires a host C++ compiler; use its `--compiler` option
when it is not on PATH. PlatformIO Core is required for Uno builds. The host
tests exercise the actual sketch sources with fake peripherals; compilation
and mocked relay states do **not** verify electrical outputs, sensor calibration,
power delivery, cooling or a physical safety cutoff.

**Connecting Cha's laptop is not permission for live firmware control.** Editing
source does not change the running board. Uploading usually resets the board;
opening a serial monitor can also reset an Uno. Keep automatic upload/monitor
tasks off. Each upload, serial connection, reset or powered test requires a
deliberately approved, supervised scope after the safety prerequisites; no agent
should flash or control loads simply because a USB cable is connected.
See [the source verification record](docs/hardware/2026-12-27-uno-failsafe-verification.md).

---

## 1. Current status at a glance

| Area | State |
| --- | --- |
| App | Flutter app based on app 22/23 + admin/owner incubation settings + UTC start-date parser fix + live cloud-card refresh. Last built APK: **SmartHatch TEST, code 24, 1.0.24-TEST** (build from `main` for code 25 with live refresh). |
| Backend (TEST) | Migrations applied, `sensor-ingest` v2 and `device-settings` Edge Functions deployed. Presets seeded; admin role seeded for the TEST admin. |
| Batch / demo | TEST session **13** — Chicken, 6 eggs, Active, owner = TEST admin. Day 1 = **2026-12-09 (UTC)**; expected hatch **2026-12-30**; lockdown day 18 = **2026-12-26**. |
| ESP32 | `docs/firmware/esp32-smarthatch-v2` flashed, provisioned to `smarthatch-test-device`, batch 13, WiFi connected, NTP synced, polls `device-settings` every 60 s. |
| Uno (stable source) | `docs/firmware/arduino-v20-stable` — v20-derived sketch + fixed LCD line `CHICKEN D1/21`. D5 disabled. The source now includes fail-safe corrections; upstream's flashed-image report refers to its predecessor, not a newly verified upload. |
| Uno (advanced source) | `docs/firmware/arduino-smarthatch` — v2 CFG/NTP/turning/EEPROM work with forced-on defaults now disabled; not newly flashed or physically verified here. |
| Telemetry | Uno USB serial (COM8 @ 9600) prints real `Temperature:` / `Humidity:` values. The ESP32↔Uno UART currently reports `lines=0`; use the **bench bridge** (`tools/bench/forward-uno-to-test.ps1`) to forward the real readings to TEST. |
| App read path | App 24 reads `latest_reading(13)`. `shared_get_workspace` is not deployed on TEST, so the legacy path with the cloud card is active. Reopen Current Incubation to refresh unless using the live-refresh build. |
| Production / MAIN | **Do not touch.** All work is TEST-only. Production project `suopuhgtwyqkpupzvdng` is protected. |

### Known hardware constraints (important)

- **DHT22** on D2 needs **10 kΩ pull-up to 5 V**, stable 5 V, common ground, short wires. No reading = no live temperature/humidity; never fabricate values.
- **Relay module** is active-LOW. Power its coils from a **separate 5 V supply** with **common ground** to the Uno. Add 10 kΩ pull-ups from each IN pin to 5 V so relays stay OFF while the Uno resets. Floating inputs cause buzzing/flicker and the fan turning on when the Uno is unpowered.
- **ESP32↔Uno UART**: ESP32 GPIO17 (TX) → Uno A0 (RX); Uno A3 (TX) → 1 kΩ/2 kΩ divider → ESP32 GPIO16 (RX); **common ground required**. Without ground the ESP32 sees zero lines.
- **Servo** draws high current; power separately if it causes resets.
- **Brooder side**: D5 humidifier disabled; D8/D9/D11 are brooder/unused relay pins — keep them off or physically disconnect. Focus is the incubator.

---

## 2. Repository map

```text
lib/                         Flutter app (screens, services, models, controllers, widgets)
test/                        Flutter tests + backend SQL/static tests
android/ ios/ web/ ...       Flutter platform folders
supabase/
  migrations/                Additive DB migrations (see §5)
  functions/
    sensor-ingest/           v2 device telemetry ingestion (deployed on TEST)
    device-settings/         Device settings read (deployed on TEST)
  scripts/preflight_test_settings.sql
  drafts/                    Historical drafts - NOT deployable
docs/
  instructions/              Project rules (GLOBAL, PROJECT_CONTEXT, DECISIONS, ARCHITECTURE,
                             FLUTTER, BACKEND, ARDUINO, DESIGN_GUIDE, PROJECT_STRUCTURE)
  firmware/
    arduino-v20-stable/      FINAL flashed Uno firmware (stable v20 + LCD CHICKEN D1/21)
    arduino-smarthatch/      Advanced Uno firmware (CFG/NTP/turning/EEPROM - not final flashed)
    esp32-smarthatch-v2/     ESP32 v2 firmware: WiFi portal/serial provisioning, NTP, ingest,
                             settings poll, UART
    esp32-smarthatch/        Legacy reference sketch (do not flash for v2 backend)
  hardware/                  Device interface / hardware reviews
tools/bench/
  forward-uno-to-test.ps1    Bench telemetry bridge (Uno COM8 -> TEST sensor-ingest)
```

The app's screens/services/controllers are in `lib/`. Use `docs/instructions/PROJECT_STRUCTURE.md` for the screen-by-screen lookup.

---

## 3. Quick start — human developers

### 3.1 Toolchain (Windows, verified on this machine)

| Tool | Version / path |
| --- | --- |
| Flutter | 3.50.2 (Dart 3.14.2) at `C:\dev\flutter-sdk\flutter` |
| Android SDK | `C:\Android\Sdk` — platform 36, build-tools 36.0.0, platform-tools, NDK 28.2.13676358, CMake 3.22.1 |
| JDK | Temurin 21 |
| Node.js | 24.x |
| Supabase CLI | 2.x (`supabase`) |
| PlatformIO | `pio` (PlatformIO Core 6.x), Python 3.12 |

Local Gradle note: on the ReFS `S:` drive, Kotlin incremental caches fail; `%USERPROFILE%\.gradle\gradle.properties` should contain:

```properties
kotlin.incremental=false
```

### 3.2 Local environment files (never commit)

Copy `.env.example` to `.env` only for local production-target work — **do not run production builds/tests against live data**. Use TEST:

| File (gitignored) | Contents |
| --- | --- |
| `.env.test` | `SUPABASE_URL=https://zbwntspdecngnicllwlw.supabase.co` and `SUPABASE_ANON_KEY=<TEST publishable/anon key>` |
| `.env.test.admin` | `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `SUPABASE_ACCESS_TOKEN` — for migrations, seeding, Edge deploy, verification only. Never in the app or firmware. |
| `%USERPROFILE%\.smarthatch\device-secret.env` | `DEVICE_ID=smarthatch-test-device`, `DEVICE_KEY=<64 hex>`, `BATCH_ID=13` — device credential. The DB stores only its SHA-256 in `trusted_devices.hardware_key_hash`. Never print/commit. |

`.gitignore` ignores `.env*`, `**/secrets.h`, `**/.pio/`, build outputs and `*.apk`. Verify before committing:

```powershell
git status --short
git check-ignore -v .env.test .env.test.admin
```

### 3.3 Flutter app

```powershell
flutter pub get
dart analyze lib test
flutter test
```

Build the TEST APK (package `com.example.egg_incubator_app.test`, label `SmartHatch TEST`):

```powershell
# Temporarily enable the TEST identity in %USERPROFILE%\.gradle\gradle.properties
Add-Content "$env:USERPROFILE\.gradle\gradle.properties" "smarthatchTestBuild=true"
$env:ANDROID_HOME='C:\Android\Sdk'
flutter build apk --debug --build-number 25 `
  --android-skip-build-dependency-validation `
  --dart-define-from-file=.env.test `
  --dart-define=SMARTHATCH_ALLOW_TEST_TARGET=true
# Remove the smarthatchTestBuild line after building
```

Notes / fallbacks:
- `ORG_GRADLE_PROJECT_smarthatchTestBuild=true` was unreliable; the global `gradle.properties` line works. Remove it after the build so production builds are not marked TEST.
- The project pins AGP 9.1.0; Flutter 3.50.2 wants ≥ 9.1.1. Either pass `--android-skip-build-dependency-validation` or bump AGP in `android/settings.gradle.kts`.
- `flutter_libserialport 0.6.0` ships a legacy Android `build.gradle` (`jcenter()`, old `lintOptions`/`kotlinOptions`). Gradle 9 rejects it. The local pub cache was patched (removed `jcenter`, modern `lint`, Gradle 9-compatible Kotlin/AGP). On a fresh machine either re-apply that patch in `%LOCALAPPDATA%\Pub\Cache\hosted\pub.dev\flutter_libserialport-0.6.0\android\build.gradle` or vendor/fork the plugin. `flutter pub cache repair` reverts the patch.
- The code-24 APK was built before the `feat/live-refresh` change; build code 25 to include the 60 s cloud-card auto-refresh.

### 3.4 Backend (TEST only)

Project ref: `zbwntspdecngnicllwlw` (`https://zbwntspdecngnicllwlw.supabase.co`).

Applied migrations (additive, in order):

1. `20261210090000_incubation_admin_catalog.sql` — admin role table/helpers, preset columns, admin preset RPC.
2. `20261210090100_per_batch_settings_on_active_settings.sql` — extends `active_settings`, save/get batch settings RPCs.
3. `20261210090200_device_settings_and_start.sql` — `read_device_settings_v2`, 8-parameter `start_incubation` overload.
4. `20261210090300_seed_incubation_catalog.sql` — seeds Chicken/Duck/Quail presets + TEST admin `operations` grant.

Also applies: `20261204000000_sec06_batch_scoped_sensor_readings.sql`, `20261208000000_hardware_ingest_v2.sql`.

Apply with the linked CLI (set `SUPABASE_ACCESS_TOKEN` from `.env.test.admin` in the shell; never print it):

```powershell
$env:SUPABASE_ACCESS_TOKEN = '<from .env.test.admin>'
supabase db query --file supabase/migrations/<file>.sql --linked --project-ref zbwntspdecngnicllwlw --output-format json --yes
```

Deploy Edge Functions:

```powershell
supabase functions deploy device-settings --project-ref zbwntspdecngnicllwlw --use-api
# sensor-ingest was already deployed; redeploy only if changing it
```

Read `.env.test.admin` in scripts; never echo the keys. The Management API (`https://api.supabase.com/v1/projects/<ref>/database/query`) is a fallback when `supabase db query` hits temp-role auth errors.

### 3.5 Firmware

Upload examples below are reference commands, not permission for automatic agent
execution. Complete the safety review and approve each physical operation first.

#### Stable Uno source — corrected, not newly flashed (`arduino-v20-stable`)

```powershell
cd docs/firmware/arduino-v20-stable
pio run -e uno -t upload --upload-port COM8
```

- LCD line 0: `CHICKEN D1/21`; line 1: readings `T:xx.x H:xx.x` or `DHT22 ERROR!`.
- `HUMIDIFIER1_ENABLED=false` (D5 off). Default Chicken/day 1 = 2026-12-09.
- Serial monitor: `pio device monitor -b 9600` or any 9600 8N1 terminal. Prints `Temperature:`/`Humidity:`.

#### Advanced Uno (`arduino-smarthatch`)

The v2 CFG/NTP/turning/EEPROM firmware. It is **not** the final flashed image; keep it for the next iteration. `pio run -e uno -t upload --upload-port COM8`.

#### ESP32 v2 (`esp32-smarthatch-v2`)

```powershell
cd docs/firmware/esp32-smarthatch-v2
pio run -e esp32dev
pio run -e esp32dev -t upload --upload-port COM5
```

- Serial monitor at **115200** 8N1. Flash with the ESP32 on a stable supply (wall outlet); the USB supplies data/serial only when needed.
- No compile-time identity. Provision either through the setup AP (connect to `SmartHatch-XXXX`, open `http://192.168.4.1/`, fill WiFi + device ID/key + Supabase URL/anon key + batch, **Save and verify**) or over USB serial at 115200:

```text
WIFI,<ssid>,<password>
PROV,<device_id>,<device_key>,<base_url>,<anon_key>,<batch_id>
```

- Wait for WiFi join before `PROV`. The portal/serial path validates the device credential against `device-settings`; only HTTP 200 + `api_version == 2` writes NVS.
- Other serial commands: `WIFI?`, `PROV?`, `RESET` (WiFi only), `FACTORY` (WiFi + identity), `PORTAL`, `STATUS`, `POLL`, `HELP`.
- 5 s BOOT (GPIO0) press while running reopens the portal (keeps credentials). Do not hold at power-up (enters bootloader).
- Known quirks: the device-settings check previously failed TLS because the bundle lacked **GTS Root R4**; it is now included in `config.h`. `DS1307 not found` is expected if the RTC is not wired; SNTP provides time.

### 3.6 Bench telemetry bridge (fallback when ESP32 UART is down)

The Uno USB serial (COM8 @ 9600) is the real sensor output. The bridge reads `Temperature:`/`Humidity:` lines and posts them to TEST `sensor-ingest` every 30 s with the device key (batch 13), labelled `firmware_version = bench-bridge-v20`.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/bench/forward-uno-to-test.ps1
```

- Reads `.env.test` and `%USERPROFILE%\.smarthatch\device-secret.env`; no keys in the script.
- Close Arduino/PlatformIO monitors first; only one process can hold COM8.
- Keep the laptop and process running. Log: `[bridge] http=201 sample=... t=... h=...`.
- This is a bench fallback, not the permanent ESP32 UART path. The permanent path is the ground/divider wiring above.

Verify:

```sql
-- via Management API or supabase db query
select id, sample_id, temperature_c, humidity_percent, temperature_status, humidity_status,
       measured_at, received_at, firmware_version
from public.incubation_sensor_readings
where session_id = 13 order by id desc limit 5;

select * from public.latest_reading(13);
```

A valid row has `temperature_status = valid`, non-null values and `freshness_state = fresh` within ~2 min of `measured_at`.

---

## 4. For AI agents — read this before changing anything

1. **Read the maintained instructions first** (in this order):
   - `docs/instructions/GLOBAL.md`
   - `docs/instructions/PROJECT_CONTEXT.md`
   - `docs/instructions/DECISIONS.md` (including D41–D44)
   - `docs/instructions/ARCHITECTURE.md`
   - Role guides: `docs/instructions/FLUTTER.md`, `BACKEND.md`, `ARDUINO.md`, `DESIGN_GUIDE.md`
   - `docs/instructions/PROJECT_STRUCTURE.md`, `docs/handoff/2026-11-01/running-batch/README.md`
   These files are the authority; this README summarizes and must not override them.
2. **TEST only.** Never write to production `suopuhgtwyqkpupzvdng` or apply production migrations. Development/TEST migrations are authorized; production is not.
3. **Never expose secrets.** No `.env`, service-role keys, access tokens, device keys or WiFi passwords in output, commits, docs or logs. Use `.env.test.admin` and the device-secret file programmatically; print only derived facts.
4. **Do not fabricate readings.** If DHT22/UART/bridge is down, report `unavailable`/`no data`. Never invent temperature, humidity, device state or day counts.
5. **No automatic Start/commands** from the app to the controller. The supplied firmware has no app-to-controller Start/settings interface for this increment. Start remains disabled.
6. **One task = one branch/worktree.** Do not commit/push without explicit instruction. Push only a dedicated branch; never force-push shared branches.
7. **Verify before claiming.** Run focused tests/compile checks; distinguish verified local results, static analysis, NOT RUN, and physical/hosted evidence. Report exact commands/results.
8. **Preserve evidence.** Do not edit historical docs/zips, logs or prior review records. Add new notes rather than rewriting history.
9. **Hardware**: do not flash/reset/rewire or send actuator commands without the user's explicit go-ahead; keep the heater supervised; relay chatter/floating inputs are safety issues.

### Current verified facts (2026-12-28 snapshot)

- Batch 13: `start_date` raw `2026-12-09 21:03:23.333346`; device `start_date` `2026-12-09`; Day 1 = Dec 9 UTC; expected hatch Dec 30; lockdown day 18 = Dec 26; 4-hour turn slots at 00/04/08/12/16/20 UTC.
- Presets: Chicken 37.5 °C / 55 % / 21 d / turn 4 h / lockdown 18; Duck 37.5 / 65 / 28 / 4 / 25; Quail 37.5 / 58 / 18 / 4 / 15.
- `start_incubation` 8-param exists; 6-param overload retained. `shared_save_batch_settings`/`shared_get_batch_settings` operate on `active_settings` by `session_id`. `admin_upsert_incubator_preset` is catalog-admin gated with a mandatory reason (10–500 chars).
- Device auth: `X-Device-Id` (regex), `X-Device-Key` (64-hex recommended; `X-Device-Token` accepted alias), `X-Request-Nonce` (8–64 hex, fresh), `X-Request-Timestamp` (ISO-8601 UTC, within 15 min), `Authorization: Bearer <anon>` for the gateway.
- Ingest body: `schema_version: 2`, `batch_id` decimal string, `sample_id` stable across retries, `temperature_c`/`humidity_percent` only when status `valid`, `temperature_status`/`humidity_status` in `valid|fault|unavailable`, `measured_at` ISO/null, `clock_status` `synced|unsynced|unknown`, `firmware_version` ≤64.
- Responses: 201 new; 200 identical retry (`already_stored: true`); 409 same `sample_id` different content; 401 bad device key; 403 device disabled/not linked; 409 batch not Active; 400 replay/invalid; 413 body >8 KiB.
- `device-settings` returns `api_version: 2`, `batch_id`, `profile_code` (e.g. `CHICKEN`), `start_date`, targets, `settings_source`, `settings_version`, `poll_after_seconds`.
- No `shared_get_workspace` / `shared_get_session` on TEST → app uses the legacy session path with the cloud card.
- Last verified valid DB rows: `id 28/29`, 34.4 °C / 82.5–83 %, `valid`, `fresh`, `firmware_version = bench-bridge-v20` (bridge). The ESP32 v2 itself reports `lines=0` because the Uno TX→GPIO16 UART path is not delivering.

### How to implement a change (workflow)

1. Inspect: branch/worktree, `git status`, actual source, relevant instruction/contract. Do not trust stale docs over the database/hardware.
2. Create a branch/worktree named for the task. Keep changes scoped; do not mix docs moves with functional changes.
3. App: update model/service/screen; add widget/unit tests under `test/`; run `dart analyze lib test` and focused `flutter test`; run broader suite when practical.
4. Backend: add a **new additive migration** (never edit applied migration bytes). Validate locally with the SQL assertions/PGlite harness if available (Docker/Deno may be unavailable — report NOT RUN). Apply only to TEST via the linked CLI; verify with `to_regprocedure`/`information_schema`/policy queries. Deploy Edge Functions to TEST only.
5. Firmware: edit source; `pio run` for both targets; `pio test -e native`; compile-only first; flash only with explicit authorization; verify serial output and real ingest.
6. Verify the integrated result (DB row, `latest_reading`, app display, serial ACK/turn). Record exact commands and results.
7. Report: what changed, files, checks and outcomes, what was not run, blockers, fallbacks used.

---

## 5. Fallback matrix

| Failure | Fallback |
| --- | --- |
| ESP32 setup AP unstable / phones time out | Use **USB serial provisioning** at 115200: `WIFI,...` then `PROV,...`. Keep the board on a stable supply. If the AP still opens, 5 s BOOT reopens it; `RESET`/`FACTORY` clear credentials. |
| ESP32↔Uno UART `lines=0` | Check **common ground** first, then `ESP32 GPIO17 → Uno A0`, `Uno A3 → 1kΩ/2kΩ divider → GPIO16`. Meanwhile use the **bench bridge** (`tools/bench/forward-uno-to-test.ps1`) to forward real Uno serial readings. |
| DHT22 fails / no readings | Check 5 V, GND, **10 kΩ pull-up D2→5 V**, short wires, swap sensor (condensation at 96 % RH can kill it). Never fabricate values; app shows `Sensor unavailable`. |
| Relay buzzing / fan on when Uno unpowered / boot loop | Active-low relay inputs are floating. Add **10 kΩ pull-ups IN→5 V**, common ground, **separate 5 V for relay coils (JD-VCC)**; power servo separately; use `arduino-v20-stable` (no forced all-relays-on boot block) or the staged-startup variant. |
| Uno resets when relays/servo switch on | Supply sag. Separate 5 V 2–3 A for relay/servo, common ground; stage loads; keep USB connected for ground/serial during bench tests. |
| App shows no/stale reading | Sign in as TEST owner of batch 13, reopen Current Incubation (or use live-refresh build). Check `latest_reading(13)` is non-null/fresh and the latest row is not the ESP32 `unavailable` heartbeat. |
| App shows live values only when bridge runs | Expected with current UART issue; the bridge posts every 30 s and is labelled `bench-bridge-v20`. |
| TLS / HTTP -1 from ESP32 | Trust bundle now includes GTS Root R4 + GlobalSign R4 + ISRG X1. Check NTP synced (epoch > 2025-01-01), WiFi up, URL has no trailing slash. |
| Supabase CLI temp-role auth error | Retry, or use Management API `POST /v1/projects/<ref>/database/query` with `SUPABASE_ACCESS_TOKEN`. |
| No Docker/Deno for backend/functions tests | Run PGlite/plain SQL assertions where available; report Docker/Deno tests as NOT RUN. Do not claim hosted behavior from static files. |
| Flutter build fails on `flutter_libserialport` Gradle 9 | Patch the pub-cache plugin's `android/build.gradle` (remove `jcenter()`, modern `lint`/Kotlin DSL, compileSdk 36, minSdk 24) or vendor a Gradle-9-compatible fork. |
| AGP validation error (9.1.0 vs 9.1.1) | Build with `--android-skip-build-dependency-validation` or bump AGP to 9.1.1. |
| ReFS Kotlin cache errors | `kotlin.incremental=false` in `%USERPROFILE%\.gradle\gradle.properties`. |
| `flutter test` resource pressure | Run focused suites first; defer the full suite and record the deferral. |

---

## 6. Telemetry and settings contracts (reference)

### 6.1 ESP32 → TEST `sensor-ingest`

`POST /functions/v1/sensor-ingest`

Headers: `Authorization: Bearer <anon>`, `X-Device-Id`, `X-Device-Key`, `X-Request-Nonce`, `X-Request-Timestamp`, `Content-Type: application/json`.

Body (schema_version 2):

```json
{
  "schema_version": 2,
  "batch_id": "13",
  "sample_id": "sh-b13-xxxx-1",
  "temperature_c": 34.4,
  "humidity_percent": 82.4,
  "temperature_status": "valid",
  "humidity_status": "valid",
  "measured_at": "2026-12-10T00:06:49.055Z",
  "clock_status": "synced",
  "firmware_version": "uno-1.1.0+esp32-v2-1.1.0"
}
```

- Send at most every 60 s. Reuse the same `sample_id` and identical body on retry; use a fresh nonce/timestamp per attempt.
- `measured_at` must not be in the future (> 5 min rejected); send `null` when time is not synced.
- Valid ranges: temperature −20…60 °C, humidity 0…100 %.

### 6.2 ESP32 → TEST `device-settings`

`POST /functions/v1/device-settings` with the same headers and body `{"schema_version":1}` (GET also accepted). Response keys: `api_version:2`, `device_id`, `batch_id`, `batch_status`, `egg_type`, `profile_code`, `profile_code_valid`, `start_date`, `target_temperature`, `target_humidity`, `incubation_days`, `turning_interval_hours`, `lockdown_day`, `settings_source`, `settings_version`, `settings_updated_at`, `server_time`, `poll_after_seconds`.

### 6.3 Uno UART protocol

- ESP32 → Uno: `RTC,YYYY,M,D,H,M,S` every 5 s; `EGG,<PROFILE>,<Y>,<M>,<D>` (e.g. `EGG,CHICKEN,2026,12,9`) every 30 s/on change; `CFG,<NAME>,<seq>,<totalDays>,<lockdownDay>,<tOnX10>,<tOffX10>,<hLoX10>,<hHiX10>,<lkLoX10>,<lkHiX10>,<crc16>` on change. CRC-16/CCITT-FALSE.
- Uno → ESP32: `{"t1":34.40,"h1":82.40}` (v20-stable and v2 Uno); `EVT,COMPLETE,...`; `ACK,CFG,<seq>` / `ERR,CFG,<seq>,<code>` (v2 Uno only).
- The final flashed `arduino-v20-stable` does not implement `CFG`/`ACK`; it ignores them and keeps its built-in Chicken/day-1 profile. That is expected.

### 6.4 Day/turn math (owner decision)

- Batch 13 Day 1 = **2026-12-09 UTC**. Day = floor((now_utc − start_utc)/24h) + 1 for the app; UTC calendar-date counting for lockdown/device.
- Expected hatch = start + 21 days (Chicken) = **2026-12-30**.
- Turn every 4 h anchored at **2026-12-09 00:00 UTC** (slots 00/04/08/12/16/20), stop when day ≥ lockdown day (Chicken 18 = **2026-12-26**), max 2.5 s movement.
- App start-date parser treats offset-less Supabase timestamps as **UTC** and date-only `YYYY-MM-DD` as 00:00 UTC.

---

## 7. Security and data boundaries

- **Secrets**: never commit/print `.env`, `.env.test`, `.env.test.admin`, service-role keys, access tokens, device keys, WiFi passwords, `secrets.h`. Public client values only in client builds; never a service-role key in the app/firmware.
- **TEST vs MAIN**: all writes/migrations/deploys are TEST-only (`zbwntspdecngnicllwlw`). Production `suopuhgtwyqkpupzvdng` is read-only/untouched in this effort. Owner approval is required for any production action.
- **Device credentials**: per-device key stored only as SHA-256 in `trusted_devices.hardware_key_hash`; key in NVS/local secret file. Revoke/rotate by updating the hash; never reuse a leaked key.
- **No fake data**: `unavailable`/`fault` and `null` values are valid honest states; app must not show targets as readings.
- **No automatic Start/control**: app cannot send Start/settings to the controller in this increment; Start stays disabled.

---

## 8. License / usage

**Proprietary — © 2026 SmartHatch project.** Public visibility is for collaboration with the project team (Ms. Bicodo / developers / AI agents). No reuse, redistribution, sublicensing or publication outside the project without written permission. Third-party packages and upstream commits retain their own licenses and attributions (see `THIRD_PARTY.md` / `ATTRIBUTIONS.md` if present and package licenses).

---

## 9. Pulling updates / contributing

```powershell
git clone https://github.com/J-Akiru5/SmartHatch.git
cd SmartHatch
git pull origin main
```

- Work on a branch; open a pull request or send the branch for review to the project owner (Ms. Bicodo).
- Keep the main branch clean and buildable; do not commit secrets, APKs/AABs, `.pio`, build outputs, `.env*` or `secrets.h`.
- Include tests and a short evidence block (commands + results) in every PR.
- For AI agents: follow §4, preserve the instructions in `docs/instructions/`, and report what was verified vs not run.

---

## 10. Known gaps / next steps

1. **ESP32↔Uno UART**: fix common ground/divider wiring so `[UART] lines > 0`; then the ESP32 ingests `t1/h1` directly and the bench bridge can stop. The v2 Uno (`arduino-smarthatch`) with CFG/NTP/turning can then replace the v20-stable.
2. **Relay power/pull-ups**: separate 5 V + common ground + 10 kΩ pull-ups on relay IN pins; verify no buzzing/float-on.
3. **DHT22**: verify pull-up and replace sensor if still failing; live temperature/humidity will then flow (values already proven via bridge).
4. **App**: rebuild code 25 from `main` to include live refresh; verify on TEST as owner; admin/owner settings screen.
5. **Docs**: keep `docs/instructions/DECISIONS.md` updated when decisions change (D44 recorded admin scope + device header).
