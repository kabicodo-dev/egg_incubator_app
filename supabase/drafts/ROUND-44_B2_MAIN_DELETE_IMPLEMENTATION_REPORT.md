# ROUND-44 — B2 MAIN Session DELETE Permission Implementation Report
## Applying the `incubator_sessions` DELETE restriction to MAIN

Date: 2026-11-27 · Round: 44 · Type: hosted implementation (MAIN only) + read-only post-verification
Target: **MAIN** — project `egg incubator`, ref `suopuhgtwyqkpupzvdng`
TEST: **not accessed, not modified**
Status: **IMPLEMENTED — B2 APPLIED — POST-CHANGE VERIFICATION PASSED**

---

## 1. Confirmed MAIN Project Reference

| Item | Value |
|---|---|
| Project ref | `suopuhgtwyqkpupzvdng` |
| `current_user` / `session_user` | `postgres` |
| Public table count | **4** (MAIN) |

---

## 2. Pre-Implementation Checks

| Check | Observed | Expected (Round-43) | Match |
|---|---|---|---|
| `incubator_sessions` owner | `postgres` | `postgres` | ✅ |
| RLS | enabled (`true`) | enabled | ✅ |
| RLS forced | `false` | `false` | ✅ |
| Table ACL | `{postgres=arwdDxtm/postgres, anon=arwdDxtm/postgres, authenticated=arwdDxtm/postgres, service_role=arwdDxtm/postgres}` | identical | ✅ |
| Column ACL count | 0 | 0 | ✅ |
| Row count | 1 | 1 | ✅ |
| Policies | `Allow all for authenticated users` (ALL), `Anyone can insert sessions`, `Anyone can read sessions`, `Anyone can update sessions` | identical | ✅ |

All preconditions matched; no stop condition triggered.

---

## 3. Exact SQL Executed and Result

```sql
BEGIN;
REVOKE DELETE ON TABLE public.incubator_sessions FROM anon;
REVOKE DELETE ON TABLE public.incubator_sessions FROM authenticated;
COMMIT;
```

**Result:** success. The CLI returned an empty `rows` set with no error; the post-change query confirms the change **committed**.

---

## 4. Before-and-After ACL

| Grant | Before | After |
|---|---|---|
| `postgres` | `arwdDxtm` | `arwdDxtm` (unchanged) |
| `anon` | `arwdDxtm` | **`arwDxtm`** (DELETE removed) |
| `authenticated` | `arwdDxtm` | **`arwDxtm`** (DELETE removed) |
| `service_role` | `arwdDxtm` | `arwdDxtm` (unchanged) |

The lowercase `d` (DELETE) bit is removed from `anon` and `authenticated` only. `postgres` and `service_role` retain full privileges.

---

## 5. Effective Privilege Verification

| Privilege | `anon` | `authenticated` | Expected |
|---|---|---|---|
| DELETE | **false** | **false** | false |
| SELECT | true | true | true |
| INSERT | true | true | true |
| UPDATE | true | true | true |

DELETE is denied for both roles; SELECT, INSERT, and UPDATE remain available.

---

## 6. Unchanged Database State

| Item | Value | Status |
|---|---|---|
| Table owner | `postgres` | unchanged |
| RLS | enabled, not forced | unchanged |
| Policy count | **4** | unchanged |
| Column ACL count | 0 | unchanged |
| Row count | **1** | unchanged (data untouched) |
| `service_role` / `postgres` ACL | full | unchanged |

Existing session data was not read, modified, or deleted. No RLS policy, permission, role, function, trigger, sequence, or other object was changed.

---

## 7. Rollback SQL (NOT EXECUTED)

```sql
-- ROLLBACK — NOT EXECUTED
BEGIN;
GRANT DELETE ON TABLE public.incubator_sessions TO anon;
GRANT DELETE ON TABLE public.incubator_sessions TO authenticated;
COMMIT;
```

Executed as `postgres` (the grantor), this restores the exact `arwdDxtm` ACL. Not applied.

---

## 8. Errors, Discrepancies, and Limitations

- **Errors:** none.
- **Discrepancies:** none. The result matches Round-43's expected before/after exactly.
- **Limitations:** no behavioral DELETE test was performed (deferred to separate authorization); no signed-JWT/PostgREST test was run; TEST was not used as a rehearsal (per Round-41).

---

## 9. Operation-Boundary Confirmation

**Explicit confirmation:** only the two authorized `REVOKE` statements were executed against MAIN, plus read-only pre/post verification queries. Nothing else was changed.

- MAIN: B2 REVOKE applied (committed)
- TEST: **NONE**
- Other GRANT / REVOKE: **NONE**
- Policy / role / membership / function / trigger / sequence / default-privilege change: **NONE**
- Other tables / schema: **NONE**
- Behavioral DELETE tests: **NONE**
- Flutter / firmware / auth / config change: **NONE**
- Migration / deployment / backup / restore / Git: **NONE**
- Files written: **only this report**

**STOP** — implementation and read-only verification complete. B2 is now live on MAIN. Awaiting further instruction.
