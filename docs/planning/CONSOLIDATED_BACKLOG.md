# SmartHatch consolidated backlog

Updated **2026-12-06**. Maintainer: documentation/release-audit lane; integration
coordinator updates this file when exact lane results arrive. This is the single
current execution index, not a replacement for attributed decisions, contracts,
historical task definitions or acceptance evidence. **Release is NOT ready.**

## Status and authority

- **Merged** means ancestor of the locally recorded `origin/development`
  `7469fec`; it does not mean deployed or accepted end-to-end.
- **Preserved** means source committed on the identified branch, not merged,
  security-complete or deployment-ready.
- **In progress** means a lane is assigned, not its unreported implementation
  accepted. **Blocked / deferred / NOT RUN** never count as completed.
- Lane ownership is work coordination; Kath retains Flutter/backend ownership,
  Ally firmware/hardware, Cha/Mary historical backend attribution and paper work.
- Direction source: [D33–D42](../instructions/DECISIONS.md). Main target is
  `https://suopuhgtwyqkpupzvdng.supabase.co`; old test database is not the transfer
  target. Keep its isolated launcher pending deliberate retirement.
- No more hosted activity, production mutation, push/merge/deploy or hardware
  operations now. D40 separately permits isolated local SQL tooling, not an
  administrator/system-wide installation. Ask the unresolved choices below.

## Current work, dependencies and closure evidence

