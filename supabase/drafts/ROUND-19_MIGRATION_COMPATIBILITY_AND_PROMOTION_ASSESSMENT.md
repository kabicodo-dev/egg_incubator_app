# ROUND-19 — Migration Compatibility and Promotion Assessment
## Machine-centric package vs. verified nine-table per-session test architecture

Date: 2026-11-26 · Round: 19 · Type: read-only local assessment (no file changes, no DB operations)

---

## 1. Executive verdict

**CURRENT PACKAGE REQUIRES REDESIGN OR TRANSFORMATION.**

The machine-centric migration package is **incompatible with the verified nine-table per-session test architecture**. The decisive, evidence-based reasons are:

1. **Membership model differs fundamentally.** The package's central table `incubation_memberships` is keyed to **`incubator_id`** (`01_migration.sql:269`, `incubator_id smallint NOT NULL REFERENCES public.incubators(id)`), whereas the test database's membership is **per-session** (`session_id`-keyed, per `09_test_target_proposal.md:43` and the per-session `p_session_id` function signatures observed in Round 18). This is a deliberate architecture change, documented as finding **F-2** in `07_security_definer_audit.md:44` ("per-session/per-creator → incubator-level membership; all guards keyed to `incubator_id`").
2. **The package cannot even be applied to the test database.** Guard B (`00_pre_migration_verification.sql:41–44`) aborts if `public.incubators`, `public.incubation_memberships`, or `public.incubation_results` already exist — and the test database **already contains** `incubation_memberships` and `incubation_results` (Round-18 confirmed nine tables).
3. **The package introduces a new `incubators` table** (`01_migration.sql:177`) that does not exist in the test database.

The package is therefore a **targeted redesign** of the four legacy tables into a machine-centric (incubator-level) shape — **not** a promotion of the nine-table test architecture. Promoting the test architecture to main would require a **different migration** (session-preserving) or an explicit decision to **transform** the test's per-session data into the machine-centric model.

---

## 2. Round-18 evidence summary

Round 18 (authorized read-only catalog, rolled back) verified the test database (`smarthatch-test`, `zbwntspdecngnicllwlw`) at `2026-11-26T07:59:07.779Z`:

- **9 tables** (all `public`, ordinary, RLS-enabled): `active_settings`, `incubator_presets`, `incubator_sessions`, `sensor_readings` + `incubation_access_audit`, `incubation_memberships`, `incubation_notifications`, `incubation_ownership`, `incubation_results`.
- **18 policies**, **23 functions** (all `p_session_id`-scoped where applicable).
- **No `incubators` table**; **no `supabase_migrations`** schema.

This matches `09_test_target_proposal.md`'s "per-session schema" description and **supersedes** the stale October catalog (4 tables / 13 policies / 0 functions).

---

## 3. Exact package files inspected

- `00_pre_migration_verification.sql` — guards (esp. Guard B, lines 41–44).
- `01_migration.sql` — `incubators` (177), `incubator_sessions` ALTERs (208–247), the six `CREATE TABLE` definitions (267–341), indexes (354–374), and the Step-6 header documenting `[DEVIATION]` from the test schema (261–262).
- `02_rollback.sql`, `03_post_migration_verification.sql` — referenced for transform/rollback scope.
- `07_security_definer_audit.md` — findings F-2, F-8, F-10 documenting the per-session → incubator-level change.
- `09_test_target_proposal.md` — per-session schema description and Option B.
- `README.md` — architecture summary (line 21) and decision log.
- `ROUND-18_TEST_DATABASE_LIVE_CATALOG_REPORT.md` — the verified test inventory.

---

## 4. Detailed compatibility matrix

Legend: package column structure is **verified** from `01_migration.sql`; test column structure is **inferred** from `09` + Round-18 function signatures (full test columns were not captured in Round 18).

| Test table | Existing purpose/structure | Package treatment | Compatible? | Data-preservation risk |
|---|---|---|---|---|
| `active_settings` | Global settings (unscoped, 1 row) | ALTER: adds `active_settings_singleton` unique index (`01:254`) + RLS re-gate | Compatible with transformation | Low (single row) |
| `incubator_presets` | Species lookup | RLS/policy re-gate | Compatible with transformation | Low |
| `incubator_sessions` | Batches/History | ALTER: adds `owner_user_id` (provenance) + `incubator_id` (FK, backfilled to 1) + 3 CHECK constraints (`01:208–247`) | Compatible with transformation | Medium (requires `incubators` row; backfill `incubator_id=1`) |
| `sensor_readings` | Telemetry | RLS/policy re-gate | Compatible with transformation | Low |
| `incubation_memberships` | **Per-session** membership (`session_id`) | **CREATE** keyed to **`incubator_id`** (`01:267–292`) | **Incompatible** (different key + semantics) | **High** — per-session memberships do not map to incubator-level |
| `incubation_ownership` | Session → creator provenance | **CREATE** keyed to `session_id` (`01:322–326`, provenance-only, no client policy) | Compatible with transformation (both session-keyed) | Medium (column parity unverified) |
| `incubation_results` | Session hatch results | **CREATE** keyed to `session_id` (`01:328–341`) | Compatible with transformation (likely) | Medium (column parity unverified) |
| `incubation_access_audit` | Access audit | **CREATE** keyed to `session_id` (`01:294–304`) | Compatible with transformation (likely) | Medium (column parity unverified) |
| `incubation_notifications` | Recipient notifications | **CREATE** keyed to `recipient_user_id`+`session_id` (`01:306–317`) | Compatible with transformation (likely) | Medium (column parity unverified) |

