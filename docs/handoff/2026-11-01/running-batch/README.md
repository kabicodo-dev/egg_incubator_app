# Existing running batch — context correction and received responses

Recorded: 2026-11-01 (documentation date, **not** the incubation start date).
This records Kath's statements and supplied responses. No controller, app,
database or equipment operation was performed to prepare this record.

> **Update 2026-12-07:** Kath reports this batch **started 26 October 2026
> and completed on 18 November 2026, hatching 4 of 6 eggs** (owner-reported;
> not independently verified). The incubator is now **off** after batch
> completion. Recorded in the production History table (`incubator_sessions`,
> row id 5) on 2026-12-07 with Kath's explicit approval; the pre-existing test
> row (id 4) was untouched. The batch is no longer running, so
> running-batch physical protections below are historical for this batch.
> Record-integrity rules (no replayed Start, duplicate registration or invented
> evidence) and hardware safety prerequisites remain unchanged.

## Current operating context — attributed to Kath

- Eggs are already incubating under the standalone Arduino controller.
- **Ally programmed the Arduino.** Do not ask who the programmer was again or
  imply that the controller was never programmed.
- Kath reports Ally said automatic temperature, humidity and turning were working.
  This is an attributed operational report, not a new independent physical test.
- The app is unfinished and has not been connected to the occupied incubator.
- RTC and Bluetooth modules have not been physically tested, per Kath.
- Species/count, original start/timezone, upload date and exact source-to-running-
  image match are not established by this handoff. Do not fill them from defaults
  or treat this record's date as the batch start.

## Supplied attachments — originals preserved

Kath attributes the existing-running-batch text to Cha and the other four files
to Ally. These are received text responses, not newly reproduced test evidence.

| Attachment | Attribution and scope |
| --- | --- |
| [Existing running batch reconciliation](received/Existing_Running_Batch_Reconciliation_Pasted_Text.txt) | Cha: proposed logical mapping and non-disruptive reconciliation; no complete approved registration API and no writes/commands performed |
| [Batch checklist](received/Batch.txt) | Ally: requested evidence and precautions; a checklist is not proof every item was answered |
| [Automatic temperature / running-batch assessment](received/Automatic-Temperature.txt) | Ally: source/candidate findings and unresolved running-image/physical evidence |
| [Arduino folder reorganization](received/Arduino-folder-reorganize.txt) | Ally's branch organization report; attributed compile/host checks and uncommitted/untracked changes, not a merge or physical test |
| [Firmware/source response](received/Ally-Allysandra01-firmwaresourc.txt) | Ally's Q01–Q13 source/design review; exact revisions, proposed changes, open items and a separate commit request |

The copies were checked byte-for-byte against the supplied files in Downloads
when recorded. Preserve their bodies, including statements qualified below.
Paths in those responses may belong to another branch; do not assume the
referenced artifacts are already in this checkout or that a PR has merged.

## Correct interpretation of "not flashed"

Ally's supplied review records say the reviewed artifact/session has no recorded
flash/upload and no physical test was performed in that scope. Kath separately
confirms that Ally previously programmed the operating Arduino.

**Do not infer "the live board was never programmed" or "the programmer is
unknown" from the review's NOT FLASHED status.** Also do not assume that prior
programming proves the candidate HEX is the running image. The narrow unresolved
question is which previously uploaded version is running and whether the
candidate findings apply to it. Use Ally's existing recollection/upload/source
records; do not reconnect, reset or reflash the live controller to answer it.

The automatic-temperature response's statement equating an unconnected app with
absence of any batch identity/start timestamp is not established for an unknown
running image. Original controller identity, manual start evidence and app
connection history are separate facts. Missing repository evidence is not proof
that the operator has no contemporaneous record.

## Consequences for app/backend work

- Treat this as the **same already-running SmartHatch batch**, not transferred-
  egg onboarding and not a new Start. Do not replay Start/create a duplicate to
  obtain an app/cloud record. Absence of a record does not mean incubation failed.
- Cha's existing-batch registration/reconciliation is a proposal, not an
  implemented/adopted operation. Review evidence first; any cloud inspection,
  registration write or hardware observation needs separately scoped authorization.
- Preserve operator-reported species/original eggs set/start text, reporter,
  timezone/precision and evidence separately from controller-confirmed identity/
  Start, source acquisition, phone receipt, cloud receipt and record-entry time.
- Unknown remains unknown. Do not convert date-only reports to midnight UTC,
  derive original Start from app launch/reconnect, or show a verified day from
  operator-only evidence. Estimated-day display needs separate review.
- Current Running observation alone cannot reconstruct an original transition/
  manifest. A later case/reference ID must not impersonate an original device ID.
- Proposed reconciliation outcomes are matched existing session, unmapped batch
  or conflict needing adjudication; none automatically starts, completes,
  overwrites settings, deletes records or releases the Active guard.

## Firmware and safety boundaries

The received candidate review describes timing/turning/recovery limitations,
software-only temperature cutoff on the control sensor, no implemented STOP,
and source defects involving batch state. Record these as candidate findings
pending applicability to the actual running image, **not new operating settings
or instructions to patch the occupied controller**. Proposed STOP/expiry/auth/
retention/freshness changes are not implemented or jointly adopted by receipt.

Do not upload, reset, power-cycle, rewire, attach untested modules, open USB/
Bluetooth/serial or send commands on this batch as part of AI development/review.
Even read-only application logic does not rule out connection-triggered reset.
Do not suggest a supposedly safe tap or physical isolation as a verified procedure;
actual monitoring/intervention and electrical/incubation concerns need the
responsible hardware owner and appropriate qualified guidance. This precaution
is not certification that leaving equipment unchanged is safe in all circumstances.

No safety clearance or physical-test PASS is inferred from an ongoing batch,
source inspection, host compile/test result or the operator report. Conversely,
the lack of a documented PASS is not evidence that the reported incubation did
not happen. Record observations, interruptions and independent measurements
where safely available without inventing instruments or test results.

## Scope of receipt and outstanding review

These responses were supplied by Kath; the assistant has not contacted either
owner. They are not section-by-section acceptance of the shared `AGENTS.md`
drafts. The architecture and species approvals are not reopened. Ally's separately
requested git commit is not authorized by this documentation update. No commit,
push, merge, formal contract adoption, schema/API implementation or external
delivery is performed here.
