# SmartHatch — Shared Incubator Access Agreement v0.2

**Status:** **APPROVED (design scope) by Kath on 2026-11-07.**
**Supersedes:** v0.1 draft (preserved unchanged for history).
**Requested by:** Kath (project owner / Flutter + backend), conversation 2026-11-07.
**Build target for implementation:** `smarthatch-test` only
(reference `zbwntspdecngnicllwlw`). The final `egg incubator` project is untouched.
**Scope:** Flutter frontend + Supabase backend. **No firmware or hardware change.**

> Approval here covers the **design agreement only**. It does not by itself
> authorize production deployment, destructive operations, or changes to the
> occupied incubator. Implementation still requires a scoped plan against the test
> project and separate verification.

## 0. Approval record

| Role | Name | Decision | Date | Notes |
| --- | --- | --- | --- | --- |
| Project owner — Flutter + backend | Kath | **ACCEPT** | 2026-11-07 | Approved v0.1 draft and answered all six open questions; answers incorporated below |
| Firmware/hardware owner | Ally | **Not required** | 2026-11-07 | Kath confirmed no hardware coding is involved, so no firmware-owner review is needed |

## 1. Why this feature exists

A poultry owner may be away and wants someone trusted — a sister, a farmhand, a
technician — to watch the incubator and record the hatch result. Today access is
effectively "whoever is signed in", with no per-incubator ownership.

User stories:

1. **Delegated monitoring:** "I am travelling; my sister should see my current
   incubation and readings, but must not change anything."
2. **Farmers monitoring an owner's unit:** "My farmers should be able to check the
   batch and record the hatch count when I am not there — but I decide whether it
   is final."

## 2. Roles

| Role | Description |
| --- | --- |
| **Owner** | The account that registered the incubator batch. Full control, sole approver of results and membership. |
| **Monitor** | A trusted invited account. View + record a provisional hatch result. No physical control, no settings, no membership management, no completion authority. |

- Multiple monitors per incubator, **maximum 5** (decision 6).
- An account may monitor several incubators, but only those it was invited to.
- One incubator has exactly one owner. Ownership transfer is out of scope in v0.2.

### 2.1 Permission matrix

| Capability | Owner | Monitor | Stranger |
| --- | --- | --- | --- |
| View the shared batch, readings, warnings, History | ✅ | ✅ (shared incubators only) | ❌ |
| View the owner's *other* incubators | ✅ | ❌ (unless separately invited to each) | ❌ |
| Record a provisional hatch result | ✅ (final immediately) | ✅ (pending owner approval) | ❌ |
| **Approve / disapprove a recorded result** | ✅ | ❌ | ❌ |
| Correct a completed result | ✅ | ❌ | ❌ |
| Invite / remove monitors | ✅ | ❌ | ❌ |
| Change species profile or batch settings | ✅ | ❌ | ❌ |
| Start a new incubation | ✅ | ❌ | ❌ |
| Stop / send hardware commands | ✅ (when implemented) | ❌ | ❌ |
| See who else has access | ✅ | ✅ (read-only list) | ❌ |
| Receive notifications | ✅ (owner inbox) | ✅ (outcome notifications) | ❌ |

**Monitor absorbs the earlier "operator" idea.** Monitoring and provisional result
entry are record-level actions; physical control stays owner-only.

## 3. Result lifecycle and owner confirmation (decision 1)

```
Monitor records result
        ↓
status = PENDING_OWNER_CONFIRMATION
History label: "Waiting for owner confirmation"
        ↓
Owner approves ────────────────► status = COMPLETED (History shows completed)
        │
        └── Owner disapproves ───► status = RETURNED (immutable trail kept)
                                    Monitor may submit a corrected result
```

Rules:

- A monitor-submitted result **never changes the batch to Completed by itself**.
- Until owner approval, History shows **“Waiting for owner confirmation”** and the
  batch remains Active for lifecycle purposes.
