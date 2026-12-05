# Test-target strategy proposal — SmartHatch DB v1 (draft, NO execution)

**Scope of this document:** proposal only. Nothing here is executed, and nothing in this package's production guards was weakened to make testing convenient. **`smarthatch-test` is not reset, modified, or applied-to under any option below without a separate, explicit approval.** Labels: **[1]** existing verified behavior · **[2]** proposed · **[3]** team decision · **[4]** implementation · **[5]** unverified assumption.

## 1. Why a test target needs special handling at all

`01_migration.sql` is deliberately **production-baseline-guarded** (Step 0, lines ~60–115):

| Guard | Asserts | Consequence elsewhere |
|---|---|---|
| A | `supabase_migrations` schema exists | fails on `smarthatch-test` **[1: live schema counts show it absent there]** and probably on a fresh local stack **[5]** |
| B | `incubators`/`incubation_memberships`/`incubation_results` absent | fails on `smarthatch-test` (it *has* the per-session `incubation_*` objects) **[1]** |
| C/C2 | session id=4 exact row; presets=3, settings=1 | fails on any empty/scratch database |
| C3 | `auth.users ≥ 65` | fails anywhere except production |
| D/D2/E | global index present, per-owner absent, 4 legacy session policies present | varies per target |

The guards **fail closed on every non-production database by design**. The question is therefore not "how do we bypass them" but "what target makes them pass honestly?"

## 2. Options

### Option A — CLEAN SCRATCH DATABASE RESTORED FROM THE PRODUCTION BACKUP (recommended)

Stand up a scratch environment and **restore the pre-migration production backup (08) into it**, then run the **unmodified** package:

- **A1 — local stack (recommended first step):** a dedicated scratch working directory **outside** the repository (isolated `config.toml` copy, **empty/absent `migrations/`** so the repository's legacy migrations are never applied — Round-14), then `supabase start` from that directory, then a **component restore per `08_backup_and_recovery.md` §4 under provisional P4 Option 2: `schema.sql` → replica-mode `data.sql` → `supabase_migrations` history schema+data — `roles.sql` is retained as backup evidence and is NOT restored (roles are verified via the §5b snapshot comparison; any unexplained mismatch → STOP and review Option 1) — then **synthetic local authentication fixtures** — real production `auth` records are deliberately NOT copied; see `08` §3/§3.1 for the privacy/cryptographic/managed-schema reasons). This doubles as the mandatory **restore rehearsal** in `08` — one activity satisfies both requirements. The bare `supabase db dump --linked` command is **not** used as a "full backup" anywhere (official CLI reference: default dump = no data, no roles, excludes `auth`/`storage`).
- **A2 — scratch hosted project:** a separate Supabase project also loaded from the backup. Extra cost/slot; needs **[3]** approval; only useful if a hosted-HTTP surface is required for PostgREST-level probes.

**Distinctions (do not confuse):** an **empty local scratch** (dedicated directory, isolated config, empty/absent `migrations/`) is the initialization target; the **production backup** (`schema.sql`/`data.sql`/`history_*`, `08` §2) is what populates it; the **repository migration files** (`supabase/migrations/`) are deliberately **not** applied to scratch; and **production migration history** is captured from the backup (`history_schema.sql` + `history_data.sql`), never assumed from repository filenames (Round-14). A local scratch is never `smarthatch-test` and never the production project.

**Why this satisfies every constraint:**

- The restored replica **is** a production baseline ⇒ Guard A (schema present in the dump), B (objects absent), C/C2 (session 4 + row counts), C3 (authentication-user prerequisites satisfied by synthetic local fixtures), D/D2/E (indexes/policies restored) all pass **with the production guards unchanged** — no guard editing, no weakened profile, no duplicate migration file that could drift.
- `00_pre_migration_verification.sql` passing against the scratch target *is* the objective proof that the replica is faithful (all guards + fingerprints + grants baseline).
- **Data affected:** only the replica's copy of production data; discard after the run. `smarthatch-test` untouched; production untouched.
- Placeholders still required (incubator name; two owner UUIDs): in A1 the scratch auth users are created there and their UUIDs used **[5]** verify local e-mail confirmation behavior (`config.toml` has `enable_confirmations = false` — if `email_confirmed_at` is not set on signup, set it explicitly *in the scratch instance only*, or provisioning will (correctly) abort). **UUID read-back → placeholders:** capture each owner's server-generated id from the local signup response **[A: verify response shape at run]** or a **read-only** `SELECT id FROM auth.users WHERE …` on the scratch instance, then fill the two placeholders in `01_migration.sql` (file edit → **[4] authorization**); Step 12 re-validates existence, confirmation, non-anonymity and distinctness in-transaction (`01:1348–1356`). Procedure detail: `08` §3.1. **Only these locally generated synthetic owner UUIDs may fill the scratch placeholders — production owner UUIDs (05) are never copied, exported, or substituted.**

**Execution sequence (each stage separately authorized):** component backup with the **public-only data dump** (`--schema public`, 08 §2.1), the **mandatory PII inspection gate** (08 §2.2), the **production roles/memberships snapshot** (08 §5b, Option 2 skip-and-verify), plus per-file SHA-256 (08 §2) → **[separate authorization]** stand up an **empty local scratch** (dedicated directory, isolated `config.toml`, empty/absent `migrations/` — repository legacy migrations never applied) → component restore (08 §4 under **P4 Option 2: schema/data/history — `roles.sql` retained as evidence, NOT restored —** with default-ACL verification instead of the blanket `ALTER DEFAULT PRIVILEGES` snippet) → **[separate authorization]** create synthetic local authentication fixtures (08 §3/§3.1) → read back the two LOCAL owner UUIDs (**never production UUIDs**) → **[separate authorization]** fill the three placeholders → validate placeholder completion (both present, distinct, matching the local synthetic owners, no `{{` remains) → mandatory `Target:` confirmation → **[STOP — explicit, separate authorization]** `supabase db query -f 00_pre_migration_verification.sql` (**default target = LOCAL**; must pass **unmodified**) → review output against every 08 §4c STOP condition → **[another explicit authorization]** `supabase db query -f 01_migration.sql` (**default target = LOCAL**) → `supabase db query -f 03_post_migration_verification.sql` (**default target = LOCAL**) → full `04` probe suite (all sections, including §4–§6) → record evidence → discard scratch. (A successful `00` does not authorize `01`. `--local` deliberately unused — deprecated v3/removed v4; CLI version + `Target:`-line confirmation in README §Safety guards. A future production invocation is a separate, unapproved path — README §Execution order.)

### Option B — SEPARATELY REVIEWED TEST-ONLY MIGRATION VARIANT (only if ever chosen later)

A second, clearly named script for `smarthatch-test` with its own guard/assertion profile. **Not appropriate now:**

- **Would modify `smarthatch-test`'s existing state:** its per-session schema (`incubation_ownership` keyed to sessions, `incubation_memberships` with `session_id`, `incubator_sessions_single_active_per_owner`, `owner_user_id` on sessions, 18 policies, 23 function bodies) would have to be dropped/absorbed or co-exist incompatibly with the machine-centric shape.
- **Test data affected [1 from live inspection]:** session id=1 (Active, Chicken, 12 eggs, creator-stamped), its `incubation_ownership` row, the expired monitor invite, the `invite` audit row, and **4 auth users** (probe/test accounts) — plus any fixture rows future test work depends on. The recorded audits reference this exact state; changing it invalidates those baselines.
- Guard/assertion drift risk: two copies of a 74 KB security-critical script to keep in sync (the package's own rules warn against divergent copies).
- Requires its own **[3]** approval, its own baseline capture, and a re-run of `00`-equivalent preflight adapted to the test schema — none authorized today.

### Option C — RESET `smarthatch-test` — **REJECTED**

Explicitly forbidden by the current instruction; destroys the per-session schema and fixture rows that earlier approved audits verified; no approval path in this document.

## 3. Recommendation

1. **Option A1** — local scratch restored from the production backup: the only path that exercises the *exact* production guards, migration, verification, and full probe suite with zero changes to either hosted project. **[3] approve A1 (and D-BACKUP method) to proceed.**
2. Keep Option B documented for the future; treat it as a new proposal with its own baseline and approval.
3. Production (`egg incubator`) stays strictly last, behind all README readiness gates.

## 4. Baselines that must be verified on the chosen target (all read-only)

| Baseline | How verified | Pass criterion on scratch (Option A) |
|---|---|---|
| Project identity & schema markers | Step 0 guards A–E via `00_pre…` | all guards pass unmodified |
| Legacy schema (4 tables / 22 columns, PKs, identity columns) | `00` `constraints`/`indexes` payload vs. repo `20260929070513_remote_schema.sql` | identical |
| 13 legacy policies verbatim | `00` `legacy_policies` payload | identical |
| Indexes: global present, per-owner absent | `00` guards D/D2 + payload | pass |
| Row baseline: session 4 exact, presets 3, settings 1, sensor 0 | `00` guards C/C2 + payloads + md5 fingerprints | identical to production pre-migration values |
| Legacy grants incl. TRUNCATE/DELETE/anon entries | `00` `legacy_table_grants_before` | present (they are what Step 11b revokes) |
| Auth baseline | guard C3 + **synthetic local fixture users** | **synthetic local authentication fixtures** (08 §3/§3.1): ≥65 locally created fixture users + two synthetic confirmed, non-anonymous owners satisfying the Step-12 predicates; **production auth records never copied** (P3 recorded; fixture creation still requires separate authorization) |
| Default ACLs (`pg_default_acl`) | `00` `default_acls_before` payload vs. recorded production baseline (6 entries) | identical — required because `01`'s grant logic assumes production-equivalent defaults (08 §4.3) |
| Legacy privileges incl. grantor/grantability/MAINTAIN | `00` `legacy_acl_before` payload (aclexplode of `relacl`) | identical to the 2026-11-25 recorded ACLs |
| Platform parity | `00` `event_triggers` payload (6 platform event triggers, no `ensure_rls`) | matches production pre-state |
| Backup integrity | SHA-256 + `08` completeness checks | recorded before restore |
| Roles & memberships | production `pg_roles` + `pg_auth_members` snapshot captured at backup (`08` §2/§5b) vs. the same read-only queries run locally after `supabase start` | identical platform role set and membership edges; **any unexplained difference → STOP, reconsider Option 1** (`08` §5b) |

## 5. Explicit non-actions (this document authorizes nothing)

No SQL executed · no CLI remote command · no `smarthatch-test` access · no guard, migration, or verification logic changed to accommodate a target · no scratch environment created yet · placeholders still unfilled · all D-* decisions still open.
