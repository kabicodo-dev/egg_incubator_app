# SmartHatch decision register — shared reading entry point

Updated: 2026-11-01. This consolidates existing records; it is not the missing
formal team adoption register and does not replace an exact selected contract.
An entry summarizes only its stated scope. Approval, implementation and test
status must be recorded separately.

## Sources

- **S1:** [Final species reference v1.2](../reference/SmartHatch_Final_Species_Reference.md).
- **S2:** [Remaining non-species inputs](../planning/SmartHatch_Remaining_NonSpecies_Inputs.md).
- **S3:** [Oct-31 consolidated closure response](../reviews/flutter/Kath-Remaining-Task-Closure-Response-2026-10-31.md).
- **S4:** [Manual-result 0.2 delta review](../review-evidence/manual-result-02-2026-10-31/RESPONSE.md).
- **S5:** [K06 v0.3 historical baseline](../contracts/SmartHatch_K06_Consolidated_17_Decision_Contract_v0.3.md).
- **S6:** [Farmer UI state proposal](../ui/UI-02_Farmer_UI_State_Specification.md).
- **S7:** [Current confirmed-time model](../../lib/models/confirmed_incubation_time.dart).
- **S8:** [Nov-1 live-batch clarification and supplied owner responses](../handoff/2026-11-01/running-batch/README.md), including Kath's explicit confirmation that Ally programmed the Arduino.

## Recorded directions — do not ask the same approval again

| ID | Recorded answer and provenance | Qualifications / implementation boundary |
| --- | --- | --- |
| D01 | Uno autonomous authority; selected HC-05 -> Android -> authorized Supabase route. S1 §5, S2 closing paragraph, S3 opening. | Older ESP8266-first direction in S5 is historical for route selection. Exact matching wire/source package and integration evidence are separate; do not invent message schemas. |
| D02 | Fresh eggs only; no transferred/previous-incubation-days onboarding. Preserve prior SmartHatch History. S5 CHA-05; S1 §5. | Same-batch interruption recovery is not onboarding transferred eggs. Do not delete legacy records/fields under this rule. |
| D03 | Chicken/Duck/Quail species content is final/approved per Kath. S1 §§1–3. | Exact previously approved numeric source still needs identification/transcription where absent; existing conflicting constants are not substitutes. |
| D04 | Quail duration is **18 days**, per Kath's team clarification. S1 §2/version 1.2. | Supersedes former 17-day UI default. Local correction/tests are recorded in S1; no new test is claimed here. Does not change lockdown, humidity, turning-stop or physical Stop rules. |
| D05 | Physical pilot is Chicken-first. S1 §§4–5. | Duck/Quail software support does not grant physical-testing authorization. |
| D06 | Day 1 begins at confirmed original Start; advance after completed 24-hour intervals. S2 final paragraph, S5 CHA-06, S7. | Not Day 7, app-open time, calendar midnight or a legacy cloud start date. S7 gates unavailable/untrustworthy instants; day count is uncapped. Preserve original evidence on same-batch recovery. |
| D07 | Farmer manually records hatched count; do not infer hatch success or physical Stop from a duration or saved result. S5 CHA-02; S4 closing boundary. | Legacy completion UI and proposed result-only API are not interchangeable. S4 result-only rules do not automatically mark Completed/end_date, release the Active guard or release controller evidence. |
| D08 | Historical direction: one designated authorized installation for initial scope, not general public registration. S5 CHA-01. | Kath's later design-scope approval in D19 replaces this restriction for her current account-access planning; joint adoption and implementation are separate. Anonymous startup is current source, not security acceptance. |
| D09 | M08 draft action-identity reservation/reuse is **already approved**. S4 opening and fixture/M08 finding. | Do not request approval again. Fixture correspondence is not durable draft/seal/restart transaction verification; that implementation acceptance remains NOT RUN in S4. |
| D10 | Kath's farmer-UX correction (conversation, 2026-10-31): species details directly show Incubation Duration, Temperature, Humidity and information about the species, without View/Hide Details or approval/source-alignment jargon. | Supersedes the disclosure interaction and project/pilot-description copy only, including earlier K-03A/K-03B-01 wording acceptance. Does not change numeric profile authority, Chicken-first physical scope or safety gates. Implemented in `lib/screens/species/` and `lib/models/species_descriptions.dart`; verification recorded in the additive Kath reports. |
| D11 | Kath's follow-up screenshots (conversation, 2026-10-31): simplify farmer terminology; remove USB/serial selection and manual heater/fan/turner controls from the farmer batch page; never show a green healthy/check status without readings. Use consistent orange action buttons, compact species/settings and expandable History cards with the existing species artwork. | Presentation scope only. Setup and manual hatch-result recording remain; autonomous firmware and the separate diagnostics/simulator are retained. The real Bluetooth/Start/source adapters are still absent, not implemented by changing wording. Reference mockup numbers, egg weights, average readings and 24-egg capacity are not adopted. Current local verification: 433/433 full tests and clean lib/test analysis; isolated preview tests/build separate. See Kath report 22. |
| D12 | Kath's presentation correction (conversation, 2026-10-31): title is **SmartHatch: An Automated Poultry Egg Incubator**. General objective: app-based egg-type selection and automatic maintenance of the selected type's required temperature/humidity. Specific objectives: Arduino-based Chicken/Duck/Quail design with species parameters; temperature/humidity regulation, scheduled turning and species-based lockdown; Android species selection, cloud-backed remote monitoring/status and relevant condition/error notifications. Full supplied wording is retained in slide 4 notes and the [revised presentation guide](../presentation/SmartHatch_REVISED_Slide_Content_and_Speaker_Notes.md). | Supersedes the previous presentation title and the generic Develop/Connect/Evaluate objective summary only. These are stated study objectives, not evidence of implementation, adopted notification policy, production integration, or physical verification. Automatic lockdown does not imply automatic completion or physical Stop. Selected architecture, one-installation scope and Chicken-first physical boundary remain unchanged. |
| D13 | Kath's current-incubation correction (conversation, 2026-11-01): one compact card for day/target duration (e.g. 8/21), actual temperature/humidity, egg-turn progress, turning interval and expected hatch time. Keep warnings in separate cards with a warning icon, clear issue and next action; errors red and substantiated completed/saved outcomes green. | Supersedes D11's multi-card current-batch presentation only. Four-hour spacing and completed/daily turn counts are different quantities; six four-hour slots fit 24 hours, but no count or running-board interval is inferred. Display inputs remain separate from transport/wire contracts. Expected hatch is an estimate from confirmed original Start plus the displayed profile duration, never a guaranteed hatch or automatic completion/Stop. No live-batch connection, registration, replay or intervention authorized. Local evidence: 455/455 full tests; see report 23. |
| D14 | Kath's follow-up reference screenshots (conversation, 2026-11-01) are visual direction for compact reading tiles/progress and a selected-species preset with Change and icon checklist rows. Retain the existing species artwork. | Extends D13's presentation only. Chart scales are display axes, not operating limits, safe ranges or new profile targets. Green manual checkmarks mean the farmer ticked the items, not verified hardware readiness. Do not adopt the mockup's 24-egg capacity, SYSTEM ONLINE/STABLE/ACTIVE claims, emergency-stop button or enabled Start. Existing live batch, profile/transport gates and no-command boundaries remain. Current local checks: 467 full tests; report 24. |

