# ROUND-42 — B1 `active_settings` Security Readiness Investigation
## Read-only assessment of the safety-relevant settings table on MAIN

Date: 2026-11-27 · Round: 42 · Type: read-only hosted inspection (MAIN + TEST) + local source review
Target: **MAIN** — project `egg incubator`, ref `suopuhgtwyqkpupzvdng` · TEST comparison labeled separately
Status: **NOT READY for a permission-only least-privilege fix (write exposure requires a trusted authorization boundary)**

---

## 1. Confirmed Project Identity

| Item | Value |
|---|---|
| MAIN `current_user` / `session_user` | `postgres` |
| MAIN public table count | **4** (MAIN) |
| `active_settings` owner | `postgres` |
| RLS | enabled (`true`), not forced (`false`) |
| Row count | **1** (one active-settings row exists; values not read) |

Target positively confirmed as MAIN (4 tables); TEST was inspected separately and labeled as such.

---

## 2. Inspection Scope and Methods

Read-only `supabase db query --linked --project-ref <ref> "<SELECT>"` over: table ACL (`pg_class.relacl`), columns (`information_schema.columns`), policies (`pg_policies`), triggers/FKs (`pg_trigger`/`pg_constraint`), functions (`pg_proc`), effective privileges (`has_table_privilege`/`has_sequence_privilege`), column ACLs (`pg_attribute.attacl`), and row count (`count(*)`). Local Flutter source searched via grep + file read. **No INSERT/UPDATE/DELETE/DDL/GRANT/REVOKE was executed; no function/trigger was invoked; no settings values were read.**

---

## 3. MAIN `active_settings` Database Evidence

### 3.1 Structure

| Column | Type | Nullable | Default |
|---|---|---|---|
| `id` | bigint | NO | (identity) |
| `egg_type` | text | YES | null |
| `target_temperature` | numeric | YES | null |
| `target_humidity` | numeric | YES | null |
| `incubation_days` | integer | YES | null |

Primary key on `id`; identity sequence `active_settings_id_seq`. No triggers; no foreign keys; no functions reference this table (MAIN has 0 functions).

### 3.2 Table ACL (verbatim)

```
{postgres=arwdDxtm/postgres, anon=arwdDxtm/postgres, authenticated=arwdDxtm/postgres, service_role=arwdDxtm/postgres}
```

Grantor `postgres`; no grant option; no PUBLIC entry. `arwdDxtm` = INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN.

### 3.3 Effective privileges (grant level)

| Role | SELECT | INSERT | UPDATE | DELETE | Column ACLs | Sequence USAGE |
|---|---|---|---|---|---|---|
| `anon` | true | true | true | true | 0 | true |
| `authenticated` | true | true | true | true | 0 | true |

### 3.4 RLS policies (6, all PERMISSIVE)

| Policy | Cmd | Roles | USING / WITH CHECK |
|---|---|---|---|
| `Anyone can insert active settings` | INSERT | `{public}` | `true` (WITH CHECK) |
| `Anyone can read active settings` | SELECT | `{public}` | `true` |
| `Anyone can update active settings` | UPDATE | `{public}` | `true` |
| `Authenticated users can insert settings` | INSERT | `{authenticated}` | `true` |
| `Authenticated users can read settings` | SELECT | `{authenticated}` | `true` |
| `Authenticated users can update settings` | UPDATE | `{authenticated}` | `true` |

**No DELETE policy exists.**

### 3.5 Effective access (grant + RLS combined)

| Command | `anon` | `authenticated` |
|---|---|---|
| SELECT | allowed | allowed |
| INSERT | **allowed** | **allowed** |
| UPDATE | **allowed** | **allowed** |
| DELETE | **denied by RLS** (grant present, no policy) | **denied by RLS** (grant present, no policy) |

The safety-relevant exposure is **INSERT and UPDATE are open to any client**.

---

## 4. Flutter Application Requirements

All `active_settings` access is in `lib/services/supabase_service.dart` within `updateActiveSettings()`:

| Lines | Operation | Columns |
|---|---|---|
| 73–76 | SELECT `id` (find existing row) | `id` |
| 80–87 | UPDATE | `egg_type`, `target_temperature`, `target_humidity`, `incubation_days` |
| 89–94 | INSERT (when no row exists) | `egg_type`, `target_temperature`, `target_humidity`, `incubation_days` |

- **No `.delete()`** on `active_settings` anywhere in `lib/`.
- `updateActiveSettings()` is called from the settings/setup workflow (species selection, target temperature/humidity, incubation days).
- The app **requires** SELECT, INSERT, and UPDATE on `active_settings` — settings persistence is a core function.
- There is **no user or device isolation**: the table is a single global row (`row_count = 1`).

---

## 5. Security and Least-Privilege Assessment

### 5.1 Necessary vs unnecessary permissions

