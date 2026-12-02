# Combined farmer/admin website demo — 2026-11-06

Kath requested sample screens in the existing website using
`lib/theme/app_theme.dart`, not a second admin app. The existing website's Home,
monitoring, Species, History, profile, login/signup, public snapshot and old local
records are preserved. No production Flutter, Supabase or firmware changes.

## Privacy fixture replacement — 2026-12-02

The admin table fixtures were replaced with clearly fictional people and
reserved `example.com` addresses; no real member names or emails remain in
`admin-demo.js`. The tests and this document use the same fixtures. This is a
data-only preservation edit: role checks, assignment/removal behavior and all
other website behavior are unchanged.

## How to review

Run `python design-concepts/smarthatch/serve-admin-preview.py` from the repository
root, then open **http://127.0.0.1:8767/** on the same computer. Use this helper,
not a generic static file server: a plain `http.server` cannot serve the bundled
Poppins files or artwork, so the page silently falls back to a system font. The
loopback-only helper serves only an explicit public-file allowlist, including local
Poppins fonts and existing artwork. It does not expose the repository, environment
files, source documents or accounts. APK downloads are not served by this preview
helper; the public site's existing downloads remain unchanged. Stop with Ctrl+C.

In the updated website source, log in using the existing browser-local account flow.
At the top of Home choose **Admin view** in the compact demo role switch. Home keeps only its incubation
content. Open **Manage Farmers** in the website sidebar for a dedicated screen
with a farmer account table and Record access / Access log sections. Use
**Farmer view** to see the same website without those extra tools.
These selectors are clearly marked as demo controls, not actual role grants.

### Website navigation correction

Kath requested a real website layout rather than the phone's bottom tabs.
The website now has a full-width workspace with a left sidebar for Home, Current
Incubation, Species, History and My Account; the admin preview additionally has
Manage Farmers. The sidebar stays available on detail/admin screens, with the
active section marked. The sidebar now stays visible at all widths: a full
sidebar on desktop/tablet and an accessible icon rail at 600 px and below. There
is no menu toggle, overlay, close action or bottom bar. Admin tools are not appended to Home. Desktop
Home uses available width with a responsive two-column incubation/readings layout.
Flutter source/APK bottom navigation remains unchanged. This supersedes only
the initial local website demo's inline-management/phone-layout presentation.

Only four clearly fictional fixture accounts — Maria Santos, Juan Dela Cruz,
Ana Reyes and Liza Mendoza, all using reserved `example.com` addresses — and
**Chicken Batch 01** are used in admin tools. They never enumerate stored website
accounts, link the owner-reported snapshot, rewrite old virtual History or send
backend/hardware requests. Review/cancel/confirm assignment and removal; activity
is session-only, not a durable security log. Switching views keeps demo
assignments for comparison; logout/reload discards them.

Admin login in production remains unimplemented. A real role must be securely
provisioned and enforced server-side on every protected operation, never granted
by a client toggle, matching email address, hardcoded password or signup choice.
No new farmer capabilities, daily measurement summaries or hardware controls are
invented by this screen demo. Current incubation remains a fixed, not-live snapshot.

## Theme

`admin-demo.css` maps app tokens into the workspace: primary dark #C24E00,
decorative orange #FF6B00, background #F9F6F0, white cards, peach #FFF0E5,
border #F0E5DB, text #121212/#5A5A5E and danger #C62828. Poppins is retained;
cards/control radii use 20/16 px, spacing 8/12/16/24 px and 48 px buttons.
Landing content and existing media/downloads are unchanged. CSS translates Dart
tokens; the browser does not execute/import Flutter theme code.

## Validation and publication

Added `admin-demo.test.cjs` for role-preview state, fictional assignment guards,
confirmation, escaping, record preservation and logout reset. It is not included
in the deployment allowlist. Run `node --test admin-demo.test.cjs` from this folder.
Existing staging helper now includes only the two added public JS/CSS assets in
addition to its previous explicit public files. Do not upload the repository root.

