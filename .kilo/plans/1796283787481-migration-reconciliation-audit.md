# SmartHatch — Migration Reconciliation Audit (MAIN + TEST)

**MODE: PLAN MODE — READ-ONLY INVESTIGATION**  
**Plan file:** `.kilo/plans/1796283787481-migration-reconciliation-audit.md`  
**Branch:** `cha-branch2` (tracking `origin/cha-branch2`)  
**Do not implement or execute anything.** Stop after presenting this report.

---

## 0. Correction Areas Addressed

This revision addresses all 10 correction areas:

| # | Correction Area | Coverage |
|---|-----------------|----------|
| 1 | API key vs PostgreSQL role | §1.2 — anon API key does not determine PostgreSQL role; role is determined by request authentication state (JWT) |
| 2 | RLS policy analysis | §3 — per-migration policy diff; permissive vs restrictive policy composition |
| 3 | Privilege hardening matrix | §4 — table-level and column-level GRANT/REVOKE per migration |
| 4 | SEC-05 writer architecture | §4.4 — no trusted hardware-writer implementation or credential identified in repo; external ESP32 firmware not independently verified |
| 5 | `user_id` vs `owner_user_id` conflict | §7 — ownership-model redundancy risk on TEST; not automatically a SQL syntax/execution conflict |
| 6 | CLI/access status | §11 — Windows laptop had Supabase CLI 2.118.0 verified; Kilo Code environment reportedly unavailable; `.env` absence does not prove no connection possible |
| 7 | App compatibility matrix | §8 — per-migration impact on Flutter code paths |
| 8 | Deployment risk reassessment | §9 — updated risk levels considering partial manual application |
| 9 | Evidence classification upgrades | §11 — historical reports vs fresh verification gaps |
| 10 | Migration file tracking status | §2 — 4 untracked migration files; 1 empty migration |

---

## 0.5 Executive Decisions

| # | Decision | Status | Rationale |
|---|---|---|---|
| D1 | No migration may be applied to MAIN or TEST until fresh live read-only verification is complete | DECIDED | Manual operations (C-4, Round 44, Round 46) diverge from migration files; replay risks redundancy or conflict |
| D2 | SEC-01 (`20261203000100_sec01_authorization_hardening.sql`) and SEC-04 (`20261203000000_sec04_owner_completion_guard.sql`) are TEST-only | DECIDED | File headers explicitly state TEST only, NOT for MAIN; MAIN runs legacy anonymous model |
| D3 | `user_id` vs `owner_user_id` on TEST is an architectural redundancy risk, not a SQL syntax/execution conflict | DECIDED | `ADD COLUMN IF NOT EXISTS` won't fail, but creates two unsynchronized owner columns; existing TEST policies use `owner_user_id` |
| D4 | Publishable/anon API key does not determine PostgreSQL role | DECIDED | Role is determined by JWT/session state; anon key is present on every request regardless of user state |
| D5 | `completeSession()` and `updateActiveSettings()` have different auth protections | DECIDED | `completeSession()` checks verified session before DB write; `updateActiveSettings()` has no client-side auth check |

---

## 0.6 Ordered Task List

| # | Phase | Task | Owner | Prerequisite |
|---|---|---|---|---|
| 1 | Phase 1 | Establish read-only DB access to MAIN (`suopuhgtwyqkpupzvdng`) | DBA / User | DBA access authorization |
| 2 | Phase 1 | Establish read-only DB access to TEST (`zbwntspdecngnicllwlw`) | DBA / User | DBA access authorization |
| 3 | Phase 1 | Read current ACLs, policies, RLS status on all MAIN tables (§14.4) | DBA | Task 1 |
| 4 | Phase 1 | Read current ACLs, policies, RLS status on all TEST tables (§14.4) | DBA | Task 2 |
| 5 | Phase 1 | Compare live state against §16 Validation Criteria | DBA | Tasks 3–4 |
| 6 | Phase 1 | Report validation results; go/no-go for Phase 2 | DBA | Task 5 |
| 7 | Phase 2 | Decide divergence handling: document manual REVOKEs in new migrations vs update existing vs accept | Team | Task 6 = GO |
| 8 | Phase 2 | Resolve `user_id` vs `owner_user_id` redundancy on TEST | Mary (backend) | Task 6 = GO |
| 9 | Phase 3 | Apply `20261130092600_active_settings_singleton.sql` to MAIN and TEST | DBA | Tasks 7–8 complete; validation criteria pass |
| 10 | Phase 3 | Apply `20261202000000_sec05_trusted_sensor_ingestion.sql` to MAIN and TEST | DBA | Task 7 complete; Ally answers Open Questions Q1–Q5 (§15) |
| 11 | Phase 4 | Apply SEC-01/SEC-04 hardening to TEST only | DBA | Tasks 9–10 complete; SHARE-01 baseline verified live |
| 12 | Phase 4 | Confirm deployed Flutter app establishes verified-user sessions on MAIN | Kath (Flutter) | Before any MAIN owner-based hardening |

---

## 0.7 Risk Register

| # | Risk | Impact | Mitigation |
|---|---|---|---|
| R1 | Applying migration without fresh live verification | Breaks app; repeats manual operations | D1 — no migration without fresh verification |
| R2 | Redundant REVOKEs on MAIN (Round 44/46 already revoked DELETE on sessions/settings) | Confusing privilege state; potential errors | D1 + Phase 2 divergence resolution (Task 7) |
| R3 | TEST SHARE-01 owner/monitor policies conflict with hardening migrations | Breaks TEST owner/monitor model | D2 — TEST only; verify SHARE-01 live first (Task 4) |
| R4 | SEC-05 revokes INSERT but no trusted hardware writer exists | Breaks ESP32 hardware data path | D1 + Ally answers Q1–Q5 (§15) before Task 10 |
| R5 | Deployed app doesn't establish verified-user sessions | `completeSession()` breaks on MAIN | D4 + Kath confirmation (Task 12) before any MAIN hardening |
| R6 | `active_settings` has >1 row on MAIN or TEST | Singleton index creation fails | §16 validation check on row count (Task 5) |

---

## 0.8 Phase Readiness Checklist

**Phase 1 (Fresh Verification):**
- [ ] DBA access authorized for MAIN and TEST
- [ ] Read-only client (psql or Supabase CLI) available and authenticated
- [ ] No database writes will be performed

**Phase 2 (Migration File Reconciliation):**
- [ ] Phase 1 validation criteria all passed
- [ ] Team agrees on divergence handling approach
- [ ] `user_id` vs `owner_user_id` resolution decided

**Phase 3 (Candidate Migrations):**
- [ ] Phase 2 complete
- [ ] Ally confirms hardware writer path for SEC-05 (if applying SEC-05)
- [ ] Row count verified: `active_settings` has 0 or 1 rows on MAIN and TEST

**Phase 4 (Architectural Migrations):**
- [ ] Phase 3 complete
- [ ] SHARE-01 baseline verified live on TEST
- [ ] Deployed Flutter app confirmed to establish verified-user sessions (before any MAIN owner-based hardening)

---

## 1. Executive Summary

This audit reconciles SmartHatch's Supabase migration files against documented historical database operations on MAIN (`suopuhgtwyqkpupzvdng`, "egg incubator", 4 tables) and TEST (`zbwntspdecngnicllwlw`, "smarthatch-test", 9 tables).

**Critical finding:** Several `REVOKE` operations were executed directly against the hosted databases (C-4 on MAIN+TEST, Round 44 on MAIN, Round 46 on MAIN) but are **not represented in any migration file**. All hardening migration files show `STATUS: PENDING` in their headers, yet some of their intended operations have already been applied manually. The migration files and the live databases have diverged.

**Secondary finding:** MAIN and TEST have diverged structurally. MAIN runs the legacy 4-table anonymous model; TEST runs the SHARE-01 per-session model (9 tables, 23 functions). Some migrations target TEST only and would break MAIN if applied.