| Permission | App need | Assessment |
|---|---|---|
| SELECT | yes | required (find existing row) |
| INSERT | yes | required (create the single settings row) |
| UPDATE | yes | required (change setpoints) |
| DELETE | **no** | **unused** — grant present but no policy; app never deletes |
| TRUNCATE / REFERENCES / TRIGGER / MAINTAIN | no | excess, not reachable via PostgREST table API |

### 5.2 The core problem

- **Any client can modify safety-relevant settings.** With anonymous sign-in, every client obtains the `authenticated` role (Round-28: 64/65 users anonymous, all `authenticated`), and both PUBLIC and `authenticated` policies permit INSERT/UPDATE.
- **A permission-only restriction is NOT feasible without breaking the app**, because `updateActiveSettings()` legitimately INSERTs/UPDATEs the settings row. Revoking INSERT/UPDATE would break settings persistence.
- **No trust boundary exists.** The global single-row model has no ownership, device identity, or per-user isolation, so there is no way to distinguish the legitimate app from an arbitrary anonymous client.

### 5.3 What would actually fix it

- **Requires a trusted authorization boundary**: verified (non-anonymous) identity + ownership, or a server-side writer (e.g., an Edge Function using `service_role` with a real authorization check). This is an architectural change, not a grant/RLS tweak.
- **Anonymous-auth is the root cause**: while `signInAnonymously()` remains the app's auth model, any client is `authenticated`, so no policy keyed on role/`auth.uid()` can isolate the app.

### 5.4 Candidate changes (all NOT EXECUTED)

1. **Revoke the unused DELETE grant** (`REVOKE DELETE ON TABLE public.active_settings FROM anon, authenticated;`) — trivial, safe, analogous to C-4/B2, but **does not address** the settings-tampering risk. It only removes a dead privilege.
2. **Restrict INSERT/UPDATE** — **NOT feasible** without a trusted boundary; would break the app.
3. **Trusted backend / verified identity / ownership model** — the real fix; requires an architectural decision and is out of scope for a permission change.

---

## 6. TEST Comparison (strictly separate)

| Attribute | MAIN | TEST | Match? |
|---|---|---|---|
| Table ACL | `arwdDxtm` (grantor postgres) | `arwdDxtm` (grantor postgres) | ✅ identical |
| Columns | 5 (id, egg_type, target_temperature, target_humidity, incubation_days) | 5 (same) | ✅ identical |
| Policies | 6 permissive (no DELETE) | 6 permissive (no DELETE) | ✅ identical |
| Owner / RLS | postgres / on, not forced | postgres / on | ✅ |
| Row count | 1 | 0 | differs (data only) |

**`active_settings` is identical between MAIN and TEST** (unlike `incubator_sessions`, which diverged — Round-41). TEST would therefore be a valid rehearsal mirror for any grant-level change on this table. No alignment was performed.

---

## 7. Final Readiness Conclusion

**NOT READY for a permission-only least-privilege fix.**

The safety-relevant risk (any client can INSERT/UPDATE `active_settings`) is **real and confirmed**, but it **cannot be closed by a permission change** because the Flutter app legitimately requires SELECT + INSERT + UPDATE on this table. Closing it requires a trusted authorization boundary — verified identity + ownership, or a server-side writer — which is an architectural decision, not a grant/RLS adjustment.

**Clarifications:**
- The only unnecessary privilege on this table is **DELETE** (grant present, no policy, app never deletes), which is a trivial cleanup analogous to C-4/B2 but does **not** mitigate the settings-write risk.
- Removing a privilege alone would **not** make the table secure; the exposure is the write path itself, which the app depends on.

**Recommendation:** treat B1 as an architectural item (trusted boundary / verified auth), not a quick permission fix. If desired, the trivial DELETE-grant cleanup could proceed independently, but it should not be conflated with B1.

---

## 8. Limitations and Unresolved Questions

1. **Settings values were not read** — only `count(*)`; no PII/credentials/setpoint values were exposed.
2. **No signed-JWT/PostgREST end-to-end test** was performed (read-only grant/policy analysis only).
3. **Unresolved:** whether the prototype will remain anonymous-auth (if it moves to verified auth + ownership, B1 becomes tractable).
4. **Unresolved:** whether a trusted backend (Edge Function + `service_role`) is acceptable for settings writes.

---

## 9. Operation-Boundary Confirmation

**Explicit confirmation:** only read-only SELECT catalog/metadata queries were executed against MAIN and TEST. No data, schema, policy, grant, role, or membership was changed.

- MAIN: read-only SELECT only · TEST: read-only SELECT only (separate comparison)
- INSERT / UPDATE / DELETE / TRUNCATE / DDL / GRANT / REVOKE: **NONE**
- Policy / role / membership / function / trigger / sequence / default-privilege change: **NONE**
- Application / firmware / config / credential change: **NONE**
- Migration / deployment / hardware / Git: **NONE**
- Files written: **only this report**

**STOP** — investigation complete. No change was proposed for execution. Awaiting review and explicit authorization before any permission change or architectural decision.