Verification:
- `node --check design-concepts/smarthatch/admin-demo.js`: completed, no syntax errors.
- `node --test design-concepts/smarthatch/admin-demo.test.cjs`: initial **7/7 PASS**;
  sidebar/dedicated-screen revision **8/8 PASS**.
- Local browser: **10 behavior assertions PASS**, covering farmer/admin Home,
  preserved snapshot warning, fictional users, unverified denial, confirmation,
  assignment, activity and farmer-route guard. Test account is fictional and stored
  only on the separate localhost origin, not copied into site files.
- All four new admin screens had no detected internal overflow at constrained
  content widths 320/390/768 px (12 checks). These are content-container checks,
  not viewport/device certification. Existing Home/monitor content showed overflow
  at the artificial 320 px desktop container; no full mobile-layout PASS is claimed.
- Initial shell/browser commands timed out. Subsequent JS checks and browser
  behavior checks completed. Screenshot capture was blocked because the desktop
  tab was not visible; no screenshot/pixel certification is claimed.
- Initial behavior checks used the concept-only local server. Final allowlisted
  helper was subsequently opened at port 8767: Poppins loaded, 8 landing images
  loaded with no detected broken images, and the admin Home retained its incubation
  plus management tools. Computed workspace background #F9F6F0 and primary button
  #C24E00 match the attached theme; Home logo loaded. Physical-device testing remains
  unverified. A fictional account was created only on this localhost origin for review.

Kath explicitly selected **Keep local preview only**. The live website has not
been republished; no deployment, production Auth, SQL or hardware test occurred.

Sidebar follow-up browser verification: 14 behavior assertions passed for sidebar
entries, separate management content, absence of bottom tabs, active selection,
preserved monitoring, confirmation/assignment, activity, unverified denial and
farmer route denial. At the available 800 px viewport there was no document-level
horizontal overflow. Drawer checks passed for opening, expanded state, inert main,
Escape, returned focus, navigation close and management route. An initial focus
check found delayed visibility; removed visibility animation and verified sidebar
focus on opening. No full desktop/mobile viewport matrix or physical-device
certification is claimed. The earlier screenshot-visibility limitation remains.

## Usability refinement — 2026-11-06

Kath requested a less pieced-together, more professional UI/UX. The current
revision replaces the redundant admin menu/interstitial and repeated user cards
with a directly accessible, captioned farmer table: name/email, verification,
assigned record and a single View details action. Search and verification filters
have visible labels, explicit Apply filters, an empty state and Clear filters.
Details omit circular View farmer actions and do not offer assignment to an
unverified sample account. Assignment uses one primary action, preselection from
farmer details, a review dialog with record/account summary, cancel and confirmed
updates. Access changes use a compact timeline rather than repeated notice cards.

Header has one title and description, preserves the personal greeting on Home,
and keeps account navigation consistent. The role selector is now a compact,
clearly disclosed demo control rather than a large instructional card. Management
sections use a secondary navigation strip. Sidebar, tables, typography, spacing,
surfaces, control targets and responsive states are consolidated in one stylesheet
instead of accumulating more competing overrides. Home's record is no longer a
duplicate clickable target beside its explicit View Current Incubation action.

Latest checks:
- `node --test design-concepts/smarthatch/admin-demo.test.cjs`: **10/10 PASS**,
  including syntax compilation of app/account scripts, filtering and detail states.
- **16 browser behavior assertions PASS**: direct table, no redundant menu, header,
  clean Home, warning preservation, filter/clear/empty, unverified restriction,
  preselection, review/cancel/confirm and timeline.
- **40/40 same-origin iframe viewport layout checks PASS** at 320, 390, 768, 1024
  and 1366 px across Home, farmer list/detail, record access, access log, monitoring,
  Species and History. Checked document and visible internal horizontal overflow;
  intentionally clipped screen-reader table headers were excluded. Sidebar was
  fixed/drawer at narrow sizes and sticky at desktop sizes. Found and fixed a
  320 px reading-arc overflow before the final run.
