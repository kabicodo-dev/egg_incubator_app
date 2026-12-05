# SmartHatch Telemetry Backend Implementation Plan

**Branch:** `cha-branch2` (tracking `origin/cha-branch2`)  
**Author:** Cha (backend collaboration per 2026-12-03 handoff)  
**Status:** Draft — awaiting Kath alignment on telemetry contract before implementation  
**Constraint:** No database changes, deployment, credential rotation, or hardware flashing until Kath + Cha agree on the telemetry contract and explicit approval is given.

---

## Goal

Implement trusted, batch-scoped sensor ingestion for the SmartHatch incubator, per Kath's telemetry draft (2026-12-03-telemetry-draft-for-cha.md) and the team handoff (§5, §6, §8).

## Decisions Already Resolved

1. **Do not extend legacy `public.sensor_readings`** — it lacks device/batch identity, sample idempotency, measurement time vs. receipt time, and sensor fault status. Legacy table remains as read-only archive.
2. **New batch-scoped tables** — `trusted_devices`, `device_batch_links`, `incubation_sensor_readings`, `ingest_nonces`.
3. **RLS reuses SHARE-01 helpers** — `incubation_is_owner(session_id)` and `incubation_is_active_monitor(session_id)` for owner/monitor batch-scoped read access. No new auth logic.
4. **All client writes revoked on new tables** — Edge Function uses service_role for INSERT; clients get SELECT only.
5. **Edge Function stays server-side only** — `HARDWARE_INGEST_KEY`, `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY` are Deno secrets, never embedded in firmware/Flutter/repo.

## Open Questions (Require Kath Alignment Before Implementation)

| # | Question | Recommended Answer |
|---|----------|-------------------|
| Q1 | Batch-scoped new table vs. extending legacy `sensor_readings`? | **New table `incubation_sensor_readings`**; legacy stays read-only archive. |
| Q2 | `sample_id` format? | **`boot_id + counter`** (e.g., `a1b2c3d4-0042`). Ally must confirm boot ID persistence on ESP32. |
| Q3 | Implicit sensor-fault detection? | **Yes** — if no reading arrives within expected 30s interval, server marks channels `unavailable`. Current firmware skips upload on fault (no explicit fault flag). |
| Q4 | Update Flutter `getLatestReading()` to batch-scoped? | **Yes** — add `eq('session_id', ...)` filter; current global-latest query violates batch restriction. |
| Q5 | Edge Function `schema_version` validation? | **Yes** — reject unsupported versions instead of guessing. |

## Implementation Tasks (Ordered)

### Task 1: SQL Migration — New Batch-Scoped Ingestion Tables

**File:** `supabase/migrations/20261204000000_sec06_batch_scoped_sensor_readings.sql` (new, not yet created)

Create four tables with RLS and grants:

1. `public.trusted_devices` — hardware identity, enabled/disabled state, firmware version
2. `public.device_batch_links` — explicit device→batch authorization with revocation
3. `public.incubation_sensor_readings` — batch-scoped readings with `sample_id`, `measured_at`, `received_at`, status flags, firmware version, `UNIQUE(device_id, sample_id)`
4. `public.ingest_nonces` — durable nonce dedup (replaces Edge Function in-memory cache)

**Prerequisite:** SHARE-01 baseline (`20261107120000_shared_incubation_access.sql`) must exist on target environment. Migration includes a `$guard$` block that fails closed if SHARE-01 helpers are absent.

**Pre-checks (read-only):**
- Confirm `incubation_ownership`, `incubation_is_owner()`, `incubation_is_active_monitor()` exist
- Confirm no existing tables with these names conflict

**Forward:**
- CREATE TABLE statements with `IF NOT EXISTS`
- CREATE INDEX for session/device lookup patterns
- ENABLE ROW LEVEL SECURITY on all four tables
- CREATE POLICY statements for owner/monitor SELECT; `ingest_nonces` SELECT = false for clients
- REVOKE ALL from anon/authenticated; GRANT SELECT only; GRANT ALL to service_role

**Post-checks (read-only):**
- `has_table_privilege` checks confirm anon/authenticated hold no INSERT/UPDATE/DELETE on new tables
- `pg_policy` confirms RLS policies exist and reference `incubation_is_owner` / `incubation_is_active_monitor`

**Rollback:** Drop tables and policies in reverse order (manual, emergency only). Legacy `sensor_readings` unaffected.

---

### Task 2: Edge Function Update — Batch-Aware Ingestion

**File:** `supabase/functions/sensor-ingest/index.ts` (exists — update in place)

Changes needed:

