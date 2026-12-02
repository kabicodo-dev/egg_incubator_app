# Real account / sync preparation — 2026-12-02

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