- This matrix supersedes the earlier incomplete viewport-matrix statement above.
  It is DOM/browser verification, not physical-device or screen-reader certification.
  Screenshot capture remains blocked by desktop visibility. No panel/adviser
  acceptance or production security readiness is inferred from these checks.

Publication remains **local preview only**; no Supabase, production Flutter, APK,
hardware or existing public-site changes were performed.

## Pinned sidebar and orange headings — latest 2026-11-06

Kath requested navigation that does not close, plus selective orange titles.
Removed drawer markup, toggle/close handlers, backdrop, main-content inert state
and drawer-specific focus trap. The sidebar is sticky and remains visible through
navigation and at all checked widths. At 600 px and below it becomes a 72 px icon
rail; buttons retain accessible names, titles/tooltips and selected-page state.
This supersedes the earlier drawer behavior and its historical test expectations.

Page titles and small section labels use the theme's #A84200 on cream for readable
contrast; white-panel headings use #C24E00. Body copy remains neutral and existing
warning/error colors are preserved. Buttons and palette remain app-theme based.
Adjusted narrow layout by stacking readings, species settings and compact forms
rather than hiding navigation or shrinking body text.

Final responsive check: **48/48 PASS** across 320/390/600/768/1024/1366 px and eight
screens, asserting no document/visible-content overflow, sidebar visibility after
navigation, and computed orange page-title color. Screen-reader-only table headers
excluded from overflow detection. Local regression suite expanded to 11 cases;
initial and final color-assertion runs both passed **11/11**.
No actual-device/accessibility certification or deployment is claimed.

## Account controls, greeting and alignment — latest 2026-11-06

Kath requested independent confirmation-password visibility, eye icons instead of
Show/Hide text, black greeting text with orange name, and appropriate centering.
Password, new-password and confirmation controls now each have an independent
type=button eye toggle, linked aria-controls, descriptive show/hide accessible
name, tooltip and pressed state. Toggling preserves field contents and never
submits the form. The confirmation field has its own icon in signup and recovery.

The dialog has a centered, bounded frame and one scrolling surface, locks document
scroll behind the open dialog, resets scroll position on account-mode entry and
has a correctly associated title. The branding panel, tabs, profile identity and
bounded profile/species detail content are centered where appropriate; form labels,
table content and page hierarchy remain left-aligned. Replaced oversized marketing
copy in the account panel with concise branding and an explicit browser-only note.

The greeting phrase and punctuation use #121212; only the escaped first-name span
uses #A84200. Other page headings retain the selected orange treatment. Incubation
day is explicitly marked **Fixed snapshot** on Home and monitoring. It remains
Day 11 at the preserved snapshot time—not a live elapsed calculation or new Start.
Future real day progression requires trustworthy elapsed time from original
confirmed Start (Day 1 + completed 24-hour periods), not this website's load time.

Account scope clarification: multiple browser-local demo accounts are supported;
accounts do not sync between browsers/devices/APK and no one-account-per-phone
policy is enforced. Q07's future cloud account direction has no phone approval;
this UI work does not implement cloud authentication or change that policy.
Storage namespace/verifiers and previous records remain preserved. No emails sent.

Verification:
- Local Node regression suite: **14/14 PASS**.
- **18/18** account-dialog checks across login/signup/reset and six viewport widths
  (320/390/600/768/1024/1366 px at 574 px height): independent eyes, accessibility
  labels, preserved input, centered bounds, background scroll lock and no detected
  visible internal horizontal overflow. Greeting black/orange and explicit snapshot
  day also checked successfully.
- **72/72** responsive workspace checks across twelve screens and the same six
  widths, including profile, edit profile, species details and farmer guide.
- Same-origin iframe viewport tests, not actual-device/screen-reader certification.
  No private account values were included in the test output or source fixtures.
- Existing open page was not automatically refreshed; unsaved form input is not
  deliberately discarded. User may refresh to load changes when ready.

