# SmartHatch shared project instructions

These are repository working rules, not approval of a contract, deployment,
firmware image or physical test. Keep this file short; consult the linked sources.

## Start here

1. Read `docs/instructions/PROJECT_CONTEXT.md` and `docs/instructions/DECISIONS.md` before planning work.
2. Read `docs/instructions/ARCHITECTURE.md` for cross-component changes and
   `docs/instructions/PROJECT_STRUCTURE.md` to locate Flutter code.
3. Read the applicable scoped instructions: `docs/instructions/FLUTTER.md`,
   `docs/instructions/ARDUINO.md`, or `docs/instructions/BACKEND.md`.
4. Check the current branch, git status and actual source. Other checkouts and
   chat histories may differ. Preserve uncommitted and untracked work.

## Before asking a question

- Search `docs/instructions/DECISIONS.md`, its linked sources and relevant newer review
  records. Use `docs/FILE_LOCATIONS.json` to resolve historical document paths.
- Do not reopen a recorded approval because implementation or testing is missing.
- Distinguish decision/approval, formal contract adoption, implementation,
  local/mock verification, integration verification and physical verification.
- When sources conflict, cite their exact paths/revisions and the conflicting
  fields. Ask only the unresolved question; do not restart the entire review.
- A newer document supersedes only what it explicitly changes. Do not treat an
  entire proposal as approved because one section was accepted.

## Project boundaries

- On 2026-12-02 Kath directed that accounts, records and owner/monitor access move
  toward the main project `suopuhgtwyqkpupzvdng`
  (`https://suopuhgtwyqkpupzvdng.supabase.co`), not the old test database.
  See D33–D36 in `DECISIONS.md`. Keep the old isolated test launcher until
  deliberate retirement; never silently repoint it or fall back to `.env`.
  D43 (2026-12-06) reopens only the bounded **read-only main-project preflight**
  for test-APK/backend preparation. No hosted writes/deployment follow; the exact
  rollout/backup/restore/assignment plan still needs separate reviewed approval.
  Anonymous-account deletion is approved but deferred, not executed; Auth-setting
  recommendations are not approved. No migration, transfer or deployment follows.

- Live-batch context: Kath reports eggs already incubating on the standalone
  Arduino, **programmed by Ally**; the app is not connected and RTC/Bluetooth
  physical tests are pending. Read `docs/handoff/2026-11-01/running-batch/README.md`.
  Do not ask who programmed it again. A review's NOT FLASHED status does not
  negate Ally's prior programming; exact uploaded-version matching is separate.
- Protect that existing batch: no development-driven connection, reset, reflash,
  power-cycle, module attachment or command experiment. Do not replay Start or
  create a duplicate app/cloud batch. Reconciliation remains proposed; preserve
  reported facts separately from controller-confirmed evidence. Existing operation
  is neither a safety certification nor permission for additional interventions.

- Selected design direction: autonomous Uno -> HC-05 Classic SPP -> Android
  Flutter bridge -> authorized Supabase. Existing USB code is not proof of an
  implemented Android Bluetooth bridge. Do not restore an older ESP8266-first
  proposal as the selected route.
- Fresh, fertile eggs only for new batches; preserve existing SmartHatch History.
- Chicken-first physical pilot. Duck/Quail software content approval does not
  authorize physical trials. Quail duration is confirmed as 18 days.
- Actual measurements are not targets. Receipt time is not acquisition time.
  Cloud Active, command ACK, current Running and physical load operation are
  different evidence claims. Never fill unknowns with invented success.
- Original confirmed Start and trustworthy elapsed time determine Day N;
  app launch/cloud insertion does not. Do not auto-complete/Stop at species duration.
- Keep simulation visibly separate. Do not promote review fixtures into production.

## Safety, ownership and verification

- Kath owns Flutter/UI and future Supabase backend development following her
  explicit 2026-11-04 acceptance; Cha/Mary's prior backend contributions remain
  attributed and Cha focuses on the paper. Ally owns firmware/hardware.
  See `docs/handoff/2026-11-04/backend-responsibility-acceptance.md`.
  Coordinate shared contracts; responsibility is not deployment authorization.
- Do not expose `.env`, credentials, tokens or privileged keys. Do not stage
  secrets or request them in handoffs.
- No production database/Auth/RLS/RPC changes, deployment, destructive reset,
  flashing or powered/egg tests without separate explicit authorization.
- Do not discard others' changes or automatically commit/push. Keep moves and
  functional changes separate; update references when moving files.
- Run relevant local checks; report exact commands and results. Say NOT RUN or
  BLOCKED when appropriate. A prior report's PASS is not a new test result.
- Use `docs/planning/CONSOLIDATED_BACKLOG.md` for current execution status and
  dependencies; dated task packets remain evidence, not competing live backlogs.
  Ask unresolved user choices rather than deciding them. Do not publish omitted
  concepts, paper or media assets without an approved file manifest.
- Apply D37–D38: pending invitations reserve slots (unexpired pending + accepted
  active maximum five); saved settings are batch-specific, new-batch choices a
  separate draft until establishment. SHARE-01 owner approval means cloud
  Completed, never physical Stop. Self-hosted Supabase JS 2.120.0 is approved
  for local/mock work only; email-return page is deferred, not callback/recovery
  or hosted-redirect approval.
- Update the decision register when an explicit answer changes a decision:
  record source, scope, status and supersession. Never invent signatures or votes.
- Owner-specific guidance below is a source-grounded review draft until the
  owner reviews it. Review requests are in `docs/instructions/INSTRUCTION_REVIEW.md`.

Commit these instructions with their linked documents when preparing the PR.
Other AI tools may need explicit configuration to read them; chat memory is not
the shared project record.
