# ROUND-43 — B2 MAIN Session DELETE Final Readiness Verification
## Independent re-verification that B2 remains ready for MAIN implementation

Date: 2026-11-27 · Round: 43 · Type: read-only hosted inspection (MAIN only) + local source review
Target: **MAIN** — project `egg incubator`, ref `suopuhgtwyqkpupzvdng`
TEST: **not inspected** (Round-41 established TEST is not a valid rehearsal mirror)
Status: **READY FOR SEPARATE MAIN IMPLEMENTATION AUTHORIZATION**

---

## 1. Project Identity (positively confirmed)

| Item | Value |
|---|---|
| `current_user` / `session_user` | `postgres` |
| Public table count | **4** (MAIN) |
| `incubator_sessions` owner | `postgres` |
| RLS | enabled (`true`), not forced (`false`) |
| Row count | **1** |

Target confirmed as MAIN by its reference (`suopuhgtwyqkpupzvdng`) and 4-table inventory. TEST was not inspected.

---

## 2. Current MAIN Permissions (re-verified this round)

### 2.1 Table ACL (verbatim)

```
{postgres=arwdDxtm/postgres, anon=arwdDxtm/postgres, authenticated=arwdDxtm/postgres, service_role=arwdDxtm/postgres}
```

Grantor `postgres`; no grant option; no PUBLIC entry.

### 2.2 Effective privileges (grant level)

| Role | DELETE | INSERT | UPDATE | SELECT | Column ACLs |
|---|---|---|---|---|---|
| `anon` | true | true | true | true | 0 |
| `authenticated` | true | true | true | true | 0 |

### 2.3 RLS policies (all PERMISSIVE)

| Policy | Cmd | Roles | USING / WITH CHECK |
|---|---|---|---|
| `Allow all for authenticated users` | **ALL** | `{authenticated}` | `true` / `true` |
| `Anyone can insert sessions` | INSERT | `{public}` | `true` (WITH CHECK) |
| `Anyone can read sessions` | SELECT | `{public}` | `true` |
| `Anyone can update sessions` | UPDATE | `{public}` | `true` |

Effective DELETE: `authenticated` **can** delete (grant + `ALL` policy); `anon` is denied by RLS (no PUBLIC DELETE policy).

### 2.4 Dependencies

- Triggers on `incubator_sessions`: **none**.
- Foreign keys on `incubator_sessions`: **none**.
- Functions referencing `incubator_sessions`: **none** (MAIN has 0 functions).
- Role memberships: `authenticator` → `anon`, `authenticated`, `service_role`; no indirect DELETE path.

---

## 3. Current-vs-Round-40 Comparison

| Item | Round-40 | Round-43 (now) | Match? |
|---|---|---|---|
| Table count | 4 | 4 | ✅ |
| Owner | postgres | postgres | ✅ |
| RLS | on, not forced | on, not forced | ✅ |
| ACL | `arwdDxtm` (grantor postgres) | `arwdDxtm` (grantor postgres) | ✅ |
| Policies | 4 (ALL + public I/S/U) | 4 (same) | ✅ |
| DELETE grant (anon/auth) | true | true | ✅ |
| Column ACLs | 0 | 0 | ✅ |
| Triggers / FKs | 0 | 0 | ✅ |
| Functions | 0 | 0 | ✅ |
| Memberships | authenticator→anon/auth/svc | same | ✅ |
| Row count | 1 | 1 | ✅ |
| App `.delete()` | none | none | ✅ |

**No drift since Round-40. The MAIN evidence is current.**

---

## 4. Flutter Application Compatibility (re-verified against current source)

- **`.delete()` search across `lib/`:** **zero matches.**
- **All `incubator_sessions` operations** (in `lib/services/supabase_service.dart`): INSERT (`createSession` :147), SELECT (`getSessions` :193, `getActiveSession` :206, `getSessionById` :221, stats :251/:259/:268), UPDATE (`completeSession` :238).
- **Completion workflow:** `completeSession()` is an **UPDATE** (sets `status='Completed'`), not DELETE.
- **No direct or indirect deletion method exists.** No application feature depends on DELETE.

---

## 5. Proposed SQL (PROPOSED ONLY — NOT EXECUTED)

### Implementation

