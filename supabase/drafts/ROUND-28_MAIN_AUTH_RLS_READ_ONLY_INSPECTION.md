# ROUND-28 — MAIN Authentication and RLS Read-Only Security Inspection
## Metadata-based access-control assessment of the four-table MAIN schema

Date: 2026-11-26 · Round: 28 · Type: read-only hosted inspection + local documentation
Target: **MAIN only** — project `egg incubator`, ref `suopuhgtwyqkpupzvdng`
TEST: **not contacted, not inspected**

---

## 1. Executive summary

**The MAIN access-control posture is effectively open.** All four tables have RLS **enabled but not forced**, and all **13 policies are PERMISSIVE with `USING (true)` / `WITH CHECK (true)`** — i.e. they impose no row-level restriction. Both `anon` and `authenticated` also hold **all seven table privileges** (`SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER`) on every table.

Because the Flutter app signs in **anonymously**, and Supabase assigns anonymous users the **`authenticated`** role, the app — and any other client that signs in anonymously — receives the `Allow all for authenticated users` policy on `incubator_sessions`, which includes **DELETE**. A client using only the public anon key (no sign-in) is limited to the `PUBLIC` policies: it can read all four tables, insert/update settings, insert/update sessions, and insert sensor readings, but cannot delete sessions.

**Concrete consequences (metadata-based, not an exploit demonstration):**

- Anyone with the public anon key can **read every row** in all four tables.
- Anyone can **change the active setpoints** (`active_settings`) — a safety-relevant capability for an incubator.
- Anyone can **insert fake sensor readings** (`sensor_readings`).
- Anyone can **create and complete sessions**; an anonymous sign-in can also **delete sessions**.
- Presets are correctly **read-only** for clients (no write policy).
- `TRUNCATE` is granted but is **not reachable through PostgREST's table API**; it is a latent privilege, not a demonstrated path.
- RLS is **not forced**, so the `postgres` owner (and any owner-role credential) bypasses RLS entirely.

**Verdict:** this is a prototype-grade access model, not a production security posture. No exploit was executed; this is a policy/grant metadata assessment.

---

## 2. Inspection scope and authorization boundaries

**Authorized and performed (read-only):**

| Activity | Method | Status |
|---|---|---|
| Anonymous-auth evidence | `auth.users` counts/roles/timestamps (no PII) | Done |
| Auth config availability | `auth.instances` presence check | Done |
| RLS status | `pg_class.relrowsecurity` / `relforcerowsecurity` | Done |
| Policy definitions | `pg_policies` (all 13) | Done |
| Table grants | `information_schema.role_table_grants` | Done |
| Column grants | `information_schema.column_privileges` | Done |
| Sequence/schema grants | `pg_class`/`pg_namespace` ACLs | Done |
| Object baseline | table/view/function/policy counts | Done |
| Security advisors | `supabase db advisors --type security` | Done |

**Not performed (and not authorized):** any INSERT/UPDATE/DELETE/TRUNCATE; any DDL; any policy/grant/role/auth change; migrations; backup/restore; app/firmware changes; credential/`.env`/`.temp` inspection; Docker/Postgres/Supabase startup; Git; TEST inspection; any PostgREST request or exploit attempt.

**Access path:** `supabase db query --linked --project-ref suopuhgtwyqkpupzvdng "<SELECT …>"` (Management API). Every statement executed was a `SELECT` over catalog/metadata or non-PII counts. No secret values were retrieved or displayed.

**Queries executed (all SELECT-only):**

1. `pg_class` RLS/owner for the four tables.
2. `pg_policies` for the four tables.
3. `information_schema.role_table_grants` for `anon`/`authenticated`.
4. `pg_class`/`pg_namespace` ACLs for sequences and schema (incl. `PUBLIC`).
5. `information_schema.column_privileges` (+ `PUBLIC` table grants check).
6. `information_schema.columns` for `auth.instances`/`auth.users`.
7. `auth.users` counts, roles, and min/max `created_at` where `is_anonymous`.
8. `auth.instances` row/config-length count.
9. Object counts: tables/views/functions/policies.
10. `supabase db advisors --type security`.

**Untrusted-data note:** the CLI marked all result sets as untrusted database content. No instruction-like content was present; none was acted upon.

---

## 3. Authentication findings

### 3.1 Anonymous authentication is real and in use

