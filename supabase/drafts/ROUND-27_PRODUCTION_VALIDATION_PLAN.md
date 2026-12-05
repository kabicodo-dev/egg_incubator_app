# ROUND-27 — Production Validation Plan
## Evidence-based validation checklist and readiness gates for the SmartHatch backend

Date: 2026-11-26 · Round: 27 · Type: local documentation-only planning (no hosted access, no SQL, no execution)

---

## 1. Executive summary

This report defines **how** the SmartHatch backend would be validated for production — it does **not** perform any validation. Every item is a plan, a checklist, or an acceptance criterion.

**Approved architecture (Round-23 §1A, recorded 2026-11-26):** retain the four MAIN tables (`active_settings`, `incubator_presets`, `incubator_sessions`, `sensor_readings`); do not migrate the five TEST `incubation_*` tables; preserve TEST as reference; do not execute the machine-centric package; no CHECK constraints. This approval is **architectural only** — it authorizes **no** SQL, migration, database change, or hosted-project operation.

**Readiness in one line:** the schema catalogs and the app's implemented data flows are **VERIFIED**; security/RLS behavior, backup, restore, firmware, and hardware are **NOT VERIFIED**; migration rehearsal is **NOT REQUIRED** for the approved architecture; firmware evidence is **BLOCKED** by missing source/docs.

**Key conclusions:**

1. The backend is **not production-ready**. Verification covers the *shape* of the schema, not its *security* or *recoverability*.
2. The highest-risk area is **authentication + RLS**: the MAIN schema uses **13 permissive policies** and **anonymous auth**; this has never passed an independent security review.
3. **Backup and restore have never been performed or tested** — this is a hard blocker for any real deployment.
4. **Migration rehearsal is not required now** because the approved decision changes no schema. It becomes required only if a future schema change is approved.
5. **Firmware/hardware validation is blocked** by missing `.ino` source and interface docs (`oct26_a02/a03/a04`); no hardware was or will be operated in this round.

**Recommended next step:** obtain explicit authorization for a **read-only** authentication/RLS inspection of MAIN, because it is the cheapest high-value check and precedes any write-capable testing.

---

## 2. Current readiness baseline

Statuses used throughout: **VERIFIED** · **NOT VERIFIED** · **DEFERRED** · **BLOCKED** · **NOT REQUIRED**.

| # | Area | Status | Basis / evidence | Notes |
|---|---|---|---|---|
| B-01 | MAIN schema catalog (4 tables, 22 columns, 4 PKs, 5 indexes, 13 policies, 0 functions, 0 triggers; `supabase_migrations` present) | **VERIFIED** | Round-20 live read-only catalog (rolled back) | Shape only; not security or data integrity |
| B-02 | TEST schema catalog (9 tables, 62 columns, 29 constraints, 19 indexes, 18 policies, 23 functions, 9 triggers) | **VERIFIED** | Rounds 18 & 20 live read-only catalogs (rolled back) | Reference only; not used by app |
| B-03 | Global single-active index `incubator_sessions_single_active` present in MAIN | **VERIFIED** | Round-20 | Enforces one `Active` row project-wide |
| B-04 | Flutter data access uses exactly four tables via 13 `.from()` calls; no RPC/Edge/Realtime | **VERIFIED** | `lib/services/supabase_service.dart`; Round-21/26 | Static source read |
| B-05 | Anonymous auth is the live startup path | **VERIFIED** (code) | `lib/main.dart:35–38` | Hosted auth *configuration* not verified |
| B-06 | Draft verified-email auth service exists but is not wired | **VERIFIED** (code) / **DEFERRED** (feature) | `lib/services/account_auth_service.dart:63–66` | Not operational; must not be treated as live |
| B-07 | Authentication configuration on MAIN (anonymous sign-ins enabled, provider settings, JWT expiry) | **NOT VERIFIED** | No hosted auth inspection performed | Requires authorized read-only check |
| B-08 | RLS enabled on all four MAIN tables | **VERIFIED** (enabled) / **NOT VERIFIED** (effectiveness) | Round-20 (`relrowsecurity` true, `relforcerowsecurity` false) | Enabled ≠ correct |
| B-09 | Policy semantics (who can SELECT/INSERT/UPDATE/DELETE) | **NOT VERIFIED** | Only policy *names/counts* captured (13 permissive) | Behavior not exercised |
| B-10 | Grants/privileges to `anon`/`authenticated` roles | **NOT VERIFIED** | Not captured in Round-20 catalog | Must be checked before security sign-off |
| B-11 | Security audit of anonymous + permissive model | **NOT VERIFIED** | Never performed | Prototype-grade access model |
| B-12 | Production backup | **NOT VERIFIED** | Never performed | Hard blocker |
| B-13 | Restore validation | **NOT VERIFIED** | Never performed | Hard blocker |
| B-14 | Migration rehearsal | **NOT REQUIRED** (current) | Approved architecture changes no schema (Round-23 §1A) | Required only for a future approved change |
| B-15 | Flutter↔Supabase integration on hosted project | **NOT VERIFIED** (live) | Only static/source behavior verified | No hosted test run |
| B-16 | Sensor-reading producer | **NOT VERIFIED** | App only reads; no app-side insert | Source of rows unknown |
| B-17 | Firmware integration (`.ino`, interface contract) | **BLOCKED** | `.ino` and `oct26_a02/a03/a04` docs unavailable (`backend-handover/13` lines 1504–1507) | Missing evidence |
| B-18 | Hardware behavior (heat, humidity, relay, fan, servo, Bluetooth) | **NOT VERIFIED** | Never bench-tested in these rounds | Requires physical authorization |
| B-19 | Ownership / membership / multi-incubator | **DEFERRED** | `BE-01` D1/D2; Round-23 §1A | Requires separate review |
| B-20 | Production readiness overall | **NOT VERIFIED** | Synthesis of above | Not claimed |

