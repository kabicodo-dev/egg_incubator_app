# SmartHatch — Kath's consolidated remaining-task closure response

**Review date:** 2026-10-31  
**Prepared for:** Kath to review and share with Mary/Cha  
**Disposition:** Scoped ACCEPT/CHANGE findings; not a signature, joint approval, formal adoption, implementation authorization or task-completion claim.

Preserve the selected architecture, Uno autonomous authority, Mary's recorded M01–M07, Ally's thirteen positions/four conditions, received Kath review, K06 labels/time/batch rules and the user's confirmation that formal amendment adoption has not occurred.

## Exact input revisions

The latest attachments are indexes only. Referenced task cards and the 102-case record were not attached. The earlier manual-result ZIP remains available and was reviewed at these exact fingerprints; later changes are not assumed.

| Alias | Input | SHA-256 |
|---|---|---|
| W | REMAINING_DECISIONS_ALL_OWNERS.md | `f3dc83b1ca0e99600760dd447c45c29def8615462893978ece90a72da7a57056` |
| R | Current attached README.md | `9932eeadf4cef46c7bb7f51f2571a782cb83ae5708b85af60469ea6f01e9d67e` |
| A | DB-02_Manual_Result_API_0.1-review.md | `be60e96696bcf6acde43727b2205410a81beed08907e7ce7a8a0c8770c20bb98` |
| S | manual-result-0.1.schema.json | `c8a17ad20cc1bc6656ef2f4029c725916fb9fab4bb0b5085850f75f8c7909125` |
| F | manual-result-0.1.fixtures.json | `a92cba4f788eb844bd04824db3fa14c8c963dc57397299a7ae4d624bc8952f77` |
| C | manual-result-0.1.closure-matrix.json | `55c66ae00782dfdd4c255e2bfb9c2c984fdf0b2655cc42610f744ad9e31efbf2` |

The earlier ZIP is `SmartHatch_Manual_Result_0.1_Review-20261030T094949Z-1-001.zip`. All 12 supplied manifest entries matched their recorded hashes and sizes.

## Consolidated response

ACCEPT denotes the scoped review recommendation, not a signature or deployment permission.

