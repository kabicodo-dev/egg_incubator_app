# V2 group-testing — backend SQL draft (Stage C/D) + backup/restore runbook

> ## STATUS: LOCAL REVIEW DRAFT — NOT APPROVED — NOT EXECUTABLE AS-IS
>
> Nothing in this directory has been executed against any hosted project. No
> migration was applied, no policy or grant was changed, no account was created,
> no batch was created or claimed, no Edge Function was deployed, no firmware was
> flashed, and no git push was made. `01` and `02` each begin with a mechanical
> gate that refuses to run unless an authorized operator sets a session variable
> **and** the target project matches `suopuhgtwyqkpupzvdng`. Those gates are not
> an approval record.

Base branch: `work/main-rollout-plan-20261206`.
Target: MAIN / production `suopuhgtwyqkpupzvdng` ("egg incubator").
Never: `smarthatch-test` (`zbwntspdecngnicllwlw`), local review databases, or any
other project.

---

## 1. Files

| File | Purpose | Statements |
| --- | --- | --- |
| `01_STAGE_C_SCHEMA.sql` | One reconciled schema change: guards, owner column, SHARE-01 tables/helpers/triggers/RPCs, per-batch settings, RLS + ACL reconciliation, SEC-05 revocation, SEC-06 policy reconciliation, completion bound, postconditions | **133** |
| `02_BATCH5_CLAIM.sql` | One-time attribution of completed batch 5 to the resolved verified owner account | **8** |
| `03_VERIFY_READONLY.sql` | Post-change read-only verification; single go/no-go result set | **17** |
| `04_BACKUP_RESTORE_PLAN.md` | New-backup gate, restore rehearsal (HARD GATE), custody/retention, restore-based rollback | — |
| `README.md` | This file | — |

**Total SQL statements: 158** (01 + 02 + 03).

Counting method: remove `--` line comments, remove dollar-quoted bodies
(`$fn$ … $fn$`, `$guard$ … $guard$`, etc.) and string literals, then count each
top-level `;` once. A `DO` block or a function body is therefore one statement.
`BEGIN`/`COMMIT` and the two `SET LOCAL` lines are included.

---

## 2. Target-bound hashes

Method (repo convention, reused from
`supabase/drafts/main-rollout-review/assemble.mjs`): SHA-256 over the file's UTF-8
text with CRLF normalized to LF. The bundle is the three normalized files joined
with a single `\n`, in the order 01, 02, 03.

| Artifact | Bytes | SHA-256 |
| --- | --- | --- |
| `01_STAGE_C_SCHEMA.sql` | 76,159 | `6433e6f0c7995c1dfa875326e4d9331a7e13f70274ad3f521ddc343b2e21e14d` |
| `02_BATCH5_CLAIM.sql` | 12,477 | `1c609d46f60b5bc3bb69c7be4dfcdf3e9a31bfe32989a49ab74ed6ab04e91fc0` |
| `03_VERIFY_READONLY.sql` | 18,476 | `c67cc0e17573ec873f3e8b809391747ec4b098d360cc44495c7667a60c188f40` |
| **Bundle 01+02+03** | 107,114 | `77ac9e533d810f00f73978c6feb49e0b1bf5090eae1e92385138978899c22b74` |

Reproduce (from this directory):

```powershell
node -e "const fs=require('fs'),c=require('crypto');const n=t=>t.replaceAll('\r\n','\n');const h=t=>c.createHash('sha256').update(t,'utf8').digest('hex');for(const f of ['01_STAGE_C_SCHEMA.sql','02_BATCH5_CLAIM.sql','03_VERIFY_READONLY.sql']){const t=n(fs.readFileSync(f,'utf8'));console.log(f,h(t),Buffer.byteLength(t));}"
```

Any edit invalidates these hashes and requires regeneration, a fresh review and a
new owner go-ahead. A hash match proves byte identity only; it does not prove
correctness for a target whose catalog has drifted.

---

## 3. Ordered stages

| Stage | Action | Gate |
| --- | --- | --- |
| A | Evidence freeze | Read-only catalog check + row counts + batch facts + owner account resolution (redacted). **Already partly available**: the two coordinator snapshots dated 2026-12-07 |
| B | New backup + restore rehearsal | **HARD GATE** — see `04_BACKUP_RESTORE_PLAN.md`. The 2026-11-27 backup must never be restored |
| C | `01_STAGE_C_SCHEMA.sql` | One transaction, stop on error, no automatic retry |
| D | `02_BATCH5_CLAIM.sql` | After C; owner must be resolved and verified |
| E | Read-only app smoke test | Owner sees batch 5; a second verified account sees nothing |
| F | Invitation / access E2E | Invitee must already have a verified account with the exact email |
| G+ | Start/settings/firmware/ingest | Out of scope here; see §5 |

Stages C and D are separate transactions on purpose: if the claim fails, the
schema change is not re-run and vice versa.

---

## 4. Pre-change facts (measured, 2026-12-07)

These are the conditions the draft is written against. They are also why a
"second account isolation" test would **fail on production today**:

- `incubator_sessions` SELECT/INSERT/UPDATE are permitted to role `public` with
  `USING (true)` / `WITH CHECK (true)` (`Anyone can read sessions`,
  `Anyone can insert sessions`, `Only complete active sessions`). **Every
  authenticated client can read every batch**, and any holder of the public
  client key can insert an `Active` session.
- `active_settings` INSERT/SELECT/UPDATE are permitted to `public`
  (`USING (true)`), and `anon`/`authenticated` hold INSERT and UPDATE grants.
  Global targets are client-writable today.
- `sensor_readings` retains `Anyone can insert sensor readings` and `anon` still
  holds INSERT (40 legacy rows; `authenticated` INSERT was already revoked).
- SEC-06 read policies are `*_select_authenticated USING (true)`. For
  `incubation_sensor_readings`, `authenticated` holds SELECT on all columns, so
  any authenticated request — including an anonymous sign-in — can read any
  reading row. For `trusted_devices` and `device_batch_links`, `authenticated`
  holds **no** table or column grant at all, so those two `USING (true)` policies
  are currently inert (`has_table_privilege` probe = false). They are still
  dropped and replaced for policy hygiene.
- 0 public functions, 0 user triggers, empty migration ledger, batch 4 absent,
  batch 5 present and unchanged, `active_settings` is still the global singleton.

---

## 5. What will still fail after Stage C

Stage C is a security and access-scope change, not a working Start path. After it:

1. **Start stays disabled.** No `start_incubation` / `update_incubation_settings`
   function is installed by this draft (see the decision marker in `01` §12), and
   client INSERT on `incubator_sessions` is revoked. There is no cloud→device
   command transport.
2. **No device can upload.** SEC-05 closes the legacy anon INSERT path, so the
   supplied ESP32's direct-to-`sensor_readings` post stops working. `sensor-ingest`
   is not deployed and the atomic ingest RPC does not exist.
3. **SEC-06 readings will be empty.** `trusted_devices`, `device_batch_links`,
   `incubation_sensor_readings` and `ingest_nonces` all hold 0 rows and nothing in
   this stage writes them. Live monitoring must show "no reading received".
4. **Invitations are in-app only.** No email/SMTP/push delivery exists. An invitee
   sees the invitation only after signing in with a **verified** account using the
   **exact** invited email; acceptance requires that match. Nothing is sent to an
   address without an account.
5. **Provisional results need an Active batch.** Batch 5 is `Completed`, so a
   monitor cannot submit a provisional result for it (`shared_submit_result`
   rejects non-Active batches for monitors, and the count trigger rejects a result
   on a non-Active batch). That E2E needs an Active batch on TEST or a separately
   approved Active batch on MAIN — this stage creates neither.
6. **Owner settings are read-only.** `active_settings` rows are batch-scoped and
   readable, but no client write path and no settings UI call exists.
7. **Owner's result on a completed batch is rejected**, not silently stored: the
   reviewed approval trigger raises `invalid_state`.

---

## 6. Intentionally excluded

- `start_requests` / durable Start outbox, `hardware_events` / state reports,
  physical-incubator identity (`incubator_id`) and its one-active-per-incubator
  index, per-device credential/signing tables, the atomic ingest RPC, the
  `sensor-ingest` deployment. All are Stage D+ and blocked on open decisions
  (Cha plan D1/D4/D6/D7 and the safety items D9).
- A second workspace/batch/reading/monitor table set. Stage C reuses
  `incubator_sessions` + `incubation_*` + SEC-06 only.
- Any batch creation, Start, id-4 row, sequence reset, data backfill, owner
  auto-assignment, legacy settings linkage, or data deletion.
- `incubator_presets` visibility narrowing (reference data, no client write).
  That belongs to the D31 anonymous-bootstrap removal, not this change.
- The reviewed `protect_completed_incubator_session` freeze trigger from
  `20261202120000_legacy_write_guards.sql`. Its "Completed rows are immutable,
  including privileged maintenance" rule is a separate candidate with its own
  review; only the completion **count bound** is installed here.
- Replaying `20260929070513_remote_schema.sql`, the archived
  `original_20261203090000_shared_access_hardening.sql`, or `supabase db push`
  (the hosted ledger is empty, so a push would replay superseded candidates).

---

## 7. What changed versus Cha's plan (evidence-backed)

