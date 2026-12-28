# Device-facing interface — proposal for Ally (8 December 2026)

**Status: PROPOSED. NOT DEPLOYED. NOT AGREED. NOT IMPLEMENTED. NOT TESTED.**
No endpoint in this document exists. No firmware change, flash, wiring, hosted
write, deployment, migration or hardware action was performed to produce it.

| Field | Value |
| --- | --- |
| Date | 2026-12-08 |
| Document owner | Coordinator session (author); interface content requires owner sign-off |
| Backend / app owner | Kath (responsibility accepted 2026-11-04; deployment authority is separate) |
| Firmware / hardware owner | Ally |
| Prior backend author | Cha (SEC-06 candidate function and tables, attributed) |
| Target project | `suopuhgtwyqkpupzvdng` ("egg incubator", MAIN/production) |
| Supersedes | Nothing. Companion to `2026-12-08-firmware-handoff-for-ally.md` |

**What is actually deployed, and nothing else:** three tables
(`device_commands`, `batch_stop_state`, `batch_events`), their constraints,
indexes, triggers, and the `incubation_*` routines, all applied to MAIN on
2026-12-08, all service-role only. Every endpoint path, header, field and error
mapping below is a **proposal**. No Edge Function is deployed.

Grounding: `docs/instructions/GLOBAL.md`, `PROJECT_CONTEXT.md`, `DECISIONS.md`,
`ARCHITECTURE.md`, `BACKEND.md`, `ARDUINO.md`;
`START_SETTINGS_CONTRACT_v0.1_2026-12-07.md` (C1–C19);
`V2_ALLY_CAPABILITY_REVIEW.md` (2026-12-07); the applied
`supabase/drafts/v2-start-stop/01_START_STOP_FOUNDATION.sql` + `README.md`;
`2026-12-08-flashed-firmware-review.md`; `SESSION_TASK_STATE_2026-12-08.md`.

Evidence labels used throughout: **VERIFIED** = measured in this session on
2026-12-08 by authorized read-only inspection plus the applied steps.
**ATTRIBUTED** = a named earlier review or report says so; not re-verified today.
**UNKNOWN / NOT VERIFIED** = no evidence.

---

## 0. The consequence that decides the design

The Start/Stop routines are **service-role only**. All `EXECUTE` was revoked from
`public`, `anon` and `authenticated` and granted only to `service_role`
(VERIFIED). Therefore:

> **The ESP32 cannot call these routines with the anon key, and must never hold a
> service-role key.** The device-facing entry point does not exist yet. It has to
> be an Edge Function (or equivalent) that holds the service credential
> server-side and authenticates each device individually. That function is **not
> deployed**.

Two further facts follow, and both are load-bearing:

1. **No command dispatcher exists.** `incubation_claim_commands` only marks rows
   `pending → sent`; it sends nothing (ATTRIBUTED from the applied draft, which
   states this explicitly). Nothing can reach a board today.
2. **No routine records a Start result.** The only result writer is
   `incubation_record_stop_result(bigint,uuid,text,text,text)`, and it refuses
   `wrong_command_type` for anything that is not a `stop` (read from the applied
   foundation file; the production body was not re-read today). A Start command
   can only ever be `pending → sent → timed_out` today. The Start half of any
   interface is therefore **specification only** (see DR-7).

---

## 1. What a device can reach today

The honest answer to "call today, or after deployment": **today, nothing.** Not
"a limited path" — no path.

| Route a device could try | Reality on production today (VERIFIED unless marked) | Result |
| --- | --- | --- |
| `INSERT` into `incubation_sensor_readings` with the anon key | No reading-writer RPC is known; a client `INSERT` grant on this table is **NOT VERIFIED** today (the app reads it, so some `authenticated` grant exists — see §7) | Not a device path either way; do not treat a missing grant as the only barrier |
| `INSERT` into legacy `sensor_readings` | Client INSERT path **CLOSED** by Stage C (VERIFIED) | Refused — this is why the supplied ESP32 cannot upload as it stands |
| `RPC incubation_claim_commands` with the anon key | `EXECUTE` granted only to `service_role` (VERIFIED) | Permission denied |
| `RPC incubation_request_stop` / `_request_start` with the anon key | Same — service-role only (VERIFIED) | Permission denied |
| `RPC` anything as a signed-in app user (`authenticated`) | `EXECUTE` revoked from `authenticated` (VERIFIED) | Permission denied |
| Read `device_commands` / `batch_stop_state` / `batch_events` | RLS enabled, zero table grants, and no client policy (VERIFIED) | Empty/denied |
| `POST /functions/v1/sensor-ingest` | Function **not deployed** (ATTRIBUTED — earlier review; this session deployed nothing and did not re-check) | 404 / no such function |
| `POST` to a command endpoint | Function has never existed anywhere | 404 |

