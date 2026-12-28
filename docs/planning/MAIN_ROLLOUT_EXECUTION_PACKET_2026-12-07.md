# Main rollout execution packet — 2026-12-07

> **WITHDRAWN FROM EXECUTION — superseded planning boundary, 2026-12-07.**
> This historical packet contains obsolete session-4 references and stale
> production assumptions. Kath confirms id 4 was deleted with approval.
> Preserve existing completed id 5: Chicken, 6 eggs incubated, 4 hatched,
> 26 October–18 November 2026. Never recreate id 4, create a replacement
> historical batch, or send Start for id 5.
> Preparation only is authorized. Reconcile Cha's latest reviewed work,
> fresh read-only production evidence and Ally's unchanged supplied firmware
> in one shared plan before preparing final SQL. No execution approval exists.
> See `V2_DATABASE_APP_PLAN_2026-12-07.md`. Historical text below is retained
> for traceability, NOT as current instructions or verified current facts.

**Status: PREPARED FOR REVIEW. NOT APPROVED. NOT EXECUTED.**

Nothing in this document has been run against the production project. No backup
has been taken, no SQL has been applied, no account or Auth setting has been
changed, and no hosted write of any kind has occurred. This packet exists so
that the owner can give **one informed yes or no**.

---

## 1. What is being requested

Approval to execute a **reviewed, target-bound SQL rollout** on the production
Supabase project *egg incubator*, **after** a protected backup has been taken
and verified. The rollout converts today's wide-open table permissions into
owner/monitor-scoped access rules, adds the account-shared-record backend, and
preserves the existing rows.

By existing, this packet grants nothing. A desired test date is not consent.

---

## 2. Exact target identification

| Field | Value |
|---|---|
| Project ref | `suopuhgtwyqkpupzvdng` |
| Display name | egg incubator |
| Dashboard branch | `main PRODUCTION` |
| Plan | FREE |
| PostgreSQL | 17.11 |
| Database | `postgres`, timezone UTC |
| API URL | `https://suopuhgtwyqkpupzvdng.supabase.co` |

**Wrong-project guard.** Immediately before execution the operator re-verifies
all four identifiers (ref, display name, branch, PG version) in the dashboard and
by a read-only fingerprint query, and compares them against the values above.
Any mismatch aborts. The development project `zbwntspdecngnicllwlw`
(*smarthatch-test*) is **never** a fallback target.

---

## 3. Pre-execution custody (NOT yet done)

No backup exists today. Before any write:

1. **Capture** — full schema (tables, columns, defaults, constraints, indexes,
   policies, grants, sequences), the migration ledger, Auth provider/signup
   settings, and **all rows of all four tables**.
2. **Store** — a single protected artifact **outside this repository**, at a
   path the owner names, with the retention period the owner sets. It must never
   be committed to Git and never contain service-role keys.
3. **Verify the backup is restorable** — a restore rehearsal against a scratch
   database (or at minimum a structural + row-count verification of the
   artifact) before the production write. *A backup that has never been restored
   is not a backup.*
4. **Record** — checksum of the artifact, capture time (UTC), who holds it.

---

## 4. Order of operations (runbook)

Each step has a gate. Any gate failure aborts and triggers §5.

| # | Step | Gate before continuing |
|---|---|---|
| 1 | Re-verify target identity (§2) | ref/name/branch/PG all match |
| 2 | Take + verify backup (§3) | artifact exists, checksum recorded, restore verified |
| 3 | Produce the **target-bound** SQL and hash it | new SHA-256 recorded and **explicitly approved** |
| 4 | Read-only pre-state capture | row counts = settings **1**, presets **3**, sessions **1** (id **4**, Completed), readings **0** |
| 5 | Apply in a single transaction | statement succeeds with no error |
| 6 | Post-state verification | 4 tables / 22 columns unchanged in shape; row counts **identical to step 4**; policies now scoped; client grants narrowed |
| 7 | Smoke-check `anon` and `authenticated` access | an authenticated non-owner sees **no** foreign records; owner sees their own |
| 8 | Record evidence | commands, outputs, timestamps, hashes stored outside the repo |

**Abort criteria:** any identity mismatch, any backup/restore verification
failure, any row count differing from step 4, any unexpected pre-existing
function/trigger/policy, or any statement error.

---

## 5. Rollback

- **Trigger:** any failed gate in §4, or any post-apply smoke check failure.
- **Action:** roll back the transaction if still open; otherwise restore the
  §3 artifact in full and re-run the §4 step-4 counts to confirm the pre-state
  was recovered.
