# Owner provisioning & recovery runbook — SmartHatch DB v1 (draft)

Labels: **[1]** existing verified behavior · **[2]** proposed design · **[3]** team decision · **[4]** required implementation · **[5]** unverified assumption.

## 1. Initial provisioning (approved §4 — two verified owners, server-side)

**Values WE must supply — nothing is ever invented:**

| Placeholder | Value required | Rule |
|---|---|---|
| `{{ REQUIRED INPUT: incubator display name … }}` | human-readable machine name | any non-empty name |
| `{{ REQUIRED INPUT: verified email account UUID 1 }}` | UUID of account #1 | exists in `auth.users`, `email_confirmed_at IS NOT NULL`, `is_anonymous = false` |
| `{{ REQUIRED INPUT: verified email account UUID 2 }}` | UUID of account #2 | same rules, and **≠ UUID 1** |

**Procedure [2]:**

1. **Create the two accounts** through the app's sign-up flow (`AccountAuthService.signUp`, screens exist **[4: not wired yet]`) or the Supabase Dashboard — each with its own e-mail, confirmed via the verification e-mail. **[5]** Hosted e-mail confirmation must be verified first (see cutover checklist).
2. **Read the UUIDs** from Dashboard → Authentication → Users (or a read-only `SELECT id … FROM auth.users` you run yourself). Paste them into Step 12 of `01_migration.sql`.
3. **Run `00_pre_migration_verification.sql`** — baseline + guards must pass.
4. **Execute `01_migration.sql`** (after full pre-migration checklist). Step 12 re-validates *inside the transaction*: distinct UUIDs, account exists, confirmed, not anonymous — any failure aborts everything.
5. **Validate** with `03_post_migration_verification.sql` — `owner_memberships` must show two `owner/active` rows with distinct `user_id`s (POST-5/5b/5c assertions).

**Additional members (monitors) [2]:** server-side `INSERT INTO incubation_memberships (incubator_id, user_id, invitee_email, role, status, accepted_at) VALUES (1, '<verified-uuid>', '<e-mail from auth.users>', 'monitor', 'active', now());` — always gate on `email_confirmed_at IS NOT NULL` first. The owner-invite RPC exists but has **no app UI [4]**; provisioning stays server-side for v1.

**Why unauthorized users cannot get in [2]:** `anon` has zero policies everywhere; authenticated non-members fail every membership predicate (empty reads, `42501` writes); RPCs re-check server-side; anonymous accounts are rejected by the provisioning validation *and* by `shared_accept_invitation` (`email_not_verified`).

## 2. Recovery & replacement **[2]**

| Scenario | Procedure | Guard |
|---|---|---|
| Owner forgot password, e-mail accessible | Supabase Dashboard → Authentication → reset password (or in-app reset flow) | no membership change needed — identity (`user_id`) never changes |
| Owner's account permanently lost | **Add the new owner first**, then revoke the old membership — two statements, add-then-revoke | `incubation_memberships_require_owner_trg` refuses any change that would leave **0 active owners** (`owner_count_required`) |
| Planned owner replacement | same add-then-revoke order | same trigger |
| Suspected compromised owner account | provision replacement owner → set old row `status='revoked', revoked_at=now(), revoked_by=<other-owner>` → review `incubation_access_audit` | trigger prevents last-owner revocation |

**Rules [2]:**
- Never `DELETE` membership rows (revoke instead — history and audit continuity).
- Never revoke both owners in any sequence: the trigger blocks the *last* one; the second owner can only be replaced by adding a third first.
- **[3] Decision required:** who holds Supabase dashboard/project-admin credentials for break-glass recovery, and whether a password manager vault holds the two owner account credentials. This custody decision is yours.

## 3. What provisioning deliberately does NOT do

- Does not create accounts or send e-mails (that is the app/Dashboard's job).
- Does not touch anonymous users — they can never be provisioned (Step 12 validates `is_anonymous = false`).
- Does not assign roles other than `owner`/`monitor` — `operator` does not exist in v1 (approved §2).
- Does not write any `incubation_ownership` provenance for historical rows (session id=4 stays creator-NULL by design).
