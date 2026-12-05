# ROUND-48.1 — Role Export Security Precheck
## Determining whether `supabase db dump --role-only` is credential-safe

Date: 2026-11-27 · Round: 48.1 · Type: read-only investigation (no dump/export)
Target: **MAIN** — project `egg incubator`, ref `suopuhgtwyqkpupzvdng`
TEST: **not accessed**
Status: **UNSAFE/UNVERIFIED — OMIT ROLE EXPORT**

---

## 1. Executive Summary

The installed Supabase CLI (`db dump --role-only`) **does not provide a password-exclusion option**, and `--role-only` maps to a cluster-roles dump (`pg_dumpall --roles-only`), which — per PostgreSQL's documented behavior — emits `CREATE ROLE ... PASSWORD '<verifier>'` for every role that has a password. On Supabase, the privileged platform roles (`postgres`, `authenticator`, `supabase_admin`) carry passwords, so their **password verifiers (hashes) would be included** in a `--role-only` export.

Because no exclusion flag exists and the exact installed-binary output cannot be confirmed without executing it (which this round forbids, and which could itself expose a connection string), the role-only export is classified **UNSAFE/UNVERIFIED** and must be **omitted**.

**Recommendation:** replace the `--role-only` dump with a **read-only metadata snapshot** of `pg_roles` (non-secret columns only) and `pg_auth_members`. This captures all role identity/membership information needed for evidence and reconciliation, and **cannot** contain passwords (password verifiers live in `pg_authid.rolpassword`, which is superuser-only and **not** exposed by `pg_roles`).

---

## 2. Installed CLI Version

| Item | Value |
|---|---|
| Supabase CLI | **2.118.0** |
| Command | `supabase db dump` |
| Relevant flags | `--role-only` ("Dumps only cluster roles"), `--dry-run` ("Prints the pg_dump script that would be executed"), `--data-only`, `--use-copy`, `--schema`, `--exclude`, `--file`, `--password` |

Obtained from `supabase db dump --help` (this round). **No `--no-password` / `--exclude-passwords` flag exists.**

---

## 3. Exact Role-Only Command Behavior

- The installed CLI exposes `--role-only` with the description **"Dumps only cluster roles."**
- This is the CLI's wrapper for **`pg_dumpall --roles-only`** (the only PostgreSQL facility that dumps "cluster roles"). This mapping is confirmed by the CLI reference cited in `supabase/drafts/db-v1-machine-centric/08_backup_and_recovery.md` §1 and is standard CLI behavior.
- There is **no** password-exclusion mechanism in the flag set.

**Consequence:** `pg_dumpall --roles-only` emits `CREATE ROLE` statements that include a `PASSWORD` clause for any role whose `rolpassword` is set — i.e., it reproduces the stored **password verifier/hash** (md5 or SCRAM), not plaintext, but still replayable credential material.

---

## 4. Password / Credential Exposure Assessment

| Role (typical Supabase) | Has password? | Appears in `--role-only`? |
|---|---|---|
| `postgres` | **yes** (database password) | **yes — `PASSWORD '<verifier>'`** |
| `authenticator` | **yes** (platform-managed) | **yes** |
| `supabase_admin` | **yes** (platform-managed) | **yes** |
| `anon` / `authenticated` / `service_role` | no (NOLOGIN, role-switch targets) | no (no PASSWORD clause) |
| `cli_login_postgres` | temp role | likely not present |

**Assessment:** a `--role-only` dump would contain the password verifiers of at least `postgres`, `authenticator`, and `supabase_admin`. These verifiers are credential material (they can be replayed to authenticate), so including them in a backup package is a real security exposure. **The CLI provides no flag to exclude them.**

Confidence: the absence of an exclusion flag is **VERIFIED** (help output). The password-inclusion behavior is **strongly established** from PostgreSQL `pg_dumpall` semantics and the CLI's documented mapping, but the installed binary's exact output was **not executed** — hence "UNVERIFIED" rather than "confirmed" for the exact bytes.

---

## 5. Dry-Run Safety Assessment