| Evidence | Value | Status |
|---|---|---|
| `auth.users` total | 65 | VERIFIED |
| `auth.users` with `is_anonymous = true` | **64** | VERIFIED |
| Role stored for those 64 users | **`authenticated`** (64/64) | VERIFIED |
| Anonymous user creation range | 2026-09-18 14:30:55Z → 2026-10-31 05:03:43Z | VERIFIED |
| App startup path | `signInAnonymously()` at `lib/main.dart:37` | VERIFIED (source) |
| Security advisor | `auth_allow_anonymous_sign_ins` WARN on all four tables | VERIFIED (advisor) |

**Interpretation:** the app's anonymous sign-in creates real `auth.users` rows whose JWT role is `authenticated`. Therefore the `authenticated` policies — not the `anon` policies alone — govern the app's effective access. This is the single most important finding of this round.

**Current enabled/disabled state of anonymous sign-ins:** **INFERRED enabled.** 64 anonymous identities exist and the app depends on the feature, but the live provider setting was not directly readable (see 3.2). The setting must have been enabled when those users were created; whether it remains enabled today is inferred, not read.

### 3.2 Auth provider and JWT configuration

| Item | Result | Status |
|---|---|---|
| `auth.instances` rows | **0** | VERIFIED |
| `raw_base_config` | absent (no row) | VERIFIED |
| Anonymous sign-in setting (live value) | not readable from DB | **NOT VERIFIED** |
| Provider settings (email/phone/OAuth) | not readable from DB | **NOT VERIFIED** |
| JWT expiry | not readable from DB | **NOT VERIFIED** |
| Refresh-token rotation / reuse interval | not readable from DB | **NOT VERIFIED** |

`auth.instances` is empty in this project, so provider/JWT configuration is not stored in a queryable table here. Reading it would require the Management API auth-config endpoint, which this round did not call (it was not part of the authorized query path and would need its own explicit scope). These values are therefore **NOT VERIFIED**, not assumed.

### 3.3 Other auth observations

- **Leaked-password protection is disabled** (advisor `auth_leaked_password_protection`, WARN). This affects password-based auth only; it is irrelevant to the current anonymous model but relevant to the draft verified-email service if it is ever wired.
- **Draft verified-email auth is not operational** — `account_auth_service.dart:63–66` states it is deliberately not wired; `main.dart` still uses anonymous sign-in. It is **not** a live security control and was not validated as one.
- **No service-role key was inspected or found in app source** — this round did not scan for secrets; that remains a separate check.

---

## 4. RLS status for the four MAIN tables

| Table | RLS enabled | RLS forced | Owner | Status |
|---|---|---|---|---|
| `active_settings` | **true** | **false** | `postgres` | VERIFIED |
| `incubator_presets` | **true** | **false** | `postgres` | VERIFIED |
| `incubator_sessions` | **true** | **false** | `postgres` | VERIFIED |
| `sensor_readings` | **true** | **false** | `postgres` | VERIFIED |

**Enabled ≠ protected.** RLS is active for non-owner roles (`anon`, `authenticated`), so policies do gate their access. But:

- **`relforcerowsecurity = false`** means the table owner (`postgres`) bypasses RLS. Any owner-role credential can read/write everything regardless of policy.
- Because every policy is `PERMISSIVE` with `true`, RLS currently provides **no row filtering** — it only determines *which commands* are allowed, and the policies allow nearly all of them.

Object baseline (VERIFIED): `public` has **4 tables, 0 views, 0 functions, 13 policies**. With no views or functions, there is no SECURITY DEFINER path in `public` that could bypass RLS.

---

## 5. Complete inventory of all 13 policies

All 13 are **PERMISSIVE** (no RESTRICTIVE policies exist). `roles` is as reported by `pg_policies` (`{public}` = applies to every role, including `anon` and `authenticated`).

