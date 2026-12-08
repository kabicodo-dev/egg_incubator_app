# Stage B — new backup, restore rehearsal, and restore-based rollback

**Status:** LOCAL REVIEW DRAFT — NOT APPROVED, NOT EXECUTED.
Target for everything below: main `suopuhgtwyqkpupzvdng` ("egg incubator").
Nothing in this document authorizes a hosted write. It defines the gate that must
be satisfied *before* `01_STAGE_C_SCHEMA.sql` may run.

Evidence anchors used here:
`PRODUCTION_READONLY_SNAPSHOT_20261207.json`,
`PRODUCTION_READONLY_COUNTS_AND_ACLS_20261207.json` (both read-only, 2026-12-07),
and Cha's plan §0 / §6 Stage B.

---

## 1. Why the 2026-11-27 backup must never be restored over MAIN

| Fact | 2026-11-27 logical backup | MAIN today (2026-12-07 evidence) |
| --- | --- | --- |
| `incubator_sessions` id 4 | **present** (Chicken, 6 eggs, 5 hatched, 2026-10-31) | **absent** (removed 2026-12-07 by owner-run statement) |
| `incubator_sessions` id 5 | absent | **present** (Chicken, 6 eggs, 4 hatched, 2026-10-26 → 2026-11-18, Completed) |
| SEC-06 tables | absent | present (empty) |
| Legacy policy set | older permissive set | current permissive set |

Restoring it would resurrect the deleted test artifact, destroy the protected
batch record, and undo the 2026-12-07 correction. Treat that file as
**historical evidence only**. It is not a restore point for this change under any
circumstance, including "quick recovery" during an incident.

---

## 2. Take a NEW backup immediately before execution

Order matters: Stage A evidence freeze → **Stage B backup + rehearsal** → Stage C
SQL → Stage D claim. The backup must be taken after the evidence freeze and
before the first write, in the same approved window.

### 2.1 What the backup must contain

1. **Public schema DDL and data** for all eight tables, including the 40 legacy
   `sensor_readings` rows and the single `active_settings` row
   (`session_id` is NULL before Stage C).
2. **Catalog state that SQL-level restore does not reproduce by itself:**
   policies, table/column/sequence ACLs, default privileges, functions and their
   ACLs, triggers, indexes (with predicates and validity), constraints, sequence
   current values, owners.
3. **`supabase_migrations.schema_migrations`** (currently 0 rows — record that,
   do not "fix" it).
4. **Auth identities and bindings** through the platform-supported protected
   backup/PITR mechanism. A `public`-schema dump is **not** an Auth backup:
   `auth.users`, identities, and verified-email state must be recoverable by the
   provider's own mechanism.
5. **Role/membership metadata** needed to reproduce grants.

Not required, and must not be committed or pasted into chat: row-level PII,
emails, tokens, connection strings, `.env`, CLI link metadata, privileged keys.

### 2.2 Method

Use whichever of these is actually available on the project plan; do not assume a
free-plan snapshot exists:

- provider PITR/snapshot (preferred if enabled), **or**
- a logical dump taken with a protected credential supplied out-of-band.

Rules:
- Never put credentials in command arguments, shell history, or logs.
- Record: timestamp (UTC), project ref, method, tool version, operator, artifact
  SHA-256, encryption method, storage location class, custodian.
- Encrypt at rest; restricted access list.
- Share hashes and aggregate counts in shared documents — never dump content.

**-- DECISION REQUIRED:** which backup mechanism is authorized and actually
available on this plan (PITR/snapshot vs. logical dump). If neither is available,
Stage C is BLOCKED — do not proceed.

**-- DECISION REQUIRED:** custodian identity and storage/access policy for the
artifacts. Named individuals only; no shared drive without an access list.

**-- DECISION REQUIRED:** retention period for the new backup and for the
post-change catalog snapshot. Do not default to "forever" or "30 days" without an
owner decision.

---

## 3. Verify the backup is restorable — **HARD GATE**

A backup that has never been restored is a hypothesis. The 2026-11-27 rehearsal
was blocked by insufficient memory; that is still an open blocker, not a waiver.

### 3.1 Environment

Restore into a **separately authorized, isolated** target:
- never MAIN, never the historical `smarthatch-test` project as a scratch area;
- outbound email/SMTP, cron jobs, webhooks and Edge invocations disabled;
- no real client, APK, ESP32 or hardware access;
- if a local PostgreSQL 17 cluster is used, bind only to loopback and destroy it
  afterwards. Do not copy real rows into the synthetic developer fixture.

