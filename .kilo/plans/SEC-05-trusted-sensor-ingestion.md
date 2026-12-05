# SEC-05 — Trusted Sensor Ingestion (INTEGRATION READINESS REVIEW)

## Conclusion: NOT READY FOR INTEGRATION PLANNING

The Edge Function and migration are local drafts. Multiple unresolved dependencies and compatibility gaps block integration planning. No source, migration, hosted database, Edge Function, secret, or firmware change has been made or verified.

---

## 1. Gateway JWT configuration findings

`supabase/config.toml`:
- `[edge_runtime]` is `enabled = true` (line 59).
- **No `[functions]` section exists** — there is no `verify_jwt` setting for `sensor-ingest` or any Edge Function.
- No explicit per-function JWT verification is configured. Supabase Edge Functions without `verify_jwt = true` do not enforce platform-level JWT; the function must perform its own authentication.
- The Edge Function implementation does **not** read or validate the `Authorization` header at all — it relies solely on `X-Hardware-Key`.
- Documentation claims `Authorization: Bearer <SUPABASE_ANON_KEY>` is part of the invocation ("platform transport only"), but the implementation ignores it. **Mismatch between docs and code.**

## 2. Edge Function invocation requirements (`supabase/functions/sensor-ingest/index.ts`)

Required headers:
- `X-Hardware-Key: <HARDWARE_INGEST_KEY>` — shared secret, validated via `timingReducedEqual` (not formally constant-time, documented).
- `X-Device-Id: <deviceId>` — `^[A-Za-z0-9_-]{1,128}$`, bound into HMAC signature.
- `X-Request-Nonce: <nonce>` — hex, 8–64 chars.
- `X-Request-Timestamp: <ISO-8601 UTC, milliseconds, Z suffix>` — `YYYY-MM-DDTHH:mm:ss.sssZ`, within ±15 min of server time.
- `X-Request-Signature: <signature hex>` — HMAC-SHA256 over length-prefixed signing input: `${ts.len}:${ts}|${nonce.len}:${nonce}|${dev.len}:${dev}|${hash.len}:${hash}`.
- `Authorization: Bearer <anon-key>` — documented but **not validated** by the function.

Required payload (JSON):
- `current_temperature`: number, −20..60
- `current_humidity`: number, 0..100
- `recorded_at`: ISO-8601 UTC, up to 24 h past / 5 min future

Body limit: 8 KiB, enforced during stream read. Invalid UTF-8 → sanitized 400.

Auth flow:
1. `X-Hardware-Key` validated (401 if missing/wrong).
2. Body read and bounded (413 if too large, 400 if invalid UTF-8/JSON).
3. Signed headers validated for format (400).
4. Timestamp freshness checked (400).
5. HMAC verified **before** nonce recording (401 if invalid).
6. Nonce recorded, scoped to (deviceId, nonce) — best-effort, in-memory, non-durable.
7. Payload validated (400).
8. `recorded_at` age checked (400).
9. Rate limit checked (429).
10. `service_role` INSERT into `sensor_readings` (`current_temperature`, `current_humidity`, `recorded_at` only; `id` DB-generated).

Limitations documented: no exactly-once delivery, nonce/rate-limit caches are in-memory and non-durable, `device_id` not persisted (no column on `sensor_readings`).

## 3. Migration impact and unresolved assumptions

`supabase/migrations/20261202000000_sec05_trusted_sensor_ingestion.sql` (PENDING, not applied):

Forward changes:
- `DROP POLICY IF EXISTS "Anyone can insert sensor readings"` on `public.sensor_readings` (removes `WITH CHECK (true)` INSERT policy at remote_schema.sql:174).
- `REVOKE INSERT, DELETE, TRUNCATE ON TABLE public.sensor_readings FROM anon, authenticated`.
- `SELECT` left intact for `getLatestReading()`.

Preconditions assumed (not verified against live DB):
- Policy `"Anyone can insert sensor readings"` exists (confirmed in remote_schema.sql:174 by file read).
- `anon`/`authenticated` hold INSERT/DELETE/TRUNCATE grants (confirmed via GRANT ALL at remote_schema.sql:440–448 by file read).
- `service_role` can INSERT (confirmed via GRANT ALL at remote_schema.sql:442 by file read).
- `has_table_privilege()` pre/post checks verify state but do not enforce it.

Impact on existing ESP32 behavior:
- The ESP32 currently submits readings **directly** to `POST /rest/v1/sensor_readings` using the Supabase **anon key** with `client.setInsecure()` (per prior context). After this migration applies, that direct INSERT path is **revoked at both RLS and grant level** — the ESP32 can no longer write to `sensor_readings` until the Edge Function is deployed and the firmware is updated to use it. **This is an intentional breaking change; it must be coordinated with firmware deployment.**

Unresolved assumptions:
- Migration does NOT create `trusted_devices` table, `device_id` column on `sensor_readings`, or `ingest_nonces` table — documented as follow-ups.
- No verification that the live MAIN/TEST catalog matches the migration file (no SQL execution permitted in this review).

## 4. Firmware-to-function compatibility gaps