- **"Restore verified" means:** all four tables present with the original 22
  columns, original policies and grants reinstated, row counts back to
  1 / 3 / 1 / 0, and the migration ledger back to 0 rows.

---

## 6. The artifact

| Property | Value |
|---|---|
| Bytes | **64,623** |
| SHA-256 | **`3531432f9f9e4a69a63580e842d02218858b5627ff92c499ec1055da5467e31e`** |
| Base revision | `feb6b7a26e33d9c5cb01aff376a529ab8496e140` |
| Status flag | `LOCAL_REVIEW_ONLY_NOT_HOSTED_APPROVAL` |
| Produced by | `supabase/drafts/main-rollout-review/assemble.mjs --manifest` |

**Important:** this hash is for the **local-review candidate**, whose guarded SQL
is bound to a disposable local schema. It is **not** executable on production
and must never be run there. A separate **target-bound** file will be produced,
hashed, and presented for its own approval at step 3. That approval is a
distinct decision from approving this packet.

---

## 7. Decisions the owner must answer

These are deliberately explicit. Silence is not approval.

1. **Scope of accounts.** Run with an **empty account-only scope** (no accounts
   created or assigned, session id 4 left unowned), or separately authorize
   provisioning and ownership assignment? Ownership must never be inferred from
   the one confirmed account.
2. **Session id 4** (id `4`, status `Completed`, unowned): leave exactly as-is,
   or handle under a separately approved mapping?
3. **Backup custody:** what path, what retention period, who holds it?
4. **Execution window:** when, and who executes?
5. **Auth choices in or out of scope?** Callback / redirect / recovery / email
   sender are currently **deferred** (D38). Note that confirm-email is currently
   **disabled**, so signup itself does not depend on email delivery.
6. **Concurrency evidence:** independent-connection concurrency testing has
   **NOT RUN** (local runtime is sequential-only). Require it first, or accept
   it as a stated residual risk?
7. **The target-bound hash** from step 3 — approve now in principle, or only
   when presented?

---

## 8. Explicitly NOT included in this packet

- Any deployment, merge, push, or branch operation.
- Account provisioning, ownership assignment, or account deletion (the
  anonymous-account deletion remains approved but deferred).
- Auth setting changes, email/callback/redirect/sender selection.
- Hardware operations of any kind, and any contact with the occupied incubator.
- Applying the candidate SQL to production without the step-3 target-bound
  approval.

---

## 9. Evidence appendix

| Evidence | Location |
|---|---|
| Read-only preflight result (executed 2026-12-06, no mutation) | `docs/planning/MAIN_PROJECT_PREFLIGHT_2026-12-06.md` — *in the integration worktree `integration/octopus-20261202-sol`, not this one* |
| Rollout lane review + BLOCKED gates | `supabase/drafts/main-rollout-review/README.md` |
| Manifest and input hashes | `supabase/drafts/main-rollout-review/MANIFEST.json` |
| Cross-platform acceptance protocol | `docs/planning/CROSS_PLATFORM_ACCEPTANCE_2026-12-07.md` — *integration worktree* |

**Preflight facts relied on (verified live, read-only):** 4 tables / 22 columns
with expected types; `start_date` `timestamp without time zone`; 0 public
functions; 0 user triggers; partial unique index
`incubator_sessions_single_active` valid; `auth.users.is_anonymous` present;
migration ledger present with **0 rows**; RLS enabled but **not** forced, with
**12** permissive policies, **34** table grants and **148** column grants to
`anon`/`authenticated`. Row counts: settings 1, presets 3, sessions 1
(id 4, Completed, unowned), readings 0. Auth: signups on, anonymous sign-ins on,
confirm-email off, Email provider on.

### Local verification recorded for this lane

```text
node --test test/backend/main_rollout_review_test.mjs        -> PASS (1/1)
node test/backend/main_rollout_wasm_sql.mjs ...              -> PASS (3 scenarios)
node test/backend/shared_access_wasm_sql.mjs ...             -> PASS (11 steps)
node supabase/drafts/main-rollout-review/assemble.mjs --manifest -> 64,623 bytes
                                                                  3531432f...7e31e
```

These are **local sequential** results on a disposable runtime. They are not
hosted, not concurrent, not JWT-verified and not hardware evidence.

### Honest boundary

Hosted execution, hosted cross-device account acceptance, Auth/JWT/email
behavior, independent-connection concurrency, and hardware telemetry are all
**NOT certified**. The local slice is verified; production behavior is not.
