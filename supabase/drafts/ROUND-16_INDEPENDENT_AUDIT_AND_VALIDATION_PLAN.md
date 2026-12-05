# ROUND-16 — Independent Audit of Round-15 and Technical Validation Plan
## Read-only audit · scratch-initialization validation planning · nine-table investigation

Date: 2026-11-26 · Round: 16 · Type: read-only audit & planning (no execution)

---

## 1. Executive verdict

**ROUND-15 AUDIT PASSED — TECHNICAL VALIDATION PLAN PENDING APPROVAL.**

The Round-15 documentation revision is **verified correct and complete**: the four authorized files contain exactly the changes described, their current SHA-256 hashes match the Round-15 manifest, SQL files `00`–`07` remain byte-identical to the Round-12 baseline, the empty-migrations scratch approach is described consistently across `08`/`09`/`README`, and all P1–P5 decisions, STOP conditions, `Target:`-confirmation, synthetic-UUID rule, and the `00`-vs-`01` authorization distinction remain intact (offline validator 262/262).

The **nine-table inventory cannot be established from local evidence** — the authoritative LIVE-VERIFIED catalog documents **four** application tables (in both production and the test project), and the number "nine" appears locally only as "nine user CSVs" and "nine public objects" (4 tables + 4 sequences + 1 function), never as nine tables.

A **technical validation plan** is drafted below but is **not approved**; the CLI scratch-directory mechanics remain UNVERIFIED and must be confirmed by a separately authorized controlled test before any reliance.

---

## 2. Round-15 independent audit results

### 2.1 The four authorized files contain the described changes — VERIFIED

| Round-15 claim | Verified in current file? |
|---|---|
| `08` §4 items 1/1a/1b/1c (scratch dir, isolated config, empty migrations, emptiness check) | **Yes** — present verbatim |
| `08` §4 item 2 migration-history "captured, not assumed" note | **Yes** |
| `08` §4a "Scratch configuration isolation" + "no non-executing dry-run" | **Yes** |
| `09` A1 empty-scratch wording + "Distinctions" note + sequence "empty local scratch" | **Yes** |
| `README` P2.2 (scratch directory) and P2.3 (item 1c) | **Yes** |
| `MANIFEST.md` Round-15 record + updated hashes | **Yes** |

These were confirmed by direct read/diff against the Round-12 ZIP extraction (`db-v1-machine-centric_review9_2026-11-26.zip`), not by trusting the Round-15 report.

### 2.2 Current hashes match the Round-15 manifest — VERIFIED

| File | Current SHA-256 (re-measured) | Matches Round-15 manifest |
|---|---|---|
| `08_backup_and_recovery.md` | `FB247C061E1CE7E474890DB812CE3A0FE186ED0A3C1E16F4ABF4193D5B60718C` | ✓ |
| `09_test_target_proposal.md` | `63D8B3FC67A1F211D6BE1DBD4FD759D1557F2AA7E38FFF8BD2F7EE9D1CD5422C` | ✓ |
| `README.md` | `F7127CA9DE9D410D61BB3610BCC33F3C5C3280F3F005A4B22F36B44F2D60A30C` | ✓ |
| `MANIFEST.md` | `9CC3AA7588003E9DB31F8BEF206DAEDC69601EE67B034CFD0ABDFF42AACD5267` | ✓ |

### 2.3 SQL `00`–`07` byte-identical to Round-12 baseline — VERIFIED

Each of `00_pre_migration_verification.sql`, `01_migration.sql`, `02_rollback.sql`, `03_post_migration_verification.sql`, `04_rls_security_test_plan.md`, `05_owner_provisioning.md`, `06_flutter_cutover_checklist.md`, `07_security_definer_audit.md` was re-hashed against the extracted Round-12 ZIP and found **IDENTICAL**.

### 2.4 No unauthorized file changes (to the extent baseline evidence allows)

