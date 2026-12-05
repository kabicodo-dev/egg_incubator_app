# MANIFEST — `db-v1-machine-centric` review package (2026-11-26, Round 15)

## Scope & attestations

- **Contents:** this folder = the complete draft package — **10 numbered project files + README.md + MANIFEST.md (12 archive entries)**. Nothing else is included.
- **No SQL was executed** against any database at any point while producing this package.
- **No hosted Supabase project was accessed or connected to** (no remote CLI command, no Management API call, no database connection).
- Also not done: no Supabase/Docker/PostgreSQL/local-database service started, no backup created or restored, no fixture or signup account created, no credential/password/token/secret accessed or stored, no Supabase configuration or environment file changed, no application source or repository tooling modified, no deployment, **no Git operation** (untracked working material — nothing staged, committed, merged, or pushed). **Round 15 is documentation-only: no SQL file (`00`–`07`) was changed; the only edits are to `08`, `09`, `README.md`, and this `MANIFEST.md`.**
- Static validation only (see below). **Nothing in this package has been executed against any database; no migration, rollback, preflight, verification, or scratch-readiness claim is made — and these documentation decisions authorize no backup creation, scratch preparation, placeholder editing, or SQL execution.**

## File inventory & SHA-256

| SHA-256 | Bytes | File |
|---|---:|---|
| `9802336E5CFB5545487C25CC228FED3A1EC339618C356AB26214D076D0B30035` | 10158 | `00_pre_migration_verification.sql` |
| `B1FD5AF3007E434C58D34B588A2804B66E187A0DE3889150B3A51943D100CD89` | 87723 | `01_migration.sql` |
| `66AE0793708A1B290EE7CA86162D5A33AB8BC8D9114E0709DFFC8F859B25F78E` | 25953 | `02_rollback.sql` |
| `50AFECAA6F49775092DB8CE6E2F9577A9E6B249055AE702035C402B5EE1EB720` | 17726 | `03_post_migration_verification.sql` |
| `0F34F63A2EFF2C1738A48CD4731C6A216E9D8F8F3C2BC9E62645B0E193367A1C` | 13245 | `04_rls_security_test_plan.md` |
| `D31798E38A8945B7481A2F855682BB672F927C7A8A4853E6C0C2493DBEF5C9CB` | 4262 | `05_owner_provisioning.md` |
| `D29B8373FB629E23261EC676000E03B95538D97C828292C30F2A353E4590306B` | 4838 | `06_flutter_cutover_checklist.md` |
| `E70897E695DCB1087DD5D2A0B4A65F1EE51930685B3B7A4BC05ED0F920DC852C` | 11513 | `07_security_definer_audit.md` |
| `FB247C061E1CE7E474890DB812CE3A0FE186ED0A3C1E16F4ABF4193D5B60718C` | 31346 | `08_backup_and_recovery.md` |
| `63D8B3FC67A1F211D6BE1DBD4FD759D1557F2AA7E38FFF8BD2F7EE9D1CD5422C` | 11723 | `09_test_target_proposal.md` |
| `F7127CA9DE9D410D61BB3610BCC33F3C5C3280F3F005A4B22F36B44F2D60A30C` | 20508 | `README.md` |

*This manifest is excluded from its own hash list; the delivered ZIP's SHA-256 covers all entries including this file. **Round 12 → Round 15: 4 of 12 archive entries changed (`08`, `09`, `README.md`, `MANIFEST.md` — documentation only); 8 unchanged (`00`–`07`).*** All `00`–`07` hashes match the Round-12 manifest exactly. (Rounds 13–14 were read-only assessment/investigation rounds; no package file changed in them.)

## Change summary — Rounds 4–10 (included, previously reviewed)

