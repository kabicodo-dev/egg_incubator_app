# SmartHatch ESP32 v2 bridge

**Status:** source only. Not flashed, not monitored, and not physically
verified. The bench credential/key was not placed in this repository.

This is the v2 replacement for `docs/firmware/esp32-smarthatch/` (the legacy
bench sketch). It speaks the per-device v2 ingest contract and the flat
`device-settings` contract. The legacy sketch and the legacy bench pair are
left untouched.

## Files

| Path | Purpose |
| --- | --- |
| `platformio.ini` | `esp32dev`, `espressif32@7.1.2`, Arduino, RTClib 2.1.4, USB monitor 115200. |
| `src/main.cpp` | Boot, FreeRTOS network/UART split, USB console, button, status LED. |
| `src/config.h` | Pins, timings, NVS keys, endpoints, TLS trust anchors. |
| `src/app.h`, `src/app.cpp` | Shared task state, mutexes, logging. |
| `src/wifi_provision.cpp` | Captive portal, USB serial provisioning, test-before-save join, credential check, NVS, resets. |
| `src/time_sync.cpp` | SNTP, DS1307 set/read, clock status, ISO-8601 helpers. |
| `src/ingest.cpp` | Bounded sample queue, v2 body, retry classification. |
| `src/settings_poll.cpp` | `device-settings` POST, validation, last-good NVS cache. |
| `src/uart_link.cpp` | Serial2, `RTC`/`EGG`/`CFG`, ACK/ERR, Uno parsing. |
| `src/protocol.h`, `src/json_flat.h`, `src/crc16.h`, `src/settings_model.h` | Arduino-free pure logic, host-tested. |
| `test/test_protocol/` | Native Unity tests (`pio test -e native`). |
| `src/secrets.h.example` | Optional TLS root-CA override only; no identity fallback. |

## Wiring

Same bench wiring as `docs/firmware/README.md`:

- DS1307 SDA GPIO21, SCL GPIO22.
- UART2 RX GPIO16 (from Uno A3 through the 1 kΩ/2 kΩ divider), TX GPIO17
  (to Uno A0), 9600 8N1.
- USB monitor 115200.
- Status LED GPIO2 (active high; set `kPinStatusLed = -1` to disable).
- Setup button GPIO0 (BOOT button, active low, 5 s hold).

## Provisioning (self-hosted captive portal)

On first boot, or whenever `provisioned` is absent/incomplete, the unit starts
`SmartHatch-XXXX` (last two MAC bytes) and a DNS captive portal at
`http://192.168.4.1/`. The USB command `PORTAL`, or a 5-second hold on GPIO0,
reopens the portal without erasing a working configuration. A provisioned unit
closes a manually opened portal after 30 minutes with no activity; an
unprovisioned unit keeps it open because setup is still required.

The form stores, in NVS namespace `smarthatch`:

`wifi_ssid`, `wifi_pass`, `device_id`, `device_key`, `base_url`, `anon_key`,
`batch_id`, and a `provisioned` marker written last.

Test-before-save rules:

1. Validate all fields locally. `base_url` must be `https://` with no trailing
   slash. The device key must be at least 32 characters.
2. Join the entered WiFi and wait for a plausible clock (SNTP, or a running
   DS1307); the request-time header must be real, not fabricated.
3. POST `/functions/v1/device-settings` with the **entered** identity, a fresh
   nonce and an ISO-8601 timestamp. Only HTTP 200 with `api_version == 2`
   writes NVS and restarts.
4. `401/403` shows "invalid device ID or key"; `409` shows "no active batch
   linked"; `404/408/429/5xx/network` show that verification could not run.
   None of these write NVS or erase the previous working credentials.
5. The device key is never logged, never rendered back into the page, and never
   compiled in. A blank key field reuses the key from the current portal
   session (or the stored key).

### Setup AP stability

The portal AP is deliberately conservative:

- Fixed channel 6, 20 MHz, at most 4 clients, modem sleep disabled, full TX
  power. The AP is open (no password) so a phone can reach the portal without
  a second credential.
- No scan runs when the portal starts. The **Scan** button requests one; the
  response is sent first, then an asynchronous scan runs with a short
  per-channel budget (about 1.5 s). DNS and HTTP are serviced between polls.
