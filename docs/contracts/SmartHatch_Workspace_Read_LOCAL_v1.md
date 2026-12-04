# Shared workspace read — local contract v1

2026-12-03; **local review draft, not a migration or deployed API**.
Implementation: `supabase/drafts/shared-access-review/workspace_read.sql`,
after `containment.sql` and `batch_access.sql`. Both web and Flutter use the
same Supabase Auth user, records and server scope. No client-local role authority.
User-confirmed main project: `suopuhgtwyqkpupzvdng`; this identifies the intended
target, not permission to contact it, replay migrations, or alter hosted state.

## RPCs and exact envelopes

- `shared_get_workspace()` (no parameters) →
  `{api_version:1, account, capabilities, sessions:Session[], invitations:Invitation[]}`.
- `shared_get_session(p_session_id bigint)` →
  `{api_version:1, session:Session}`. Send `p_session_id` as a decimal string in
  the JSON request, never coerce through JavaScript Number.
- Only `authenticated` may execute. Subjectless, anonymous or unverified users
  fail `verification_required`; anon database role fails permission checks.
  Inaccessible, revoked, null and nonexistent session IDs all fail
  `not_authorized` (no existence oracle).
- All PostgreSQL bigint IDs in these two responses are canonical decimal
  **strings**, including `Session.id`, `settings.session_id`,
  `results[].session_id`, and `Invitation.session_id`. UUIDs are ordinary strings.
  Counts, durations and temperatures remain JSON numbers. Arrays are always arrays.
  These guarantees do **not** retroactively change older mutation RPC envelopes;
  clients must not use those older numeric session IDs as JS identity sources.

`account`: `{user_id:UUID,email:string,email_verified:true,display_name:string|null}`.
Identity/email/verification are read from `auth.users`, not JWT email or client
metadata. `display_name` is trimmed metadata for display only; render as text,
never HTML. No role field in user metadata grants privileges.

Workspace `capabilities` (Dec-3 explicit own-incubation clarification / D42):
`{application_admin:false,can_manage_all_farmers:false,
can_manage_owned_incubations:boolean,administration_available:boolean,
administration_unavailable_reason:null|"owned_incubation_assignment_required",
can_create_session:false,can_claim_legacy_records:false,can_control_hardware:false}`.

`can_manage_owned_incubations` is true **only** when the verified caller has at
least one existing session for which server `incubation_is_owner(id)` is true.
`administration_available` is the same own-scope boolean, not global authority;
the unavailable reason is null for owners and `owned_incubation_assignment_required`
otherwise. This explicitly replaces the earlier local draft's globally scoped
`administration_available:false/server_admin_model_unavailable` interpretation.
`application_admin` and `can_manage_all_farmers` remain false.

The visible **Admin sign in** entry/form uses exactly the same Supabase account
system as ordinary sign-in. It records navigation intent only; it cannot confer
ownership. After login, retain all farmer screens and expose own-incubation
invite/remove-monitor, result approval and access history features according to
the existing per-session owner authority. "Admin" is an owner-management UI alias
**for their own incubations only**, not a global application role. Monitor-only
and new unassigned verified accounts still receive their ordinary workspace but
cannot manage incubations until an existing attributable ownership binding exists.
No automatic legacy claim, assignment write, metadata/local role grant or hosted
provisioning follows from selecting this entry.

The user chose **Their own incubations**, not all farmers system-wide. A global
administrator registry/provisioning policy is therefore not required or an open
blocker for this scope. No global privilege or persistence/audit policy is invented.

## Session

Exact fields:

```text
id: decimal string
egg_type: string|null
status: stored string|null (currently Active/Completed)
egg_quantity: integer
eggs_hatched: integer|null
end_date: stored timestamptz string|null
role: "owner"|"monitor" (per batch, not application admin)
start: {
  value: stored timestamp string|null,
  storage_type: "timestamp_without_time_zone",
  timezone: null,
  provenance: "legacy_session_start_date",
  confirmed_instant: null
}
capabilities: {
  can_manage_access: boolean,
  can_edit_settings: boolean,
  can_submit_result: boolean,
  can_review_result: boolean
}
settings: null|{session_id:decimal string,target_temperature:number,
  target_humidity:number,incubation_days:integer,updated_by:UUID,updated_at:string}
results: [{id:UUID,session_id:decimal string,submitted_by:UUID,
  eggs_hatched:integer,status:string,submitted_at:string,
  reviewed_by:UUID|null,reviewed_at:string|null,review_note:string|null}]
telemetry: {
  available:false, reason:"trusted_source_contract_unavailable",
  temperature:null,humidity:null,acquired_at:null,turning:null
}
```

