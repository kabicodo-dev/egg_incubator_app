# SmartHatch — Shared Incubator Access Agreement (DRAFT v0.1)

**Status:** DRAFT — **NOT APPROVED**, not implemented, not deployed.
**Requested by:** Kath (project owner), conversation 2026-11-07.
**Target environment for any future build:** `smarthatch-test` only
(reference `zbwntspdecngnicllwlw`). The final `egg incubator` project is untouched.
**Scope:** Flutter frontend + Supabase backend. **No firmware or hardware change.**

> This document records a proposed feature agreement for review. It does not
> authorize schema, RLS, Auth, deployment or hardware operations. Sign-off table
> at the end is intentionally blank.

## 1. Why this feature exists

A poultry owner may be away and wants someone trusted — a sister, a farmhand,
a technician — to watch the incubator and record the hatch result. Today access
is effectively "whoever is signed in", with no per-incubator ownership.

Two concrete user stories:

1. **Delegated monitoring:** "I am travelling; my sister should see my current
   incubation and readings, but she must not change anything."
2. **Farmers monitoring an owner's unit:** "My farmers should be able to check
   the batch and record the hatch count when I am not there."

## 2. Roles

| Role | Description |
| --- | --- |
| **Owner** | The account that created/registered the incubator batch. Full control. |
| **Monitor** | A trusted invited account. View + record the manual hatch result. No physical control, no settings, no membership management. |

Multiple monitors per incubator are allowed. An account may monitor several
incubators. One incubator has exactly one owner (transfer is out of scope in v0.1).

### 2.1 Permission matrix (proposed)

| Capability | Owner | Monitor | Stranger |
| --- | --- | --- | --- |
| View current batch, readings, warnings, History | ✅ | ✅ | ❌ |
| Record manual hatch result | ✅ | ✅ | ❌ |
| Correct/replace a saved result | ✅ | ❌ | ❌ |
| Invite / remove monitors | ✅ | ❌ | ❌ |
| Change species profile or batch settings | ✅ | ❌ | ❌ |
| Start a new incubation | ✅ | ❌ | ❌ |
| Stop / send hardware commands | ✅ (when implemented) | ❌ | ❌ |
| See who else has access | ✅ | ✅ (read-only list) | ❌ |
| Delete the incubator record | ❌ (not in v0.1) | ❌ | ❌ |

**Design decision:** Monitor absorbs the earlier "operator" idea. Monitoring and
result recording are record-level actions; physical control stays owner-only.

## 3. Non-goals (explicitly out of scope for v0.1)

- No shared passwords or shared logins. Every person has their own account.
- No anonymous/email-link-only access without an account.
- No monitor hardware control, Start/Stop, or settings changes.
- No ownership transfer, no multi-owner, no per-farm/organization hierarchy.
- No push notifications for "someone recorded a result" (owner sees it in-app/History).
- No change to the existing one-active-batch rule.
- No firmware, HC-05, or controller change of any kind.
- No production migration; test project only until separately approved.

## 4. Data model (proposed, logical — not final SQL)

```
incubator_ownership            -- one row per incubator
  incubator_id      (fk, unique)
  owner_user_id     (auth.users.id)
  created_at

incubator_memberships          -- one row per (incubator, invitee email/user)
  id
  incubator_id      (fk)
  invitee_email     (normalized lowercase)
  user_id           (nullable until accepted)
  role              ('monitor')
  status            ('pending' | 'active' | 'revoked' | 'declined' | 'expired')
  invited_by        (auth.users.id)
  invited_at, accepted_at, revoked_at, revoked_by
  expires_at        (invitation expiry, e.g. 7 days)

incubator_access_audit         -- append-only
  id, incubator_id, actor_user_id, action
  ('invited','accepted','revoked','result_recorded','result_corrected')
  target_user_id, detail (jsonb, no secrets), created_at
```

Notes:

- `incubator_sessions` keeps its existing id/columns. Membership links to the
  incubator/batch identity rather than duplicating incubation data.
- Historical `Completed` batches stay readable to members with access.
- Result records gain an attribution field (`recorded_by`, `recorded_at`); a
  monitor-recorded result is never shown as owner-recorded.
- Exact column names, constraints and migration ordering require a separate
  scoped schema review before implementation.

## 5. Access-control rules (RLS requirements)

Proposed server-enforced rules — the UI is never the security boundary:

1. A user may read an incubator/batch/reading/result only if they are the owner or
   an **active** member of that incubator.
2. Membership insert/update (invite, revoke) is owner-only.
3. A monitor may insert a manual result only for an incubator they actively
   monitor, and only once per batch under the agreed result rules.
4. A monitor may not update membership rows, settings, status lifecycle fields, or
   any controller/hardware command state.
5. Revocation takes effect for **new requests immediately**; cached client data
   must be discarded on next check. Cached screenshots/offline copies cannot be
   remotely erased — this is a known limitation, not a guarantee.
6. Anonymous sessions get no incubator access.
7. Service-role keys never ship in the app.

Acceptance of these rules requires positive **and** negative tests on the test
project with real client identities.

## 6. Invitation lifecycle

```
Owner enters email
      ↓
PENDING  (record created, audit row, email/in-app share link)
   ├─ invitee already has an account → sees a "pending invitation" card
   ├─ invitee has no account        → signs up with that same email, then sees it
   └─ expires (7 days default)      → EXPIRED, owner may re-invite
      ↓
ACCEPTED (membership active, audit row)
      ↓
REVOKED  (owner action; audit row) — immediate loss of new data access
```