- `/generate_204`, `/gen_204`, `/hotspot-detect.html`, `/connecttest.txt`,
  `/ncsi.txt`, `/success.txt` and `/redirect` return a 302 to `/`, so Android,
  iOS and Windows open the setup page instead of a blank captive-portal check.
- An unprovisioned unit never closes the portal on idle. A provisioned unit
  that opens the portal manually closes it after 30 minutes without activity.
  A watchdog re-creates the AP, DNS server and HTTP server if the AP loses its
  interface or IP.
- A form POST is answered before the WiFi join starts. The join test moves the
  shared radio to the router's channel, so the setup AP and the page can drop
  for a few seconds; the status page reports the reconnect and resumes.

If the AP is lost even so, the unit reopens the portal at boot whenever
`provisioned` is absent or incomplete.

## Reset commands and recovery

| Surface | Command | Effect |
| --- | --- | --- |
| Portal | `GET`/`POST http://192.168.4.1/reset` | Confirmation page, then clears **WiFi name and password only**. Device ID, key, URL and batch are kept. |
| Portal | `GET`/`POST http://192.168.4.1/factory-reset` | Confirmation page, then clears WiFi, device ID, device key, Supabase URL/anon key, batch ID and the cached device settings. |
| USB serial | `RESET` | Same as `/reset` (WiFi only). |
| USB serial | `FACTORY` | Same as `/factory-reset`. |
| USB serial | `PORTAL` | Reopens the portal without erasing anything. |
| BOOT button | 5 s hold on GPIO0 | Reopens the portal without erasing anything. |

Every reset path restarts the unit into the setup portal after about 1.5 s.
`STATUS`, `POLL` and `HELP` remain available. Unlike `FACTORY`, `RESET` keeps
the device identity, so the form is pre-filled and only the WiFi password must
be entered again.

Portal and serial activity is logged: AP start (channel, IP, MAC, client
limit), AP station connect/disconnect, HTTP method/path/status, scan
start/done, join result, credential-check result and restart reason. The
device key and WiFi password are never logged or rendered back into the page.

The settings endpoint resolves the active session from the device link; the
`batch_id` field is informational. For the authorized TEST bench the values are
`device_id = smarthatch-test-device` and `batch_id = 13`.

### USB serial provisioning (fallback when the AP is unreliable)

Open the USB console at 115200 8N1 and send one command per line. Arguments are
comma-separated; the command word is case-insensitive and the argument text is
case-sensitive.

| Command | Effect |
| --- | --- |
| `WIFI,<ssid>,<password>` | Saves **WiFi only** to NVS and starts a join. A blank password keeps the stored password when the SSID is unchanged; otherwise it means an open network. The password is never logged. |
| `PROV,<device_id>,<device_key>,<base_url>,<anon_key>,<batch_id>` | Uses the current link (or the credentials saved by `WIFI`) and the **entered** identity to POST `device-settings`. Only HTTP 200 with `api_version == 2` writes all identity/WiFi fields and restarts. `401/403/409/404/400/5xx/network` fail closed and write **no identity**. |
| `WIFI?` | Prints `wifi=set/missing`, the SSID, `identity=set/incomplete`, device ID, batch and `provisioned=yes/no`. Never prints the password. |
| `PROV?` | Same status line; never prints the device key or anon key. |
| `RESET` | Clears WiFi name/password only, then restarts into the portal. Device identity is kept. |
| `FACTORY` | Clears WiFi, device ID, device key, Supabase URL/anon key, batch ID and cached settings, then restarts into the portal. |
| `PORTAL` | Reopens the setup AP without erasing anything (same as a 5 s BOOT hold). |
| `STATUS`, `POLL`, `HELP` | Diagnostics, forced settings poll, command list. |

The serial path checks the same clock and credential rules as the portal: it
waits up to 20 s for the WiFi join and 15 s for a plausible clock, then runs
one synchronous TLS request. On failure it logs the reason (never the key) and
reopens the setup AP. The AP is kept down for 5 minutes after a serial command
so the STA join is not competing with portal clients; if no `PROV` follows, the
portal returns.

AP reset behavior in short: an unprovisioned unit never closes the AP on idle;
a provisioned unit closes a manually opened AP after 30 minutes; the AP
watchdog re-creates the AP/DNS/HTTP services if they are lost; `RESET` and
`FACTORY` both restart the unit into the setup AP; a failed serial `PROV`
reopens the AP immediately; a successful serial `PROV` restarts into normal
station mode.