**Key point:** only `incubation_memberships` is fundamentally **incompatible** (incubator-level vs session-level key). The other four `incubation_*` tables are session-keyed in *both* designs and may be structurally compatible, but their exact column parity with the test database was **not captured** in Round 18 (only names were verified), so this is **"cannot fully determine"** for column-level detail.

---

## 5. Ownership and membership architecture comparison

| Dimension | Test DB (verified) | Package (machine-centric) |
|---|---|---|
| Physical identity | none (no `incubators` table) | `incubators` (single row, `CHECK id=1`) |
| Session association | `incubator_sessions` (per-session) | `incubator_sessions.incubator_id` FK → `incubators` |
| **Membership** | **per-session** (`incubation_memberships.session_id`) | **incubator-level** (`incubation_memberships.incubator_id`) |
| Ownership | `incubation_ownership` keyed to sessions | `incubation_ownership.session_id` (provenance-only, no client policy) + `incubator_sessions.owner_user_id` (provenance-only) |
| Access gate | per-session membership RLS | incubator-level membership RLS; `owner_user_id` never a gate |
| Functions | 23 × `p_session_id`-scoped | 23 functions keyed to `incubator_id` membership (F-2) |

The package's own `07_security_definer_audit.md` documents this as an intentional change (F-2, F-8, F-10), so the incompatibility is **by design**, not accidental.

---

## 6. Data preservation and migration risks

- **Legacy 4 tables:** package preserves all existing rows (only adds columns/constraints; `incubator_sessions.incubator_id` is backfilled to `1`, and `owner_user_id` stays NULL for historical rows per decision 7).
- **Per-session `incubation_*` data (test DB):** the package does **not** migrate it. If the machine-centric design is adopted, the test's per-session `incubation_memberships` (and any session-keyed audit/ownership/results) would need a **manual mapping/transformation** to the incubator-level model — a non-trivial, high-risk data migration that the package does not provide.
- **Guard B** makes the package **unsafe/inapplicable** against the test database directly (it would abort, correctly).

---

## 7. Options A, B, C assessment (no selection made)

**Option A — Preserve per-session architecture.** Promote the nine-table test architecture to main as-is. The current package does **not** do this (it is machine-centric). Requires a new, session-keyed migration plan plus a main-DB baseline comparison. Least redesign of test functionality, but abandons the machine-centric model the package already encodes.

**Option B — Adopt machine-centric architecture.** Use the package's incubator-level design. This **replaces** the test's per-session `incubation_memberships` semantics; the five `incubation_*` tables would be re-created in the package's shape, and the existing test per-session data would need **transformation or discard**. High data-preservation risk; the package itself provides no test-data transform.

**Option C — Hybrid.** Retain session-level records while introducing incubator-level access. The package is **already partially hybrid** (session-level results/audit/notifications/ownership + incubator-level membership), but it does **not** retain the test's session-level *membership* — so a true hybrid would require a **redesigned migration**, not the current package.

Each option requires a distinct, separately reviewed plan; the package supports **Option B** (with a missing data-transform step), not A or C.

---

## 8. Does the package accomplish test-to-main promotion?

**No.** The four distinct activities must not be conflated:

- **Targeted migration of 4 legacy tables** — YES, the package does this (against a 4-table baseline).
- **Promotion of the 9-table test architecture** — NO, the package targets a different (incubator-level) model.
- **Redesign of the database architecture** — YES, the package IS a redesign (per-session → machine-centric).
- **Complete test-to-main promotion** — NO. The package does not carry the test database's per-session `incubation_*` schema forward, and it is not designed to run against the nine-table test state.

The package's guard B + Step-6 `[DEVIATION]` notes make clear it was authored for the **production four-table baseline**, not the test database.

---

## 9. Recommended next step and deadline-aware priorities

1. **Pause the current package as a "test-to-main promotion"** — it is not that; clarify it as a "machine-centric redesign of the production baseline" (separate decision).
2. **Decide the architecture** (per-session vs machine-centric vs hybrid) before any further migration work. This is a product/ownership decision, not an implementation detail.
3. **Obtain the missing evidence** before technical validation: the **exact column structure** of the five `incubation_*` test tables (a separately authorized read-only column-level catalog), and a **current read-only catalog of the main database** (`suopuhgtwyqkpupzvdng`) — the October main catalog is stale and must not be assumed current.
4. **Any future live inspection of the main database requires separate explicit authorization** (this round authorizes none).

Given the November 30 deadline, the architecture decision (item 2) is the critical path; the column-level and main-DB catalogs are read-only prerequisites for whichever migration path is chosen.

---

## 10. Files modified and operation confirmation

- **Files modified:** only this report (`ROUND-19_MIGRATION_COMPATIBILITY_AND_PROMOTION_ASSESSMENT.md`).
- **Prohibited operations — all avoided:**
  - Hosted Supabase access: **NO** (Round 18's authorized read-only inspection was not repeated).
  - Database connection / SQL execution: **NO**
  - Docker / Supabase CLI / PostgreSQL startup: **NO**
  - Migration / backup / restore / fixtures: **NO**
  - Credential / secret / `.env` / `.temp` content inspection: **NO**
  - SQL / config / source / test / tooling changes: **NO**
  - Git operations: **NO**
  - ZIP creation/modification: **NO**

**STOP** — awaiting review. No architecture decision is made on the user's behalf, and no technical validation or database operation is authorized by this round.
