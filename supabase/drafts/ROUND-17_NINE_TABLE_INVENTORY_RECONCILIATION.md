# ROUND-17 — Nine-Table Inventory and Test-vs-Main Evidence Reconciliation
## Read-only evidence audit · no hosted access · no SQL · no database operation

Date: 2026-11-26 · Round: 17 · Type: read-only reconciliation

---

## 1. Executive verdict

**NO SUFFICIENT LOCAL EVIDENCE — SEPARATE READ-ONLY VERIFICATION REQUIRED.**

The user's understanding that the test database has **nine tables** is **not supported by any local artifact**. Every LIVE-VERIFIED catalog in the repository identifies exactly **four** application tables (`active_settings`, `incubator_presets`, `incubator_sessions`, `sensor_readings`) — identically in both the test project and the main project. The word "nine" appears locally only as "nine user CSVs", "nine public objects" (4 tables + 4 sequences + 1 helper function), and unrelated "nine fixture shapes/dispositions/tests" — never as nine tables.

The **18-policy / 23-function** figures appear in **only one** place — `09_test_target_proposal.md:43` — and **contradict** the LIVE-VERIFIED October catalogs, which recorded **13 policies and zero public functions** on the test project. No local artifact reconciles these two descriptions.

Resolving whether nine tables exist (and which project they belong to) requires a **separately authorized, read-only catalog inspection** — which was **not** performed in this round.

---

## 2. Exact files and artifacts inspected

| Artifact | Path | Relevance |
|---|---|---|
| Main-project live inventory | `SmartHatch_Supabase_Actual_Schema_Inventory.md` (dated 2026-10-27) | LIVE VERIFIED 4-table catalog for `egg incubator` (`suopuhgtwyqkpupzvdng`) |
| Test-project catalog query | `docs/integration/cha-execution/2026-10-30-test-catalog.sql` | Read-only catalog targeting `zbwntspdecngnicllwlw` (`public`+`private`) |
| CSV structural review | `docs/integration/cha-execution/supplied-csv-review.json` | Tables/policies/grants/constraints/indexes for the test catalog |
| Supplemental CSV review | `docs/integration/cha-execution/supplemental-csv-review.json` (lines 1108–1115) | "Four public base tables", "0/1 functions", no `supabase_migrations` |
| Report JSON | `SmartHatch_Cha_Reports_Import.json` | Embeds catalog findings incl. "nine public objects" (line 82) |
| Build/portal script | `docs/integration/cha-execution/build-portal.cjs` | Confirms "All catalog SQL explicitly targeted the TEST ref" |
| Independent schema verification | `docs/integration/cha-execution/INDEPENDENT_SCHEMA_VERIFICATION.md` | JSON-schema (not DB-catalog) verification |
| Migration drafts | `supabase/migrations/*.sql` | 4 legacy tables (migration 1); single-active index (migration 3) |
| Migration package | `supabase/drafts/db-v1-machine-centric/*` (esp. `09`, `01`, `00`, `07`) | 18-policy/23-function claim; 6 new-table `CREATE`s |
| Backend handover | `docs/backend-handover/03-DATABASE-SQL-AND-MIGRATIONS.md` | SQL path inventory; no table-count claim beyond the 4 |

---

## 3. Evidence for the nine-table claim

**No artifact explicitly lists nine table names.** A full search for "nine tables", "9 tables", "table inventory", and the standalone word "nine" found the following contexts only:

| Source | Phrase | Meaning |
|---|---|---|
| `supplied-csv-review.json:2` | "nine user CSVs" | nine CSV *files* reviewed, not tables |
| `SmartHatch_Cha_Reports_Import.json:82` | "Nine public objects owned by postgres: one helper function, four sequences and four tables" | nine *objects* = 4 tables + 4 sequences + 1 function |
| `supplemental-csv-review.json:1099` | "nine exported public object owners agree…" | same nine *objects* |
| `docs/K-05-reading-status-verification.md:30` | "nine tests" | Flutter reading-status tests |
| `Q06_Q07_Kath_Response_…:76` | "nine dispositions" | review dispositions |
| `manual-result-0.2.*` | "nine synthetic request/response shapes" | JSON-schema fixtures |

