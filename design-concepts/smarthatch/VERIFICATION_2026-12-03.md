# Local account/preview integration checks — 2026-12-03

Coordinator follow-up on the integrated website source, not a production
deployment or hosted Auth test.

## Automated

- Six JavaScript test files (`account-boundary`, `real-account-auth`,
  `main-account-page`, `admin-demo`, `elapsed-time`, `elapsed-ui`) via
  `node --test`: **60 passed, 0 failed**.
- `python -B design-concepts/smarthatch/static-readiness.test.py`:
  **5 passed**, including loopback allowlist checks.
- `python -B design-concepts/smarthatch/vendor-sdk.py`:
  **10 vendor files verified**, pinned browser bundle SRI matches.

## Browser spot checks

Served only through `serve-admin-preview.py` on `127.0.0.1:8767`, with null
public configuration and `connect-src 'none'`.

- Main landing exposes real account entry and a separate local-preview link;
  simulator/account/admin scripts are absent from the main page.
- Login with missing configuration shows **Account access unavailable**, states
  no signup/login request was sent, and does not fall back to simulator accounts.
- Escape dismisses that dialog and restores focus to Log in.
- Main-page resource entries were loopback-only; no browser console errors.
- `preview.html` has the Local simulator preview title, explicit browser-only
  identity, local login/signup controls and a main-entry link. The local account
  dialog opens. No credentials were submitted or accounts created.
- Same-origin 640px-high iframe spot checks at **320, 768 and 1440 CSS pixels**
  for both pages found **zero horizontal overflow** after the fix below.
  These are layout spot checks, not native-device, screen-reader or full visual
  acceptance certification.

The first 320px check found the preview's three account actions overflowed by
54px, and the main header overflowed by about 1px. Added scoped narrow-screen
wrapping for landing account actions, with a source regression guard. Existing
local account/history storage code and keys are unchanged.

## Still unavailable

Actual public configuration, hosted connectivity, email/callback/recovery behavior,
real record access/sync/admin, verified APK and native/hardware testing remain
separate gates. User deferred email-return selection; no callback or recovery
destination was inferred from choosing the main page. No deployment was performed.
