# ROUND-35 — TEST C-4 Gate 3 Verification Report
## Behavioral and application-compatibility verification of the `sensor_readings` INSERT restriction

Date: 2026-11-26 · Round: 35 · Type: hosted behavioral verification (TEST only) + local inspection
Target: **TEST** — project `smarthatch-test`, ref `zbwntspdecngnicllwlw`
MAIN: **not contacted, not modified**
Status: **GATE 3 COMPLETE — INSERT DENIAL CONFIRMED FOR BOTH ROLES; SELECT AVAILABLE (EMPTY READ)**

---

## 1. Objective and Authorization Scope

Verify, behaviorally, that the C-4 change (revoke client INSERT on `public.sensor_readings`, preserve SELECT) took effect on TEST.

**Authorized:** confirm TEST target; verify `anon` and `authenticated` INSERT denial separately; verify SELECT for both roles (distinguishing empty vs populated read); inspect/run only relevant, non-destructive app-compatibility checks; verify final ACL and absence of persistent test data; write this report.

**Not authorized (and not performed):** MAIN access/modification; additional GRANT/REVOKE; RLS policy changes; table/function/trigger/role/membership/sequence/default-privilege changes; synthetic or persistent test data; app source/config/credential/env changes; migrations; deployment; hardware; Git operations.

---

## 2. Target Confirmation and Pre-Test State

| Item | Value |
|---|---|
| `current_user` / `session_user` | `postgres` |
| Public table count | **9** (TEST) |
| `sensor_readings` relacl (pre-test) | `{postgres=arwdDxtm/postgres,anon=rwdDxtm/postgres,authenticated=rwdDxtm/postgres,service_role=arwdDxtm/postgres}` |
| Row count (pre-test) | **0** |

Target confirmed as TEST; the ACL matches the Round-34 post-implementation state (INSERT removed from `anon`/`authenticated`).

---

## 3. Behavioral Negative INSERT Tests

Each role was tested in its own transaction with `SET LOCAL ROLE`, expecting a permission-denied result. No INSERT was committed; the denied statement never created a row.

### 3.1 `anon`

```sql
BEGIN; SET LOCAL statement_timeout='10s'; SET LOCAL ROLE anon;
INSERT INTO public.sensor_readings (current_temperature, current_humidity) VALUES (1, 1);
ROLLBACK;
```

**Result:** `ERROR: 42501: permission denied for table sensor_readings` (HINT: `GRANT INSERT ON public.sensor_readings TO anon;`).

### 3.2 `authenticated`

```sql
BEGIN; SET LOCAL statement_timeout='10s'; SET LOCAL ROLE authenticated;
INSERT INTO public.sensor_readings (current_temperature, current_humidity) VALUES (1, 1);
ROLLBACK;
```

**Result:** `ERROR: 42501: permission denied for table sensor_readings` (HINT: `GRANT INSERT ON public.sensor_readings TO authenticated;`).

**Interpretation:** the `42501` with "permission denied for table" (rather than "violates row-level security policy") proves the **grant** is gone — i.e., the C-4 `REVOKE` is the effective blocker, not RLS. Both roles are independently denied.

---

## 4. SELECT Availability Verification

### 4.1 `anon`

```sql
BEGIN; SET LOCAL ROLE anon;
SELECT count(*) AS n FROM public.sensor_readings;
RESET ROLE; ROLLBACK;
```

**Result:** succeeded, `n = 0`.

### 4.2 `authenticated`

```sql
BEGIN; SET LOCAL ROLE authenticated;
SELECT count(*) AS n FROM public.sensor_readings;
RESET ROLE; ROLLBACK;
```

**Result:** succeeded, `n = 0`.

**Empty vs populated distinction:** the table is empty (`row_count = 0`), so these results prove **SELECT privilege is present and a successful empty read returns zero rows without error**. They do **not** behaviorally prove retrieval of a populated row, because the no-synthetic-data restriction prohibits inserting a row to read. This limitation is stated explicitly in §8; it does not undermine the INSERT-denial or SELECT-availability findings.

---

## 5. Application Compatibility Assessment

**Source inspection:** the app's only `sensor_readings` access is `SupabaseService.getLatestReading()` (`lib/services/supabase_service.dart:287–296`), which issues a `SELECT ... order('recorded_at', ascending: false).limit(1).maybeSingle()`. C-4 revoked `INSERT` only; it did not touch `SELECT`. Therefore `getLatestReading()` is unaffected by construction.