Rules:

- Email matching is normalized (trim + lowercase).
- A person cannot invite themselves; the owner cannot be demoted by a monitor.
- Duplicate pending invites for the same email+incubator are idempotent.
- If the invitee's account email differs, the invitation cannot be silently
  claimed by another account.
- Revoking does not delete History or results.
- Invitations must not leak whether an email has an account (neutral wording).

## 7. Result recording and completion

- The existing manual result flow remains: whole number `0..original_quantity`,
  explicit confirmation, saved-record evidence, no physical Stop.
- A monitor-recorded result is attributed and audited.
- Only one result per batch; conflicting second attempts are refused, not merged.
- Correcting a saved result is **owner-only** and leaves an audit trail.
- Recording a result does not start, stop, or otherwise command the incubator.
- Compatibility with the proposed result-only API (manual-result 0.2) is a
  separate contract decision; v0.1 must not silently adopt or migrate it.

## 8. UI requirements

**Admin / owner side**

- "Shared with" panel: current members with role + status, pending invites,
  add-by-email, remove (with confirmation), and revocation timestamp.
- Clear empty state and duplicate-invite feedback.
- Owner-only controls are visibly absent or disabled for monitors, not silently
  failing.

**Monitor side**

- Persistent banner: *"Viewing [Owner]'s incubator — monitor access."*
- Read-only batch/readings/History; result entry enabled with an explicit
  "Recorded by you" note.
- No Start/Stop/settings/invite controls anywhere in navigation for that batch.
- Honest empty/loading/error states; no invented readings.

**Both**

- Reuse existing theme tokens (`lib/theme/app_theme.dart`), Poppins, and the
  existing `FarmerNoticeCard` feedback pattern (no snackbar-only errors).
- Responsive at 320 px and large text; existing frontend revisions preserved.

## 9. Security analysis

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Wrong person sees data | Privacy | Explicit owner invitation, revocable, audited |
| Monitor records a false result | Record integrity | Attribution + audit + owner-only correction |
| Two people record at once | Conflicting records | Single result per batch, conflict refusal |
| Stale access after removal | Privacy | Immediate server-side revocation on new requests |
| Cached/offline copies survive revocation | Limited privacy | Documented limitation; no false guarantee |
| Email enumeration | Privacy | Neutral invite wording, no "account exists" hints |
| Monitor attempts commands | Physical safety | Server-side role enforcement; owner-only commands |
| Compromised monitor account | Data exposure | Owner can revoke; no command authority |

Residual risks accepted only after Kath's explicit review. This is not a
penetration test or a claim of production security.

## 10. Edge cases to handle

- Invitee email differs in case or has surrounding spaces.
- Invitee signs up after invitation expires.
- Owner revokes while monitor has the app open.
- Monitor's account is deleted or unconfirmed.
- Batch completed while monitor is viewing.
- Existing running batch being shared: sharing must **not** create a batch,
  replay Start, or change the current incubation.
- Two owners? Not supported in v0.1 — refuse the operation.
- Owner not yet known for a legacy batch (no ownership row) — read-only
  "unclaimed" state; no automatic claiming.

## 11. Acceptance criteria (to be verified later)

1. Owner invites a second account; invitee accepts; both see the same batch.
2. A third, uninvited account cannot read the batch by any client query.
3. Monitor sees no Start/Stop/settings/invite controls and cannot invoke them
   even via direct API calls.
4. Monitor can record one result; it is attributed and appears in audit.
5. A second result attempt for the same batch is refused.
6. Revocation removes data access on the next request and is audited.
7. Sharing an already-running batch creates no new batch and no Start event.
8. Owner can still correct a saved result; monitor cannot.
9. All negative tests are executed against `smarthatch-test`, not production.
10. No service-role key, secret key, or password appears in the app bundle.

## 12. Dependencies and out-of-scope reminders

- **Not required:** firmware, Arduino, HC-05, RTC, wiring.
- **Still separately pending:** Bluetooth readings delivery, assigned-record
  queries, email delivery configuration, Android native verification.
- **Blocking for real use:** the current app is not account-scoped and normal
  startup still signs in anonymously; that migration must be planned with this
  feature, not assumed.
- Production apply requires a separate, explicitly scoped change with rollback.

## 13. Open questions for Kath

1. Should a monitor be able to **complete** the batch, or only *record* the count
   while the owner confirms completion?
2. Default invitation expiry — 7 days acceptable?
3. Should monitors see the owner's other incubators, or only the shared one?
4. Should the owner receive an in-app notification when a monitor records a result?
5. Is email verification of the monitor required before access is granted?
6. Maximum monitors per incubator (e.g. 5)?

## 14. Approval record (blank — pending)

| Role | Name | Decision (ACCEPT / CHANGE / REJECT) | Date | Notes |
| --- | --- | --- | --- | --- |
| Project owner / Flutter + backend | Kath |  |  |  |
| Firmware/hardware owner (no firmware impact — acknowledgment only) | Ally |  |  |  |

**No signature, acceptance or implementation authorization has been recorded.**
After decisions on §13, this draft should be revised to v0.2 and only then
translated into a scoped schema + RLS + UI implementation plan.
