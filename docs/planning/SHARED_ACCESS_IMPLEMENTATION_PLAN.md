# Shared Incubation Access — implementation plan and review gates

> Historical implementation plan. As of 2026-12-02 the live execution index is
> [CONSOLIDATED_BACKLOG.md](CONSOLIDATED_BACKLOG.md). D33–D36 supersede the
> test-target/hosted-execution directions below: main target identified, old
> launcher retained, no more hosted activity now. Unchecked gates remain open;
> this retained plan is not permission to execute its old dashboard steps.

Coordinator: primary session. Contract:
[approved v0.2](../contracts/SmartHatch_Shared_Incubator_Access_AGREEMENT_v0.2.md).
Target: `smarthatch-test` only. No hardware/firmware work.

## Workstreams and file ownership

| Stream | Owns | Must not touch |
| --- | --- | --- |
| **S1 — Database** | one new file `supabase/migrations/20261107120000_shared_incubation_access.sql` | app code, existing migrations, git |
| **S2 — Dart service/models** | `lib/models/shared_incubation_access_models.dart`, `lib/services/shared_incubation_access_service.dart`, `test/shared_incubation_access_service_test.dart` | screens, existing services, main/app |
| **S3 — Owner UI** (coordinator, next) | new files under `lib/screens/shared_access/`, `lib/widgets/shared_access/` | existing screens unless a minimal injection point is agreed |
| **S4 — Monitor UI** (coordinator, next) | monitor banner + provisional result entry, new files | owner UI files, existing batch screens |

Rules for every stream:

1. Create new files only; no edits to unlocked files.
2. No git operations, no database connections, no secrets.
3. Report actual command output; NOT RUN is acceptable, invented PASS is not.
4. Coordinator reviews against the contract before accepting a stream.

## Review gate (coordinator acceptance checklist)

- [ ] Roles match §2.1: monitor = view + provisional result only.
- [ ] Result lifecycle matches §3: pending → owner approve (Completed) / return.
- [ ] Server enforces everything the UI hides (§8); UI is not the boundary.
- [ ] Monitor scope limited to invited incubations (§4).
- [ ] Invitation: 7 days, verified email required, max 5 active monitors (§5).
- [ ] Notifications persistent with approve/disapprove actions (§6).
- [ ] No firmware/serial/Bluetooth change.
- [ ] No production project touched.
- [ ] Tests exist for negative paths (stranger, revoked, unverified, 6th monitor).

## Blocking dependency

Applying the migration requires either:

- **Kath** running the SQL in the `smarthatch-test` dashboard SQL editor, or
- a separately authorized CLI/DB connection.

This session holds only a publishable client key, which cannot create tables or
policies. Until the migration is applied, service and UI code cannot be verified
end-to-end against the test project; only local/model tests are possible.

## Out of scope for this implementation

Bluetooth readings delivery, account-scoped migration of existing queries,
anonymous-startup removal, custom SMTP, push notifications, ownership transfer.
