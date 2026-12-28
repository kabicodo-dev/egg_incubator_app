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
| `01_STAGE_C_SCHEMA.sql` | One reconciled schema change: guards, owner column, SHARE-01 tables/helpers/triggers/RPCs, per-batch settings, RLS + ACL reconciliation, SEC-05 revocation, SEC-06 policy reconciliation, completion bound, postconditions | **134** |
| `02_BATCH5_CLAIM.sql` | One-time attribution of completed batch 5 to the resolved verified owner account | **8** |
| `03_VERIFY_READONLY.sql` | Post-change read-only verification; single go/no-go result set | **17** |
| `04_BACKUP_RESTORE_PLAN.md` | New-backup gate, restore rehearsal (HARD GATE), custody/retention, restore-based rollback | — |
| `README.md` | This file | — |

**Total SQL statements: 159** (01 + 02 + 03).

Counting method: remove `--` line comments, remove dollar-quoted bodies
(`$fn$ … $fn$`, `$guard$ … $guard$`, etc.) and string literals, then count each
top-level `;` once. A `DO` block or a function body is therefore one statement.
`BEGIN`/`COMMIT` and the two `SET LOCAL` lines are included.

---

## 2. Target-bound hashes

> **These hashes supersede every earlier hash published for this directory.**
> The previous set (`01` `6433e6f0…`, `02` `1c609d46…`, `03` `c67cc0e1…`, bundle
> `77ac9e53…`) describes the revision that the 2026-12-07 rehearsal executed and
> found D1–D7 in. Do not approve, quote or execute those bytes; they are kept
> only as the rehearsal's input record.

Method (repo convention, reused from
`supabase/drafts/main-rollout-review/assemble.mjs`): SHA-256 over the file's UTF-8
text with CRLF normalized to LF. The bundle is the three normalized files joined
with a single `\n`, in the order 01, 02, 03.

| Artifact | Bytes | SHA-256 |
| --- | --- | --- |
| `01_STAGE_C_SCHEMA.sql` | 85,576 | `d58bcbce5559026c8ea01a8f9d68424111b9e450d9cd0d55b0e029367df18883` |
| `02_BATCH5_CLAIM.sql` | 13,586 | `f66615316e653d1502978f8c024602df786accc70189a98deb268e569b9595d1` |
| `03_VERIFY_READONLY.sql` | 23,379 | `f84eb724bb5d5f2d6331e49c8b03e84b8fbb389fb063d031a4bdc28896ede44d` |
| **Bundle 01+02+03** | 122,543 | `459861a7f4fdd76339f531614b3005cdf7d295b34a557523ce16769c20e90ae1` |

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

### Execution gates (mechanical interlocks, not approvals)

Both SQL stages refuse to run unless the operator sets these session settings in
the executing session, in addition to the target check:

| Setting | Used by | Meaning |
| --- | --- | --- |
| `smarthatch.target_ref` | 01, 02 | must equal `suopuhgtwyqkpupzvdng` |
| `smarthatch.stage_c_execution_approved` | 01 | must equal `yes` |
| `smarthatch.batch5_claim_approved` | 02 | must equal `yes` |
| `smarthatch.owner_email` | 02 | the recorded owner address, supplied by the operator (D5: no address is stored in the file) |

Setting them is not an approval and confers no authority. `02` refuses with
`owner_email_not_set` if the address is missing, and with
`owner_email_invalid` if it is not a single plain address.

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
6. **Owner settings are read-only and the legacy global row is not readable.**
   `active_settings` gains `session_id` and a unique per-batch index, and the only
   SELECT policy requires `session_id is not null AND incubation_can_read(...)`.
   The single legacy row has `session_id = NULL` and is deliberately never linked
   to batch 5, so after Stage C **no client role can read it** — it is retained
   in place as an archived operator/service-role record, not a readable settings
   source. Consequence: the legacy reader that does
   `.from('active_settings').select('id').limit(1)` returns nothing and its
   INSERT fallback is denied, so the settings screen shows defaults/unavailable
   until a batch-scoped settings path exists. Batch 5's preserved
   `incubator_sessions.temperature` value is untouched. (Rehearsal D3.)
7. **Owner's result on a completed batch is rejected**, not silently stored: the
   reviewed approval trigger raises `invalid_state`.
8. **The monitor access list no longer carries the owner's UUID.** `D6`: the
   projection returns `owner_user_id` only to the owner and adds
   `owner_user_id_redacted`. `lib/services/shared_incubation_access_service.dart`
   currently throws when `owner_user_id` is empty, so that parser must accept the
   redacted form before the monitor screen is released against this schema.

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
2. §2 — **D2** account-deletion policy (`RESTRICT` on ownership/result provenance
   vs. full `SET NULL`/cascade). Consequences of both are stated in the marker.
3. §6 — whether to add `active_settings.owner_user_id` (SEC-01) later.
4. §7.1 — confirm no released APK build starts a batch by inserting a session
   directly (basis for revoking client INSERT). If one does, retire it first.
5. §7.1 — confirm no released build writes `active_settings` global targets.
6. §7.5 — whether to close anon/public SELECT on the 40-row legacy archive now.
7. §8 — Cha D13: accept that SEC-05 stops the supplied ESP32 upload now.
8. §9 — the one-active-device index is stricter than the reviewed SEC-06 pair;
   confirm the contract change.
9. §11 — whether an unaccepted invitee may see batch species/status/dates.
10. §12 — whether stage C installs the per-batch Start/settings RPC pair at all.