A WiFi SSID cannot contain a comma (it is the field separator); a WiFi password
may contain commas because the rest of the line is taken as the password. The
five `PROV` fields must not contain commas. The identity and credential values
must match the portal rules (device key at least 32 characters, `base_url`
starts with `https://` and has no trailing slash, batch ID is decimal).

## Ingest

`POST /functions/v1/sensor-ingest` with:

- `Authorization: Bearer <anon_key>` (gateway JWT only);
- `X-Device-Id`, `X-Device-Key`;
- a fresh 32-hex `X-Request-Nonce` on every attempt;
- `X-Request-Timestamp` as ISO-8601 UTC milliseconds;
- `Content-Type: application/json`.

Body schema 2:

```json
{
  "schema_version": 2,
  "batch_id": "13",
  "sample_id": "sh-b7-1a2b-3",
  "temperature_c": 37.50,
  "humidity_percent": 55.20,
  "temperature_status": "valid",
  "humidity_status": "valid",
  "measured_at": "2026-12-10T12:00:00.000Z",
  "clock_status": "synced",
  "firmware_version": "uno-1.1.0+esp32-v2-1.1.0"
}
```

- `sample_id` is fixed at enqueue (`boot id + counter`) so retries are
  idempotent. The boot counter is persisted in NVS; the queue itself is RAM-only
  (documented limitation).
- Time: after WiFi connects the bridge calls
  `configTime(0, 0, "pool.ntp.org", "time.google.com")`. The clock is trusted
  only above **2025-01-01T00:00:00Z**; until then every sample is
  `clock_status: "unsynced"` with `measured_at: null`. `measured_at` is present
  only on an NTP-synced clock — the upload time and the DS1307 backup are never
  used as a measurement time. Sync success and resync skew are logged, e.g.
  `[TIME] NTP synced epoch=... rtc_skew_s=...` and
  `[TIME] NTP resync epoch=... skew=+2s`.
- A malformed reading from the Uno emits a `fault` sample; no reading for 90 s
  emits an `unavailable` sample, repeated every 5 minutes rather than staying
  silent. Values outside −20..60 °C or 0..100 % are marked invalid by
  `parseUnoReading`, so they are never uploaded as valid measurements.
- Cadence: at most one queued sample and one HTTP attempt per 60 s
  (`kIngestMinIntervalMs`). The Uno's 30 s reading stream is for local control;
  sampling the cloud faster than it can be uploaded would permanently saturate
  the 8-slot queue.
- Every attempt logs one line:
  `[ingest] http=<code> sample=<id> outcome=<outcome> ... retry_ms=<n>`.
  `outcome=accepted` also reports `already_stored=yes|no`. A retry of a sample
  the server already stored keeps the same `sample_id` and byte-identical body,
  so `ingest_sensor_reading_v2` returns 200 with `already_stored: true`
  (`on conflict (device_id, sample_id) do nothing`) and no second row.
- Queue: 8 samples, drop-oldest. Classification: 2xx success; 401/403 permanent
  (sets the provisioning error surface and stops ingest); 408/429/5xx/network
  retry with jittered exponential backoff (5 s .. 5 min, `Retry-After`
  respected, floored at 60 s); 400/404/409/413/415/other 4xx terminal for that
  sample. A negative HTTPClient code (connect/TLS failure) is a retry, not a
  terminal drop. Replay codes are retried after the 60 s floor.
- TLS is verified (`WiFiClientSecure::setCACert`); there is no `setInsecure()`.

## Settings poll

`POST /functions/v1/device-settings` every `poll_after_seconds` (default 60,
clamped 15..3600), body `{"schema_version":1}`, same device headers.

The flat response is validated as a whole. One malformed or out-of-range field
keeps the last-good settings. Required: `api_version` (must be 2), `batch_id`,
`profile_code`, `profile_code_valid`, `start_date`, `target_temperature`,
`target_humidity`, `incubation_days`, `lockdown_day`, `settings_version`.
Optional: `egg_type`, `batch_status`, `device_id`, `turning_interval_hours`
(0..24), `settings_source`, `settings_updated_at`, `server_time`,
`poll_after_seconds`.

`settings_version` is the dedupe key: a response with the same version refreshes
the poll interval but does not rewrite the cache or re-send settings. The poll
interval is clamped 15..3600 s and jittered ±10 %. The CFG line carries the five
control values plus profile name, sequence and CRC.

