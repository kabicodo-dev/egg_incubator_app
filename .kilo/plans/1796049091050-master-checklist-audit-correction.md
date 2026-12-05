# SmartHatch Master Checklist Audit Correction Report

**Date:** November 30, 2026  
**Source audit:** `.kilo/plans/1796047173433-master-checklist-audit.md`  
**Status:** READ-ONLY — no files modified, no checklist edited

---

## A. Confirmed Audit Findings

The following findings from the original audit are confirmed correct and remain valid:

| Finding | Evidence |
|---|---|
| `completeSession()` conditional guard implemented | `lib/services/supabase_service.dart:266-285` — filters by `id` + `status='Active'`, `.select('id')`, throws `SessionNotActiveException` |
| `SessionNotActiveException` class | `lib/services/supabase_service.dart:340-345` |
| `updateActiveSettings()` singleton race recovery | `lib/services/supabase_service.dart:66-126` — catches 23505, rereads winner, applies update |
| `_hasValidRegisteredSession` / `_hasAnonymousSession` / `_prepareForExplicitAuth()` | `lib/services/account_auth_service.dart:81-113` |
| AuthGate widget | `lib/screens/startup/auth_gate.dart:1-50` |
| AuthGate wired into SmartHatchApp | `lib/app.dart:84-86` |
| Automatic anonymous sign-in removed | `lib/main.dart:39-47` |
| 34/34 targeted tests passed (fake API, not live DB) | `test/session_ownership_audit_test.dart` (13) + `test/active_batch_finish_test.dart` (21) |
| MAIN manual REVOKEs executed via SQL Editor | Tracker line 243 — TRUNCATE revoked from anon/authenticated on 4 tables; DELETE revoked on sensor_readings; post-application verification confirmed |
| Backup created and SHA-256 verified | Tracker line 241; `C:\EggIncubator\backups\main_20261127_012259\` |
| 4 security migrations exist, none applied via migration system | All four migration files have `STATUS: PENDING` in headers |
| Phase E/F blocked on Kath and Ally | Checklist Phase E status: "Waiting for Kath"; SEC-06 waiting for Ally |

---

## B. Findings Requiring NEEDS REVIEW

### B-1. Hosted Supabase configuration evidence (G-SEC-01-7 through G-SEC-01-10)

**Checklist items:** Lines 142–145 — "Inspect Supabase email provider settings", "Inspect email confirmation setting", "Inspect Site URL and redirect allowlist", "Inspect confirmation email template"

**Current status:** Marked `[x]` with note "Source inspection completed."

**Problem:** No evidence exists that hosted Supabase configuration was actually inspected. The Flutter source was inspected, but that is not hosted Supabase configuration. There are no screenshots, SQL query results, dashboard exports, or API call records showing these settings were read from the hosted project `suopuhgtwyqkpupzvdng`.

**Recommendation:** Mark G-SEC-01-7 through G-SEC-01-10 as NEEDS REVIEW. Actual hosted Supabase dashboard/API inspection is required before these can be COMPLETE.

---

### B-2. SEC-03 historical key classification (G-SEC-03-2)

**Checklist item:** Line 186 — "Establish that the anon/publishable key is a public client key, not a service-role secret."

**Current status:** Marked `[x]`.

**Problem:** The classification was based on the environment variable name `SUPABASE_ANON_KEY` and documentation, not on independent confirmation of the actual key type. Tracker #50 line 60 explicitly states: "Key type (anon vs service-role) not confirmed without inspecting the commit diff (blocked by permission rules)."

**Recommendation:** Mark G-SEC-03-2 as NEEDS REVIEW. Historical exposure confirmation (commit `0d25b17` added the key) is supported, but actual key classification is not independently verified.

---

### B-3. SEC-05 item 13 — explicit approval for MAIN changes

**Checklist item:** Line 284 — "Obtain explicit approval before MAIN changes."

**Current status:** Marked `[x]`.

**Problem:** The manual REVOKEs were executed on MAIN via Supabase SQL Editor (tracker line 243), but there is no evidence of explicit authorization/approval for those specific SQL changes. The tracker records that execution occurred but does not document approval.

**Recommendation:** Mark G-SEC-05-13 as NEEDS REVIEW. Distinguish between "manual execution performed" and "explicit approval obtained."

---

## C. Unsupported COMPLETE Claims

| Item | Why unsupported |
|---|---|
| G-SEC-01-7 through G-SEC-01-10 | Hosted Supabase config not inspected; only Flutter source reviewed |
| G-SEC-03-2 | Key classified by env var name only; commit diff not inspected |
| G-SEC-05-13 | Manual REVOKEs executed on MAIN; no evidence of explicit approval |
| Phase C item 13 | "Reconcile remaining B1, B4, B5, and B7 concerns" — Phase B already marked these complete `[x]`; possible duplicate |

---

## D. Authentication Risks and Outstanding Verification

### D-1. `_requestPending` concurrency race window

**Finding:** Valid. The concurrency finding remains valid.

**Evidence from `lib/services/account_auth_service.dart`:**

In `signUp()` (lines 141–170) and `signIn()` (lines 172–204):
1. `_prepareForExplicitAuth()` is called with `await` — this is an `async` method that may `await _auth.signOut(scope: SignOutScope.local)` (line 111)
2. After `_prepareForExplicitAuth()` returns, `_requestPending = true` is set (lines 147, 178)
3. Then the actual auth call is awaited (lines 149, 181)
4. `_requestPending = false` is set in `finally` (lines 168, 202)

**Race window:** Between the `_requestPending` check inside `_prepareForExplicitAuth()` (line 104) and the `_requestPending = true` assignment (lines 147/178), two concurrent calls to `signUp()`/`signIn()` could both observe `_requestPending == false`, both proceed through `_prepareForExplicitAuth()`, both set `_requestPending = true`, and both make auth calls. The `_requestPending` guard does not protect the window between the check and the set.

**Status:** Authentication must NOT be marked fully verified. `flutter analyze` and `flutter test` have not been run against the new auth code.

### D-2. AuthGate wiring inconsistency

**Checklist item:** Line 140 — "Confirm AuthGate is not wired into production navigation."

**Problem:** `lib/app.dart:84-86` shows AuthGate IS wired into `SmartHatchApp.build()`:
```dart
home: bypassAuthGate
    ? content
    : AuthGate(authenticator: effectiveAuthenticator, child: content),