| ID | Work / responsible owner or lane | Status | Depends on | Required verification / next evidence |
| --- | --- | --- | --- | --- |
| B01 | Refactor/config/quality gate/login-gate component; Kath | Merged locally recorded PRs 63–66 | None for preservation | Commits in release audit; no fresh Flutter or native pass claimed here |
| B02 | Legacy write guard PR 68 `13a284e`; backend lane / Kath | Preserved partial candidate; not merged; overlap reviewed | B03; restricted cutover plan | Do not replay unchanged: singleton index already exists on main, broad completed-row freeze conflicts with pending correction/assignment work. B03 denies legacy client writes and ingestion; separate candidate is not required to prove that containment |
| B03 | Shared schema/models/service/UI PR 69 plus local security/read drafts; backend lane / Kath | Unsafe SQL quarantined; scoped batch/workspace/history RPC candidates integrated through `8306602` | B02 reconciliation, B06, B07, U01–U03, D37 | **22 static checks and all 11 sequential PostgreSQL/WASM SQL files passed.** Actual SQL-to-browser port/controller review/history probe passed. Independent-connection concurrency BLOCKED; hosted NOT RUN. Drafts remain outside auto migrations and NOT DEPLOYABLE |
| B04 | Shared instructions/docs PR 70 `86dfd1c`; documentation lane | Backlog/audit `85c2f92` committed locally; later explicit-answer update in this commit | Lane result handoff | Initial 90 relative links / 0 missing and diff check PASS; follow-up checks separately reported; historical ZIP stale |
| B05 | Website source PR 71 `3f7ece2`; website lane / Kath | Preserved; not merged | B08; U04–U05 | Explicit source/public file list and tests; browser-local roles are not server authorization |
| B06 | Flutter real auth entry; auth-entry lane / Kath | Locally implemented `28a4498`; integrated cherry-pick `2f0935f`, not production merged | B01 component, U02 Auth policy, B03 access contract | 154 targeted tests passed, clean analysis reported; integrated full-suite acceptance remains open; hosted/native NOT RUN |
| B07 | Flutter shared routing, exact records and account scoping; shared lane / Kath | Recovered child work, coordinator repairs and independent review integrated as `b87ae4d`; local regression complete for this slice | B03, B06, U01 identity assignment | Final combined **707 Flutter tests passed; analysis: no issues**. Exact records, fenced result review and owner history tested. Legacy integer-only monitor management for oversized IDs remains explicitly unavailable. Hosted/native NOT RUN |
| B08 | Website account adapter, scoped workspace/result review/history; website lane / Kath | Same-account Admin entry, exact read/action port and privacy-safe history integrated locally through `0c6821e`; live access disabled | B03, B06 contract, U02, U04, D38–D42 | **117 JS + 5 static checks passed.** SQL-backed notification review/readback/history probe passed; six responsive iframe checks passed after narrow-layout fix. Configuration absent; callback/recovery/hosted redirects deferred; deployment NOT RUN |
| B09 | Main schema/data/account transfer; Kath + authorized project operator | Blocked, no execution | B02–B08, U01–U03, approved backup/conflict/rollback manifest | Later separately authorized backup, reconciliation, migration/readback and negative security tests; nothing transferred |
| B10 | Delete 65 anonymous accounts; authorized operator | Approved but deferred; NOT executed | U03 reauthorization to resume hosted activity and exact cleanup plan | Prior DELETE syntax failure removed no rows; attributable later result required, no account fields in docs |
| B11 | Auth-setting recommendation/email delivery; Kath | Recommendation NOT approved; hosted verification NOT RUN | U02, U03 | User-selected settings/sender/redirect scope before configuration; signup/verification/recovery tests later |
| B12 | Session 4 ownership reconciliation; Kath | Blocked; unowned record must be preserved | U01, B09 | Attributed account-to-record mapping and evidence, not arbitrary assignment or duplicate Start |
| B13 | Omitted concept variants and paper/presentation/media; docs lane + Kath/Cha | Read-only inventory complete; publication undecided | U04–U05 | Approved per-file manifest, privacy/license/source-integrity/dependency review; audit below; no large artifacts copied |
| B14 | Firmware/wire/source identity; Ally + Kath | Blocked on requested current Ally file / selected matching package | U06; existing review dispositions | Exact artifact/hash and compatible catalog/fixtures; candidate filename is not flashed-image evidence |
| B15 | Android HC-05, lifecycle/clock and safe physical integration; Ally/Kath/qualified reviewer | NOT RUN / not authorized | B14, selected protocol, device inventory and separate safety/test approval | Actual device/firmware identity and attributable authorized results, never widget-test substitution |
| B16 | Durable local storage/outbox/receipt/recovery; Kath, shared-contract owners | Partial preparation; open implementation/selection gates | Legacy Q06, exact manual-result contract, device inventory | Atomic commit/restart/retry/key-loss tests; package/device policy not silently selected |
| B17 | Original reading/source/time/freshness, incident acknowledgement and notifications; Kath + Ally | Partial seams/design, remaining mappings/policies open | B14, legacy Q02–Q04/Q08, source cadence | Scoped batch/source queries, unknown-time handling and persistent negative/recovery tests; no fabricated thresholds |
| B18 | Formal shared-contract adoption/distribution; relevant owners | Scoped reviews received; joint amendment adoption not established | Legacy Q10/Q11; exact bytes | Actual dated dispositions and acknowledgements; preserve manual-result 0.2/M08 prior review, no repeat approvals |
| B19 | Physical/research/usability/outcome evidence; Ally/qualified reviewer, research owner/Cha | NOT RUN in this lane; no fabricated completion | Legacy Q13/Q14, B15 and separate study approval | Actual attributable records only; owner reports and media are not new measured outcomes |
| B20 | GitHub issue triage/release manifest and integration; coordinator + Kath | Local branch `integration/octopus-20261202-sol` through Android integration `b87ae4d`; no production merge or new GitHub mutation | U01–U07; concurrency, mappings and hosted gates | Final combined **707 Flutter tests passed**, clean analysis, **117 website + 5 Python**, actual SQL/browser probe PASS; **110 existing mock/loopback Node boundary tests passed**, plus B03 checks. Remaining backlog is not globally complete; no push/merge/deploy or issue closure |

### Settled choices and reported verification boundary

Later explicit user answers, 2026-12-02 (D37–D38): pending invitation reserves a
slot; **unexpired pending + accepted active maximum five**. Saved settings are
batch-specific; new-batch choices stay a separate draft until establishment.
SHARE-01 owner approval means **cloud Completed**, not physical Stop; this is
settled and not an unanswered choice. Self-hosted Supabase JS **2.120.0** is
approved for local/mock implementation. Email-return-page choice is **DEFERRED**,
so callback/recovery/hosted redirects are not approved. Preserve the distinct
manual-result 0.2 review as historical, separately scoped evidence.

