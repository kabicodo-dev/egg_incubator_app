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

- Backend targets confirmed by Kath: testing = `smarthatch-test`, reference
  `zbwntspdecngnicllwlw`; final/production = **egg incubator** project,
  reference `suopuhgtwyqkpupzvdng` (supplied 2026-12-07). The local `.env`
  points at production, so normal app builds talk to production; `.env.test`
  holds the test URL. Never assume an existing .env belongs to the test project.
  Target identification is not blanket permission for hosted writes/migrations.

- Batch context: Kath reports the standalone Arduino batch **completed
  2026-11-18, hatching 4 of 6 eggs** (owner-reported, received 2026-12-07),
  **programmed by Ally**; the app was never connected and RTC/Bluetooth
  physical tests are pending. Read `docs/handoff/2026-11-01/running-batch/README.md`.
  Do not ask who programmed it again. A review's NOT FLASHED status does not
  negate Ally's prior programming; exact uploaded-version matching is separate.
- The batch is no longer running: running-batch physical protections are
  historical for it, but its record stays protected — no replayed Start,
  duplicate app/cloud batch or invented evidence. Physical connection, reset,
  reflash, power-cycle or module experiment needs separately authorized scope
  and the outstanding safety prerequisites (independent overtemperature
  protection, power-arrangement review). Reconciliation remains proposed;
  preserve reported facts separately from controller-confirmed evidence.
  Existing operation is neither a safety certification nor permission for
  additional interventions.

- Selected design direction (D41, 2026-12-03): supplied Uno -> UART -> ESP32 ->
  Wi-Fi -> authorized Supabase. This supersedes D01's HC-05/Android bridge for
  this implementation; Bluetooth is not a requirement for this telemetry path.
  Existing USB/serial code is not proof of an implemented bridge. Do not restore
  an older ESP8266-first proposal as the selected route. The supplied firmware
  has no app-to-controller Start/settings interface.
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

- Current responsibility (Kath's explicit answer, 2026-12-27): Kath and Cha
  now do all coding, including firmware/hardware work. Coordinate with them,
  not Ally, as current working/approval contacts; no division of work or Cha
  personal acceptance is inferred. See DECISIONS.md OWN-20261227. This supersedes
  older current-owner/paper-only guidance, not Ally's prior programming or
  Cha/Mary's attribution. Shared contracts and separate operational/safety
  authorization remain required; responsibility is not deployment clearance.
- Do not expose `.env`, credentials, tokens or privileged keys. Do not stage
  secrets or request them in handoffs.
- No production database/Auth/RLS/RPC changes, deployment, destructive reset,
  flashing or powered/egg tests without separate explicit authorization.
- Do not discard others' changes or automatically commit/push. Keep moves and
  functional changes separate; update references when moving files.
- Run relevant local checks; report exact commands and results. Say NOT RUN or
  BLOCKED when appropriate. A prior report's PASS is not a new test result.
- Update the decision register when an explicit answer changes a decision:
  record source, scope, status and supersession. Never invent signatures or votes.
- Owner-specific guidance below is a source-grounded review draft until the
  owner reviews it. Review requests are in `docs/instructions/INSTRUCTION_REVIEW.md`.

Commit these instructions with their linked documents when preparing the PR.
Other AI tools may need explicit configuration to read them; chat memory is not
the shared project record.
