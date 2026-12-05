# ROUND-14 — Migration Initialization Conflict Investigation
## SmartHatch `db-v1-machine-centric` migration package (read-only technical assessment)

Date: 2026-11-26 · Round: 14 · Type: read-only investigation & strategy recommendation

---

## 1. Executive summary

The Round-13 "restore-vs-migrations contradiction" is **confirmed and precisely characterized**. It is real, structural, and not a false alarm.

**The conflict in one sentence:** `supabase start` automatically applies `supabase/migrations/*.sql`, which creates the *same* legacy `public` objects (4 tables, 13 policies, single-active index) that the backup's `schema.sql` would create — and because `schema.sql` is a `pg_dump` output using non-idempotent `CREATE TABLE`/`CREATE POLICY`/`CREATE INDEX` (no `IF NOT EXISTS`), applying both is impossible: the package's own pre-restore emptiness check trips, and any attempt to replay `schema.sql` over the migration-built schema fails with "relation already exists".

**Root cause:** the package assumes the local scratch starts with an **empty `public`** (only CLI-managed schemas), but the repository's `supabase/migrations/` makes the CLI pre-populate `public`. The package flagged this as `[C-silence → A]` / `[5]` in `08` §4 item 1b but never resolved it.

**Recommendation (Option A achieved via Option C):** initialize the local scratch stack **without applying the repository's user migrations** (empty `public`), then run the package's restore sequence unchanged (`schema.sql` → `history` → replica-mode `data.sql`). This is the only strategy that (a) actually exercises and validates the production backup, (b) preserves the pre-restore emptiness check, (c) produces production-faithful migration history, and (d) leaves the repository, both hosted projects, and the migration design completely untouched.

**Classification: STRATEGY IDENTIFIED — IMPLEMENTATION NOT APPROVED.** The strategy is technically justified but requires a documentation revision and further review before any implementation.

---

## 2. Round-12 package integrity verification

| Check | Result |
|---|---|
| ZIP path | `supabase/drafts/db-v1-machine-centric_review9_2026-11-26.zip` |
| Expected SHA-256 | `630EFAF52F62FE95C6D1C6E1B3F135A4C62CBA5AAFFDE782F97830BD0D29C350` |
| Measured SHA-256 | `630EFAF52F62FE95C6D1C6E1B3F135A4C62CBA5AAFFDE782F97830BD0D29C350` — **MATCH** |

Package integrity confirmed. No discrepancy.

---

## 3. Round-13 findings cross-check

Re-inspected against the actual migration files (not the summary alone). Round-13's claims are **accurate**:

- ✅ `supabase/migrations/` contains migrations that create the 4 legacy tables, 13 policies, and the single-active index — verified this round against the full file contents (§4 below).
- ✅ The restore procedure (`08` §4) restores `schema.sql` + migration history and includes a pre-restore emptiness check that would stop on a non-empty `public`.
- ✅ The contradiction is real and unresolved in the documents.

Round-13's "NOT READY" classification remains correct; this round only deepens the conflict analysis and proposes a resolution strategy.

---

## 4. Complete inventory of existing migrations

`supabase/migrations/` contains **three** files:

| # | Filename (order) | Bytes | Content |
|---|---|---|---|
| 1 | `20260929070513_remote_schema.sql` | 9,097 | Full legacy schema |
| 2 | `20260929204930_remote_schema.sql` | **0** | Empty (no statements) |
| 3 | `20261012090000_incubator_sessions_single_active.sql` | 5,475 | Partial-unique "single active" index |

### 4.1 `20260929070513_remote_schema.sql` (legacy schema)

Verified object-by-object against the file:

- **Extensions** (`CREATE EXTENSION IF NOT EXISTS`, lines 20/27/34/41): `pg_stat_statements`, `pgcrypto`, `supabase_vault` (schema `vault`), `uuid-ossp` (schema `extensions`).
- **Tables** (`CREATE TABLE IF NOT EXISTS`, lines 52–142) — **4 tables, 22 columns**:
  1. `public.active_settings` (5 cols: id, egg_type, target_temperature, target_humidity, incubation_days)
  2. `public.incubator_presets` (5 cols; `egg_type NOT NULL`)
  3. `public.incubator_sessions` (8 cols; `start_date DEFAULT now()`, `status DEFAULT 'Active'`, `egg_quantity NOT NULL DEFAULT 0`, `eggs_hatched DEFAULT 0`, `temperature`)
  4. `public.sensor_readings` (4 cols; `recorded_at DEFAULT now()`)
- **Identity columns/sequences** (lines 64–71, 87–94, 113–120, 135–142): 4 identity sequences (`*_id_seq`).
- **Primary keys** (lines 146–162): `active_settings_pkey`, `incubator_presets_pkey`, `incubator_sessions_pkey`, `sensor_readings_pkey`.
- **Policies** (lines 166–214) — **13 policies**:
  - `incubator_sessions`: "Allow all for authenticated users", "Anyone can insert sessions", "Anyone can read sessions", "Anyone can update sessions" (4)
  - `active_settings`: "Anyone can insert active settings", "Anyone can read active settings", "Anyone can update active settings", "Authenticated users can insert settings", "Authenticated users can read settings", "Authenticated users can update settings" (6)
  - `incubator_presets`: "Anyone can read presets" (1)
  - `sensor_readings`: "Anyone can insert sensor readings", "Anyone can read sensor readings" (2)
- **RLS** (`ENABLE ROW LEVEL SECURITY`, lines 218–227): all 4 tables.
- **Publication** (line 232): `ALTER PUBLICATION supabase_realtime OWNER TO postgres`.
- **Grants**: schema `USAGE` to postgres/anon/authenticated/service_role (235–238); `GRANT ALL` on all 4 tables and 4 sequences to anon/authenticated/service_role (404–448).
- **Default privileges** (458–481): `ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL` on SEQUENCES/FUNCTIONS/TABLES to postgres/anon/authenticated/service_role.

**No foreign keys, no user functions, no triggers** exist in the legacy schema (the migration design adds those in `01_migration.sql`, not here).

### 4.2 `20261012090000_incubator_sessions_single_active.sql` (single-active index)

- Header documents application via **Supabase SQL Editor** on 2026-10-12 (no-op; index already existed).
- Forward statement (lines 85–87): `CREATE UNIQUE INDEX IF NOT EXISTS incubator_sessions_single_active ON public.incubator_sessions (status) WHERE (status = 'Active')` — a **partial unique index**.
- Rollback documented (line 51): `DROP INDEX IF EXISTS public.incubator_sessions_single_active`.

### 4.3 Empty migration

`20260929204930_remote_schema.sql` is **0 bytes**. It carries no objects but is part of migration ordering/history. Likely a `db pull` artifact. Not a blocker; deferrable.

### 4.4 Assumption about "empty database"

Migration 1 uses `CREATE TABLE IF NOT EXISTS` / `CREATE POLICY` / `CREATE EXTENSION IF NOT EXISTS`, i.e. it is **idempotent** and can be applied to a fresh database or an already-populated one (no-op where objects exist). Migration 3 is likewise `IF NOT EXISTS`. Neither migration assumes a strictly empty database *in the sense of erroring*; both are safe no-ops on overlap. This contrasts sharply with the **non-idempotent** `schema.sql` (see §6–7).

---

## 5. Local Supabase initialization analysis

### 5.1 What the repository setup expects

- `supabase/config.toml` is present (`project_id="egg_incubator_app"`, `db.major_version=17`, ports 54320–54324/54329).
- `supabase/migrations/` is present and populated (3 files).
- `supabase/README.md` (§"Local checks") documents only Node syntax/tests; it does **not** document a `supabase start` procedure.
- `docs/instructions/BACKEND.md:193` states no `supabase start`/`reset`/`link`/`db push` is needed for documentation validation — but does not define scratch initialization.

### 5.2 Does `supabase start` apply repository migrations? — Classification

