# ROUND-48 — MAIN Logical Backup Preparation
## Readiness assessment for a future, separately authorized logical backup of MAIN

Date: 2026-11-27 · Round: 48 · Type: preparation + read-only inspection (no backup created)
Target: **MAIN** — project `egg incubator`, ref `suopuhgtwyqkpupzvdng`
TEST: **not accessed**
Status: **NOT READY — BLOCKERS REMAIN**

---

## 1. Executive Summary and Readiness Verdict

The documented logical-backup procedure (`supabase/drafts/db-v1-machine-centric/08_backup_and_recovery.md`) is sound in scope, but the **local environment cannot currently execute it**, and the backup destination does not exist.

**Verdict: NOT READY — BLOCKERS REMAIN.**

Blockers (all resolvable, none architectural):
1. **Docker daemon is not running** — `supabase db dump` runs `pg_dump` in a container and requires a running daemon.
2. **`psql` is not installed** — required for restore/rehearsal (not for the dump itself).
3. **CLI is v2.118.0**, below the v3.0.0 the procedure references (the dump flags still work via `--linked`, but the procedure's exact steps assume v3+).
4. **`C:\EggIncubator\backups` does not exist** — the intended destination must be created (a write operation).

The backup scope itself is small and low-sensitivity (5 data rows across 4 tables; no PII in the public schema). Completion before Nov 29 is feasible **only if** Docker is started, `psql` is installed, and the destination is created — each a separate action outside this round's authorization.

---

## 2. Exact MAIN Target Confirmation

| Item | Value |
|---|---|
| Project | `egg incubator`, ref `suopuhgtwyqkpupzvdng` |
| Region / status | `ap-southeast-2` / `ACTIVE_HEALTHY` |
| PostgreSQL | 17 (17.11.0.003) |
| Public tables | 4 (`active_settings`, `incubator_presets`, `incubator_sessions`, `sensor_readings`) |
| Executor (DB role) | `postgres` |

Confirmed via `supabase projects list` (Round-47) and `db query` (this and prior rounds).

---

## 3. Existing Backup Procedure Assessment

Document: **`supabase/drafts/db-v1-machine-centric/08_backup_and_recovery.md`** (the only backup doc in the repo; the task's alternate path `supabase/drafts/08_backup_and_recovery.md` does not exist).

**Documented components:**

| Component | Command form | Purpose |
|---|---|---|
| A. Roles | `db dump ... --role-only` + a `pg_roles`/`pg_auth_members` snapshot | cluster roles + memberships (retained as evidence; NOT replayed per P4 Option 2) |
| B. Schema | `db dump ... -f schema.sql` + `--schema supabase_migrations -f history_schema.sql` | `public` DDL (4 tables, 13 policies, grants incl. MAINTAIN) + migration history |
| C. Data | `db dump ... -f data.sql --use-copy --data-only --schema public` + `--schema supabase_migrations --data-only` | public rows + migration-history rows |
| D. Auth | **not recommended** (synthetic fixtures instead) | excluded by design |

**Assessment points:**
- The doc explicitly states **"No backup has been created or restored"** — the procedure has never been executed.
- Default `db dump` = schema-only, no data, no roles → the component flags are essential and correct.
- Restore target is a **local scratch stack** (not MAIN); platform restore is a separate path (and unavailable — Round-47: `backups: []`, PITR off).
- Procedure prerequisite: Docker + `psql` + CLI ≥ v3.0.0 — **not met locally** (see §4).
- Scope fits the current 4-table MAIN architecture (no machine-centric tables exist on MAIN).

---

## 4. Local Tooling and Version Checks (read-only)

| Tool | Result | Required? |
|---|---|---|
| Supabase CLI | **2.118.0** | v3.0.0 per procedure (v2 supports `--linked` dump) |
| `psql` | **NOT INSTALLED** (`CommandNotFoundException`) | Required for restore/rehearsal |
| Docker client | **29.8.1** installed | Required |
| Docker daemon | **NOT RUNNING** ("failed to connect to the docker API … The system cannot find the file specified") | Required for `db dump` |
| Disk space (C:) | ~336 GB free | Sufficient |

**Conclusion:** the documented logical export cannot run in the current state (Docker daemon off), and restore cannot run (no `psql`).

---

## 5. Proposed Backup Scope and Exclusions

### Include

| Category | Contents |
|---|---|
| Public schema DDL | 4 tables, 4 identity sequences, 13 RLS policies, 4 PK constraints, the `incubator_sessions_single_active` partial unique index |
| Public data | 5 rows total — `active_settings` (1), `incubator_presets` (3), `incubator_sessions` (1), `sensor_readings` (0) |
| Grants metadata | `GRANT`/`REVOKE` ACLs (grantor/grantee/privileges) for the four tables + sequences + schema USAGE |
| Roles metadata | `pg_roles` flags (name, super/bypassrls/login) + `pg_auth_members` edges (evidence only, not replayed) |
| Migration history | `supabase_migrations` schema + data |

### Exclude (by design)

- `auth` schema (65 users / 64 anonymous — contains emails and password material).
- `storage` schema and objects.
- Extension schemas and their configuration.
- API keys, JWT secrets, service-role keys, database passwords, project settings, Realtime/Auth config, Edge Function secrets.

---

## 6. Sensitive-Data Assessment

| Category | Sensitivity | Handling |
|---|---|---|
| Public table data (egg_type, temperatures, humidity, dates, counts, status) | **Not sensitive** — no PII, no identifiers | included |
| `auth.users` / identities / sessions | **Sensitive** (emails, password hashes, tokens) | **excluded** (public-only dump structurally omits `auth`) |
| Roles snapshot | Role names + flags only; **passwords are never captured** by `--role-only` | evidence only |
| Migration history | metadata (timestamps, version strings) | included |

No credential, token, password, hash, or secret value is included in the proposed scope. The distinction is explicit: **roles/grants metadata (included) ≠ authentication credentials (excluded)**.

---

## 7. Proposed Secure Destination

- **Proposed path:** `C:\EggIncubator\backups\` — a sibling of the repository `C:\EggIncubator\egg_incubator_app\`, i.e. **outside** the repo (consistent with the 08 doc's own suggestion).
- **Current status:** **does not exist** (`Test-Path` = False). It must be created under a future write-authorized step.
- **Disk space:** ~336 GB free on C: — ample.
- **Access restriction:** to be confirmed at creation time (local user directory; not shared, not committed to Git). The manifest/SHA-256 files stay with the backup, never in the repository.

If this destination cannot be created/verified under a later authorization, it is a **blocker**.

---

## 8. Verification and Checksum Plan

For each artifact (`roles.sql`, `schema.sql`, `data.sql`, `history_schema.sql`, `history_data.sql`, and the roles snapshot):

1. **SHA-256** checksum per file, recorded in a manifest.
2. **Completeness checks** (structural greps): `CREATE TABLE` ×4, `CREATE POLICY` ×13, `GRANT` lines present, `COPY public.incubator_sessions` (and other tables) present in `data.sql`, `CREATE ROLE` present in `roles.sql`, migration rows in `history_data.sql`.
3. **Manifest** listing: artifact filenames, timestamps, target project ref (`suopuhgtwyqkpupzvdng`), and SHA-256 values.
4. **MAIN-identity verification:** confirm the dump's table/sequence names match MAIN's 4-table inventory (not the 9-table TEST schema).
5. **Sensitive-content gate:** reject any artifact containing `COPY auth.` / `INSERT INTO auth.` or any secret-shaped value.

None of these artifacts will be generated in this round.

---

## 9. Risks and Unresolved Blockers

| # | Risk / blocker | Status |
|---|---|---|
| 1 | Docker daemon not running → `db dump` fails | **Blocker** (start Docker = separate action) |
| 2 | `psql` absent → restore/rehearsal impossible | **Blocker** (install = separate action) |
| 3 | CLI v2.118 < v3.0.0 | Minor (v2 `--linked` dump still works); confirm flags at run |
| 4 | Destination `C:\EggIncubator\backups` missing | **Blocker** (create = write action) |
| 5 | No platform backup (Round-47) — logical backup is the only recovery path being established | Reinforces urgency |
| 6 | `db dump` default is schema-only | Mitigated by component flags |
| 7 | Backup load on live app | Low (pg_dump MVCC snapshot; tiny data) |
| 8 | Restore never rehearsed; logical backup ≠ verified restore | Ongoing limitation |

**Deadline assessment:** backup can be completed before Nov 29 **only if** items 1, 2, and 4 are resolved in a follow-up authorization.

---

## 10. Proposed Execution Steps (future, separately authorized)

1. **Resolve tooling:** start the Docker daemon; install `psql` (or use PostgreSQL 17); optionally upgrade CLI to ≥ v3.0.0.
2. **Create destination:** `C:\EggIncubator\backups\` (outside the repo), confirm access restriction.
3. **Execute the component dump** against MAIN only (`--linked` / `--project-ref suopuhgtwyqkpupzvdng`):
   - roles snapshot (`pg_roles` + `pg_auth_members`, read-only queries)
   - schema + public data + migration history (`db dump` components)
4. **Run the verification plan** (§8): SHA-256, completeness greps, manifest, MAIN-identity check, sensitive-content gate.
5. **Do not restore or rehearse** until the dump is verified and a scratch environment is separately prepared.
6. Each step requires its own authorization; a passing backup does **not** authorize restore or any schema/data change.

---

## Final Confirmation

- **No SQL writes** were executed.
- **No database objects or records** were modified.
- **No backup or export** was created or downloaded.
- **No restore** was performed.
- **No credentials or configuration** were changed.
- **No TEST data** was accessed or exported.
- **No application source code** was modified.

Only read-only inspection, version/help checks, and documentation were performed. Only this report was written.

**STOP** — awaiting review and separate authorization before any backup execution (including starting Docker, installing `psql`, or creating the destination).