```sql
BEGIN;
REVOKE DELETE ON TABLE public.incubator_sessions FROM anon;
REVOKE DELETE ON TABLE public.incubator_sessions FROM authenticated;
COMMIT;
```

### Rollback

```sql
BEGIN;
GRANT DELETE ON TABLE public.incubator_sessions TO anon;
GRANT DELETE ON TABLE public.incubator_sessions TO authenticated;
COMMIT;
```

### Precondition verification (all hold against current evidence)

- ✅ Current ACL is `arwdDxtm`; revoking the `d` (DELETE) bit yields `arwDxtm`, and re-granting restores `arwdDxtm` exactly — the rollback is precise.
- ✅ No column-level or PUBLIC DELETE grant exists (DELETE is table-level; 0 column ACLs; no PUBLIC entry).
- ✅ No application workflow requires DELETE (source-verified).
- ✅ The `"Allow all for authenticated users"` (ALL) policy can remain unchanged — the missing table privilege will block client DELETE (the policy becomes inert for DELETE, exactly as C-4's INSERT policy did for `sensor_readings`).
- ✅ SELECT, INSERT, and UPDATE are unaffected (only the DELETE bit is removed).
- ✅ No new dependency appeared since Round-40.

### Expected before-and-after

| Role | Before (DELETE) | After (DELETE) |
|---|---|---|
| `anon` | true (grant; RLS-denied) | **false** (grant removed) |
| `authenticated` | true (grant + ALL policy → allowed) | **false** (grant removed) |
| SELECT / INSERT / UPDATE | unchanged | unchanged |

---

## 6. Risk and Recovery Assessment

**What the change addresses:** any `authenticated` client (which includes every anonymous sign-in) can currently DELETE any session — erasing history or removing the active row (bypassing the single-active guard). Revoking the DELETE grant closes this.

**What it does not address:** session INSERT/UPDATE exposure (create/complete tampering), settings writes (B1), full read visibility (B5), and anonymous-auth identity (B4). These remain separate items.

**Impact on existing sessions/workflows:** none. The change is a metadata-only grant revoke; it does not touch the 1 existing session row or any data. The app's create/read/complete flows (INSERT/SELECT/UPDATE) are unaffected.

**Backup/recovery:** sufficient for this change. The rollback is a single exact `GRANT` (verified by the current ACL). Platform backup availability remains unverified (Round-36), but a full backup is not required for a reversible metadata-only change.

**Remaining blockers:** none for B2 itself. (TEST rehearsal is not applicable per Round-41; implementation should proceed directly on MAIN under separate authorization.)

**Not claimed:** this does not make the database production-ready; it only closes one client privilege.

---

## 7. Final Decision

**READY FOR SEPARATE MAIN IMPLEMENTATION AUTHORIZATION.**

### Verification steps for a later authorized implementation

1. **Pre-check:** confirm `relacl` = `arwdDxtm`, executor `postgres`, `column_acl_count = 0`, `row_count = 1`.
2. **Execute** the two `REVOKE DELETE` statements (in one transaction).
3. **Post-check (read-only):** `has_table_privilege(... 'DELETE')` = `false` for both roles; SELECT/INSERT/UPDATE still `true`; `relacl` = `arwDxtm` for `anon`/`authenticated`; `postgres`/`service_role` unchanged; 4 policies unchanged; owner/RLS unchanged.
4. **Behavioral (separate authorization):** `SET LOCAL ROLE authenticated; DELETE ...` → expect `42501`.

### Remaining limitations

- No populated-delete or signed-JWT/PostgREST end-to-end test has been performed (read-only grant/policy analysis only).
- Round-41 means TEST cannot be used as a rehearsal mirror; the change would go directly to MAIN.

---

## 8. Operation-Boundary Confirmation

**Explicit confirmation:** only read-only SELECT catalog/metadata queries were executed against MAIN. No data, schema, policy, grant, role, or membership was changed.

- MAIN: read-only SELECT only · TEST: **NONE**
- INSERT / UPDATE / DELETE / TRUNCATE / DDL / GRANT / REVOKE: **NONE**
- Policy / role / membership / function / trigger / sequence / default-privilege change: **NONE**
- Application / firmware / config / credential change: **NONE**
- Migration / deployment / hardware / backup / restore / Git: **NONE**
- Files written: **only this report**

**STOP** — readiness re-verified. The proposed SQL was **not** executed. Awaiting explicit implementation authorization.