Production catalog today: **16 public tables, 40 public routines, 13 policies**
(VERIFIED). Row counts: `trusted_devices` 0, `device_batch_links` 0,
`incubation_sensor_readings` 0, `ingest_nonces` 0 (VERIFIED). With no registered
device and no batch link, even a service-role call is refused
`device_not_registered` — fail-closed by design, and correct.

---

## 2. Target architecture

```text
  Uno (local control loop, autonomous)
    |  UART, 9600 8N1, ASCII lines, unsafe if blocking
    v
  ESP32  ── HTTPS (verified TLS, per-device credential) ──┐
                                                          v
                                        Edge Function  (holds service_role key,
                                        per-device auth)  authenticates, then calls
                                                          one service-role routine
                                                                  |
                                                                  v
                                                    Postgres RPC (service-role only)
                                                                  |
                                          device_commands / batch_stop_state /
                                          batch_events / incubation_sensor_readings
```

**Why direct PostgREST calls from the board are wrong here** — four independent
reasons, each sufficient:

1. **Privilege.** The routines are `service_role`-only by design and by test.
   Handing that key to a board means one extracted flash image grants full
   database access to whoever reads it.
2. **Identity.** A publishable/anon key identifies nobody. `trusted_devices.id`
   must come from an authenticated device, never from a body field. The current
   firmware's global key is exactly the documented limitation (ATTRIBUTED).
3. **Atomicity and ordering.** Authorization + nonce consumption + insert are
   three PostgREST calls in the current candidate, not one transaction
   (ATTRIBUTED; the file itself records this as an open limitation). A revocation
   committed mid-flight can still be followed by a stored reading.
4. **Truthfulness.** The server must be able to reject malformed, out-of-envelope
   or unattributable reports *before* they become rows. PostgREST would expose the
   table, not the policy.

---

## 3. Proposed endpoints

Everything on this page is **PROPOSED**. Path names for the command endpoints are
invented for discussion (DR-6). `sensor-ingest` is the name used by the existing
undeployed candidate; it is still not deployed.

### 3.1 Headers (all three endpoints)

| Header | Value | Status |
| --- | --- | --- |
| `Authorization` | `Bearer <publishable/anon key>` — platform transport only, confers no DB privilege | As in candidate (ATTRIBUTED) |
| `X-Device-Token` | **per-device bearer token**, 64 lowercase hex, held in the board's NVS; the server compares `sha256(token)` (hex) against `trusted_devices.hardware_key_hash` | **DECIDED 2026-12-08 (DR-1)** — replaces the single global `HARDWARE_INGEST_KEY` |
| `X-Device-Id` | external device name, `^[A-Za-z0-9_-]{1,128}$`, maps server-side to `trusted_devices.device_id` (text) → `id` (uuid) | Required; identity is resolved from it, never from the body. Internal UUID never on the board |
| `X-Request-Nonce` | lowercase hex, **fresh random 32 chars on every attempt** | Required; stored in `ingest_nonces` |
| `X-Request-Timestamp` | UTC ISO-8601 `YYYY-MM-DDTHH:mm:ss.sssZ`, within ±15 min | **Still required (DR-4)** — **SNTP sync before upload is mandatory**; if the clock is untrusted, do not upload with a fabricated timestamp |
| `X-Request-Signature` | — | **REMOVED / SUPERSEDED (DR-2, decided 2026-12-08)** — no HMAC; do not implement |
| `Content-Type` | `application/json; charset=utf-8` | Proposed |

**Decision (2026-12-08): per-device bearer token over verified TLS; HMAC/global key
dropped; SNTP required; token stored in NVS and hashed server-side.**

Historical, superseded — recorded so the earlier candidate is not re-implemented:
`signingInput = lp(timestamp) + "|" + lp(nonce) + "|" + lp(deviceId) + "|" + lp(bodySha256Hex)`,
where `lp(s) = utf8ByteLength(s) + ":" + s` (candidate `Downloads\index (1).ts:32–49`).
The ESP32 does have mbedTLS HMAC-SHA256 available; HMAC was dropped because a
per-device bearer token already binds the request to one registered device, and
because a signature over a server-checked timestamp could not be produced by a
board whose clock is untrusted (DR-4). The timestamp header survives, with SNTP as
its prerequisite.