**Conclusion:** the "nine" is (a) nine CSV files, (b) nine catalog *objects* (4 tables + 4 sequences + 1 function), or (c) unrelated counts. No local record names nine tables or assigns nine names to the test project. The claim is therefore **unverified**, not contradicted by a name-by-name list.

---

## 4. Identity and provenance of the four-table catalog

The four-table catalog is **LIVE VERIFIED for both projects**, from two distinct observations:

| Project | Project ref | Evidence | Date | Tables |
|---|---|---|---|---|
| **Main** `egg incubator` | `suopuhgtwyqkpupzvdng` | `SmartHatch_Supabase_Actual_Schema_Inventory.md:6,68–179` (explicit `--project-ref suopuhgtwyqkpupzvdng`, §9 line 605) | 2026-10-27 | 4 |
| **Test** `smarthatch-test` | `zbwntspdecngnicllwlw` | `2026-10-30-test-catalog.sql` + `supplied-csv-review.json` + `supplemental-csv-review.json:1109` ("Four public base tables … matching the known application table names") | 2026-10-30 | 4 |

Both catalogs agree on the **same four table names** and **22 columns / 13 policies**. The test catalog additionally confirms: no `private`-schema relations (`supplemental-csv-review.json:1108`), **zero public functions besides one `rls_auto_enable` event-trigger helper** (`:1112,1114` "0/1 functions exposed"), and **no `supabase_migrations` schema** (`:1113`).

**Important:** the four-table catalog does **not** describe nine tables in the test project; it describes four, identical to the main project.

---

## 5. Policy/function discrepancy analysis (18 policies / 23 functions vs 13 policies / 0 functions)

| Claim | Value | Source | Date | Provenance |
|---|---|---|---|---|
| `smarthatch-test` has 18 policies and 23 function bodies | 18 policies / 23 functions | `09_test_target_proposal.md:43` | 2026-11 (package) | **Unverified prose**; no supporting catalog |
| `smarthatch-test` catalog | 13 policies / 0 public functions | `SmartHatch_Supabase_Actual_Schema_Inventory.md` (§3) for main; `supplied-csv-review.json` + `supplemental-csv-review.json` for test | 2026-10 | **LIVE VERIFIED** catalog |

The two figures differ in every dimension that could reconcile them:

- **Different projects?** No — both explicitly reference `smarthatch-test`/the test ref.
- **Different dates?** Possibly, but no evidence of an authorized schema change between October and November.
- **Different schemas?** The 09 text implies a "per-session schema" with `incubation_ownership`, `incubation_memberships`, and `incubator_sessions_single_active_per_owner`; the catalogs found **none** of those objects on the test project (only the 4 legacy tables + global single-active index).
- **Different object scopes / counting?** The catalogs count RLS policies (13) and public `pg_proc` functions (0 + 1 helper). The 09 text's "18 policies / 23 function bodies" does not state a counting method and is not reproducible from the catalogs.

**Conclusion:** this is an **unresolved contradiction**. The most likely explanations — that the 09 text describes a hypothetical/older per-session design rather than the test project's actual catalog, or that the test project changed — cannot be established from local evidence. It must **not** be resolved by assumption.

---

## 6. Evidence-based inventory table

Legend: **LIVE VERIFIED** = direct catalog observation; **DRAFT** = migration-package object not yet deployed.

| Object name | Object type | Project identity | Source/evidence | Observation date | Confidence/status |
|---|---|---|---|---|---|
| `active_settings` | table | Main (`egg incubator`) | `SmartHatch_Supabase_Actual_Schema_Inventory.md:88` | 2026-10-27 | LIVE VERIFIED |
| `incubator_presets` | table | Main | `:106` | 2026-10-27 | LIVE VERIFIED |
| `incubator_sessions` | table | Main | `:124` | 2026-10-27 | LIVE VERIFIED |
| `sensor_readings` | table | Main | `:159` | 2026-10-27 | LIVE VERIFIED |
| `active_settings` | table | Test (`smarthatch-test`) | `supplied-csv-review.json`; `supplemental-csv-review.json:1109` | 2026-10-30 | LIVE VERIFIED |
| `incubator_presets` | table | Test | same | 2026-10-30 | LIVE VERIFIED |
| `incubator_sessions` | table | Test | same | 2026-10-30 | LIVE VERIFIED |
| `sensor_readings` | table | Test | same | 2026-10-30 | LIVE VERIFIED |
| `incubators` | table | Migration design (not deployed) | `01_migration.sql:177` | n/a | DRAFT |
| `incubation_memberships` | table | Migration design | `01_migration.sql:267` | n/a | DRAFT |
| `incubation_access_audit` | table | Migration design | `01_migration.sql:294` | n/a | DRAFT |
| `incubation_notifications` | table | Migration design | `01_migration.sql:306` | n/a | DRAFT |
| `incubation_ownership` | table | Migration design | `01_migration.sql:322` | n/a | DRAFT |
| `incubation_results` | table | Migration design | `01_migration.sql:328` | n/a | DRAFT |
| `rls_auto_enable()` | **function** (not a table) | Test | `supplemental-csv-review.json:1112` | 2026-10-30 | LIVE VERIFIED |
| 4 identity sequences | **sequences** (not tables) | Main + Test | `supplied-csv-review.json`; CSV (15) | 2026-10-30 | LIVE VERIFIED |

