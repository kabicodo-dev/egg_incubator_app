# ROUND-37 — MAIN C-4 Implementation Report
## Applying the approved `sensor_readings` INSERT restriction to MAIN

Date: 2026-11-26 · Round: 37 · Type: hosted implementation (MAIN only) + read-only post-verification
Target: **MAIN** — project `egg incubator`, ref `suopuhgtwyqkpupzvdng`
TEST: **not accessed, not modified**
Status: **IMPLEMENTED — C-4 APPLIED — POST-CHANGE VERIFICATION PASSED**

---

## 1. Target and Execution Role

| Item | Value |
|---|---|
| `current_user` / `session_user` | `postgres` |
| Public table count | **4** (MAIN) |
| `sensor_readings` owner | `postgres` |

Target positively confirmed as **MAIN**; the executing role is `postgres`, which is the table owner and the ACL grantor (verified in Round-36).

---

## 2. Pre-Execution ACL Verification

Pre-execution read-only check returned:

| Check | Observed | Expected (Round-36) | Match |
|---|---|---|---|
| `sensor_readings` relacl | `{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}` | identical | ✅ |
| Explicit column ACL count | **0** | 0 | ✅ |
| Owner | `postgres` | `postgres` | ✅ |
| Table count | 4 | 4 | ✅ |

No column-level ACLs or unexpected PUBLIC grants had appeared. All stop conditions were checked; none triggered.

---

## 3. Exact SQL Executed and Result

```sql
BEGIN;
REVOKE INSERT ON TABLE public.sensor_readings FROM anon;
REVOKE INSERT ON TABLE public.sensor_readings FROM authenticated;
COMMIT;
```

**Result:** success. The CLI returned an empty `rows` set with no error; the subsequent post-change query confirms the change **committed**.

---

## 4. Post-Change Privilege Verification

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

**Table ACL after change:**

`{postgres=arwdDxtm/postgres, anon=rwdDxtm/postgres, authenticated=rwdDxtm/postgres, service_role=arwdDxtm/postgres}`

The `a` (INSERT) bit is removed from `anon` and `authenticated` only. `postgres` and `service_role` remain `arwdDxtm` (unchanged). This is byte-for-byte the same result produced on TEST in Round-34.

---

## 5. Confirmation of Unchanged Policies and Unrelated Privileges

- **Policies unchanged:** both `Anyone can insert sensor readings` (INSERT, PERMISSIVE) and `Anyone can read sensor readings` (SELECT, PERMISSIVE) remain. No RLS policy was dropped.
- **RLS status unchanged:** enabled (`relrowsecurity = true`), not forced (`relforcerowsecurity = false`).
- **Ownership unchanged:** `postgres`.
- **Other tables unchanged:** `anon` still has INSERT on `incubator_sessions`, `active_settings`, and `incubator_presets` (all `true`).
- **`service_role` unchanged:** still holds INSERT on `sensor_readings` (`true`).
- **No column-level revoke, no PUBLIC revoke, no other permission change** was performed.

---

## 6. Errors, Deviations, and Limitations

- **Errors:** none.
- **Deviations:** none. Only the two approved `REVOKE` statements were executed.
- **Limitations:** behavioral INSERT tests and application tests were **not** performed under this authorization; those require a separate verification authorization (as on TEST in Round-35).

---

## 7. Operation-Boundary Confirmation

**Explicit confirmation:** only the two approved `REVOKE` statements were executed against MAIN, plus read-only pre/post verification queries. Nothing else was changed.

- MAIN: C-4 REVOKE applied (committed)
- TEST: **NONE**
- Other GRANT / REVOKE: **NONE**
- Policy / role / membership / function / trigger / sequence / default-privilege change: **NONE**
- Other tables / schema: **NONE**
- Behavioral INSERT / application tests: **NONE**
- Backup created / restore initiated: **NONE**
- App / config / firmware change: **NONE**
- Migration / deployment / hardware / Git: **NONE**
- Files written: **only this report**

**STOP** — implementation and reporting complete. C-4 is now live on MAIN. Awaiting separate authorization for behavioral verification.