| D15 | Kath's button-feedback request (conversation, 2026-11-02): unavailable Start must explain why, and other screens plus button warnings/confirmations must be reviewable. | Start wording names this app version's unsupported Start capability, not an assumed hardware disconnection. Ordinary navigation stays direct. Consequential result saves retain validation/confirmation/readback. Fictional profile/result scenarios and the button guide exist only in the separate temporary preview, with no real Auth/HTTP writes or hardware access. Profile feedback replaces stale validation messages. Overall UI-IMP-01 remains Partial; report 25 records verification. |

| D16 | Kath's screenshot and hierarchy corrections (conversation, 2026-11-02): use one primary action per action group, group related fields, readable text, centered Current Incubation identity, a less fragmented checklist, and compact reference-style expandable History cards while preserving search/filter. Important feedback belongs in prominent icon-bearing cards, not bottom snackbars. Home action: “Start a new incubation”. | Supersedes D15's snackbar presentation and the affected earlier checklist/History/header layouts only. Known causes must be named without inventing hardware disconnection. Start remains disabled pending its real adapter; disconnected wording needs verified evidence. No mockup average readings or capacity adopted. Farmer result success requires matching stored readback; saves do not physically Stop the incubator. Local evidence and remaining gates are in report 26. |

| D17 | Kath's independent website requests (conversation, 2026-11-02): keep Android as the main app; use a separately isolated, interactive website concept for evaluation without affecting real batches; expand its landing page with scrolling About/product details and an Android APK install section. | Website-concept scope only, implemented under `design-concepts/smarthatch/`; does not adopt its visual design into the production Flutter app or authorize public production access. The APK action remains unavailable until a team-provided release is supplied; no APK build, publication, hardware connection or production-data access occurs. Temporary public demo sharing was separately requested. Local landing checks are recorded in that folder's README. |

| D18 | Kath's independent-website screenshot revisions (conversation, 2026-11-02): increase text readability, fit the hero to laptop viewports without stretching, improve the phone illustration, add landing FAQs and login/sign-up presentation, and refine feature UI/UX. | Extends D17's separate concept only. Implemented as responsive presentation, native FAQ disclosures and explicitly simulated account dialogs with read-only fictional credentials and guest entry. No public production enrollment, actual Auth integration or production Flutter redesign is adopted. Website checks and their limits are in `design-concepts/smarthatch/README.md`. |

| D19 | Kath explicitly approved P1–P6 in conversation, 2026-11-02, for `Q07_Provider_Session_Binding_Policy_0.2.md` (received at `C:\Users\ACER\Downloads\Q07_Provider_Session_Binding_Policy_0.2.md`, SHA-256 `ba7f4d082ee9f7916829e7c44f75a5a192c26d6324b06e588b9b07b6992cad8c`). Design: self-service signup, one-time email verification, ordinary email/password login, one-time team account-to-record assignment, no phone/installation approval or routine session reapproval; protected logout/local isolation and account-scoped History retain evidence/result-integrity safeguards. | Kath's design approval only, not a joint signature, formal API adoption or implementation authorization. Replaces her earlier invite/OTP/session-pinned account-access recommendations and D08 restriction for current planning only. Unchanged M01–M08/manual-result 0.2 semantics remain preserved; affected authorization/actor compatibility requires review. Hosted configuration, SDK/native behavior and email delivery remain unverified; no domain available per Kath. Gmail SMTP/App Password eligibility is evaluation only. Implementation/verification NOT RUN; no accounts, credentials, config changes, purchase, deployment or hardware work authorized. |

| D19 | Kath's follow-up website screenshot correction (conversation, 2026-11-02): readability must not become blanket enlargement; preserve responsive layout, visual hierarchy and balance. | Refines D18's website presentation only: centered bounded content, restrained headline/control sizing and smaller illustration proportions while preserving readable body copy and independent demo flows. Implemented in the concept's existing HTML/CSS, with viewport-check evidence in its README. No production Flutter theme changes or hardware/data operations. |

| D17 | Kath's completed-batch screenshot and monitoring follow-up (conversation, 2026-11-02): completed details should show saved results rather than current-reading/connection warnings; Incubation day and Egg turning should be paired like Temperature/Humidity; make reading freshness and warning location clear. | Completed details no longer request current sensors/presets or show monitoring/progress. Monitoring pairs day/turning responsively and labels reading freshness directly above the reading tiles, with separate actionable warning cards below the overview. Verified freshness is not inferred from receipt time and no acquisition timestamp/threshold is invented. This is a scoped layout/status fix, not completion of the proposed app-wide visual redesign or real hardware integration. Report 27 records separate tests/build outcomes. |

| D20 | Kath's website reference and follow-up (conversation, 2026-11-02): explicitly use Poppins, replace the single-phone art with a layered three-phone composition like the supplied reference, and include actual project incubator photos from the assets. | Separate website-concept presentation only. Poppins, three illustrative phones and front/side project photography are implemented in `design-concepts/smarthatch/`. The two original physical-incubator assets are referenced read-only and explicitly allowed by the temporary preview server. Photos are not live feeds or proof of safety/integration; no current production screens were inspected to create the mockups. Existing APK/Auth/demo boundaries remain. |

| D21 | Kath's app-adoption preview request (conversation, 2026-11-02): preserve the website landing and planned login/signup; revise only the website workspace to show the website's polish applied to achievable existing app features, without changing current Flutter UI, database/backend or Arduino/hardware. | Read-only inspection of current app workflows supersedes the original independent-concept no-inspection restriction for this workspace revision only. The preview now follows Home/Species/History, current 6–12 setup validation, manual checklist with unavailable Start, compact monitoring, legacy record-completion/count/readback presentation, History and profile/settings limitations. Login/signup remain a separately planned account flow, not implemented Auth. Fixtures and a consolidated evaluation notice remain isolated. No production migration, schema addition, lifecycle adapter, connection or occupied-batch intervention is authorized. Source map and separate browser verification are in `design-concepts/smarthatch/README.md`. |