### 3.2 Claim pending commands

| Item | Proposed value |
| --- | --- |
| Method / path | `POST /functions/v1/device-commands/claim` |
| Backing routine | `incubation_claim_commands(uuid, integer)` — exists, service-role only (VERIFIED) |
| Request | `{"schema_version":1,"firmware_version":"uno-0.1.0+esp32-0.1.0","max_commands":10}` — integer `1..100`, default 10 |
| Field mapping (Edge Function → routine) | `max_commands` → positional **`p_limit`** (the routine has no `max_commands` parameter). `schema_version` is validated by the function and **not passed**. `firmware_version` is **dropped** — the claim routine does not accept it; if it is needed for audit, the Edge Function must record it separately. `device_id` is taken from the authenticated credential, **never** from the body. Calling `incubation_claim_commands` directly from the device is not possible (service-role only) and would fail on these names |
| Response `200` | `{"api_version":1,"device_id":"...","claimed_count":n,"commands":[{"command_id":"<uuid>","session_id":7,"command_type":"start\|stop","state":"sent","created_at":"...","attempt":1,"step_attempt":1,"attempts":1,"dispatched_at":"...","payload":{...}}]}` |
| Field mapping (routine → response) | The routine returns the row with **`attempts`** (plural, incremented per claim) and `dispatched_at`. It does **not** return `attempt`, `step_attempt` or `api_version`; those are Edge Function additions for the firmware's convenience. A device reading `attempt` from a direct call would find nothing — use `attempts` |
| Response `200`, nothing pending | `{"api_version":1,"claimed_count":0,"commands":[]}` — shape is **DECISION REQUIRED (DR-12)** (204 vs 200-empty) |
| Errors | `401` bad credential · `403` device disabled · `400 invalid_limit` · `503` backend unavailable |
| Idempotency | **Not** idempotent by design: each claim bumps `attempts` and stamps `dispatched_at`. A re-claim of the same `command_id` is only legitimate after an explicit timeout — lease/redelivery is **DECISION REQUIRED (DR-9 / D-04)** |
| Timeout | Poll interval and claim lease: **DECISION REQUIRED (DR-8 / C15)** |

A claim is **not** hardware receipt. `sent` means a dispatcher took the row.

### 3.3 Report Start result / Stop result

One path, two command types — but only one of them can be honoured today.

| Item | Proposed value |
| --- | --- |
| Method / path | `POST /functions/v1/device-commands/result` |
| Backing routine | **Stop:** `incubation_record_stop_result(bigint,uuid,text,text,text)` — exists (VERIFIED). **Start:** no routine exists; it refuses `wrong_command_type` — **DECISION REQUIRED (DR-7)** |
| Request (stop) | `{"schema_version":1,"session_id":7,"command_id":"<uuid>","outcome":"confirmed\|rejected\|failed\|timed_out","device_state":"stopped\|idle\|running\|starting\|fault\|unknown","error_code":"RANGE","error_text":"<token, ≤500 chars>"}` |
| Field mapping (Edge Function → routine) | `session_id`, `command_id`, `outcome` and `device_state` map to `p_session_id`, `p_command_id`, `p_outcome`, `p_device_state`. **`error_code` is dropped** — the routine has no such parameter; the Edge Function must fold it into `error_text` (e.g. `RANGE: <text>`) or log it separately. `schema_version` is validated and not passed |
| Request (start) | Same shape. **Cannot be accepted today.** Do not implement it by writing `confirmed` from an unverified report |
| Response `200` | `{"api_version":1,"command_id":"...","session_id":7,"command_state":"confirmed","stop_status":"confirmed","stop_confirmed":true,"device_state":"stopped","replayed":false}` — keys mirror the routine's return object |
| Errors | `404 command_not_found` · `409 command_session_mismatch` / `conflicting_device_report` / `command_already_terminal` · `422 unattributable_confirmation` (outcome `confirmed` with device_state not `stopped\|idle`) · `422 contradictory_device_state` (`running\|starting` with a non-confirmed outcome) · `400 invalid_outcome` |
| Idempotency | Keyed on `command_id` + outcome. Duplicate confirmation returns `replayed: true` and keeps the original evidence. Any later report against a `confirmed` row is refused, not overwritten |
| Timeout | After the reply window with no answer: an **explicit** timeout call, never automatic. Values **DECISION REQUIRED (DR-8 / D-05, C15)** |