Scope remains local UI only: no deployed website, production Auth/Supabase, APK,
firmware, live incubation or elapsed-time authority changes.

## Administrator account defaults — 2026-11-08

Kath asked whether the administrator email, password and name can be changed in
code. Only the **name and email** are configurable, in `admin-config.js`:

```js
const ADMIN_ACCESS = Object.freeze({
  name: 'Your Name',
  email: 'you@example.com'
});
```

Those values pre-fill the one-time **Set up administrator access** form; the
password is still chosen there and stored only as a PBKDF2 hash in that browser.

A password is deliberately **not** configurable in code: this file is served
publicly, so a hardcoded password would let any visitor read it in DevTools and
sign in as administrator. Blank values keep the fields empty. Values are
HTML-escaped when rendered. Any name or email placed here is public.

Verification: **34/34** local tests pass, including new guards that the config
declares only `name`/`email`, contains no password assignment, is linked in
`index.html`, and pre-fills/escapes the setup form. Staged release now holds
**33** public files including `admin-config.js`.

## Release preparation — 2026-11-07

Kath asked to publish the site and to remove the demonstration scaffolding.
Changes:

- Removed the "Farmer view / Admin view" demo switch, the demo disclosure panel,
  every "DEMO"/"fictional"/"sample farmer"/"in preview" label, and the demo-only
  feedback wording. Admin screens now use clearly fictional example account
  names and **Chicken Batch 01** as the record.
- Administration is reached only through a real **Administrator sign in** button
  on the landing header and in the account dialog. It requires an email and
  password and rejects unknown accounts, wrong passwords and accounts without the
  administrator role. A one-time **Set up administrator access** path creates the
  administrator account in that browser and is hidden once one exists.
- Role is derived from the signed-in account, not from a client toggle. Farmer
  accounts never receive administration navigation or pages.
- One honest note remains in the sidebar: *Preview build · Sample data · no live
  incubator connection*.

Evidence: **32/32** local tests pass (administration, elapsed day, DOM updater),
`node --check` clean on all three scripts, and the staged release contains 31
explicitly selected public files with no `.env`, credentials or source documents.

A defect was found and fixed during artifact verification: signing in as an
administrator landed on Home because the role was applied after the route guard.
The role is now applied before routing, so administrator sign-in opens
**Manage farmers** directly. Verified on the staged artifact: administrator sign-in
shows the 3-account table (Maria Santos, Juan Dela Cruz, Ana Reyes), role label
"Administrator", wrong password rejected with "The email or password is incorrect.",
4 Poppins faces loaded, 0 broken images, no demo panel present.

Deployment completed on **2026-11-09** after Kath approved a Vercel device login.

- Canonical live site: **https://smarthatch-project.vercel.app**
- Deployment: `dpl_2ZSFywGccT9re4oqU9i5ju3sM8YW`, target `production`, state `READY`.
- Deployment URL: `https://smarthatch-project-3lwfek6w3-smart-hatch.vercel.app`
- Upload root: `C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-vercel-release-20261107`
  (**33 public files**; no `.env`, credentials or source documents).
- `smarthatch-virtual.vercel.app` still serves the same deployment as a legacy
  alias, but it is **not** the canonical URL; use `smarthatch-project` from now on.
- Public verification on `smarthatch-project.vercel.app`: `/`, `/fonts.css`,
  `/elapsed-time.js`, `/admin-config.js`, `/admin-demo.js` and the Poppins TTF all
  return HTTP 200; the page contains the **Admin sign in** button, links
  `fonts.css`, loads `elapsed-time.js` and `admin-config.js`, and shows
  "Preview build · Sample data · no live incubator connection". Browser check on
  the live site reported Poppins with 4 faces and no demo wording in visible copy
  (only the `admin-demo.css` filename).
- Administrator accounts are **not** seeded. Each visitor creates one through
  **Admin sign in → Set up administrator access**, stored per browser.
- No Supabase, APK, firmware or hardware change was made by this deployment.