| Claim | Status | Evidence |
|---|---|---|
| `supabase start` applies `supabase/migrations/*.sql` on local startup | **Confirmed by repository evidence + standard CLI behavior** | `docs/BE-01-session-ownership-audit.md:309–311`: "the file sits in `supabase/migrations/`, so any future `supabase db push` or `supabase db reset` will apply it (as a no-op)". The migrations exist precisely to make a "fresh deploy reproduce" the schema (`BE-01` §4.4a; migration 3 header). |
| A local migration history is maintained (`supabase_migrations.schema_migrations`) | **Standard CLI behavior; not directly evidenced in-repo** | The CLI records applied migrations in `supabase_migrations`; the package's Guard A and history restore both depend on this schema. |
| Empty local `public` is guaranteed after `supabase start` | **False** — `public` is populated by these migrations | Migration 1 creates 4 tables + 13 policies in `public`; applied on start. |
| Existing migrations run **before** the proposed restore | **Yes** | `supabase start` applies migrations at startup; the restore procedure runs *after* (`08` §4 item 1b "immediately after `supabase start`"). |

### 5.3 CLI version dependence

The *migration-application-on-start* behavior is the same in v2 and v3, so the conflict is **version-independent**. The *workaround mechanics* (running `supabase start` against a different working directory) must be confirmed against the actual CLI version. Installed CLI is **v2.118.0** (below the package's required v3.0.0), and its `.ps1` shim is blocked by PowerShell execution policy (`.cmd` works). Version-specific details below are therefore flagged as **requiring a controlled future test**, not asserted as certain.

### 5.4 Can startup avoid applying repository migrations without modifying them?

Yes, in principle — by **running the CLI against a scratch working directory that has its own `config.toml` and an empty/absent `migrations/` directory**. This keeps the repository's `supabase/migrations/` byte-identical while giving a genuinely empty `public`. (This is Option C, §8.) Exact flag form (`--workdir`, or `cd` into the scratch dir) to be confirmed at run time.

---

## 6. Restoration procedure analysis

References: `08` §4 items 1/1b/2/3; `09` §4; `README` Phase 2; `00_pre_migration_verification.sql`.

1. **What is expected after local init?** Per `08` §4 item 1b: local `public` should contain **zero tables/views** (only the CLI's managed schemas). This expectation is **contradicted** by the repo migrations (they create 4 tables + 13 policies in `public`).
2. **When is the emptiness check performed?** "immediately after `supabase start`" and **before any restore** (`08` §4 item 1b).
3. **Which schemas/objects are expected empty?** Only the **application** schema `public` is checked for emptiness. The package does **not** require the whole PostgreSQL instance to be empty — the CLI-managed schemas (`auth`, `storage`, `extensions`, `supabase_migrations`, etc.) are expected to pre-exist.
4. **How is `schema.sql` obtained?** `supabase db dump --remote=<CONN> -f schema.sql` — schema-only, **non-managed schemas** (≈ `public`), `pg_dump`-generated (`08` §2 component B).
5. **How is migration history restored?** `--schema supabase_migrations -f history_schema.sql` (schema) + `--schema supabase_migrations --data-only -f history_data.sql` (rows), replayed after `schema.sql`/`data.sql` (`08` §4 item 2).
6. **Which objects does restoration create?** The same 4 tables + 13 policies + single-active index + grants + default privileges (from `schema.sql`), plus `supabase_migrations` history (from `history_*`).
7. **Which objects might already exist because of repository migrations?** Exactly the same 4 tables + 13 policies + single-active index + grants + default privileges, **plus** 3 `schema_migrations` rows.
8. **Does the procedure distinguish an empty PostgreSQL instance from an empty application schema?** Yes, in spirit — it checks only `public` (§4 item 1b). But it does **not** account for `supabase_migrations.schema_migrations` already holding the repo's 3 rows.
9. **Could migration history indicate migrations applied even if objects absent?** Yes — the CLI's `schema_migrations` table records filenames even for the 0-byte migration. If `supabase start` applies the repo migrations, history says "3 migrations applied" while the package expects to restore production's own history.
10. **Could restoration overwrite/duplicate/conflict?** Yes. `schema.sql` uses non-idempotent `CREATE TABLE`/`CREATE POLICY`/`CREATE INDEX`; replaying over migration-built objects **errors**; replaying `history_data.sql` over the CLI's 3 recorded rows **duplicates/conflicts**.

**Key insight:** `schema.sql` (from `pg_dump`) and the repository migrations are **not interchangeable**. `schema.sql` is a non-idempotent snapshot; the migrations are idempotent and carry their own history. The package's §4 item 1b already recognizes that a migration-built `public` is a "changed restore baseline"; the missing piece is a *mechanism* to start empty.

---

## 7. Object-overlap / conflict matrix

`M1` = `20260929070513_remote_schema.sql`; `M3` = `20261012090000_…single_active.sql`. `schema.sql` = production `supabase db dump` (schema-only).

| Object | Existing migration source | Proposed restore source | Conflict type | Evidence | Risk |
|---|---|---|---|---|---|
| Table `active_settings` (5 cols) | M1:52–58 | `schema.sql` `CREATE TABLE` | Same name; definition must be verified (potential drift) | M1 vs `09` §4 "4 tables/22 cols" | HIGH — duplicate relation error |
| Table `incubator_presets` (5 cols) | M1:75–81 | `schema.sql` | Same name; def to verify | | HIGH |
| Table `incubator_sessions` (8 cols) | M1:98–107 | `schema.sql` | Same name; def to verify | | HIGH |
| Table `sensor_readings` (4 cols) | M1:124–129 | `schema.sql` | Same name; def to verify | | HIGH |
| PK `active_settings_pkey` | M1:146–147 | `schema.sql` | Exact duplicate | | HIGH — dup constraint |
| PK `incubator_presets_pkey` | M1:151–152 | `schema.sql` | Exact duplicate | | HIGH |
| PK `incubator_sessions_pkey` | M1:156–157 | `schema.sql` | Exact duplicate | | HIGH |
| PK `sensor_readings_pkey` | M1:161–162 | `schema.sql` | Exact duplicate | | HIGH |
| Identity sequences (4 × `*_id_seq`) | M1:64–71… | `schema.sql` | Exact duplicate | | HIGH |
| 13 legacy policies | M1:166–214 | `schema.sql` `CREATE POLICY` | Same name | `09` §4 "13 policies verbatim" | HIGH — dup policy |
| RLS enable (4 tables) | M1:218–227 | `schema.sql` | Idempotent | | LOW — no-op |
| Partial unique index `incubator_sessions_single_active` | M3:85–87 | `schema.sql` `CREATE INDEX` | Same name/def | `00` Guard D | HIGH — dup index |
| Schema `USAGE` grants | M1:235–238 | `schema.sql` `GRANT` | Idempotent | | LOW |
| Table/sequence `GRANT ALL` (anon/auth/service_role) | M1:404–448 | `schema.sql` `GRANT` | Idempotent | `00` `legacy_acl_before` | LOW |
| Default privileges (postgres/public) | M1:458–481 | `schema.sql` | Accumulative; possible divergence | `00` `default_acls_before` (production=6 entries) vs M1 (3 object types) | MEDIUM — drift |
| `schema_migrations` history rows | CLI records M1+M2+M3 on `supabase start` | `history_data.sql` (production rows) | Dependency conflict / possible duplication | `BE-01` (manual SQL-editor application, not `db push`) | HIGH — history divergence |
| Extensions (pgcrypto, uuid-ossp, pg_stat_statements, supabase_vault) | M1:20–41 | **not in `schema.sql`** (managed schemas) | No overlap (CLI provides) | `08` §1 (managed-schema exclusion) | LOW |
| Publication `supabase_realtime` owner | M1:232 | `schema.sql` (likely) | Idempotent | | LOW |

**Summary:** the overlap is total for the application schema (tables/columns/PKs/sequences/policies/index) — these are **same-name objects with duplicate-object errors if both sources are applied**. Only grants/RLS/default-privileges are idempotent, and default-privileges carry a **drift** risk that the package already mitigates via `00` `default_acls_before`. The migration-history rows carry a **dependency conflict** (repo's CLI-recorded rows vs production's restored rows).

---

## 8. Evaluation of initialization options A–E

### Option A — Empty local database before restoration

**How:** start the local stack so that `public` is empty (no user migrations applied), then run the documented restore `schema.sql` → history → replica-mode `data.sql`.

**Prerequisites:** a way to start empty (see Option C); Docker daemon running; CLI ≥ v3.0.0; `psql` 17.

**Benefits:** exercises the *actual* production backup (the rehearsal's whole purpose); preserves the emptiness check meaningfully; produces production-faithful schema and history; no collisions (empty → `CREATE TABLE` succeeds).

**Risks:** needs a scratch initialization mechanism (config copy → divergence risk); does not, by itself, prove production's history matches the repo files.

**Compatibility:** repo = untouched; package = fully compatible (no doc change to the *restore* logic; only the *startup* step changes).

**Changes required:** documentation (a startup step), plus the scratch mechanism.

**Testable safely?** Yes — controlled `supabase start` in a scratch dir; verify `public` empty via `00`-style read-only query; then a dry-run `schema.sql` (`--dry-run`) before real restore.

**Reject?** No.

### Option B — Apply repository migrations first

**How:** let `supabase start` apply the repo migrations, then restore only `data.sql` + synthetic fixtures (skip `schema.sql` and history restore).

**Benefits:** simplest; no scratch dir.

**Risks:** does **not** validate the production `schema.sql` (defeats the rehearsal); migration history = repo's (possibly divergent from production); relies on repo migrations being byte-identical to production (unverified drift); leaves the single-active index/policies built from *migrations*, not from the backup.

**Compatibility:** package = partially incompatible (must drop the `schema.sql`/history steps and weaken the "00 proves the replica is faithful" claim).

**Changes required:** substantial doc rewrite of `08` §4 / `09` §4 / `README` Phase 2.

**Reject?** **Yes** — it silently substitutes "repo migrations" for "verified production backup," contradicting the package's core safety rationale.

### Option C — Dedicated scratch initialization config / isolated migration directory

**How:** create a scratch working directory (outside the repo) containing a copy of `config.toml` and an **empty** (or absent) `migrations/`; run `supabase start` there so no repo migrations are applied. This is the **mechanism** that realizes Option A.

**Benefits:** clean isolation; repo `supabase/migrations/` byte-identical; empty `public` guaranteed; no hosted project touched.

**Risks:** `config.toml` now exists in two places → must be kept in sync (ports, `major_version`, auth flags); scratch dir is outside version control.

**Compatibility:** repo = untouched; package = compatible.

**Changes required:** documentation + a small ops step (copy config, empty migrations).

**Reject?** No — this is the recommended mechanism.

### Option D — Different controlled restore sequence (drop-first, or reset-with-clean-dir)

**How:** after `supabase start` built the schema from repo migrations, either `DROP` the migration-built `public` objects before restore, or run `supabase db reset` against a clean migrations dir.

**Benefits:** stays inside the repo dir.

**Risks:** `DROP`-before-restore is destructive and error-prone (must drop in exact dependency order); `db reset` with the repo migrations re-applies them (non-empty) unless the dir is swapped first (which is Option C in disguise); does not validate the backup any better than A.

**Compatibility:** package = requires doc changes.

**Reject?** **Yes** as a distinct strategy — the safe variants collapse into Option A/C, and the destructive variants add risk without benefit.

### Option E — Verify-not-restore (hybrid)

**How:** build scratch from repo migrations, then **diff** the backup's `schema.sql` against the migration-built schema instead of replaying it; replay only `data.sql` + fixtures.

**Benefits:** validates the backup *content* without a collision.

**Risks:** complex — requires a faithful schema-diff tool/process; still diverges from the package's documented restore; migration history remains repo's; the "restore rehearsal" no longer tests the actual restore path.

**Compatibility:** package = requires significant new procedure + doc changes.

**Reject?** **Not rejected, but deprioritized** — it is a fallback if Option A/C proves infeasible for a reason not yet known; it is more complex and lower-fidelity than A/C.

---

## 9. Recommended strategy and technical justification

**Recommendation: Option A (empty local database before restoration), implemented via Option C (a dedicated scratch initialization with an empty/absent migrations directory).**

**Why it is safer than the alternatives:**

1. **It validates the production backup, not the repo files.** The rehearsal's purpose (`09:31`: "`00` passing against the scratch target *is* the objective proof that the replica is faithful") depends on restoring from the **backup** (`schema.sql`), not from repo migrations. Options B/D/E all substitute migrations for the backup and weaken or defeat this proof.
2. **It preserves the pre-restore emptiness check.** Starting empty makes `08` §4 item 1b meaningful: a non-empty `public` would be a genuine anomaly, not the normal outcome.
3. **It avoids accidental application of legacy migrations** — the repo `supabase/migrations/` is simply never read by the scratch CLI (scratch has its own empty migrations dir).
4. **It preserves schema and migration history fidelity** — `schema.sql` + `history_schema.sql`/`history_data.sql` reproduce production's actual schema and `supabase_migrations` rows, satisfying Guard A from the backup, not from a CLI-side re-derivation.
5. **It never touches the production or test project** — scratch is a standalone local stack; no `--linked`, no `--project-ref`, and the existing `.temp` link is irrelevant because scratch uses a separate working directory.
6. **It requires no change to the migration design, SQL, P1–P5, or fixture/UUID process** — only the *startup* step and its documentation change.

**What changes are necessary before implementation (documentation/ops, not SQL):**
- Document a "scratch initialization" step: copy `config.toml` to an out-of-repo scratch dir with an empty `migrations/`; run `supabase start` there; confirm `public` empty.
- Record the `config.toml` copy must stay in sync with the repository's (ports, `major_version=17`, auth flags) — and that this is a *known maintenance cost* of Option C.
- Update `08` §4 item 1b wording from "would mean the stack applied the repository's migrations" (an assumption) to a deterministic statement: the scratch stack is initialized migration-free by design.

**What evidence would prove it works (future, separately authorized):**
- `supabase start` in the scratch dir completes; a read-only `SELECT count(*) FROM pg_tables WHERE schemaname='public'` returns 0.
- `schema.sql` replays cleanly (no "already exists" errors) with `ON_ERROR_STOP=1`.
- `00_pre_migration_verification.sql` then passes **unmodified** against the restored replica (all guards + `default_acls_before` + `legacy_acl_before`).

**This option is presented as technically justified, not as proven** — the CLI's exact scratch-directory behavior must be confirmed in a controlled, separately authorized test before it is relied upon.

---

## 10. Required future documentation or configuration changes

1. **`08_backup_and_recovery.md` §4 item 1/1b** — replace the "[C-silence → A]" uncertainty with an explicit "initialize scratch migration-free" step and state the config-copy maintenance requirement.
2. **`README.md` Phase 2 P2.1–P2.3** — align the environment-prereq wording with the migration-free startup step.
3. **`09_test_target_proposal.md` §4 baseline table** — note that `schema.sql` (not repo migrations) is the scratch schema source.
4. **No change** to `supabase/config.toml`, `supabase/migrations/`, any SQL file, the package ZIP, validators, or application source.

---

## 11. Proposed safe verification plan (future, separately authorized)

1. **Environment**: confirm Docker daemon running, CLI ≥ v3.0.0, `psql` 17, ≥7 GB free RAM (separate authorization to install/upgrade).
2. **Scratch dir**: create an out-of-repo scratch dir with a synced `config.toml` and empty `migrations/`.
3. **Startup (separate authorization)**: `supabase start` there → **NOT EXECUTED**.
4. **Emptiness (read-only)**: verify `public` has zero tables.
5. **Dry-run restore**: `psql --dry-run` (or `pg_restore --list`/`--dry-run`) of `schema.sql` to confirm no object collisions.
6. **Full restore (separate authorization)**: `schema.sql` → history → replica-mode `data.sql`.
7. **Preflight (separate authorization)**: `00_pre_migration_verification.sql` passes unmodified.

Every step that starts a service, connects to a database, or writes is separately authorized and **NOT executed this round**.

---

## 12. Unresolved questions and blockers

1. **Production migration-history truth (unresolved, needs a read-only production check).** `BE-01` records the single-active index was applied via **SQL Editor**, not `db push`. This raises the question whether production's `supabase_migrations.schema_migrations` actually contains rows (or even whether the schema exists) — which affects what `history_data.sql` will contain and whether Guard A is meaningful. **The package's Phase 1 backup (separately authorized) is the correct way to capture this** (`history_schema.sql`/`history_data.sql`). Do not assume.
2. **CLI version / scratch-directory behavior (unresolved, needs controlled test).** Installed v2.118.0 < required v3.0.0; exact `--workdir`/empty-migrations behavior unverified.
3. **Default-ACL drift (partially resolved by package).** M1 sets 3 object-type default-privilege rows; the package records a 6-entry production baseline. The `00` `default_acls_before` check exists precisely for this; treat it as mandatory.
4. **Empty migration file** (`20260929204930_remote_schema.sql`, 0 bytes) — confirm intent.
5. **Tooling blockers from Round-13 remain:** CLI version, missing `psql`, Docker daemon status, RAM headroom.

---

## 13. Explicit authorization checkpoints for future implementation

| # | Future action | Separate authorization? |
|---|---|---|
| 1 | Install/upgrade CLI to ≥ v3.0.0 | Yes |
| 2 | Install PostgreSQL 17 (`psql`) | Yes |
| 3 | Start Docker daemon | Yes |
| 4 | Create scratch dir + copy `config.toml` (empty migrations) | Yes |
| 5 | `supabase start` (scratch) | Yes |
| 6 | Production backup creation (Phase 1) | Yes (precedes restore) |
| 7 | Scratch restore (`schema.sql` → history → data) | Yes |
| 8 | Synthetic fixtures | Yes |
| 9 | UUID read-back + placeholder fill | Yes |
| 10 | `00` / `01` / `03` / `02` execution | Yes (each) |
| 11 | Scratch cleanup | Yes |

Invariants preserved: passing `00` ≠ authorize `01`; local scratch ≠ any hosted-project access; production migration remains a separate future project.

---

## 14. Final readiness classification

**STRATEGY IDENTIFIED — IMPLEMENTATION NOT APPROVED.**

A technically justified and clearly safer initialization strategy exists (Option A via Option C: start the local scratch with an empty migrations directory, then restore the production backup unchanged). It preserves the package's safety checks, the pre-restore emptiness check, the P1–P5 decisions, and the synthetic-UUID rule, and it avoids modifying the production/test projects and the repository migrations. It is **not yet implemented or proven**, and it requires a documentation revision and further review (production migration-history verification, CLI-version behavior, and the remaining Round-13 tooling blockers) before any scratch preparation. It must not be treated as "ready to proceed."

---

## Final operation confirmation (all answers NO)

| Question | Answer |
|---|---|
| Was SQL executed? | **NO** |
| Was any database contacted? | **NO** |
| Was Docker/Supabase/PostgreSQL started? | **NO** |
| Was any backup or restoration performed? | **NO** |
| Was any fixture or signup account created? | **NO** |
| Was any hosted Supabase project accessed? | **NO** |
| Was any credential or secret accessed? | **NO** |
| Was any configuration or migration file modified? | **NO** |
| Was any documentation outside the required report modified? | **NO** |
| Was any Git operation performed? | **NO** |

This round was investigation and recommendation only. No initialization strategy was implemented, and no database-related action was performed.