Envelope: target temperature 20.5..44.5 °C, target humidity 0..100 %,
incubation 1..60 days, lockdown 1..incubation days. The CFG mapping uses a
±0.4 °C band, a ±2.5 % humidity band, and a +15 point lockdown humidity band
(matching the shipped egg table). The settings are cached as the validated raw
JSON under NVS `settings_json`; only a complete object is sent to the Uno.

`start_date` is a required, validated `YYYY-MM-DD` field and is the batch's
**Day 1** date. `EGG,<PROFILE>,<Y>,<M>,<D>` is built from that date, never from
"today". If a response has no usable start date (absent, `null`, malformed or
impossible), the bridge logs `[settings] start_date missing (...)` and the UART
link stops sending EGG until a valid date arrives, so the Uno keeps its stored
(real) start date instead of adopting a guess.

`profile_code_valid=false` returns `NoProfile`; the last-good settings stay in
force and nothing is sent. `409` (no active link) also keeps the last-good copy.

## UART protocol

ESP32 -> Uno (9600 8N1, newline-terminated):

- `RTC,YYYY,M,D,H,M,S` every 5 s (UTC) when a plausible clock exists;
  `RTCERR,NOT_FOUND` / `RTCERR,NOT_RUNNING` otherwise. These lines drive the
  Uno's day count and turning schedule.
- `EGG,<NAME>,YYYY,M,D` every 30 s and on change, using the batch `start_date`
  (Day 1, UTC). Not sent while the start date is missing/invalid.
- `CFG,<NAME>,<seq>,<totalDays>,<lockdownDay>,<tOnX10>,<tOffX10>,<hLoX10>,<hHiX10>,<lkLoX10>,<lkHiX10>,<crc16>`
  on change and every 10 s until `ACK,CFG,<seq>`. CRC is CRC-16/CCITT-FALSE
  over the bytes between `CFG,` and the comma before the CRC; the CRC token is
  decimal.
- `ERR,CFG,<seq>,<CODE>` is logged; three consecutive errors stop retrying that
  sequence until the settings change.

Uno -> ESP32:

- `{"t1":36.80,"h1":55.20}` parsed into a sample.
- `EVT,COMPLETE,<EGG>,<DAY>` parsed and surfaced in status, but **not** ACKed:
  the v2 contract has no completion endpoint, so acknowledging would falsely
  claim cloud storage.
- `ACK,CFG,<seq>` / `ERR,CFG,<seq>,<CODE>`.

## Uno changes

`docs/firmware/arduino-smarthatch/src/main.cpp` now has:

- 96-byte RX buffer, strict 12-token CFG parser (`strtol`, end checks, no
  `strtok`/`atoi` for CFG), CRC-16/CCITT-FALSE, name/profile/day checks.
- Atomic apply to the `egg` struct only after the whole line validates; ACK
  only after a successful apply and EEPROM journal write; `ERR` codes otherwise.
- Two-slot EEPROM journal at addresses 32/64 (`magic`, `version`, `seq`, name,
  values, CRC). Higher valid sequence wins. Name mismatch or invalid record
  falls back to the table defaults. `clearEgg` and a different species clear the
  overrides. The existing `SavedEgg` layout at address 0 is unchanged.
- Turning is scheduled from the batch start date, not from boot
  (`src/turn_schedule.h`, shared with the host tests):
  - day = `(current UTC date − EGG date) + 1`, so Day 1 is the start date and
    each day starts at 00:00:00Z;
  - one movement at the start of every 4-hour slot measured from 00:00:00Z on
    the start date (04:00, 08:00, 12:00, 16:00, 20:00, 00:00 = 6/day);
  - turning stops when the calendar day reaches `lockdownDay` (CFG value;
    table seeds 18/25/15 for Chicken/Duck/Quail), and the servo returns to level;
  - the last turned slot is journaled at EEPROM address 16 (magic, version,
    start date, slot, CRC), so a reset inside a slot cannot repeat a movement;
    a resume without a valid journal adopts the current slot without turning;
  - each movement is capped at 2.5 s (`SERVO_STEP_MS=25`, 40 °/s, plus an
    independent `SERVO_MAX_MOVE_MS=2500` hard stop). A capped movement latches
    a servo fault and is not retried until the batch is re-selected or the board
    resets;
  - serial reports `TURN,OK,day=<n>,slot=<n>`, `TURN,SKIP,<reason>` (no time,
    no start date, before start, lockdown, resume, at target) and
    `TURN,FAIL,<reason>` (move cap, journal write). Missing time or start date
    never produces a movement.
