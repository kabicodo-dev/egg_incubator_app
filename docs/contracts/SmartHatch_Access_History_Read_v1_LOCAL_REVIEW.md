# Access-history read v1 — LOCAL REVIEW ONLY

2026-12-05; D42 own-incubation management. Source:
`supabase/drafts/shared-access-review/access_history_read.sql`, applied locally
after containment, batch-access and workspace-read drafts. Not an automatic
migration, deployed endpoint, hosted approval or global administrator capability.

## Exact RPC

Supabase RPC name: `shared_list_access_history`.
Proposed PostgREST route: `POST /rest/v1/rpc/shared_list_access_history`.
Request: `{"p_session_id":"9007199254740993"}`. The SQL argument is `bigint`;
clients **send a canonical decimal string**, never a JavaScript Number.
Session/audit IDs are signed PostgreSQL bigint decimal strings, with no leading
zeros (except `"0"`), optional minus for a negative stored ID, and bounded by
`-9223372036854775808..9223372036854775807`. IDs are references, not credentials.
SDK/HTTP bigint-input coercion is not established by the SQL fixture.

Closed successful JSON object:

```json
{
  "api_version": 1,
  "session_id": "9007199254740993",
  "events": [
    {
      "id": "9007199254740994",
      "session_id": "9007199254740993",
      "actor_user_id": "00000000-0000-0000-0000-000000000001",
      "target_user_id": null,
      "action": "invite",
      "created_at": "2026-12-01T00:00:00+00:00"
    }
  ]
}
```

- `api_version` is integer `1`. Both `session_id` fields and event `id` are
  lossless strings. UUID attribution fields are stored UUID strings or null.
- `created_at` is the stored audit `timestamptz`, serialized with an offset;
  timestamp spelling/offset follows PostgreSQL session settings. It is database
  audit-record time, **not** physical occurrence/acquisition/Start evidence.
- Events are all persisted `incubation_access_audit` rows for this session,
  ordered ascending by `(created_at,id)`; empty history returns `events: []`.
  There is no limit, cursor, fabricated current-state event, expiry sweep, login
  attempt log, backfill or history-read audit write in v1. No completeness claim
  is made for events never recorded by existing writers.
- `action` is one of `invite`, `accept`, `revoke`, `submit`, `approve`, `return`,
  `invitation_expired`, `batch_settings_saved`, `other`. Unknown stored action
  text becomes `other` (it might contain private text). Null attribution is kept
  null; it is not relabeled as a known user or verified system action.
- No raw `detail`, email, display name, note, token, invitation/member/result
  payload or Auth row is returned. UUIDs provide attribution, not an account
  directory. Clients must not infer missing actor names/emails.

The current verified, non-anonymous `auth.users` account must own the requested
session according to `incubation_ownership`. Accepted/pending/revoked monitors,
other owners, unassigned accounts and forged admin metadata gain no history
scope. Missing/null/non-owned/unassigned session references raise
`not_authorized`; absent/unverified/anonymous identity raises
`verification_required`. These are SQL exceptions (`P0001`), not success
envelopes. `anon` lacks execute permission. HTTP status/error wrapping is
PostgREST-owned and **not verified locally**; clients fail closed on errors,
wrong versions or malformed shapes.

Raw audit SELECT/column grants are revoked from PUBLIC/anon/authenticated so
callers cannot bypass privacy projection. Existing owner-only audit RLS remains
as defense in depth; no audit writer or table write grants are enabled.
This is a read-only statement-snapshot check, not serialization against a
concurrent ownership mutation (ownership mutations remain disabled).

## Notification consistency correction (existing RPCs)

`batch_access.sql` now projects top-level notification `session_id` as a decimal
string, or JSON null for a stored null, in **both** RPCs:

- `shared_list_notifications(p_limit integer default 50)` → unchanged envelope
  `{"notifications":[N],"unread_count":<integer>}`.
- `shared_mark_notification(p_notification_id uuid,p_state text)` → `N` directly.
  Accepted states stay `unread`, `read`, `actioned`, `dismissed`.

`N` has exactly `id` (UUID string), `session_id` (decimal string|null), `type`
(stored text), `payload` (stored JSON; reviewed writers produce objects),
`action_state` (stored state),
`created_at` (stored timestamp). Payload is passed through, **not** reinterpreted
or rewritten: legacy nested fields are not implicitly upgraded. Navigate by the
top-level canonical `session_id`; do not derive it from a numeric nested payload.
Result notifications produced by the reviewed writer retain `payload.result_id`
as a UUID string and types `result_pending`,
`result_approved`, `result_returned`. Review notifications can also carry
`payload.review_note` as before; this history privacy projection does not change
the existing recipient-scoped notification contract.
Only the verified recipient can list or mark an item (`not_found` for a
non-owned notification); marking never approves a result. No new notification
version/envelope or result identity is invented by the string correction.

## Local evidence

See [execution evidence](../security/2026-12-05-access-history-local-review.md).
Sequential WASM SQL is not independent-connection concurrency proof, real
Supabase/JWT/SDK/email verification, migration deployment or hardware evidence.