- Owner-recorded results are final immediately (no self-approval loop).
- Only one open result per batch; a second submission is refused rather than merged.
- Disapproval records the reviewer, timestamp and optional reason; the original
  submission stays visible for audit and is never silently overwritten.
- Approval is an explicit owner action. It records who approved and when.
- Completion still does **not** send a physical Stop command.

## 4. Visibility scope (decision 3)

- A monitor sees **only the incubators explicitly shared with them**.
- No global listing of the owner's other incubators, no cross-owner browsing.
- If the owner wants someone to watch a second unit, that is a separate invitation
  for that incubator.
- History is scoped the same way: monitors see completed batches of shared
  incubators, not the owner's entire history.

## 5. Invitation lifecycle

```
Owner enters a verified email address
        ↓
PENDING (record + audit row + notification/invite delivery)
  ├─ invitee already has a verified account → sees "pending invitation"
  ├─ invitee has no account → signs up with that exact email, verifies it, then sees it
  └─ expires after 7 days (decision 2) → EXPIRED; owner may re-invite
        ↓
ACCEPTED → membership ACTIVE (audit row)
        ↓
REVOKED by owner (immediate) → access removed; audit row retained
```

Rules:

- **Email verification is mandatory** before access is granted (decision 5).
  An unverified account can hold a pending invitation but receives no data access.
- Email matching is normalized (trim + lowercase).
- A different account cannot silently claim an invitation addressed to another email.
- Duplicate pending invitations for the same email + incubator are idempotent.
- Owner cannot be removed or demoted by a monitor.
- Maximum **5 active monitors**; invites beyond the limit are refused with clear wording.
- Revocation removes new data access immediately and does not delete History.
- Invitation wording must not reveal whether an email already has an account.

## 6. Notifications (decision 4)

A dedicated **Notifications** area on the owner side, plus outcome notifications for
monitors. Notifications are **persistent, attributable, and actionable** — not
transient snackbars.

### 6.1 Owner notification center

| Notification | Action button | Destination |
| --- | --- | --- |
| Monitor submitted a hatch result | **Approve** / **Disapprove** | Result review for that batch |
| Monitor accepted an invitation | View access list | Shared-with panel |
| Invitation expired | Re-invite | Invite panel |
| Monitor access revoked (confirmation) | View access list | Shared-with panel |
| Batch requires attention (warning/error states) | Open batch | Current incubation |
| Residual/average reading concerns | Open batch | Readings |

Requirements:

- Each **actionable** notification carries an inline primary action
  (e.g. Approve / Disapprove) so the owner can act directly from the notification.
- The notification also opens the full detail screen for context before approving.
- Approve/Disapprove asks for confirmation, shows the monitor’s recorded count and
  evidence, and returns a persistent result message.
- Read/unread state is stored; the owner inbox shows a clear unread indicator.
- Notifications are **not** the source of truth: the underlying batch/result record
  remains authoritative if a notification is dismissed or missed.
- Duplicate notifications for the same event are deduplicated.

### 6.2 Monitor notifications

- Result **approved** or **returned** by the owner (with reason when provided).
- Access **revoked** by the owner.
- No hardware alarms are routed to monitors in v0.2 unless the owner also grants
  that specific incubator; alert policy remains a separate decision.

Push/background delivery is **out of scope** for v0.2; in-app notifications only.
Remote push would need a separate, reviewed design.

## 7. Data model (proposed, logical — not final SQL)