**Bottom line:** No pending migration can be confidently applied to MAIN or TEST right now without fresh live database verification and without risk of repeating already-executed operations or breaking the app.

### 1.2 Supabase API keys, JWTs, and PostgreSQL roles (Correction A)

The Flutter app initializes Supabase with `publishableKey: config.normalizedAnonKey` (lib/main.dart:37-40). This is the Supabase publishable/anon API key — it authenticates the client to the Supabase API endpoint but does **not** by itself determine which PostgreSQL role a database request executes as.

The PostgreSQL role is determined by the request's authentication/session state:

| Request state | Supabase Auth session | JWT | PostgreSQL role |
|---|---|---|---|
| No session, no Auth user | None | None | `anon` |
| Signed-in registered user (email confirmed) | Present, valid | User JWT with authenticated claim | `authenticated` |
| Signed-in anonymous Auth user | Present, valid | User JWT with anonymous claim | `authenticated` |
| Session expired or missing | None/expired | None/invalid | `anon` |

Key distinctions:

- **Publishable/anon API key** — client-to-Supabase API authentication; present on every request regardless of user state.
- **Supabase Auth session** — local session object maintained by the Flutter Supabase client.
- **JWT** — the token issued by Supabase Auth after sign-in; carries user claims and role information.
- **PostgreSQL `anon` role** — used when no valid Auth session/JWT is present.
- **PostgreSQL `authenticated` role** — used when a valid Supabase Auth JWT is present, including for anonymous Auth users.
- **Supabase anonymous Auth user** — still an authenticated Supabase Auth user; uses the `authenticated` PostgreSQL role with an anonymous-user claim.

The application signs users in through Supabase Auth (`AccountAuthService.signUp`, `signInWithPassword` in lib/services/account_auth_service.dart), retains the session, and uses the same `Supabase.instance.client` for database requests. Sessions can be restored on app restart and can expire or be signed out.

For `completeSession()` and `updateActiveSettings()`, the source-code behavior differs:

**`completeSession()` (lib/services/supabase_service.dart:268-303):**

