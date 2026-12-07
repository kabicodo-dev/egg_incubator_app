# Sensor Ingestion Progress — cha-branch2

Hi Kath,

Here's my progress on the SEC-06 sensor ingestion work, all performed on `cha-branch2` (not the integration branch `integration/octopus-20261202-sol`, which I did not touch).

## Completed work

### 1. `sample_id` variable bug — FIXED

**File:** `supabase/functions/sensor-ingest/index.ts`

Line 423 declares `const sampleId = body.sample_id`, but lines 594 and 671 used bare `sample_id` (an undefined variable), causing a ReferenceError after nonce consumption (caught as COMMIT_UNKNOWN). Both are now `sample_id: sampleId`.

- Line 597: reading insert object — `sample_id: sampleId`
- Line 677: success response — `sample_id: sampleId`

No other occurrences of the same mistake exist in the function.

### 2. Delayed readings — FIXED

**File:** `lib/services/supabase_service.dart:351-367`

`getLatestReading()` now orders by `measured_at.desc` (server-side) instead of `received_at.desc`. `received_at` is still selected and preserved for tracking when the server received the reading. This prevents a delayed old sample (uploaded late with a recent `received_at`) from displacing a newer measurement.

**Evidence:** `measured_at` exists in `incubation_sensor_readings` (migration `20261204000000_sec06_batch_scoped_sensor_readings.sql:93`), is selected by the query, and is populated by the ingestion flow (`index.ts:604`). No 30-second or 24-hour freshness limits were added — both remain undecided.

**Test updated:** `test/latest_reading_query_test.dart` now asserts `order=measured_at.desc.nullslast` (was `received_at.desc.nullslast`). All 4 tests pass.

### 3. Exactly-once delivery documentation — CORRECTED

**File:** `docs/SECURITY-IMPLEMENTATION-TRACKER.md` (erratum added)

The migration `supabase/migrations/20261204000000_sec06_batch_scoped_sensor_readings.sql` lines 127–128 claim "Enables exactly-once delivery across restarts and instances." This is inaccurate — the Edge Function (`index.ts:78-85`) correctly documents weaker guarantees.

The migration file was **not edited** because it has already been applied to TEST (hash `0BFD9C935B1AD39C51F54C7AE00847C6560402E12F846FB39F27148C87A5964A`). Editing it would invalidate the recorded hash. The erratum in the tracker is the authoritative correction. When SEC-06 is applied to MAIN, the comment should be corrected at that time.

## Edge Function tests — WRITTEN, NOT EXECUTED

**File:** `supabase/functions/sensor-ingest/index.test.ts` (new)

Tests written for the Deno runtime, covering:

| # | Scenario | Expected |
|---|----------|----------|
| 1 | Successful upload (valid request, signature, authorized device, active link) | 201 with `accepted: true`, `sample_id` |
| 2 | Duplicate sample, identical content | 200 `already_stored: true` |
| 3 | Duplicate sample, different content | 409 `CONFLICT` |
| 4 | Nonce replay | 400 `REPLAY_DETECTED` |
| 5 | Invalid signature | 401 `AUTHENTICATION_REQUIRED` |
| 6 | Disabled device | 403 `AUTHENTICATION_REQUIRED` |
| 7 | Unknown device | 401 `AUTHENTICATION_REQUIRED` |
| 8 | Inactive batch link | 403 `FORBIDDEN` |
| 9 | Reading insertion failure | 500 `COMMIT_FAILED` |
| 10 | Invalid hardware key | 401 `AUTHENTICATION_REQUIRED` |
| 11 | Non-POST method | 405 `INVALID_REQUEST` |
| 12 | Non-JSON content type | 415 `UNSUPPORTED_MEDIA_TYPE` |

Plus unit tests for helper functions (`isFiniteNumber`, `isIsoUtc`, `timingReducedEqual`, `sha256Hex`, `hmacSha256Hex`, `nullableNumberMatches`, `nullableInstantMatches`, `sameStoredReading`).

**Status:** Execution is **pending**. No Deno runtime is available in this environment. The tests must be run in a proper Deno environment before acceptance. These are mocked tests — they do not prove real PostgreSQL transaction behavior, real RLS enforcement, or exactly-once delivery.

## Test results actually executed

| Suite | Command | Result |
|---|---|---|
| Backend tests (77) | `node --test test/backend/*.mjs` | 77 passed, 0 failed |
| Latest reading query (4) | `flutter test test/latest_reading_query_test.dart` | 4 passed, 0 failed |
| Dart analyze | `flutter analyze lib/services/supabase_service.dart test/latest_reading_query_test.dart` | No issues |

## Test seam added (testability)

**File:** `supabase/functions/sensor-ingest/index.ts`

- Extracted the `Deno.serve` callback into an exported `handler(req: Request): Promise<Response>` function (guarded by `if (import.meta.main)`).
- Exported helper functions for unit testing.
- Added a `supabaseClientFactory` test seam so tests can inject a mock supabase client instead of the real one.

These are testability improvements only — no behavior change in production.

## Remaining work (separate review required)

The following were **explicitly out of scope** for this task and need separate review/approval:

1. **Per-device credentials:** provisioning, verification, revocation, rotation of `hardware_key_hash` — the current function still uses one global `HARDWARE_INGEST_KEY`.
2. **Atomic authorization and reading persistence:** the authorization read, nonce insert, and reading insert remain separate PostgREST calls, not one transaction. Revocation between check and insert can still store a reading.
3. **Edge Function deployment:** not deployed; requires separate approval.
4. **MAIN database:** SEC-06 migration is applied to TEST but not to MAIN.

## Confirmation

No hosted database changes, no migrations applied, no deployments, no commits, no pushes were performed. All work is local on `cha-branch2` with pre-existing uncommitted changes preserved.

— Cha