```
incubator_ownership
  incubator_id      (fk, unique)
  owner_user_id     (auth.users.id)
  created_at

incubator_memberships
  id
  incubator_id      (fk)
  invitee_email     (normalized)
  user_id           (nullable until accepted)
  role              ('monitor')
  status            ('pending' | 'active' | 'revoked' | 'declined' | 'expired')
  invited_by        (auth.users.id)
  invited_at, accepted_at, revoked_at, revoked_by
  expires_at        (7 days)

incubator_results
  id, incubator_id, batch_id
  submitted_by, submitted_at
  eggs_hatched
  status            ('pending_owner_confirmation' | 'approved' | 'returned')
  reviewed_by, reviewed_at, review_note
  readback_evidence (as per existing manual-result rules)

notifications
  id, recipient_user_id, incubator_id, type
  payload (ids only, no secrets)
  action_state ('unread' | 'read' | 'actioned' | 'dismissed')
  created_at

incubator_access_audit    -- append-only
  id, incubator_id, actor_user_id, action, target_user_id, detail, created_at
```

Notes:

- Existing `incubator_sessions` ids and columns are preserved; membership links to
  incubator/batch identity rather than duplicating incubation data.
- Exact column names, constraints and migration ordering require a scoped schema
  review before implementation.
- Compatibility with the proposed result-only API (manual-result 0.2) remains a
  separate contract decision; v0.2 must not silently adopt or migrate it.

## 8. Access-control rules (RLS requirements)

Server-enforced; the UI is never the security boundary.

1. Read access to an incubator/batch/reading/result requires owner or **active**
   membership with a verified email.
2. Membership insert/update/revoke is owner-only.
3. A monitor may insert a result only for an actively monitored incubator, and only
   one open result per batch.
4. **Only the owner may update result status to approved/returned.**
5. A monitor may not update membership, settings, lifecycle status, or any
   controller/hardware command state.
6. Notifications are readable only by their recipient; action state is recipient-only.
7. Revocation applies immediately to new requests; cached client data is discarded
   on next check. Cached screenshots/offline copies cannot be remotely erased —
   documented limitation, not a guarantee.
8. Anonymous sessions get no incubator access.
9. Service-role keys never ship in the app.
10. Maximum 5 active monitors is enforced server-side, not only in the UI.

## 9. UI requirements

**Owner / admin**

- Notifications area with unread indicator, actionable Approve/Disapprove buttons.
- "Shared with" panel: members, roles, status, pending invites, add-by-email,
  remove with confirmation, revocation timestamps, monitor count (x/5).
- Result review screen showing monitor attribution, submitted count and evidence.
- Owner-only controls are hidden or disabled for monitors — never silently failing.

**Monitor**

- Persistent banner: *"Viewing [Owner]'s incubator — monitor access."*
- Read-only batch/readings/History for shared incubators only.
- Provisional result entry labeled *"Will be sent to the owner for confirmation."*
- Status display for pending/approved/returned results.
- No Start/Stop/settings/invite controls anywhere for that batch.

**Both**

- Reuse `lib/theme/app_theme.dart` tokens, Poppins, and `FarmerNoticeCard` feedback
  (no snackbar-only errors).
- Responsive at 320 px and large text; existing frontend revisions preserved.
- Honest empty/loading/error states; no invented readings or success claims.

## 10. Edge cases

- Invitee email differs in case or has surrounding spaces.
- Invitee signs up after invitation expires.
- Invitee never verifies email → remains pending, no data access.
- Owner revokes while monitor has the app open.
- Monitor submits while the owner is offline; owner approves later from notifications.
- Owner disapproves; monitor resubmits corrected count; original retained in audit.
- Batch reaches duration while a result is pending confirmation — no automatic
  completion; the pending state stays visible.
- Existing running batch being shared: sharing must **not** create a batch, replay
  Start, or alter the current incubation.
- Sixth invite attempt is refused.
- Legacy batch with no ownership row → read-only "unclaimed" state; no automatic
  claiming.
- Monitor's account is deleted after acceptance → membership invalidated by
  missing user, not silently reassigned.

## 11. Acceptance criteria

1. Owner invites a verified second account; invitee accepts; both see the batch.
2. Unverified invitee receives no data access until verification.
3. An uninvited third account cannot read the batch by any client query.
4. Monitor sees only shared incubators, not the owner's others.
5. Monitor can submit one provisional result; History shows *"Waiting for owner
   confirmation"* and the batch is **not** Completed.