| Question | Answer from source code |
|---|---|
| Authentication checks | Requires `currentUser != null`, `currentSession != null`, session not expired, user not anonymous, email not null/empty, `emailConfirmedAt != null` |
| Valid Supabase session required | Yes — throws `SessionNotActiveException` before any DB write if checks fail |
| Verified email checked | Yes — `emailConfirmedAt == null` causes rejection |
| Same authenticated Supabase client | Yes — uses `Supabase.instance.client` |
| Expected PostgreSQL role when session valid | `authenticated` (via the user's JWT) |
| Session missing or expired | Throws `SessionNotActiveException` before DB call; no write attempted |
| Cannot be established without live DB verification | Actual role mapping depends on Supabase project configuration; source code expectation is `authenticated` |

**`updateActiveSettings()` (lib/services/supabase_service.dart:66-126):**

| Question | Answer from source code |
|---|---|
| Authentication checks | None — no session or user verification |
| Valid Supabase session required | No — makes DB write regardless of auth state |
| Verified email checked | No |
| Same authenticated Supabase client | Yes — uses `Supabase.instance.client` |
| Expected PostgreSQL role | `authenticated` if user is signed in; `anon` if no valid session |
| Session missing or expired | DB write still attempted; role depends on current session state |
| Cannot be established without live DB verification | Deployed session state and actual role mapping are unverified |

**Verified vs unverified:**

- **Verified (source code):** `completeSession()` has client-side verified-user checks; `updateActiveSettings()` does not; both use `Supabase.instance.client`.
- **Expected (source code inference):** When `completeSession()` passes its checks, the DB request should carry an authenticated JWT and execute as PostgreSQL `authenticated`.
- **Unverified (deployed):** Whether the deployed Flutter application actually contains and uses this authentication flow, whether sessions are restored correctly, and what PostgreSQL role Supabase actually assigns to each request cannot be established without live database inspection.

Do not claim that `completeSession()` or `updateActiveSettings()` necessarily writes via the `anon` role simply because the app initializes Supabase with a publishable/anon key. Do not assume that removing `signInAnonymously()` automatically proves all database requests use the intended verified-user role.

---

## 2. Repository and Git State

| Item | Value | Source |
|---|---|---|
| Current branch | `cha-branch2` | `git rev-parse --abbrev-ref HEAD` |
| Tracking branch | `origin/cha-branch2` | `git status --short --branch` |
| Remote URL | `https://github.com/kabicodo-dev/egg_incubator_app.git` | `git remote -v` |
| Is git repo | Yes | `git rev-parse --is-inside-work-tree` |
| Modified tracked files | 19 | `git status --short --branch` |
| Untracked migration files | 4 | `20261130100700_incubator_sessions_update_guard.sql`, `20261130110000_privilege_hardening.sql`, `20261130120000_sec01_user_id_column.sql`, `20261202000000_sec05_trusted_sensor_ingestion.sql` |
| Untracked draft reports | ROUND-13 through ROUND-48 | `supabase/drafts/` |
| Untracked directories | `.kilo/`, `supabase/sql/`, `supabase/functions/sensor-ingest/`, `supabase/drafts/db-v1-machine-centric/` | `git status` |
| Working tree clean? | No — 19 modified + many untracked | `git status --short --branch` |

**Key observation:** Four migration files exist on disk but are **untracked in git** (never committed). They were created as local working files but never pushed to the repository. Additionally, `20260929204930_remote_schema.sql` is tracked but is **empty (0 lines)**.

---

## 3. Complete Migration Inventory

| # | Filename | Purpose | Tables Affected | Policies | Grants/REVOKEs | Constraints/Indexes | Target | Status Header | Execution Evidence |
|---|---|---|---|---|---|---|---|---|---|
| 1 | `20260929070513_remote_schema.sql` | Baseline schema: 4 tables, RLS, permissive policies, full grants | `active_settings`, `incubator_presets`, `incubator_sessions`, `sensor_readings` | 13 permissive (`USING true`/`WITH CHECK true`) | `GRANT ALL ... TO anon` and `authenticated` on all tables + sequences; `ALTER DEFAULT PRIVILEGES GRANT ALL` | PKs on all tables | MAIN + TEST (baseline) | Applied (live baseline) | ROUND-28 verified MAIN matches; ROUND-18 verified TEST legacy tables |
| 2 | `20260929204930_remote_schema.sql` | Empty file (0 lines) | None | None | None | None | Unknown | Unknown | No content |
| 3 | `20261012090000_incubator_sessions_single_active.sql` | Create partial unique index for one-active-batch rule | `incubator_sessions` | None | None | Unique index `incubator_sessions_single_active` on `(status) WHERE status='Active'` | MAIN + TEST | APPLIED 2026-10-12 (NO-OP; index already live) | File header states applied; verified in ROUND-28 |
| 4 | `20261107120000_shared_incubation_access.sql` | SHARE-01 owner/monitor baseline for TEST | `incubator_sessions`, 5 new `incubation_*` tables | 12 session-scoped policies + owner/monitor policies | Revoke defaults, grant SELECT/INSERT to authenticated, full to service_role | `owner_user_id` column, FKs, unique indexes | TEST only | RECONSTRUCTED from live TEST catalog | ROUND-18 confirmed 9 tables on TEST; applied to TEST outside repo |
| 5 | `20261130092600_active_settings_singleton.sql` | Create unique index `active_settings_singleton` on `((1))` | `active_settings` | None | None | Unique index `active_settings_singleton` | MAIN + TEST | PENDING — not yet applied | File header says PENDING; no execution evidence |
| 6 | `20261130100700_incubator_sessions_update_guard.sql` | G5: Restrict UPDATE to Active→Completed only | `incubator_sessions` | Drop 2 permissive UPDATE policies ("Anyone can update sessions", "Allow all for authenticated users"), create 1 permissive UPDATE policy ("Only complete active sessions" with USING status='Active', WITH CHECK status='Completed') — policies are permissive by default unless marked RESTRICTIVE | None | None | MAIN + TEST | PENDING — not yet applied | File header says PENDING; untracked in git |
| 7 | `20261130110000_privilege_hardening.sql` | Revoke TRUNCATE (4 tables) + DELETE (sensor_readings) from anon/authenticated | `active_settings`, `incubator_presets`, `incubator_sessions`, `sensor_readings` | None | `REVOKE TRUNCATE` on 4 tables; `REVOKE DELETE` on sensor_readings | None | MAIN + TEST | PENDING — not yet applied | File header says PENDING; untracked in git. **Conflict:** Round 44 already revoked DELETE on incubator_sessions on MAIN; Round 46 already revoked DELETE on active_settings and INSERT/UPDATE/DELETE on incubator_presets on MAIN. DELETE on sensor_readings was NOT revoked by any manual op. |
| 8 | `20261130120000_sec01_user_id_column.sql` | Add nullable `user_id uuid` to `incubator_sessions` | `incubator_sessions` | None | None | `user_id` column (nullable uuid) | MAIN + TEST | PENDING — not yet applied | File header says PENDING; untracked in git |
| 9 | `20261202000000_sec05_trusted_sensor_ingestion.sql` | Drop permissive INSERT policy; revoke INSERT/DELETE/TRUNCATE on sensor_readings | `sensor_readings` | Drop "Anyone can insert sensor readings" policy | `REVOKE INSERT, DELETE, TRUNCATE` from anon/authenticated | None | MAIN + TEST | PENDING — not yet applied | **PARTIAL:** C-4 manually revoked INSERT on MAIN (Round 37) and TEST (Round 34). Policy NOT dropped on either. DELETE/TRUNCATE on sensor_readings NOT revoked by C-4. |
| 10 | `20261202000001_sec04_session_completion_column_privileges.sql` | Column-level UPDATE (status/end_date/eggs_hatched) to authenticated only; revoke table-level UPDATE | `incubator_sessions` | None | `REVOKE UPDATE` table-level from anon/authenticated; `GRANT UPDATE (status,end_date,eggs_hatched)` to authenticated | None | MAIN + TEST | PENDING — not yet applied | File header says PENDING |
| 11 | `20261203000000_sec04_owner_completion_guard.sql` | Owner-only completion guard; column-level UPDATE; DELETE/TRUNCATE revoke | `incubator_sessions`, `active_settings` | Drop permissive UPDATE policies; create owner-only UPDATE policy | Revoke DELETE/TRUNCATE/UPDATE from clients; grant column-level UPDATE | `active_settings_singleton` index | TEST only | PENDING until applied to TEST | File header says PENDING; requires SHARE-01 baseline |
| 12 | `20261203000100_sec01_authorization_hardening.sql` | SEC-01 owner-only hardening | `active_settings`, `sensor_readings`, `incubator_presets`, `incubator_sessions`, `incubation_*` tables | Replace permissive policies with owner/monitor policies | `REVOKE ALL ... FROM anon` on several tables; column-level grants to authenticated | `owner_user_id` column on active_settings | TEST only | PENDING until applied to TEST | File header says PENDING; requires SHARE-01 baseline; NOT for MAIN |

---

## 4. Privilege Hardening Matrix (Correction Area 3)

### 4.1 Migration-by-migration privilege changes

| Migration | REVOKE | GRANT | Tables/Columns | Idempotent? |
|---|---|---|---|---|
| `20261130110000_privilege_hardening.sql` | TRUNCATE on 4 tables from anon/authenticated; DELETE on sensor_readings from anon/authenticated | None | active_settings, incubator_presets, incubator_sessions, sensor_readings | Yes (REVOKE is idempotent) |
| `20261202000000_sec05_trusted_sensor_ingestion.sql` | INSERT, DELETE, TRUNCATE on sensor_readings from anon/authenticated | None | sensor_readings | Yes |
| `20261202000001_sec04_session_completion_column_privileges.sql` | Table-level UPDATE on incubator_sessions from anon/authenticated | Column-level UPDATE (status, end_date, eggs_hatched) to authenticated | incubator_sessions | Partially (REVOKE idempotent; GRANT column-level would error if already granted) |
| `20261203000000_sec04_owner_completion_guard.sql` | DELETE, TRUNCATE, REFERENCES, TRIGGER on incubator_sessions from anon/authenticated; table-level UPDATE from anon/authenticated; ALL on incubator_sessions from anon | Column-level UPDATE (status, end_date, eggs_hatched) to authenticated; SELECT, INSERT to authenticated on incubator_sessions | incubator_sessions | Partially |
| `20261203000100_sec01_authorization_hardening.sql` | ALL on active_settings, sensor_readings, incubator_presets, incubation_* tables from anon; INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER on those tables from authenticated | SELECT on active_settings, sensor_readings, incubator_presets, incubation_* tables to authenticated; column-level UPDATE on active_settings | active_settings, sensor_readings, incubator_presets, incubation_ownership, incubation_memberships, incubation_results, incubation_notifications, incubation_access_audit | Partially |

### 4.2 Already-executed manual revocations (not in migration files)

| Operation | Target | Applied On | Evidence |
|---|---|---|---|
| REVOKE INSERT on sensor_readings from anon/authenticated | sensor_readings | MAIN + TEST | C-4 (Round 37 MAIN, Round 34 TEST); verified Round 38/35 |
| REVOKE DELETE on incubator_sessions from anon/authenticated | incubator_sessions | MAIN only | Round 44; ROUND-45 §2 |
| REVOKE DELETE on active_settings from anon/authenticated | active_settings | MAIN only | Round 46; ROUND-45 §2 |
| REVOKE INSERT, UPDATE, DELETE on incubator_presets from anon/authenticated | incubator_presets | MAIN only | Round 46; ROUND-45 §2 |

### 4.3 Current effective privileges (from historical evidence)

**MAIN (from ROUND-45 §2):**
- `active_settings`: `anon=arwDxtm`, `authenticated=arwDxtm` (DELETE revoked by Round 46)
- `incubator_presets`: `anon=rDxtm`, `authenticated=rDxtm` (writes revoked by Round 46)
- `incubator_sessions`: `anon=arwDxtm`, `authenticated=arwDxtm` (DELETE revoked by Round 44)
- `sensor_readings`: `anon=rwdDxtm`, `authenticated=rwdDxtm` (INSERT revoked by C-4)

**TEST (from ROUND-33/34/35):**
- `sensor_readings`: INSERT revoked by C-4; full grants otherwise
- All other tables: full grants from baseline

### 4.4 SEC-05 writer architecture (Correction C)

The SEC-05 migration (`20261202000000_sec05_trusted_sensor_ingestion.sql`) drops the permissive INSERT policy on `sensor_readings` and revokes INSERT/DELETE/TRUNCATE from anon/authenticated. Regarding the hardware writer:

- **No trusted hardware-writer implementation or credential has been identified in the inspected repository.** The migration itself states it does NOT create a hardware credential, a trusted_devices table, or a device_id column.
- **The external ESP32 firmware is Ally-owned and external to this repository.** Its current authentication configuration, whether it inserts sensor readings, what endpoint/interface it uses, what credentials it uses, whether it uses the Supabase anon/publishable key, whether `client.setInsecure()` is still present, and whether another legitimate sensor-reading writer exists — all of these have **not been independently verified**.
- **C-4 already revoked INSERT on MAIN+TEST** (manually), so the INSERT revocation in SEC-05 is partially redundant but safe (idempotent).
- **Until a trusted writer path is established, no client role can insert sensor_readings** — which is the intended secure state during the transition. The Flutter app's `getLatestReading()` only SELECTs, so read access is preserved.

**Questions that must be answered by Ally before SEC-05 can be considered safe for deployment:**

- Does the ESP32 currently insert sensor readings?
- What endpoint or database interface does it use?
- What credentials does it use?
- Does it use the Supabase anon/publishable key?
- Does it use a dedicated device identity?
- Is `client.setInsecure()` still present in the external firmware?
- Is there another legitimate sensor-reading writer?

**Do not invent answers.** These are open questions requiring external hardware workstream input.

---

## 5. MAIN Reconciliation Matrix

| Migration | Intended Operation | MAIN Evidence | Manual Changes Involved | Remaining Operations | Safe to Apply as Written? |
|---|---|---|---|---|---|
| `20260929070513_remote_schema.sql` | Baseline: 13 permissive policies + `GRANT ALL TO anon` | **VERIFIED APPLIED** — ROUND-28 confirmed all 13 policies + full grants on MAIN | None | None | N/A — already applied |
| `20261012090000_incubator_sessions_single_active.sql` | Create `incubator_sessions_single_active` index | **VERIFIED APPLIED** — File header confirms applied 2026-10-12; ROUND-28 verified | None | None | N/A — already applied (NO-OP if reapplied) |
| `20261130092600_active_settings_singleton.sql` | Create `active_settings_singleton` unique index | **PENDING** — No evidence of execution | None | Create index | **CONDITIONALLY** — Idempotent (`IF NOT EXISTS`), but requires 0 or 1 row on `active_settings`; row count unknown without fresh live check |
| `20261130100700_incubator_sessions_update_guard.sql` | Drop permissive UPDATE policies; create Active→Completed guard | **PENDING** — No evidence of execution | None | Drop 2 policies, create 1 | **NOT YET** — After the migration, the only permissive UPDATE policy on `incubator_sessions` is "Only complete active sessions" (USING status='Active', WITH CHECK status='Completed'). `completeSession()` requires a verified, non-anonymous, email-confirmed session before writing, so when it reaches the DB the request should carry an authenticated JWT and execute as PostgreSQL `authenticated`. Whether the deployed app actually establishes such a session is unverified. Also need to confirm no other permissive UPDATE policies remain that could allow unintended writes. |
| `20261130110000_privilege_hardening.sql` | Revoke TRUNCATE (4 tables) + DELETE (sensor_readings) | **CONFLICTING** — Round 44 already revoked DELETE on incubator_sessions; Round 46 already revoked DELETE on active_settings and INSERT/UPDATE/DELETE on incubator_presets. DELETE on sensor_readings was NOT revoked by any manual op (C-4 only revoked INSERT). | Round 44 (sessions DELETE), Round 46 (settings DELETE, presets writes) | Revoke TRUNCATE on 4 tables; revoke DELETE on sensor_readings | **NOT YET** — Would repeat already-executed REVOKEs (idempotent but redundant); need to determine if redundant application causes issues |
| `20261130120000_sec01_user_id_column.sql` | Add nullable `user_id` to incubator_sessions | **PENDING** — No evidence of execution | None | Add column | **NOT YET** — App code does not reference `user_id`; adding column is safe but no app support yet |
| `20261202000000_sec05_trusted_sensor_ingestion.sql` | Drop INSERT policy; revoke INSERT/DELETE/TRUNCATE on sensor_readings | **PARTIALLY APPLIED** — C-4 manually revoked INSERT on MAIN (Round 37, verified Round 38). Policy still exists (not dropped). DELETE/TRUNCATE not revoked. | C-4 (INSERT revoke on MAIN) | Drop INSERT policy; revoke DELETE/TRUNCATE on sensor_readings | **CONDITIONALLY** — `DROP POLICY IF EXISTS` is idempotent; `REVOKE INSERT` is idempotent (already revoked by C-4). Revoking DELETE/TRUNCATE is new but safe (app doesn't delete sensor_readings). However, need fresh live verification of current state. |
| `20261202000001_sec04_session_completion_column_privileges.sql` | Revoke table-level UPDATE; grant column-level UPDATE to authenticated only | **PENDING** — No evidence of execution | None | Revoke UPDATE, grant column-level | **NOT YET** — `completeSession()` requires a verified session before writing; when it reaches the DB, the request should execute as PostgreSQL `authenticated` and would be affected by revoking table-level UPDATE from `authenticated`. However, `updateActiveSettings()` has no client-side auth check, so its DB role depends on whether a session is currently established (`authenticated` if signed in, `anon` if not). Revoking table-level UPDATE from `authenticated` would break `completeSession()` when the user is signed in. Revoking from `anon` would affect `updateActiveSettings()` when no session exists. The actual deployed session state is unverified. `anon` role is not affected by revoking from `authenticated` alone; `anon` UPDATE remains unless `anon` is also explicitly revoked. |
| `20261203000000_sec04_owner_completion_guard.sql` | Owner-only completion guard (TEST only) | **NOT APPLICABLE** — File header says TEST only, NOT for MAIN | None | N/A | **NO** — Target is TEST only; applying to MAIN would break legacy anonymous model |
| `20261203000100_sec01_authorization_hardening.sql` | SEC-01 owner-only hardening (TEST only) | **NOT APPLICABLE** — File header says TEST only, NOT for MAIN | None | N/A | **NO** — Target is TEST only; applying to MAIN would break legacy anonymous model |

**MAIN Assessment:** No pending migration can be safely applied to MAIN right now. The app source code has been wired for verified users (`lib/main.dart` removed anonymous sign-in, `lib/app.dart` wires AuthGate), but whether the deployed application actually establishes and uses verified-user sessions is unverified. `completeSession()` has client-side verified-user checks; when it passes them and reaches the DB, the request should execute as PostgreSQL `authenticated`. `updateActiveSettings()` has no client-side auth check, so its DB role depends on current session state. Tightening DB policies before confirming the deployed authentication flow would risk breaking app writes. Fresh live verification of both the database state and the deployed application behavior is required before any application.

---

## 6. TEST Reconciliation Matrix

| Migration | Intended Operation | TEST Evidence | Manual Changes Involved | Remaining Operations | Safe to Apply as Written? |
|---|---|---|---|---|---|
| `20260929070513_remote_schema.sql` | Baseline: 13 permissive policies + `GRANT ALL TO anon` | **VERIFIED APPLIED** — ROUND-18 confirmed legacy tables on TEST; ROUND-33 confirmed `sensor_readings` still had full grants before C-4 | None | None | N/A — already applied |
| `20261012090000_incubator_sessions_single_active.sql` | Create `incubator_sessions_single_active` index | **UNKNOWN** — Not verified for TEST's `incubator_sessions` | None | Create index if not present | **UNKNOWN** — No TEST evidence for this index |
| `20261107120000_shared_incubation_access.sql` | SHARE-01 per-session baseline | **VERIFIED APPLIED** — ROUND-18 confirmed 9 tables, 18 policies, 23 functions on TEST; file reconstructed from live TEST catalog | None | None | N/A — already applied (reconstructed source-of-truth) |
| `20261130092600_active_settings_singleton.sql` | Create `active_settings_singleton` index | **PENDING** — No evidence of execution | None | Create index | **CONDITIONALLY** — Idempotent; requires 0 or 1 row; row count unknown |
| `20261130100700_incubator_sessions_update_guard.sql` | Drop permissive UPDATE policies; create Active→Completed guard | **PENDING** — No evidence of execution | None | Drop 2 policies, create 1 | **NOT YET** — TEST uses SHARE-01 owner/monitor policies on `incubator_sessions`. The migration drops permissive UPDATE policies ("Anyone can update sessions", "Allow all for authenticated users") and creates one permissive UPDATE policy ("Only complete active sessions", USING status='Active', WITH CHECK status='Completed'). Whether this conflicts with existing SHARE-01 UPDATE policies (`incubator_sessions_update_owner`) depends on the current hosted TEST policy state, which is unverified. After the migration, the only permissive UPDATE policy would be the Active→Completed guard; no other permissive UPDATE policy would remain unless SHARE-01 policies also cover UPDATE. |
| `20261130110000_privilege_hardening.sql` | Revoke TRUNCATE (4 tables) + DELETE (sensor_readings) | **PENDING** — No evidence of execution on TEST for these tables | C-4 (INSERT revoke on TEST, not DELETE) | Revoke TRUNCATE on 4 tables; revoke DELETE on sensor_readings | **NOT YET** — Would revoke DELETE on `incubator_sessions` on TEST, but TEST's `incubator_sessions` uses owner-based policies (`incubator_sessions_update_owner`, `incubator_sessions_delete_owner`), not the permissive policies this migration assumes |
| `20261130120000_sec01_user_id_column.sql` | Add nullable `user_id` to incubator_sessions | **UNKNOWN** — TEST already has `owner_user_id` from SHARE-01 | None | Add column | **NOT YET** — TEST already has `owner_user_id uuid` (from SHARE-01). Adding `user_id uuid` does not automatically cause a SQL execution failure (`ADD COLUMN IF NOT EXISTS` is idempotent), but it creates an ownership-model redundancy: two columns serving the same purpose, not synchronized, with existing TEST policies and the later SEC-01 hardening migration using `owner_user_id`. This is an architectural redundancy risk, not a SQL syntax/execution conflict. Do not apply to TEST until the ownership model is resolved. |
| `20261202000000_sec05_trusted_sensor_ingestion.sql` | Drop INSERT policy; revoke INSERT/DELETE/TRUNCATE on sensor_readings | **PARTIALLY APPLIED** — C-4 manually revoked INSERT on TEST (Round 34, verified Round 35). Policy still exists (not dropped). DELETE/TRUNCATE not revoked. | C-4 (INSERT revoke on TEST) | Drop INSERT policy; revoke DELETE/TRUNCATE on sensor_readings | **CONDITIONALLY** — `DROP POLICY IF EXISTS` idempotent; `REVOKE INSERT` idempotent (already revoked by C-4). Revoking DELETE/TRUNCATE is new but safe. Need fresh live verification. |
| `20261202000001_sec04_session_completion_column_privileges.sql` | Column-level UPDATE on incubator_sessions | **PENDING** — No evidence of execution | None | Revoke UPDATE, grant column-level | **NOT YET** — TEST uses owner-based UPDATE policy (`incubator_sessions_update_owner`); column-level privileges may conflict |
| `20261203000000_sec04_owner_completion_guard.sql` | Owner-only completion guard | **PENDING** — Not yet applied to TEST | None | Drop permissive UPDATE; create owner-only; revoke DELETE/TRUNCATE; grant column-level; create singleton index | **CONDITIONALLY** — Requires SHARE-01 baseline (`incubation_is_owner` function); file header has guard check. File says TEST only. |
| `20261203000100_sec01_authorization_hardening.sql` | SEC-01 owner-only hardening | **PENDING** — Not yet applied to TEST | None | Replace policies with owner/monitor; revoke grants from anon | **CONDITIONALLY** — Requires SHARE-01 baseline (`incubation_current_verified_email`, `incubation_is_owner`); file header has guard check. File says TEST only. |

**TEST Assessment:** TEST has diverged from MAIN structurally. SEC-01 and SEC-04 hardening migrations are TEST-only targets that require the SHARE-01 baseline. They cannot be applied to MAIN. Fresh live verification is needed before applying any to TEST, including confirming the current UPDATE policy structure on TEST's `incubator_sessions` and whether SHARE-01 owner-based policies would conflict with the update guard migration's policy drops.

---

## 7. `user_id` vs `owner_user_id` (Correction F)

| Aspect | MAIN | TEST |
|---|---|---|
| Owner column on `incubator_sessions` | None | `owner_user_id uuid` (from SHARE-01) |
| Migration `20261130120000_sec01_user_id_column.sql` adds | `user_id uuid` (nullable) | `user_id uuid` (nullable) |
| Conflict? | No — column doesn't exist yet | **Redundancy risk** — `owner_user_id` already exists; adding `user_id` creates two owner columns |

**Impact:** On MAIN, `incubator_sessions` has no owner column, so adding nullable `user_id` is a safe no-op on existing data but no app code references it yet.

On TEST, `incubator_sessions` already has `owner_user_id uuid` from the SHARE-01 baseline. The migration's `ADD COLUMN IF NOT EXISTS user_id uuid` would **not** cause a SQL execution failure — it is idempotent and would simply add a second, nullable column. However, this creates an **ownership-model redundancy**: two columns serving the same purpose, not synchronized, with existing TEST RLS policies and the later SEC-01 hardening migration (`20261203000100_sec01_authorization_hardening.sql`) using `owner_user_id = auth.uid()`, not `user_id`. The relationship between the two columns has not been established.

This is an **architectural ownership-model redundancy risk**, not a SQL syntax or execution conflict.

**Recommendation:** Do not apply `20261130120000_sec01_user_id_column.sql` to TEST until the ownership model is resolved. If `user_id` is needed on TEST, it should replace or alias `owner_user_id`, not coexist with it. On MAIN, adding `user_id` is safe but no app code references it yet.

---

## 8. App Compatibility Risks (Correction Area 7)

### 8.1 Current app state (source code)

| File | Key Finding | Relevance |
|---|---|---|
| `lib/main.dart:37-47` | Anonymous `signInAnonymously()` **removed**; `AccountAuthService` wired; AuthGate not bypassed | App source now expects verified users |
| `lib/app.dart:84-87` | `AuthGate` wraps content unless `bypassAuthGate` | App gates on verified status in source code |
| `lib/services/supabase_service.dart:272-303` | `completeSession()` has verified-user pre-check (rejects anon/unverified before DB write) | App enforces verification at client level; when checks pass, DB request should use `authenticated` role via user JWT |
| `lib/services/supabase_service.dart:66-126` | `updateActiveSettings()` row-filtered (`.eq('id', ...)`), singleton race recovery | No client-side auth check; DB role depends on whether a session is established (`authenticated` if signed in, `anon` if not) |
| `lib/services/supabase_service.dart:345-358` | `getLatestReading()` SELECT only on `sensor_readings` | App never inserts sensor_readings |
| `lib/main.dart:37-40` | `Supabase.initialize()` uses `publishableKey: config.normalizedAnonKey` | API key for Supabase connection; does not determine PostgreSQL role — role is determined by request authentication state |

### 8.2 Compatibility risks by migration

For each migration, three dimensions are distinguished:

| Dimension | Meaning |
|---|---|
| Source-code behavior | What the current Flutter source actually does |
| Authenticated request behavior | Expected JWT claims and PostgreSQL role when a valid session exists |
| Deployed behavior | Whether the deployed application is confirmed to contain and use the current authentication flow |

| Migration | Risk | Source-code behavior | Authenticated request behavior | Deployed behavior |
|---|---|---|---|---|
| `20261130100700_incubator_sessions_update_guard.sql` | HIGH | `completeSession()` requires verified, non-anonymous, email-confirmed session before DB write | When checks pass, DB request carries authenticated JWT → PostgreSQL `authenticated` role; new permissive UPDATE policy allows only Active→Completed transitions | Whether deployed app establishes verified sessions is unverified |
| `20261202000001_sec04_session_completion_column_privileges.sql` | HIGH | `completeSession()` UPDATEs status/end_date/eggs_hatched via `Supabase.instance.client` after verified-user checks | Revokes table-level UPDATE from `authenticated`; grants column-level UPDATE on the three completion fields to `authenticated` | Whether deployed app's `completeSession()` reaches DB with `authenticated` role is unverified |
| `20261130110000_privilege_hardening.sql` | MEDIUM | App never truncates; never deletes sensor_readings | Revokes TRUNCATE (4 tables) and DELETE on sensor_readings from `anon`/`authenticated`; app impact depends on which role the deployed app uses | Low app impact but redundant on MAIN where DELETE already revoked on sessions/settings |
| `20261130092600_active_settings_singleton.sql` | LOW | `updateActiveSettings()` handles singleton race via 23505 recovery | Idempotent index creation; no privilege changes | Row count on `active_settings` unknown; fresh live check needed |
| `20261130120000_sec01_user_id_column.sql` | LOW | No app code references `user_id` | Adds nullable column; no privilege or policy changes | On TEST, creates ownership-model redundancy with `owner_user_id` |
| `20261202000000_sec05_trusted_sensor_ingestion.sql` | LOW (app) / open (hardware) | `getLatestReading()` SELECT only; app never inserts sensor_readings | Revokes INSERT/DELETE/TRUNCATE on sensor_readings from `anon`/`authenticated`; drops permissive INSERT policy | ESP32 firmware behavior unverified; whether it currently inserts and with what credentials is unknown |
| `20261203000000_sec04_owner_completion_guard.sql` | HIGH (on MAIN) | Not relevant to MAIN's legacy model | TEST only; requires `incubation_is_owner(bigint)` | Explicitly NOT for MAIN |
| `20261203000100_sec01_authorization_hardening.sql` | HIGH (on MAIN) | Not relevant to MAIN's legacy model | TEST only; requires SHARE-01 baseline | Explicitly NOT for MAIN |

### 8.3 Important distinction

App-level Flutter tests passing does **not** mean hosted database authorization is correct. Tests mock Supabase (e.g., `test/session_ownership_audit_test.dart` uses `_FakeSupabaseApi`). They do not verify actual RLS policies or grants against hosted MAIN/TEST.

Source code inspection establishes what the application *should* do. It does not establish what the *deployed* application actually does, what PostgreSQL role Supabase assigns to each request, or what the current hosted RLS policy state is. Those require fresh live verification.

---

## 9. Deployment Risk Reassessment (Corrections G & 8)

Idempotence is not proof of application compatibility or operational safety. `REVOKE` and `DROP POLICY IF EXISTS` are idempotent, but that does not mean they are safe to apply without understanding the current hosted state.

### 9.1 `20261130092600_active_settings_singleton.sql`

**Exact SQL:** `CREATE UNIQUE INDEX IF NOT EXISTS active_settings_singleton ON public.active_settings ((1));`

**Prerequisites that must be confirmed before application:**

- **Existing index state:** Whether `active_settings_singleton` already exists on MAIN and TEST. If it exists, the migration is a no-op; if not, it creates the index.
- **Existing row count:** The unique index on `((1))` permits at most one row in `active_settings`. If more than one row exists, index creation fails. Row count on both MAIN and TEST is unknown without fresh live verification.
- **Duplicate-row implications:** If >1 row exists, the index cannot be created. Rows would need to be deduplicated first, which is a data-modifying operation outside this migration's scope.
- **Application match:** The app's `updateActiveSettings()` already handles singleton race via 23505 recovery (lib/services/supabase_service.dart:96-125), so the index supports existing app behavior — but only if row count is 0 or 1.
- **Fresh live verification:** Not available. Cannot confirm index state or row count without database access.

**Verdict:** Cannot recommend execution without fresh live verification of index state and row count.

### 9.2 `20261202000000_sec05_trusted_sensor_ingestion.sql`

**Exact operations:**
1. `DROP POLICY IF EXISTS "Anyone can insert sensor readings" ON public.sensor_readings`
2. `REVOKE INSERT, DELETE, TRUNCATE ON TABLE public.sensor_readings FROM anon, authenticated`

**What is known from available evidence:**

- **Existing manual INSERT revocations:** C-4 manually revoked INSERT on sensor_readings from anon/authenticated on MAIN (Round 37) and TEST (Round 34). The INSERT revocation in SEC-05 is partially redundant but idempotent.
- **Existing INSERT policy state:** The permissive INSERT policy "Anyone can insert sensor readings" still exists on both MAIN and TEST (not dropped by C-4). This is based on historical reports, not fresh verification.
- **New restrictions:** DELETE and TRUNCATE revocation on sensor_readings is new (not done by C-4). No app code deletes sensor_readings.
- **Hardware writer dependency:** No trusted hardware-writer implementation or credential has been identified in the inspected repository. The external ESP32 firmware is Ally-owned and external; its current behavior is unverified. Questions for Ally are listed in §4.4.
- **Other possible writers:** Whether any other legitimate sensor-reading writer exists is unknown.

**Verdict:** Cannot recommend execution without fresh live verification of INSERT policy state and confirmation from Ally about the hardware writer path.

**Idempotence is not safety.** Even idempotent operations can fail or cause harm if the precondition state is not as expected.

---

## 10. Migrations That Must Not Be Applied Yet

| Migration | Reason |
|---|---|
| `20261203000000_sec04_owner_completion_guard.sql` | Explicitly TEST only; would break MAIN's legacy anonymous model |
| `20261203000100_sec01_authorization_hardening.sql` | Explicitly TEST only; would break MAIN's legacy anonymous model |
| `20261130100700_incubator_sessions_update_guard.sql` | After the migration, the only permissive UPDATE policy on `incubator_sessions` is "Only complete active sessions" (Active→Completed only). Whether the deployed app establishes verified sessions so that `completeSession()` reaches the DB with the `authenticated` role is unverified. May conflict with TEST's SHARE-01 policies. |
| `20261202000001_sec04_session_completion_column_privileges.sql` | Revokes table-level UPDATE from `authenticated` on `incubator_sessions`. `completeSession()` requires a verified session before writing; whether the deployed app establishes such a session is unverified. `updateActiveSettings()` has no client-side auth check, so its DB role depends on current session state. |
| `20261130110000_privilege_hardening.sql` | Would repeat already-executed REVOKEs on MAIN (Round 44/46 revoked DELETE on sessions/settings). Assumes permissive policies that don't match TEST's SHARE-01 model. |
| `20261130120000_sec01_user_id_column.sql` | TEST already has `owner_user_id`; adding `user_id` creates an ownership-model redundancy, not a SQL conflict. Do not apply to TEST until the ownership model is resolved. |

---

## 11. Evidence Classification and Verification Gaps (Corrections Areas 6 & 9)

### 11.1 CLI/access status (Correction E)

| Environment/capability | Classification |
|---|---|
| Windows laptop | Previously verified Supabase CLI 2.118.0 |
| Kilo Code execution environment | Supabase CLI reportedly not found |
| CLI authentication | Not established |
| MAIN database connection | Not established |
| TEST database connection | Not established |
| Read-only database permissions | Not established |
| Fresh hosted database verification | Not performed |

`psql.exe` is blocked by sandbox permissions in the Kilo Code execution environment. `.env` is missing locally (only `.env.example` exists), but `.env` absence does not prove no connection is possible — credentials could exist through other approved mechanisms. Do not conclude that the Supabase CLI is globally absent; report only what was inspected in each environment.

Do not attempt to discover, print, or expose secrets.

### 11.2 Evidence classification upgrades (Correction Area 9)

| Evidence Source | Classification | Reliability | Action Needed |
|---|---|---|---|
| ROUND-28 (MAIN ACLs + policies) | Historical report | Medium (dated 2026-11-27) | Fresh live verification required |
| ROUND-45 (MAIN triage) | Historical report | Medium (dated 2026-11-27) | Fresh live verification required |
| ROUND-46 (MAIN cleanup) | Historical report | Medium (dated 2026-11-27) | Fresh live verification required |
| ROUND-18 (TEST catalog) | Historical report | Medium (dated 2026-11-26) | Fresh live verification required |
| ROUND-33/34/35 (TEST sensor_readings C-4) | Historical report | Medium | Fresh live verification required |
| Migration file contents | Source code (read) | High (files read directly) | No action needed |
| Flutter app source | Source code (read) | High (files read directly) | No action needed |
| Git status | Command output | High | No action needed |

### 11.3 Items requiring fresh live verification

| Gap | Why It Matters | Required Action |
|---|---|---|
| Current MAIN ACLs | Historical reports may be stale; state may have changed | Fresh `has_table_privilege` + `relacl` read on MAIN |
| Current TEST ACLs | Historical reports may be stale; state may have changed | Fresh `has_table_privilege` + `relacl` read on TEST |
| `active_settings` row count on MAIN/TEST | `active_settings_singleton` index requires 0 or 1 row; fails if >1 | Fresh `count(*)` read on both |
| `incubator_sessions_single_active` index on TEST | Not verified for TEST | Fresh `pg_indexes` read on TEST |
| `user_id` column existence on MAIN/TEST | Migration would fail if column exists | Fresh `information_schema.columns` read on both |
| Whether app still uses anon key on MAIN | Source code removed anonymous sign-in but deployed behavior unknown | Source inspection + fresh live verification |
| TEST `incubator_sessions` current policies | TEST uses SHARE-01 owner-based policies; hardening migrations assume permissive policies | Fresh `pg_policies` read on TEST |

---

## 12. Recommended Reconciliation Order

**Phase 1 — Fresh live verification (requires database access authorization)**
1. Connect to MAIN using an explicitly authorized read-only database role or another independently verified read-only mechanism with sufficient catalog visibility; read current ACLs, policies, RLS status for all 4 tables
2. Connect to TEST using an explicitly authorized read-only database role or another independently verified read-only mechanism with sufficient catalog visibility; read current ACLs, policies, RLS status for all 9 tables
3. Compare against historical reports (ROUND-28, ROUND-45 for MAIN; ROUND-18, ROUND-33/34/35 for TEST)
4. Confirm which manual REVOKEs are still in effect

Do not request credentials or connection strings in chat.

**Phase 2 — Migration file reconciliation (no database changes)**
5. Decide how to handle divergence: create migration files documenting manual REVOKEs, or update existing files, or accept divergence
6. Resolve `20261130110000_privilege_hardening.sql` redundancy (already partially applied on MAIN via Round 44/46)
7. Resolve `20261202000000_sec05_trusted_sensor_ingestion.sql` redundancy (INSERT already revoked via C-4)
8. Resolve `user_id` vs `owner_user_id` conflict on TEST (do not add `user_id` if `owner_user_id` exists)

**Phase 3 — Candidate migrations (after fresh verification — NOT recommended for execution now)**

Idempotence is not proof of safety. The following migrations are identified as candidates for future consideration only, after fresh live verification:

9. `20261130092600_active_settings_singleton.sql` — Candidate for MAIN and TEST only after confirming: (a) index does not already exist or already exists as expected, (b) `active_settings` row count is 0 or 1 on both databases. Idempotent (`IF NOT EXISTS`) but fails if >1 row exists. Row count unknown without fresh live verification.
10. `20261202000000_sec05_trusted_sensor_ingestion.sql` — Candidate for MAIN and TEST only after confirming: (a) current INSERT policy state on sensor_readings, (b) current DELETE/TRUNCATE privilege state, (c) hardware writer path resolved with Ally (ESP32 firmware behavior, credentials, endpoint). INSERT revocation is partially redundant with C-4 but idempotent. DELETE/TRUNCATE revocation is new.

**Neither migration is recommended for execution now.** Fresh live verification of database state is required first.

**Phase 4 — Architectural migrations (require app coordination and fresh verification)**

11. Apply SEC-01/SEC-04 hardening to TEST only (`20261203000100_sec01_authorization_hardening.sql`, `20261203000000_sec04_owner_completion_guard.sql`) — requires SHARE-01 baseline (already on TEST per historical reports, unverified).
12. Do NOT apply any owner-based hardening to MAIN until the deployed application's authentication flow is confirmed and app coordination is established.
13. Before applying SEC-04/SEC-05 to MAIN, confirm whether the deployed Flutter app establishes verified-user sessions. Source code shows `completeSession()` requires verification, but deployed behavior is unverified.

---

## 13. Explicit Next-Step Recommendation

**Can any pending migration safely be applied to MAIN or TEST right now?**

**No.** Based on available evidence, no pending migration can be confidently applied right now. The reasons:

1. **No fresh live database access is available** — `psql` blocked by sandbox permissions; Supabase CLI not found in Kilo Code environment; `.env` missing locally. All findings are based on historical draft reports, not fresh verification.
2. **Migration files conflict with executed manual operations** — C-4, Round 44, and Round 46 were executed directly against hosted databases but are not represented in migration files. Replaying migrations risks redundant or conflicting operations.
3. **MAIN vs TEST have diverged** — MAIN runs legacy 4-table anonymous model; TEST runs SHARE-01 per-session model. Migrations targeting one may break the other.
4. **Deployed application behavior is unverified** — Source code shows `completeSession()` requires verified-user checks and `updateActiveSettings()` does not, but whether the deployed app establishes and uses such sessions cannot be confirmed without live inspection.
5. **`user_id` vs `owner_user_id` redundancy on TEST** — TEST already has `owner_user_id` from SHARE-01; migration `20261130120000_sec01_user_id_column.sql` would add a second owner column (architectural redundancy risk, not a SQL conflict).
6. **SEC-05 hardware writer dependency** — No trusted hardware-writer implementation or credential identified in the inspected repository; external ESP32 firmware behavior unverified.

**Recommended immediate next step:** Obtain authorization for fresh live read-only database access to MAIN and TEST, then verify current ACLs, policies, row counts, and index state before applying any migration. Until then, all pending migrations remain **PENDING / UNVERIFIED**.

---

## 14. Fresh MAIN and TEST Database Access Readiness

### 14.1 Execution Environment Findings

| Item | Finding | Source |
|---|---|---|
| OS | Windows (Windows_NT, PowerShell 5.1) | `echo $env:OS` |
| Supabase CLI | **Not confirmed** — command execution blocked by permissions in this environment; cannot verify availability | Permission-blocked |
| `psql` | **Not confirmed** — command blocked by permissions; prior work state notes "psql.exe blocked by sandbox" | Permission-blocked |
| Docker | **Not confirmed** — command blocked by permissions | Permission-blocked |
| Authenticated Supabase CLI session | **Not confirmed** — no `.supabase/config.yaml` found at default path under `C:\Users`, but absence of a discovered config file is insufficient proof that no authenticated session exists elsewhere | Glob search |
| `.env` file | **Does not exist** — only `.env.example` present | Glob search |
| Project config | `supabase/config.toml` exists with `project_id = "egg_incubator_app"` — local CLI dev config, NOT hosted project config | Read directly |
| MAIN project ref | `suopuhgtwyqkpupzvdng` ("egg incubator") | From audit document |
| TEST project ref | `zbwntspdecngnicllwlw` ("smarthatch-test") | From audit document |

**Distinctions maintained:**
- CLI installed on the Windows laptop: Supabase CLI 2.118.0 was previously verified there (per correction E).
- CLI available inside this execution environment: **Not confirmed** — command execution blocked by permissions in this environment.
- CLI authenticated: **Not confirmed** — no `.supabase/config.yaml` found at default path, but absence of a discovered config file is insufficient proof that no authenticated session exists elsewhere.
- Project linked: **No** — no linked project config found.
- Database connection established: **No** — no credentials or client available.
- Read-only database access confirmed: **No**.

### 14.2 Connection Readiness

**Safe read-only database access to MAIN and TEST is NOT currently possible.** Reasons:

- No Supabase CLI available in this execution environment.
- No `psql` available (blocked by sandbox per prior work state).
- No `.env` file present (only `.env.example` exists).
- CLI authentication status not confirmed (no config file found at default path).
- Project config (`config.toml`) is for local development only, not hosted MAIN/TEST connections.

**Required before any database inventory:**
An existing authorized read-only database connection or another explicitly verified read-only mechanism must be available. Local CLI authentication or configuration changes are separate from hosted database changes — authenticating the CLI locally does not establish hosted database access, and vice versa.

Do not request or accept API keys, service-role keys, passwords, or database connection strings in chat.

### 14.3 User Action Required to Establish Access

Before any database inventory can proceed, one of the following must be in place:

1. **Existing authorized read-only database connection** to MAIN (`suopuhgtwyqkpupzvdng`) and TEST (`zbwntspdecngnicllwlw`) — via `psql`, Supabase CLI, or another explicitly verified read-only mechanism.
2. **Install Supabase CLI** in this execution environment, run `supabase login` to authenticate locally, then `supabase link --project-ref ` for MAIN and TEST separately. Local CLI authentication is distinct from hosted database access — authenticating the CLI does not by itself establish hosted database connectivity.
3. **Use the Windows laptop** where Supabase CLI 2.118.0 was previously verified, if that environment has authenticated sessions and project links for MAIN and TEST.

Do not request or accept API keys, service-role keys, passwords, or database connection strings in chat.

### 14.4 Proposed Read-Only Verification Plan (once access is established)

#### MAIN — `suopuhgtwyqkpupzvdng` (4 tables: `active_settings`, `incubator_presets`, `incubator_sessions`, `sensor_readings`)

| Check | Purpose |
|---|---|
| Tables and columns | `SELECT table_name, column_name, data_type FROM information_schema.columns WHERE table_schema='public' ORDER BY table_name, ordinal_position;` |
| RLS enabled/forced | `SELECT relname, relrowsecurity, relforcerowsecurity FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r';` |
| Policies (permissive/restrictive) | `SELECT polname, polcmd, polpermissive, polqual, polwithcheck FROM pg_policy WHERE polrelid='public.<table>'::regclass;` |
| Table privileges (anon/authenticated) | `SELECT grantee, privilege_type FROM information_schema.role_table_grants WHERE table_schema='public' AND table_name='<table>' AND grantee IN ('anon','authenticated');` |
| Column privileges (anon/authenticated) | `SELECT grantee, column_name, privilege_type FROM information_schema.role_column_grants WHERE table_schema='public' AND table_name='<table>' AND grantee IN ('anon','authenticated');` |
| Functions and security-definer | `SELECT routine_name, security_type FROM information_schema.routines WHERE routine_schema='public';` |
| Triggers | `SELECT trigger_name, event_object_table, action_timing FROM information_schema.triggers WHERE trigger_schema='public';` |
| Indexes and constraints | `SELECT indexname, indexdef FROM pg_indexes WHERE schemaname='public';` |
| Migration history | Only if `to_regclass('supabase_migrations.schema_migrations')` is not null: `SELECT * FROM supabase_migrations.schema_migrations ORDER BY version;` |
| Relevant row counts | `SELECT count(*) FROM public.<table>;` |

#### TEST — `zbwntspdecngnicllwlw` (9 tables)

Same inventory as MAIN, plus:

| Check | Purpose |
|---|---|
| Incubation tables | `SELECT table_name FROM information_schema.tables WHERE table_schema='public' AND table_name LIKE 'incubation_%';` |
| Owner column on sessions | `SELECT column_name FROM information_schema.columns WHERE table_name='incubator_sessions' AND column_name ILIKE '%user%';` |
| Owner functions | `SELECT routine_name FROM information_schema.routines WHERE routine_schema='public' AND routine_name ILIKE '%owner%';` |
| SHARE-01 structures | Verify `incubation_ownership`, `incubation_memberships`, `incubation_results`, `incubation_notifications`, `incubation_access_audit` tables exist |

#### Reconciliation (after live observations)

Compare actual database state against:

1. **Audit document §3** — migration inventory (policies, grants, constraints per migration)
2. **Audit document §4.3** — current effective privileges from historical evidence
3. **Historical manual changes** — C-4 (sensor_readings INSERT revoke), Round 44 (incubator_sessions DELETE revoke on MAIN), Round 46 (active_settings/incubator_presets write revoke on MAIN)
4. **Historical reports** — ROUND-28/ROUND-45 for MAIN; ROUND-18/ROUND-33/34/35 for TEST

**Classification rule:** Clearly distinguish actual live observations from historical evidence and source-code expectations. Do not upgrade historical evidence to fresh verification.

---

## 15. Open Questions

| # | Question | Why It Matters | Who Can Answer |
|---|---|---|---|
| 1 | Does the ESP32 currently insert sensor_readings? | Determines whether SEC-05 revoking INSERT breaks hardware data path | Ally (firmware owner) |
| 2 | What endpoint/interface does the ESP32 use for sensor ingestion? | Determines migration impact scope | Ally |
| 3 | What credentials does the ESP32 use for Supabase? | Determines whether anon key or dedicated identity is involved | Ally |
| 4 | Does the ESP32 use `client.setInsecure()`? | Security risk if still present | Ally |
| 5 | Is there another legitimate sensor-reading writer besides ESP32? | Determines whether INSERT revocation is safe | Ally |
| 6 | Does the deployed Flutter app establish verified-user sessions on MAIN? | Determines whether UPDATE guard migration breaks `completeSession()` | Kath (Flutter owner) |
| 7 | Is `active_settings_singleton` index already present on MAIN and TEST? | Determines whether migration is a no-op or will execute | DBA with DB access |
| 8 | Is `active_settings` row count 0 or 1 on MAIN and TEST? | Determines whether unique index can be created | DBA with DB access |
| 9 | What are the current UPDATE policies on TEST's `incubator_sessions`? | Determines whether update guard conflicts with SHARE-01 policies | DBA with DB access |
| 10 | Should `user_id` replace `owner_user_id` on TEST, or coexist? | Resolves ownership-model redundancy | Mary (backend owner) |

---

## 16. Validation Criteria

Each verification step in §14.4 passes only if:

| Check | Pass Condition |
|---|---|
| Tables and columns | Query returns expected tables and columns; unexpected application-owned tables must be investigated; Supabase-managed or unrelated tables are not automatically classified as errors |
| RLS enabled | `relrowsecurity = true` on each table, compared against that table's intended security model |
| RLS forced | `relforcerowsecurity = true` on each table, checked separately from `relrowsecurity`; compared against intended architecture |
| Policies | Query `pg_policy` including `polpermissive` column; no permissive `USING (true)` UPDATE policy where restrictive behavior is intended; each table's policies compared against its intended MAIN or TEST security model |
| Table privileges | `anon` and `authenticated` hold only expected privileges per table; no TRUNCATE/DELETE where revoked per table's intended model |
| Column privileges | Column-level UPDATE on `status, end_date, eggs_hatched` granted to `authenticated` only where intended, per table |
| Indexes | `active_settings_singleton` exists or does not exist as expected; `incubator_sessions_single_active` status known |
| Row counts | `active_settings` has 0 or 1 rows on MAIN and TEST |
| Migration history | Query migration-history table only if it exists (`to_regclass('supabase_migrations.schema_migrations')` is not null); compare against expected applied migrations |

Any failure in these checks means no migration should be applied until the discrepancy is resolved.

**Per-table comparison rule:** Do not assume all tables must have identical policies or privileges. Each table's RLS status, policies, and grants must be compared against its intended security model in the MAIN (legacy anonymous) or TEST (SHARE-01 owner/monitor) architecture.

---

## 17. Final Conclusion

**No pending migration is authorized or sufficiently verified for application to MAIN or TEST at this time.**

Prerequisites before any migration can be considered:

1. Fresh live read-only database access to MAIN and TEST must be established (§14).
2. All §16 validation criteria must pass against live observations.
3. Open questions §15 items 1-5 must be answered by Ally; items 6-10 by the appropriate team.
4. The deployed Flutter app's authentication flow must be confirmed as matching source code behavior (§1.2).

Until all prerequisites are met, all pending migrations remain **PENDING / UNVERIFIED**.

---

**Files referenced in this plan**

- Migration files: `supabase/migrations/*.sql` (12 files, 4 untracked)
- Historical reports: `supabase/drafts/ROUND-*.md` (ROUND-18, ROUND-28, ROUND-33 through ROUND-46)
- Source code: `lib/main.dart`, `lib/app.dart`, `lib/services/supabase_service.dart`, `lib/services/account_auth_service.dart`, `lib/screens/startup/auth_gate.dart`
- Test files: `test/account_auth_service_test.dart`, `test/session_ownership_audit_test.dart`, `test/widget_test.dart`
- Config: `supabase/config.toml`

**STOP** — This is a read-only investigation and planning document. No changes have been made to any files, databases, or GitHub resources. No database connection was attempted. Wait for explicit approval and database access authorization before proceeding with any database inventory or migration application.