`02_BATCH5_CLAIM.sql`
11. §Header — which correction path applies if the wrong owner is claimed
    (restore vs. a reviewed forward correction).

`04_BACKUP_RESTORE_PLAN.md`
12. §2.2 — authorized backup mechanism and actual availability (PITR vs. dump).
13. §2.2 — custodian identity and storage/access policy.
14. §2.2 — retention period for the new backup / catalog snapshot.
15. §3.2 — accepted RTO/RPO.

No thresholds, freshness windows, timeouts, keys, ranges or approvals were
invented. Lock/statement timeouts reuse the reviewed `5s`/`60s` convention.

---

## 9. Approvals needed before anything runs

1. **Owner written go-ahead** (Kath, backend responsibility accepted 2026-11-04)
   naming the bundle hash in §2 and the exact target `suopuhgtwyqkpupzvdng`.
2. **Protected backup + restore rehearsal evidence** accepted (Stage B), with
   custodian, retention and RTO/RPO recorded.
3. **Answers to the 15 decision markers** above, or explicit deferral of any item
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
| SQL execution rehearsal (PGlite/native PostgreSQL) | **RUN against the superseded revision** (see `## Rehearsal`), which found D1–D7. **NOT yet re-run on these fixed bytes.** |
| Hosted read-only check of this draft's assumptions | Not performed by this lane; it relies on the coordinator's 2026-12-07 snapshots |
| Android/app behavior | NOT RUN |

A draft that has not been rehearsed is not a tested change. The rehearsal below
proves the previous revision executed; it does not certify this one.

---

## Rehearsal

An independent, offline, synthetic rehearsal (`SQL_REHEARSAL_REPORT_2026-12-07.md`)
executed the previous revision of `01`/`02`/`03` against a hand-reconstructed
catalog. Nothing was run against a hosted project.

| Item | Result |
| --- | --- |
| Engines | PGlite **0.6.2 / PostgreSQL 19.0** (primary) and PGlite **0.3.14 / PostgreSQL 17.5** (closest local analogue to production 17.11) |
| Stage C | **PASS** — 133/133 statements, one transaction, expected notices only |
| Stage D | **PASS** — 8/8 statements, pre/postflight notices as documented |
| Verification | **25/25** go/no-go rows `true` |
| Second application (same database) | **safe no-op** — §0 takes the re-run branch, the claim updates 0 rows and inserts nothing, 03 still 25/25 |
| Refusal paths | `novars`, `wrongtarget`, `drift`, `wrongowner` all refused with the documented messages |
| Byte identity | Every published hash and the 133/8/17 counts were reproduced before execution |
| Defects found | **D1–D7**, all applied in this revision (below) |

### What the fixes changed

| ID | Change |
| --- | --- |
| D1 | The readings sequence is no longer named literally. §0 resolves it with `pg_get_serial_sequence`, refuses when the table has rows but no resolvable sequence, and reports which branch it took; §9 grants on whatever sequence exists (or skips with a notice). No mid-transaction surprise at statement 111. |
| D2 | Delete actions are explicit instead of inherited `NO ACTION`: `RESTRICT` on ownership and result provenance, `SET NULL` on invitation/audit links (`invited_by` is now nullable). The trade-off and the alternative are a decision marker. |
| D3 | Documentation corrected to the actual behaviour: the legacy `active_settings` row stays archived, unlinked and **not client-readable**; README §5 item 6 now says so and explains the settings-screen consequence. |
| D4 | `03` §2.2 comment corrected to 15 rows, with the arithmetic (9 + 6). |
| D5 | The owner email is gone from the file. `02` reads `smarthatch.owner_email` in all three blocks and refuses with `owner_email_not_set` / `owner_email_invalid`. |
| D6 | `shared_list_access` returns `owner_user_id` only to the owner, plus `owner_user_id_redacted`; `03` check 27 asserts the guard at source level. |
| D7 | Read-all detection no longer tests the literal `'true'`. `01` §13 and `03` check 6 normalise predicates (casts, whitespace, parentheses) and reject known trivially-true spellings, and both now assert the **exact** post-change policy inventory (13 entries) so an added or renamed policy cannot pass. |

### Remaining rehearsal gaps (unchanged, and why the pass is not certification)

- **Reconstructed schema, not a dump.** Defaults, sequence ACLs, object
  ownership, `ALTER DEFAULT PRIVILEGES`, role memberships and extensions were not
  captured; the rebuild matches the snapshots' own counts (28 constraints / 20
  indexes / 16 policies) but is not proof of catalog equality.
- **No lock-contention modelling.** One connection, no concurrent sessions: the
  `5s` lock timeout and the `SHARE`/`ACCESS EXCLUSIVE` DDL were uncontended. A
  long production transaction can still abort Stage C.
- **No 17.11 instance.** 17.5 is the closest local analogue; nothing in the
  draft is version-gated, but the patch-level difference is unmeasured.
- **No PostgREST/GoTrue layer.** Policies were exercised with `SET ROLE` plus JWT
  GUCs, not the HTTP/JWT path.
- **The rehearsal's own backup test is not a restore point.** The captured export
  contains no `auth.users` rows, so a restore cannot sign anyone in and Stage D
  cannot run against it. Stage B remains unmet (see
  `04_BACKUP_RESTORE_PLAN.md`).

**These fixed bytes still need the same harness re-run before Stage C is called
"tested".** The rehearsal report's own verdict says so, and the hashes in §2 have
changed since it ran.
