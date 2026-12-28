# Shared instruction layer — owner review requests

**Current-contact precedence (2026-12-27):** Kath and Cha now handle all coding,
including firmware/hardware; see DECISIONS.md OWN-20261227. Ally-specific prompts
and statuses below are historical, not a current review dependency. Preserve
their original attribution; current follow-up belongs with Kath and Cha.

Prepared 2026-10-31; updated 2026-11-01. **Section-level instruction review: PENDING.**
Kath supplied related Ally/Cha responses, preserved in the
[live-batch handoff](../handoff/2026-11-01/running-batch/README.md). These are not
explicit acceptance of these instruction files. No direct owner contact,
signatures, joint adoption or recipient acknowledgment of this layer is implied.

## What this change does

Introduces repository/scoped `AGENTS.md` working rules plus context, architecture,
decision and UI guides drawn from existing local records. It changes no app,
firmware, schema, selected API, deployment permission or task-completion status.
Historical reports retain their bodies and dated claims.

## Ally — copy/paste request

```text
Please review the shared SmartHatch instruction layer, focusing on
docs/instructions/ARDUINO.md, docs/instructions/ARCHITECTURE.md and D01/D05/D06/D41 in docs/instructions/DECISIONS.md.
These are source-grounded drafts, not a claim of your approval.

Check autonomous Uno authority, the selected D41 Uno/ESP32/Wi-Fi route (D01's
HC-05/Android route is historical), selected versus
legacy sketch/source status, clock/recovery evidence, wire-contract boundaries,
safety prerequisites and appropriate local validation commands.

Return ACCEPT / CHANGE / NEEDS EXACT SOURCE for each affected section, with
exact source/revision and replacement text where needed. Cite already answered
items; do not restart architecture/species approval. Do not flash, operate loads,
change firmware behavior or mark physical verification complete for this review.
If your organization PR creates overlapping AGENTS.md guidance, reconcile it
with this draft rather than overwriting either version blindly.
```

## Cha — copy/paste request

```text
Please review the shared SmartHatch instruction layer, focusing on
docs/instructions/BACKEND.md, docs/instructions/ARCHITECTURE.md and D08/D09/R01–R03 in docs/instructions/DECISIONS.md.
These are source-grounded drafts, not a claim of your approval/adoption.

Check backend identity/authorization boundaries, migration safeguards,
result-only versus legacy completion, exact 0.2 version pinning, M08's already
approved status, and the distinction between review evidence and implementation.

Return ACCEPT / CHANGE / NEEDS EXACT SOURCE per section with exact source/revision
and replacement text. If a newer adopted decision register supersedes an item,
identify that exact artifact and affected fields; do not ask for answered approvals
again. Do not deploy, migrate, reset, provision accounts or access production.
Reconcile any overlapping instructions from your organization PR without losing
existing decisions or historical evidence.
```

## Recording responses

| Reviewer | Current status | Exact response/revision | Follow-up |
| --- | --- | --- | --- |
| Ally | Related responses received via Kath; instruction acceptance pending | Nov-1 live-batch handoff: four supplied texts | Match previously uploaded version without disturbing the batch; do not ask who programmed it again. Review instruction sections explicitly. |
| Cha/Mary | Existing-batch proposal received via Kath; instruction acceptance pending | Nov-1 live-batch handoff: Existing_Running_Batch_Reconciliation_Pasted_Text.txt | Proposed registration is not implemented/adopted; review instruction sections explicitly. |

Record real response dates and paths, section-level dispositions and unresolved
conflicts. Update affected guides/register entries only for the actual decision
scope; preserve earlier reports. Owner acceptance of guidance does not authorize
deployment, prove physical safety or complete implementation tasks.