**SQL-level confirmation:** `authenticated` (the role the anonymous sign-in app actually uses) successfully `SELECT count(*)` from `sensor_readings` (§4.2). On the empty TEST table, `maybeSingle()` returns `null` without throwing, which is the app's expected behavior.

**Existing application tests:** a repository-wide search of `test/` found **no test that references `getLatestReading()` or `sensor_readings`**. The `SupabaseService` tests present (`egg_quantity_session_test.dart`, `one_active_batch_test.dart`, `session_ownership_audit_test.dart`, `profile_display_name_test.dart`) cover session/settings/display-name operations, none of which involve `sensor_readings`. Per the "run only relevant, non-destructive checks" boundary, **no Flutter test was run**, because none is relevant to sensor-reading retrieval, and running the unrelated write-path tests would not confirm C-4 compatibility.

**Compatibility conclusion:** established via (a) SELECT-only source path and (b) successful SQL-level `authenticated` SELECT. There is no code path that C-4 could break.

---

## 6. Final State Verification

| Item | Value |
|---|---|
| `sensor_readings` relacl (final) | `{postgres=arwdDxtm/postgres,anon=rwdDxtm/postgres,authenticated=rwdDxtm/postgres,service_role=arwdDxtm/postgres}` |
| Row count (final) | **0** |
| Policy count | **2** (both permissive policies unchanged) |

- ACL is unchanged from the Round-34 post-implementation state — no unintended privilege drift.
- Row count is 0 — **no persistent test data** was created (the negative tests were denied; the SELECT tests were read-only).
- Both policies remain — no policy was modified.

---

## 7. Results Summary

| Check | Expected | Observed | Pass |
|---|---|---|---|
| Target is TEST | 9 tables | 9 tables | ✅ |
| `anon` INSERT denied | 42501 | 42501 | ✅ |
| `authenticated` INSERT denied | 42501 | 42501 | ✅ |
| `anon` SELECT available | success | `n=0` (success) | ✅ |
| `authenticated` SELECT available | success | `n=0` (success) | ✅ |
| No persistent test data | 0 rows | 0 rows | ✅ |
| ACL unchanged | — | matches Round-34 | ✅ |
| Policies unchanged | 2 | 2 | ✅ |

---

## 8. Limitations

1. **Populated-row read not behaviorally verified.** TEST `sensor_readings` is empty, and the no-synthetic-data restriction prevents inserting a row to read. The SELECT checks prove **privilege availability** and a **successful empty read**, but not the retrieval of a populated row. This is a scoped limitation, not a failure.
2. **No PostgREST/JWT end-to-end test.** The behavioral tests used `SET LOCAL ROLE` over the Management API query path (the same method as the prior approved TEST-only probe). A signed-JWT PostgREST request would be a more faithful client simulation but was not authorized here.
3. **No dedicated app unit test exists** for `getLatestReading()`, so compatibility rests on source inspection plus the SQL-level SELECT verification.

These limitations mean the report confirms **INSERT denial and SELECT availability** for both roles, but does **not** certify an end-to-end populated read or a signed-JWT client path.

---

## 9. Conclusion

**Gate 3 behavioral verification is PASSED for its authorized scope:**

- `anon` and `authenticated` are each independently denied `INSERT` on `sensor_readings` with `42501`.
- `anon` and `authenticated` each retain working `SELECT` (verified as a successful empty read).
- The final ACL matches the C-4 intent; no persistent test data remains; no policies or other objects changed.

**Not claimed:** populated-row retrieval, signed-JWT/PostgREST behavior, or any MAIN readiness.

---

## 10. Operation-Boundary Confirmation

**Explicit confirmation:** only read-only SELECTs and the two denied INSERT attempts (rolled back) were executed against TEST. No write persisted; no object was modified.

- TEST: SELECT checks + denied INSERT attempts (rolled back) only
- MAIN: **NONE**
- GRANT / REVOKE executed this round: **NONE**
- Policy / role / membership / sequence / default-privilege change: **NONE**
- Synthetic or persistent test data: **NONE**
- Flutter / backend / firmware / config change: **NONE**
- Migration / deployment / hardware / Git: **NONE**
- Files written: **only this report**

**STOP** — Gate 3 verification and reporting complete. Awaiting separate authorization for any further work (e.g., Gate 4 MAIN implementation, populated-read test, or PostgREST signed-JWT test).