Sessions sorted by numeric ID; results by submitted time then UUID. Owners see
their batches; monitors require accepted active membership plus current verified
matching email. Pending invitation alone never grants session visibility.
Settings/results are persisted scoped data, never global legacy fallback.
Settings are targets, not readings. Telemetry deliberately remains unavailable
even if draft fixture reading rows exist: no trusted source/freshness contract
is adopted. D41 concerns shared accounts only and does not select or alter the
physical transport architecture.

Start preserves the existing timezone-less stored value without attaching `Z`,
inventing a timezone, deriving a trusted day, or pretending this was confirmed
original controller Start. Missing provenance is not reconstructed. `end_date`
is a cloud lifecycle field, not a physical Stop.

Capabilities reflect stored state at read snapshot: owner manages access;
owner edits settings while Active; owner/monitor submits while Active and no
open/approved result; only owner reviews an open result. Writes recheck authority
and state, so these hints do not authorize operations or promise later success.
No completed-result correction capability is introduced.

## Invitation

`{id:UUID,session_id:decimal string,invitee_email:string,status:string,
invited_at:string,expires_at:string,accepted_at:string|null,can_accept:boolean}`.
Only invitations matching the caller's verified email and unlinked/own user ID.
Includes own historical active/revoked/expired invitations; other users' invitation
lists and session metadata are never included here. Sorted by invited time/UUID.
Pending rows past expiry project `status:"expired",can_accept:false` without
writing expiry/audit state. Existing acceptance RPC remains authoritative.

## Existing access-list correction (SHARE-01 §2.1)

`shared_list_access(p_session_id bigint)` preserves owner full membership
visibility. A monitor sees their own complete membership plus minimal other
currently authorized active/accepted monitor memberships:
`{id,session_id,invitee_email:"***@***",role,status,accepted_at}`. Other users'
pending invitations are excluded, not merely masked. No other invite timestamps,
inviter UUID or account UUID is added to the minimal projection. Membership UUID
allows the UI to distinguish members with identical masked labels. Top-level and
member `session_id` in this corrected read RPC are decimal strings as well.
The prior own-membership-only implementation was overrestrictive and is corrected,
not treated as new authority to narrow the approved monitor feature. No mutation
grant or owner-only management permission changes.

Deployment planning must use a controlled coordinated client/authorization
cutover: neither clients-first against open RLS nor RLS-first breaking old clients.
A schema ledger at zero does not authorize replaying historical migrations.

## Verification boundary

Run offline: `node test/backend/shared_access_wasm_sql.mjs --run-disposable-local
--runtime C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-pglite-0.3.14\package`.
Fresh synthetic PostgreSQL/WASM cluster only. Native independent-connection
concurrency, hosted Supabase/Auth/JWT/PostgREST string→bigint parameter coercion,
cross-device sync, email and physical telemetry remain NOT RUN. No cloud writes,
deployment, legacy claim, session creation or hardware commands are authorized.

### Local execution record

The command above passed on 2026-12-03 using the separately supplied, reviewed
PGlite 0.3.14 package (PostgreSQL 17.5/WASM), including the unchanged existing
nine-RPC assertions and new workspace assertion file. First two attempts failed
because earlier assertion files roll back their mutations/test helper functions;
the new suite now defines its own helpers and explicit synthetic fixtures inside
a rolled-back transaction. No constraint was weakened. The suite also exercises
both read RPCs in an actual read-only transaction, and tests verified-email drift
and missing accepted-at evidence. A later expanded run exposed a fixture assertion
that assumed insertion order for invitation timestamps tied within a transaction;
that assertion now matches session identity instead of a random UUID tie-break.
This is sequential local SQL evidence only,
not hosted PostgREST/Auth or native multi-connection verification.

`node --test test/backend/shared_access_review_static_test.mjs`: **19/19 PASS**.
`git diff --check`: **PASS**, with Windows LF→CRLF checkout warnings only.
No package installation, download, hosted connection or migration occurred.

After the D42 capability update, the same PostgreSQL/WASM command passed again,
including owner=true, accepted-monitor=false, and unassigned verified account=false
despite forged admin/own-management metadata. Static tests again passed 19/19,
and `git diff --check` passed with checkout line-ending warnings only.