| D22 | Kath requested an app version of the adopted website concept, explicitly “a preview only” (conversation, 2026-11-02). | Implemented outside the repository as a separate offline Android WebView wrapper, `com.smarthatch.preview` / SmartHatch Preview, not a production Flutter build or adoption into the current app. Bundled sample screens/fonts/images; no Internet/Bluetooth/storage permissions, real Auth, backend or hardware access. Temporary preview APK download is separately allowlisted; the production APK landing placeholder remains unchanged. Build/signatures/permissions and browser-bundle checks passed; Android installation/runtime/physical checks NOT RUN (no device or AVD available). Sources, artifact hash and verification are in `C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-android-preview\README.md`. |

| D23 | Kath's clarified approval (conversation spanning 2026-11-02–03): landing first, then local signup/login, empty per-user workspace and a complete simulated incubation journey; remove evaluation/design banners and reviewer controls. After explanation, Kath explicitly approved the neutral **Virtual incubator** identity for generated readings and simulated Start/progress. | Supersedes D18/D21's read-only account fixtures, seeded batches and disabled Start **only within the isolated virtual edition**, not production Flutter or physical control. Local accounts/history persist per app/browser/device, with no cloud sync, email service, Supabase or Arduino access. Signup uses salted password/recovery verifiers and a one-time local recovery code. Virtual clock/turns/readings/stages are non-production scenarios, not approved control profiles. Android 0.3 keeps the separate package/signing identity with private WebView DOM storage and no requested permissions. No real app UI/backend/hardware changes authorized. Current source/storage/build/verification boundaries are in `design-concepts/smarthatch/VIRTUAL_EDITION.md`. |

| D24 | Kath's landing-card naming correction (conversation, 2026-11-03): show **Chicken** as the upper descriptor and **Manok** as the main local name, consistent with Itik/Pugo; link reads “Explore Manok”. | Website landing copy only. The internal `chicken` species key, app/profile names, numerical presets, species behavior and production Flutter remain unchanged. Public HTML verified updated; the already-built APK is not silently replaced for this copy-only correction. |

| D25 | Kath approved a single main SmartHatch video combining a brief what/why introduction with a practical farmer/app/hardware workflow, maximum three minutes, and authorized use of new captures in `assets/actualvids/` (conversation, 2026-11-03). | Media presentation only. `docs/video/SmartHatch_Overview_And_How_It_Works_Combined.mp4` is a separate 174.33-second landscape edit with the existing Rosa voice, actual candling/tray footage, labeled app previews and explanatory diagrams. Earlier videos and source captures are preserved. Phone/incubator imagery does not establish Bluetooth integration; no live-batch intervention, application/firmware/backend change, physical test or safety approval is authorized or inferred. Narration, source boundaries, rebuild and video validation are recorded in its `_Notes.md` and `docs/video/README.md`. |

### D25 media refinement — received 2026-11-03

Kath requested the original three-chamber photograph with spoken-name zooms,
current app UI throughout, source-only enhancement of the blue mist outlet in
`IMG_5855.MOV`, and the official study title/logo at both ends. This supersedes
the earlier no-full-title preference for the combined video only. Implemented in
`docs/video/refine_combined_current_ui.py`; isolated current-widget capture test
and final video decode passed. Runtime/audio are unchanged; source mist remains
faint and no artificial vapor is added. This is media presentation, not app
integration or physical verification. See the combined video notes.

Kath’s subsequent media-only follow-up requests sample connected monitoring
followed by a disconnected state, plus the named water/mist assembly image.
Implemented as explicitly labeled fictional current-widget snapshots and a still
from the supplied UUID MP4 alongside outlet footage. This extends D25 media scope
only, not production adapter behavior. Capture test, full video decode and
unchanged AAC hash verification passed; no hardware connection was made. Latest
renderer: `docs/video/refine_combined_monitoring_demo.py`.

### D26 — landing video publication, received 2026-11-03

Kath supplied `C:\Users\ACER\Downloads\SUPER FINAL VIDEO.mp4` and explicitly
requested adding the final video to the landing page and redeploying the website.
This supersedes the prior no-video deferral for the website only. Original media
is preserved in the isolated concept; responsive controls and a poster are added,
without autoplay. Redeployed to https://smarthatch-virtual.vercel.app/#watch.
The existing APK remains unchanged; no production Flutter/backend/firmware or
physical-batch operations authorized or performed. Exact media hash and separate
browser/public deployment verification are in
`design-concepts/smarthatch/VIRTUAL_EDITION.md`.

### D27 — streamlined landing and repository-based web workspace, received 2026-11-03

Kath identified landing-page redundancy after the final video was added and asked
to view the current repository app UI/UX in the deployed website after login.
Implemented only in the isolated website: remove repeated process/features/signup
blocks; recreate the current Flutter screens' hierarchy, tokens, navigation and
settings presentation in HTML/CSS. This supersedes the previous wide editorial
workspace layout only, not the approved local-account/simulator boundaries.
It is not an actual Flutter web build. Retain local accounts/history, Virtual
incubator identity and explicitly virtual Start; no real Auth/cloud/hardware
integration. Native/source-only unavailable features remain honest placeholders.
Production Flutter/backend/firmware and APK are unchanged. Source map, deliberate
differences, local checks and same-alias redeployment evidence are recorded in
`design-concepts/smarthatch/REPOSITORY_UI.md`.

### D27 refinement — personal greeting preserved, received 2026-11-03

Kath explicitly requested preserving Home's good-morning greeting with her name.
The website header now includes a local-time morning/afternoon/evening greeting
and the signed-in account's first display-name component, alongside the existing
brand, date and profile shortcut. This supersedes the source-alignment's removal
of that greeting only; no Flutter, data schema, simulator or APK changes. Verified
with 19 isolated browser checks and redeployed to the same Vercel alias; see
`design-concepts/smarthatch/REPOSITORY_UI.md`.

### D28 — revised website/APK and motion, received 2026-11-03

Kath explicitly requested revising/redeploying the website and creating a new APK
with its revised content, then requested animations for the phone/APK and logo.
Virtual 0.5 packages the streamlined landing, original final video, repo-based
workspace and preserved greeting; adds phone illustration/logo motion and light
workspace transitions with reduced-motion support and a Pause animations control.
Supersedes the earlier no-APK-rebuild boundary for this release only. Same isolated
package/signing/local-storage identity, no requested Android permissions or network,
backend, production Flutter or hardware integration. Video is bundled offline with
explicit asset/MIME/CSP/range handling. Website redeployed to the same Vercel alias;
old 0.4 download preserved. Build, host, browser and public-download verification
are separate from NOT RUN native phone playback/installation/accessibility tests.
Artifact hashes and current evidence are in `design-concepts/smarthatch/VIRTUAL_EDITION.md`.