`confirmed` is the only value that proves the unit stopped, and only this routine
writes it (trigger + constraint enforce it). An ACK is not "running"; a saved row
is not "started".

### 3.4 Upload a batch-scoped reading

| Item | Proposed value |
| --- | --- |
| Method / path | `POST /functions/v1/sensor-ingest` (candidate name; **not deployed**) |
| Backing path | service-role `INSERT` into `incubation_sensor_readings`. **No reading-writer routine is among the applied foundation's routines** (VERIFIED); whether a separate ingestion RPC exists among the other production routines is **NOT VERIFIED** |
| Request | See §4 for every field |
| Response `201` | `{"api_version":1,"accepted":true,"sample_id":"3A5F-0000002A","reading_id":123}` |
| Response `200` duplicate | `{"api_version":1,"accepted":true,"already_stored":true,"sample_id":"...","reading_id":123}` |
| Response `409` | `{"api_version":1,"error":{"code":"CONFLICT","message":"Sample ID already exists with different content."}}` |
| Error shape | `{"api_version":1,"error":{"code":"...","message":"..."}}` — never a stack trace or credential |
| Codes | `400 INVALID_REQUEST` / `REPLAY_DETECTED` · `401 AUTHENTICATION_REQUIRED` · `403 FORBIDDEN` (device not linked to that batch) · `413 LIMIT_EXCEEDED` · `429 RATE_LIMITED` · `500 COMMIT_FAILED` · `503 SERVICE_UNAVAILABLE` / `COMMIT_UNKNOWN` |
| Idempotency | `sample_id` is created **at acquisition** and reused byte-identically on retry. `UNIQUE (device_id, sample_id)` is the guard. Same content → `200`; different content → `409` and a local conflict counter — never a new id |
| Retry rule | Every retry uses a **fresh nonce and fresh timestamp** and the **same** `sample_id` and token. A consumed nonce with no stored row requires a new nonce |
| Timeouts | HTTP timeout, retry cap, queue depth and drop accounting: **DECISION REQUIRED (DR-11, DR-8)**. Queue is one overwriteable RAM slot today (ATTRIBUTED) |

---

## 4. Reading upload → real production columns

Columns below are **VERIFIED present** on production `incubation_sensor_readings`
(today, by name): `id, session_id, device_id, sample_id, temperature_c,
humidity_percent, temperature_status, humidity_status, measured_at,
clock_status, firmware_version, received_at`.
Types/nulls/constraints in the second table are **ATTRIBUTED** to the 2026-12-07
read-only catalog snapshot; not re-read today.

### 4.1 Who supplies what

| Column | Supplied by | JSON field | Rule |
| --- | --- | --- | --- |
| `id` | **server** (identity) | — | never sent by the board |
| `session_id` | server, from validated body | `batch_id` (**decimal string**, never "latest Active") | batch must exist and be linked to this device |
| `device_id` | **server**, resolved from `X-Device-Id` | — (header only) | body never carries the internal UUID |
| `sample_id` | **device**, at acquisition | `sample_id` | The two-part `BBBB-SSSSSSSS` form (boot id + sample counter) is a **contract convention, not validation** — the candidate backend only enforces `[A-Za-z0-9_-]{1,128}`. Staying within that alphabet and keeping the two-part shape is required for interoperability and diagnosis, but nothing rejects `ABCDEFGH` today. The id must stay stable across retries, 1–128 chars |
| `temperature_c` | device | `temperature_c` (number or null) | `null` unless `temperature_status = "valid"`; `0` is a value, not "missing" |
| `humidity_percent` | device | `humidity_percent` (number or null) | same rule |
| `temperature_status` | device | `temperature_status` | `valid \| fault \| unavailable`; a missing field must be `unavailable`, never `fault` |
| `humidity_status` | device | `humidity_status` | same |
| `measured_at` | **device**, only with a trusted clock | `measured_at` (ISO-8601 UTC or null) | `null` when the clock is not trusted. **Never** reconstructed |
| `clock_status` | device | `clock_status` | `synced \| unsynced \| unknown` |
| `firmware_version` | device | `firmware_version` | required, ≤ 64 chars, `uno-…+esp32-…` |
| `received_at` | **server** (`now()`) | — | server-assigned; never accepted from the client |

Correlation fields the contract also carries (`boot_id`, `sequence`,
`last_command_id`) are **not stored** by this table. That is acceptable only
because `sample_id` already embeds boot + sequence; keep them in the envelope if
gap diagnosis matters, and do not assume they persist.

