# Real account / sync preparation — 2026-12-02

## Latest: separate main-account and local preview pages

User explicitly selected **Separate preview page**: real account entry on the
main public landing; the preserved simulator on a clearly labeled separate page.
Implemented locally only, following `eea4ed1`. **Choosing the main entry page is
not choosing an email return page.** The deferred email decision is unchanged.

- `/` / `index.html` keeps the public landing, photographs/videos and existing
  theme. Login/signup/Get started now use only `main-account-page.js` and the
  approved real Auth adapter. No local account, simulator, elapsed-time or local
  admin module is loaded by this page. The pinned SDK loads without constructing
  a client until explicit usable configuration and account entry exist.
- Verified mocked login shows **Account ready / Record access unavailable**.
  There are no records, settings, pending batch slots, simulated readings,
  hardware controls, local-account conversion or real admin provisioning here.
  Owner/monitor record APIs and batch-specific settings/slots belong to the
  backend sibling and remain unavailable.
- `preview.html` is the chosen minimal static filename. It has a clear local
  simulator identity, a link back to main account entry, and the original local
  workspace scripts/DOM. Root links explicitly name it **Local simulator
  preview**. The original `smarthatch.virtual.accounts.v1` key and account/History
  code are unchanged. Same directory/origin means existing browser-local data
  remains accessible without copying, migration or upload. Using a different
  port/domain/browser profile still creates a separate origin as before.
- The existing reported snapshot, virtual History, local profile/recovery and
  local admin exercise stay in preview only. The snapshot is not silently
  registered or assigned to a real account. Local admin remains illustrative,
  not a server permission. Preview retains `connect-src 'none'`.
- Committed `public-config.js` is explicitly **null**, with no actual project
  configuration or keys. Main shows a clean unavailable state and makes no
  Auth request. The external config generator now includes the explicit
  expected project reference in its generated object; it still refuses repository
  output and never reads `.env`. No real config was generated.
- Main also retains `connect-src 'none'` in this local-only artifact. A later
  separately reviewed/authorized activation must supply public configuration
  **outside the repository** and permit only the approved Auth origin in its
  staged CSP. This task does not grant hosted access or silently enable wildcard
  connections. The historical stage helper currently copies the null stub.
- No callback URL consumption, redirect target, `emailRedirectTo`, recovery/reset
  flow, Auth persistence or token refresh was added. Signup can show pending
  verification in mocks without claiming email was sent or hosted defaults work.
  Unverified sessions can be explicitly cleared before another login attempt.

### New checks for this page separation

- `node --test design-concepts/smarthatch/account-boundary.test.cjs design-concepts/smarthatch/real-account-auth.test.cjs design-concepts/smarthatch/main-account-page.test.cjs design-concepts/smarthatch/admin-demo.test.cjs design-concepts/smarthatch/elapsed-time.test.cjs design-concepts/smarthatch/elapsed-ui.test.cjs`
  — **59/59 passed**. Includes actual click/submit handler wiring with an injected
  mock provider, unavailable config, ready-only login, logout, pending verification,
  close-versus-late-response behavior, disjoint page scripts and unchanged local
  account/batch readback with zero mutations. Main mocks forbid browser storage
  and external network access.
- `python -B design-concepts/smarthatch/static-readiness.test.py` — **5/5 passed**,
  including an ephemeral loopback HTTP server: root/preview/config/scripts/fonts
  serve successfully, vendor bytes are unchanged, and private/test helpers 404.
- `python -B design-concepts/smarthatch/vendor-sdk.py` — **10 files verified**.
- `git diff --cached --check` — passed.

Browser visual checks **NOT RUN**: no browser skill/tool is exposed in this
session. Mock DOM wiring and loopback HTTP checks are not browser rendering,
accessibility or hosted Auth certification. No external network was used in this
page-separation follow-up. Deployment/staging, hosted Auth/email, record APIs,
APK/native and hardware checks remain **NOT RUN / BLOCKED** as scoped above.

## Approved local SDK/Auth preparation follow-up

User approved local implementation of pinned, self-hosted Supabase JS **2.120.0**,
licences/hashes and mocked Auth tests. **Email return-page choice is deferred.**
No redirect target has been selected or implemented; no hosted operation is
authorized by the local implementation approval.

### What is now implemented