6. Owner approves from the notification action; batch becomes Completed with
   approval attribution.
7. Owner disapproves; monitor is notified with reason and may resubmit.
8. A second simultaneous submission is refused.
9. Revocation removes access on the next request and is audited.
10. Sixth monitor invite is refused.
11. Sharing an already-running batch creates no new batch and no Start event.
12. No service-role/secret key or password appears in the app bundle.

## 12. Security analysis

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Wrong person sees data | Privacy | Verified-email invitation, revocable, audited |
| Monitor records a false result | Record integrity | Provisional state, owner approval, attribution |
| Owner misses a submission | Operational | Persistent actionable notification center |
| Two people submit at once | Conflicting records | One open result per batch, conflict refusal |
| Stale access after removal | Privacy | Immediate server-side revocation |
| Cached/offline copies survive revocation | Limited privacy | Documented limitation |
| Email enumeration | Privacy | Neutral invite wording |
| Monitor attempts commands | Physical safety | Server-side role enforcement |
| Compromised monitor account | Data exposure | Revocation; no command authority |

Residual risks accepted by the owner as part of design approval. Not a penetration
test and not a production security claim.

## 13. Non-goals (v0.2)

- No shared passwords or shared logins.
- No anonymous/email-link-only access without an account.
- No monitor hardware control, Start/Stop, settings, or completion authority.
- No ownership transfer, multi-owner, or organization hierarchy.
- No remote push/background notification delivery.
- No change to the one-active-batch rule.
- No firmware, HC-05, RTC, or controller change.
- No production migration; test project only until separately approved.

## 14. Dependencies and separate gates

- **Not required:** firmware, Arduino, HC-05, RTC, wiring.
- **Separately pending:** Bluetooth readings delivery, account-scoped query
  migration, anonymous-startup removal, email delivery (custom SMTP), Android
  native verification.
- Implementation order should start with schema + RLS on `smarthatch-test`,
  followed by invitation/approval flows, then notifications, then UI polish.
- Production apply requires a separate explicitly scoped change with rollback.

## 15. Implementation status

**Design: APPROVED. Implementation: IN PROGRESS (local code only).**

Built so far, all local and uncommitted:

| Piece | Files | Verification |
| --- | --- | --- |
| Database migration | `supabase/migrations/20261107120000_shared_incubation_access.sql` | **Applied to `smarthatch-test` on 2026-11-09** via the dashboard SQL editor ("Success. No rows returned"). Post-apply inventory matched exactly: **5 tables, 8 RPCs, 11 policies, 5 triggers**. Not applied to the final/production project |
| Dart models + service | `lib/models/shared_incubation_access_models.dart`, `lib/services/shared_incubation_access_service.dart` | 30 targeted tests pass; analysis clean |
| Owner UI | `lib/screens/shared_access/*`, `lib/widgets/shared_access/monitor_banner.dart` | 10 widget tests pass |
| Monitor UI | `lib/widgets/shared_access/monitor_result_card.dart`, `lib/screens/shared_access/monitor_incubation_view.dart` | 10 widget tests pass |
| Combined shared-access suites | — | 50/50 pass; `dart analyze lib test` clean |

Coordinator review rejected one initial design: a policy let any authenticated
user claim any unclaimed session. It was replaced with creator-only ownership via
a `SECURITY DEFINER` trigger; legacy sessions stay read-only unclaimed.

Entry points are wired in `ProfileScreen`: **Shared access** (owner invite/revoke
panel for the active batch) and **Notifications** (real notification center with
approve/disapprove). Profile regression tests still pass (8/8).

**Not done yet:** loading existing result state into the monitor card, and
verifying the applied schema/RLS with positive and negative tests. The SQL is
applied to `smarthatch-test` (2026-11-09) but not yet exercised end-to-end. No
production project, firmware or hardware was touched.