| Q-ID | Exact input revision/hash | ACCEPT / CHANGE / BLOCKED | Exact answer/replacement or artifact | Work already implemented | Actual test command/result | Remaining owner/deliverable |
|---|---|---|---|---|---|---|
| **Q01** | W; prior received firmware reports | **BLOCKED** | No new common-wire acceptance. Numeric START versus START_BATCH/CONFIRM supersession and matching source/patch/catalog unavailable. No silent translation. | Earlier Flutter review exists; selected-wire decoder not established. | No new firmware compatibility test possible without matching artifacts. | Ally: existing source/patch/catalog/captures/build/toolchain/model; Kath reviews same bytes. |
| **Q02** | W; A sections 1, 7 | **BLOCKED** controller semantics | Result handling dispatches no lifecycle commands. UI timeout cannot cancel MCU-pending Start. Reconcile original outcome separately from current state. Flutter cannot invent STOP, pending lifetime/cancel or boot/output rules. | Current completion path is not the result-only implementation. | No controller test performed. | Ally: transition/output/recovery table and literals; Kath maps approved outcomes. |
| **Q03** | W; A sections 2–4; S scope; F | **ACCEPT** cloud representation; **BLOCKED** wire encoding | Accept canonical UUIDs, original actor distinct from uploader, lossless session strings. One initial result per controller/batch, not per actor. No numeric-to-UUID casting. Wire encoding/persistent counters/layout remain open. | Proposed identities not established in current Start flow. | Node identity/bigint checks pass; Dart hashes match. | Ally: encoding/layout/exhaustion/bounds; Mary: manifest contract and transactional singleton. |
| **Q04 — Flutter boundary** | W; A sections 1, 5 | **ACCEPT** boundary; **BLOCKED** mechanism | Result API supplies no controller authorization/release proof. Keep retention_ack:null; receipt cannot release controller evidence. | No controller-auth mechanism verified. | No controller/crypto test performed. | Ally: provisioning/replay/revocation/resources/retention service. Preserve existing answers. |
| **Q05 — request/time/core** | A sections 1–4; S submit/actionTime; F vectors | **ACCEPT** with draft clarification below | Accept version 2, exact contract and submit_manual_result, eight-field core, trusted-manifest reference, bounded integer count and uploader exclusion. Accept unknown null or explicit whole-second phone_clock. Capture whole-second precision before sealing; reject fractional received input rather than normalize before hashing. Validate calendar dates, not regex alone. | Review/vector logic exists; production serializer/outbox not established. | Node 21/21; Dart both exact byte strings/lengths/digests match. | Mary: retain exact semantics in identified next candidate; manifest trust/encoding separate. |
| **Q05 — receipt/mapping** | A sections 3, 5–6; S receipt; F responses | **ACCEPT** contract-specific behavior | Use outcome:result_recorded, not event applied; fixed immutable receipt_revision:1, not mutable processing revisions; required non-null real session mapping, not waiting/null-mapping receipts. Missing dependency is non-persisted error plus local pending validation. Authorized identical committed retry remains retrievable after lifecycle changes. No Stop dependency for result recording. | completeSession does not implement this interface. | Node receipt checks pass; Dart guards reject wrong outcome/revision/mapping/hash/effects. | Mary/Kath: contract-discriminated validator, not old event-receipt state machine. |
| **Q05 — draft identity/fixtures** | A section 2 lines 37–39, section 7; F requests | **CHANGE** | Replacement: “Reserve the action UUID when its draft is first durably created; sealing reuses that UUID as result_id and never regenerates it. Result/core/outbox commit atomically before upload.” First creation/sealing may share one transaction. Label unknown_time_zero and phone_time_upper as independent scenarios: same identity/different content must conflict if submitted sequentially. | Proposed local rule only. | Hash checks confirm count/time changes alter digest; no durable transaction test. | Mary accepts prose/scenario clarification; Kath implements reserved-ID/ambiguous-commit recovery later. |
| **Q05 — lookup/error guards** | S reconciliation/errorResponse; A section 6 | **CHANGE** | Outer lookup tuple and nested receipt tuple must equal outstanding request device/batch/actor/result IDs; then validate hash/quantity/session/version/fixed effects. found:false requires null receipt. retryable:true only for SERVICE_UNAVAILABLE/COMMIT_UNKNOWN; false for other listed codes. COMMIT_UNKNOWN requires unknown commit; others not_persisted. Malformed/unknown envelopes authorize no retry/no-commit inference. Publish explicit next-review changes, preserve 0.1 inputs. | Prospective guards are review-model code, not application fixes. Supplied reference has no reconciliation validator export. | Independent Dart review: 41 assertions pass, including tuple/code mutations. Not full JSON Schema validation. | Mary: normative relational checks, expressible schema rules and fixtures; Kath: later implementation. |
| **Q06** | W; current pubspec/Gradle; prior storage proposal | **BLOCKED** final selection; candidates retained | Keep sqflite_sqlcipher 3.4.1, flutter_secure_storage 11.2.0 and API-30 floor as candidates. Single writer; manifest/draft/immutable result/cloud-only outbox/immutable receipt/string mapping; local singleton per device/batch across actors. Leases carry worker ID, owner/session generation and attempt ID; compare-and-set acquisition/update. Restart expires cloud leases and reconciles original outcome, never physical Start. | Neither proposed dependency declared. Toolchain Flutter 3.47.3/Dart 3.13.3. Installed Flutter defaults min API24, compile/target36; no intended-device inventory. | Version query/source inspection only; no native build/key/storage test. | Mary/Kath: actual device model/OS/ABI/page-size inventory and candidate security/native-test acceptance. |
| **Q07** | W; A sections 3, 7; current startup | **CHANGE** details; **BLOCKED** confirmations | Separate session secrets/evidence key. Strict device-authenticated recovery for previous local owner; no silent fallback. Logout first closes dispatch/sync gate and invalidates worker generation, preserves evidence, deletes session credentials and disconnects without commands. In-flight server write may commit; reconcile original outcome after authorized recovery. Late callbacks cannot update another owner's state/UI. New session/replacement needs scope/recovery grants. Thirty-minute activation remains candidate. | main still anonymously signs in before runApp; protected bootstrap not demonstrated. | Source inspection only, no Auth/key test. | Mary: real admin/support contact, supported activation, signed-session/refresh/relogin and historical grants; Kath later implementation/tests. |
| **Q08** | W; R SRC-02; current getLatestReading | **ACCEPT** composition; **BLOCKED** numbers | Select no new stale/skew budget. Classification/display require source/batch/age evidence, not latest upload. Current global-newest query cannot establish active-batch provenance. | Query sorts recorded_at globally; no device/batch filter in this method. | Source inspection. Referenced 27/110 monitoring checks not supplied/rerun. | Ally cadence/delay/clock evidence; Mary numeric policy/scoped query; Kath boundary tests. |
| **Q09 — Flutter portion** | W; R SRC-03; local speciesDataForName | **CHANGE** unknown targets; approval **BLOCKED** | Preserve unknown species identity but show unavailable/unapproved targets and block Start eligibility from generic defaults. Do not adopt fallback numbers as approved profile. | Unknown-species helper still supplies 21 days/37.5°C/55%. | Source inspection only; no fix performed. | Named approver: existing profile/capacity/humidity-source resolution. Kath later scoped UI/tests. |
| **Q10** | W | **BLOCKED** adoption | No formal adoption inferred. Exact selected amendment bytes/hash and scoped adoption record absent. Review receipt is not adoption. | Prior design directions retained; adoption not performed. | None. | Mary/document owners: identified amendment and actual reviewer decisions. |
| **Q11** | W; R | **ACCEPT** receipt only | This session received the two new attachments and accessed the earlier manual-result ZIP. This does not acknowledge adopted-document distribution to Ally, Cla or every AI session. | Session receipt only. | Read/hash inspection. | Coordinator: actual recipient/version acknowledgment record. |
| **Q12** | W; A | **BLOCKED** execution permission | No database/account/RLS/RPC/endpoint operation requested/performed. Prior narrow probe permission not expanded. Exact implementation/fixtures/rollback/readback plan precedes separate test-project consent. | Pure local reference tests only. | Node/Dart checks only. | Mary/authorized project owner: separately scoped operations and consent. |
| **Q13** | W; C | **BLOCKED** integration/physical execution | No actual device/flashed-image/operator/instrument/clearance record supplied. These checks are not fake-transport/test-backend dry run or physical integration. Preserve relevant future NOT RUN cases. | No physical integration claimed. | No transport/database/physical test. | Named integration/safety owners: prerequisites, matching artifacts and authorized scope. |

