# Flutter cutover checklist — SmartHatch DB v1 (draft)

Labels: **[1]** existing verified behavior · **[2]** proposed · **[3]** team decision · **[4]** required implementation · **[5]** unverified assumption.

## A. Existing, verified in code **[1]**

- `main.dart:35–38` auto-signs-in **anonymously** when no session exists (must be removed/replaced).
- `AccountAuthService` — complete: anonymous session ⇒ `signedOut`; `signedIn` requires non-empty e-mail **and** `emailConfirmedAt`; signup response alone never trusted; expired session ⇒ `signedOut`; safe error mapping; **`signIn`/`signUp` refuse while any session exists** (explicit protected-logout requirement in comments).
- `AuthGate` blocks its child until verified `signedIn`; `AccountAccessScreen` implements sign-up/sign-in UI; widget tests exist for all three (`auth_gate_test`, `account_access_screen_test`, `account_auth_service_test`, incl. "anonymous response is not accepted").
- `signOut()` implemented in the service — **no UI caller exists** **[1]**.
- `AuthGate` is **never instantiated**; `home: LandingPage`; landing page comment: *"Sign in link removed — no auth required"* **[1]**.
- No `42501` handling anywhere in `lib/` **[1]**; `completeSession` never checks affected rows **[1]**; `getPresets()` is called only from species/setup/history screens (all post-gate) **[1]**.
- **[5]** Test suites were not re-run in this task; hosted e-mail confirmation/redirects/Android callbacks are **unverified** (service doc says so itself).

## B. Required changes before cutover **[4]**

| # | Change | Why |
|---|---|---|
| B1 | Remove/defer anonymous bootstrap in `main()`, or have the gate `signOut()` an anonymous session first | otherwise `signIn` always throws `rejected` (`currentSession != null`) |
| B2 | Wire `AuthGate` as root of the incubator experience; keep landing public | verified identity required (approved §4) |
| B3 | Restore a sign-in entry point on `LandingPage` | it was deliberately removed |
| B4 | Sign-out / account-switch UI calling the existing `signOut()` | protected logout precedes account switch |
| B5 | Friendly `42501` handling on Start/Finish ("This phone isn't authorized for this incubator") | RLS denials otherwise surface as raw errors |
| B6 | `completeSession`: verify affected-row count before reporting success | silent no-op currently possible |
| B7 | `updateActiveSettings`: handle `23505` from the new singleton index (retry-as-update / friendly message) | two-phone first-write race |
| B8 | Update/retire the 7 BE-01 characterization tests pinning unscoped semantics | they would mis-describe the new backend |
| B9 | Distinct UI state: authenticated **but not a member** (zero rows) vs. signed-out | approved §6 |
| B10 | Expired-session UX: existing status logic already maps expiry → `signedOut`; ensure gate reacts (stream already wired inside gate) | **[5]** verify on device |

## C. Recommended release sequence **[2]** (database never migrates under an anonymous-dependent build)

1. **[5] Hosted authentication verification — target is a [3] decision; NO migration may be applied to it:** e-mail confirmation, e-mail link/redirect on Android, sign-up → confirm → sign-in end-to-end must be proven in a **hosted** environment (local mailpit does not prove hosted delivery **[A]**). Candidates: (a) `smarthatch-test` used for **auth flows only** — strictly no schema/migration/probe writes; (b) hosted scratch project (09 Option A2); (c) production itself only at cutover time (not recommended). Local-stack auth verification is still useful as an earlier, weaker check. **Blocker for everything below.**
2. **Ship the Flutter update FIRST** (B1–B10). Against the *old* schema it keeps working: legacy policies are open, so any authenticated (incl. freshly verified) account reads/writes as before; users create/verify their e-mail accounts now.
3. **Backup + restore rehearsal** of production (`08_backup_and_recovery.md`) — gate for the rest.
4. **DB migration window:** `00_pre…` → `01_migration.sql` → `03_post…`. Provision the two owners with the UUIDs of real accounts created in step 2.
5. **Post-cutover:** read-only verification passes → (separately approved) security test plan items → provision monitors → monitor app builds.
6. **Legacy-build containment [3]:** any phone still on the old anonymous build breaks at Start the moment the DB migrates (member-gated INSERT). Decide the forced-update/communication window *before* step 4.
7. **Rollback readiness:** `02_rollback.sql` reviewed and on hand; backup verified.

**Sequencing guarantee:** because step 2 ships first, the production database is never migrated while the deployed application still depends on anonymous access — old builds are retired/updated *before* the cutover window opens.