The package folder is untracked in git, so there is no commit history to diff; however, the Round-12 ZIP provides a byte-level baseline. Hash comparison shows **only** `08`, `09`, `README`, and `MANIFEST` differ from Round-12, and those differences are exactly the Round-15 documentation changes. `supabase/config.toml`, `supabase/migrations/`, application source, validators, and tooling are untouched. (This is the strongest verification available without a git-tracked package history.)

### 2.5 Consistency with Round-13/14 findings — VERIFIED (no contradiction)

Round-15 does not contradict Round-13 (NOT READY, blockers) or Round-14 (Option A via C recommendation). It correctly implements the Round-14 recommendation and keeps the Round-13 blockers (CLI version, `psql`, Docker, RAM) as prerequisites.

### 2.6 Safety gates preserved — VERIFIED

The offline package validator passes **262/262** with the validator byte-identical (`52AA00995592577D9497153BB72CD8A48A7AE5345B33ACEBC5597AAB4674397E`). This confirms the P1–P5 literals, `Target:`-confirmation, STOP conditions, `roles.sql NOT restored`, synthetic-UUID rule, phase markers, and `00`/`01` distinction all remain intact.

### 2.7 Empty-migrations approach consistent across `08`/`09`/`README` — VERIFIED

All three documents now state the same sequence: dedicated scratch directory → isolated `config.toml` → empty/absent `migrations/` → `supabase start` (separately authorized) → empty-`public` check → restore `schema.sql` (not repo migrations) → history → data.

---

## 3. Exact verified hashes and baseline comparisons

| File | Round-12 (baseline) | Round-15 (current) | Status |
|---|---|---|---|
| `08` | `92E5F81E…BFF47A` | `FB247C06…B60718C` | changed (documentation) |
| `09` | `A0A17CF9…B49A221`→`A0A17CF9…1B38D` (R12) | `63D8B3FC…CD5422C` | changed (documentation) |
| `README.md` | `6D504DB9…3389CA` | `F7127CA9…D60A30C` | changed (documentation) |
| `MANIFEST.md` | `9BF507EA…2B6CA7` | `9CC3AA75…ACD5267` | changed (manifest) |
| `00`–`07` | (Round-12 values) | identical | **unchanged** |

Round-12 ZIP SHA-256 verified: `630EFAF52F62FE95C6D1C6E1B3F135A4C62CBA5AAFFDE782F97830BD0D29C350` (matches).

---

## 4. Remaining technical uncertainties

1. **CLI scratch-directory mechanics (UNVERIFIED [5]).** Whether `supabase start` run against a scratch directory with an empty `migrations/` genuinely avoids reading `supabase/migrations/` — and how the CLI resolves the workdir/`--workdir` flag — has not been confirmed against the installed CLI (v2.118.0 < required v3.0.0). This is the single most important open question.
2. **Whether copying `config.toml` is sufficient for isolation.** It is **not**, by itself — `.temp/` link metadata and the migrations/seed directory location must also be isolated; documented in `08` §4a but unverified in practice.
3. **Whether project-link metadata can be absent / how to verify without hosted access.** Verifiable only by inspecting the scratch directory for absence of `.temp/` link files (a local, secret-free check); a live `supabase projects list` is a future authorized step, not part of scratch isolation.
4. **Which schemas `supabase start` creates and whether `public` is left empty.** Expected (CLI-managed schemas present; `public` empty when no user migrations) but unverified locally.
5. **How to distinguish CLI-managed schemas from the application `public` schema.** By querying `pg_tables`/`information_schema.tables WHERE table_schema='public'` — documented but not yet executed.
6. **Production migration-history truth.** Still requires the Phase-1 backup (`history_schema.sql`/`history_data.sql`) to determine whether production's `supabase_migrations.schema_migrations` has rows at all.
7. **CLI/PostgreSQL versions.** CLI v2.118.0 (< v3.0.0 required); `psql` not installed; both are Round-13 blockers that remain.
8. **Resource limits.** 7.34 GB total / 0.77 GB free RAM — a hard constraint on `supabase start` that remains unaddressed.