Lane test counts above distinguish reported child results from coordinator
execution. The coordinator reran the integrated Flutter tree (642/0), analysis
(no issues), existing Node boundary tests (110/0), website checks (60/0 plus five
static cases), backend static checks (17/0), and sequential PostgreSQL/WASM
assertions. None establishes independent-connection concurrency, hosted, native
or physical acceptance. Restarted child reviews failed on connection/DNS errors;
the coordinator recovered work and completed the documented direct review/tests.
The native EDB download is blocked; no archive was executed without verification.

## One-account integration follow-up — 2026-12-03

D41–D42 settle the account/admin question: one Supabase identity across website
and Android, with separate **Admin sign in** presentation and server-verified
management of **owned incubations only**. Do not reopen global-admin provisioning
as a prerequisite for this chosen scope.

- **B03:** exact workspace/session read SQL integrated through `efb06bf`.
  Fresh `shared_access_review_static_test.mjs`: **19/19 passed**; fresh disposable
  PostgreSQL/WASM grants/RLS/behavior and workspace assertions passed. Still no
  independent-connection concurrency or hosted evidence.
- **B07:** Android separate Admin entry, exact-ID workspace model/service and
  ownership-rechecked management navigation added locally. Targeted one-account
  tests pass; full regression results are tracked in the dated checkpoint.
  Ordinary record/detail screens are not yet fully migrated to the exact read
  envelope. Durable access history/result-review integration remains partial.
- **B08:** exact shared read decoder, same-client actions and readback, separate
  real Admin entry and main-project pin added locally. Simulator choices removed
  from the normal journey, artifacts/history preserved. Live configuration remains
  absent; this is not enabled or verified hosted synchronization.
- **B20:** current work remains local and unmerged. Earlier 642-test and 60-test
  counts above describe their baseline only, not verification of newer edits.
  Fresh checks: **663 full Flutter + 8 focused Flutter**, clean analysis,
  **80 website Node + 5 Python**. The focused run includes the final added
  successful-RPC case. See the
  [checkpoint](ONE_ACCOUNT_CHECKPOINT_2026-12-03.md) for exact commands/boundaries
  and [implementation plan](ONE_ACCOUNT_IMPLEMENTATION_PLAN_2026-12-03.md).

## 2026-12-05 parallel implementation checkpoint

- User renewed parallel local coding; coordinator retains integration/review
  responsibility. Original dirty checkout and unrelated generated registrants
  remain preserved. No hosted activity, push, merge, deployment or hardware action.
- **B03:** backend access-history draft integrated as `8306602`: owner-only,
  persisted sanitized audit events, raw audit table/column reads denied, and
  lossless notification session references. Coordinator reran **22/22** static
  tests and all **11** sequential PostgreSQL/WASM files successfully. Independent
  security review found no actionable defect; concurrency/hosted evidence absent.
- **B08:** notification-to-matching-result navigation, owner review readback,
  owner-only access-history UI and isolated history failures integrated as
  `0c78f51`. Coordinator follow-up `0c6821e` adds a real SQL-backed browser
  port/controller probe and a narrow-layout fix. Final website suite:
  **117 passed / 0 failed**; Python static **5 passed**. Six constrained iframe
  layouts passed at 320/768/1440 px after correcting the 320 px overflow;
  no browser console errors. Configuration remains null and CSP denies connections.
- **B07:** Android child remains in progress in an isolated worktree. Saved
  uncommitted work is **not** accepted integration or a passing test result.
  Provider DNS interruption (`auth.openai.com`) did not remove saved work.
- **B20:** local branch checkpoint `0c6821e`, not release-ready. Exact evidence
  and boundaries: [acceptance matrix](ONE_ACCOUNT_ACCEPTANCE_MATRIX_2026-12-05.md).
  Prior Flutter counts remain dated baselines until the Android lane is reviewed
  and the combined tree rerun.

## Latest recovery / next testing gate — 2026-12-06

The Android child is **no longer running** after a provider usage-limit error.
The coordinator recovered its saved work, repaired failed fixture routes and four
independently identified action/readback/notification blockers, committed the
lane as `76048c4` and integrated it as `b87ae4d`. The final combined regression
passed **707 tests** with clean analysis; a prior partial/failed child run was not
counted as acceptance.