1. **Add `schema_version` field** to `ReadingPayload` interface; reject unsupported versions
2. **Add `batch_id` field** to payload; validate against `device_batch_links` before INSERT
3. **Add `sample_id` field** to payload; enforce `UNIQUE(device_id, sample_id)` via insert error handling (return 409 CONFLICT on duplicate with different content, 200 OK on same content)
4. **Rename `current_temperature` → `temperature_c`**, `current_humidity → `humidity_percent`** in payload and INSERT
5. **Add `temperature_status`, `humidity_status`** fields (enum: valid/fault/unavailable)
6. **Add `measured_at`** (client-supplied, validated ISO-8601 UTC) and `received_at` (server-set via `now()`, not accepted from client)
7. **Add `clock_status`** and `firmware_version` fields
8. **Replace in-memory nonce dedup** with `ingest_nonces` table lookup (durable across restarts/instances)
9. **Replace in-memory rate limiting** — keep best-effort or move to database-backed if needed
10. **Device-to-batch authorization check**: query `device_batch_links` to confirm device is enabled and linked to the supplied `batch_id` with no revocation
11. **Error responses**: sanitized (no stack traces, no raw bodies, no credentials); add `CONFLICT` for sample_id mismatch, `FORBIDDEN` for unauthorized device/batch

**Not deployed yet** — requires Deno secrets (`HARDWARE_INGEST_KEY`, `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`) and hosted-database approval.

---

### Task 3: Flutter `getLatestReading()` — Batch-Scoped Read

**File:** `lib/services/supabase_service.dart` (exists — update `getLatestReading()` method)

Change from:
```dart
.from('sensor_readings')
.select('current_temperature, current_humidity')
.order('recorded_at', ascending: false)
.limit(1)
.maybeSingle()
```

To batch-scoped:
```dart
.from('incubation_sensor_readings')
.select('temperature_c, humidity_percent, temperature_status, humidity_status, measured_at, received_at, firmware_version')
.eq('session_id', sessionId)
.order('received_at', ascending: false)
.limit(1)
.maybeSingle()
```

**Required parameter:** Add `required int sessionId` to `getLatestReading()`.

**Callers to update:** Any screen calling `getLatestReading()` must pass the active batch session ID. Search for call sites.

**Constraint:** Do not move heater/fan/servo regulation into Flutter (handoff §4, line 102).

---

### Task 4: Test Plan (Local, No Deployment)

Test files to create (read-only validation where possible):

1. **Device authentication & authorization** — invalid key, unknown device, disabled device, unlinked device/batch, authorized device/batch
2. **Payload validation** — missing/unsupported schema_version, out-of-range values, invalid timestamps, missing fields
3. **Idempotency & duplicates** — same sample_id same content (200), same sample_id different content (409), nonce replay (400), response-lost retry (documented limitation)
4. **Batch-scoped RLS** — owner reads own batch, monitor reads invited batch, monitor reads non-invited batch (empty), unauthenticated (denied)
5. **Legacy data preservation** — `sensor_readings` intact, new writes go to `incubation_sensor_readings` only
6. **Edge Function prerequisites checklist** — Deno secrets set, tables applied, function deployed (not executed)

---

### Task 5: Message to Kath (Artifact 4)

Send the draft message aligning on telemetry contract, marking hardware-dependent fields "waiting for Ally", and listing the seven alignment questions (Q1–Q5 plus device provisioning and sample_id format).

---

## Rollback & Safety Boundaries

| Action | Status | Reason |
|--------|--------|--------|
| Apply migration to TEST | ❌ Blocked | Handoff: "No new hosted reads/writes, deployment... follows from this handoff" |
| Apply migration to MAIN | ❌ Blocked | MAIN not a target for TEST-only migrations; no hosted approval |
| Deploy Edge Function | ❌ Blocked | Requires Deno secrets + hosted approval; not tested locally |
| Rotate credentials | ❌ Blocked | Explicitly excluded by handoff §5 |
| Flash/reflash hardware | ❌ Blocked | "No review-driven reset, reflash... on an occupied incubator" |
| Modify Flutter UI | ⚠️ Conditional | Only `getLatestReading()` batch-scope change; wait for contract agreement |

## Validation Plan (After Implementation, When Approved)

1. Run Node syntax checks on Edge Function: `node --check supabase/functions/sensor-ingest/index.ts`
2. Run existing Flutter tests: `flutter test test/account_auth_service_test.dart test/latest_reading_query_test.dart`
3. Verify migration pre-checks return expected values against target database
4. Confirm RLS policies block cross-batch reads (owner cannot read another owner's batch; monitor cannot read non-invited batch)
5. Confirm `UNIQUE(device_id, sample_id)` rejects duplicate inserts

---

## Plan File Location

`.kilo\plans\1796292497063-telemetry-backend-implementation.md`

---

*This plan is implementation-ready once Kath confirms Q1–Q5 and explicit approval is given for database changes.*