**Q14:** No research/usability outcome supplied or asserted; its named research owners retain that request.

## Actual commands and results

Review root `$P`:

```text
C:\Users\ACER\AppData\Local\Temp\opencode\manual-result-01-review-20261031
```

### Supplied reference suite

After reading the scripts, executed the test entry point, not the fixture-writing generator:

```powershell
node --test "$P\docs\integration\cha-execution\manual-result-proposal.test.cjs"
```

**Actual result: 21 passed, 0 failed.** Parsed-object/reference checks only, not a server/database/raw-parser/Auth test.

### Independent Dart parity and proposed guards

```powershell
dart --packages="C:\egg_incubator_app\.dart_tool\package_config.json" `
  "$P\dart_manual_result_review.dart" `
  "$P\docs\contract-review\manual-result-0.1.fixtures.json"
```

**Actual result: 41 review assertions passed.**

- unknown_time_zero: 422 UTF-8 bytes; SHA-256 `cf269394b7cd7bb037116a8ce7a2f3f56b821e17ef59a836d225ba866f4cd1ac`.
- phone_time_upper: 445 UTF-8 bytes; SHA-256 `61e883f2826e65a1d41715a4f8ea226845e06be3dc3070ed4dae02f21b902bf5`.
- Checks include exact canonical strings, uploader exclusion, content mutations, outer/nested tuple mismatches, wrong receipt effects/revision/mapping/hash and retry-code rules.

