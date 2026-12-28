# Shared-access security review — NOT DEPLOYABLE

- `access_history_read.sql`: apply after `workspace_read.sql` in the disposable
  review only. D42 owner-only, sanitized persisted audit projection; raw audit
  reads are revoked. Exact [v1 RPC and notification string-ID contract](../../../docs/contracts/SmartHatch_Access_History_Read_v1_LOCAL_REVIEW.md).
  The WASM runner exercises its SQL assertions; this is not concurrency evidence.

- `original_20261203090000_shared_access_hardening.sql`: withdrawn, unsafe
  unapplied candidate, preserved byte-for-byte (Git blob
  `3c57f459ec039ff7c0300fd7d7113ee78b173da7`). **Do not execute.**
- `containment.sql`: local-only review candidate after the historical base schema.
  Removes client writes and shared RPC execution; restores verified scoped reads
  only. Settings/readings remain unavailable because their batch scope is absent.
  This deliberately disables intended product flows rather than guessing decisions.
- `batch_access.sql`: subsequent **local review subset**, applied after containment.
  Implements the 2026-12-02 approved batch-specific settings and five reserved
  pending/active slots, plus six hardened mutation RPCs. New batch tables avoid
  assigning legacy global settings/readings. Owner approval completes the legacy
  cloud record, not physical Stop. Coordinator follow-up also repairs three
  verified/scoped access-list/inbox/state RPCs. Telemetry ingestion remains
  disabled. No new batch creation, ownership assignment or completed-result
  correction API is enabled.

The existing base shared-access migration remains historical and unchanged.
Neither it nor this draft is safe to deploy as an end-to-end feature.
No claims/backfill, transfer, row deletion or hardware actions. The batch-access
draft models the already-approved SHARE-01 cloud lifecycle; containment alone
performs no lifecycle mutations.

## Repeatable disposable SQL harness

From repository root:

```powershell
node --test test/backend/shared_access_review_static_test.mjs
node --check test/backend/shared_access_local_sql.mjs
node test/backend/shared_access_local_sql.mjs --run-disposable-local
node test/backend/shared_access_local_sql.mjs --run-disposable-local --batch-access
```

The SQL runner requires an **already installed local Docker engine and already
cached `postgres:17` image**. It refuses remote contexts/overrides and extra
arguments; never installs, pulls, exposes a port or invokes Supabase. It creates
a uniquely named, network-disabled disposable container and removes only that
container and its volumes afterward. Missing tools/image produce **BLOCKED**.
Synthetic Auth helpers test SQL authorization, not hosted JWT verification.

Order: minimal synthetic legacy fixture -> historical base migration -> synthetic
seed -> containment -> SQL/RLS assertions. No `remote_schema` snapshot or archived
hardening is replayed. SQL failure stops immediately. SQL assertions cover
table/column/sequence grants, RPC denial, owner/monitor/stranger/anonymous/unverified
visibility, revoked membership, owner-spoof UPDATE, cascade deletion, settings/
telemetry write rejection and unchanged history/Active guard.

The optional `--batch-access` run then applies `batch_access.sql` and executes
`test/backend/sql/shared_access_batch_assertions.sql`, followed by multi-connection
cap/submission/approval races in `test/backend/shared_access_concurrency.mjs`.
Tests include FKs, no backfill, retained legacy rows, scoped batch reads, owner
settings save, monitor denial, expiry notification/audit, identity checks for every
enabled RPC, quantity bounds, returned-result preservation, owner approval,
immutable ownership/final results, and unknown ownership retention.
The single-active index is retained; cloud completion removes its row from the
Active predicate without any physical command. New synthetic batches used by
concurrency tests exist only in the disposable fixture.

Pre-commit static tests are not SQL execution. Further feature-level transaction,
concurrency, invitation and result approval tests are supplied but execution
is BLOCKED without local tooling. Completed-result correction and hosted
verification remain separate implementation/authorization work.

### Portable and WASM alternatives

With separately reviewed PostgreSQL 17 binaries, the native runner creates a new
unique temporary cluster, binds only `127.0.0.1` on an ephemeral port, clears
inherited `PG*` routing configuration and stops its own server in `finally`.
It accepts no existing database/connection URL and installs no system service.
It runs the same sequential assertions and independent-connection races.

```powershell
node test/backend/shared_access_native_sql.mjs --run-disposable-local --bin <reviewed-local-bin-directory>
```

The EDB binary download is currently **BLOCKED** by network failures. A smaller
separately integrity-verified `@electric-sql/pglite@0.3.14` temporary runtime
provides **supplemental sequential PostgreSQL 17.5 WASM checks**:

```powershell
node test/backend/shared_access_wasm_sql.mjs --run-disposable-local --runtime <reviewed-local-package-directory>
```

This creates a fresh in-memory database. It does not install an app dependency,
accept a remote URL, open a server or execute independent concurrent connections.
The coordinator's sequential fixture/grants/RLS/behavior run passed on
2026-12-03; concurrency and hosted verification remain **NOT RUN**. Integrity and
scope are recorded in the linked backend alignment review.

## Rollback boundary

The containment draft is transactional; any error before COMMIT rolls it back.
The harness deletes its own disposable database/container. There is deliberately
no hosted "rollback" that reopens broad grants or deletes history. A future
authorized cutover needs catalog/ACL/policy/function snapshots, data backup,
restore rehearsal and a reviewed restricted-access recovery plan.
