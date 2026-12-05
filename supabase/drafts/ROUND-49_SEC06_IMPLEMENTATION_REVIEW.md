# ROUND-49 — SEC-06 Batch-Scoped Sensor Ingestion: Implementation Review and Remediation

Date: 2026-12-05 · Round: 49 · Type: local source remediation + review (no database, no deployment)
Branch: `cha-branch2`
Targets: **none** — TEST and MAIN were not accessed.
Status: **REMEDIATED LOCALLY — NOT APPLIED, NOT DEPLOYED, CONTRACT STILL NEEDS KATH/ALLY ALIGNMENT**

---

## 1. Scope

This round reviews the SEC-06 bundle written on 2026-12-04 and fixes defects that
were present before any hosted action. It does not apply the migration, deploy the
Edge Function, set secrets, provision devices, or change any database.

Files in scope:

| File | Change |
|---|---|
| `supabase/migrations/20261204000000_sec06_batch_scoped_sensor_readings.sql` | Fixed invalid SQL and client column exposure |
| `supabase/functions/sensor-ingest/index.ts` | Fixed duplicate-sample semantics, media-type check, batch-id validation, error mapping |
| `lib/services/supabase_service.dart` | Batch-scoped `getLatestReading(sessionId:)` (reviewed, unchanged this round) |
| `lib/screens/history/batch_details_screen.dart` | Status-aware live value; corrected stale comment |
| `test/latest_reading_query_test.dart` | Corrected PostgREST filter assertion |
| `lib/backend_test.dart` | Restored the test-only entrypoint behind `bypassAuthGate` |

---

## 2. Defects found and fixed

### 2.1 Migration would not parse

1. **Partial UNIQUE inside `CREATE TABLE`** —
   `unique (device_id, session_id) where revoked_at is null` is not valid
   PostgreSQL. Replaced with:
   `create unique index if not exists device_batch_links_active_uniq ... where revoked_at is null;`
   Re-linking after revocation still works.
2. **`CREATE POLICY IF NOT EXISTS`** — not supported by PostgreSQL (verified
   against the PostgreSQL 18 `CREATE POLICY` reference). Replaced with
   `drop policy if exists ... on ...;` followed by `create policy ...` for all
   four policies.

### 2.2 Credential-shaped column exposed to clients

`trusted_devices.hardware_key_hash` was readable by every authenticated owner or
monitor through a table-level `SELECT` grant. Client grants are now column-level
and exclude `hardware_key_hash` and `disabled_by`. `device_batch_links` likewise
excludes the admin UUID columns `authorized_by` / `revoked_by`.

### 2.3 Edge Function behaved differently from its documented contract

| Defect | Fix |
|---|---|
| Every `23505` returned 409, including an identical retry | Re-read the stored row and compare canonical content; identical retry → **200** `already_stored: true`, changed content → **409** |
| No `Content-Type` check | Non-JSON media type → **415** before body processing |
| `batch_id` accepted arbitrary text but is used as a bigint | Positive-decimal regex + signed-bigint range check |
| `sample_id` unbounded | 1–128 chars |
| Device/link/nonce DB outages reported as auth/replay errors | `PGRST116` → 401/403; other errors → 503 |
| Non-valid channel could still carry a stored number | Value is stored as `null` unless its status is `valid` |
| `firmware_version` unbounded | Max 64 chars |

`node --check supabase/functions/sensor-ingest/index.ts` passes (Node 26).

### 2.4 Flutter regressions

- `test/latest_reading_query_test.dart` asserted `eq.session_id=1`; the
  `postgrest` 2.9.1 client emits `session_id=eq.1`. Corrected.
- `lib/backend_test.dart` was wrapped by the new account gate and could never
  sign in. It now sets `bypassAuthGate: true` like the admin preview and the
  missing-config path.
- Batch details now refuses to show a value whose channel status is not
  `valid`, while preserving legacy rows that have no status field.

---

## 3. Verification performed

| Check | Result |
|---|---|
| `flutter analyze --no-pub lib test` | clean |
| `flutter test --no-pub` | **591/591 passed** |
| `node --check supabase/functions/sensor-ingest/index.ts` | passed |
| Deno type-check / runtime test | **NOT RUN** — no Deno runtime installed |
| SQL parse against PostgreSQL | **NOT RUN** — no psql/Docker/DB access |
| Migration apply (TEST or MAIN) | **NOT RUN** |
| Edge Function deployment / secrets | **NOT RUN** |
| RLS behavioural test | **NOT RUN** |

Local analysis and mocked tests do not prove live Auth/RLS, transaction or
Edge-runtime behaviour.

---

## 4. Remaining decisions (owner: Kath, with Ally for hardware)

These are design choices, not code defects, and were intentionally not decided
unilaterally:

1. **Payload contract.** SEC-06 uses
   `schema_version / batch_id / sample_id / temperature_c / humidity_percent`.
   The repository's provisional C-02 contract uses
   `v / type / boot_id / seq / payload.temperature_c / payload.humidity_pct`.
   Pick one, or version SEC-06 as a separate reviewed contract. The
   `2026-12-03-telemetry-draft-for-cha.md` referenced by the Kilo plan is not in
   the repository.
2. **Device credential.** SEC-06 authenticates with one global
   `HARDWARE_INGEST_KEY`. C-03 §4 proposes a per-device opaque credential with a
   stored verifier. `trusted_devices.hardware_key_hash` is reserved for that but
   is unused. Until it exists, one extracted key can claim any registered
   device_id.
3. **Atomicity.** Authorization, nonce insert and reading insert are separate
   PostgREST calls. C-03 §5/§6 asks for one atomic server-owned persistence
   operation. A revocation can race a stored reading.
4. **MAIN applicability.** The migration fails closed unless the SHARE-01
   baseline exists. SHARE-01 is on TEST and in the repository, but MAIN retains
   the four legacy tables; migrating MAIN needs a separate scope decision.
5. **`ingest_nonces` retention.** No cleanup is implemented. An operator must
   schedule deletion or the table grows without bound.
6. **Firmware clock/format.** `X-Request-Timestamp` must be ISO-8601 UTC with
   milliseconds and within ±15 minutes of server time; `measured_at` must match
   `Date.prototype.toISOString()` exactly. Ally must confirm SNTP/RTC support
   and this exact serialization.

---

## 5. Confirmation

- No SQL was executed against TEST or MAIN.
- No migration was applied, no function deployed, no secret set.
- No device was provisioned or disabled.
- No hardware was connected, reset, flashed or commanded.
- No live data was read or written.

Only local source edits, `flutter analyze`, `flutter test`, and `node --check`
were performed.