### D29 — APK-only owner-reported offline incubation, received 2026-11-04

Kath requested changing only the APK; the existing Vercel website must remain.
She supplied Chicken/12 eggs, start 26 October 2026 at 8:00 AM, reported Day 10/21,
last temperature 36.3 °C/humidity 51%, and reading date 4 November 2026 (no time).
Approved display scope: show the ongoing report, last saved values/date, start and
estimated hatch, prominent not-updated warning; block another incubation; remove
Virtual incubator/Local records/Website header and unsupported profile options;
add a farmer guide. Supersedes the APK's simulated journey only, not the deployed
virtual website, production Flutter or actual integrations. Operator-reported
values retain provenance and are not controller-confirmed or live. Turning remains
unknown; the reading time is not invented. The APK cannot receive Bluetooth or
refresh when nearby; no physical/cloud Start, Finish, registration or writes.
Legacy simulated records are preserved separately, not relabeled as actual history.
See `docs/handoff/2026-11-04/owner-reported-incubation.md` and
`design-concepts/smarthatch-offline/README.md` for source facts and verification.
Implemented as SmartHatch Offline 0.6 in a separate external Android build; release
build/package and local browser/host checks passed, with a matching APK-only public
download. Vercel source/public hashes remained unchanged. Native device tests NOT RUN.

### D30 — APK-only animation view, received 2026-11-04

Kath selected an animated demonstration and requested “Ongoing incubation”, Day
10/21, scenario time 4 November 2026 12:30 PM, 1/6 turning display, gradual 35–33 °C
and 55–50% changes, and a simplified monitoring footer ending at View History.
She requested no “Simulated readings” phrase. A compact **Animation preview** mode
identity is retained to keep generated values separate from actual measurements;
no stale warning appears in that identified animation mode. The 1/6 display is a
preview scheduling assumption (8 AM reset, four-hour interval), not confirmation
of actual turns or adopted controller reset semantics. Underlying owner-reported
data and 0.6 source/artifact remain unchanged; animation values are not saved as
records or sensor evidence. Supersedes 0.6 presentation only within this new APK,
not the unchanged website, real app, hardware or any logging/integration contract.
Source, artifact hash, verification and limitations are in
`design-concepts/smarthatch-animation/README.md`.

### Backend responsibility acceptance — received 2026-11-04

Kath explicitly accepted future Flutter and Supabase backend development
responsibility so Cha can focus on the paper. See the
[attributed acceptance and limits](../handoff/2026-11-04/backend-responsibility-acceptance.md).
This supersedes pending future-responsibility acknowledgment in the Nov-3
handover documents, not their separate package/risk/checkout acceptance gates.
Preserve Cha's contributions; Ally retains firmware/hardware responsibility.
No renewed Cha approval is required merely for ordinary app/backend ownership
decisions. Hosted admin/assignment authority, shared contracts, implementation
scope, deployment and physical testing remain separate. No runtime change or
test was performed for this record.

### ADMIN-UI-01 — simple administration screens, 2026-11-05

Kath explicitly requested a simple admin side in conversation and asked how admin
login should work. This expands the earlier farmer-only interface scope; it does
not grant production Auth/database/configuration or hardware-operation permission.
Implemented an isolated, explicitly fictional Flutter UI under
`lib/screens/admin/admin_preview_screen.dart`, launched through
`lib/admin_preview.dart`, with user search, confirmed in-memory assignment/removal
and session-only activity. Normal startup/navigation and existing records remain
unchanged. Intended live design: same APK, normal login, separately provisioned
server-enforced admin capabilities; no hardcoded credentials or signup role selector.
Real admin login/provisioning, role enforcement, persistent audit and assignments
are NOT IMPLEMENTED by this task. See `docs/ui/ADMIN_PREVIEW.md`.
Initial formatting passed. Kath then corrected the preview's theme mismatch:
the preview now reuses `SmartHatchApp` with an isolated home override, including
the actual Poppins/component theme. Default production navigation stays unchanged.
A shared-theme regression test was added. Follow-up formatting, focused widget
tests and analysis were attempted but timed out; no verification PASS is claimed
for this correction. APK/native/remote/hardware verification NOT RUN.

### D31 — website aligned to Day 11 APK and supplied video, received 2026-11-05

Kath explicitly requested updating the website with the current Day 11 APK
contents, adding `C:\Users\ACER\Downloads\ACTUAL.mp4` on the landing page, and
deploying to the existing Vercel site. This supersedes earlier website-unchanged
restrictions for this release only, not production Flutter/backend/firmware or
hardware boundaries. The website uses the APK layout with a fixed snapshot and
not-live warning; no newly verified 9 AM measurements, distance detection or
Bluetooth receiver is inferred. Unknown physical turns remain unknown. Local
accounts and earlier virtual History are preserved separately. The new recording
is added beside the existing overview, without autoplay. APK artifacts are not
modified or newly published. See `design-concepts/smarthatch/WEBSITE_DAY11.md` for
verification and separate deployment status; authorization alone is not a PASS.

### ADMIN-WEB-01 — combined farmer/admin demo, 2026-11-06

Kath clarified that admin should retain all farmer screens plus administration
tools, using the same login/app, and requested sample screens in the existing
website with `lib/theme/app_theme.dart` styling. Later explicitly selected
**Keep local preview only**, not publication. This supersedes the separated
admin-preview presentation direction only. Website Home/Species/History/profile
and the existing not-live snapshot are preserved; demo admin Home adds farmer
review, confirmed fictional record assignment/removal and session-only activity.
Role selector is explicitly a demo control, never a real authorization grant;
no hardcoded privileged account, backend writes, hardware or production Flutter
changes. Admin fixtures are separate from actual/local account and batch records.
JS syntax check and 7 local tests passed; 10 browser behavior assertions passed.
New admin screens passed 12 constrained-content overflow checks, not physical or
full viewport certification; screenshot blocked by desktop visibility. See
`design-concepts/smarthatch/ADMIN_DEMO.md` for tooling, scope and remaining limits.

### ADMIN-WEB-01 navigation refinement — 2026-11-06

Kath requested Manage Farmers on its own screen and sidebar navigation for the
website, reserving bottom navigation for the Android app. Supersedes the local
demo's inline Home admin tools and website bottom tabs only. Implemented a wide
website workspace, persistent desktop sidebar, narrow-screen side drawer and
separate admin management hub. Shared farmer pages remain accessible to admin;
farmer preview has no admin navigation. Local-only publication boundary remains.
8 local tests passed; 14 browser assertions passed. Drawer focus initially failed
because of delayed CSS visibility; corrected and rechecked. No production Flutter,
backend, APK, deployment or hardware changes. Evidence/limits: website ADMIN_DEMO.md.

