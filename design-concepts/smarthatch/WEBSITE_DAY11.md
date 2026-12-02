# Website aligned to the Day 11 APK — 2026-11-05

## Preservation candidate note — 2026-12-02

The source-only preservation keeps the landing's referenced derivative
`media/smarthatch-actual-web.mp4` and its poster. The raw supplied
`media/smarthatch-actual.mp4` described below is intentionally not included
because the landing does not reference it. APK downloads are also excluded.

## Authorization and scope

Kath explicitly requested updating the website with the current APK contents,
including `C:\Users\ACER\Downloads\ACTUAL.mp4` on the landing page, and deploying
to Vercel. This supersedes the earlier website-unchanged restriction for this
website release only. No new APK build/publication, production Flutter, Supabase,
firmware, hardware connection or running-batch operation is part of the task.

The selected source is `../smarthatch-day11/`, corresponding to the separately
built 0.9 APK. Website pages retain its layout, species details, farmer guide,
simple profile, ongoing Chicken/12-egg Day 11 snapshot, dates/hatch estimate,
not-live warning and blocked new-incubation/completion routes.

Deliberate evidence corrections to the old APK's presentation:

- Day 11 and 5 November 2026 at 9 AM PHT are a fixed requested snapshot, not
  newly acquired measurements. Time is labeled **Snapshot time**, not a newly
  confirmed sensor timestamp.
- 36.3 °C / 51% retain the earlier 4 November owner-report provenance. The visible
  warning says they have not been confirmed for the displayed 9 AM time.
- Actual turning count is unknown, not the old demonstration's unsupported 1/6.
- The website cannot receive readings even when nearby. No false distance
  detection, Bluetooth connection or move-closer-to-refresh promise is shown.
- No animated readings are generated. A public snapshot is not account-assigned
  private sensor data or a new cloud batch.

## Accounts and preserved history

The existing website key `smarthatch.virtual.accounts.v1` and account verifiers
are retained, avoiding a silent account reset. Old `account.batches` remain
unchanged and are shown read-only under **Earlier virtual records** in History,
separate from the Day 11 snapshot. Local signup, login, recovery and profile
edits remain browser-local; browser/APK/other-device accounts do not sync.
No passwords, accounts or localStorage were included in deployment files.

## Media

- Original supplied file preserved byte-for-byte as `media/smarthatch-actual.mp4`.
- Size: **13,842,650 bytes**; duration **117.67 seconds**; 1920×1080 H.264 video
  and AAC audio. SHA-256:
  `318e4599b6a7cbb34773b87626d99b2cf038d38737d4211561d4151792dc51cb`.
- Poster extracted at one second into `media/smarthatch-actual-poster.jpg`.
- Separate landing section `#watch-actual`; earlier overview stays at `#watch`.
- Native controls, inline playback, `preload="none"`, no autoplay. All videos
  pause on workspace entry, logout, pagehide and document backgrounding.
- Caption identifies supplied recorded footage, not a live feed or proof that
  the website has an implemented hardware connection. No captions/transcript
  were supplied or invented; no independent audible/speaker review is claimed.

## Local verification

- `node --check design-concepts/smarthatch/app.js` and `account.js`: PASS.
- Full FFmpeg video/audio decode to null: exit 0, no decode errors.
- **30 browser behavior checks PASS**: signup, salted verifiers/recovery,
  guarded routes, Day 11/time, warning/provenance, no false Bluetooth promise,
  unknown turns, dates, species, read-only legacy History, expansion and logout.
- **36 DOM overflow checks PASS** at 320/390/768/1366px across landing, signup
  dialog and seven workspace screens. The first animation-frame-driven layout
  attempt timed out while the desktop tab was hidden; the completed checks use
  synchronous geometry reads. These are not physical-phone/pixel certification.
- Staged browser console: no error messages in the checked document.
- Both videos have controls/playsinline, no autoplay and preload none; all checked
  image paths resolve. Original video/download artifacts are retained.
- `vercel deploy --dry --json --yes`: exactly **23 public files**, 63,665,864
  bytes, `.vercel` excluded. No repository-root upload, .env, credentials, source
  documents, test accounts or new APKs.

## Isolated upload and preservation

Staging helper: `stage-day11.py`. Upload root:
`C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-vercel-day11-20261105`.
Project binding is the existing `smart-hatch/smarthatch-virtual` project, not a
new project. Only public website/assets/fonts/videos and the already-public
Virtual 0.4/0.5 download files are selected. The Day 11 APK stays in Downloads.

Previous website source and SHA-256 manifest are preserved in
`C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-web-before-day11-20261105`.
Old media and APKs are not overwritten. Git work, production code and hardware
remain untouched. Public deployment verification is recorded below on completion.

## Publication status

First `vercel deploy --prod --yes` timed out before returning a deployment URL.
A subsequent deployment-list check showed no new deployment, and the existing
public alias still served the old site. Retrying from the same allowlisted stage
with `--archive=tgz`; no success or live-site change is claimed until verified.