### 4.2 Constraints the device must satisfy (ATTRIBUTED)

`session_id` → `incubator_sessions(id)` · `device_id` → `trusted_devices(id)` ·
`UNIQUE (device_id, sample_id)` · `temperature_status`, `humidity_status` ∈
`valid|fault|unavailable` · `clock_status` ∈ `synced|unsynced|unknown` ·
value present ⇔ that channel is `valid` (with numeric ranges 0–100 for humidity
and NaN/Inf rejection) · `sample_id` length 1–128 · `firmware_version` ≤ 64 or
null.

### 4.3 `received_at` is not acquisition time

> `received_at` is when the server stored the row. It is not when the sensor was
> read. If `measured_at` is null, the acquisition instant is **unknown** — not
> equal to `received_at`, not "a few seconds earlier", not the app-open time.

The app must render the four distinct states (no row / row with null
`measured_at` / stale row / `fault` status) and never promote a receipt time into
a measurement time. "No reading arrived" is a delivery fact, not a sensor fault.

---

## 5. Start/Stop states the firmware must respect

From the applied foundation (VERIFIED: the states exist in the constraint and the
transition trigger).

### 5.1 `device_commands.state`

| State | Exact meaning | Firmware consequence |
| --- | --- | --- |
| `pending` | Request recorded. Nothing claimed, nothing sent. | Board knows nothing yet |
| `sent` | **A dispatcher claimed it.** A frame *may* have left; nothing is proven. | Must not be reported to a farmer as "running"/"stopped" |
| `confirmed` | Only from an **attributable device report**; for Stop, `device_state ∈ {stopped, idle}` | The only state that proves an outcome. Terminal |
| `rejected` | Device explicitly refused; nothing applied | Terminal for that attempt |
| `failed` | Proven not applied, or a stop whose outcome is not confirmed | Terminal |
| `timed_out` | No reply in the agreed window. **Outcome unknown.** | No automatic retry; a retry is a new command with a new key |

Allowed transitions: `pending → sent|confirmed|failed|timed_out|rejected`;
`sent → confirmed|failed|timed_out|rejected`; `timed_out → confirmed|failed`;
`confirmed|failed|rejected` frozen. Insert must be `pending`; identity and payload
are immutable.

### 5.2 `batch_stop_state.stop_status`

`not_required → pending|failed`; `pending → sent|failed|confirmed`;
`sent → confirmed|failed`; `failed → pending|confirmed`; `confirmed` terminal.

### 5.3 Three sentences that must survive into firmware and UI

1. **`sent` means a dispatcher claimed the row, not that a board received
   anything.**
2. **Only an attributable device report may set `confirmed`.** No timer, no ACK,
   no upload, no UI action may.
3. **A saved batch is not a running machine.** `incubator_sessions.status`
   (`Active`/`Completed`) is record lifecycle; `batch_stop_state.stop_status` is
   physical truth. They are deliberately different tables so they cannot be
   conflated — keep them separate in every frame, log line and screen.

Also: Stop is allowed while a Start outcome is unknown; a Start is refused while
any command for that device is `pending`/`sent`, while the batch already has a
Start, while any batch's Stop is unresolved (global scope, D-02), and while the
device is not linked (D-03).

---

## 6. Firmware task list for Ally

This is **not** a re-review. Ally's review is done and accepted as evidence, and
the following are recorded as settled, not to be re-argued:

- **Uno `arduino-fixed.ino`, SHA-256 `f52a5000c18a8eede82bf6f0affa6ebef07efc529f81b9b4b02cceef7b3be36`, fixes the heater-on-sensor-fault defect in source** — heater now OFF on sensor failure, humidifier humidity-feedback controlled, starts OFF. Source-level fix; not yet proven on hardware, and not yet confirmed flashed.
- **There is no automatic egg turning** in any supplied build. The servo attaches and parks; nothing moves it. No completed-turn evidence exists, so no completed turn may be displayed.
- **There is no command channel** in the supplied firmware: no listener, no polling, no acknowledgement, no batch/session awareness. Heat and humidity start automatically at power-on.
- The remaining latent findings (fan pulsed ON+OFF in one call, TLS `setInsecure()`, embedded credentials, single overwriteable RAM retry slot, stale threshold comments) are already recorded in `2026-12-08-flashed-firmware-review.md` and need no new report.

"Next test" = bench bring-up, **no eggs, heater load disconnected or on a dummy
load, Start disabled in the app**. If the plan energizes the heater or connects
eggs, **every NON-BLOCKING item becomes BLOCKING.**