**Hardware/firmware-dependent items:** B-16, B-17, B-18. These cannot be closed by documentation or local tests alone.

---

## 3. Authentication and RLS security checklist

> Read-only inspection items (SC-01…SC-06) can be answered from metadata/queries **only under explicit authorization**. Behavior tests (SC-07…SC-14) require a controlled project and test identities. **Do not inspect credentials or secrets.**

### 3.1 Authentication

| ID | Check | Status | Method | Pass criterion |
|---|---|---|---|---|
| SC-01 | Anonymous sign-ins are enabled on the target project | **NOT VERIFIED** | Auth settings read (authorized) | `signInAnonymously()` succeeds; setting confirmed |
| SC-02 | Anonymous sessions are distinguishable from verified users (`is_anonymous`) | **NOT VERIFIED** | Inspect a test session's claims | `is_anonymous = true` for anonymous login |
| SC-03 | JWT expiry / refresh behavior is documented | **NOT VERIFIED** | Auth settings read | Documented expiry; refresh works |
| SC-04 | Draft verified-email service is NOT active in startup | **VERIFIED** | Source: `main.dart:35–38` uses anonymous; `account_auth_service.dart:63–66` says "not wired" | Startup never calls email sign-in |
| SC-05 | No service-role/privileged key is present in the Flutter app | **NOT VERIFIED** | Source review + secret scan (no secret values read) | Only public anon key referenced |
| SC-06 | Auth error paths do not leak provider internals | **VERIFIED** (draft service) | `account_auth_service.dart:13–28` uses generic messages | No raw provider text surfaced |

### 3.2 RLS and policies (MAIN)

| ID | Check | Status | Method | Pass criterion |
|---|---|---|---|---|
| SC-07 | RLS is enabled on all four tables | **VERIFIED** | Round-20 catalog | `relrowsecurity = true` on all 4 |
| SC-08 | RLS is *forced* (owner cannot bypass) | **NOT VERIFIED** | Catalog `relforcerowsecurity` | Documented decision; currently `false` |
| SC-09 | `active_settings` policies (6: 3 "Anyone can…" + 3 "Authenticated…") match app read-modify-write | **NOT VERIFIED** | Policy SQL read + behavior test | App update/insert succeeds; unintended writes blocked |
| SC-10 | `incubator_presets` policy ("Anyone can read presets") is read-only | **NOT VERIFIED** | Policy SQL read + behavior test | SELECT allowed; INSERT/UPDATE/DELETE denied for `anon` |
| SC-11 | `sensor_readings` policies ("Anyone can insert/read") | **NOT VERIFIED** | Policy SQL read + behavior test | Read allowed; insert restricted to intended producer |
| SC-12 | `incubator_sessions` policies (4 permissive) allow peer create/read/complete | **NOT VERIFIED** | Policy SQL read + behavior test | App flows succeed; no cross-tenant data exists to leak (single global batch) |
| SC-13 | `anon`/`authenticated` grants align with policies (no unintended table/column privileges) | **NOT VERIFIED** | `information_schema.role_table_grants` read | Least privilege consistent with app |
| SC-14 | Anonymous user cannot perform destructive ops beyond intended behavior (e.g., DELETE all sessions, rewrite settings) | **NOT VERIFIED** | Negative behavior test on controlled project | Destructive ops denied or explicitly accepted |
| SC-15 | Permissive-policy risk is documented and accepted (or fixed) | **NOT VERIFIED** | Security review | Signed-off risk decision |