The review script is `$P\dart_manual_result_review.dart`, SHA-256 `bcb7ab832eabd97092e6d22a983910cd4e32288e5777f3cd79adbbd1ee57b45e`. It covers the validated ASCII/integer fixture subset, not general JCS, raw duplicate-key enforcement or application integration. Existing cached crypto was used; nothing was installed. Temporary review guards are not production fixes.

The package's 24 manual-result implementation cases remain NOT RUN. Vector parity supplies evidence for the MR-15 subcriterion only, not its whole implementation gate. The newer 102-case workqueue record was unavailable and was not modified.

## Current-source observations, not another branch's assumed state

- Local `lib/main.dart` SHA-256: `7c9c288032ec3346c64f1f5abbf56b09a45fb56272d0c3103eeb52eb49287c24`.
- Local `lib/services/supabase_service.dart` SHA-256: `8af0b3288bd605bd1a8493c88df6ece83e68e52102190cbb3fc6f41800076c5b`.
- **SRC-01 confirmed:** service lines 232–245 write Completed and substitute DateTime.now for missing end time, without returned-row confirmation.
- **SRC-02 confirmed:** service lines 287–295 query newest global reading without source/batch filtering in that method.
- **SRC-03 confirmed at shifted lines:** main lines 244–255 supply unknown-species numerical defaults.
- **SRC-04 differs locally:** main lines 261–270 preserve DateTime.tryParse failure as null. This does not invalidate Cha's branch observation, prove all other time fallbacks fixed, or attribute the change to this review.
- Current pubspec declares Dart >=3.11 and no proposed storage dependencies. Android SDKs delegate to the installed Flutter extension, which specifies min24 and compile/target36. API30 remains a proposal, not current resolved app policy/device certification.

## Criteria addressed and still open

**Review criteria addressed:** exact request/time/core disposition; result_recorded versus applied; fixed revision1; real-mapping prerequisite; reserved draft-ID reuse recommendation; two-vector Dart parity; concrete lookup/error changes and prospective guard checks.

These address review portions of ORIGINAL:C-08, OCT26:C-02C/C-10/C-11, TEST-02/09, CURRENT:DB-IMP-01 and CURRENT:INT-IMP-01. Exact task-card acceptance cannot be certified without those cards. No whole task is marked Completed.

**Still open:** next-candidate schema/fixture hardening; production Flutter/backend changes; transaction/crash tests; actual Auth/RLS/revocation; native package/device/key acceptance; selected firmware/trusted manifest; numerical policies; formal adoption/distribution; actual integration/physical/research evidence.

## Missing files and deliverables

- `remaining-task-workqueue/tasks/*.md`: the task cards referenced by the index, including `ORIGINAL_C-08.md`, `OCT26_C-02C.md`, `OCT26_C-10.md`, `OCT26_C-11.md`, `OCT26_TEST-02.md`, `OCT26_TEST-09.md`, `CURRENT_DB-IMP-01.md` and `CURRENT_INT-IMP-01.md`.
- `remaining-task-workqueue/planned-test-records.json`: referenced 102-case record.
- Any newer manual-result schema/fixtures/reference tests implementing tuple/retry hardening; only the hashed 0.1 inputs above were available.
- Selected firmware source/patch/catalog, raw captures/build/toolchain records and reported Dart handshake model.
- Identified K06 amendment bytes/hash for adoption; current index does not give the exact selected amendment filename. Do not guess it from older local files.
- Actual intended-device inventory, administrator/support recipient and supported activation/session configuration.

## Permissions and change boundary

No additional execution permission requested now. No application/firmware edits, dependency installation, account provisioning, database/RLS/RPC changes, deployment, adoption, flashing, wiring, powered tests, eggs, external delivery or participant outcomes occurred. The D01–D06 ledger and review inputs were not edited. Temporary review-only artifacts/tests were used; this shareable Markdown response was created afterward at the user's request.
