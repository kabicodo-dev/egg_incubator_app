# ROUND-15 — Documentation Revision Report
## Scratch Initialization Procedure (Option A via Option C) — documentation only

Date: 2026-11-26 · Round: 15 · Type: documentation-only revision (no implementation, no execution)

---

## 1. Exact files changed

Exactly four files, all under `supabase/drafts/db-v1-machine-centric/`:

| File | Change |
|---|---|
| `08_backup_and_recovery.md` | §4 items 1/1a/1b/1c (scratch init), item 2 (migration-history note), new §4a (config isolation + dry-run correction) |
| `09_test_target_proposal.md` | A1 wording, new "Distinctions" note, execution-sequence "stand up scratch" step |
| `README.md` | Phase 2 P2.2 (scratch directory) and P2.3 (emptiness reference) |
| `MANIFEST.md` | Round-15 record, updated inventory/hashes |

**No other file changed.** SQL files `00`–`07`, `04`–`07`, `05_owner_provisioning.md`, `06`, `config.toml`, `supabase/migrations/`, application source, validators, and tooling are all untouched.

## 2. Before-and-after SHA-256

| File | Before (Round 12) | After (Round 15) |
|---|---|---|
| `08_backup_and_recovery.md` | `92E5F81E6408BB6C15FC3C4A85932CC886E85E4276C3F1283888971226BFF47A` (27,075 B) | `FB247C061E1CE7E474890DB812CE3A0FE186ED0A3C1E16F4ABF4193D5B60718C` (31,346 B) |
| `09_test_target_proposal.md` | `A0A17CF9CEAFEF5B8C4CFB6B1E842F099208B86003CA748257F57B8338C1B38D` (10,741 B) | `63D8B3FC67A1F211D6BE1DBD4FD759D1557F2AA7E38FFF8BD2F7EE9D1CD5422C` (11,723 B) |
| `README.md` | `6D504DB9252D175A1014127E1807E7A018833297796BE3584C7D71F7203389CA` (20,072 B) | `F7127CA9DE9D410D61BB3610BCC33F3C5C3280F3F005A4B22F36B44F2D60A30C` (20,508 B) |
| `MANIFEST.md` | `9BF507EA5582729ADEFAD282CED95FE75D96F4C0E2B27792FC3D39C7932B6CA7` (8,346 B) | `9CC3AA7588003E9DB31F8BEF206DAEDC69601EE67B034CFD0ABDFF42AACD5267` (8,237 B) |

SQL files `00`–`07`: **byte-identical** (hashes unchanged from Round 12). The Round-12 ZIP (`db-v1-machine-centric_review9_2026-11-26.zip`, SHA-256 `630EFAF52F62FE95C6D1C6E1B3F135A4C62CBA5AAFFDE782F97830BD0D29C350`) was verified before use.

## 3. Detailed change summary

### `08_backup_and_recovery.md`

- **§4 item 1** now adds "CLI ≥ v3.0.0 (installed v2.118.0 does not qualify)" to the prerequisites (preserving the required `official recommendation for \`supabase start\``, `OUR ESTIMATE`, and `psql` literals).
- **§4 item 1a (new):** dedicated scratch working directory **outside** the repository, isolated `config.toml` copy, **empty/absent `migrations/`**, so the scratch CLI never reads the repository's `supabase/migrations/`.
- **§4 item 1b (new):** initialize the local scratch stack only after separate authorization; the production backup's `schema.sql` — **not** the repository's legacy migrations — is the restored application schema.
- **§4 item 1c (was 1b):** pre-restore emptiness check preserved and strengthened (a non-empty `public` now means "scratch CLI read repository migrations or seed files → STOP and re-check isolation").
- **§4 item 2:** appended a "migration history is captured, not assumed" note (see §5 below).
- **§4a (new section):** "Scratch configuration isolation (required checks)" + "Restore validation (no non-executing dry-run)".

### `09_test_target_proposal.md`

- **A1:** now opens with the dedicated scratch directory + isolated config + empty/absent migrations, before `supabase start`.
- **New "Distinctions (do not confuse)" paragraph** (after A2): explicitly separates empty local scratch / production backup / repository migration files / production migration history, and states a local scratch is never `smarthatch-test` nor production.
- **Execution sequence:** "stand up scratch" → "[separate authorization] stand up an **empty local scratch** (dedicated directory, isolated config, empty/absent migrations — repository legacy migrations never applied)".

### `README.md`

- **P2.2:** now "[SEPARATE AUTHORIZATION] Create a dedicated scratch working directory OUTSIDE the repository … then `supabase start` FROM that scratch directory — ONLY after separate authorization … DOCUMENTED ONLY — not implemented or tested [5]."
- **P2.3:** emptiness check reference updated to `08 §4 item 1c` and clarified (non-empty `public` ⇒ scratch CLI read repository migrations).

### `MANIFEST.md`

- Header → Round 15; attestation → documentation-only; inventory updated with the three new doc hashes; transition note → "Round 12 → Round 15: 4 changed, 8 unchanged"; condensed Round-11/12 summaries and added a Round-15 change summary; validation status updated.

## 4. Configuration isolation decisions