## Typeface correction — 2026-11-07

Kath reported the website no longer looked like Poppins. Root cause: the page was
being opened through a plain static server (`python -m http.server 8766`) that
cannot serve the bundled TTF files, and the original stylesheet asks for Manrope
on headings. Poppins therefore never loaded and headings fell back to a system
sans-serif. This was a preview-delivery bug, not a deliberate typeface change.

Corrections: added `fonts.css` with explicit local `@font-face` declarations for
Poppins 400/500/600/700–800 and a single-family rule covering body, controls,
headings, brand, phone art and the account dialog; linked it before `style.css`
and added it to the preview/staging allowlists; stopped the stale font-less server.
`fonts.css` is served as static text and no longer depends on a server rewriting
`style.css`.

Verified: `/fonts.css` → 200 (1,183 bytes, 4 `@font-face` rules);
`/fonts/Poppins-SemiBold.ttf` → 200 (157,312 bytes). In the browser all **193**
sampled elements (headings, body, buttons, labels, table cells, dialog) compute to
Poppins, with 400 and 600 faces available; measured text width matches Poppins
metrics, confirming real rendering rather than fallback. Local suite **30/30 PASS**
including a new guard that Poppins is declared locally, four faces exist, headings
and `#modal h2` are covered, and no Manrope remains in `fonts.css`.


## Estimated elapsed-day counting — 2026-11-06

Kath explicitly requested adding elapsed-time day counting to the local demo.
This supersedes the fixed Day 11 **day display only**; original sensor-snapshot
metadata, old readings and previous local account/history data remain preserved.
No Start, registration, controller connection or database write is performed.

Inputs: the already documented **owner-reported** 26 October 2026, 08:00 PHT start,
not a newly controller-confirmed timestamp; browser device clock, not trusted RTC
or server time. Display is therefore **Estimated · reported start**, never a verified
live day. Formula: floor((now − original reported start) / 86,400,000) + 1. Day 1
starts at that instant and advances at completed 24-hour intervals, not midnight.
Reloading uses the same original date, not app-open time. Invalid/future start or
invalid clock hides progress and shows unavailable rather than inventing Day 1.

Home, current incubation and the current reported History entry use the same
calculator and DOM updater. Updates run on render, every 30 seconds while visible,
pageshow and return to the tab. Only time text/progress nodes change: open dialogs,
unsaved forms, search/filter state, assignment state and old sensor timestamps are
not re-rendered or overwritten. Day count is uncapped; the decorative elapsed
progress bar caps at 100%. Reaching species duration never changes status, saves
a hatch result, completes/stops incubation or releases an Active safeguard.

`elapsed-time.js` is a dependency-free pure calculator, included in the public
staging and local-server allowlists before app startup. The original `snapshotDay`
metadata remains 11. Landing decorative phone art remains labeled as its historical
snapshot. Updating time does not refresh temperature, humidity or turning evidence.

Tests: `node --test design-concepts/smarthatch/admin-demo.test.cjs design-concepts/smarthatch/elapsed-time.test.cjs design-concepts/smarthatch/elapsed-ui.test.cjs`:
**29/29 PASS**, including exact
24-hour boundaries, reported-batch 8AM rollover, timezone equivalence, reopening,
uncapped days, clock-before-start, invalid dates/clocks and invalid duration.
The additional DOM/timer harness verifies the registered 30-second updater,
hidden-tab pause/resume, pageshow, backward-clock recovery and no page replacement.
**14 browser integration assertions PASS**: Home/monitor/History day agreement,
8AM rollover, estimate label, old readings/timestamp unchanged, unsaved form retained,
uncapped later days, no completion/result creation, invalid clock and reopen behavior.
**72 responsive viewport checks PASS** after the change. The allowlisted preview
server was restarted with its verified original process identity to serve the new
calculator dependency; existing browser storage and open form contents were not reset.
Production confirmed-time integration, trustworthy clock verification, native APK,
hardware and remote operations remain NOT RUN and outside this task.