- `vendor/supabase-2.120.0.js`: exact upstream browser IIFE from the official npm
  tarball, not a locally rebuilt bundle. Global API is `supabase.createClient`.
  No npm install/framework/bundler was added.
- `vendor/manifest.json`: tarball integrity, exact versions/licences and local
  SHA-256 file hashes. Nine upstream licence/copyright notices are preserved under
  `vendor/licenses/`, including MIT dependencies and 0BSD `tslib`. Versions for
  bundled transitive dependencies come from upstream tag `v2.120.0`'s
  `pnpm-lock.yaml`: `tslib 2.8.1`, `@supabase/phoenix 0.4.5`, `iceberg-js 0.8.1`.
  Tarball SHA-512 checks passed; browser SHA-384 matches the previously verified
  artifact. Signature/provenance-attestation cryptographic validation NOT RUN.
- `vendor-sdk.py` defaults to local hash verification only. `--acquire` is an
  explicit official-npm download operation and refuses an existing vendor folder;
  it is not part of preview startup or website execution. All archives are read
  in memory, no package lifecycle code is executed. `.gitattributes` preserves
  exact vendor bytes across Windows checkouts.
- `real-account-auth.js`: opt-in, Auth-only adapter mirroring Flutter's
  `AccountAuthenticator` semantics: signup, email/password login, local logout,
  session inspection, status notifications and subscription disposal. Rejects
  anonymous/expired/missing-email sessions, distinguishes unverified email,
  rejects account switching without logout and serializes requests. Local logout
  invalidates late request completion/events. Safe failures never expose provider
  messages or tokens. A signup without a verified session returns
  `verificationRequired`; this does not assert email delivery occurred.
- Adapter initialization requires explicit public configuration, independently
  supplied expected project reference and an injected SDK factory. Missing,
  mismatched or privileged configuration fails before SDK construction.
  Persistence, automatic refresh and URL session detection are disabled. The
  adapter does not read/write virtual storage, accept signup roles, or migrate
  records. Session checks are local evidence, not server authorization.
- `generate-public-config.py` creates an external script from explicit URL,
  publishable/anon key and expected project arguments. It never reads `.env` or
  environment variables; refuses repository output, overwrites, wrong-project
  URLs and service-role/secret keys. No actual public configuration/key was
  generated, committed or added to public allowlists.
- Preview/staging allowlists include only the adapter and explicit vendor paths;
  vendor bytes are copied/served unchanged. The existing historical staging
  helper was not run and still has the external APK/deployment dependencies
  described below.

### At SDK-preparation commit `eea4ed1` (historical page state)

`index.html` does **not** load the SDK, real adapter or generated configuration;
the existing source-selected `WebsiteAccounts` remains `local`. All current
browser accounts, virtual History and reported snapshot remain unchanged.
Even a verified real Auth session cannot enter the real workspace, sync records
or authorize an administrator: those adapter methods always fail closed.

The then-open page-entry decision was later answered by the user's explicit
separate-preview-page choice; see the latest section above.

Email callback processing/return-page selection, redirect parameters, recovery/
reset flow and native app deep links are **BLOCKED / NOT IMPLEMENTED**. No
`emailRedirectTo` is passed and no existing hosted default is assumed valid.
Mock signup preparation can report pending verification; hosted signup must not
be activated before the deferred email flow and its verification are resolved.

Server-scoped record/sync APIs, RLS/admin provisioning are backend-sibling
dependencies, not questions for the user to invent. One known legacy-record
assignment needs separate later approval; it does not block Auth-only preparation.
Main-project selection, self-service email/password accounts, verification,
account gate and no self-assigned real admin are already settled (D19/D31/D32,
D33 and latest explicit user direction). APK stays disabled without a new question.

### Follow-up verification

- `node --test design-concepts/smarthatch/account-boundary.test.cjs design-concepts/smarthatch/real-account-auth.test.cjs design-concepts/smarthatch/admin-demo.test.cjs design-concepts/smarthatch/elapsed-time.test.cjs design-concepts/smarthatch/elapsed-ui.test.cjs`
  — 50/50 passed, mocked Auth only.
- `python -B design-concepts/smarthatch/static-readiness.test.py` — 4/4 passed.
- `python -B design-concepts/smarthatch/vendor-sdk.py` — 10 vendor files verified;
  pinned browser SRI matched.
- `git diff --cached --check` — passed.