| ID | Task | Next test | Powered/egg Start |
| --- | --- | --- | --- |
| F1 | Per-device credential + verified TLS (no global key, no `setInsecure`) | BLOCKING (nothing can authenticate without it) | BLOCKING |
| F2 | Ship a way to produce `X-Request-Timestamp` that survives the server's skew check — or get the skew rule changed (DR-4) | BLOCKING | BLOCKING |
| F3 | ESP32 claim loop: bounded poll, forward the frame **verbatim**, dedupe on `command_id`, relay reply verbatim, never re-serialize | BLOCKING | BLOCKING |
| F4 | Uno bounded parser: length, CRC, version, token count, command identity, session, species, ranges, hash, turning, sensor, clock — atomic apply, no partial settings | BLOCKING | BLOCKING |
| F5 | Uno reply on every Start attempt: applied / rejected-with-code, inside the reply window; persist `{boot, sid, st, cmd, hash}` with magic+CRC; after reset report unknown, never assume | BLOCKING | BLOCKING |
| F6 | Reading envelope per §4: `batch_id` as decimal string, acquisition-time `sample_id`, explicit `valid/fault/unavailable`, `-`/null for unknown, `clock_status`, `firmware_version`; **emit faults instead of suppressing them** | BLOCKING | BLOCKING |
| F7 | Remove the legacy `{"t1","h1"}` → `sensor_readings` path from the production path (one format, not two) | BLOCKING | BLOCKING |
| F8 | Non-blocking networking: no `while` wait on Wi-Fi/HTTP inside the UART path; bound every read | BLOCKING | BLOCKING |
| F9 | Safe boot order: relays OFF before `pinMode(OUTPUT)`, no humidifier before a valid reading, no servo motion at boot, explicit not-ready until initialized | BLOCKING | BLOCKING |
| F10 | Bounded durable queue with visible drop/gap accounting; same `sample_id` on retry | NON-BLOCKING | BLOCKING |
| F11 | Automatic turning with a reviewed schedule, bounded movement, lockdown stop and restart rule — or an explicit "turning disabled" report | NON-BLOCKING | BLOCKING |
| F12 | Turn feedback (endstop/current/time) or an explicit "commanded, unverified" state | NON-BLOCKING | BLOCKING |
| F13 | Supply build identity: board/core/library versions, full compile log, source hash, which image is on which board | NON-BLOCKING | BLOCKING |
| F14 | Independent over-temperature cutout (hardware, not firmware) | BLOCKING if the heater is energized | BLOCKING |

Not Ally's items, listed so nobody waits on the wrong person: `start_requests`,
ownership row, per-session settings snapshot, dispatch outbox, a Start-result
routine, atomic ingest, batch-scoped read policy, app state UI, retry gate.

---

## 7. Deployment truth table

| Object / capability | On production (MAIN) | On TEST | Verified by whom / when | What a device can do with it |
| --- | --- | --- | --- | --- |
| `device_commands`, `batch_stop_state`, `batch_events` | **Present**, RLS enabled, **zero** table grants to `anon`/`authenticated`/`service_role` — VERIFIED | **UNKNOWN** (not inspected; session rule: do not apply there) | This session, 2026-12-08, read-only catalog | Nothing directly |
| 8 callable `incubation_*` routines | **Present**, `EXECUTE` service-role only — VERIFIED | UNKNOWN | This session, 2026-12-08 | Nothing directly (no key, no route) |
| Routine **bodies** = reviewed draft bytes | **NOT VERIFIED** (existence and grants verified; bodies not re-read) | UNKNOWN | — | — |
| `incubation_sensor_readings` | **Present** (12 columns verified today), **0 rows** — VERIFIED. Grants/constraints today: **NOT VERIFIED** | UNKNOWN | This session (presence/count); 2026-12-07 snapshot (constraints, ATTRIBUTED) | Nothing: no device-reachable route and no client write path identified |
| `trusted_devices`, `device_batch_links`, `ingest_nonces` | **Present, 0 rows** — VERIFIED | UNKNOWN | This session | Nothing to bind to; every Start refused `device_not_registered` |
| Legacy `sensor_readings` | Present, **40 rows**, client INSERT **closed** — VERIFIED | UNKNOWN | This session | Cannot write; must not be reopened |
| `sensor-ingest` Edge Function | **Not deployed** — ATTRIBUTED (earlier review); this session deployed nothing and did not re-check | UNKNOWN | Earlier review, 2026-12-07 | Would 404 |
| Command claim/result Edge Function | **Does not exist anywhere** | — | This document | Would 404 |
| Dispatcher / listener | **None** | None | Applied draft states this; verified that `claim` only marks rows | No frame can reach a board |
| Batch 5 row | `Chicken / 6 / 4 / Completed / 2026-10-26 → 2026-11-18`, owner-claimed — VERIFIED; id 4 absent — VERIFIED | UNKNOWN | This session | Must never be restarted or re-registered |
| Which firmware is flashed on each board | **UNKNOWN** | — | Ally's open question | Unknown capability; do not infer |