### ADMIN-WEB-01 usability refinement — 2026-11-06

Kath requested correcting the demo's pieced-together UI/UX. The local website now
opens Manage Farmers directly to a searchable/filterable semantic account table,
with details, review/confirmation assignment and a compact access timeline.
Removed redundant menu/card loops, reduced repeated demo notices to a compact
disclosure/role switch and consolidated website styling; preserves original theme,
personal greeting, snapshot provenance and unverified/unauthorized restrictions.
This supersedes the admin hub/interstitial presentation only. 10 local tests,
16 browser behavior assertions and 40 responsive iframe viewport checks passed;
not physical/native/security or panel acceptance. Local-only publication boundary
remains; no production Flutter, APK, backend, hardware or deployed-site changes.
See website `ADMIN_DEMO.md` for exact checks and screenshot limitations.

### ADMIN-WEB-01 pinned navigation and orange titles — 2026-11-06

Kath requested a sidebar that never closes and selective orange headings. The
local website replaces the prior small-screen drawer with persistent navigation:
full sidebar on desktop/tablet and accessible 72 px icon rail at <=600 px. Removed
menu/close/backdrop/inert/focus-trap behavior; no Flutter bottom-nav change. Page
titles/cream-surface section labels use #A84200 from the theme for contrast, white
panel headings #C24E00, body text neutral and warnings/errors unchanged. 48 final
responsive browser checks passed across six viewport widths/eight screens. Initial
11-case local suite and final color-assertion rerun both passed. This
supersedes drawer presentation only, not role/security/data policies or local-only
publication. See website ADMIN_DEMO.md. No deployed/backend/hardware changes.

### ADMIN-WEB-01 account controls and greeting — 2026-11-06

Kath requested eye-icon visibility controls for both password and confirmation,
black greeting with orange name, appropriate centering, and clarification of
account/day behavior. Local website implements independent accessible eyes for
signup/login/recovery, centered single-scroll dialog and branding/profile/detail
alignment without centering form/table labels. Greeting phrase is #121212, escaped
first name #A84200. The requested black greeting supersedes the all-orange Home
heading only. Other titles retain orange. Existing browser-local account storage
is preserved; no device binding or cloud sync added. Day 11 remains an explicitly
labeled fixed snapshot, not a live elapsed calculation or original-Start proof.
14 Node tests, 18 account-dialog checks and 72 responsive workspace checks passed;
not physical-device/accessibility/security certification. Original running batch,
production app/backend/APK and local-only publication boundary remain unchanged.
See website ADMIN_DEMO.md for evidence and exact scope.

### ADMIN-WEB-01 estimated elapsed days — 2026-11-06

Kath explicitly requested elapsed-time day counting in the local website demo.
Supersedes the fixed Day 11 day display only: estimate derives from the already
recorded owner-reported 2026-10-26 08:00 PHT Start plus the browser device clock,
not trusted controller/RTC evidence. Day 1 + completed 24-hour periods, uncapped;
invalid/pre-Start clock returns unavailable, no invented Day 1. Home/monitor/current
History share a pure calculator and targeted 30-second/visibility/pageshow updater;
no full-page replacement or form reset. Old sensor values/timestamps and snapshot
metadata remain separate and not live; no Start/Stop/registration/completion,
ownership rewrite or legacy-record mutation. 29 local tests, 14 browser assertions
and 72 responsive checks passed. Local-only website scope; production Flutter,
APK, backend, real-time trust and hardware verification remain unchanged/NOT RUN.
See website ADMIN_DEMO.md for implementation and exact verification boundaries.

### ADMIN-WEB-01 canonical website URL — 2026-11-09

Kath instructed that the canonical live site is **https://smarthatch-project.vercel.app**
and that `smarthatch-virtual.vercel.app` should no longer be used in references.
The Vercel project rename to `smarthatch-project` was already recorded in the
website README; the old alias still serves the same deployment but is legacy.
Current production deployment for this release: `dpl_2ZSFywGccT9re4oqU9i5ju3sM8YW`
(READY). Verified live: `Admin sign in` present, `fonts.css`/`elapsed-time.js`/
`admin-config.js` return 200, Poppins with 4 faces, no demo copy in visible text.
Administrator accounts remain per-browser and are created by the visitor through
**Set up administrator access**; none are seeded. Documentation and future
references use the `smarthatch-project` domain. No Supabase, APK or hardware change.

### ADMIN-WEB-01 release preparation — 2026-11-07

Kath asked to publish the site and remove the demonstration scaffolding. Removed
the role-preview switch, demo disclosure panel and all "DEMO"/"fictional"/"sample
farmer"/"in preview" copy; administration screens now use realistic account names
and Chicken Batch 01. Administration is reached only through an **Administrator
sign in** button requiring email and password; unknown accounts, wrong passwords
and accounts without the administrator role are rejected, and a one-time setup
creates the administrator account in that browser and then hides itself. Role comes
from the signed-in account, never a client toggle; farmer accounts receive no
administration navigation or pages. One honest sidebar note remains: preview build,
sample data, no live incubator connection. 34/34 local tests pass and the staged
release holds 33 explicitly selected public files with no secrets. Deployment was
initially blocked here (no `vercel` CLI or stored token); it was completed on
2026-11-09 after Kath approved a Vercel device login — see the canonical-URL entry
below. No Supabase, APK or hardware change occurred.

### ADMIN-WEB-01 Poppins typeface correction — 2026-11-07

Kath reported the website no longer appeared in Poppins. Diagnosis: the preview was
opened via a generic static server that could not serve the bundled Poppins TTFs,
and the legacy stylesheet still requested Manrope for headings, so text fell back to
a system sans-serif. Correction is presentation-only: new `fonts.css` declares the
four local Poppins faces and applies one family to body, controls, headings, brand,
phone art and account dialog; linked before `style.css` and added to preview/staging
allowlists. Verified `/fonts.css` 200 with four faces, SemiBold TTF 200, all 193
sampled elements computing to Poppins, and 30/30 local tests including a new
regression guard. No content, layout intent, data, security, backend, APK or
hardware behavior changed; publication remains local-only.

### SHARE-01 — shared incubator access, approved design v0.2, 2026-11-07

Kath requested that multiple emails access one incubation (owner away; trusted
relative or farmers monitoring) and selected **owner + monitor**, with monitor able
to record the manual result.

**Kath approved the design agreement on 2026-11-07** and answered all six open
questions; [v0.2](../contracts/SmartHatch_Shared_Incubator_Access_AGREEMENT_v0.2.md)
is the approved version (v0.1 draft preserved). Recorded answers:

1. Monitor submits a **provisional** result; the batch only shows Completed after
   **owner approval**. Until then History shows *"Waiting for owner confirmation"*.
2. Invitation expiry: **7 days** accepted.
3. Monitors see **only incubators explicitly shared** with them.
4. Owner gets a persistent **Notifications** area; actionable items carry
   **Approve / Disapprove** buttons that open the result for review.
5. **Email verification is required** before a monitor gets access.
6. Maximum **5 monitors** per incubator.

Scope is **Flutter frontend + Supabase backend only**; Kath confirmed no hardware
or firmware work is involved, so no separate Ally review is required for this
feature. This approval covers design only — no schema, RLS, migration, screen,
notification, deployment or firmware change is implemented. Implementation must
target `smarthatch-test` under a separately scoped plan. Account-scoped queries,
anonymous-startup removal, custom SMTP and Bluetooth delivery remain separate gates.

### D31 — login gate before the main app, received 2026-11-09

Kath chose a **login gate at the door** instead of signing in only when starting a
batch: the public landing page keeps the species/overview content, and an account
is required before entering Home, Species-in-app, History, incubation or settings.
Anonymous in-app sessions are therefore not part of the target design.

Consequences and boundaries: startup must stop silently creating an anonymous
session; the existing running batch must be linked to Kath's account by
assignment, never by a new Start or duplicate batch; sign-up still requires
one-time email verification. The public landing page is presentation only and
grants no record, batch or hardware access. Implementation, hosted Auth/redirect
verification and the guest-to-account migration question remain NOT RUN; the
built account screen is still unwired.

### D32 — roles: owner/admin plus invited monitor, received 2026-11-09

Kath remains the **owner/admin** for the current incubation and will invite
capstone members as **monitor** accounts. This confirms the role assignment in
the already-approved [SHARE-01](#share-01--shared-incubator-access-approved-design-v02-2026-11-07)
design (v0.2, 2026-11-07); it does not replace it. Monitor capabilities stay as
approved there: visibility of only explicitly shared incubators, ability to
submit a **provisional** manual result that becomes Completed only after owner
approval, maximum five monitors, seven-day invitation expiry, and email
verification before access. Monitors cannot start, change settings, assign
records or act on hardware.

Boundaries: a role is only real when enforced server-side (RLS/RPC), not by
hiding buttons; the admin role must never be self-assigned or chosen at sign-up;
assignments, role changes and monitor submissions need attributable records.
Invitation delivery depends on the still-undecided email sender. No production
Auth, schema, RLS or account provisioning is authorized by this record.

### D41 — supplied Uno/ESP32 selected firmware direction, received 2026-12-03

Kath supplied `Downloads/arduino.ino`, `Downloads/esp32-fixed.ino` and
`Downloads/action-summary.md`, stating these are the current Uno/ESP32 hardware
codes intended to be final, with servo motor code to follow.
For this supplied implementation, Uno -> UART -> ESP32 -> Wi-Fi -> Supabase
supersedes D01's HC-05/Android bridge selection. Do not continue describing
Bluetooth as a requirement for this selected telemetry path.

The Uno performs local sensor/relay control; ESP32 forwards readings and sends
RTC messages to Uno. The supplied code has no app-to-controller Start/settings
interface. Selection is not safety acceptance, exact flashed-image matching,
compile verification, or proof of real sensor delivery to the database.
The November-23 summary explicitly says real sensor delivery was not verified.
Servo attach/home exists; automatic turning does not.

Exact SHA-256 identifiers and source findings are in
[`../hardware/2026-12-03-uno-esp32-source-review.md`](../hardware/2026-12-03-uno-esp32-source-review.md).
Original attachments remain external because the ESP32 source contains
credentials. No copying of credentials, hosted operation, wiring, flashing or
powered test is authorized or performed by this review.

### D43 — device ingestion credential: per-device token, no HMAC, received 2026-12-08

Kath sent the device-credential decision to Ally on 2026-12-08. A board
authenticates to the device-facing ingestion path with:

- **`X-Device-Token`** — a per-device bearer token, 64 lowercase hex, unique to
  each board, not shared between devices.
- **`X-Device-Id`** — external device name matching `^[A-Za-z0-9_-]{1,128}$`,
  resolved server-side to `trusted_devices.id`. Identity never comes from the
  request body and the internal UUID never sits on the board.
- **`X-Request-Nonce`** — fresh random hex, 32 characters, for every attempt.
- **`X-Request-Timestamp`** — UTC ISO-8601 with milliseconds and `Z`, accepted
  within ±15 minutes.
- **`Authorization: Bearer <anon/publishable key>`** — platform transport only;
  it confers no database privilege.

Server side, the token is stored only as `sha256(token)` in lowercase hex in
`trusted_devices.hardware_key_hash`, and `schema_version` is the **number** `1`.
The token lives in the ESP32's NVS. **SNTP synchronisation before upload is
mandatory**: if the board's clock is untrusted it must not upload with a
fabricated timestamp. No service-role key is involved anywhere in this scheme.

This resolves DR-1 (per-device credential) and DR-2 (no HMAC) in
[`../hardware/2026-12-08-ally-device-interface.md`](../hardware/2026-12-08-ally-device-interface.md)
(§3.1 headers, §9 decisions). The earlier proposal is **superseded**: one global
`HARDWARE_INGEST_KEY` in `X-Hardware-Key`, plus `X-Request-Signature` =
HMAC-SHA256 over length-prefixed timestamp/nonce/device id/body hash. Neither
`X-Hardware-Key` nor `X-Request-Signature` is to be implemented. DR-4 is narrowed
(SNTP is now a prerequisite) but its exact skew and clock-discipline rules stay
open, as do DR-5…DR-14.

Boundaries: a credential decision is not an implemented endpoint. No Edge Function
is deployed, no firmware is changed, flashed or tested, and `trusted_devices`
remains empty. Device registration, token issuance/rotation/revocation, and
storing the token in NVS are separate implementation work; nothing here authorizes
hosted writes, deployment or a physical test. No token value is recorded in this
register.

Numbering note: D42 is already referenced as used by existing records
(`docs/contracts/`, `docs/planning/`), so this entry takes the next free number,
D43.

**Amendment 2026-12-10:** the canonical device credential header is
`X-Device-Key`; `X-Device-Token` (the name above) remains accepted as an alias.
The credential value, `sha256` storage and the no-HMAC rule are unchanged. See
the D44 entry below. No new owner signature is recorded for the rename.

### D44 — admin-managed incubation settings and canonical device key header, recorded 2026-12-10

This entry records the settings backend scope for the local branch
`feat/telemetry-settings-backend` and amends D43's header name. It is not a new
owner approval, a hosted deployment or a physical-Start claim; no signature or
vote is invented.

**Admin scope.** Incubation parameters (species presets and per-batch
overrides) are writable only by an explicitly granted, verified, non-anonymous
account:

- `incubation_admin_users.scope = 'catalog'` — may save species presets
  (target temperature/humidity, incubation days, turning interval, lockdown
  day, device profile code) through `admin_upsert_incubator_preset`.
- `scope = 'operations'` — includes catalog and may also override one Active
  batch through `shared_save_batch_settings`.
- Owners keep authority over their own batch's settings. Monitors, strangers,
  anonymous and unverified accounts cannot write. Grants are server-side rows
  in `incubation_admin_users`, never client-inserted or self-assigned.
- Preset and batch-settings writes require a recorded reason (10–500
  characters) stored in `incubation_access_audit.detail` in the same
  transaction as the write.
- `incubator_presets` remains SELECT-only for clients; no direct client write
  grant or write policy is added.

**Per-batch storage.** A read-only TEST preflight on 2026-12-10 verified that
`active_settings` already has `session_id` and `owner_user_id` and the
`active_settings_select_batch` policy. That per-batch model is reused:
`active_settings` remains the settings table, extended additively with
`turning_interval_hours`, `lockdown_day`, `updated_by` and `updated_at`. No
`incubation_batch_settings` table is created. Writes are RPC-only and keep the
session owner as the settings owner, including operations-admin overrides.

**Catalog seed.** TEST's `incubator_presets` was empty. Migration
`20261210090300` seeds Chicken (37.5 °C / 55 % / 21 days / 4 h / lockdown 18),
Duck (37.5 / 65 / 28 / 4 / 25) and Quail (37.5 / 58 / 18 / 4 / 15) from the
app's approved defaults, and conditionally grants the owner-supplied TEST
operator `admin@gmail.com` (`4520064b-d0ee-4b0b-8547-a0150a5df7cf`) the
`operations` scope when that auth account already exists. The grant is a
TEST-only bootstrap, not an app default; no credential is stored.

**Start.** The existing 6-parameter `start_incubation` is left in place. An
8-parameter overload adds turning/lockdown, writes the same `active_settings`
row shape, and enforces one Active batch per owner (TEST has several Active
sessions, so no project-wide Active rule is asserted). The new parameters have
no defaults so a 6-key RPC call cannot become ambiguous with the existing
function. No global single-active index is created.

**Device key header.** The canonical device credential header is
`X-Device-Key`, matching the existing `sensor-ingest` proxy. `X-Device-Token`
is accepted as an alias by the `device-settings` proxy. Both carry the same
per-device bearer value; sending both with different values is rejected. The
token is still stored only as `sha256(token)` hex in
`trusted_devices.hardware_key_hash`, and no HMAC/signature header returns.

**Device settings read.** `read_device_settings_v2` is service_role only and
returns the effective settings plus `settings_version`, a deterministic md5 of
the five values and the row's `updated_at`. Batch override (the session's
`active_settings` row) wins over species preset; neither present is `none`.
The version is stable between writes and changes on every write, so a board
can dedupe polls without trusting timestamps. No secret, internal device UUID,
owner id or nonce is returned.