| Cha plan / design claim | Found in the bytes / catalog | Effect on this draft |
| --- | --- | --- |
| SHARE-01 "drops the global one-active index and replaces it with a per-owner index" (§3.0.2, Appendix A.1) | The reviewed `20261107120000_shared_incubation_access.sql` contains **no** `DROP INDEX`, no unique per-owner index; it only adds a non-unique `incubator_sessions_owner_idx` | The global guard is **kept** (and asserted). The per-owner guard is reconstructed explicitly and flagged for confirmation, because its TEST definition was not in the reviewed bytes |
| Owner-lock trigger blocks a naive rollback of batch 5 (§3.2) | No ownership-lock trigger exists in SHARE-01; the per-batch migration defines `incubator_sessions_lock_owner()` but never attaches it; Stage C installs none | `02` documents the correct constraint set instead: client roles cannot write `owner_user_id`, and a naive null-out would desync `incubation_ownership` |
| `incubation_claim_legacy_session(5, uuid)` is the claim path (§3.2) | That reviewed function also updates `active_settings.owner_user_id`, a SEC-01 column MAIN does not have | `02` performs the attribution directly under operator assertions and installs no client-callable claim RPC |
| Production SEC-06 `USING (true)` policies affect all three tables equally | Only `incubation_sensor_readings` grants `authenticated` SELECT; the other two tables grant nothing to clients | All three names are dropped anyway; the draft does not claim a live read exposure that the ACLs do not support |
| `active_settings` permissive policies | Confirmed exactly: six policies, `public`/`authenticated`, `true` predicates | Dropped by exact name before scoped replacements |
| "authenticated INSERT was revoked manually" on `sensor_readings` | Confirmed: `anon` still holds INSERT, `authenticated` does not | SEC-05 revocation targets `anon` (and repeats both) |

Also recorded as Errata/notes:
- The reviewed SEC-06 comment describing nonce dedup as "exactly-once delivery"
  is inaccurate for the current non-atomic Edge Function. No executable object in
  this draft depends on that claim.
- `shared_list_access` never returned the field the app parses
  (`active_monitor_count`); the app silently fell back to counting the visible
  members. Stage C returns `monitor_count` (active + unexpired pending),
  `active_monitor_count`, and `pending_invite_count`, and expires stale pending
  rows before counting for the owner.

---

## 8. Every `DECISION REQUIRED` marker

Run `Select-String -Path *.sql, *.md -Pattern 'DECISION REQUIRED'` to re-list.
Current set:

`01_STAGE_C_SCHEMA.sql`
1. §1 — confirm the reconstructed per-owner index name/definition matches TEST.
2. §6 — whether to add `active_settings.owner_user_id` (SEC-01) later.
3. §7.1 — confirm no released APK build starts a batch by inserting a session
   directly (basis for revoking client INSERT). If one does, retire it first.
4. §7.1 — confirm no released build writes `active_settings` global targets.
5. §7.5 — whether to close anon/public SELECT on the 40-row legacy archive now.
6. §8 — Cha D13: accept that SEC-05 stops the supplied ESP32 upload now.
7. §11 — whether an unaccepted invitee may see batch species/status/dates.
8. §12 — whether stage C installs the per-batch Start/settings RPC pair at all.

`02_BATCH5_CLAIM.sql`
9. §Header — which correction path applies if the wrong owner is claimed
   (restore vs. a reviewed forward correction).

`04_BACKUP_RESTORE_PLAN.md`
10. §2.2 — authorized backup mechanism and actual availability (PITR vs. dump).
11. §2.2 — custodian identity and storage/access policy.
12. §2.2 — retention period for the new backup / catalog snapshot.
13. §3.2 — accepted RTO/RPO.

No thresholds, freshness windows, timeouts, keys, ranges or approvals were
invented. Lock/statement timeouts reuse the reviewed `5s`/`60s` convention.

---

## 9. Approvals needed before anything runs

1. **Owner written go-ahead** (Kath, backend responsibility accepted 2026-11-04)
   naming the bundle hash in §2 and the exact target `suopuhgtwyqkpupzvdng`.
2. **Protected backup + restore rehearsal evidence** accepted (Stage B), with
   custodian, retention and RTO/RPO recorded.
3. **Answers to the 13 decision markers** above, or explicit deferral of any item
   that is not required for this stage (each deferral is a scope change).
4. **Confirmation that no released APK build depends on client INSERT into
   `incubator_sessions` or client writes to `active_settings`.**
5. **Coordinator's protected full metadata reconciliation** against the dated
   snapshots, including default privileges, role memberships, sequence state and
   routine ACLs (the snapshots are role-filtered).
6. **Separate approval for Stage D** after Stage C and the read-only verification
   pass — the claim is its own write, not part of the schema change.
7. **Explicit acknowledgement** of the "what will still fail after Stage C" list
   in §5, so the group test is not presented as a complete integration.

---

## 10. Local verification of this draft

| Check | Result |
| --- | --- |
| Statement count / hashing script (Node v22) | Ran; counts and hashes above |
| Byte-identical re-read of the reviewed migrations and git objects | Done (SHARE-01, single-active, containment, batch_access, workspace_read, access_history_read, per-batch settings, SEC-05, SEC-06) |
| SQL execution rehearsal (PGlite/native PostgreSQL) | **NOT RUN.** This draft was not applied to any database, local or hosted. A synthetic-fixture rehearsal is required before Stage C is considered executable |
| Hosted read-only check of this draft's assumptions | Not performed by this lane; it relies on the coordinator's 2026-12-07 snapshots |
| Android/app behavior | NOT RUN |

A draft that has not been rehearsed is not a tested change. Treat the absence of a
local apply rehearsal as another blocker alongside Stage B.