---

## 8. Status

Updated from `SESSION_TASK_STATE_2026-12-08.md`. Two of that file's entries are
superseded by what happened today (Start/Stop applied, not failed; the APK exists
as build 3, not "NOT RUN") and one row is added for the audit fixes. Each change
is marked where it appears.

| Task | Status | Owner | Blocked by | Next step |
| --- | --- | --- | --- | --- |
| Stage C schema (ownership, sharing RPCs, scoped policies, revokes) | **APPLIED to MAIN**, verified | Kath (approved) | — | Verify only; do not re-run |
| Batch 5 → owner account | **APPLIED**, verified | coordinator session | — | Do not re-run |
| Start/Stop foundation (3 tables, 8 callable routines, triggers) | **APPLIED to MAIN 2026-12-08** — supersedes "APPLY FAILED (paste truncation)"; 16 tables / 40 routines / 13 policies, service-role only | coordinator session | — | Verify only; do not re-apply |
| Device-facing interface (this document) | **DRAFT**, 12 open decisions (DR-1/DR-2 decided 2026-12-08) | this session → owners | DR-3…DR-14 unanswered | Owners answer the remaining DR table |
| App diff audit (6 findings) | **FIXED locally** — 5 narrow fixes applied; full suite not run; nothing committed/built | app lane | — | Full test suite, then rebuild |
| APK v3 (build 3 / versionCode 4) | **BUILT** as partial-testing build; **rebuild pending** after the audit fixes | coordinator | Audit fixes not yet in a build | Rebuild, verify, deliver |
| Cloud live monitoring (app) | DONE locally; no reading exists to display | app lane | 0 rows in the reading table | Rebuild APK |
| Invitation Accept + pending list (app) | DONE locally; hosted round trip NOT RUN | app lane | — | Rebuild APK |
| Owner-ID redaction (app) | DONE locally; hosted payload shape NOT RUN | app lane | — | Rebuild APK |
| Auth screen / red Sign out / confirm-password eye | DONE locally | app lane | — | Rebuild APK |
| Launcher name + icon | DONE locally | app lane | — | Rebuild APK |
| Quail preset 17 → 18 | APPLIED, verified | Kath | — | Do not "fix" back |
| Pre-change backup + restore proof | DONE for data + accounts, limited | coordinator | No password hashes; not disaster recovery | Treat as data rollback only |
| Start/settings wire contract v0.1 | DONE (draft), 19 DECISION REQUIRED | this session | Owner answers | Ally + owners answer C1–C19 |
| Firmware: listener, ACK, state report, turning, fault path | **NOT STARTED** | Ally | Contract answers + a deployed device route | Begin F1–F9 |
| Real device upload path (`sensor-ingest`) | **NOT DEPLOYED** | backend | Per-device credentials, atomic ingest, executable tests | Authorize deploy separately |
| Physical-incubator reservation / `start_requests` / dispatch outbox | NOT STARTED | backend | D-02, D-04, D-05, D-08; plan D1 | After a listener exists |
| Start-result recording routine | **DOES NOT EXIST** | backend | DR-7 | Design with the same evidence rules as stop |
| Cha v1.1 reconciliation reply | DONE, **NOT SENT** | this session | — | Kath forwards |

---

## 9. Decisions required (no value invented)

Each maps to an existing open item; none is a new request to re-decide something
already answered.

