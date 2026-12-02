# Shared-access security review — NOT DEPLOYABLE

- `original_20261203090000_shared_access_hardening.sql`: withdrawn, unsafe
  unapplied candidate, preserved byte-for-byte (Git blob
  `3c57f459ec039ff7c0300fd7d7113ee78b173da7`). **Do not execute.**
- `containment.sql`: local-only review candidate after the historical base schema.
  Removes client writes and shared RPC execution; restores verified scoped reads
  only. Settings/readings remain unavailable because their batch scope is absent.
  This deliberately disables intended product flows rather than guessing decisions.

The existing base shared-access migration remains historical and unchanged.
Neither it nor this draft is safe to deploy as an end-to-end feature.
No claims/backfill, transfer, row deletion, lifecycle changes or hardware actions.

## Repeatable disposable SQL harness

From repository root:

```powershell
node --test test/backend/shared_access_review_static_test.mjs
node --check test/backend/shared_access_local_sql.mjs
node test/backend/shared_access_local_sql.mjs --run-disposable-local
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

Pre-commit static tests are not SQL execution. Further feature-level transaction,
concurrency, invitation, result correction/approval and hosted tests are blocked
pending decisions, implementation and separate authorization.

## Rollback boundary

The containment draft is transactional; any error before COMMIT rolls it back.
The harness deletes its own disposable database/container. There is deliberately
no hosted "rollback" that reopens broad grants or deletes history. A future
authorized cutover needs catalog/ACL/policy/function snapshots, data backup,
restore rehearsal and a reviewed restricted-access recovery plan.
