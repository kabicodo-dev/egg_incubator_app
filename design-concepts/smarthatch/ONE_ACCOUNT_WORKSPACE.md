# One-account website preparation — 2026-12-03

Local source work only. No deployment, hosted Auth, accounts, database operation,
APK rebuild, dependency download or hardware operation.

## Normal entry

`index.html` offers only verified real-account login/signup. Landing, ordinary help
and account dialogs have no simulator/local-account/admin-setup choices. The
same project, verified email/password and server-authorized records must be used
by Android; this source does not claim that hosted/native integration is verified.
`public-config.js` remains null and CSP remains `connect-src 'none'`.

`RealAccountAuth.data` exposes only `getWorkspace()` and
`getSession(decimalStringId)`, using the **same** memory-only SDK client as Auth.
Neither a token nor the client is exported. It rejects reads without verified,
unexpired account evidence and rejects late responses after account changes or
logout. Bigint IDs are positive, bounded signed-bigint decimal strings.
Expiry has a scheduled notification plus visibility/resume recheck so private
views clear even without a further read. The main page pins the trusted test
project independently of the supplied public configuration.

## Contract gate (not a guessed API)

The method names `shared_get_workspace()` and
`shared_get_session(p_session_id bigint)` were supplied by the coordinator.
Their response contract has not yet been relayed. The browser workspace port is
therefore deliberately null; a verified login opens honest unavailable Home /
History / Invitations / Notifications navigation, not fictional records.

`real-workspace.js` contains a renderer/controller and an **internal presentation
port**, not a wire schema. Fake UI tests use:

- `getWorkspace()` -> `{records, invitations, notifications}` arrays; each item
  has `title`, `statusText`, and record items have decimal-string `id`.
- `getSession(id)` -> nullable `{title, statusText, accessText}`.

These are presentation needs only. A reviewed wire decoder must map the exact
backend contract into them. Required backend answers: envelope/version,
authorization errors versus absent/revoked records, session identity/title/status,
owner/monitor representation and server capabilities, available persisted result
fields, readings availability/evidence, invitation/inbox shapes and bigint encoding.
Do not adopt these internal names as a backend contract.

Readings, turning, confirmed day and hardware controls remain unavailable.
No owner-to-global-admin inference, browser role fallback or public provisioning.
Invitation acceptance, provisional-result submission/review and notification
mutation are not wired by this incremental renderer. Email return and recovery
remain deferred.

## Testing artifact preservation and staging

`preview.html`, `app.js`, `account.js`, `admin-demo.js` and all existing storage
keys/data are unchanged. The explicit local preview server still serves them for
developer testing, but there is no normal-flow link.

`stage-day11.py` defaults to the main real-account files only, excluding simulator
scripts, preview page and historical APK downloads. For **historical testing
bundles only**, `SMARTHATCH_INCLUDE_TEST_PREVIEW=1` preserves the previous helper
behavior, including unchanged legacy APK copies. This is not deployment approval.
No APK was built or replaced. Existing historical files are not deleted.

## Local verification

`node --test design-concepts/smarthatch/real-account-auth.test.cjs design-concepts/smarthatch/main-account-page.test.cjs design-concepts/smarthatch/real-workspace.test.cjs`

32 focused tests cover expiry/resume, pending-read rejection, provider callback ordering and staging boundaries. Includes same-client credentials/data isolation, lossless
IDs, cross-user stale response discard, logout, revoked-monitor read, escaping,
no main local-store use and preserved preview store. Browser/native/hosted/API
integration and full release staging NOT RUN.

Full website Node suite: `node --test --test-reporter=dot (Get-ChildItem design-concepts/smarthatch/*.test.cjs).FullName`
— 71/71 passed including final pending-RPC, provider callback ordering and staging regressions.
`python design-concepts/smarthatch/static-readiness.test.py` — 5/5 passed.
