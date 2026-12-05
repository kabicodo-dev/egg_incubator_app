# ROUND-33 — TEST C-4 Pre-Check and ACL Snapshot
## Read-only Gate 2A inspection of `public.sensor_readings` on TEST

Date: 2026-11-26 · Round: 33 · Type: read-only hosted inspection (TEST only) + documentation
Target: **TEST** — project `smarthatch-test`, ref `zbwntspdecngnicllwlw`
MAIN: **not contacted, not inspected**
Status: **PRECHECK COMPLETE — ALL C-4 PRECONDITIONS CONFIRMED — NO REVOKE EXECUTED**

---

## 1. Executive Summary

The Gate 2A read-only inspection was completed against **TEST only**. Every C-4 precondition stated in Round-32 was confirmed:

| Precondition | Result |
|---|---|
| Project is TEST (9 tables, not MAIN's 4) | **Confirmed** |
| Executor has revocation authority | **Confirmed** — executor is `postgres`, which is the table owner **and** the ACL grantor |
| No explicit column-level INSERT grants | **Confirmed** — `pg_attribute.attacl` is empty |
| No `PUBLIC` INSERT grant | **Confirmed** — relacl has no PUBLIC entry |
| No SECURITY DEFINER / function write path to `sensor_readings` | **Confirmed** — no function body references the table |
| No table triggers on `sensor_readings` | **Confirmed** |
| Effective INSERT currently `true` for both roles | **Confirmed** (expected pre-change state) |
| Original ACL snapshot captured | **Captured verbatim below** |

**Conclusion:** the C-4 SQL is unchanged and safe to apply in Gate 2B. No blocker was found.

**One material observation (not a blocker):** TEST now contains **22 functions and 9 tables** (the paused machine-centric package's objects), whereas the 2026-10-30 catalog showed only `rls_auto_enable`. This drift does **not** affect C-4, because `sensor_readings` itself still carries the **original** permissive policies and full grants, and none of the 22 functions references `sensor_readings`. It is documented in §8 for awareness.

**No SQL was written; no REVOKE/GRANT was executed.**

---

## 2. Scope and Authorization

**Authorized (Gate 2A):** read-only pre-check queries against TEST only — §5.4 column ACLs, §5.6 grantor/executor, §5.8 functions/triggers/INSERT paths, §5.9 roles/membership/PUBLIC, §5.10 effective privileges, §6.4 ACL snapshot — plus saving evidence and preparing a recommendation.

**Not performed:** any SQL write or DDL; no REVOKE/GRANT; no policy/role/membership/privilege change; no MAIN access; no Flutter/backend/firmware/config change; no deploy/commit/push.

**Method:** `supabase db query --linked --project-ref zbwntspdecngnicllwlw "<SELECT>"`. Every statement executed was a `SELECT` over catalog/metadata or aggregate counts. No individual sensor row was retrieved (`row_count` is a count only).

---

## 3. Target Project Confirmation (TEST)

| Item | Value |
|---|---|
| `current_database()` | `postgres` |
| `current_user` / `session_user` | `postgres` |
| Public table count | **9** (TEST) |
| Public tables | `active_settings`, `incubation_access_audit`, `incubation_memberships`, `incubation_notifications`, `incubation_ownership`, `incubation_results`, `incubator_presets`, `incubator_sessions`, `sensor_readings` |

The presence of the five `incubation_*` tables (and 9 total) confirms this is **TEST**, not MAIN (which has 4).

---

## 4. `sensor_readings` Permission Findings

| Attribute | Value |
|---|---|
| Owner | `postgres` |
| RLS | enabled (`relrowsecurity = true`) |
| RLS forced | `false` |
| Row count | **0** |
| Raw `relacl` (verbatim) | `{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}` |

**Table privilege decode** (`arwdDxtm`): `a`=INSERT, `r`=SELECT, `w`=UPDATE, `d`=DELETE, `D`=TRUNCATE, `x`=REFERENCES, `t`=TRIGGER, `m`=MAINTAIN. The `m` flag indicates a PostgreSQL 15+ server.

**Grantor / grantee interpretation:** each entry is `grantee=privileges/grantor`, so `anon=arwdDxtm/postgres` means `anon` holds all eight privileges **granted by `postgres`**. There is no `*` (no `WITH GRANT OPTION`), so `is_grantable = false`. There is **no PUBLIC entry** (no leading `=…/` token).

**Policies (unchanged, matching MAIN):**

| Policy | Cmd | Roles | USING / WITH CHECK |
|---|---|---|---|
| `Anyone can insert sensor readings` | INSERT | `{public}` | `true` (WITH CHECK) |
| `Anyone can read sensor readings` | SELECT | `{public}` | `true` (USING) |

**Column ACLs:** the expanded `aclexplode(attacl)` query returned **zero rows**, i.e. `pg_attribute.attacl` is NULL/empty for all columns. **There are no explicit column-level grants.** A table-level `REVOKE INSERT` is therefore sufficient; the conditional column-level revoke (§6.2 of Round-32) is **not needed**.

---

## 5. Grantor and Executor Findings

| Item | Value |
|---|---|
| Table owner | `postgres` |
| ACL grantor (all entries) | `postgres` |
| `current_user` (executor) | `postgres` |
| `session_user` | `postgres` |
| `is_postgres_member` | `true` |
| `is_supabase_admin_member` | `false` |
| `is_super` | `false` |

**Conclusion:** the executor **is** the grantor and the table owner (`postgres`). A `REVOKE INSERT … FROM anon, authenticated` executed by the current session will succeed without any `SET ROLE`. The absence of superuser status is irrelevant because the owner may revoke privileges it granted on its own table.

---

## 6. Role Membership, Inheritance, and PUBLIC Privileges

**Role attributes:**

| Role | inherit | super | bypassrls | canlogin |
|---|---|---|---|---|
| `anon` | true | false | false | false |
| `authenticated` | true | false | false | false |
| `authenticator` | **false** | false | false | true |
| `postgres` | true | false | true | true |
| `service_role` | true | false | true | false |
| `supabase_admin` | true | **true** | true | true |

**Memberships (direct):**

| Member | Member of | Admin option |
|---|---|---|
| `authenticator` | `anon` | false |
| `authenticator` | `authenticated` | false |
| `authenticator` | `service_role` | false |

**Interpretation:**

- `anon` and `authenticated` have **no memberships** of their own; their only implicit source of privileges beyond direct grants is `PUBLIC`.
- `authenticator` is the standard PostgREST switch role (a member of `anon`/`authenticated`/`service_role`, with `rolinherit=false` so it does not inherit their privileges); it adds no INSERT to the client roles.
- There is **no `PUBLIC` grant** on `sensor_readings` (confirmed in §4's relacl).

**Conclusion:** no role-membership or PUBLIC path confers INSERT on `anon`/`authenticated` beyond the direct grant being revoked. §5.9 is satisfied.

---

## 7. SECURITY DEFINER and Other INSERT-Path Findings

**Functions (public/private):** 22 routines exist — `rls_auto_enable`, 8 `incubation_*`, and 13 `shared_*` — all owner `postgres`, most `SECURITY DEFINER`. A search of function bodies (`pg_proc.prosrc ILIKE '%sensor_readings%'`) returned **zero rows**: **no function references `sensor_readings`**, so there is no SECURITY DEFINER (or invoker) function write path to the table.

**Triggers on `sensor_readings`:** none (the non-internal `pg_trigger` set for the table is empty).

**Event triggers:** only Supabase system event triggers — `ensure_rls`, `pgrst_ddl_watch`, `pgrst_drop_watch`, `issue_graphql_placeholder`, `issue_pg_cron_access`, `issue_pg_graphql_access`, `issue_pg_net_access`. None writes to `sensor_readings`.

**Conclusion:** C-4's client-grant revocation is not bypassed by any SECURITY DEFINER function or trigger. §5.8 is satisfied.

---

## 8. Effective INSERT and SELECT Privilege Results (pre-change)

```
anon_insert          = true
auth_insert          = true
anon_select          = true
auth_select          = true
anon_any_col_insert  = true
auth_any_col_insert  = true
```

As expected: both roles currently hold INSERT (table and any-column) and SELECT. This is the pre-change baseline against which Gate 3 will verify denial.

---

## 9. Recommended C-4 SQL (unchanged)

Because no column-level grants, no PUBLIC grant, and no SECURITY DEFINER path exist, the C-4 proposal is **unchanged** and is exactly:

```sql
-- PROPOSED — NOT EXECUTED
BEGIN;

REVOKE INSERT ON TABLE public.sensor_readings FROM anon;
REVOKE INSERT ON TABLE public.sensor_readings FROM authenticated;

COMMIT;
```

- **No column-level revoke** is required (`attacl` empty).
- **No `PUBLIC` revoke** is required (no PUBLIC grant).
- **No policy change**, no other privilege change, no sequence/default-privilege change.

The execution environment needs no `SET ROLE`: the current session is already `postgres`, the grantor and owner.

---

## 10. Rollback Procedure (based on the captured snapshot)

**Captured original state:**

```text
Table ACL: {postgres=arwdDxtm/postgres,
            anon=arwdDxtm/postgres,
            authenticated=arwdDxtm/postgres,
            service_role=arwdDxtm/postgres}
Column ACL: none (attacl empty)
Owner: postgres · Grantor: postgres · is_grantable: false
```

**Rollback** (restores exactly the removed INSERT grant, at table level, grantor `postgres`, no grant option):

```sql
-- PROPOSED — NOT EXECUTED — ROLLBACK
BEGIN;

GRANT INSERT ON TABLE public.sensor_readings TO anon;
GRANT INSERT ON TABLE public.sensor_readings TO authenticated;

COMMIT;
```

**Why this is exact:** C-4 removes only the `a` (INSERT) bit of `arwdDxtm`. Re-granting `INSERT` by the same grantor (`postgres`) yields the original `anon=arwdDxtm/postgres` and `authenticated=arwdDxtm/postgres` entries. Every other privilege, column ACL, and grantor entry is untouched, so the ACL matches the snapshot. Verify by re-reading `relacl` and `has_table_privilege(...) = true`.

---

## 11. Unexpected Findings and Blockers

### Blockers
**None.** All six stop conditions from the authorization were checked and none triggered:
- No PUBLIC INSERT grant. ✓
- No unexpected column-level INSERT grants. ✓
- Executor has sufficient revocation authority. ✓
- No unexpected SECURITY DEFINER / INSERT path. ✓
- Original ACL captured reliably. ✓
- No result differs materially from the Round-32 assumptions for the C-4 scope. ✓

### Material observation (does not block C-4, surfaced for review)
TEST currently holds **22 functions and 9 tables** — the machine-centric package's `incubation_*` and `shared_*` objects — whereas the local 2026-10-30 catalog recorded only `rls_auto_enable`. This is a **drift from that historical snapshot**, and it means TEST is no longer a "4-table / 0-function" mirror of MAIN. It does **not** affect C-4 because:

1. `sensor_readings` retains the **original** two permissive policies and full `arwdDxtm` grants (the machine-centric re-gating — `sensor_readings_select_members` policy and grant revokes — is **not** present);
2. none of the 22 functions references `sensor_readings`.

This drift is relevant to the broader "MAIN vs TEST parity" assumption but is outside C-4's scope. It may warrant a separate review if a future round relies on TEST mirroring MAIN exactly.

---

## 12. Operation-Boundary Confirmation

**Explicit confirmation:** only read-only `SELECT` catalog/metadata queries were executed against TEST. No data, schema, policy, grant, role, or membership was changed.

- TEST access: **read-only SELECT only**
- MAIN access: **NONE**
- SQL write / DDL: **NONE**
- REVOKE / GRANT: **NONE**
- Policy / role / membership / privilege change: **NONE**
- Individual sensor rows retrieved: **NONE** (aggregate count only)
- Credential / secret inspection: **NONE**
- Flutter / backend / firmware / config change: **NONE**
- Deploy / commit / push: **NONE**
- Files written: **only this report**

**STOP** — pre-check and documentation only. The `REVOKE` statements were **not** executed. Awaiting Gate 2B authorization.