---

## 5. Proposed separately authorized technical validation stages

None of these are executed. Each stage is a distinct authorization; no stage implies the next. Service-starting, database-contacting, or backup-producing steps are labeled **NOT EXECUTED — REQUIRES SEPARATE AUTHORIZATION**.

**Stage V0 — Offline tooling/version inspection (authorized, read-only).**
Verify `docker --version`, `supabase --version` (expect ≥ v3.0.0 after any authorized upgrade), `psql --version` (expect 17.x), `node --version`. Evidence: recorded versions. STOP if CLI < v3.0.0 or `psql` missing.

**Stage V1 — Software install/upgrade (separately authorized).** Upgrade Supabase CLI; install PostgreSQL 17 client. **NOT EXECUTED.**

**Stage V2 — Scratch-directory construction (separately authorized, offline file operations only).** Create an out-of-repo scratch directory; copy `config.toml`; create an empty `migrations/`; confirm no `seed.sql` and no `.temp/` link metadata. Evidence: directory listing; a by-shape (no-secret) grep showing no hosted ref / link metadata. STOP if any `.temp/` link file or hosted ref is present.

**Stage V3 — Local service startup (separately authorized).** `docker` daemon start + `supabase start` from the scratch directory. **NOT EXECUTED.** Evidence: `supabase status` shows the stack; a `Target:` line captured.

**Stage V4 — Database inspection (separately authorized, read-only).** Confirm `public` has zero tables (`SELECT count(*) FROM information_schema.tables WHERE table_schema='public'`) and that only CLI-managed schemas exist. Evidence: the count (expected 0). STOP if non-empty (would prove the CLI read repository migrations).

**Stage V5 — Backup production (Phase 1, separately authorized).** Produce `roles.sql` + snapshot, `schema.sql`, `data.sql`, `history_schema.sql` + `history_data.sql`, with PII gate and SHA-256. **NOT EXECUTED.**

**Stage V6 — Restore into scratch (separately authorized).** `schema.sql` → history → replica-mode `data.sql` (P4 Option 2). **NOT EXECUTED.** Evidence: `ON_ERROR_STOP=1` success; roles/membership snapshot diff equal; default-ACL equality.

**Stage V7 — Post-restore verification (separately authorized, read-only).** `00_pre_migration_verification.sql` passes unmodified; migration-history consistent with the restored `history_data.sql` (no manufactured records). STOP on any guard failure or history conflict.

**Stage V8 — Rollback/cleanup (separately authorized, only if needed).** `02_rollback.sql` or discard scratch.

---

## 6. Nine-table inventory findings (Task 4)

**The nine-table inventory is NOT established by local evidence.** The authoritative local documents record **four** application tables, not nine.

### Verified table inventory (LIVE VERIFIED)

| # | Table | Source (file:line) | In migration package? |
|---|---|---|---|
| 1 | `public.active_settings` | `SmartHatch_Supabase_Actual_Schema_Inventory.md:88–104`; `migrations/20260929070513_remote_schema.sql:52` | Yes — legacy table, transformed by `01_migration.sql` (member-gated RLS, singleton) |
| 2 | `public.incubator_presets` | Inventory `:106–122`; migration `:75` | Yes — legacy table, transformed |
| 3 | `public.incubator_sessions` | Inventory `:124–158`; migration `:98` | Yes — legacy table, gains `incubator_id`/`owner_user_id` |
| 4 | `public.sensor_readings` | Inventory `:159–179`; migration `:124` | Yes — legacy table, transformed (member-read/service-write) |

This is corroborated by `docs/integration/cha-execution/2026-10-30-test-catalog.sql` (test project, `public`+`private` schemas) and `docs/integration/cha-execution/supplied-csv-review.json` (only the four `public` tables appear; no `private`-schema tables).