| # | Table | Policy | Cmd | Roles | USING | WITH CHECK | Effect |
|---|---|---|---|---|---|---|---|
| 1 | `active_settings` | Anyone can insert active settings | INSERT | `{public}` | — | `true` | Any role may insert any row |
| 2 | `active_settings` | Anyone can read active settings | SELECT | `{public}` | `true` | — | Any role may read all rows |
| 3 | `active_settings` | Anyone can update active settings | UPDATE | `{public}` | `true` | *(none → USING)* | Any role may update any row |
| 4 | `active_settings` | Authenticated users can insert settings | INSERT | `{authenticated}` | — | `true` | Redundant allow for signed-in users |
| 5 | `active_settings` | Authenticated users can read settings | SELECT | `{authenticated}` | `true` | — | Redundant allow for signed-in users |
| 6 | `active_settings` | Authenticated users can update settings | UPDATE | `{authenticated}` | `true` | *(none → USING)* | Redundant allow for signed-in users |
| 7 | `incubator_presets` | Anyone can read presets | SELECT | `{public}` | `true` | — | Any role may read all presets |
| 8 | `incubator_sessions` | Allow all for authenticated users | **ALL** | `{authenticated}` | `true` | `true` | Signed-in users may SELECT/INSERT/UPDATE/**DELETE** any session |
| 9 | `incubator_sessions` | Anyone can insert sessions | INSERT | `{public}` | — | `true` | Any role may insert any session |
| 10 | `incubator_sessions` | Anyone can read sessions | SELECT | `{public}` | `true` | — | Any role may read all sessions |
| 11 | `incubator_sessions` | Anyone can update sessions | UPDATE | `{public}` | `true` | *(none → USING)* | Any role may update any session |
| 12 | `sensor_readings` | Anyone can insert sensor readings | INSERT | `{public}` | — | `true` | Any role may insert any reading |
| 13 | `sensor_readings` | Anyone can read sensor readings | SELECT | `{public}` | `true` | — | Any role may read all readings |

**Notes on semantics:**

- For `UPDATE`, when `WITH CHECK` is omitted PostgreSQL uses the `USING` expression for the new row as well; here that is `true`, so any updated values are accepted.
- `roles = {public}` means the policy applies to *all* roles, including `anon` and `authenticated`; it is not limited to unauthenticated requests.
- There are **no DELETE policies** on `active_settings`, `incubator_presets`, or `sensor_readings`, so those deletes are denied by RLS (despite the DELETE grant).
- `incubator_sessions` is the only table with an **ALL** policy, and it is scoped to `authenticated` — which includes anonymous sign-ins.

---

## 6. Grant and privilege inventory

### 6.1 Schema

| Grantee | Privilege | Status |
|---|---|---|
| `PUBLIC` | `USAGE` on `public` | VERIFIED |
| `anon` | `USAGE` on `public` | VERIFIED |
| `authenticated` | `USAGE` on `public` | VERIFIED |

### 6.2 Table privileges

Both `anon` and `authenticated` hold **all seven** privileges on **all four** tables: `SELECT`, `INSERT`, `UPDATE`, `DELETE`, `TRUNCATE`, `REFERENCES`, `TRIGGER` (all `is_grantable = NO`).

| Table | `anon` | `authenticated` |
|---|---|---|
| `active_settings` | SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER | same |
| `incubator_presets` | same seven | same seven |
| `incubator_sessions` | same seven | same seven |
| `sensor_readings` | same seven | same seven |

No `PUBLIC` table-level grants were returned.

### 6.3 Column privileges

Column-level grants mirror the table grants: for every column, `anon` and `authenticated` have `INSERT`, `SELECT`, `UPDATE`, `REFERENCES`. (No column-level `DELETE`/`TRUNCATE` exists — those are table-level only.) This adds no capability beyond the table grants.

### 6.4 Sequence privileges

For each identity sequence (`active_settings_id_seq`, `incubator_presets_id_seq`, `incubator_sessions_id_seq`, `sensor_readings_id_seq`), `anon` and `authenticated` hold `SELECT`, `UPDATE`, `USAGE`. This supports inserts into the `bigint identity` primary keys.

### 6.5 What the grants mean

Table grants are **necessary but not sufficient** for access: RLS policies still decide which rows/commands succeed. The grants are nonetheless **broader than the app needs** — the app never deletes sessions, never inserts sensor readings, and never writes presets, yet the privileges exist for all of them.

---

## 7. Policy and privilege risk analysis

### 7.1 Effective access matrix

"`anon`" = public key, no sign-in (JWT role `anon`). "`authenticated`" = any signed-in user, **including anonymous sign-in** (the app's case).

| Table | `anon` (no sign-in) | `authenticated` (incl. anonymous app) | App actually needs |
|---|---|---|---|
| `active_settings` | SELECT, INSERT, UPDATE | SELECT, INSERT, UPDATE | SELECT, INSERT, UPDATE |
| `incubator_presets` | SELECT | SELECT | SELECT |
| `incubator_sessions` | SELECT, INSERT, UPDATE | SELECT, INSERT, UPDATE, **DELETE** | SELECT, INSERT, UPDATE |
| `sensor_readings` | SELECT, INSERT | SELECT, INSERT | **SELECT only** |

### 7.2 Risks by category

| Risk | Assessment | Basis |
|---|---|---|
| **Unrestricted reads** | **Present.** All rows of all four tables are readable by anyone with the public key. | Policies #2, #5, #7, #10, #13 (`USING true`, roles `public`) |
| **Unrestricted inserts** | **Present** for settings, sessions, sensor readings. Presets are safe (no insert policy). | #1, #4, #9, #12 |
| **Unauthorized updates** | **Present** for settings and sessions (any row). Sensor readings and presets are not updatable (no update policy). | #3, #6, #11 |
| **Destructive deletes** | **Present on sessions** for `authenticated` (including anonymous sign-in). No delete policy on the other three tables. | #8 (`ALL`, `authenticated`) |
| **Settings modification** | **Present and safety-relevant.** Anyone can overwrite target temperature/humidity/days. | #1/#3/#4/#6 |
| **Sensor-reading insertion** | **Present.** Anyone can fabricate readings; the app never inserts them. | #12 |
| **Session creation/completion** | **Present.** Anyone can create or complete a batch; the global unique index limits *concurrent active* rows but does not prevent an attacker from completing the active batch. | #8, #9, #11 + `incubator_sessions_single_active` |
| **`TRUNCATE`** | **Latent, not demonstrated.** Granted to both roles, and RLS does not apply to TRUNCATE — but PostgREST's table API does not expose TRUNCATE. No functions exist to call it. | §6.2; 0 functions |
| **RLS bypass by owner** | **Present.** `relforcerowsecurity = false`; `postgres` owner bypasses all policies. | §4 |
| **Cross-tenant leakage** | **Not applicable in the current model** — there is one global batch, so there is no per-user data to isolate. The lack of isolation is a design choice, not a bug in this model. | Round-23 §1A / `BE-01` D1–D3 |

### 7.3 What was *not* demonstrated

No request was sent to PostgREST, and no write/delete was attempted. This is a **metadata-based** assessment. The matrix above follows directly from PostgreSQL policy/grant semantics and from the verified fact that anonymous users carry the `authenticated` role. It should be confirmed behaviorally (under separate authorization) before being treated as a penetration-test result.

---

## 8. Comparison against current Flutter application requirements

| App operation | Code reference | Required privilege | Available? | Excess? |
|---|---|---|---|---|
| Read presets | `getPresets()` `supabase_service.dart:56–62` | SELECT on `incubator_presets` | Yes | No |
| Read/insert/update active settings | `updateActiveSettings()` `:66–96` | SELECT, INSERT, UPDATE on `active_settings` | Yes | No |
| Read active session | `getActiveSession()` `:204–213` | SELECT on `incubator_sessions` | Yes | No |
| Create session | `createSession()` `:125–168` | INSERT on `incubator_sessions` | Yes | No |
| Read history/by-id/stats | `:191–283` | SELECT on `incubator_sessions` | Yes | No |
| Complete session | `completeSession()` `:232–245` | UPDATE on `incubator_sessions` | Yes | No |
| Read latest sensor reading | `getLatestReading()` `:287–296` | SELECT on `sensor_readings` | Yes | No |
| **Delete session** | — (app never deletes) | DELETE on `incubator_sessions` | **Yes (excess)** | **Yes** |
| **Insert sensor reading** | — (app never inserts) | INSERT on `sensor_readings` | **Yes (excess)** | **Yes** |
| **Write presets** | — (app never writes) | INSERT/UPDATE on presets | No (correctly denied) | — |
| **Delete settings/presets/readings** | — (app never deletes) | DELETE | No (no policy) | — |

**Conclusion:** the app's required operations are all permitted. The posture is **over-permissive in exactly two places** — session DELETE for signed-in users and sensor-reading INSERT for everyone — plus broad reads and settings writes that are inherent to the current global anonymous model.

---

## 9. Findings classified as VERIFIED, NOT VERIFIED, or INFERRED

### VERIFIED (directly observed this round)

1. MAIN `public` has exactly 4 tables, 0 views, 0 functions, 13 policies.
2. All four tables have RLS **enabled** and **not forced**; owner is `postgres`.
3. All 13 policies are **PERMISSIVE**; every `USING`/`WITH CHECK` is `true` or absent (effectively `true`).
4. `anon` and `authenticated` each hold all seven table privileges on all four tables.
5. Column privileges mirror table grants (`INSERT/SELECT/UPDATE/REFERENCES`).
6. `anon` and `authenticated` hold `SELECT/UPDATE/USAGE` on all four identity sequences; `PUBLIC`/`anon`/`authenticated` have `USAGE` on schema `public`.
7. `auth.users` contains **65 users, 64 anonymous**, all with role **`authenticated`**, created 2026-09-18 → 2026-10-31.
8. `auth.instances` has **0 rows** (no queryable auth config).
9. Security advisors flag anonymous access policies on all four tables and flag leaked-password protection as disabled.

### INFERRED (strong evidence, not directly read)

1. **Anonymous sign-ins are currently enabled.** 64 anonymous identities exist and the app calls `signInAnonymously()`, but the live provider setting was not read.
2. **The app's effective role is `authenticated`.** This follows from the stored role of all 64 anonymous users; the JWT role claim itself was not decoded.
3. **Effective command access** in §7.1 follows from PostgreSQL policy semantics applied to the verified policies/roles; it was not exercised.

### NOT VERIFIED (inaccessible or not attempted)

1. Live anonymous sign-in provider toggle value.
2. Email/phone/OAuth provider settings.
3. JWT expiry and refresh-token rotation/reuse configuration.
4. Behavioral confirmation of any write/delete path (no PostgREST request sent).
5. Whether any owner-role credential is exposed anywhere (no secret scan performed).
6. Whether `TRUNCATE` is reachable by any non-PostgREST path (no functions exist; not tested).
7. Any `auth.users` PII — deliberately not retrieved.

---

## 10. Outstanding risks and recommended next steps

### Risks (in priority order)

1. **Safety-relevant settings tampering** — anyone can change incubator target temperature/humidity. Highest operational risk.
2. **Session deletion by any signed-in user** — `Allow all for authenticated users` includes DELETE; an anonymous sign-in can erase history.
3. **Sensor-data fabrication** — anyone can insert readings; the app has no writer, so all inserts are suspect by definition.
4. **Full read exposure** — all history/settings/readings are readable with the public key.
5. **RLS not forced** — owner-role bypass; a leaked DB credential is catastrophic.
6. **Excessive grants** — TRUNCATE/REFERENCES/TRIGGER and DELETE/INSERT beyond app needs.
7. **Auth config unverified** — JWT/provider settings unknown; leaked-password protection off (future email auth).
8. **No behavioral confirmation** — the matrix is metadata-derived; a controlled negative test is still needed.

### Recommended next steps (none executed; each needs separate authorization)

1. **Design (not apply) a least-privilege policy set**: SELECT-only presets; SELECT/INSERT/UPDATE settings; SELECT/INSERT/UPDATE sessions; SELECT-only sensor readings for the app; reserve INSERT for a trusted producer.
2. **Decide whether session DELETE should exist at all**; if not, drop the `ALL` policy for `authenticated` and replace it with command-specific policies.
3. **Remove unnecessary grants** (`TRUNCATE`, `REFERENCES`, `TRIGGER`, and DELETE where unused) — grants are not a substitute for RLS, but least privilege reduces blast radius.
4. **Consider `FORCE ROW LEVEL SECURITY`** after confirming no legitimate owner-role path depends on bypass.
5. **Read the Management API auth config** under explicit authorization to close the JWT/provider gaps.
6. **Behaviorally confirm** the matrix on TEST (or a disposable project) with negative tests, never on production data.
7. **Do not wire the draft email auth** until its own RLS/ownership design is reviewed; enabling it without per-user policies would not improve isolation.

**Important:** none of these is a production change in this round. The approved architecture (Round-23 §1A) authorizes no SQL, policy, grant, or auth modification.

---

## 11. Operation-boundary confirmation

**Explicit confirmation:** no database data, schema, policy, grant, authentication setting, application source, configuration, or hardware was modified.

- Data modification (INSERT/UPDATE/DELETE/TRUNCATE): **NONE**
- DDL (CREATE/ALTER/DROP): **NONE**
- Policy / grant / role / auth-config change: **NONE**
- Migration or package execution: **NONE**
- Backup / restore: **NONE**
- Credential / `.env` / `.temp` / secret inspection: **NONE** (only non-PII counts, roles, and timestamps were read from `auth.users`; no emails, passwords, tokens, or keys)
- Application / firmware / config change: **NONE**
- Docker / PostgreSQL / Supabase service startup: **NONE**
- Hardware connection/operation: **NONE**
- Git commit/push/merge/deploy: **NONE**
- TEST project access: **NONE**
- Files written: **only this report**

**Inspection method:** `supabase db query --linked --project-ref suopuhgtwyqkpupzvdng` with SELECT-only catalog/metadata queries, plus `supabase db advisors --type security`. No PostgREST request, no write, no exploit attempt.

**STOP** — this round is inspection and documentation only. No remediation, integration testing, backup, restore, or further stage was started. Awaiting explicit user review and separate authorization.