**Known risk (evidence-based):** MAIN uses **13 permissive policies** (Round-23 §3), and `sensor_readings` is recorded as "Anyone can insert/read" (Round-22). Under anonymous auth, any client could potentially read all history and write sensor/settings/session rows. This is **prototype-grade** and must not be described as secure until SC-07…SC-15 pass.

**Draft verified-email auth:** explicitly **out of scope for validation** — it is not wired, so it cannot be validated as an operational control. It is listed only to prevent mistaking it for a live security layer.

---

## 4. Backup and restoration checklist

> Planning only. **No backup was created or downloaded; no restore was performed.**

### 4.1 Backup scope

| ID | Item | Status | Requirement |
|---|---|---|---|
| BR-01 | MAIN schema (tables, columns, constraints, indexes, policies, grants) | **NOT VERIFIED** | Schema-level dump included |
| BR-02 | MAIN data (`active_settings`, `incubator_presets`, `incubator_sessions`, `sensor_readings`) | **NOT VERIFIED** | Row-level backup included |
| BR-03 | `auth.users` / identity data | **NOT VERIFIED** | Decide scope (anonymous users may be ephemeral) |
| BR-04 | `supabase_migrations` history | **NOT VERIFIED** | Included for provenance |
| BR-05 | Backup frequency and retention policy | **NOT VERIFIED** | Defined and documented |
| BR-06 | Encryption at rest and in transit for the backup artifact | **NOT VERIFIED** | Required |
| BR-07 | Access control on backup storage (who can read/delete) | **NOT VERIFIED** | Restricted, logged |

### 4.2 Integrity and storage

| ID | Check | Status | Pass criterion |
|---|---|---|---|
| BR-08 | Backup completes without error and records a checksum | **NOT VERIFIED** | Checksum stored alongside artifact |
| BR-09 | Restore into an isolated, non-production project | **NOT VERIFIED** | Isolated target only |
| BR-10 | Row counts and key constraints match source after restore | **NOT VERIFIED** | Counts/constraints reconcile |
| BR-11 | Policies, grants, indexes and the single-active index exist after restore | **NOT VERIFIED** | Object parity confirmed |
| BR-12 | Application smoke test against the restored copy | **NOT VERIFIED** | Presets/settings/sessions/read all work |
| BR-13 | Restore time (RTO) and data-loss window (RPO) measured | **NOT VERIFIED** | Documented values |
| BR-14 | Backup artifact securely stored off the primary project | **NOT VERIFIED** | Documented location + access list |

### 4.3 Restoration procedure (to be executed only under authorization)

1. Freeze writes / announce maintenance.
2. Provision an **isolated** restore target (never overwrite MAIN during validation).
3. Restore schema + data from the verified artifact.
4. Verify object parity (tables, constraints, indexes, policies, grants) and row counts.
5. Run the Flutter smoke tests from §6 against the restored copy.
6. Record RTO/RPO, discrepancies, and sign-off.
7. Destroy or archive the temporary target per policy.

**Recovery acceptance criteria:** restore completes within the agreed RTO; zero unexplained row-count drift; all constraints/indexes/policies present; the app's four data flows pass; artifact integrity checksum matches.

---

## 5. Migration rehearsal assessment

**Status: NOT REQUIRED (current approved architecture).**

**Why:** the approved decision (Round-23 §1A) retains the existing four MAIN tables and explicitly does **not** migrate the five TEST tables, execute the machine-centric package, or add CHECK constraints. A rehearsal exists to de-risk a schema *change*; with **no approved change**, there is nothing to rehearse. Performing one anyway would be an unauthorized database operation with no approved objective.

**When it becomes required:** if any of the following is later approved —
- a new MAIN table (requires its own requirements/compatibility assessment);
- a schema/constraint/policy change to MAIN;
- a future TEST→MAIN promotion;
- a revised machine-centric package.