Hardware tomorrow is not promised: an approved hosted backup/preflight/cutover
packet and actual cross-device verification remain missing, and the matching
firmware/source package and real Android SPP driver are separate gates.
See [Android recovery](ANDROID_RECOVERY_2026-12-06.md) and
[next test readiness](NEXT_TEST_READINESS_2026-12-06.md). No hosted or occupied-
incubator operations were inferred from the desired test date.

Final details: [execution report](ONE_ACCOUNT_EXECUTION_REPORT_2026-12-06.md).

## Pending user choices — request answers, do not select defaults

| ID | Narrow question / decision owner | Current boundary |
| --- | --- | --- |
| U01 | Kath: what attributable account/record mapping and treatment are intended for unowned session 4? | No assignment guessed; avoid private identifiers in public docs |
| U02 | Kath: remaining Auth-setting/sender choices, only when ready; email-return page explicitly DEFERRED | No callback/recovery/hosted-redirect approval. Own-incubation admin scope is settled by D42, not global provisioning. SDK 2.120.0 local/mock self-hosting, self-signup/verification, slot rule, batch-specific settings and SHARE-01 cloud completion are settled, not questions to reopen |
| U03 | Kath: when ready, approve which exact hosted transfer/cleanup plan, backup/conflict/rollback sequence and operator? | **No more hosted activity now.** Anonymous deletion approval remains valid but deferred; do not ask for another blanket approval or execute it |
| U04 | Kath: which omitted concept variants and paper/presentation sources belong in source history, and which final binary deliverables belong in release assets? | No manifest approved; historical variants not silently adopted/retired |
| U05 | Kath/Cha: approve a per-file publication manifest, licensing/privacy review and retention location for selected media/documents/generated reports? | No bulk copy/publish, Git LFS installation, large binaries or external upload |
| U06 | Ally/Kath: supply the missing requested current firmware artifact and identify the selected same-revision package; resolve only remaining lifecycle/layout/source facts? | Do not request programmer identity again or operate occupied hardware |
| U07 | Kath/coordinator: after local integration/regression review, which exact release scope should be published, and should the historical test launcher be deliberately retired later? | Local cherry-pick integration is underway, not a production merge; no push/deploy; retain launcher now |

## Legacy task and issue reconciliation

The historical [34-card workqueue](../integration/remaining-task-workqueue/README.md)
retains published **7 Completed / 9 Partial / 25 Not started / 1 Superseded** for
its older portfolio. These are dated counts, not a new total for this backlog;
102 planned cases are NOT RUN, and overlapping local checks are not independent
task completions. Its line numbers/source fingerprints predate refactoring.

Use the [Q01–Q14 packet](../integration/remaining-task-workqueue/REMAINING_DECISIONS_ALL_OWNERS.md)
only with later decisions applied: Q01 numeric START response received; Q05
manual-result 0.2 review/M08 advanced; Q07 old invite/session-reapproval proposal
superseded for Kath's planning by approved account design; Q09 species content
already approved and Quail 18 days; Q12 old test destination superseded by D33.
Q13's old postponed-eggs wording does not negate the subsequently reported
standalone batch programmed by Ally. Neither packet authorizes new work now.

Local issue candidates, **not GitHub issue state assertions**:

- Anonymous startup at recorded development baseline → B06 local fix supplied;
  integrated regression acceptance remains open, not a claim the local fix is absent.
- Legacy direct Completed/write paths versus provisional owner-approval and
  result-only contracts → B02/B03/B07; preserve differing contract scopes.
- Global latest-reading/session/settings queries and invalid Start/unknown profile
  fallbacks → B07/B17; recheck owning files after refactor before any fix.
- Migration base assumptions, permissive policies, actor/role/ownership bypasses,
  shared versus legacy guard overlap → B02/B03/B09; unsafe SQL now quarantined,
  execution blocked; approved settings/slot semantics are being drafted.
- Website browser-local account/admin state cannot establish Supabase roles or
  cross-device cloud sync → B08/B11.
- Missing current Ally source/native Bluetooth/time evidence → B14/B15.
- Omitted artifacts / stale archive and generated source references → B04/B13.

No GitHub API/CLI, issue edits or new hosted inventory were used for this index.
Exact branch and artifact evidence: [release audit](RELEASE_AUDIT_2026-12-02.md).
