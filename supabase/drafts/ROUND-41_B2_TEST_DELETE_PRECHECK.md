# ROUND-41 — B2 `incubator_sessions` DELETE Restriction — TEST Read-Only Pre-Check
## Verifying TEST's current state before any B2 rehearsal

Date: 2026-11-26 · Round: 41 · Type: read-only hosted inspection (TEST only) + documentation
Target: **TEST** — project `smarthatch-test`, ref `zbwntspdecngnicllwlw`
MAIN: **not accessed**
Status: **NOT READY — BLOCKERS REMAIN (TEST has diverged from MAIN for this table)**

---

## 1. Objective and Target Confirmation

Verify TEST's current permissions and policies for `public.incubator_sessions` and determine whether the proposed B2 DELETE restriction can be safely rehearsed on TEST.

| Item | Value |
|---|---|
| `current_user` / `session_user` | `postgres` |
| Public table count | **9** (TEST) |
| `incubator_sessions` owner | `postgres` |
| RLS | enabled (`true`), not forced (`false`) |
| Row count | **1** |

Target positively confirmed as **TEST** (9 tables). MAIN was not accessed.

---

## 2. Inspection Methods (all read-only SELECT)

`supabase db query --linked --project-ref zbwntspdecngnicllwlw "<SELECT>"` queries over: table ACL (`pg_class.relacl`), columns (`information_schema.columns`), policies (`pg_policies`), triggers (`pg_trigger`), functions (`pg_proc`), privileges (`has_table_privilege`), column ACLs (`pg_attribute.attacl`), and row count (`count(*)`). No INSERT/UPDATE/DELETE/DDL/GRANT/REVOKE was executed.

---

## 3. Current `incubator_sessions` ACL (verbatim)

```
{postgres=arwdDxtm/postgres, anon=arwdDxtm/postgres, authenticated=arwdDxtm/postgres, service_role=arwdDxtm/postgres}
```

Grantor `postgres`; no grant option; no PUBLIC entry. **The grants are identical to MAIN** (`arwdDxtm` includes DELETE).

**Effective table privileges (grant level):**

| Role | DELETE | INSERT | UPDATE | SELECT |
|---|---|---|---|---|
| `anon` | true | true | true | true |
| `authenticated` | true | true | true | true |

Explicit column ACL count = **0** (no column-level grants).

---

## 4. RLS Policies — CRITICAL DIVERGENCE FROM MAIN

TEST's `incubator_sessions` policies are the **machine-centric owner-gated set**, not MAIN's permissive set:

| Policy | Cmd | Roles | USING / WITH CHECK |
|---|---|---|---|
| `incubator_sessions_delete_owner` | DELETE | `{authenticated}` | `incubation_is_owner(id)` |
| `incubator_sessions_insert` | INSERT | `{authenticated}` | `(owner_user_id = auth.uid())` |
| `incubator_sessions_select` | SELECT | `{authenticated}` | `((owner_user_id = auth.uid()) OR incubation_can_read(id))` |
| `incubator_sessions_update_owner` | UPDATE | `{authenticated}` | `incubation_is_owner(id)` |

**Key implications:**

- DELETE is gated to **owners only** (`incubation_is_owner(id)`), not open.
- `anon` has **no** DELETE policy (all four are `{authenticated}`), so `anon` DELETE is denied by RLS.
- `authenticated` DELETE requires ownership — **not** the permissive `ALL` that MAIN grants.

---

## 5. Schema and Dependency Findings (further divergence)

### Columns

TEST `incubator_sessions` has **9 columns**, including **`owner_user_id uuid`** (nullable). MAIN has **8 columns** and **no `owner_user_id`** (Round-40).

### Triggers

Three owner-management triggers exist on TEST (none on MAIN):

- `incubation_sessions_assign_owner_trg` (BEFORE INSERT) → `incubation_sessions_assign_owner()`
- `incubation_sessions_register_owner_trg` (AFTER INSERT) → `incubation_sessions_register_owner()`
- `incubator_sessions_lock_owner_trg` (BEFORE UPDATE) → `incubator_sessions_lock_owner()`

### Functions referencing the table (all SECURITY DEFINER, owner `postgres`)

- `incubation_results_apply_approval`
- `shared_review_result`
- `shared_submit_result`

These are result-approval/review/submit paths, not session-delete paths. TEST has 22 functions in total (Round-33); MAIN has 0.

### Role memberships

Consistent with Round-33 (this session, TEST): `authenticator` → `anon`, `authenticated`, `service_role`; `anon`/`authenticated` have no other memberships; no PUBLIC grant.

---

## 6. Comparison with Round-40 MAIN Assessment