**Prerequisites and safeguards for any future rehearsal (documented, not executed):**
1. Written approval naming the exact change and target project.
2. A verified backup first (see §4).
3. An **isolated** rehearsal project — never MAIN.
4. Exact SQL/package hash pinned and recorded.
5. Rollback plan verified before forward application.
6. Post-rehearsal object/behavior comparison against the pre-change snapshot.
7. Explicit go/no-go gate before any production application.

---

## 6. Flutter-to-Supabase integration test plan

> **None of these tests were run.** Every live test requires **explicit authorization** and a chosen target project. Static/source checks are already VERIFIED and are not repeated.

| ID | Test | Expected behavior | Evidence required | Pass/fail criteria | Env | Authorization |
|---|---|---|---|---|---|---|
| IT-01 | Authentication startup | `signInAnonymously()` establishes a session; app reaches main UI | Auth log + session object (`isAnonymous=true`) | Session created; no error; UI loads | MAIN or TEST | **Required** |
| IT-02 | Species preset retrieval | `getPresets()` returns rows ordered by `id` | Query result + UI list | All presets shown; order correct | MAIN or TEST | **Required** |
| IT-03 | Active settings update (insert path) | With no row, `updateActiveSettings()` inserts one | Row before/after | Exactly one row created with correct values | MAIN or TEST | **Required** |
| IT-04 | Active settings update (update path) | With a row, it updates the first row only | Row before/after | Values updated; no duplicate row | MAIN or TEST | **Required** |
| IT-05 | Session creation (valid) | 6–12 eggs inserts `Active` row; returns id | Inserted row + returned id | One `Active` row; fields correct; no owner ID | MAIN or TEST | **Required** |
| IT-06 | Session creation (invalid quantity) | <6 or >12 throws `EggQuantityException`; no write | Exception + row count unchanged | No row inserted; friendly message | MAIN or TEST | **Required** |
| IT-07 | Session creation (second active) | Existing active batch → `ActiveBatchException`; no write | Row count unchanged; exception | Refused cleanly; single active preserved | MAIN or TEST | **Required** |
| IT-08 | Lost-race handling | Concurrent second insert → `23505` mapped to `ActiveBatchException` | Two-client test + error code | Exactly one active row; friendly refusal | TEST preferred | **Required** |
| IT-09 | Active session retrieval | `getActiveSession()` returns the active row or null | Query result | Correct row/null; limit(1) safe | MAIN or TEST | **Required** |
| IT-10 | Session completion | `completeSession()` sets `Completed`, `end_date`, `eggs_hatched` atomically | Row before/after | All three fields updated together; row retained | MAIN or TEST | **Required** |
| IT-11 | Incubation history | `getSessions()` returns newest-first; stats counts correct | Query results | Order correct; counts match | MAIN or TEST | **Required** |
| IT-12 | Sensor-reading retrieval | `getLatestReading()` returns newest row or null | Query result | Newest by `recorded_at`; null-safe | MAIN or TEST | **Required** |
| IT-13 | Display-name update | `updateDisplayName()` writes auth metadata | `userMetadata` after | Stored value matches input | MAIN or TEST | **Required** |
| IT-14 | Offline/failure behavior | Cloud write fails without connectivity; app surfaces error | Failure log | No false success; no data corruption | MAIN or TEST | **Required** |

**Test-data hygiene:** use a dedicated test project (TEST) or a disposable dataset; never seed MAIN with synthetic rows without written approval; capture before/after counts; clean up only under authorization.

**Note on IT-08/IT-14:** these exercise the two behaviors most likely to break in production (concurrency and connectivity). They should be prioritized after the read-only security checks.

---

## 7. Firmware and hardware validation plan

> **Nothing here was connected, flashed, or operated.** Firmware source and interface docs are **BLOCKED** (missing from this checkout). Bench and incubation tests require separate physical authorization and the running batch must be protected (see `docs/instructions/BACKEND.md`).

Three distinct levels — do not conflate them:

### 7.1 Firmware review (static; no hardware)

