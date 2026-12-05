# ROUND-46 — MAIN Inert-Grant Cleanup Implementation Report
## Removing unused client grants on `active_settings` and `incubator_presets`

Date: 2026-11-27 · Round: 46 · Type: hosted implementation (MAIN only) + read-only verification
Target: **MAIN** — project `egg incubator`, ref `suopuhgtwyqkpupzvdng`
TEST: connection check only — **not modified**
Status: **IMPLEMENTED — INERT-GRANT CLEANUP APPLIED — VERIFICATION PASSED**

---

## 1. Phase 1 — Connection Check Results (read-only)

| Project | Ref | Connected | Executor | Public tables |
|---|---|---|---|---|
| MAIN | `suopuhgtwyqkpupzvdng` | ✅ | `postgres` | 4 |
| TEST | `zbwntspdecngnicllwlw` | ✅ | `postgres` | 9 |

Both projects were positively identified and reached via `supabase db query` running as `postgres`. Only harmless read-only catalog queries were run. No credentials, connection strings, or secrets were read or recorded.

---

## 2. Phase 2 — MAIN Pre-Implementation Checks

| Check | Observed | Expected (Round-45) | Match |
|---|---|---|---|
| Project ref | `suopuhgtwyqkpupzvdng` (4 tables) | MAIN | ✅ |
| Executor | `postgres` | `postgres` | ✅ |
| `active_settings` ACL | `{postgres=arwdDxtm, anon=arwdDxtm, authenticated=arwdDxtm, service_role=arwdDxtm}` | identical | ✅ |
| `incubator_presets` ACL | `{postgres=arwdDxtm, anon=arwdDxtm, authenticated=arwdDxtm, service_role=arwdDxtm}` | identical | ✅ |
| `active_settings` column ACLs | 0 | 0 | ✅ |
| `incubator_presets` column ACLs | 0 | 0 | ✅ |
| `active_settings` policies | 6 | 6 | ✅ |
| `incubator_presets` policies | 1 | 1 | ✅ |

No precondition differed; the change proceeded.

---

## 3. Phase 3 — Exact SQL Executed and Result

```sql
BEGIN;

REVOKE DELETE
ON TABLE public.active_settings
FROM anon, authenticated;

REVOKE INSERT, UPDATE, DELETE
ON TABLE public.incubator_presets
FROM anon, authenticated;

COMMIT;
```

**Result:** success. The CLI returned an empty `rows` set with no error; the post-change query confirms the change **committed**.

---

## 4. Before-and-After ACLs

| Table | Grant | Before | After |
|---|---|---|---|
| `active_settings` | `anon` | `arwdDxtm` | **`arwDxtm`** (DELETE removed) |
| | `authenticated` | `arwdDxtm` | **`arwDxtm`** (DELETE removed) |
| | `postgres` / `service_role` | `arwdDxtm` | `arwdDxtm` (unchanged) |
| `incubator_presets` | `anon` | `arwdDxtm` | **`rDxtm`** (INSERT/UPDATE/DELETE removed) |
| | `authenticated` | `arwdDxtm` | **`rDxtm`** |
| | `postgres` / `service_role` | `arwdDxtm` | `arwdDxtm` (unchanged) |

`rDxtm` = SELECT (`r`) retained; TRUNCATE (`D`), REFERENCES (`x`), TRIGGER (`t`), MAINTAIN (`m`) were **not** in this round's authorized scope and remain (out of scope; they are RLS/PostgREST-inert).

---

## 5. Phase 4 — Verification Results

### `active_settings`

| Privilege | `anon` | `authenticated` | Expected |
|---|---|---|---|
| SELECT | true | true | retained |
| INSERT | true | true | retained |
| UPDATE | true | true | retained |
| DELETE | **false** | **false** | revoked |

### `incubator_presets`

| Privilege | `anon` | `authenticated` | Expected |
|---|---|---|---|
| SELECT | true | true | retained |
| INSERT | **false** | **false** | revoked |
| UPDATE | **false** | **false** | revoked |
| DELETE | **false** | **false** | revoked |

### Unchanged state

- `postgres` and `service_role` grants: **unchanged** (full `arwdDxtm`).
- RLS policies: **unchanged** (7 total — 6 on `active_settings`, 1 on `incubator_presets`).
- Data: `active_settings` = 1 row, `incubator_presets` = 3 rows — **unchanged**.
- No other table or database object was changed.

---

## 6. Errors, Discrepancies, and Limitations

- **Errors:** none.
- **Discrepancies:** none.
- **Limitations:** this is defense-in-depth cleanup only — the revoked grants were already RLS-denied (no matching policies), so effective access did not change. It does **not** address the B1 settings-write or B5 read-visibility risks (those require the deferred ownership/auth work).

---

## 7. Confirmation: TEST Was Not Modified

TEST was accessed only for a read-only connection check (Phase 1). No SQL write, grant, policy, role, or schema change was made to TEST.

---

## 8. Operation-Boundary Confirmation

**Explicit confirmation:** only the authorized `REVOKE` statements were executed on MAIN, plus read-only connection and verification queries. Nothing else was changed.

- MAIN: inert-grant REVOKEs applied (committed)
- TEST: connection check only (read-only SELECT) — **not modified**
- Other GRANT / REVOKE: **NONE**
- Policy / role / membership / function / trigger / sequence / default-privilege change: **NONE**
- Other tables / schema / data: **NONE**
- Behavioral tests: **NONE**
- Flutter / firmware / auth / config / credential change: **NONE**
- Migration / deployment / backup / restore / Git: **NONE**
- Files written: **only this report**

**STOP** — implementation and read-only verification complete. Awaiting further instruction.
