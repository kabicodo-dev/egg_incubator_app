# Local release and preservation audit — 2026-12-02

**Outcome: source preservation exists; integration/release remains blocked.**
Scope: shared instructions, backlog and release documentation only. No SQL,
backend-security docs, Flutter or website changes in this lane. Original dirty
`C:\egg_incubator_app` was read only; all edits are in a unique worktree based on
docs preservation `86dfd1c`. No push, merge, deployment, installation, hosted or
hardware operation. Current status authority: [consolidated backlog](CONSOLIDATED_BACKLOG.md).

## Locally recorded Git evidence

No fetch/network was run. `origin/development` is locally recorded as `7469fec`;
PR identifiers below are supplied by the coordinator, not newly queried GitHub
state. An ancestor comparison establishes local inclusion only.

| Work | Revision / observed relation to `7469fec` | Release interpretation |
| --- | --- | --- |
| PR 63 app refactor | `dc66a7b`, merged by `c597c36` | Owning files split; no wholesale task closure |
| PR 64 CI guard | `acc9e25`, merged by `cfae3e3` | App quality gate / manual Pages; not deployment evidence |
| PR 65 build-time config | `7bf0f2f`, merged by `7bbf4bf` | No bundled `.env` required by startup; configuration is not authorization |
| PR 66 login gate | `728dd15`, merged by `7469fec` | Component/tests present; `lib/main.dart` still anonymously signs in |
| PR 68 legacy guard | `13a284e`, one commit beyond base | Partial candidate, not merged; SQL/service change needs overlap review |
| PR 69 shared access | `9e3959b` preservation + `32d8411` hardening, two commits beyond base | Not merged; do not describe it as only the draft or as verified deployed security |
| PR 70 docs | `86dfd1c`, one commit beyond base | 69-file preservation; newest directions corrected by this audit |
| PR 71 website | `3f7ece2`, one commit beyond base | 30-file isolated source preservation, not a complete concept/media archive |

PR 68 and PR 69 both address legacy/shared access. Do not stack migrations merely
by timestamp or cherry-pick overlapping remedies without the backend lane's
review. The other four implementation lanes are **in progress** at this audit;
their commits/tests have not been accepted here. This lane does not invent their
outcomes. Integration coordinator must append exact delivered revisions/results.

## Supplied hosted inventory: provenance and limits

Source: current conversation/coordinator handoff, 2026-12-02, not a query by this
lane. Main reference `suopuhgtwyqkpupzvdng`; four public tables: sessions 1
Completed, readings 0, settings 1, presets 3; no public functions/triggers;
migration ledger 0 rows. **Single-active unique index exists.** Ledger absence
does not establish schema creation history. Permissive open policies require
remediation, not security acceptance. Session 4 is unowned and cannot be assigned
arbitrarily. Accounts: 65 anonymous + 1 confirmed = 66. No private account fields
are retained. Anonymous deletion approved but deferred; earlier DELETE failed
syntax and removed no rows. Auth-setting recommendation not approved.

Only read-only inventory was approved; **no more hosted activity now**. These
facts do not prove deployed shared access, account transfer, production security,
or matching local migrations. Production is untouched by this local audit.

## Read-only original-checkout artifact inventory

Counts/bytes are local files as observed on 2026-12-02, not an approved publication
manifest, content acceptance or independent backup guarantee. No large files were
copied. Paths in this table are relative to **the original checkout**, and are
not clickable promises that omitted files exist in this worktree.

| Original path | Files / bytes | Already preserved in inspected Git revisions | Proposed classification, pending user approval |
| --- | --- | --- | --- |
| `design-concepts/smarthatch/` | 31 / 30,593,119 | PR 71 has 30 files; 25 match original Git blob hashes, 5 differ; one original MP4 absent | Reviewed website source subset already preserved; differences need provenance review, not overwrite |
| `design-concepts/smarthatch-animation/` | 7 / 172,182 | Not in PR 71 | Candidate historical source publication; not current product adoption |
| `design-concepts/smarthatch-day11/` | 12 / 658,856 | Not in PR 71 | Candidate historical snapshot, retain owner-report/animation provenance |
| `design-concepts/smarthatch-empty/` | 6 / 161,645 | Not in PR 71 | Candidate variant; no silent deletion/adoption |
| `design-concepts/smarthatch-offline/` | 7 / 172,535 | Not in PR 71 | Candidate historical offline source; not cloud sync |
| `docs/paper/` | 52 / 11,247,983 | No files tracked at `86dfd1c` | Review Markdown/Mermaid/SVG/Python as source candidates; DOCX/PDF/PNG outputs as selected release assets |
| `docs/presentation/` | 13 / 13,075,553 | Two Markdown guides at `86dfd1c`, both match original blobs | Builders/media need dependency review; draft/revised PPTX/PDF require final-deliverable selection |
| `docs/video/` | 128 / 169,643,236 | Five font/license files at `86dfd1c`, all match original blobs | Scripts/notes/SRT are source candidates, not automatic safe publication; selected MP4/poster/storyboards are release candidates |
| `assets/actual videos/` | 8 / 19,921,495 | Not established as backed up by these preservation commits | Raw capture retention/privacy/rights decision; not public-by-default |
| `assets/actualvids/` | 26 / 522,408,762 | Not established as backed up by these preservation commits | Large raw capture archive; no copying/publishing without exact approved manifest |