### 3.2 Acceptance checks on the restored copy

Run `03_VERIFY_READONLY.sql` there (it is read-only), then confirm:

| Check | Expected |
| --- | --- |
| Table/column parity | 8 public tables; columns match the snapshot |
| Identity/sequence positions | `incubator_sessions.id` next value consistent with max(id)=5; no reset |
| Protected batch | id 5 exactly `Chicken / 6 / 4 / Completed / 2026-10-26 / 2026-11-18` |
| Deleted artifact | id 4 **absent** |
| Row counts | sessions 1, settings 1, presets 3, legacy readings 40, SEC-06 tables 0 |
| Policies/indexes/functions | identical names and definitions to the pre-change snapshot |
| ACLs | identical table/column/sequence grants, including the permissive set (it is the pre-change state) |
| Auth | the owner account resolves to exactly one verified, non-anonymous user |
| App smoke read (read-only) | presets and sessions queries return the same rows as before |
| Restore duration | measured, recorded |

Measure and record RTO/RPO for this restore.

**-- DECISION REQUIRED:** accepted RTO/RPO for this project (Cha D12). Do not
invent minutes.

**If any check fails, or the restore cannot be performed (memory, plan limits,
missing tooling): STOP. Stage C does not run.**

---

## 4. Retention and custody

- Keep the pre-change backup until the change is accepted **and** a post-change
  backup exists and has itself been verified.
- Keep the post-change catalog snapshot (objects/policies/grants/function ACLs)
  permanently with the change record; it is the comparison baseline for
  `03_VERIFY_READONLY.sql`.
- Retention expiry is a decision (§2.2), not an assumption.
- Custody transfers are recorded (who, when, artifact hash).
- Never delete the 2026-11-27 file: it is the only copy of the pre-correction
  state for audit, even though it must never be restored.

---

## 5. Restore-based rollback (exact procedure)

Use this only when a forward fix is not possible. Restoring discards any writes
made after the backup; that is the point, and also the danger.

1. **Stop the writes.** Quiesce clients (the app's read-only group-testing build,
   the website) and confirm no privileged integration or Edge Function is
   writing. Do not touch hardware — a database restore is never a Stop command.
2. **Freeze evidence.** Record current row counts, batch 5 facts, and the
   catalog snapshot *before* restoring, so post-backup writes can be enumerated.
3. **Verify the artifact.** Re-check SHA-256 against the recorded value, and
   re-confirm it is the **new** pre-change backup (§1 applies).
4. **Restore** per the provider's protected procedure (or into a new isolated
   instance and repoint, if in-place restore is not supported).
5. **Reconcile.** Compare step 2 evidence with the restored state. Any write that
   happened after the backup and must survive has to be re-applied deliberately
   under a separate review — never automatically.
6. **Verify the restored state** with `03_VERIFY_READONLY.sql`. Expect the
   *pre-change* results: the permissive policies and the `USING (true)` reads come
   back, Start/settings functions are absent, `active_settings.session_id` is
   absent. That is correct for a rollback and must not be described as a secure
   state.
7. **Keep clients gated** until the owner accepts the restored state. Record the
   incident and the artifact used.

Explicitly forbidden as "rollback":

- Re-running `20260929070513_remote_schema.sql` or any `remote_schema` snapshot.
- Re-opening broad grants or `USING (true)` policies as a quick fix.
- Deleting the SHARE-01/SEC-06 rows, or the owner column, to "reset" state.
- Reversing a real completion to `Active` to free the one-active slot.
- Restoring the 2026-11-27 file.
- Treating a database restore, a `Completed` status, or a policy change as a
  physical Stop.

---

## 6. Gate checklist (all must be YES before `01_STAGE_C_SCHEMA.sql`)

- [ ] Target verified as `suopuhgtwyqkpupzvdng` ("egg incubator") in the dashboard.
- [ ] New backup taken, encrypted, hashed, custody recorded (§2).
- [ ] Backup restored into an isolated target and all §3.2 checks passed.
- [ ] RTO/RPO recorded and accepted.
- [ ] Post-backup write window confirmed empty (no client/integration writes).
- [ ] Owner written go-ahead for Stage C exists, naming the reviewed hash from
      `README.md`.
- [ ] Rollback path (forward fix vs. restore) chosen in advance.

Any box unchecked: **BLOCKED**.
