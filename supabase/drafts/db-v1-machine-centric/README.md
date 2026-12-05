# SmartHatch DB v1 — machine-centric shared-access migration (DRAFT package)

**Status: PREPARATION AND REVIEW ONLY. NOT APPROVED FOR EXECUTION.**
Nothing in this folder has been run against any database. `supabase/drafts/` is deliberately outside `supabase/migrations/`, so no CLI push/reset can pick these files up.

| File | Purpose |
|---|---|
| [00_pre_migration_verification.sql](00_pre_migration_verification.sql) | Read-only baseline + fail-closed guards (run first, save output) |
| [01_migration.sql](01_migration.sql) | The migration — single transaction, guarded, placeholders marked |
| [02_rollback.sql](02_rollback.sql) | Three-mode rollback (automatic / targeted data-preserving / full restore) |
| [03_post_migration_verification.sql](03_post_migration_verification.sql) | Read-only assertions + baseline re-emission (run immediately after) |
| [04_rls_security_test_plan.md](04_rls_security_test_plan.md) | Role × table and RPC-abuse test matrix (approved scratch target first) |
| [05_owner_provisioning.md](05_owner_provisioning.md) | Two-owner provisioning, validation, recovery/replacement runbook |
| [06_flutter_cutover_checklist.md](06_flutter_cutover_checklist.md) | App changes + release sequence (app ships before DB migrates) |
| [07_security_definer_audit.md](07_security_definer_audit.md) | All 27 functions audited; 10 findings fixed; escalation paths verified |
| [08_backup_and_recovery.md](08_backup_and_recovery.md) | Backup, SHA-256, restore-rehearsal, recovery decision tree |
| [09_test_target_proposal.md](09_test_target_proposal.md) | Test-project strategy: scratch target vs. test-only variant, affected data, required baselines — **no execution, `smarthatch-test` untouched** |

## Architecture implemented in the draft

One `incubators` row (`id = 1`, single-machine CHECK) → `incubator_sessions.incubator_id` (NOT NULL, FK, immutable via trigger) → **incubator-level membership** (`owner`/`monitor` only; `operator` excluded from v1) → membership-gated RLS → `owner_user_id` = creator provenance only (never a gate; session id 4 stays NULL) → verified e-mail identity (anonymous gets zero access) → writes to membership/results/notifications/audit only through guarded SECURITY DEFINER RPCs → **global `incubator_sessions_single_active` untouched; per-owner index never created.**

## Execution order & dependencies

