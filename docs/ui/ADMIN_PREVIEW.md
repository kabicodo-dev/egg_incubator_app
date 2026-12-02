# Simple admin UI — isolated preview

Run locally with `flutter run --no-pub -t lib/admin_preview.dart` on an available
development target. This entry point does not initialize Supabase, load environment
files, authenticate, persist data or access hardware. No APK was built by this task.
The normal app entry point and default navigation are unchanged. The preview uses
`SmartHatchApp` with an isolated home screen, sharing the actual app theme,
Google Fonts Poppins typography, app bar and button styles rather than duplicating
them. No credentials or Auth initialization are supplied by this UI root.

Features: fictional user search, fictional account verification/assignment states,
confirmed assignment/removal of one fictional batch, and session-only activity.
Restarting discards all demo changes. These fixtures are not legacy/running-batch
records, and the activity list is not a durable security audit log.

## Intended real account flow — not implemented

Use the same SmartHatch APK and normal email/password login for both roles.
A trusted server-side administrative grant identifies authorized admins; regular
signup cannot select or grant that role. Never hardcode an email/password allowlist
or place privileged keys in the app. UI routing is not an authorization boundary.
An admin can also have separately assigned farmer record access.

Before live integration, review the exact role/capability contract, privileged-role
provisioning, account-scoped RLS/RPC enforcement, assignment/revocation transactions
and durable audit; test anonymous/unverified/unassigned/non-admin denial, ID spoofing,
direct endpoint calls, revoked roles, concurrent assignments and account switching.
Preserve original record actors, immutable results and unknown write outcomes.
Do not use the demo callbacks as backend code. Require separately scoped Auth/database
authorization and rollback before changes; no controller commands are included.

This UI request expands the earlier farmer-only screen scope. It does not authorize
production Auth/RLS/configuration changes, admin account creation or deployment.