| ID | Check | Status | Evidence needed |
|---|---|---|---|
| FW-01 | `.ino` source and `oct26_a02/a03/a04` interface docs obtained | **BLOCKED** | Files present in checkout; hashes recorded |
| FW-02 | Command protocol matches `arduino_controller.dart` / `arduino_protocol.dart` | **BLOCKED** | Field-by-field comparison |
| FW-03 | Actuator command set (`type,id,actuator,state`) documented | **BLOCKED** | Interface doc |
| FW-04 | Firmware has no network stack / no cloud credentials | **BLOCKED** | Source review |
| FW-05 | Session/incubator identity is app/backend-owned, not firmware | **BLOCKED** | Source review |

### 7.2 Bench testing (physical, isolated hardware)

| ID | Check | Status | Evidence needed | Risk |
|---|---|---|---|---|
| HW-01 | Arduino↔Flutter serial communication | **NOT VERIFIED** | Command/ack log | Low (bench) |
| HW-02 | Temperature reading accuracy vs reference | **NOT VERIFIED** | Calibrated comparison | Medium |
| HW-03 | Humidity reading accuracy vs reference | **NOT VERIFIED** | Calibrated comparison | Medium |
| HW-04 | Heating element / relay switching | **NOT VERIFIED** | Observation + safety check | **High (heat)** |
| HW-05 | Humidifier operation | **NOT VERIFIED** | Observation | Medium |
| HW-06 | Fan operation | **NOT VERIFIED** | Observation | Low |
| HW-07 | Servo egg-turning cycle | **NOT VERIFIED** | Observation + timing | Medium (mechanical) |
| HW-08 | Bluetooth link (if used) | **NOT VERIFIED / BLOCKED** | Paired-device log | Medium |
| HW-09 | Connection-failure handling (unplug/reconnect) | **NOT VERIFIED** | Failure/recovery log | Medium |

### 7.3 Actual incubation testing (physical, long-running)

| ID | Check | Status | Evidence needed |
|---|---|---|---|
| INC-01 | Stable temperature over a full cycle | **NOT VERIFIED** | Logged time series |
| INC-02 | Stable humidity over a full cycle | **NOT VERIFIED** | Logged time series |
| INC-03 | Turning schedule honored | **NOT VERIFIED** | Event log |
| INC-04 | Hatch outcome recorded correctly in the app | **NOT VERIFIED** | Session row + manual count |
| INC-05 | Failure/alert behavior over a cycle | **NOT VERIFIED** | Incident log |

**Distinction:** firmware *review* proves the code matches a contract; *bench* testing proves components respond; *incubation* testing proves the system works over time. Only the third supports real-world claims, and it requires the most caution.

**Protect the running batch:** per `docs/instructions/BACKEND.md`, do not connect to, reset, reflash, or experiment on the occupied controller. Any hardware step needs Ally/qualified guidance and explicit authorization.

---

## 8. Validation sequence

Stages are ordered by safety and dependency. **R** = read-only; **W** = writes/mutates; **H** = hardware.

| Stage | Purpose | Required evidence | Tools | Risks | Preconditions | Authorization |
|---|---|---|---|---|---|---|
| S0 | Confirm scope and approvals | Signed scope naming target + change | This plan, Round-23 §1A | None | User review | **Required** (gate) |
| S1 (R) | Static source re-confirmation | Current file hashes, `.from()` inventory | Local read | None | Repo access | Not required (local) |
| S2 (R) | Auth + RLS metadata inspection on a project | Settings, policy SQL, grants | Authorized read-only session | None (read-only) | S0 gate | **Required** |
| S3 (R) | Negative-access reasoning from S2 | Policy/role matrix | Analysis | Misreading policy | S2 complete | Not required (analysis) |
| S4 (W) | Integration tests on TEST | IT-01…IT-14 evidence | Test project + app build | Test-data pollution (TEST only) | S2/S3; TEST target | **Required** |
| S5 (W) | Backup + restore into isolated target | BR-01…BR-14 evidence | Backup tooling | Data exposure if mishandled | S0 gate; storage ready | **Required** |
| S6 (H) | Firmware review + bench tests | FW-01…FW-05, HW-01…HW-09 | Hardware + docs | Heat/mechanical | FW docs; physical setup | **Required** |
| S7 (H) | Incubation cycle test | INC-01…INC-05 | Running incubator | Batch safety | S6 pass; operator present | **Required** |
| S8 | Go/no-go review | All evidence packaged | Reports | Premature claim | S2–S7 as applicable | **Required** (gate) |

**Separation rule:** S1–S3 are read-only/analysis; S4–S5 modify data (TEST/isolated only); S6–S7 touch hardware. Never combine a write stage with an unapproved target.