```
[cross-cutting preconditions — out-of-band, non-transactional]
  C1. Flutter release with verified-account flow                 (06 checklist, step 2)
  C2. PRODUCTION owner accounts (05): two verified e-mail accounts for the eventual
       PRODUCTION provisioning — their UUIDs belong to the production project's auth
       records, are NEVER copied into scratch and are NEVER used as scratch placeholders;
       creation/verification occurs in the production phase (no evidence it has happened)
  C3. SCRATCH synthetic owner accounts are created separately in Phase 2 (P2.7); only
       their locally generated UUIDs fill the scratch placeholders (P2.8)
  C4. Decisions D-* answered (D-NAME before P2.8; D-PRESETS before P2.10; D-OWNERS
       before the production provisioning phase)
        │
[PHASE 1 — PRODUCTION BACKUP CREATION — separate authorization required; NO local restore, NO migration execution]
  [PRODUCTION BACKUP CREATION] steps per 08:
  P1.1 Obtain connection information via the documented out-of-band procedure (08 §2.0) —
       the password is supplied for the run only and never written to any file
  P1.2 Create the documented backup components: roles (`--role-only`), schema,
       public-only data (`--schema public`), supabase_migrations history (08 §2, §2.1)
  P1.3 Capture the production `pg_roles` + `pg_auth_members` snapshot (08 §2, §5b)
  P1.4 Perform the mandatory backup artifact PII inspection (08 §2.2)
  P1.5 Verify per-file SHA-256 hashes and the backup inventory/completeness greps (08 §2)
  P1.6 Preserve `roles.sql` as evidence under provisional P4 Option 2 — DO NOT restore it
  → Phase 1 does NOT include local database restoration or migration execution.

[SCRATCH RESTORATION + SYNTHETIC FIXTURE CREATION] PHASE 2 — LOCAL SCRATCH RESTORATION & FIXTURE PREPARATION (PROPOSED SCRATCH PATH — PENDING SEPARATE AUTHORIZATION; local only, per 09 Option A1 — an earlier draft labeled this "APPROVED SCRATCH PATH"; that label was inaccurate and is superseded: the recommended procedure is NOT an authorized procedure, and nothing here has been approved or performed)
  P2.1 Complete the local environment prerequisites: CLI ≥ v3.0.0, Docker running,
       psql 17, RAM/disk (08 §4 item 1)
  P2.2 [SEPARATE AUTHORIZATION] Create a dedicated scratch working directory OUTSIDE
       the repository (isolated config.toml copy, EMPTY/ABSENT migrations/) so the
       repository's legacy migrations are never applied (08 §4 item 1a, §4a); then
       `supabase start` FROM that scratch directory — ONLY after separate
       authorization (08 §4 item 1b). DOCUMENTED ONLY — not implemented or tested [5].
  P2.3 Verify the local `public` schema is EMPTY (08 §4 item 1c) — STOP if not
       empty (a non-empty `public` means the scratch CLI read repository migrations)
  P2.4 Compare production roles and memberships against local roles (08 §5b) —
       any unexplained difference → STOP and review Option 1
  P2.5 Follow P4 Option 2: **P4: roles.sql NOT restored** — evidence only (08 §5b)
  P2.6 Restore the documented components in order: `schema.sql` → replica-mode `data.sql`
       → `history_schema.sql` + `history_data.sql` (08 §4 item 2)
  P2.7 [SEPARATE AUTHORIZATION] Create the two local synthetic owner accounts + ≥63
       filler accounts (≥65 total) per 08 §3/§3.1 — fixture creation is never implied
       by P2.1–P2.6
  P2.8 Read back the two LOCAL synthetic owner UUIDs (signup response or read-only
       local query — never production owner UUIDs, see C2/C3); then
       [SEPARATE AUTHORIZATION] fill the three placeholders (08 §3.1, 09, §Placeholder
       inventory)
  P2.9 Validate placeholder completion + pre-flight inputs: both UUIDs present,
       distinct, matching the expected local synthetic owners, no unresolved `{{`
       remains; fixtures ≥65; default-ACL equality; D-PRESETS decided; emptiness and
       roles checks done (08 §4c)
  P2.10 STOP — AUTHORIZATION CHECKPOINT: starting Docker/Supabase, restoring schema/
        data/history, creating fixtures, and editing placeholders do NOT authorize any
        SQL execution. Request explicit, separate authorization to run:
        `supabase db query -f 00_pre_migration_verification.sql`
        (after the mandatory `Target:` confirmation — §Safety guards item 2)
  P2.11 Review the `00` output against every STOP condition (08 §4c) and record it;
        do not claim a successful preflight without execution evidence. A passing `00`
        does NOT authorize `01` — Phase 3 requires its own explicit authorization.
  → Scratch commands: NO --local, NO --remote, NO --project-ref, NO --db-url, and they
    never name a hosted target. P1–P5 apply throughout.

[LOCAL MIGRATION-FILE EXECUTION] PHASE 3 — SEPARATE AUTHORIZATION REQUIRED,
 even after Phases 1 and 2 are complete]
  P3.1 supabase db query -f 01_migration.sql                  (default target = LOCAL; ONE transaction; aborts = auto-rollback)
  P3.2 supabase db query -f 03_post_migration_verification.sql (default target = LOCAL; read-only; all POST-* assertions pass)
  P3.3 04 test-plan write probes run against this same local scratch first
  → A passing preflight (`00`) and the completion of Phase 1 or Phase 2 do NOT
    authorize Phase 3 — executing `01` requires its own explicit authorization.

[FUTURE PRODUCTION PATH — NOT approved, NOT authorized, NOT executed; requires
 separate written authorization plus every gate in §Readiness]
  (PRODUCTION MIGRATION remains NOT approved or authorized.)
  a. supabase projects list → confirm "egg incubator / suopuhgtwyqkpupzvdng / ACTIVE_HEALTHY"
  b. supabase db query --linked --project-ref suopuhgtwyqkpupzvdng -f 00_pre_migration_verification.sql
  c. supabase db query --linked --project-ref suopuhgtwyqkpupzvdng -f 01_migration.sql
  d. supabase db query --linked --project-ref suopuhgtwyqkpupzvdng -f 03_post_migration_verification.sql
     (explicit production ref on every production command; guards unchanged in both paths)
```

## Transactional analysis

- **Everything in `01_migration.sql` is transactional** (DDL + DML + triggers + event triggers + grants). No `CREATE INDEX CONCURRENTLY`, no `VACUUM`, no non-transactional `ALTER`. Failure before `COMMIT` ⇒ automatic full rollback (Mode A) with zero residue.
- **Policy transition is atomic:** the four/six/two/one legacy permissive drops and the fourteen scoped creates all occur before `COMMIT` — there is no observable state where the tables are open-without-new-rules or closed-without-rules.
- **Cannot be done transactionally (out-of-band prerequisites):** backup + restore rehearsal (external tooling), account creation and e-mail confirmation (auth platform), Flutter release (app store), and the security test plan's cross-client probes (separate sessions, separately approved).

## Safety guards against the wrong project

1. CLI targeting: **scratch runs** use `supabase db query -f …` — the command's **default target is the local database** (official CLI reference: *"Runs against the local database by default"*) — and **never a project ref, `--remote`, or `--db-url`**. The `--local` flag is **deprecated in CLI v3 and removed in v4**, so it is not used. A **future production run** (separate written authorization only) uses an explicit `--project-ref suopuhgtwyqkpupzvdng` on every command plus a fresh `supabase projects list` confirmation. The Step-0 guard conditions are identical in both paths.
2. **CLI requirement & target confirmation:** the documented default-local scratch commands require **Supabase CLI v3.0.0 or later** — "runs against the local database by default" is documented for the current (v3/v4-era) CLI **[C, official CLI reference `db query`]**, while CLI **v2 default-target behavior is mixed and NOT proven for the installed `v2.118.0`** **[1 installed / 5 unproven]** → v2.118.0 does **not** satisfy this requirement; upgrading the CLI is a scratch precondition (not performed in this documentation stage). On v3, `--linked`/`--project-ref` remain valid for the labeled future-production path but are deprecated (v4 replaces them with `--remote=<ref>`). **Target identification — required BEFORE running any SQL file:** (a) `supabase status` must show the local stack running; (b) execute the default-form `supabase db query` and require an unambiguous **`Target:` line on stderr naming the LOCAL database** **[C]** — capture it; (c) **if `Target:` is absent, ambiguous, or names anything non-local → STOP — `00`–`03` must not be executed; execution is not authorized.** The Step-0 guards are **baseline-compatibility checks only** (correct schema/row/index shape); they do **not** identify the connection target — `current_database()` returns only a database *name*, never a host — and a passing guard set **never** authorizes execution by itself. The local database never prompts for confirmation; a prompt means a hosted target → STOP.
3. Step-0 fail-closed guards (also pre-run standalone in `00_…`): `supabase_migrations` schema must exist (**absent on `smarthatch-test`**), migration objects must not exist, session-id-4 baseline must match, `auth.users ≥ 65` (test has 4), global index present, per-owner index absent, legacy policies present. **A failed baseline guard aborts its corresponding SQL script** — `00` preflight / `01` migration / `02` rollback / `03` verification, respectively — with zero changes applied. The guards do **not** identify which database was contacted: they establish baseline compatibility only, and the independent `Target:`-line confirmation in item 2 remains **mandatory** before any script runs.
4. Rollback and both verification files repeat equivalent guards.
5. **Consolidated STOP conditions** for every unverified prerequisite — CLI < v3 / Docker / `psql`, missing or ambiguous `Target:` line, non-empty local `public` before restore, PII-gate failure, roles-snapshot diff differences, default-ACL mismatch, fixture/placeholders invalid, D-PRESETS undecided, `00` not passing unmodified, incomplete backup integrity: catalogued in **`08` §4c** — execution halts at the first unmet condition; no guard pass waives it.

## Rollback safety (summary of `02_rollback.sql` header)

- **Mode A — pre-COMMIT:** automatic, complete, zero-residue (any failure in `01_…`).
- **Mode B — post-COMMIT, data-preserving (default):** restores the 13 legacy policies verbatim, removes created policies/triggers/functions/event trigger/singleton index, restores sensor grants. **Never drops a table/column or deletes a row** — post-cutover memberships, sessions, notifications, audit rows and provenance values all survive; kept objects become inert (RLS enabled, zero policies ⇒ client deny-all). *Limitation:* schema is no longer byte-identical to pre-migration (extra inert objects). A failed Mode B rolls back and leaves the migrated state intact for a retry.
- **Mode C — full backup restore:** full fidelity, **destroys all post-cutover activity**; separate explicit authorization, never automatic.
- If byte-identical schema *and* post-cutover data are both required → impossible; use forward-fix (adjust policies/functions in place) instead — see `02_…` header.

## Backup (summary of `08_…`)

**Component-based** backup per the official Supabase CLI recipe — a bare `supabase db dump --linked` is **not** a full backup (official CLI reference: default dump = schema-only of non-managed schemas, **no data, no roles, excludes `auth`/`storage`**). Components: roles (`--role-only`), schema, **public-only data (`--use-copy --data-only --schema public`)**, `supabase_migrations` history (schema+data) — see `08` for exact commands, the **mandatory artifact-level PII inspection gate** (§2.2), the **roles Option 2 skip-and-verify with production roles/memberships snapshot** (§5b), verified-vs-assumed flags, restore-into-local limitations, and the **synthetic auth fixture** strategy (real production `auth` rows are never copied). Files stored **outside the repository**, SHA-256 per file, completeness greps, and a restore rehearsal proven in the scratch environment before the migration window opens. No credentials/dumps in Git ever.

## Placeholder inventory (execution blocked until filled)

| Placeholder | File · Step |
|---|---|
| `{{ REQUIRED INPUT: incubator display name … }}` | `01_migration.sql` · Step 2 |
| `{{ REQUIRED INPUT: verified email account UUID 1 }}` | `01_migration.sql` · Step 12 |
| `{{ REQUIRED INPUT: verified email account UUID 2 }}` | `01_migration.sql` · Step 12 |

The two owner UUIDs are obtained by **local signup read-back** (signup response `user.id` **[A: verify at run]**, or a read-only `SELECT id FROM auth.users …` on the scratch instance) — procedure in `08` §3.1 and `09` §2; the fill itself is a file edit requiring authorization, and Step 12 re-validates everything in-transaction. **Scratch placeholders are filled ONLY with locally generated synthetic owner UUIDs — production owner UUIDs (see C2 / `05_owner_provisioning.md`) are never exported, copied, or substituted.**

## Decision log (approved vs. still open)

**Approved & encoded:** single incubator record · `incubator_id` ownership · incubator-level membership · verified e-mail required · anonymous ⇒ zero access · provenance-only `owner_user_id` · session 4 preserved with NULL creator and no invented provenance · global one-active index preserved · per-owner index excluded · no test data transferred (none exists in production to transfer) · roles `owner`+`monitor` only · two initial owners, server-side provisioning, last-owner protection trigger · monitors read-only incl. `shared_submit_result` · settings member-read/owner-write + singleton · sensor member-read/service-write · notification recipient-scoped · constraints (hatch bounds, status vocabulary, end≥start, membership uniqueness with pending-INVITE handling) · `shared_submit_result` quantity bound.

**Still requiring your input (label [3]):**

| ID | Decision |
|---|---|
| D-NAME | Incubator display name |
| D-OWNERS | The two verified owner account UUIDs |
| D-PRESETS | Presets: member-only (implemented, recommended — no pre-auth caller exists) vs. keep public-read. **If the public fallback is chosen, THREE edits are required:** (a) `01_migration.sql` — comment out the member policy and the `DROP "Anyone can read presets"` (both marked `[DECISION D-PRESETS]`), plus re-add `GRANT SELECT ON TABLE public.incubator_presets TO anon;` (marked in Step 11b); (b) `03_post_migration_verification.sql` — POST-2c must expect 1 (not 0) legacy policies and POST-2e must exclude `incubator_presets` from the anon-policy check; (c) `04` T15 expectation flips to public-read |
| D-PROBE | Production verification stays read-only; write probes run only on the approved scratch target (09) — confirm |
| D-BACKUP | Backup method: Docker dump (recommended) / winget pg client / dashboard-only |
| D-ROLLOUT | Legacy anonymous build containment window before cutover (forced update?) |
| D-CUSTODY | Who holds project-admin + owner-account credentials for break-glass |
| D-EGG | Optional `egg_quantity BETWEEN 6 AND 12` CHECK (not included — needs "permanent hardware constant" confirmation) |
| D-NOTIF | Accept: revoked members keep read access to their own past notifications (recipient-scoped, as approved) — confirm |
| D-PROBE2 | Whether `04_rls_security_test_plan.md` fixtures may run on the **approved scratch/test target** selected in `09_test_target_proposal.md` — `smarthatch-test` remains excluded from any reset, modification, or application |

## Provisional documentation decisions (2026-11-26 — documentation only; authorize NOTHING)

| # | Decision | Where documented |
|---|---|---|
| P1 | Public data backup uses **`--schema public`** data-only dump | `08` §2, §2.1 |
| P2 | **Mandatory artifact-level PII inspection gate** on every backup component (reject auth-schema data; triage legitimate application e-mail fields — never blanket-reject) | `08` §2.2 |
| P3 | **Synthetic local users**; production `auth` records are **never** copied | `08` §3, §3.1; `09` §2 |
| P4 | **Roles: Option 2 — skip `roles.sql` restore, verify via production `pg_roles`/`pg_auth_members` snapshot** with documented STOP/reconsider conditions | `08` §5, §5b |
| P5 | Mandatory independent **`Target:`** confirmation retained (plus the consolidated STOP list) | `README` §Safety guards item 2; `08` §4c |

These record direction for the documentation set only. **They do not authorize backup creation, environment changes, or any database operation.**

## Readiness statement

**This package is NOT ready for production execution.** Required gates: all D-* decisions above · test target approved per `09_test_target_proposal.md` · backup + restore rehearsal complete · Flutter release (06 checklist B1–B10) shipped · hosted e-mail confirmation verified on the scratch target first **[5]** · security test plan (04, incl. concurrency/failure/constraint/identity probes) run on the scratch target · your explicit execution approval. No SQL from this folder has been executed; no hosted database was contacted while preparing it; no Git operations were performed.

**Revision status:** the security-review corrections (legacy TRUNCATE/DELETE ceilings, submit locking + status recheck + approved-result unique backstop, monitor-only revoke target, serialized last-owner protection, explicit anonymous-accept rejection, aborting `rls_auto_enable`, caller-derived provenance, membership-scoped claim probe, **and Mode-B rollback restoration of every revoked legacy grant**) are implemented in `01_migration.sql`/`02_rollback.sql`, asserted in `03_post_migration_verification.sql` (POST-6b/6c/6d + Step 13) and in the rollback's own B3 block, and covered by new probes in `04` (§4–§6). Static validation passes; **no database test has run** — validation remains static until the approved scratch-target run.
