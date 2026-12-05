# ROUND-47 — MAIN Backup and Recovery Readiness Verification
## Establishing actual backup/recovery posture before any future architectural change

Date: 2026-11-27 · Round: 47 · Type: read-only investigation + documentation
Target: **MAIN** — project `egg incubator`, ref `suopuhgtwyqkpupzvdng`
TEST: **not accessed** (only visible in the account-level project listing; no TEST-specific operation performed)
Status: **INVESTIGATION COMPLETE — MAIN HAS NO PLATFORM BACKUP AND PITR IS DISABLED**

---

## 1. Executive Summary

Using the officially supported Management API via the authenticated Supabase CLI:

- MAIN's **physical-backup list is empty** (`backups: []`) — there is currently **no platform backup** to restore from.
- **PITR is disabled** (`pitr_enabled: false`).
- The WAL-G backup infrastructure is enabled (`walg_enabled: true`) but no backup has been retained.
- The plan/tier is **not exposed** by the CLI (`projects list` / `orgs list` lack a plan field), so it is **UNVERIFIED**.
- The locally documented component-based backup procedure (`08_backup_and_recovery.md`) has **never been executed**, and a restore has **never been rehearsed**.

**Bottom line:** MAIN currently has **no verified recovery path via the platform**, and the documented logical-backup procedure is untested and blocked by missing local tooling. This must be resolved before any future architectural or data-affecting change.

The already-applied metadata-only changes (C-4, B2, inert-grant cleanup) do **not** require a platform backup for rollback — each has a verified exact `GRANT` inverse.

---

## 2. MAIN Plan and Backup Findings

| Item | Finding | Evidence / observation |
|---|---|---|
| Project | `egg incubator`, `suopuhgtwyqkpupzvdng`, region `ap-southeast-2`, status `ACTIVE_HEALTHY` | `supabase projects list` (2026-11-27) |
| Plan / tier | **UNVERIFIED** — not returned by `projects list` or `orgs list` | CLI does not expose tier |
| WAL-G (physical backup) infrastructure | **Enabled** (`walg_enabled: true`) | `supabase backups list` |
| Physical backups retained | **None** (`backups: []`) | `supabase backups list` |
| Latest backup timestamp | **NONE** (empty list) | `supabase backups list` |
| Automated backups included | **Not available** (no backups listed) | — |

**Interpretation:** `walg_enabled` indicates the infrastructure is present, but `backups: []` means **no restorable backup currently exists**. (This is consistent with a free-tier-style configuration, but the tier itself is not asserted here — only the absence of backups is verified.)

---

## 3. PITR Findings

| Item | Finding |
|---|---|
| PITR available (infrastructure) | `pitr_enabled` field present |
| PITR **enabled** | **NO** (`pitr_enabled: false`) |
| PITR restore command | `supabase backups restore` exists (NOT executed) |
| Retention period | N/A (PITR disabled, no backups) |

**Conclusion:** point-in-time recovery is **not active** for MAIN.

---

## 4. Latest Backup Evidence and Timestamp

**None.** The Management API returns an empty `backups` array and empty `physical_backup_data`. There is no backup timestamp to record.

---

## 5. Existing Procedure Assessment

The task referenced `supabase/drafts/08_backup_and_recovery.md`, but the actual file is:

- **`supabase/drafts/db-v1-machine-centric/08_backup_and_recovery.md`** (the only backup/recovery doc in the repository).

Key facts from that document:

| Aspect | Status |
|---|---|
| Procedure type | Component-based logical backup: `roles.sql` (`--role-only`), `schema.sql`, `data.sql` (`--use-copy --data-only --schema public`), plus `supabase_migrations` history |
| Explicitly stated execution status | **"No backup has been created or restored"** — never executed |
| Restore rehearsal | **Not performed**; restore target is a local scratch stack |
| Prerequisites | Docker running, `psql` on PATH, CLI ≥ v3.0.0 |
| Local tooling (observed) | CLI **v2.118.0** (< v3), `psql` **absent** (per earlier rounds), Docker status unverified |
| Platform backup capability | Documented (Pro 7 / Team 14 / Enterprise 30 days; free tier advised to export; PITR is paid add-on) — cited from official docs |