---

## 9. Authorization requirements

| Action | Authorized now? | Notes |
|---|---|---|
| Local documentation/source inspection | Yes (this round) | Read-only only |
| Connect to MAIN/TEST (read-only) | **No** | Requires explicit, scoped authorization |
| Execute SQL / inspect live catalogs | **No** | Even read-only queries need authorization |
| Run integration tests (writes) | **No** | Requires target + test-data plan |
| Create/download a backup | **No** | Requires storage + access plan |
| Restore into an isolated target | **No** | Requires isolated project + approval |
| Apply any migration/package | **No** | Architecture approval ≠ execution |
| Add a new MAIN table | **No** | Separate requirements/compatibility assessment |
| Modify app source/config/credentials | **No** | Out of scope |
| Connect/flash/operate hardware | **No** | Requires physical authorization + safety plan |
| Commit/push/merge/deploy | **No** | Not requested |

**Rule:** architectural approval (Round-23 §1A) never implies execution authorization. Each gate above must be granted separately and in writing.

---

## 10. Pass/fail acceptance criteria

### Security (S2–S3)
- **PASS:** RLS enabled on all four tables; `anon`/`authenticated` grants are least-privilege; no anonymous client can perform destructive operations beyond intended behavior; permissive-policy risk documented and accepted or remediated.
- **FAIL:** any unintended write/delete path for anonymous users; grants broader than the app needs; RLS disabled/forced-off with no compensating control.

### Backup/restore (S5)
- **PASS:** checksum-verified backup; restore into isolated target within RTO; object parity; row counts reconcile; app smoke tests pass.
- **FAIL:** any missing object after restore, unexplained row drift, or unmeasured RTO/RPO.

### Integration (S4)
- **PASS:** IT-01…IT-14 meet their individual criteria; single-active invariant holds under concurrency; no false-success on failure.
- **FAIL:** duplicate `Active` rows, lost writes reported as success, or wrong row targeted by update/complete.

### Firmware/hardware (S6–S7)
- **PASS:** protocol matches source; readings within agreed tolerance; actuators behave; failures handled safely; incubation cycle stable.
- **FAIL:** unverifiable protocol, out-of-tolerance sensing, unsafe actuator behavior, or uncontrolled failure mode.

### Overall production readiness
- **PASS only when** security, backup/restore, and integration all PASS **and** hardware/firmware are either PASS or explicitly scoped out with a documented risk acceptance.

---

## 11. Outstanding risks and unresolved questions

1. **Permissive RLS + anonymous auth** — any client may read/write more than intended; unresolved until SC-07…SC-15 pass.
2. **No backup/restore evidence** — data loss is unrecoverable in practice today.
3. **Sensor producer unknown** — `sensor_readings` has no `session_id` and no app writer; data provenance is unverified.
4. **Firmware evidence missing** — `.ino` and `oct26_a02/a03/a04` unavailable; firmware claims remain unverified.
5. **Draft auth not wired** — verified-email accounts are not a live control and must not be presented as one.
6. **Single global batch** — correct for one machine; multi-incubator remains DEFERRED and would need a new design.
7. **RTO/RPO undefined** — no recovery objectives have been agreed.
8. **No independent security audit** — prototype-grade posture.
9. **Unresolved roadmap question** — whether ownership/membership is ever required (determines future schema).

---

## 12. Final recommended next step

**Obtain explicit authorization for a read-only authentication/RLS inspection of MAIN (Stage S2),** because:
- it is the highest-value, lowest-risk check;
- it needs no writes, no backup, and no hardware;
- its output directly determines whether the permissive-policy risk is acceptable or must be remediated before any further validation.

Do **not** proceed to integration writes, backups, or hardware until S2 is reviewed and each subsequent gate is separately authorized.

---

## Operation-boundary confirmation (all avoided)

- Hosted Supabase access / SQL / catalog inspection: **NO**
- Backup creation / download / restore: **NO**
- Migration / package execution: **NO**
- Database object / policy / grant / data change: **NO**
- Credential / `.env` / `.temp` inspection: **NO**
- Application source / config modification: **NO**
- Docker / PostgreSQL / Supabase service startup: **NO**
- Hardware connection / flashing / operation: **NO**
- Git operations: **NO**
- File modifications: only this report.

**STOP** — this round produced a validation **plan** only. No validation, database, application, or hardware action was performed or authorized.