Status and boundaries: migrations `20261210090000`, `20261210090100`,
`20261210090200` and `20261210090300`, the `device-settings` Edge Function and
the local SQL assertions are written locally only. They are not applied to
TEST or MAIN, not deployed, and not verified against a hosted database or a
physical board. `start_incubation` is a cloud lifecycle RPC; it sends no
controller command and does not prove physical Start. Device token
issuance/rotation, populating `trusted_devices` and firmware changes remain
separate work.

## PUB-20261227 — source PR/merge and existing Vercel integration

The user requested publishing the imported SmartHatch updates in a PR and merging
them so teammates can pull from `kabicodo-dev/egg_incubator_app` (2026-12-27).
PR [#89](https://github.com/kabicodo-dev/egg_incubator_app/pull/89) imports upstream
revision `46351aa` onto this repository's `main` history and preserves main-only
material. When informed that the connected Vercel integration had created a
preview and merging could update the live website, the user explicitly selected
**Allow website update** rather than a source-only merge.

Scope: commit/push the dedicated integration branch, PR/merge after checks pass,
and permit the **existing** Vercel integration's automatic website update.
No production/test database access, migration, Auth/RLS/configuration change,
firmware flashing, device connection or powered test is authorized by this
publication decision. The effort remains **smarthatch-test only**; the production
**egg incubator** database is out of scope. Firmware safety findings remain open;
publishing or deploying the source does not approve hardware use or establish
successful website deployment. See the
[intake review](../reviews/SmartHatch_Upstream_Intake_2026-12-27.md).

## OWN-20261227 — current coding and firmware/hardware contacts

Source/status: Kath's explicit answer in the 2026-12-27 conversation states that
she and Cha now do all coding, including firmware/hardware work, and Ally is no
longer the current working/approval contact. Record this as Kath's current
responsibility direction, not Cha's personal acceptance or an invented division
of work. It supersedes older current-owner/contact statements (including the
2026-11-04 firmware/hardware reservation to Ally and Cha paper-only guidance).
Route current work and approval questions to Kath and Cha.

Preserve historical facts: Ally programmed the completed standalone batch;
dated reports, reviews and Cha/Mary's contributions remain attributed. This
does not rewrite historical review dispositions or establish a matched image.

Scoped safety is unchanged: no deployment, cloud/database action, connection,
serial opening, reset, flashing, wiring, powered/egg test or new physical
clearance follows. Kath says the user will do hardware testing; that is not
authorization for agent operations. The stable Uno heater-ON-on-DHT-failure
finding and advanced true override flags remain powered-testing blockers;
require source review/correction and safety prerequisites before separately
scoped supervised bench validation. Documentation only; no runtime change or
new test result is claimed. See the
[Cha handoff](../handoff/2026-12-27/cha-update-and-test-handoff.md).

## FWFAIL-20261227 — authorized Uno source fail-safe correction

Kath explicitly requested implementing the stable heater-OFF-on-sensor-failure
change and disabling both advanced forced-on defaults, compiling/testing the
sources, and publishing/merging a new PR after checks pass. Startup validation
also keeps stable heater/humidifiers OFF until the first valid sample and preloads
inactive relay outputs before OUTPUT/peripheral delays. Non-finite sensor values
are rejected in both variants. Pin mappings, numeric targets, servo/turning/UART
behavior and the advanced three-failure retry policy are not redesigned.

This supersedes the earlier intake/OWN-20261227 statements about those unsafe
**source defaults** only once the corrected revision is identified. It does not
change an already-flashed board, establish a physically safe image or close the
power-arrangement/independent-overtemperature prerequisites. Kath and Cha are the
current coding contacts. Their plan to connect a laptop does not grant an agent
automatic upload, serial opening, reset, flashing or actuator authority.

Implementation/test boundaries and exact outcomes:
[Uno verification record](../hardware/2026-12-27-uno-failsafe-verification.md).
No database access, migration, hosted deployment or hardware operation is included
in this source correction.

## Current operating context — not a new contract approval

### ENV-01 — test and final backend targets, received 2026-11-06

Kath identified **smarthatch-test** as testing only and **egg incubator** as the
separate final project, then supplied test dashboard reference
`zbwntspdecngnicllwlw`. Standard test API URL:
`https://zbwntspdecngnicllwlw.supabase.co`. Use it for the isolated development
launcher; no final-project fallback or existing-.env target assumption. Public
target identification is not authorization to alter hosted Auth/RLS/schema or
operate the occupied controller. Local account/configuration checks do not imply
live access or native/hardware verification. See the
[execution record](../handoff/2026-11-06/hardware-readiness/README.md).

| ID | Recorded fact / working boundary | Qualification |
| --- | --- | --- |
| C01 | Kath reports eggs already incubating autonomously on the Arduino; **Ally programmed it**. S8. | Do not ask the programmer's identity again. Exact uploaded firmware version is not yet matched to the reviewed candidate. Review NOT FLASHED/no-upload-record statements do not negate the prior programming. |
| C02 | App not connected; RTC/Bluetooth not physically tested, per Kath. S8. | Autonomous temperature/humidity/turning are reported, not a newly independently verified physical PASS. Do not claim connected monitoring or use this record's date as incubation Start. |
| C03 | Preserve the same already-running batch; no second Start/duplicate registration or disruptive development experiment. S8/Cha's response. | Existing-batch registration is proposed, not implemented/adopted. Preserve reported facts and uncertainty separately from original controller-confirmed Start/identity. Missing app connection alone proves neither absence nor presence of device batch evidence. |
| C04 | Owner-reported batch record, received 2026-12-07: start **2026-10-26**, completed **2026-11-18**, **4 of 6 eggs hatched** (Kath
corrected the count on 2026-12-07: 6 eggs incubated, not 10; production row
id 5 corrected to 6/4 the same day via Kath-run dashboard SQL after the app's
database user was refused (Completed rows are frozen for anon by design —
REST PATCH matched 0 rows, upsert/delete returned 42501); the pre-existing
31-October production test-artifact row id 4 (6 eggs, 5 hatched, ~4 h
duration) was removed in the same owner-run statement; both read-back
verified 2026-12-07);
the incubator is now **off** after batch completion. | Operator-reported dates, not controller-confirmed; not independently verified. Recorded in production `incubator_sessions` as row **id 5** on 2026-12-07 via Kath-approved single REST insert (read-back verified; pre-existing test row id 4 untouched; no schema/migration change). Running-batch physical protections are historical for this batch; C01–C03 record-integrity rules and outstanding hardware safety prerequisites (independent overtemperature protection, power-arrangement review) remain unchanged. |
| C05 | Production Auth cleanup, Kath-approved and run 2026-12-07: 65 anonymous guest accounts (`is_anonymous`) deleted from `auth.users` via dashboard SQL; before **69 users / 65 guests** (oldest 2026-09-14), after **4 users / 0 guests** (verified with the same count query). No app table has a foreign key to `auth.users` — only Supabase auth-internal tables (identities, sessions, MFA, OAuth, WebAuthn, SCIM), handled by Supabase — so no batch/settings/reading rows belonged to guests. Guests came from the base checkout's startup `signInAnonymously()` in `lib/main.dart`; the integration/APK startup **never calls anonymous sign-in** and discards non-signed-in sessions (verified 2026-12-07 in the APK worktree's `main.dart` lines 41–50). | Owner-approved hosted Auth deletion (data cleanup, not a schema/migration change). Not a security certification: legacy production policies remain permissive; running the base checkout's debug startup could still create guests, and full login-gate wiring in that checkout remains open work. |

