# Backup & recovery procedure — SmartHatch production (draft, NOT yet executed)

**Scope:** documentation only. **No backup has been created or restored** (authorized: local file edits only). No credential, password, key, connection string, or dump may ever enter this repository, any report, or any log. Labels: **[C]** confirmed in official Supabase documentation (cited) · **[1]** confirmed in this environment · **[A]** assumption · **[5]** unverified.

## 0. Correction of the previous draft (review finding, highest priority)

The earlier version of this file described `supabase db dump --linked --file …` as a full schema-and-data backup. **That was wrong.** Official CLI reference (https://supabase.com/docs/reference/cli/supabase-db-dump):

> "Runs `pg_dump` in a container with additional flags to exclude Supabase managed schemas. The ignored schemas include **auth, storage**, and those created by extensions."
> "**The default dump does not contain any data or custom roles.**"

**[C]** A bare `supabase db dump` therefore = non-managed **schema only**, **no auth**, **no data**, **no roles**. It must never be described as a full backup. Everything below replaces it with the official component procedure.

## 1. Confirmed vs. assumed behavior (evidence table)

| Fact | Status | Source |
|---|---|---|
| Default `db dump` excludes `auth`, `storage`, extension schemas; no data; no roles | **[C]** | CLI reference, `supabase-db-dump` |
| `--role-only` dumps cluster roles; `--data-only` dumps data; `--schema` includes schemas; `--use-copy`; `--dry-run` prints the pg_dump script | **[C]** | CLI reference |
| Dump runs `pg_dump` in a container (Docker required) | **[C] + [1]** | CLI reference; observed locally: `DockerRunError` when daemon off |
| Official full-backup recipe = three commands: `roles.sql (--role-only)`, `schema.sql`, `data.sql (--use-copy --data-only -x storage.buckets_vectors -x storage.vector_indexes)` — against a **connection string**, not `--linked` | **[C]** | https://supabase.com/docs/guides/platform/migrating-within-supabase/backup-restore |
| Official migration-history recipe = `--schema supabase_migrations` schema + data dumps, replayed with `psql` | **[C]** | same guide, "Preserving migration history" |
| Official restore = `psql --single-transaction --variable ON_ERROR_STOP=1 --file roles.sql --file schema.sql --command 'SET session_replication_role = replica' --file data.sql --dbname <conn>` | **[C]** | same guide |
| Whether `--data-only` (or `--schema auth`) can include `auth` despite the blanket exclusion | **[A]/[5]** — ambiguous: the reference states exclusions without qualifying the dump mode. Procedure below therefore **verifies output** rather than assuming; direct `pg_dump --data-only --schema=auth` is the fallback |
| `--linked`/`--project-ref` work in CLI v2/v3, deprecated in v3, removed in v4; installed CLI is **v2.118.0 [1]** → use `--linked` today, `--remote=<conn>` per current docs | **[C] + [1]** | CLI reference (global/link sections) + local `--help` |
| Platform daily backups: Pro 7 / Team 14 / Enterprise 30 days, Dashboard restore; **free tier advised to export regularly with `db dump`**; PITR is a paid add-on; `backups list`/`backups restore` CLI + Management API exist | **[C]** | https://supabase.com/docs/guides/platform/backups |
| Daily backups do **not** store custom-role passwords; Storage objects not included (metadata only) | **[C]** | backups guide |
| Target default privileges can grant **more** than a dump; official remedy = `ALTER DEFAULT PRIVILEGES … REVOKE` before restoring | **[C]** | CLI reference, "Note on Privilege Migration" — see §4 of this file for why our procedure instead **verifies** default ACLs |
| Vault/pgsodium data is encrypted per-project; **backups never contain the root key** | **[C]** | backup-restore guide |

## 2. What a complete backup of production must cover (component inventory)

### 2.0 Connection-string & password sourcing (out-of-band — provisional procedure)

Per the official backup-restore guide **[C]**: take the connection string from Dashboard → **Connect** (session pooler or direct, per network) and the database password from **Database → Settings** (reset it there if unknown). The password is supplied **out-of-band for the run only** and must **never** be written to any file, report, log, or this repository (consistent with the prohibitions in §7). Commands below reference `<CONN>` as a placeholder only.

| Component | Content | Command form (official recipe adapted) | Restore target |
|---|---|---|---|
| A. Roles | cluster roles incl. `anon/authenticated/service_role` **+ production `pg_roles`/`pg_auth_members` snapshot (§5b)** | `supabase db dump --remote=<CONN> -f roles.sql --role-only` **plus the read-only snapshot** | **retained as backup evidence only — NOT restored into the scratch database (provisional P4 Option 2, §5b)** |
| B. Schema | `public` (4 legacy tables, 13 policies, **grants incl. MAINTAIN**…), `supabase_migrations` marker | `… -f schema.sql` **plus** `… --schema supabase_migrations -f history_schema.sql` | local scratch ✓ |
| C. Data | all **public** rows (sessions/settings/presets/sensor); migration history is a **separate** component | `supabase db dump --remote=<CONN> -f data.sql --use-copy --data-only --schema public` **(provisional decision P1 — public-only: auth structurally cannot appear; see §2.1)** + `… --schema supabase_migrations --data-only -f history_data.sql` | local scratch ✓ |
| D. Auth users | `auth.users`/`identities` (65+ rows) | **not recommended for scratch** — see §3; if ever taken: explicit `--schema auth` dump **whose output must be verified to contain `COPY auth.users`**, else direct `pg_dump --data-only --schema=auth` via connection string **[A]** | **synthetic fixtures instead (§3)** |
| E. Not dumped / excluded by design | `auth`/`storage` **schema DDL** (excluded by CLI), Storage objects, Edge Functions (none exist here **[1]**), Vault/pgsodium ciphertext, API keys/auth settings/Realtime settings/DB settings/integrations | — | see §5 |

Backup storage: a folder **outside the repository** (e.g. `C:\EggIncubator\backups\`), per-file SHA-256 recorded alongside (checksum file stays with the backup, never in Git). Completeness check = structural greps per component (e.g. `COPY public.incubator_sessions` in data.sql; `CREATE POLICY`×13 + `GRANT` lines incl. `MAINTAIN` in schema.sql; `CREATE ROLE` in roles.sql; migration rows in history_data.sql).

### 2.1 Public-only data dump (provisional decision P1)

`data.sql` is taken with **`--schema public --data-only --use-copy`**: because only the `public` schema is selected, **auth-schema COPY statements cannot appear regardless of how the CLI's exclusion flags interact with `--data-only`** — this structurally removes the ambiguity recorded in §1 (`[A]/[5]`) for the data component. The `-x storage.*` exclusions become redundant (harmless) and may be dropped. Migration history stays a **separate** `--schema supabase_migrations --data-only` component (a public-only dump intentionally excludes the Guard-A marker). Likely side benefit: a public data dump carries sequence `setval` state **[A — standard pg_dump behavior, not re-verified from pg_dump docs this session]**. The CLI's documented managed-schema exclusion (§1) is *prevention by configuration*; §2.2 is *detection on the artifact* — **both are mandatory**.

### 2.2 Mandatory artifact-level PII inspection gate (provisional decision P2)

Run against every produced component **before it is accepted** (extends the completeness/SHA-256 checks above):

1. **Hard reject:** any `COPY auth.` / `INSERT INTO auth.` statement, any auth-schema DDL beyond the known platform baseline, or any unexpected schema object — in *any* file.
2. **Hard reject (this pre-cutover backup):** any e-mail-shaped **value** in `public` data — pre-cutover production contains no application e-mails; presence means the dump picked up something it must not.
3. **Triage — do NOT blanket-reject legitimate application e-mail fields:** e-mail-shaped strings that are *column/JSONB names or schema text* (e.g. `invitee_email`) and — in **future post-cutover backups** — expected e-mail *values* in `incubation_memberships.invitee_email` / `audit.detail.invitee_email` are legitimate application data: route them to the sanitizer (§4b); never reject a file on a raw `@`-pattern alone (that false-positives on identifiers, function bodies and JSON keys). Scope the scan by (file, table, column) with an explicit allowlist.
4. Record every grep result alongside the SHA-256 as accepted-backup evidence.

## 3. Authentication data: synthetic fixtures recommended over real copies

**Recommendation [2]: do NOT copy production `auth` rows into the scratch environment.** Reasons:

1. **PII:** e-mail addresses/user rows are personal data; a local rehearsal copy is an unnecessary copy of production PII.
2. **Cryptographically inert anyway:** sessions/refresh tokens are bound to per-project JWT secrets, and Vault/pgsodium data to a per-project root key that backups never contain **[C]** — restored auth session material would not work locally.
3. **Managed-schema risk:** the CLI deliberately excludes `auth` DDL from dumps **[C]**; replaying platform-managed `auth` schema DDL onto a local stack risks version drift with the local GoTrue **[A]** — official guidance is to restore *customizations* to managed schemas separately, not the schemas themselves **[C]**.
4. **The guards can be met honestly without it:** Guard C3 (`auth.users ≥ 65`) and Step 12 (two distinct verified non-anonymous owners) are satisfied by **synthetic local authentication fixtures created only inside the scratch instance** — ≥65 **locally created fixture users**, including two synthetic owner accounts marked confirmed/non-anonymous. This does **not** weaken any production guard (01's guards are byte-identical); it builds the scratch target *to* the production baseline. Fixture SQL will be a **scratch-only reviewed artifact**, contains no real identifiers, and is never run against any hosted project.

**Provisional decision recorded (P3, documentation only):** synthetic local users are used; production `auth` records are **never** copied. This records direction only — it authorizes no fixture creation and no database operation. (The rejected alternative remains on file: restoring real auth data would require accepting production PII locally *and* proving `--schema auth` output contains `COPY auth.users` **[A]**.)

### 3.1 Synthetic fixture design (provisional; NO script exists)

- **Counts / types:** ≥65 total `auth.users` = **2 owner accounts** (distinct, e-mail-confirmed, non-anonymous — exactly Step 12's predicates, `01:1350–1356`) + **≥63 fillers** (existence-only for Guard C3; they never authenticate).
- **Preferred signup:** the local GoTrue signup API for owners *and* fillers (native identities + credentials, so owners can sign in for the RLS probes); respect local `auth.email max_frequency = "1s"` (`config.toml:53` **[1]**) → ~1–2 min scripted. Direct `auth.users` INSERT only as a filler fallback **after** the local auth-schema inspection proves the column set — **not assumed to work [5]**.
- **Confirmation / non-anonymous checks:** owners must satisfy `email_confirmed_at IS NOT NULL` and `is_anonymous = false`. Local `enable_confirmations = false` *likely* auto-confirms **[A/5]**; if not, confirm via the local mailpit link **[C: standard local stack service]** or a scratch-only explicit step — never on a hosted project.
- **UUID read-back → placeholders:** capture each owner's server-generated id from the signup response **[A: verify response shape at run]** or a **read-only** `SELECT id FROM auth.users WHERE …`; fill `01:1336–1337` (file edit → **[4] authorization**). Distinctness (`01:1345–1347`) and full re-validation (existence, confirmation, non-anonymity) happen in-transaction (`01:1348–1356`); `invitee_email` is derived from `auth.users`, never supplied (`01:1349, 1359`).
- **Validation before migration (all read-only):** count ≥65; both owners pass the Step-12 predicates and are distinct; no `{{` remains in `01`; Target confirmation completed (`README` §Safety guards item 2); `00` passes unmodified (`08` §4 item 5); default-ACL equality (§4 item 3); D-PRESETS decided; all three placeholders filled (`README` placeholder inventory).

**Authorized sequence (aligned across `08` §3.1, `09` line 35 and `README` Phase 2 — each step separately authorized):** **Step 1** create the two local synthetic owner accounts + ≥63 filler accounts (**separate authorization**) → **Step 2** read back the two LOCAL owner UUIDs (signup response or read-only local query — never production UUIDs) → **Step 3** fill the placeholders (**separate authorization**) → **Step 4** validate: both UUIDs present, distinct, corresponding to the expected local synthetic owner accounts, no unresolved `{{` remains, all other pre-flight prerequisites satisfied → **Step 5** obtain **explicit, separate authorization** to run `supabase db query -f 00_pre_migration_verification.sql` — starting the stack, restoring, creating fixtures, and editing placeholders do **NOT** authorize any SQL execution → **Step 6** review the `00` output against every STOP condition (`08` §4c); never claim a successful preflight without execution evidence → **Step 7** obtain **another explicit authorization** before `supabase db query -f 01_migration.sql` — a passing `00` never authorizes `01`.

## 4. Restore into the local scratch stack (planned, not executed)

1. Prereqs **[C]/[1]**: Docker running; local stack (`supabase start`); `psql` on PATH (official guide instructs installing PostgreSQL 17 — **not installed in this environment [1]**); CLI ≥ v3.0.0 (installed v2.118.0 does not qualify — `README` §Safety guards). **RAM: ≥7 GB is the official recommendation for `supabase start` [C, CLI reference]. Disk: ≥15 GB free is OUR ESTIMATE [A — not an official requirement]** (Docker images + data ≈ 5–8 GB [A]; dump files < 1 MB for this database [A]).
   1a. **Scratch working directory (future, separately authorized):** create a dedicated scratch directory **outside** the repository. Copy `supabase/config.toml` into it and verify its properties (§4a). Give the scratch directory an **empty or absent `migrations/`** directory so the scratch CLI never reads the repository's `supabase/migrations/` — the repository's legacy migrations would otherwise pre-populate `public` and collide with the `schema.sql` restore (Round-14 finding). Confirm the scratch CLI does not reference the repository migration/seed paths and inherits no hosted project link (§4a).
   1b. **Initialize the local scratch stack ONLY after separate authorization** (`supabase start` from the scratch directory). The production backup's `schema.sql` — **not** the repository's legacy migrations — is the intended source of the restored application schema.
   1c. **Pre-restore emptiness check (unverified prerequisite [5]):** immediately after `supabase start`, read-only verify that local `public` contains **zero tables/views** before any restore; **STOP if non-empty**. With migration-free scratch initialization the emptiness is the expected outcome; a non-empty `public` means the scratch CLI read repository migrations or seed files → **STOP and re-check isolation**. Record the output.
2. Restore order under **provisional P4 Option 2 — `roles.sql` is NOT restored**: `schema.sql` → `SET session_replication_role = replica` → `data.sql`, then `history_schema.sql` + `history_data.sql`, all with `--single-transaction --variable ON_ERROR_STOP=1`, `--dbname <local conn>` (local connection parameters from `supabase status -o env` **[C]** for JWT/anon/service values; DB URL form **[5]** verify at run time). **`roles.sql` is retained as backup evidence only and is never replayed into the scratch database** — roles are verified instead by the §5b snapshot comparison; **any unexplained role or membership mismatch → STOP and review Option 1** (the official chain does include `roles.sql` first **[C]**; we deliberately depart from it under P4 — Option 1 remains the documented fallback, §5/§5b). The history replay satisfies production **Guard A (`supabase_migrations`)** unmodified. **Migration history is captured, not assumed:** production's `supabase_migrations` history comes **only** from the separately authorized backup (`history_schema.sql` + `history_data.sql`, §2) — never assumed from repository migration filenames (the single-active index was reportedly applied via the SQL Editor, not `db push` — Round-14). Do **not** manufacture, insert, or modify migration-history records to make restoration pass; if the captured history is empty, unexpected, or conflicts with the restored schema → **STOP and require review** (no history edit is authorized).
3. **Default privileges:** the official snippet (`ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON TABLES/FUNCTIONS/SEQUENCES FROM anon, authenticated` **[C]**) revokes target default ACLs before restore. Our procedure **deviates deliberately**: 01_migration.sql's grant logic assumes the *platform default ACLs equal production's* (it REVOKEs from defaults, never blanket-GRANTs function EXECUTE). Blanket-applying the official snippet would strip function EXECUTE defaults and fail POST-7b. Instead the scratch preflight **verifies `pg_default_acl` equals the production baseline** (now captured by `00` as `default_acls_before`; production snapshot = 6 entries, identical across both projects **[1]**). If they differ → stop and re-review; the official snippet remains the documented alternative.
4. **Legacy ACL exactness:** source legacy grants are already the maximum (`arwdDxtm` for anon+authenticated) **[1: 2026-11-25 relacl]**, so target defaults cannot grant *more* than the source on those tables; the dump's own GRANTs are then re-asserted exactly by Mode B's assertions during rehearsal.
5. **Authorized sequence (fixtures → preflight):** create the synthetic fixtures (**separate authorization**, §3/§3.1) → read back the two local owner UUIDs (never production UUIDs) → fill the three placeholders (**separate authorization**) → validate placeholder completion (§3.1 Step 4) → **STOP — explicit, separate authorization required before any SQL:** run `supabase db query -f 00_pre_migration_verification.sql` against the local stack (must pass **unmodified**) → review the output against every §4c STOP condition; never claim success without execution evidence → **further explicit authorization required** before `supabase db query -f 01_migration.sql` (a passing `00` does not authorize `01`) → `supabase db query -f 03_post_migration_verification.sql` → `04` suite → discard scratch. These rely on the CLI's **default local target** (official reference: *"Runs against the local database by default"*; **requires CLI v3.0.0+ — installed v2.118.0 does not qualify, see README §Safety guards**; `Target:`-line confirmation required before any file runs). **No `--local` (deprecated v3/removed v4), no `--project-ref`, no `--remote`, no `--db-url`, and no hosted target appears anywhere in the scratch path** (README lists the two invocation paths separately).

## 4a. Scratch configuration isolation (required checks)

Copying `config.toml` alone does **not** guarantee isolation. Verify these **before** `supabase start` (read-only; no secrets displayed):

1. **Project ID** — the scratch `config.toml` must use a local identifier (the repository's `egg_incubator_app` is a local name, not a hosted ref). The scratch directory must contain **no** `.temp/` link metadata (`project-ref`, `linked-project.json`) — inherited link metadata would make `--linked` commands target a hosted project.
2. **Database major version** — `[db].major_version` must equal the intended local PostgreSQL (17); a mismatch drifts the restore baseline.
3. **Ports** — `[api].port`, `[db].port`, `[db].shadow_port`, `[studio].port`, `[local_smtp].port`, `[db.pooler].port` must be free on the host; a running-stack conflict is a STOP.
4. **Authentication settings** — `[auth]` flags (`enable_signup`, `enable_anonymous_sign_ins`, `enable_confirmations`) must match the fixture plan (§3.1); `enable_confirmations = false` is the assumed local owner-confirmation behavior **[A/5 — verify at run]**.
5. **Migration/seed configuration** — the scratch directory must have an **empty or absent `migrations/`** and **no `seed.sql`**, so the scratch CLI applies no repository legacy migrations (the isolation guarantee behind §4 items 1a–1c).
6. **No external project reference** — check the copied `config.toml` and scratch directory for any hosted project ref / URL / link metadata *by shape only*, never by reading or displaying secrets. Any hosted ref or link metadata → **STOP**.

**UNVERIFIED [5]:** the exact CLI mechanics for "run `supabase start` against a scratch directory with an empty `migrations/`" (e.g. the workdir flag form) are not confirmed against the installed CLI (v2.118.0 < required v3.0.0). A controlled, separately authorized test must confirm (a) the scratch `supabase start` does **not** read `supabase/migrations/`, and (b) `public` starts empty. Until then this is documented-but-unverified.

**Restore validation (no non-executing dry-run):** plain SQL dumps replayed by `psql` have **no supported `--dry-run`** — `psql` offers no dry-run option. So: (a) **static inspection** of each dump (completeness greps + SHA-256, §2) confirms *contents* before restore but does **not** prove the restore succeeds; (b) the **actual restore into the disposable scratch stack** is the real rehearsal — `psql --single-transaction --variable ON_ERROR_STOP=1` makes a failed restore atomic (rolled back), so attempting it in the disposable scratch is safe and is the only reliable proof. Static inspection ≠ rehearsal; no dry-run is claimed.

## 4b. Future backup sanitization & restoration integrity (design requirements — NO script exists)

Applies only to backups taken **after** cutover (the current pre-cutover restore contains no personal data — §3/§5). The sanitizer script is intentionally **not created**; nothing here has been executed.

### Constraint semantics under `session_replication_role = replica` (correction of an earlier chat report)

- **Suppressed while `replica`:** foreign-key enforcement (the internal RI triggers) **and ordinary row triggers** — which is precisely why this mode lets a future sanitizer update `owner_user_id` despite `incubator_sessions_lock_owner`, and why **FK integrity is NOT verified during the load itself**.
- **Still enforced while `replica`:** **CHECK constraints, NOT NULL, and UNIQUE/EXCLUSION entries** — these are executor/index checks, not triggers (documented PostgreSQL `session_replication_role` behavior **[C-PG docs; not re-executed locally — [5]]**). *An earlier report of mine incorrectly said CHECKs were bypassed — that statement was wrong and appears only in that chat report, never in this package.*
- **Returning to `origin`:** affects subsequent statements only. It does **NOT** retroactively validate rows already written under `replica` — explicit verification is therefore mandatory.

### Mandatory verification after sanitization — actual purpose of each check

1. **FK anti-joins for all 10 FKs + the JSONB anti-join (`payload->>'user_id'`) = 0** — this is *the* integrity verification, because replica mode suppressed FK enforcement (retaining the previously specified anti-join checks unchanged).
2. **CHECK scans, NOT NULL scans, unique/duplicate scans** — **defense-in-depth re-confirmation only**: these were enforced during load (pass expected); they guard against violations already present in the backup itself or introduced by sanitizer-logic bugs — *not* because replica bypassed them.
3. `session_replication_role = 'origin'` asserted in a **fresh** session (the setting is per-session) plus `pg_constraint.confvalidated` / `pg_index.indisvalid` = true (informational — an already-VALID constraint never rescans, which is exactly why check 1 exists).
4. JSONB↔relational consistency: every `detail.invitee_email` equals its membership's mapped e-mail; accept-notification `payload.user_id` equals that membership's `user_id`; `ownership.owner_user_id = sessions.owner_user_id` per session.

### Synthetic UUID / e-mail mapping — hard requirements for the future script

1. **One-to-one (injective)** source→synthetic mapping for UUIDs **and** e-mails.
2. Synthetic UUIDs **unique among themselves** and **disjoint from every original UUID**: pre-check pairwise intersection = ∅ (both directions), fresh random-v4 generation, post-check that no original UUID remains in any mapped column or JSONB path.
3. Synthetic e-mails **unique** and **disjoint from all originals**: pre-check that the reserved synthetic domain does not already appear in originals; post-check zero remaining original e-mail strings.
4. **Consistent updates from the same maps** across all relational columns — `01:203, 261–262, 276, 287–288, 298, 314, 321, 328` — **and** JSONB/text paths: `notifications.payload->>'user_id'` (`01:880`), `incubation_memberships.invitee_email` with `audit.detail->>'invitee_email'` (`01:747, 797, 872`); blank `review_note` (`01:330`) and `detail.review_note` (`01:1006, 1025`).
5. **Explicit pre- and post-sanitization collision checks**, recorded as evidence: pre = enumerate originals, verify disjointness rules, detect pre-existing collisions; post = orphan anti-joins = 0, original-UUID/e-mail grep = 0 across columns **and** JSONB, uniqueness scans pass (defense-in-depth), plus the checks above.

## 4c. Explicit STOP conditions — every unverified prerequisite

Halt at the **first** unmet condition. No passing guard set waives any of these (guards prove baseline compatibility only — `README` §Safety guards item 3):

1. **Tooling:** CLI < v3.0.0, Docker daemon not running, or `psql` missing (`README` §Safety guards item 2; §4 item 1).
2. **Target:** `Target:` line absent, ambiguous, or non-local — or any confirmation prompt (`README` §Safety guards item 2).
3. **Pre-restore emptiness:** local `public` not empty before restore (§4 item 1b) **[5]**.
4. **PII gate:** any hard-reject hit (§2.2 items 1–2).
5. **Roles:** snapshot missing, or local diff shows unexplained differences (§5b).
6. **Default ACLs:** differ from the production baseline (§4 item 3).
7. **Fixtures/placeholders:** fixture validation fails (§3.1) or any placeholder remains unfilled (`README` placeholder inventory).
8. **Decisions:** D-PRESETS undecided (changes `00`/`03`/`04` expectations — `README` decision log).
9. **Preflight:** `00_pre_migration_verification.sql` does not pass unmodified (§4 item 5).
10. **Backup integrity:** SHA-256/completeness checks incomplete (§2, §2.2).

## 5. What cannot be safely/directly restored into a local stack

| Item | Why | Handling |
|---|---|---|
| `auth`/`storage` schema DDL | CLI-excluded by design **[C]**; platform-version-managed **[A]** | never restored; customizations only (none exist in this project **[1]**) |
| Real auth session/refresh-token material | per-project JWT secrets; inert locally **[A/C]** | synthetic fixtures instead (§3) |
| Vault/pgsodium ciphertext | root key absent from backups by design **[C]** | never restored locally |
| Custom-role **passwords** | deliberately not stored in backups **[C]** | irrelevant locally; platform roles pre-exist |
| Storage objects | backups contain metadata only **[C]** | none exist here **[1]** |
| API keys, auth settings, Realtime settings, DB settings, extensions config, integrations, project settings | explicitly "not carried over" by the official guide **[C]** | local stack uses its own |
| `roles.sql` replay into local | platform roles already exist; official troubleshooting covers `supabase_admin OWNER` lines and `GRANT "postgres" TO "cli_login_postgres"` errors **[C]** | **provisional decision P4: Option 2 — SKIP the restore and verify separately (§5b)**; Option 1 (apply with those documented exclusions) remains the documented fallback |
| Edge Functions | none deployed in either project **[1]** | nothing to restore |

## 5b. roles.sql — provisional decision P4: Option 2 (skip and verify)

**Decision:** do **not** replay `roles.sql` into the local stack. Keep the file as backup evidence (component A, §2). Rationale: every documented conflict path disappears **[C]**; our schema/GUARDs reference only the standard roles (`anon`/`authenticated`/`service_role`/`postgres` — production grants confirm this **[1]**); the local stack provisions its own platform roles.

**Required snapshot (new backup component):** at backup time, capture production **`pg_roles`** (name, rolsuper, rolbypassrls, rolcanlogin, rolcreaterole) and **`pg_auth_members`** (membership edges) with read-only queries; store the output next to the other components under the same SHA-256 / PII-gate handling.

**Local comparison procedure:** after `supabase start` and **before** any restore, run the same two read-only queries locally and diff: (a) every production role exists locally with matching flags; (b) every production membership edge exists locally; (c) local-only platform roles are expected and allowed.

**STOP and reconsider Option 1 (apply with exclusions) if ANY of:**
- a production role is missing locally, or a role flag differs (superuser / bypassrls / login / createrole);
- any membership edge differs for a role referenced by `schema.sql`;
- any production custom `LOGIN` role exists beyond the known platform set **[1: `cli_login_postgres` is known]**;
- `schema.sql` contains a `GRANT`/`REVOKE` naming a role not present locally;
- the snapshot itself could not be captured.

Record the diff result; any unresolved difference = **no restore**. Final choice between Option 1 and Option 2 remains **[3] yours**.

## 6. Production recovery paths (for the actual cutover later)

1. **Platform daily backup restore** (Pro/Team/Enterprise **[C]** — plan tier **[5]**, confirm in Dashboard → Settings → Billing): restore replaces the project (downtime; plan-level, outside our SQL) — independent safety net.
2. **PITR** if enabled (paid add-on **[C]**): `supabase backups list` / `backups restore` CLI and the Management API restore endpoint **[C]**.
3. **Our logical components A–C**: replay per official psql recipe (needs separate explicit authorization; destructive against production).
4. Failure modes: pre-COMMIT → automatic (Mode A); post-COMMIT → targeted `02_rollback.sql` (Mode B, now with exact-privilege assertions); catastrophic → Mode C restore from components/platform backup.

## 7. Prohibitions (hard rules)

No dumps, credentials, JWTs, connection strings, service-role keys, `.env` content, or CLI link metadata in the repository, Git history, reports, or logs. No backup files under `supabase/`, `docs/`, or any tracked folder. No backup is taken or restored under the current authorization.