- `--dry-run` is described as "Prints the pg_dump script that would be executed" — print-only by documentation.
- **Not run in this round**, because:
  1. The task prohibits running an uncertain command, and
  2. a dry-run could print a connection string containing the database password (credential exposure), which must never appear in a report.

The print-only nature is documented, but the command was **not** executed, so its runtime behavior (e.g., whether it still contacts the pooler or prints a password-bearing connection string) remains **unverified**.

---

## 6. Safe Alternatives

### Option A — Read-only metadata snapshot (RECOMMENDED)

Capture role identity and memberships using **only non-secret `pg_roles` columns** and `pg_auth_members`:

```sql
-- Role attributes (no password material; rolpassword lives in pg_authid, not pg_roles)
SELECT rolname, rolsuper, rolinherit, rolcreaterole, rolcreatedb,
       rolcanlogin, rolreplication, rolbypassrls, rolconnlimit
FROM pg_roles
WHERE rolname IN ('anon','authenticated','service_role','postgres','authenticator','supabase_admin')
ORDER BY rolname;

-- Memberships
SELECT g.rolname AS member, m.rolname AS role, a.admin_option
FROM pg_auth_members a
JOIN pg_roles g ON g.oid = a.member
JOIN pg_roles m ON m.oid = a.roleid
ORDER BY g.rolname, m.rolname;
```

**Credential-safety guarantee:** `pg_roles` does **not** expose `rolpassword` (that column is in `pg_authid`, readable only by superuser, and is not part of `pg_roles`). The snapshot therefore cannot contain passwords. It captures exactly what Round-48 needs for evidence (role names, flags, membership edges) and matches `08_backup_and_recovery.md` §5b.

### Option B — `--role-only` dump

**REJECTED.** It carries password verifiers and has no exclusion flag (§4).

### Option C — Other alternatives

None identified that offer both completeness and a verifiable password-exclusion guarantee.

---

## 7. Recommendation for Round 48 Backup Scope

Amend the Round-48 backup scope as follows:

1. **Remove** the `--role-only` (`roles.sql`) component from the planned dump.
2. **Add** the Option A read-only metadata snapshot (two queries above) as the role-identity evidence artifact.
3. Keep the schema + public-data + migration-history components unchanged (they do not touch `auth` or password material).

This preserves full recoverability evidence without exporting any credential.

---

## 8. Exact Commands Proposed for a Future, Separately Authorized Backup

### Roles — read-only snapshot (instead of `--role-only`)

```sql
SELECT rolname, rolsuper, rolinherit, rolcreaterole, rolcreatedb,
       rolcanlogin, rolreplication, rolbypassrls, rolconnlimit
FROM pg_roles
WHERE rolname IN ('anon','authenticated','service_role','postgres','authenticator','supabase_admin')
ORDER BY rolname;

SELECT g.rolname AS member, m.rolname AS role, a.admin_option
FROM pg_auth_members a
JOIN pg_roles g ON g.oid = a.member
JOIN pg_roles m ON m.oid = a.roleid
ORDER BY g.rolname, m.rolname;
```

### Schema / data / migration history — WITHOUT `--role-only`

(Per `08_backup_and_recovery.md` §2, using `--linked`/`--project-ref suopuhgtwyqkpupzvdng`; Docker must be running.)

```text
db dump --linked -f schema.sql
db dump --linked --schema supabase_migrations -f history_schema.sql
db dump --linked --use-copy --data-only --schema public -f data.sql
db dump --linked --schema supabase_migrations --data-only -f history_data.sql
```

**Note:** these are stated for reference only. They were **not** executed, and no backup command may run without a separate, explicit authorization and a running Docker daemon.

---

## Final Confirmation

- **No database dump or export was executed.**
- **No backup files were created.**
- **No Docker service was started.**
- **No software was installed or upgraded.**
- **No credentials or configuration were changed.**
- **No MAIN database objects or records were modified.**
- **TEST was not accessed.**
- **No application source code was changed.**

Only the `db dump --help` output and documented behavior were inspected. Only this report was written.

**STOP** — awaiting review and separate authorization before any backup execution.
