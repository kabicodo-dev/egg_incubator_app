# ROUND-38 — MAIN C-4 Behavioral Verification Report
## Controlled behavioral verification of the `sensor_readings` INSERT restriction on MAIN

Date: 2026-11-26 · Round: 38 · Type: hosted behavioral verification (MAIN only) + local source inspection
Target: **MAIN** — project `egg incubator`, ref `suopuhgtwyqkpupzvdng`
TEST: **not accessed**
Status: **GATE 5 COMPLETE — INSERT DENIAL CONFIRMED FOR BOTH ROLES; SELECT AVAILABLE (EMPTY READ)**

---

## 1. Target Confirmation and Pre-Test ACL

| Item | Value |
|---|---|
| `current_user` / `session_user` | `postgres` |
| Public table count | **4** (MAIN) |
| Pre-test `sensor_readings` relacl | `{postgres=arwdDxtm/postgres,anon=rwdDxtm/postgres,authenticated=rwdDxtm/postgres,service_role=arwdDxtm/postgres}` |
| Row count | 0 |

Target positively confirmed as MAIN; the pre-test ACL matches the Round-37 post-change ACL (INSERT removed from `anon`/`authenticated`).

---

## 2. Behavioral Negative INSERT Tests

Each role tested in its own transaction with `SET LOCAL ROLE`, expecting permission-denied. The denied statement never created a row.

### 2.1 `anon`

```sql
BEGIN; SET LOCAL statement_timeout='10s'; SET LOCAL ROLE anon;
INSERT INTO public.sensor_readings (current_temperature, current_humidity) VALUES (1, 1);
ROLLBACK;
```

**Result:** `ERROR: 42501: permission denied for table sensor_readings` (HINT: `GRANT INSERT ON public.sensor_readings TO anon;`).

### 2.2 `authenticated`

```sql
BEGIN; SET LOCAL statement_timeout='10s'; SET LOCAL ROLE authenticated;
INSERT INTO public.sensor_readings (current_temperature, current_humidity) VALUES (1, 1);
ROLLBACK;
```

**Result:** `ERROR: 42501: permission denied for table sensor_readings` (HINT: `GRANT INSERT ON public.sensor_readings TO authenticated;`).

**Interpretation:** the `42501` "permission denied for table" (not "violates row-level security policy") proves the **grant** is absent — the C-4 `REVOKE` is the active blocker. Both roles are independently denied.

---

## 3. SELECT Availability Verification

### 3.1 `anon`

```sql
BEGIN; SET LOCAL ROLE anon;
SELECT count(*) AS n FROM public.sensor_readings;
RESET ROLE; ROLLBACK;
```

**Result:** succeeded, `n = 0`.

### 3.2 `authenticated`

```sql
BEGIN; SET LOCAL ROLE authenticated;
SELECT count(*) AS n FROM public.sensor_readings;
RESET ROLE; ROLLBACK;
```

**Result:** succeeded, `n = 0`.

**Empty vs populated distinction:** the table is empty (`row_count = 0`), so these results prove **SELECT privilege and a successful empty read** (zero rows, no error). They do **not** prove retrieval of a populated row, because the no-synthetic-data restriction prohibits inserting a row to read. This limitation is stated explicitly (§6).

---

## 4. Final ACL and Unchanged-Item Confirmation

| Item | Value | Expected |
|---|---|---|
| Final `sensor_readings` relacl | `{postgres=arwdDxtm/postgres,anon=rwdDxtm/postgres,authenticated=rwdDxtm/postgres,service_role=arwdDxtm/postgres}` | matches Round-37 |
| Owner | `postgres` | unchanged |
| RLS | enabled (`true`) | unchanged |
| Policy count | **2** | unchanged |
| Row count | **0** | no persistent data |
| `anon` UPDATE | true | unchanged |
| `authenticated` DELETE | true | unchanged |
| `anon` INSERT on `incubator_sessions` | true | unchanged (scope limited) |
| `service_role` INSERT on `sensor_readings` | true | unchanged |

The final ACL is byte-for-byte the Round-37 result; both policies, table ownership, RLS status, and unrelated privileges are unchanged; no test data persisted.

---

## 5. Application Compatibility Evidence

**Source inspection (current checkout):**

- `lib/services/supabase_service.dart:287–296` — `getLatestReading()` is the **only** `.from('sensor_readings')` call in the app, and it is SELECT-only (`.select().order('recorded_at', ascending: false).limit(1).maybeSingle()`).
- `lib/screens/history/batch_details_screen.dart:48` — the single consumer of `getLatestReading()`.

C-4 revoked `INSERT` only; `getLatestReading()` uses `SELECT`, so it is unaffected by construction. On the empty MAIN table, `maybeSingle()` returns `null` without throwing.

**Existing tests:** a repository-wide search of `test/` found **no test referencing `sensor_readings` or `getLatestReading`**. No Flutter test was run because none is relevant to sensor-reading retrieval, and running unrelated write-path tests would not confirm C-4 compatibility.

**Compatibility conclusion:** established via (a) the SELECT-only source path and (b) successful SQL-level `authenticated` SELECT (§3.2). There is no code path C-4 could break.

---

## 6. Limitations

1. **Populated-row read not behaviorally verified.** MAIN `sensor_readings` is empty and the no-synthetic-data restriction prevents inserting a row to read. The SELECT checks prove privilege + successful empty read only.
2. **No signed-JWT/PostgREST end-to-end test.** The tests used `SET LOCAL ROLE` over the Management API query path (same method as prior approved probes). A signed-JWT PostgREST request was not authorized here.
3. **No dedicated app unit test exists** for `getLatestReading()`, so compatibility rests on source inspection plus the SQL-level SELECT verification.

These limitations mean the report confirms **INSERT denial and SELECT availability** for both roles, not an end-to-end populated read or signed-JWT client path.

---

## 7. Conclusion

**Gate 5 behavioral verification is PASSED for its authorized scope:**

- `anon` and `authenticated` are each independently denied `INSERT` on `sensor_readings` with `42501`.
- `anon` and `authenticated` each retain working `SELECT` (verified as a successful empty read).
- The final ACL matches the Round-37 result; no policies, ownership, RLS, or unrelated privileges changed; no test data persisted.

**Not claimed:** populated-row retrieval, signed-JWT/PostgREST behavior, or any broader security posture.

---

## 8. Operation-Boundary Confirmation

**Explicit confirmation:** only read-only SELECTs and the two denied INSERT attempts (rolled back) were executed against MAIN. No write persisted; no object was modified.

- MAIN: SELECT checks + denied INSERT attempts (rolled back) only
- TEST: **NONE**
- Persistent INSERT / UPDATE / DELETE / TRUNCATE / DDL: **NONE**
- GRANT / REVOKE: **NONE**
- Policy / role / membership / function / trigger / sequence / default-privilege change: **NONE**
- Synthetic or persistent test data: **NONE**
- Flutter / backend / firmware / config change: **NONE**
- Migration / deployment / hardware / Git: **NONE**
- Files written: **only this report**

**STOP** — Gate 5 verification and reporting complete. Awaiting further authorization.
