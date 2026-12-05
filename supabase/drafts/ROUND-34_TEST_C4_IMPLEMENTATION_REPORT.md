# ROUND-34 — TEST C-4 Implementation Report
## Applying the approved REVOKE to `public.sensor_readings` on TEST

Date: 2026-11-26 · Round: 34 · Type: hosted implementation (TEST only) + read-only post-verification
Target: **TEST** — project `smarthatch-test`, ref `zbwntspdecngnicllwlw`
MAIN: **not contacted, not modified**
Status: **IMPLEMENTED — C-4 APPLIED — POST-CHANGE VERIFICATION PASSED**

---

## 1. Objective and Authorization

Apply the approved C-4 permission change (remove client `INSERT` on `public.sensor_readings`) to **TEST only**, per Gate 2B authorization.

**Authorized SQL:**

```sql
BEGIN;
REVOKE INSERT ON TABLE public.sensor_readings FROM anon;
REVOKE INSERT ON TABLE public.sensor_readings FROM authenticated;
COMMIT;
```

**Not authorized (and not performed):** negative INSERT tests, application integration tests, synthetic data insertion, other database writes, MAIN changes, deployment/Git operations, column-level or PUBLIC revokes, policy/other-privilege changes.

---

## 2. Target Project Confirmation (TEST)

Pre-execution check returned:

| Item | Value | Expected |
|---|---|---|
| `current_database()` | `postgres` | — |
| `current_user` / `session_user` | `postgres` | verified role |
| Public table count | **9** | TEST (≠ MAIN's 4) |
| `sensor_readings` owner | `postgres` | verified |
| `sensor_readings` relacl | `{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}` | matches Round-33 snapshot |

**Target confirmed as TEST; execution role `postgres`; existing state matched the Round-33 snapshot.** No stop condition triggered.

---

## 3. SQL Executed and Result

Executed exactly:

```sql
BEGIN;
REVOKE INSERT ON TABLE public.sensor_readings FROM anon;
REVOKE INSERT ON TABLE public.sensor_readings FROM authenticated;
COMMIT;
```

**Result:** success. The CLI returned an empty `rows` set with no error, and the subsequent post-change query confirms the change **committed** (the table ACL changed).

---

## 4. Post-Change Read-Only Verification

### 4.1 Table ACL

Before: `{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}`

After: `{postgres=arwdDxtm/postgres,anon=rwdDxtm/postgres,authenticated=rwdDxtm/postgres,service_role=arwdDxtm/postgres}`

The `a` (INSERT) bit is removed from `anon` and `authenticated` only. `postgres` and `service_role` are unchanged (`arwdDxtm`).

### 4.2 Effective privileges

| Privilege | `anon` | `authenticated` | Expected |
|---|---|---|---|
| INSERT (table) | **false** | **false** | false |
| INSERT (any column) | **false** | **false** | false |
| SELECT | true | true | true |
| UPDATE | true | true | unchanged |
| DELETE | true | true | unchanged |
| TRUNCATE | true | true | unchanged |
| REFERENCES | true | true | unchanged |
| TRIGGER | true | true | unchanged |

INSERT is denied for both roles; SELECT is preserved; all other privileges are unchanged, exactly as the C-4 scope requires.

### 4.3 Scope preservation

- **Other tables unchanged:** `anon` still has INSERT on `incubator_sessions`, `active_settings`, and `incubator_presets` (all `true`). The change was limited to `sensor_readings`.
- **Policies unchanged:** both `Anyone can insert sensor readings` (INSERT, PERMISSIVE) and `Anyone can read sensor readings` (SELECT, PERMISSIVE) remain. No RLS policy was dropped.
- **No column-level revoke** was applied (Round-33 confirmed no column ACLs).
- **No PUBLIC revoke** was applied (no PUBLIC grant existed).
- **No** changes to sequences, default privileges, functions, triggers, roles, or memberships.

---

## 5. Rollback Reference (unchanged, available if needed)

The pre-change ACL is preserved in `ROUND-33_TEST_C4_PRECHECK_AND_ACL_SNAPSHOT.md`. Rollback, if ever required, is:

```sql
BEGIN;
GRANT INSERT ON TABLE public.sensor_readings TO anon;
GRANT INSERT ON TABLE public.sensor_readings TO authenticated;
COMMIT;
```

Executed as `postgres` (the original grantor), this restores the exact `arwdDxtm` ACL. Not applied in this round.

---

## 6. Verification Boundary and What Was Not Done

Per the Gate 2B boundary, this round performed **implementation only**. The following were **not** performed:

- Negative INSERT tests (behavioral denial confirmation).
- Application integration / compatibility tests.
- Synthetic data insertion or cleanup.
- Any other database write or DDL.
- MAIN access or changes.
- Deployment or Git operations.

These are deferred to Gate 3.

---

## 7. Operation-Boundary Confirmation

**Explicit confirmation:** only the two approved `REVOKE` statements were executed against TEST, plus read-only pre/post verification queries. Nothing else was changed.

- TEST: C-4 REVOKE applied (committed)
- MAIN: **NONE**
- Negative INSERT tests / synthetic data: **NONE**
- Other writes / DDL: **NONE**
- Column-level / PUBLIC revokes: **NONE**
- Policy / role / membership / sequence / default-privilege change: **NONE**
- Other tables / functions / triggers: **NONE**
- Flutter / backend / firmware / config change: **NONE**
- Deploy / commit / push: **NONE**
- Files written: **only this report**

---

## 8. Next Step

C-4 is now applied to TEST. Behavioral verification (negative INSERT tests, application compatibility, cleanup) requires your separate **Gate 3** authorization.

**STOP** — implementation and reporting complete. Awaiting Gate 3 authorization before running any behavioral or application tests.
