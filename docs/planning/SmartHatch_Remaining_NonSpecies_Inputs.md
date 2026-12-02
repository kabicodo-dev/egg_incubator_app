# SmartHatch — remaining inputs excluding species approval

**Date:** 2026-10-31  
**Scope:** Document/artifact checklist only. No implementation, external delivery,
contract adoption, production permission or hardware operation is performed.

Species approval is recorded in
[`SmartHatch_Final_Species_Reference.md`](../reference/SmartHatch_Final_Species_Reference.md).
Do not request that approval again. Exact-source transcription is separate.

## 1. Requests, owners and existing work to reuse

Different sections may be delivered in one consolidated packet. These are
required contents, not a demand to create a new document for every row. Where a
final document already exists, provide its exact file/version rather than
repeat the review or recreate the work.

| Needed input | Request from | Exact contents / remaining closure | Already available: do not request again |
|---|---|---|---|
| **Current adopted decision register and selected contract revision** | Mary/Cha as responsible backend/decision-register owners, with Kath and Ally's actual dispositions | Latest `CONTRACT-FREEZE-01_Team_Decisions.md`, DB-02 alignment and exact selected K06 amendment bytes/version; distinguish answered, agreed, adopted, implemented and tested. Preserve per-item decisions instead of using a generic accepted flag. | The Oct-30 focused C-02 review and remaining-decisions proposal, and Oct-31 closure response are in `docs/`. They are reviews/proposals, not proof of formal adoption. |
| **Final common wire contract and matching selected source package** | Ally; Mary/Cha for shared compatibility decisions | One selected catalog + schemas + literal fixtures, exact source/patch/revision, START/STOP/STATUS/recovery semantics, identity encoding, RX/TX/queue bounds and supersession of competing command families. Include newer artifacts only where selected. | Local Git `80971f9` baseline source `3721bce0…`, A-02/A-06 docs, host captures/checkers and 17 checked evidence hashes were found and verified. Do not resend/rebuild them merely for availability. |
| **Approved monitoring/source/batch/time/freshness mapping** | Mary/Cha, with Ally's cadence/clock evidence | Scoped current-reading query; original device/batch/sample attribution; measurement validity and clock provenance; delayed/replayed/wrong-batch handling; approved freshness/skew/cadence policy and independently justified disconnect evidence. Include existing DB-02 §2.5 authorization boundary. | Current global-latest query, receipt-only limitations and UI-state tests are already documented. A fresh receipt is not a fresh measurement. No new numeric threshold is selected here. |
| **Current manual-result API and original-manifest contract** | Mary/Cha; Ally only for controller manifest/admission facts | Selected versioned API, schemas, examples, canonical/hash vectors, original-manifest retrieval/trust, result identity, immutable receipt and lookup/error tuple rules, singleton/idempotency and lifecycle/admission behavior. Supply next candidate implementing the specific review changes, or explicit dispositions. | `docs/Kath-Remaining-Task-Closure-Response-2026-10-31.md` records reviewed 0.1 hashes, 21 Node tests and 41 Dart review assertions. Do not request the same candidate as if never reviewed. These are not a deployed API or durable app implementation. |
| **Approved local storage, enrollment and session/recovery decisions** | Mary/Cha + Kath; Ally for independent controller authority | Confirm supported device floor and reviewed dependency versions, evidence-key/session-secret separation, protected offline access, activation/session/refresh/logout/revocation/replacement rules, original-owner historical grants, transactions and cloud-only retry leases. Name real administrator/support contact. | Existing SQLCipher/secure-storage/API-30 suggestions are concrete candidates in `docs/Kath-Mary-Remaining-Decisions-Proposal-2026-10-30.md` and the Oct-31 response. Do not invent acceptance/native-test results or re-propose them as new findings. |
| **Persistent interruption/inspection acknowledgment contract** | Mary/Cha + Ally | Exact incident identity and source evidence; read/write/readback and authorization path; persistent, idempotent farmer acknowledgment; reconnect/restart/later-incident behavior. Acknowledgment is not evidence that eggs survived or equipment is safe. | Existing inspection controller/widget, store interface and fake tests exist. They do not supply an approved durable backend adapter. |
| **Approved notification/lifecycle behavior** | Kath + Mary/Cha + Ally for source-event meanings | Which verified source faults/disconnection/stale conditions warrant in-app versus Android notifications; channel/permission/lifecycle/dedup/offline behavior and limitations when the phone bridge is away. Explicitly distinguish any remote-push requirement. | In-app reading/warning widgets and mock tests exist. No remote-push or background-delivery guarantee is established. |
| **Intended Android device and permitted test scope** | Kath / designated Android tester; authorized project owner for cloud operations | Device model, Android version/API, ABI and relevant page-size/native compatibility; available test hardware; isolated authorized backend fixtures/test destination; exact allowed operations and recovery plan before integration testing. | Existing desktop/widget/web-fixture tests do not replace Android native, TalkBack, permission, Bluetooth or storage/key testing. Do not send passwords, service-role keys or private credentials. |

## 2. Existing review-linked files needed only if their dependent work resumes

The Oct-31 closure response identifies referenced workqueue artifacts that were
not part of its available input. Request the existing package from **Mary/Cha**:

- `remaining-task-workqueue/tasks/*.md`, particularly the referenced C-08,
  C-02C, C-10, C-11, TEST-02, TEST-09, DB-IMP-01 and INT-IMP-01 task cards.
- `remaining-task-workqueue/planned-test-records.json`, the referenced 102-case
  record.
- The next manual-result schema/fixtures/reference implementation, if those
  files have changed since the reviewed hashed 0.1 package.

These backend/integration task cards are not substitutes for Kath's existing
136-record HTML task definitions, which are already available. Request them
only to establish the exact dependent implementation/test scope.

## 3. Eventual verification evidence: not documents that can be invented now

To finish physical/integration acceptance later, obtain from the responsible
tester/owner when actually performed:

- **Ally / hardware tester:** exact flashed-image/upload identity; actual raw
  captures, source-linked sensor/relay/turner observations and restart/time tests.
- **Qualified electrical reviewer:** attributable clearance with authorized
  scope, prerequisites and supervision. Neither this file nor species approval
  grants electrical clearance.
- **Mary/Cha / backend tester:** authorized positive/negative access, receipt,
  transaction, conflict and recovery results for the selected implementation.
- **Kath / Android tester:** actual HC-05 permission/pairing/lifecycle, native
  storage/key tests, notifications and TalkBack/focus/usability evidence.

A plan or document checker saying NOT RUN is useful preparation but is not the
missing physical test itself. Do not ask anyone to manufacture a PASS or sign
on someone else's behalf.

## 4. Minimum package to send next

Prioritize the **current consolidated decision register**, the **selected
same-revision wire package** and the **approved reading/manifest/result API
contracts**. Include exact filenames/revisions and attributable decisions.
Use the existing local reviews to ask only unresolved questions. Storage/auth,
incident and notification sections can follow within the same consolidated
packet as their implementation work becomes eligible.

Do not reopen HC-05 versus ESP8266 or confirmed-Start Day 1 versus Day 7; these
design directions are already settled. Do not interpret this checklist as
authorization for auth/backend/firmware changes, deployment or physical tests.