PR 71 differing original files: `ADMIN_DEMO.md`, `README.md`, `WEBSITE_DAY11.md`,
`admin-demo.js`, `admin-demo.test.cjs`. Hash difference alone does not establish
which version is correct; preservation may intentionally sanitize behavior/docs.
Original-only `design-concepts/smarthatch/media/smarthatch-actual.mp4` is
13,842,650 bytes. PR 71 instead contains `smarthatch-actual-web.mp4` and
`smarthatch-overview.mp4`; do not claim the absent original is lost or replace
the curated subset automatically.

The paper README reports 591 passed / 1 failed / 592 total and 10 analysis infos,
with Android/hosted/hardware NOT RUN. These are historical author-reported
results, **not rerun here** and not release acceptance. Its sample widget
screenshots/diagrams are not physical measurements. Presentation guides and video
notes similarly distinguish illustrative/generated/owner-reported scenes from
connected hardware evidence. A document's “completed” edit refers to media, not
production integration or a newly verified hatch outcome.

External Android source/APK and render-cache backups referenced in historical
decisions/notes were **not independently inventoried or verified**. A file
remaining only in the original checkout is preserved in place, not proven to
have an independent backup. Existing historical ZIPs are snapshots, not evidence
that omitted variants/media are inside them.

### Manifest needed before publication

Ask U04/U05 in the backlog. For each selected file record original path, exact
SHA-256/size, author/source/license, private-data review, source dependency and
chosen destination (source history / named release asset / private retention /
defer). Review generators for absolute paths, screenshots, supplied documents,
network speech synthesis and bundled libraries. Preserve originals and dated
attribution. Do not rerender, install tools, upload binaries or rewrite snapshots
as part of this audit. Generated task-report JSON/Markdown/HTML exports remain
outside this commit pending provenance/publication review.

## Local verification record

- `git log -25 --oneline origin/development`, `git show --stat --oneline`
  for the four preserved heads and `git log --oneline origin/development..<head>`:
  local ancestry/commit scopes inspected, no remote request.
- Read-only Python inventory (`pathlib.rglob`, file sizes, `git ls-tree -r`,
  `git hash-object`): counts and tracked/original comparisons above; no writes.
- Relative Markdown links in the nine changed/new Markdown files: checked by a
  local Python path resolver: **90 checked, 0 missing**. External URLs
  and anchors were not fetched/validated. Historical links outside this scope
  were not certified.
- `git diff --check`: **PASS**, exit 0; only repository LF-to-CRLF normalization
  warnings, no whitespace errors.
- Flutter/Node/SQL/native/integration/hosted/hardware tests: **NOT RUN** in this
  documentation-only lane. No prior PASS is presented as a fresh test.

No GitHub issues were queried, edited, closed or created. Remaining local issue
mapping and user questions are maintained in the backlog, not duplicated here.

## Later coordinator handoff — 2026-12-02 addendum

This addendum advances the initial snapshot above without rewriting its original
evidence or the older contract/review records. Explicit user answers are recorded
in D37–D38. Pending invitations reserve slots; combined unexpired pending and
accepted active monitors are limited to five. Saved settings are batch-specific,
with new-batch choices kept as a separate draft until establishment. SHARE-01
owner approval means cloud Completed, not physical Stop; this is settled.
Self-hosted Supabase JS 2.120.0 is approved for local/mock work only.
Email-return-page choice is DEFERRED; callback/recovery/hosted redirects are not
approved. Main single-active **unique index still EXISTS** in the supplied
inventory; no new hosted check was made.

| Lane | Delivered revision and coordinator-reported checks | Remaining boundary |
| --- | --- | --- |
| Backend | `03df097` quarantines unsafe SQL; 8 static checks passed | SQL execution BLOCKED without Docker/Postgres; batch-schema and slot-semantics drafts in progress, not executed/deployed |
| Auth | `28a4498`; 154 targeted tests passed, clean analysis | Local implementation, not production merge or hosted/native verification |
| Shared | `49dc779`; 66 targeted passes; full suite **557 passed / 68 failed** | Regression child fixing on integrated `ad556fd`; no integrated full PASS |
| Website | `6a2b113` + `eea4ed1`; 50 JS tests and 4 static checks passed; adapter and vendored SDK licenses/integrity reported | No real page wiring, sync or live admin; SDK approval does not approve callback/recovery/hosted redirects |

Local `git log -6 --format="%h %s" ad556fd` confirms the parent integration
lineage: base `32d8411`, backend `6897e0d` (source `03df097`), auth `2f0935f`
(source `28a4498`), docs `d89cef1` + `648523b` (sources `86dfd1c` + `85c2f92`),
shared `ad556fd` (source `49dc779`). These are local cherry-picks, **not** merges
into `origin/development` or production. Website commits are not claimed to be
in this lineage. `git show -s --format="%h %s"` confirmed all five delivered lane
source commits exist locally; no fetch/network operation was needed.

This documentation-only follow-up edits shared instructions/backlog/audit only.
Fresh Python path-resolution check: **39 relative links across six changed
Markdown files, zero missing**; external URLs/anchors not validated.
`git diff --check`: **PASS**, exit 0 (LF/CRLF normalization warnings only).
The initial 90-link result above remains attributed to the initial audit.
Lane runtime/static counts are coordinator reports, **not reruns here**.
Hosted/SQL/native/hardware testing remains NOT RUN in this lane. No push.