## Scoped reviews — do not promote to adoption or implementation

| ID | Existing finding | What remains distinct |
| --- | --- | --- |
| R01 | S4 ACCEPT findings concern exact `DB02-MANUAL-RESULT-0.2-review`, `api_version:2`, with contract in the hashed core. | No relabeling 0.1 records, automatic outbox migration or guessed fallback. No formal adoption/enablement/task completion is recorded by that review. |
| R02 | S4 accepts closed shapes plus outstanding/original/outer/nested tuple checks, immutable receipt continuity and exact error/commit-state relationships. | Runtime/raw parser, trusted mappings, endpoint, transaction and restart/concurrency tests remain separate work. |
| R03 | S4 records 17 verified manifest entries, four preserved parent fingerprints, and 106 independent Dart review checks/two vectors. | These are attributed historical results, not rerun here. The local supplied Node suite was BLOCKED by missing `ajv/dist/2020`; supplied 27-test TAP is not a locally reproduced pass. |
| R04 | S6 is explicitly PROPOSED / NOT IMPLEMENTED / NOT JOINTLY APPROVED. | Reuse its distinctions as design context without declaring every screen, wire enum, dependency or sync workflow adopted or implemented. |
| R05 | S8 includes Cha's existing-batch reconciliation proposal and Ally's candidate-source, safety, organization and Q01–Q13 responses. | Receipt is not joint adoption, scoped-instruction approval, live-image identification or new physical testing. Numeric START supersession, STOP/expiry/auth/retention/freshness proposals and candidate limitations must retain their exact source/implementation qualifications; no production schema is selected here. |

## Do not guess unresolved details

S2/S3 identify exact selected wire/firmware artifacts, numerical freshness/skew
policies, trusted manifest/mapping, provisioning/recovery, durable storage,
incident acknowledgment, notification behavior and physical/native verification
as requiring scoped evidence/decisions. Check **newer exact-version records**
before repeating any item; S4 has already advanced the manual-result review.
SQLCipher, secure-storage package versions and an API-30 floor in older proposals
are candidates, not a confirmed adopted device policy. Formal amendment adoption
is not established by this register.

## Updating the register

When an actual answer arrives, record its attribution/date, exact artifact and
revision, affected ID/fields, approval/review status, explicit supersession,
implementation location and separate verification evidence (or NOT RUN).
Do not invent reviewer votes, signatures, source hashes, permissions or PASSes.
Do not erase old dated reports; link the correction and identify what changed.

Before asking again: search the relevant ID and sources, identify the narrow
missing field/artifact, and state why the existing answer does not resolve it.