- The owner-selected bench override is committed as chosen:
  `HUMIDIFIER1_ENABLED=true`, `FAULT_KEEP_BULB_HUMIDIFIER_ON=true`,
  `FORCE_HUMIDIFIER_FAN_ON=true`. It applies to relays only; it does not bypass
  the servo cap, the lockdown boundary or the turning schedule.
- Relay outputs are driven to their inactive level before `pinMode(OUTPUT)` to
  avoid a boot glitch. Fail-safe, `SENSOR_MAX_FAILS=3`, servo lockdown/home and
  relay boot order are preserved.
- Quail seed is 18 days / lockdown 15 (duration confirmed as 18 days; the
  lockdown value is the owner-seeded 15 and is overridden by CFG when sent).
- `firmware_version` is `uno-1.1.0+esp32-v2-1.1.0`; the Uno banner prints the
  same pair.

## Build

```powershell
cd docs\firmware\esp32-smarthatch-v2
pio run -e esp32dev
pio test -e native
```

The Uno build is unchanged:

```powershell
cd docs\firmware\arduino-smarthatch
pio run -e uno
```

No upload or monitor target is run by these commands.

## Build verification

Local compile only (PlatformIO Core 6.2.0); **not flashed or monitored**.

- ESP32: `pio run -e esp32dev` with `espressif32@7.1.2`, Arduino core
  `4.20017.260907+sha.dcc1105b`, Xtensa toolchain `8.4.0+2021r2-patch5`,
  RTClib 2.1.4, Adafruit BusIO 1.17.4. All seven `src/*.cpp` recompiled.
  RAM 52,344 / 327,680 bytes (16.0%); flash 1,034,849 / 1,310,720 bytes
  (79.0%); no compiler warnings.
- Native tests: `pio test -e native`, 21/21 passed (CRC, Uno reading/protocol
  parsing, settings envelope, numeric/string versions, CFG formatting/CRC,
  batch-13 turning slots and the 2026-12-26T00:00:00Z lockdown boundary, EGG
  built from `start_date`, missing/null/invalid start date, clock floor and
  ingest cadence constants).
- Uno: `pio run -e uno` with `atmelavr@5.3.0`, `framework-arduino-avr@5.4.0`,
  AVR toolchain 7.3.0, DHT 1.4.6, Adafruit Unified Sensor 1.1.14,
  LiquidCrystal_I2C 1.1.4, Servo 1.2.2. RAM 1,082 / 2,048 bytes (52.8%);
  flash 25,510 / 32,256 bytes (79.1%); no compiler warnings.

These results prove compilation only, not wiring, TLS reachability, relay
behaviour, turning mechanics or sensor accuracy. The build host was under
memory/disk pressure (advisory resource level "red": 3.3 GB free RAM, 1.5 GB
free on the repository drive); the incremental builds completed, but no
hardware was involved.

## Security and limitations

- NVS is not encrypted in this build; physical flash access can read the
  device key. The key is never logged or shown in the portal.
- The setup AP is open by design: anyone in radio range can load the form.
  Saving still requires the device key, which is never shown. Do not leave an
  unprovisioned unit powered in a public place.
- The AP and the STA share one radio. While the credential test joins the
  router, the AP follows the router's channel and clients can drop for a few
  seconds. The portal recovers, but a stable channel cannot be guaranteed
  during that test.
- The portal runs on the network task; a synchronous TLS credential check can
  pause HTTP/DNS for up to the 13 s setup timeout. This happens only after the
  join test, when the AP has already changed channel.
- The sample queue is RAM-only. A reset loses pending samples; the persisted
  boot counter prevents sample-id reuse.
- The default trust anchors cover the Supabase edge and Let's Encrypt. A
  self-hosted deployment with another CA must define `SMARTHATCH_ROOT_CA_PEM`
  in a gitignored `secrets.h`.
- A unit whose device key is rotated will surface an auth error and needs the
  portal (long press / `PORTAL`) or a restart with new NVS credentials.
- `device-settings` must be deployed with the v2 contract; the portal fails
  closed if it is missing.