Actual SDK/Auth network behavior, main/test Auth, email delivery, callbacks,
server authorization, browser visual/native verification and staging/deployment
are **NOT RUN**. Only approved official npm/GitHub dependency lookup/download
occurred; no main/test Supabase API calls, provisioning, uploads or deployment.

## Initial preparation record (superseded only as specified above)

**Local-only preparation, not working Supabase Auth or cloud sync.**
No deployment, hosted connection, provisioning, DB operation or hardware test.

## Recorded direction and implemented boundary

The task instruction confirms real self-service website/app accounts in the same
main Supabase project (`suopuhgtwyqkpupzvdng`). This refines the planning direction
in D33 on `docs/shared-instructions-20261202-sol`; it is not permission to connect
or write. Older test-first instructions are historical for this plan.

`account-boundary.js` is a deny-only preparation seam, **not an adopted backend
interface**. The website stays explicitly `local`. Selecting `real` in source
denies local store reads/writes and local session entry. Signup, signin, session
restoration, sync and admin authorization deny in both modes, without I/O.
Unknown modes fail. There is no SDK, CDN, configuration loader or endpoint.
Changing the mode is not an enablement mechanism.

The existing `smarthatch.virtual.accounts.v1` namespace, password/recovery
verifiers, virtual records and owner-reported snapshot are unchanged. No upload,
conversion, ownership rewrite, real session reconstruction or migration occurs.
The browser-created `role: 'admin'` is only a local presentation control; it is
**not a security boundary**. Local administrators/illustrative assignments remain
separate from real roles. They cannot grant cloud permissions. Real signup must
never accept an admin selector or trust local roles/email matching.

## Source fonts and staging review

Use `python -B design-concepts/smarthatch/serve-admin-preview.py` for a loopback
preview, not a generic static server: `fonts.css` expects `/fonts/Poppins-*.ttf`,
which this allowlist maps to the four `docs/video/fonts/` source files.
`stage-day11.py` copies those same files to `fonts/`, rewrites asset paths and now
includes the boundary script. Tests validate the font files/routes and allowlist
entries. They do not certify browser font rendering or a deployed Vercel build.

The historical staging script still depends on external prior-release APKs and
Vercel metadata; **do not run it as a source-only publication workflow**. No
staging directory was produced or uploaded in this task. A self-contained static
release manifest/build review remains necessary before separate deployment
authorization. No remote font dependency or asset publication was introduced.

## APK readiness

The source linked `downloads/SmartHatch-Virtual-0.5.apk`, which is not bundled
in this source-only worktree or served by the preview allowlist. That old virtual
preview is not a real-auth/Bluetooth release. The download is now disabled;
misleading Bluetooth/install claims were removed. No APK was built, copied or
published. Select the exact team-provided release, provenance/hash, compatibility
and authorized distribution destination before enabling any download.

## Stop here: unresolved implementation decisions/evidence

1. **Website client delivery/configuration:** approve the SDK version and static
   delivery approach (no package/build convention is established here), public
   configuration injection and exact email-verification/recovery redirect URLs.
   No CDN choice, keys or project URL has been added to runtime code.
2. **Server-backed authority/API:** identify the reviewed account-scoped read/sync
   contract, session trust/expiry handling, owner/monitor/admin authority and
   separately authorized admin provisioning path. Client metadata/local role is
   not an alternative. This task does not select table/field mappings or assume
   RLS/RPC policies are deployed.
3. **Legacy real records:** approve backup/conflict/assignment and transfer order
   for genuine historical records separately. Local virtual/offline history is
   not a source for real sessions or telemetry, and must remain preserved.
4. **Activation:** separate permission for hosted Auth/redirect/RLS verification,
   then deployment, is required. The main project is already selected; do not
   reopen that choice or substitute the old test project.

## Verification (new local runs)

- `node --test design-concepts/smarthatch/account-boundary.test.cjs design-concepts/smarthatch/admin-demo.test.cjs design-concepts/smarthatch/elapsed-time.test.cjs design-concepts/smarthatch/elapsed-ui.test.cjs`
  — 39/39 passed.
- `python -B design-concepts/smarthatch/static-readiness.test.py` — 2/2 passed.
- `git diff --check` — passed (Windows line-ending warnings only).

Browser visual/HTTP integration, Vercel staging/deployment, hosted Auth/email/RLS,
real session/sync and native APK/hardware verification: **NOT RUN / blocked as
described above**. Local tests are not real authorization or integration evidence.