### Where "nine" actually appears locally

- "**nine user CSVs**" — `supplied-csv-review.json:2` (nine CSV files reviewed, not tables).
- "**Nine public objects** owned by postgres: one helper function, four sequences and four tables" — `SmartHatch_Cha_Reports_Import.json:82` (nine *objects*, not nine tables).

### Coverage gaps / discrepancies (supported by local files)

- The migration package's `01_migration.sql` creates **6 new tables** (`incubators` `:177`, `incubation_memberships` `:267`, `incubation_access_audit` `:294`, `incubation_notifications` `:306`, `incubation_ownership` `:322`, `incubation_results` `:328`). Post-migration total = 4 legacy + 6 new = **10 tables**, not 9.
- **Discrepancy flagged (not resolved):** `09_test_target_proposal.md:12,43–44` describes `smarthatch-test` as having a "per-session schema" (`incubation_ownership` keyed to sessions, `incubation_memberships` with `session_id`, `incubator_sessions_single_active_per_owner`, `owner_user_id` on sessions, 18 policies, 23 function bodies). This **contradicts** the LIVE-VERIFIED October catalog (`SmartHatch_Supabase_Actual_Schema_Inventory.md` and `supplied-csv-review.json`), which found the same 4 legacy tables / 13 policies / no public functions on the test project. This is outside the Round-15 scope and is reported here for a future review; it does not affect the scratch-initialization documentation.

---

## 7. Blockers and STOP conditions

**Blockers (unchanged from Round-13, still present):**
- Supabase CLI v2.118.0 < required v3.0.0 (upgrade is a separately authorized software change).
- `psql` (PostgreSQL 17) not installed.
- Docker daemon running status unconfirmed.
- RAM headroom (0.77 GB free / 7.34 GB total).
- Production backup does not yet exist (Phase 1 not performed).

**STOP conditions (from `08` §4c, preserved):** CLI < v3.0.0 / Docker not running / `psql` missing; `Target:` line absent or non-local; local `public` non-empty before restore; PII-gate hard reject; roles/membership snapshot mismatch; default-ACL mismatch; fixture/placeholder invalid; D-PRESETS undecided; `00` not passing unmodified; backup SHA-256/completeness incomplete; any scratch command using `--linked`/`--project-ref`/`--remote`/`--db-url`; insufficient free RAM.

---

## 8. Exact operations that remain unauthorized

SQL execution · any database connection or inspection · Docker/Supabase/PostgreSQL startup · scratch database creation · backup creation or restoration · fixture/account creation · hosted Supabase access (`smarthatch-test` and `egg incubator`) · credential/secret/environment-variable inspection · config/migration/source/tooling modification · any Git operation · deployment or production operation · any change to the Round-15 documentation or the migration package. This round wrote only this report.

---

## 9. Recommended next step

1. **Approve the technical validation plan (Stage V0–V8)** as the next separately gated action, beginning with Stage V0 (offline tooling inspection) and Stage V1 (authorized CLI upgrade + `psql` install) — the two prerequisites that unlock everything downstream.
2. **Separately resolve the flagged discrepancy** in `09_test_target_proposal.md` (its characterization of `smarthatch-test` vs. the LIVE-VERIFIED October catalog) before any test-target decision depends on it.
3. **Do not** proceed to scratch startup or restoration until the Stage V2/V3 CLI mechanics are confirmed in a controlled test.

---

## Final operation confirmation (all NO)

SQL execution: **NO** · database contact: **NO** · Docker/Supabase/PostgreSQL startup: **NO** · backup/restore: **NO** · fixture/account creation: **NO** · hosted project access: **NO** · credential/secret access: **NO** · config/migration/source/tooling modification: **NO** · documentation modification (outside this report): **NO** · Git operation: **NO**.

This round was audit and planning only. The proposed technical validation plan was **not** executed.