**Confirmed test-project tables: 4.** Confirmed main-project tables: 4 (same names). Draft/not-deployed tables: 6 (migration package). **No table has "unknown project identity" from catalog evidence, and no local artifact supports nine test tables.**

---

## 7. Migration-package coverage assessment

The migration package is a **targeted schema/security migration of the four legacy tables**, not a promotion of a nine-table test database:

- **The 4 legacy tables are represented** — `01_migration.sql` transforms them (`incubator_sessions` gains `incubator_id`/`owner_user_id`; settings/presets/sensor get membership-gated RLS). Their source DDL is in `supabase/migrations/20260929070513_remote_schema.sql`.
- **The 6 new tables are created by the package** (`incubators`, `incubation_memberships`, `incubation_ownership`, `incubation_results`, `incubation_access_audit`, `incubation_notifications`) — post-migration total = **10 tables**, not 9.
- **No local evidence suggests the package is meant to migrate nine tables**, and the package's own guards/README never reference nine tables.

Coverage conclusion: the package **covers** the four confirmed legacy tables; it **cannot be assessed against a nine-table inventory** because no such inventory exists locally.

---

## 8. Unresolved questions and required evidence

1. **Do nine tables exist anywhere, and where?** No local evidence. Resolving this requires a **separately authorized, read-only catalog query** against the exact project (`public`+`private` table names), recorded with the project ref and timestamp.
2. **18 policies / 23 functions** — the `09_test_target_proposal.md` figure must be re-verified against the actual test catalog (expected 13 policies / 0 public functions) or corrected. Same read-only catalog would settle it.
3. **`supabase_migrations` presence** — the test project lacks it (`supplemental-csv-review.json:1113`); whether the main project has it remains unverified and affects Guard A / migration-history handling.
4. **Whether the test project changed between 2026-10 and 2026-11** — no evidence of an authorized change; a fresh read-only catalog would confirm current state.

**Minimum evidence needed (future, separately authorized):** a single read-only `BEGIN TRANSACTION READ ONLY; … ROLLBACK` catalog query returning `public` (and `private`) table names, policy count, and `pg_proc` function count, with the explicit project ref and observation timestamp — exactly the shape of `2026-10-30-test-catalog.sql`, run only under new authorization.

---

## 9. Exact operations performed and confirmation

**Performed (read-only, local only):** read repository files and reports; searched file contents; verified the Round-12 ZIP SHA-256 (`630EFAF52F62FE95C6D1C6E1B3F135A4C62CBA5AAFFDE782F97830BD0D29C350` matches); ran the offline package validator (262/262) and repository offline tests (110/110) during the associated Round-16 audit; wrote this report.

**All prohibited operations avoided — confirmed NO to each:**

- SQL execution: **NO**
- Database connection or inspection: **NO**
- Hosted Supabase access / API / dashboard / linking: **NO**
- Docker / Supabase CLI / PostgreSQL startup: **NO**
- Backup / restore / migration / fixture operations: **NO**
- Credential / secret / token / `.env` inspection: **NO**
- `.temp` link-metadata contents read: **NO** (existence noted only)
- File modification (other than this report): **NO**
- Migration SQL / configuration / source / test / tooling changes: **NO**
- Git operations: **NO**
- ZIP creation or modification: **NO**

No claim is made that nine tables exist; the user's "nine tables" understanding is recorded as an **unverified claim pending a separately authorized read-only catalog inspection**.