ESP32 firmware:
- **Not present in the repository.** No `.ino`, `.cpp`, `.h`, or PlatformIO project files for ESP32 were found (glob `**/*esp32*`, `**/*.ino`, `**/*.cpp`, `**/*.h` returned only Arduino Uno sketches and Flutter/Windows files).
- Current behavior (from prior context): ESP32 sends readings directly to Supabase REST `/rest/v1/sensor_readings` using the anon key with `client.setInsecure()` (TLS verification disabled).
- The ESP32 does **not** currently compute HMAC-SHA256, manage nonces, or generate ISO-8601 timestamps with milliseconds — significant firmware work required.

Arduino Uno (in repo, NOT the ingestion path):
- `arduino/SmartHatch_Uno/SmartHatch_Uno.ino` and `arduino/SmartHatch_Combined/SmartHatch_Combined.ino` communicate over **USB serial at 9600 baud** to the Flutter desktop app only. They do **not** contact Supabase.
- Telemetry is emitted as JSON lines over serial (`{"type":"telemetry",...}`), not HTTP.
- The Flutter app reads `sensor_readings` via `getLatestReading()` (SELECT only) — it never inserts.

Ally's required firmware changes (external to this repo, not made by this agent):
- Remove `client.setInsecure()`; use `WiFiClientSecure` with Supabase CA certificate (proper TLS verification).
- Change endpoint from direct `/rest/v1/sensor_readings` POST to `POST https://<project>.functions.supabase.co/sensor-ingest`.
- Add `Authorization: Bearer <anon-key>` header (platform transport; function does not validate it, but Supabase platform may require it).
- Add `X-Hardware-Key: <HARDWARE_INGEST_KEY>` header (never log/transmit).
- Add signed headers: `X-Device-Id`, `X-Request-Nonce`, `X-Request-Timestamp`, `X-Request-Signature` (HMAC-SHA256 over length-prefixed input).
- Implement client-side HMAC-SHA256 (ESP32 crypto library needed).
- Implement nonce generation (cryptographically random), timestamp generation, and body SHA-256.
- Add client-side payload validation (temp −20..60, humidity 0..100) before sending.
- Implement retry with exponential backoff for network/429/5xx; every retry uses fresh nonce/timestamp/signature.
- Implement bounded local spool for connectivity loss; flush on reconnect; drop oldest when full.
- Re-time or drop `recorded_at` values older than 24 h (rejected by function).
- **Critical gap:** The function authenticates `device_id` but cannot persist it — `sensor_readings` has no `device_id` column. Device attribution in the DB requires a separate migration (not created).

## 5. Prioritized remaining work and dependencies

### P0 — Require explicit user approval before any hosted change
1. **Approve migration `20261202000000_sec05_trusted_sensor_ingestion.sql`** for MAIN (`suopuhgtwyqkpupzvdng`) and/or TEST (`zbwntspdecngnicllwlw`). Blocks ESP32 direct-insert path — coordinate with firmware deployment to avoid ingestion downtime.
2. **Approve Edge Function deployment** of `supabase/functions/sensor-ingest/index.ts` to MAIN/TEST.
3. **Approve Edge Function secrets**: `HARDWARE_INGEST_KEY`, `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY` (server-side only, never in firmware).

### P1 — Database follow-ups (migrations, not created)
4. Add `device_id` column to `sensor_readings` (so authenticated device identity can be stored).
5. Create `trusted_devices` table + per-device secrets (to replace shared-key auth with per-device authentication).
6. Create `ingest_nonces` table (for durable nonce dedup / idempotency).

### P2 — Firmware (Ally, external repo)
7. Ally implements ESP32 changes listed in section 4.
8. Coordinate firmware deployment with migration application to avoid ingestion downtime.

### P3 — Verification (requires approved hosted TEST execution)
9. Valid hardware key + valid payload → 201, row visible in `sensor_readings`.
10. Anon key INSERT → rejected (RLS). Authenticated user INSERT → rejected (RLS).
11. Invalid payload → 400. Wrong hardware key → 401. Invalid signature → 401.
12. Replay (old `recorded_at`, reused nonce) → rejected.
13. `getLatestReading()` SELECT still returns rows (app read path unaffected).
14. Connectivity loss → ESP32 spools locally, flushes on reconnect.

### P4 — Configuration
15. Decide whether to add `verify_jwt = true` for `sensor-ingest` in `supabase/config.toml` (currently absent; function performs its own auth via `X-Hardware-Key`).

## 6. Open questions for the user

1. Should `verify_jwt` be enabled for `sensor-ingest` in `supabase/config.toml`, or is shared-key auth via `X-Hardware-Key` sufficient given the function is not publicly routable?
2. Should the migration be applied to TEST first, then MAIN, or both simultaneously?
3. Who owns the ESP32 firmware changes (Ally), and what is the timeline relative to migration deployment?

---

## Status summary

| Component | Status |
|-----------|--------|
| Edge Function `index.ts` | Local draft, not deployed, not tested (no Deno stack) |
| Migration `20261202000000_sec05_trusted_sensor_ingestion.sql` | Local draft, PENDING hosted apply |
| `verify_jwt` config | Absent — decision needed |
| ESP32 firmware | Not in repo; Ally-owned; major changes required |
| `device_id` column / `trusted_devices` / `ingest_nonces` | Not created; follow-up migrations needed |
| Tests | None executed |

**NOT READY FOR INTEGRATION PLANNING** until: migration approval, Edge Function deployment approval, secret configuration, Ally's firmware changes, and follow-up migrations are resolved.