**Assessment:** the procedure is **DOCUMENTED BUT NOT TESTED**, and its prerequisites are **not currently met** in this environment.

---

## 6. Recovery Readiness Gaps

1. **No platform backup exists** (`backups: []`) — the platform restore path is unusable today.
2. **PITR is off** — no point-in-time recovery.
3. **No logical backup has been taken** — the documented procedure has never run.
4. **No restore rehearsal** has occurred.
5. **Tooling gap** — `psql` absent and CLI is below the version the procedure requires.
6. **Plan/tier unknown** — cannot confirm whether daily backups are even provisioned.

---

## 7. Minimum Safe Requirements for a Future Restore Rehearsal

Before any architectural or data-affecting change (e.g., B4 ownership work), all of the following should be satisfied:

1. **Create a verified backup** (separate authorization): either
   - a component-based logical dump (`supabase db dump` roles/schema/data + migration history) with SHA-256 and PII-gate per `08_backup_and_recovery.md`, **or**
   - upgrade the plan / enable PITR so a platform backup exists.
2. **Verify tooling**: `psql` installed, Docker available, CLI ≥ v3.0.0.
3. **Rehearse restore** into a disposable scratch stack and confirm schema/data integrity.
4. **Document the restore runbook** identifying MAIN specifically, including downtime implications for the live Flutter app.

Each step requires **separate authorization** (backup creation and restore are write operations).

---

## 8. Recommended Next Action Before Nov 29, 2026

**Establish a verified MAIN backup now** — it is the single highest-value prerequisite and the only item that currently blocks safe future work.

Specifically:
1. **Authorize and take a component-based logical backup** of MAIN (schema + public data + roles snapshot + migration history), storing it outside the repository with SHA-256 verification.
2. **Confirm the plan tier** via the Supabase Dashboard (the CLI does not expose it), and enable daily backups or PITR if available.
3. **Defer** all architectural changes (B4/B5) until a verified backup exists.
4. The metadata-only changes already applied (C-4, B2, inert-grant cleanup) have exact `GRANT` rollbacks and do **not** block on this.

**No backup creation, export, restore, or plan change was performed this round** (all are write operations outside this authorization).

---

## 9. Risk Classification

| Item | Classification |
|---|---|
| Plan / tier | **UNVERIFIED** |
| Automated / physical backups | **NOT AVAILABLE** (`backups: []`) |
| PITR | **NOT ENABLED** (`pitr_enabled: false`) |
| Latest backup timestamp | **NOT AVAILABLE** (none) |
| Component-based logical backup procedure | **DOCUMENTED BUT NOT TESTED** |
| Restore capability | **DOCUMENTED BUT NOT TESTED** |
| Recovery rehearsal / backup creation / restore | **REQUIRES SEPARATE AUTHORIZATION** |

---

## 10. Evidence Sources and Observation Dates

| Source | Observation |
|---|---|
| `supabase projects list --output json` | 2026-11-27 — project metadata (region, status, engine); no plan field |
| `supabase orgs list --output json` | 2026-11-27 — org names; no tier field |
| `supabase backups list --project-ref suopuhgtwyqkpupzvdng` | 2026-11-27 — `walg_enabled=true`, `pitr_enabled=false`, `backups=[]` |
| `supabase/drafts/db-v1-machine-centric/08_backup_and_recovery.md` | documentation (dates to the machine-centric package, ~2026-11) |

---

## 11. Operation-Boundary Confirmation

**Explicit confirmation:** only read-only Management API queries (`projects list`, `orgs list`, `backups list`) and local documentation review were performed. No backup was created, exported, or restored; no project/plan setting, schema, data, grant, policy, role, or credential was changed.

- MAIN: read-only Management API queries only · TEST: **not accessed**
- Backup / export / restore / clone: **NONE**
- Plan / project setting change: **NONE**
- SQL write / DDL / GRANT / REVOKE: **NONE**
- App / firmware / config / credential change: **NONE**
- Deployment / hardware / Git: **NONE**
- Files written: **only this report**

**STOP** — investigation complete. No changes were made. Awaiting authorization before any backup creation or further work.