| Attribute | MAIN (Round-40) | TEST (Round-41) | Match? |
|---|---|---|---|
| Table ACL | `arwdDxtm` (grantor postgres) | `arwdDxtm` (grantor postgres) | ✅ identical |
| Owner | `postgres` | `postgres` | ✅ |
| RLS | on, not forced | on, not forced | ✅ |
| Row count | 1 | 1 | ✅ |
| Columns | 8 (no `owner_user_id`) | 9 (has `owner_user_id`) | ❌ |
| DELETE policy | `"Allow all for authenticated users"` (ALL) | `incubator_sessions_delete_owner` (owner-gated) | ❌ |
| INSERT/SELECT/UPDATE policies | permissive `{public}` | owner/member-gated `{authenticated}` | ❌ |
| Triggers | 0 | 3 (owner assign/register/lock) | ❌ |
| Functions | 0 | 22 (incl. ownership helpers) | ❌ |

**The grants are identical; the policies, schema, and dependencies are not.**

---

## 7. Proposed REVOKE and Rollback (based on the actual TEST ACL)

Because the ACL is identical to MAIN, the grant-level statements are the same:

```sql
-- PROPOSED — NOT EXECUTED
BEGIN;
REVOKE DELETE ON TABLE public.incubator_sessions FROM anon;
REVOKE DELETE ON TABLE public.incubator_sessions FROM authenticated;
COMMIT;
```

```sql
-- PROPOSED — NOT EXECUTED — ROLLBACK
BEGIN;
GRANT DELETE ON TABLE public.incubator_sessions TO anon;
GRANT DELETE ON TABLE public.incubator_sessions TO authenticated;
COMMIT;
```

However, the **observed effect** of these statements differs between the projects:

- **MAIN:** revoking DELETE removes the only thing that lets any `authenticated` client delete any session (the permissive `ALL` policy). This is a meaningful, app-safe restriction.
- **TEST:** DELETE is already constrained to owners by `incubator_sessions_delete_owner`, so revoking the grant removes a ceiling that the owner-gated policy already limits. It does **not** reproduce MAIN's pre-change scenario.

---

## 8. Discrepancies and Limitations

1. **Primary blocker — schema/policy divergence.** TEST's `incubator_sessions` has been re-gated by the machine-centric package (`owner_user_id`, owner triggers, owner-based policies), while MAIN retains the original permissive schema. A TEST rehearsal would therefore not faithfully validate MAIN's B2.
2. **Round-40 inference was incorrect.** Round-40 inferred (from Round-20 "identical tables" + Round-33 sensor findings) that TEST's sessions likely still matched MAIN. That inference was wrong for `incubator_sessions` — the machine-centric re-gating was applied to sessions (but not to `sensor_readings`, which is why C-4's rehearsal was valid).
3. **Row count = 1** on both projects, so neither table is empty; the change would operate on live data (though no data is modified by a REVOKE).

---

## 9. Conclusion

**NOT READY — BLOCKERS REMAIN.**

TEST is **not** a faithful rehearsal environment for MAIN's B2, because TEST's `incubator_sessions` has diverged from MAIN (owner-based RLS, extra `owner_user_id` column, owner-management triggers, and ownership functions). Rehearsing the DELETE revoke on TEST would not reproduce or validate MAIN's permissive-`ALL`-policy scenario.

**A decision is required before proceeding.** Options for consideration (none executed, each needs its own authorization):

1. **Rehearse B2 directly on MAIN**, relying on the already-complete Round-40 characterization (exact ACL, no app DELETE usage, exact `GRANT` rollback) rather than on TEST.
2. **First align TEST's `incubator_sessions` to MAIN** (revert the machine-centric gating on TEST) before rehearsal — a TEST schema change requiring separate authorization.
3. **Defer B2** and reconsider the broader TEST-vs-MAIN divergence before any further session-table work.

No blocker was repaired and no change was made.

---

## 10. Operation-Boundary Confirmation

**Explicit confirmation:** only read-only SELECT catalog/metadata queries were executed against TEST. No data, schema, policy, grant, role, or membership was changed.

- TEST: read-only SELECT only
- MAIN: **NONE**
- INSERT / UPDATE / DELETE / TRUNCATE / DDL / GRANT / REVOKE: **NONE**
- Policy / role / membership / function / trigger / sequence / default-privilege change: **NONE**
- Application / firmware / config / credential change: **NONE**
- Migration / deployment / hardware / Git: **NONE**
- Files written: **only this report**

**STOP** — pre-check complete. The proposed SQL was **not** executed. Awaiting review and a decision on how to proceed given the TEST/MAIN divergence.