| ID | Decision | Owner | Blocks |
| --- | --- | --- | --- |
| DR-1 | Per-device credential, or the current single global `HARDWARE_INGEST_KEY`? — **DECIDED 2026-12-08** (sent to Ally): per-device bearer token in `X-Device-Token` (64 lowercase hex) over verified TLS, stored in the board's NVS and server-side only as `sha256(token)` hex in `trusted_devices.hardware_key_hash`. The global key is dropped | Kath + Ally | F1 and all three endpoints, until firmware and the Edge Function implement it |
| DR-2 | Adopt `HMAC-SHA256` over the four length-prefixed parts (timestamp, nonce, device id, body hash) as the device signature? — **DECIDED 2026-12-08: no.** `X-Request-Signature`/HMAC is dropped and superseded by the DR-1 token; do not implement the signing input | Kath + Ally | header spec — closed; no signature header |
| DR-3 | `schema_version` is a **string** `"1"` in the contract but a **number** `1` in the candidate function, which rejects the string. Pick one — already resolved in the code: use the number `1`; the string form is not accepted | Kath + Ally | every request body |
| DR-4 | How does a board with an untrusted clock produce an `X-Request-Timestamp` inside the skew window? (C18) | Ally + Kath | F2, and therefore everything |
| DR-5 | Accept ±15 min skew, 5-min future allowance, no maximum sample age, 8 KB body cap, rate limits as implemented? (ally review says none is agreed) | Kath + Ally | replay policy |
| DR-6 | Endpoint names/paths for claim and result (this document's names are invented) | Kath | implementation |
| DR-7 | **Which routine records a Start result?** None exists; `incubation_record_stop_result` refuses non-stop commands. Start is currently limited to `pending → sent → timed_out` | Kath + Cha | the entire Start half |
| DR-8 | `T_claim` poll interval, `T_reply`, `T_dispatch`, `T_state`, HTTP request timeout (C15, C17, D-05) | Ally + Kath | retry, UI honesty |
| DR-9 | Command delivery model (HTTPS poll vs MQTT/WebSocket) and claim lease/redelivery (D-04) | Kath + Ally | dispatcher |
| DR-10 | Settings envelope and wire frame: may the ESP32 forward the 14-token `START` line, and is `settings_hash` CRC-32 or cryptographic? (C8–C12, C16, D-09) | Ally + Kath | F4/F5 |
| DR-11 | Queue depth, retry cap, drop accounting, and what the board does when full | Ally | F10 |
| DR-12 | Empty claim response: `200 {"claimed_count":0}` or `204` | Kath | client parsing |
| DR-13 | Late evidence: may a `timed_out` command still be confirmed, and within what age? (D-10) | Kath + Ally | result endpoint |
| DR-14 | Does a reading upload require a non-revoked `device_batch_links` row (implemented) or may a registered device report for any batch? (D-03) | Kath + Ally | first bench reading |

### Unknown / not verified

- Entire `smarthatch-test` state — **UNKNOWN** (not inspected today; session rule is not to apply this workstream there).
- Presence of any Edge Function on production — **ATTRIBUTED**, not re-verified today.
- Grants, policies and constraint text on `incubation_sensor_readings` **today** — **NOT VERIFIED** (constraints quoted from the 2026-12-07 snapshot).
- Production routine bodies equal the reviewed draft — **NOT VERIFIED**.
- Which firmware image is flashed on either board, and whether `f52a5000…` has been flashed — **UNKNOWN**.
- Whether any behaviour described here works under concurrency, replay or reboot — **NOT VERIFIED**; no function, endpoint or database test was executed.
- Whether any production routine outside the applied foundation writes readings — **NOT VERIFIED** (only the foundation's own routine list was read).
- Names of the five Stage C tables implied by 16 = 8 pre-existing + 3 new — **NOT RE-READ today**.

---

## 10. Already done — do not redo

- Do not re-apply Stage C, the batch-5 claim, or the Start/Stop foundation.
- Do not re-run or "clean up" `sensor_readings`; its client path is closed on purpose.
- Do not re-claim, edit, restart or re-register batch 5; do not recreate id 4.
- Do not re-do Ally's capability review, and do not re-flag the heater-on-fault defect in `f52a5000…` — it is fixed in source. Do not re-report the old `index.ts` `ReferenceError` either; it is fixed in `index (1).ts`.
- Do not re-derive "no automatic turning" / "no command channel"; both are established and restated once in §6.
- Do not rewrite `START_SETTINGS_CONTRACT_v0.1_2026-12-07.md`; answer its C1–C19 and this document's DRs.
- Do not re-open legacy `sensor_readings` INSERT to accommodate the old firmware.
- Do not enable Start in the app, expose any `incubation_*` routine to a client role, or grant a table ACL to make a device work.
- Do not invent a Start-result routine, an endpoint name, a timeout value, a credential scheme or a freshness window to fill a gap above.
- Do not put a service-role key in either board, in this document, or in any handoff.
- Do not treat this document, a green UI state, an ACK, a stored row or a `sent` command as evidence that hardware ran.
