# Cross-platform acceptance protocol — 2026-12-07

**Status: NOT RUN.** This is the protocol for the next test session, not a
result. Nothing below has been executed against the hosted project. No step here
is authorization to deploy, provision accounts, change Auth settings, apply SQL,
or touch hardware.

## What "done" means for this test

**One Supabase identity, created in one client, usable in the other client,
showing the same authorized records — and no record visible to an account that
is not authorized for it.**

Everything else (hosted rollout, hardware telemetry) is a separate gate and is
explicitly out of scope for this protocol.

## Preconditions — each must be true before step 1

| # | Precondition | State |
|---|---|---|
| P1 | NDK 28.2.13676358 installed | **BLOCKED** (download in progress) |
| P2 | TEST APK built with `SUPABASE_URL` + `SUPABASE_ANON_KEY` dart-defines | blocked on P1 |
| P3 | APK artifact verified (aapt badging, apksigner, SHA-256) | blocked on P2 |
| P4 | Website loopback preview serving the external config overlay | prepared (`7c244d1`), needs reviewer approval |
| P5 | Website `connect-src` allows exactly the project origin | prepared, needs reviewer approval |
| P6 | Backend rules present on the target project | **NOT APPLIED** — needs the execution packet approval |
| P7 | Auth choices (callback/redirect/email/sender) decided | **DEFERRED** — but confirm-email is OFF, so signup itself is unblocked |

If P6 is not approved, run the protocol in **observe-only** mode: you can still
prove sign-in and record visibility, but not the hardened authorization rules.
Record which mode each run used.

## The protocol

Use one throwaway identity. Never reuse or convert a simulator account into a
genuine record.

### A. Account creation and cross-client sign-in

1. On the **website** loopback preview, sign up with a fresh email + password.
   - Expected: account created, no email-confirmation wall (confirm-email is OFF).
   - Falsifier: an error, or a confirmation wall appearing.
2. On the **Android TEST APK**, sign in with the *same* email + password.
   - Expected: successful sign-in, same account id.
   - Falsifier: "user not found", or a *different* account being created.
3. Confirm the two clients agree on identity: same user id, same email.
   - **This is the core claim of D41 (one cross-platform account system).**

### B. Same records, same authorization

4. Create one batch/session in one client. Note its exact id (decimal string —
   oversized bigint IDs must never be rounded).
5. Open the other client. Expected: the **same** record, same id, same fields.
   - Falsifier: a different id, a missing record, or two divergent copies.
6. Check History/details in both clients for identical content.
7. **Negative test (the one that matters most):** sign in with a *second, fresh*
   account in the other client.
   - Expected: **no** access to the first account's record.
   - Falsifier: any visibility of the other account's data.

### C. Invitation / monitor scope (if the rules are applied)

8. From the owner account, invite a monitor for that batch.
9. Accept as the second account. Expected: monitor sees **only** that batch.
10. Negative test: the monitor must not be able to perform owner-only actions
    (approve results, remove members, manage the batch).

### D. Result approval completes the cloud record

11. Owner approves a provisional result.
    - Expected: the **cloud** record is completed.
    - **Not** expected: any physical Stop of the incubator (D-decision: owner
      approval completes the cloud record only).

## Evidence to capture

- Exact commands and outputs (never a key, never a password).
- Screenshots of both clients side by side for steps 3, 5 and 7.
- The account ids and record ids used (ids only — no email addresses in shared
  reports).
- Which mode (P6 applied / observe-only) the run used.

## Explicitly NOT covered here

- Hosted SQL rollout, backup/restore, migration — see the execution packet.
- Hardware telemetry (D41 route: Uno → UART → ESP32 → Wi-Fi → Supabase) — needs
  Ally's corrected sketches, Cha's SEC-06 ingest fixes, per-device credentials
  and executed ingest tests. **Not ready.**
- Any physical incubator operation. The occupied batch stays untouched.
- Email delivery, password recovery, callback/redirect — still deferred.
- Independent-connection concurrency — still NOT RUN (sequential-only locally).

## Honest summary of current state

The local slice is verified: 707 Flutter tests, 121 website tests, backend and
SQL suites green, and the read-only main-project preflight confirmed every
executable precondition of the rollout candidate. **Hosted cross-device
behavior, Auth/JWT/email behavior, and hardware readiness are NOT certified.**