Documented in `08` §4a. The copied `config.toml` must be checked for: project ID (local only, no hosted ref, no `.temp/` link metadata), `[db].major_version` (17), all ports (`[api]`, `[db]`, `[db].shadow_port`, `[studio]`, `[local_smtp]`, `[db.pooler]`), auth flags (`enable_signup`, `enable_anonymous_sign_ins`, `enable_confirmations`), migration/seed configuration (empty/absent `migrations/`, no `seed.sql`), and no external project reference (checked **by shape only**, never reading/displaying secrets). Copying `config.toml` alone is explicitly stated as **not** sufficient. The exact CLI workdir behavior is labeled **UNVERIFIED [5]**.

## 5. Migration-history handling

Documented in `08` §4 item 2 and §4a: production migration history is captured **only** via the separately authorized backup (`history_schema.sql` + `history_data.sql`); repository migration filenames are **not** assumed to equal production history (the single-active index was reportedly applied via the SQL Editor, not `db push` — Round-14); migration-history records are **never manufactured/inserted/modified** to make restoration pass; unexpected, empty, or conflicting history → **STOP and require review**. The separate history restore steps are preserved.

## 6. Dry-run validation conclusion

`08` §4a now states clearly: **`psql` has no supported `--dry-run` option**, so no non-executing dry-run is claimed. Two distinct validation layers are documented: (a) **static inspection** (completeness greps + SHA-256, §2) confirms dump *contents* but does **not** prove a restore will succeed; (b) the **actual restore into the disposable scratch stack** is the real rehearsal, and `psql --single-transaction --variable ON_ERROR_STOP=1` makes a failed restore atomic (rolled back), so attempting it in the disposable scratch is the only reliable proof. Static inspection ≠ rehearsal.

## 7. Cross-document consistency results

The three documents (`08`, `09`, `README`) now agree on the initialization sequence and use consistent terms:

- `08` §4 item 1a/1b/1c ↔ `09` A1 + execution sequence ↔ `README` P2.2/P2.3 all specify: dedicated scratch directory outside the repo → isolated `config.toml` → empty/absent `migrations/` → `supabase start` (separately authorized) → empty-`public` check → restore `schema.sql` (not repo migrations) → history → data.
- All three preserve `Target:` confirmation, STOP conditions, P1–P5, the synthetic-UUID rule, and the "`00` does not authorize `01`" gate.
- No residual contradiction was introduced; the only remaining item is the **UNVERIFIED** CLI workdir behavior (consistently flagged `[5]` in `08` §4a).

## 8. SQL immutability verification

SQL files `00`–`07` hashes are **identical** to the Round-12 baseline (see §2). `05_owner_provisioning.md`, `04`, `06`, `07` also unchanged. No SQL, guard, assertion, predicate, migration/rollback operation, or verification query was altered. P1–P5 decisions and all authorization boundaries remain intact.

## 9. Offline validation results

- **Package validator: 262/262 checks PASS** (validator not modified; SHA-256 `52AA00995592577D9497153BB72CD8A48A7AE5345B33ACEBC5597AAB4674397E` unchanged). Run twice this round (post-edit, and again with the Round-15 manifest).
- **Repository offline test suite: 110/110 pass, 0 fail** (Node v26.4.0; five files: `int_imp_01.test.cjs`, `bridge_sync_http_test.mjs`, `bridge_monitoring_test.mjs`, `architecture_alignment_test.mjs`, `monitoring_boundary_test.mjs`).
- **Skipped:** any database/SQL/CLI-remote check — none is authorized.
- **Warning:** documentation validation does **not** prove scratch initialization or restoration works (the CLI workdir behavior remains UNVERIFIED).

## 10. Unresolved issues

1. **CLI scratch-directory mechanics UNVERIFIED [5]** — whether `supabase start` from a scratch directory with an empty `migrations/` truly avoids reading `supabase/migrations/` must be confirmed by a controlled, separately authorized test (also: installed CLI is v2.118.0 < required v3.0.0).
2. **Production migration-history truth** — remains unconfirmed until the separately authorized Phase-1 backup captures `history_schema.sql`/`history_data.sql`.
3. **Round-13 tooling blockers** — CLI upgrade, `psql` install, Docker daemon, RAM headroom — remain as separate prerequisites.
4. **Empty migration file** (`20260929204930_remote_schema.sql`, 0 bytes) — intent still to confirm.

## 11. Final classification

**DOCUMENTATION REVISION COMPLETE — TECHNICAL VALIDATION PENDING.**

The four documents are now aligned on the Option-A-via-C initialization strategy and are internally consistent, with all P1–P5 decisions, STOP conditions, and authorization boundaries preserved. Scratch initialization behavior still requires a controlled, separately authorized technical test before the strategy can be relied upon. This classification does **not** mean scratch preparation is ready.

## 12. Operation confirmation (all NO)

| Question | Answer |
|---|---|
| SQL execution | **NO** |
| Database contact | **NO** |
| Docker/Supabase/PostgreSQL startup | **NO** |
| Backup or restoration | **NO** |
| Fixture/signup account creation | **NO** |
| Hosted project access | **NO** |
| Credential/secret access | **NO** |
| Configuration or migration file modification | **NO** |
| Application source or tooling modification | **NO** |
| Git operations | **NO** |
| Changes outside the four authorized files | **NO** |

The only files changed are the four authorized documentation/manifest files; the only additional file written is this report. No scratch directory was created, no services started, and no database operation was performed.
