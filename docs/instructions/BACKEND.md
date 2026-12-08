# Supabase instructions — Cha review draft

**Ownership update, 2026-11-04:** Kath explicitly accepted future Supabase backend
and Flutter development responsibility so Cha can focus on the paper. See
`docs/handoff/2026-11-04/backend-responsibility-acceptance.md`. Earlier draft-review
status below is historical, not a requirement for Cha to approve all future work.
Preserve her contributions. Operational authorization remains separately scoped.

Status: source-grounded working safeguards; **Cha's review is pending**.
Cha/Mary is identified as one person in the latest local 0.2 delta review.
Read `docs/instructions/GLOBAL.md`, `docs/instructions/DECISIONS.md`, `docs/instructions/ARCHITECTURE.md` and
`docs/instructions/INSTRUCTION_REVIEW.md`.

- Preserve Supabase CLI layout and migration names, order and historical bytes.
  Do not rename/reorder/rewrite migrations for organization. Functional schema
  changes require separate scope and review, not this documentation task.
- Local migration SQL is not evidence of deployed schema, grants, RLS or RPC
  behavior. Validate actual authorized scope before making deployment claims.
- Never expose `.env`, tokens, privileged keys or user data. No service-role
  secrets in Flutter/firmware/handoff material. Single-installation scope is not
  authorization by itself; anonymous startup does not prove security acceptance.
- Keep intended controller/device/batch/source identity and actor/uploader roles
  distinct. A global latest-reading query or fresh receipt does not prove active-
  batch provenance or acquisition freshness. Do not choose new numeric thresholds.
- Selected telemetry route (D41, 2026-12-03): supplied Uno -> UART -> ESP32 ->
  Wi-Fi -> Supabase supersedes D01's HC-05/Android bridge; Bluetooth is not a
  requirement for this path. Cha's SEC-06 batch-scoped ingestion work (migration
  `20261204000000_sec06_batch_scoped_sensor_readings.sql`, Edge Function
  `supabase/functions/sensor-ingest/index.ts`, reading query/UI changes) is
  written locally only: not applied to TEST/MAIN, not deployed, and not executed
  as function/database tests. Open items: per-device credentials, atomic
  authorization+nonce+insert, current-reading selection, executable ingest tests,
  and unagreed freshness rules. Reviews: `docs/hardware/2026-12-05-cha-ally-alignment-review.md`
  and `docs/hardware/2026-12-06-follow-up-for-cha-and-ally.md`.
- Read `docs/handoff/2026-11-01/running-batch/README.md`: Kath reports the
  standalone Arduino batch (programmed by Ally) **completed 2026-11-18, 4 of 10
  eggs hatched** (owner-reported, received 2026-12-07); app/RTC/Bluetooth
  integration was never physically verified. Cha's reconciliation text is a
  proposal, not an implemented registration API. No second Start, duplicate row,
  automatic settings sync, completion or guard release is authorized to make
  app/cloud records catch up.
- Preserve original operator species/count/start text, timezone/precision and
  provenance independently of controller-confirmed evidence and later entry/
  receipt times. Do not cast legacy identities into proposed UUIDs or infer an
  original manifest from current state. Any read-only cloud lookup or eventual
  registration write requires its own scoped authorization.
- Read `docs/review-evidence/manual-result-02-2026-10-31/RESPONSE.md` before using
  older 0.1 summaries. M08 is already approved; do not ask again. Exact version/
  discriminator, canonical core and immutable receipt rules cannot be silently
  converted between candidates. Review acceptance is not formal adoption or API deployment.
- Proposed result-only handling must not be conflated with legacy completion:
  no physical command, Stop prerequisite, automatic Completed/end_date update,
  Active-guard release or retained-controller-evidence release follows from S4's
  result-only receipt. Implement nothing under this documentation task.
- Retain historical fixtures/logs and label actual verification boundaries.
  Mock/reference tests do not establish transactions, authorization or concurrency.
- Do not deploy, push migrations, reset databases, provision accounts or run
  production/Auth/RLS/RPC/endpoint operations without separately explicit scope.
- Prefer safe static/local checks for organizational work. Report commands and
  failures/NOT RUN accurately; do not install missing dependencies just to turn
  an attributed package test result into a claimed local pass.

Cha should review/correct this draft and cite existing answers rather than
repeating reviews or implying adoption/implementation that has not occurred.