```
The authenticator defaults to `SignedOutAuthenticator` when none is provided, but AuthGate is in the widget tree. The checklist statement may have been accurate before the wiring change but is now potentially outdated.

**Status:** NEEDS REVIEW.

### D-3. Tests not executed

`flutter analyze` and `flutter test` have NOT been run against the modified authentication code (`account_auth_service.dart`, `auth_gate.dart`, `app.dart`, `main.dart`). The new auth tests exist but are unexecuted.

---

## E. Migration-by-Migration Status

### E-1. `20261130092600_active_settings_singleton.sql`

| Question | Answer |
|---|---|
| Manually executed on MAIN? | Yes — tracker line 85: "the singleton index was applied to MAIN and post-migration verification confirmed `active_settings_singleton` exists." |
| Present on MAIN? | Yes (per tracker evidence) |
| Present on TEST? | No — tracker line 243: "TEST untouched" |
| Applied through migration system? | No — file header says `STATUS: PENDING — not yet applied to MAIN or TEST` |
| Requires separate approval? | Yes |

### E-2. `20261130100700_incubator_sessions_update_guard.sql`

| Question | Answer |
|---|---|
| Manually executed on MAIN? | No evidence |
| Present on MAIN? | No — migration file header `STATUS: PENDING`; RLS policies in schema file are still permissive |
| Present on TEST? | No |
| Applied through migration system? | No |
| Requires separate approval? | Yes |

### E-3. `20261130110000_privilege_hardening.sql`

| Question | Answer |
|---|---|
| Manually executed on MAIN? | Yes — REVOKEs manually executed via Supabase SQL Editor (tracker line 243) |
| Present on MAIN? | Yes (TRUNCATE/DELETE revoked manually) |
| Present on TEST? | No — TEST untouched |
| Applied through migration system? | No — file header `STATUS: PENDING`; tracker confirms migration file not applied |
| Requires separate approval? | Yes |

### E-4. `20261130120000_sec01_user_id_column.sql`

| Question | Answer |
|---|---|
| Manually executed on MAIN? | No evidence |
| Present on MAIN? | No — `user_id` column not in `incubator_sessions` |
| Present on TEST? | No |
| Applied through migration system? | No — file header `STATUS: PENDING` |
| Requires separate approval? | Yes — must remain unapproved unless separately authorized under SEC-01 |

**Important:** The `user_id` migration adds an ownership column to `incubator_sessions`, which would alter the four-table MAIN architecture by introducing row ownership. Per the approved architecture decision (tracker #56 line 139), "MAIN retains its four legacy tables" and ownership columns are not approved. This migration must NOT be applied as part of any package without separate SEC-01 authorization.

---

## F. Exact Recommended Corrections to the Original Audit

### F-1. Section C (Items eligible to be marked COMPLETE)

**Change:** Reduce the list. Remove G-SEC-01-7 through G-SEC-01-10, G-SEC-03-2, and G-SEC-05-13 from any implication of completeness. These are NEEDS REVIEW, not COMPLETE.

### F-2. Section D (Items that must remain incomplete)

**Add:** G-SEC-01-7 through G-SEC-01-10 (hosted Supabase config inspection missing), G-SEC-03-2 (key type not independently confirmed), G-SEC-05-13 (explicit approval for MAIN changes not evidenced).

### F-3. Section E (Items requiring correction)

**Add correction E-1:** G-SEC-01-7 through G-SEC-01-10 marked `[x]` but no hosted Supabase configuration was inspected. Change to NEEDS REVIEW.

**Add correction E-2:** G-SEC-03-2 marked `[x]` but key type classified by env var name only. Change to NEEDS REVIEW.

**Add correction E-3:** G-SEC-05-13 marked `[x]` but no evidence of explicit approval for manual MAIN SQL execution. Change to NEEDS REVIEW.

**Add correction E-4:** Phase C item 13 ("Reconcile remaining B1, B4, B5, and B7 concerns") potentially duplicates Phase B items already marked complete. Mark NEEDS REVIEW to clarify scope.

### F-4. Section G (Recommended checklist updates)

**Add to G-5 (new items):**

- G-SEC-01-7: Change from `[x]` to `NEEDS REVIEW` — hosted Supabase email provider settings not inspected.
- G-SEC-01-8: Change from `[x]` to `NEEDS REVIEW` — hosted email confirmation setting not inspected.
- G-SEC-01-9: Change from `[x]` to `NEEDS REVIEW` — hosted Site URL and redirect allowlist not inspected.
- G-SEC-01-10: Change from `[x]` to `NEEDS REVIEW` — hosted confirmation email template not inspected.
- G-SEC-03-2: Change from `[x]` to `NEEDS REVIEW` — key classified by env var name; commit diff not inspected.
- G-SEC-05-13: Change from `[x]` to `NEEDS REVIEW` — no evidence of explicit approval for manual MAIN REVOKEs.
- Phase C item 13: Change from `[ ]` to `NEEDS REVIEW` — possible duplicate of Phase B items.

### F-5. Section H (Final recommendation)

**Revise:** Number of items that can safely be marked COMPLETE is further reduced. The three corrections above remove previously assumed completions. Zero additional items can be marked COMPLETE without new evidence.

---

## G. Explicit Statement

**No changes were made.** This is a strictly READ-ONLY correction report. The master checklist (`docs/SMARTHATCH-MASTER-REVIEW-CHECKLIST.md`), the security tracker (`docs/SECURITY-IMPLEMENTATION-TRACKER.md`), source code, tests, migration files, Git state, and hosted databases were not modified. No SQL was executed. No Flutter commands were run. No migrations were applied.

Await explicit approval before making any changes to the master checklist or any other file.