- **R4–R7:** replica-mode constraint semantics; dual invocation paths with byte-identical guards; sanitizer mapping requirements; default-local CLI form; CLI ≥ v3.0.0; guards = baseline-compatibility only with mandatory independent `Target:` STOP rule; count reconciliation; Round-5→6 comparison = **9 unchanged / 3 changed**; manifest scope (12 archive entries); guard-abort wording.
- **R8:** provisional decisions **P1–P5** (public-only dump, PII gate, synthetic local fixtures, roles Option 2 skip-and-verify, mandatory target confirmation); out-of-band connection sourcing; RAM (official) vs disk (estimate); pre-restore emptiness check; §3.1 fixture design with UUID read-back; §4c STOP catalog.
- **R9:** every restore sequence skips `roles.sql` under P4 (evidence-only + snapshot comparison + STOP/reconsider Option 1); fixture terminology corrected; execution phases labeled.
- **R10:** `README` execution block separated into Phase 1 (production backup) / Phase 2 (scratch restore + fixtures) / Phase 3 (local migration-file execution), production migration explicitly unauthorized. *(Its Phase-2 header used the wording "APPROVED SCRATCH PATH", corrected in R11.)*

## Change summary — Round 11

1. **Scratch path relabeled:** `README` Phase 2 header now reads **"PROPOSED SCRATCH PATH — PENDING SEPARATE AUTHORIZATION"**, explicitly superseding the earlier "APPROVED SCRATCH PATH" label (quoted only as superseded) and stating the recommended procedure is not an authorized procedure; "approved components" wording softened to "documented components".
2. **Production vs. synthetic UUIDs unmistakable:** `README` cross-cutting preconditions split into **C2 = production owner accounts** and **C3 = scratch synthetic owners**; reinforced in the `README` placeholder note, `09:33`, and `08` §3.1. `05_owner_provisioning.md` untouched.
3. **`00` authorization checkpoint:** `README` Phase 2 ends with validate → STOP/authorization checkpoint → review with no success claim; a passing `00` never authorizes `01`.
4. **Sequence aligned** across `08` §3.1, `09` line 35, `README` Phase 2.

## Change summary — Round 12

1. **Five approval-implying SQL comments corrected to `PROPOSED SCRATCH PATH — PENDING SEPARATE AUTHORIZATION`** (comment-only): `00:9–10`, `01:19`, `01:1538–1539`, `02:52`, `03:11`.
2. **No SQL executable logic changed** — diff review confirmed every changed line was a comment; guards, assertions, predicates, migration/rollback operations, and verification queries untouched.
3. **`04`–`07`, `08`, `09`, `README.md` remained byte-identical** in that round.

## Change summary — Round 15 (this package)

1. **Scratch initialization strategy documented (Option A via Option C, from Round 14).** `08` §4 items 1/1a/1b/1c now specify: dedicated scratch working directory **outside** the repository, an isolated `config.toml` copy, and an **empty/absent `migrations/`**, so `supabase start` never applies the repository's legacy migrations; the production backup's `schema.sql` (not the repository migrations) is the restored application schema. The pre-restore emptiness check is preserved and strengthened.
2. **Configuration isolation requirements added (`08` §4a).** Documented the properties to check in the copied `config.toml` (project ID, `db.major_version`, ports, auth flags, migration/seed configuration, no `.temp` link metadata / no external project reference) with the CLI workdir behavior labeled **UNVERIFIED [5]** pending a controlled test.
3. **Migration-history handling clarified.** Production migration history is captured only via the backup (`history_schema.sql` + `history_data.sql`), never assumed from repository filenames, and never manufactured/inserted/modified; unexpected or conflicting history → STOP.
4. **Dry-run claim corrected.** `08` §4a states `psql` has no supported `--dry-run`; static inspection (completeness/SHA-256) is distinguished from the actual restore rehearsal (which is atomic under `--single-transaction --variable ON_ERROR_STOP=1`).
5. **Cross-document alignment.** `09` A1 + execution sequence and `README` Phase 2 (P2.2/P2.3) now reflect the empty-scratch initialization and distinguish empty local scratch / production backup / repository migrations / production migration history.

## Static validation status (actually executed this round)

- Offline package validator: **262/262 checks PASS** — validator **not modified in Round 15** (SHA-256 `52AA00995592577D9497153BB72CD8A48A7AE5345B33ACEBC5597AAB4674397E`, unchanged); run after the final edit with this manifest present.
- Repository offline test suite: **110/110 pass, 0 fail** (executed this round, Node v26.4.0).
- **Database tests: none — none authorized, none executed.** Static validation is not proof that scratch initialization or restoration works.

## Not included (by design)

Fixture or sanitizer scripts (do not exist), live database inspection snapshots (production-derived), validator tooling (session-local; outside the repository), and anything containing credentials or connection strings.
