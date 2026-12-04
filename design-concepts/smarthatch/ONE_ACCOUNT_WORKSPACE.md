# One-account website preparation — 2026-12-03

Local source work only. No deployment, hosted Auth, accounts, database operation,
APK rebuild, dependency download or hardware operation.

## Normal entry

`index.html` offers real-account login/signup and the user-requested **Admin sign
in**, all using the same Supabase account/client. Landing, ordinary help and
account dialogs have no simulator/local-account/admin-setup choices. The
same project, verified email/password and server-authorized records must be used
by Android; this source does not claim that hosted/native integration is verified.
`public-config.js` remains null and CSP remains `connect-src 'none'`.

`RealAccountAuth.data` exposes only `getWorkspace()` and
`getSession(decimalStringId)`, using the **same** memory-only SDK client as Auth.
Neither a token nor the client is exported. It rejects reads without verified,
unexpired account evidence and rejects late responses after account changes or
logout. Bigint IDs are positive, bounded signed-bigint decimal strings.
Expiry has a scheduled notification plus visibility/resume recheck so private
views clear even without a further read. The main page pins the user-selected main
project independently of the supplied public configuration.

## Exact shared read contract

The method names `shared_get_workspace()` and
`shared_get_session(p_session_id bigint)` were supplied by the coordinator.
The response shapes are documented in
`docs/contracts/SmartHatch_Workspace_Read_LOCAL_v1.md` at the repository root.
`workspace-contract.js` now decodes that exact version and binds the response
account UUID to the current Auth user. Canonical decimal-string session IDs are
never converted through JavaScript Number. Unknown/mismatched responses fail
closed; there is no fixture or global-table fallback.

`real-workspace.js` uses a narrow presentation port mapped from that wire schema:

- `getWorkspace()` -> `{records, invitations, notifications}` arrays; each item
  has `title`, `statusText`, and record items have decimal-string `id`.
- `getSession(id)` -> nullable `{title, statusText, accessText}`.

These internal names are not a second backend contract. The same authenticated
client reads the workspace/session and recipient-only notifications. Session
details show persisted settings as targets and original manual-result records.

Readings, turning, confirmed day and hardware controls remain unavailable.
No owner-to-global-admin inference, browser role fallback or public provisioning.
Admin entry is navigation intent only. The server's own-incubation capability
allows a filtered Administration view; monitor-only and unassigned accounts retain
ordinary screens but receive no owner-management tools.

Owner invitation/removal, invitation acceptance, provisional result submission and
owner approve/disapprove use the existing scoped RPCs. Consequential result and
removal/review actions require confirmation. A successful mutation response alone
does not establish success: the controller reads back persisted session/access
state. Uncertain outcomes clear stale private state and require checking records
before retry, never an automatic new action. No hardware command is sent.
Notification-state mutation is not added by this pass. Email return and recovery
remain deferred.

Both JavaScript and Dart consume the same synthetic
`test/fixtures/shared_workspace_v1.json` fixture, including an ID above JavaScript's
exact Number range. This is contract testing, not hosted cross-device proof.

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
