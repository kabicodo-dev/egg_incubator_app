# Website notification review — local lane, 2026-12-05

Local/mock implementation only, based on `c1dac4f`. No hosted completion,
deployment, Auth configuration, email, hardware or cross-device verification.
`REAL_ACCOUNT_CONFIG` stays null and CSP stays `connect-src 'none'`.

## Implemented

- Persistent Notifications navigation with explicit unread labels and saved
  mark-read readback through the existing `shared_mark_notification` RPC.
  Marking read never reviews a result or grants membership.
- Inline Approve/Disapprove opens the exact session and matching pending result
  for context, then requires a separate count-bearing confirmation. The fresh
  session must still identify the caller as owner with review capability.
- Matching stored result ID, submitter, count, reviewer, review timestamp and
  approved/returned status are required before success. Approval additionally
  requires cloud `Completed`; this never means physical Stop.
- Invitation acceptance requires the same membership/session readback and actual
  authorized session visibility. Revocation targets only a pending/active member
  in the selected batch. Owner tools require owner role as well as capabilities.
- Account/verification changes, close, navigation and disposal invalidate pending
  reads/writes and clear private detail state. No partial detail is actionable
  while access is loading. Late Auth login/restoration cannot replace a newer
  provider identity. Own-management navigation survives detail entry but not an
  account change. Ordinary farmer navigation remains available to Admin entry.
- Simulator account/history storage, preview scripts and its separate entry
  artifact are unchanged; nothing is uploaded or reinterpreted as real records.
- Owner-only access history uses the existing memory client's narrow
  `listAccessHistory(sessionId)` data method and presentation-port method, calling
  only `shared_list_access_history`. The exact closed v1 envelope is decoded:
  signed canonical bigint audit IDs, matching session IDs, nullable UUID
  attribution, enumerated actions and offset timestamps. Unknown/private extra
  fields, numeric/rounded IDs and wrong-session replies fail closed.
- History loads separately after saved details. Failed refreshes clear all old
  events, preserve saved details and show an isolated unavailable message.
  Monitors cannot request or render this owner panel. Account changes invalidate
  pending history. Copy distinguishes current/other/unavailable attribution,
  never exposes account UUIDs or invents names/emails/system actors.

## Backend relay / integration gates

At this lane's base, `supabase/drafts/shared-access-review/batch_access.sql`
`shared_list_notifications` emits numeric `session_id` at line 446 and
`shared_mark_notification` does so at line 473. JavaScript cannot reconstruct a
bigint already rounded by JSON parsing. The website requires canonical decimal
strings, including values above `Number.MAX_SAFE_INTEGER`. The parent relayed
backend commit `8cdd23471264ea02938d37c6758d4a7813be3917` and its exact
`docs/contracts/SmartHatch_Access_History_Read_v1_LOCAL_REVIEW.md`, read directly
from the backend lane. The website now follows that local-review contract's
string-or-null notification session IDs and all three result notification types.
Only top-level session identity drives navigation; null never falls back to a
nested payload. This lane changes no SQL and does not cherry-pick backend code.
Numeric IDs are rejected, never guessed or coerced. A malformed
notification response disables the inbox with explicit feedback, not the ordinary
authorized records. Mutation response session IDs are never identity sources.

The parent's integration must include that backend commit for SQL→JS integration.
No speculative endpoint or session-local imitation of durable history is added.
An actual browser viewport/accessibility run and hosted PostgREST/Auth/RLS,
email delivery/return, concurrency and cross-device sync remain NOT RUN.
No unresolved product choice was decided here.

## Local verification

Run from the worktree root:

- `node --test design-concepts/smarthatch/*.test.cjs` — 116/116 PASS.
- `python design-concepts/smarthatch/static-readiness.test.py` — 5/5 PASS.
- `git diff --check` — PASS (Windows LF/CRLF warnings only).

Node tests use only fake in-memory Auth/RPC and DOM objects; network/storage
traps protect the normal journey. They cover the actual main-page event wiring,
exact large IDs, confirmation cancellation, readback mismatch, stale/revoked
notifications, account switches during readback, loading/close/disposal isolation,
own-scope administration and preservation of existing simulator history.
