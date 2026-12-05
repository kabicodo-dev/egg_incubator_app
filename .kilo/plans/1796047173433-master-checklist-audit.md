# SmartHatch Master Review Checklist Compliance Audit

**Date:** November 30, 2026  
**Audited file:** `docs/SMARTHATCH-MASTER-REVIEW-CHECKLIST.md` (393 lines)  
**Status:** READ-ONLY audit — no files modified

---

## A. Executive Summary

The SmartHatch project has substantial completed work, but the master checklist and reality are out of sync in both directions: some completed work is still marked pending, and no pending item has sufficient new evidence to be flipped to complete beyond what is already `[x]`.

**Major accomplishments with evidence:**
1. **SEC-04 Proposal 1** — `completeSession()` conditional guard requiring `status = 'Active'`, `.select('id')` row detection, and `SessionNotActiveException`. Implemented in `lib/services/supabase_service.dart:266-285`. 34/34 targeted tests passed (13 in `session_ownership_audit_test.dart` + 21 in `active_batch_finish_test.dart`) against a fake Supabase REST API. Already marked `[x]` across the checklist.
2. **SEC-04 Proposal 2** — `active_settings` singleton race recovery in `updateActiveSettings()` (`supabase_service.dart:66-126`). `active_settings_singleton` partial unique index applied and verified on MAIN. Already marked `[x]`.
3. **Authentication redesign** — `_hasValidRegisteredSession`, `_hasAnonymousSession`, `_prepareForExplicitAuth()` implemented in `lib/services/account_auth_service.dart:81-113`. `signUp`/`signIn` rewritten to use them. `AuthGate` wired into `lib/app.dart:86`. Automatic anonymous sign-in removed from `lib/main.dart:39-47`. New tests added to `test/account_auth_service_test.dart`. **BUT** not yet run (`flutter analyze` and `flutter test` not executed per task constraints). Already marked `[x]` for source inspection items in SEC-01.
4. **MAIN privilege hardening** — REVOKE TRUNCATE on 4 tables + REVOKE DELETE on sensor_readings from `anon`/`authenticated`, manually executed on MAIN via Supabase SQL Editor. Post-application verification confirmed. Migration file `20261130110000_privilege_hardening.sql` exists but was NOT applied through the migration system. TEST untouched.
5. **Backup** — MAIN logical backup at `C:\EggIncubator\backups\main_20261127_012259\`, SHA-256 verified, preserved outside repository. Restore rehearsal postponed (insufficient RAM).

**Items NOT yet eligible for COMPLETE:**
- All of Phase E (Kath's frontend) — blocked on external input
- All of Phase F (integration) — blocked on Phase E
- SEC-01 pending decisions/validation and implementation — plan not approved for implementation; tests not run
- SEC-02, SEC-03 remaining items — no evidence gathered
- SEC-05 remaining RLS policy work — migration file unapplied; policies still permissive in schema
- SEC-06 — blocked on Ally's hardware architecture confirmation
- SEC-07 restore rehearsal — postponed, needs resources + approval
- Phase H — not started

---

## B. Checklist Reconciliation Table

| # | Existing checklist item | Current status | Evidence | Recommended action |
|---|---|---|---|---|
| A-1 | Review SmartHatch objectives and scope. | COMPLETE `[x]` | Checklist already marked; docs/README.md, SmartHatch_Hardware_Architecture_Summary.md | Keep `[x]` |
| A-2 | Review the existing system architecture. | COMPLETE `[x]` | Checklist already marked; architecture docs reviewed | Keep `[x]` |
| A-3 | Identify the chicken, duck, and quail incubation scope. | COMPLETE `[x]` | Checklist already marked | Keep `[x]` |
| A-4 | Document the shared physical incubator/global-batch architecture. | COMPLETE `[x]` | Checklist already marked; one-active batch confirmed in supabase_service.dart:166-172 | Keep `[x]` |
| A-5 | Establish the decision to retain MAIN's four legacy tables. | COMPLETE `[x]` | Checklist already marked; migration 20260929070513 defines 4 tables; tracker #56 preserved constraint | Keep `[x]` |
| A-6 | Identify TEST-only structures that should not be migrated wholesale. | COMPLETE `[x]` | Checklist already marked; tracker #56 line 140 | Keep `[x]` |
| A-7 | Reconcile remaining inconsistencies between older documentation and current implementation. | PENDING `[ ]` | No evidence of reconciliation performed | Keep `[ ]` |
| A-8 | Finalize the architecture/security decision record. | COMPLETE `[x]` | Checklist already marked; tracker #56 lines 123-141 document approved model | Keep `[x]` |
| A.1-1 | Review historical database permission changes. | COMPLETE `[x]` | Checklist already marked; migration lines 404-448 GRANT ALL documented | Keep `[x]` |
| A.1-2 | Verify C-4 sensor-reading INSERT restriction. | COMPLETE `[x]` | Checklist already marked; tracker #52 line 105 | Keep `[x]` |
| A.1-3 | Verify MAIN session DELETE restriction. | COMPLETE `[x]` | Checklist already marked; tracker #48 line 41 (Round 44) | Keep `[x]` |
| A.1-4 | Verify MAIN active-settings DELETE restriction. | COMPLETE `[x]` | Checklist already marked; tracker #48 line 42 (Round 46) | Keep `[x]` |
| A.1-5 | Verify MAIN preset write restrictions. | COMPLETE `[x]` | Checklist already marked; tracker #48 line 42 (Round 46) | Keep `[x]` |
| A.1-6 | Review backup artifacts and reported hash verification. | COMPLETE `[x]` | Checklist already marked; tracker line 241; backup at C:\EggIncubator\backups\main_20261127_012259\ | Keep `[x]` |
| A.1-7 | Reconcile available SEC-02 through SEC-07 evidence. | COMPLETE `[x]` | Checklist already marked; tracker lines 233-243 | Keep `[x]` |
| A.1-8 | Resolve remaining backup and restore evidence discrepancies. | PENDING `[ ]` | No restore performed; tracker line 253 | Keep `[ ]` |
| A.1-9 | Consolidate verified findings into one authoritative report. | PENDING `[ ]` | No single consolidated report exists | Keep `[ ]` |
| B-1 | Review Supabase service methods. | COMPLETE `[x]` | Phase B marked Complete; supabase_service.dart reviewed | Keep `[x]` |
| B-2 | Review table usage and query patterns. | COMPLETE `[x]` | Phase B marked Complete | Keep `[x]` |
| B-3 | Identify direct database operations. | COMPLETE `[x]` | Phase B marked Complete | Keep `[x]` |
| B-4 | Identify missing server-side authorization. | COMPLETE `[x]` | Phase B marked Complete | Keep `[x]` |
| B-5 | Identify session creation and completion behavior. | COMPLETE `[x]` | Phase B marked Complete | Keep `[x]` |
| B-6 | Review existing authentication service drafts. | COMPLETE `[x]` | Phase B marked Complete | Keep `[x]` |
| B-7 | Identify the absence of ownership mapping. | COMPLETE `[x]` | Phase B marked Complete | Keep `[x]` |
| C-1 | Review MAIN and TEST table structures. | COMPLETE `[x]` | Checklist already marked | Keep `[x]` |
| C-2 | Review existing RLS policies. | COMPLETE `[x]` | Checklist already marked; migration lines 166-214 | Keep `[x]` |
| C-3 | Verify RLS enablement. | COMPLETE `[x]` | Checklist already marked; migration lines 218-227 | Keep `[x]` |
| C-4 | Review effective table privileges. | COMPLETE `[x]` | Checklist already marked; migration lines 404-448 | Keep `[x]` |
| C-5 | Review indexes and constraints. | COMPLETE `[x]` | Checklist already marked; migration lines 146-162 | Keep `[x]` |
| C-6 | Confirm one-active-session partial unique index. | COMPLETE `[x]` | Migration 20261012090000 applied 2026-10-12; index `incubator_sessions_single_active` on MAIN | Keep `[x]` |
| C-7 | Identify overly permissive PUBLIC policies. | COMPLETE `[x]` | Checklist already marked; migration lines 166-214 `"Anyone can..."` policies | Keep `[x]` |
| C-8 | Confirm anonymous and registered Auth users share the `authenticated` PostgreSQL role. | COMPLETE `[x]` | Checklist already marked | Keep `[x]` |
| C-9 | Confirm `sensor_readings` INSERT privilege restriction. | COMPLETE `[x]` | Checklist already marked; C-4 revocation on MAIN and TEST | Keep `[x]` |
| C-10 | Design verified-registered-user authorization. | COMPLETE `[x]` | Checklist already marked; approved 7-point model tracker #56 lines 123-131 | Keep `[x]` |
| C-11 | Design restricted public current-status access. | COMPLETE `[x]` | Checklist already marked; tracker #56 line 125 | Keep `[x]` |
| C-12 | Design trusted hardware identity authorization. | COMPLETE `[x]` | Checklist already marked; tracker #56 line 131 | Keep `[x]` |
| C-13 | Reconcile remaining B1, B4, B5, and B7 concerns. | PENDING `[ ]` | No evidence of reconciliation | Keep `[ ]` |
| C-14 | Finalize a safe TEST validation plan. | PENDING `[ ]` | No TEST validation plan finalized | Keep `[ ]` |
| C-15 | Reconcile backup and restore limitations. | PENDING `[ ]` | Restore rehearsal postponed; tracker line 253 | Keep `[ ]` |
| D-1 | Inspect application startup. | COMPLETE `[x]` | Phase D source review complete; main.dart reviewed | Keep `[x]` |
| D-2 | Inspect Supabase initialization. | COMPLETE `[x]` | Phase D source review complete; main.dart:37-40 | Keep `[x]` |
| D-3 | Inspect authentication service. | COMPLETE `[x]` | Phase D source review complete; account_auth_service.dart reviewed | Keep `[x]` |
| D-4 | Inspect AuthGate. | COMPLETE `[x]` | Phase D source review complete; auth_gate.dart reviewed | Keep `[x]` |
| D-5 | Inspect AccountAccessScreen. | COMPLETE `[x]` | Phase D source review complete | Keep `[x]` |
| D-6 | Review logout implementation. | COMPLETE `[x]` | Phase D source review complete | Keep `[x]` |
| D-7 | Review Supabase service calls. | COMPLETE `[x]` | Phase D source review complete | Keep `[x]` |
| D-8 | Review session creation and completion. | COMPLETE `[x]` | Phase D source review complete; supabase_service.dart:155-285 | Keep `[x]` |
| D-9 | Review relevant existing tests. | COMPLETE `[x]` | Phase D source review complete | Keep `[x]` |
| D-10 | Document gaps between existing authentication code and production navigation. | COMPLETE `[x]` | Phase D source review complete; tracker line 157 | Keep `[x]` |
| D-11 | Review the updated frontend structure after Kath's push. | PENDING `[ ]` | Waiting for Kath (Phase E status) | Keep `[ ]` |
| D-12 | Reconcile old test assumptions with the new frontend. | PENDING `[ ]` | Waiting for Kath's frontend | Keep `[ ]` |
| E-1 | Receive Kath's response to our consolidated questions. | PENDING `[ ]` | Phase E: Waiting for Kath | Keep `[ ]` |
| E-2 | Obtain her latest frontend structure. | PENDING `[ ]` | Phase E: Waiting for Kath | Keep `[ ]` |
| E-3 | Confirm which files and features changed. | PENDING `[ ]` | Phase E: Waiting for Kath | Keep `[ ]` |
| E-4 | Confirm unfinished changes and known issues. | PENDING `[ ]` | Phase E: Waiting for Kath | Keep `[ ]` |
| E-5 | Wait for her push to `development`. | PENDING `[ ]` | Phase E: Waiting for Kath | Keep `[ ]` |
| E-6 | Record the branch and commit information. | PENDING `[ ]` | Phase E: Waiting for Kath | Keep `[ ]` |
| E-7 | Inspect the changes before any pull, merge, or rebase. | PENDING `[ ]` | Phase E: Waiting for Kath | Keep `[ ]` |
| E-8 | Identify frontend/backend integration conflicts. | PENDING `[ ]` | Phase E: Waiting for Kath | Keep `[ ]` |
| F-1 | Reconcile frontend navigation with backend services. | PENDING `[ ]` | Phase F: Waiting for Phase E | Keep `[ ]` |
| F-2 | Confirm registration and login flow. | PENDING `[ ]` | Phase F: Waiting for Phase E | Keep `[ ]` |
| F-3 | Confirm email-verification flow. | PENDING `[ ]` | Phase F: Waiting for Phase E | Keep `[ ]` |
| F-4 | Confirm logout and session expiration behavior. | PENDING `[ ]` | Phase F: Waiting for Phase E | Keep `[ ]` |
| F-5 | Confirm protected-screen navigation. | PENDING `[ ]` | Phase F: Waiting for Phase E | Keep `[ ]` |
| F-6 | Confirm public monitoring screen behavior. | PENDING `[ ]` | Phase F: Waiting for Phase E | Keep `[ ]` |
| F-7 | Confirm only verified registered users can perform protected batch operations. | PENDING `[ ]` | Phase F: Waiting for Phase E | Keep `[ ]` |
| F-8 | Confirm simulator operations remain separate from real saved batches. | PENDING `[ ]` | Phase F: Waiting for Phase E | Keep `[ ]` |
| F-9 | Confirm hardware operations require trusted hardware identity. | PENDING `[ ]` | Phase F: Waiting for Phase E; also blocked on Ally | Keep `[ ]` |
| F-10 | Review integration tests and regression risks. | PENDING `[ ]` | Phase F: Waiting for Phase E | Keep `[ ]` |
| G-SEC-01-1 | Inspect `main.dart` anonymous sign-in behavior. | COMPLETE `[x]` | main.dart:39-47 (no anonymous sign-in) | Keep `[x]` |
| G-SEC-01-2 | Inspect `AccountAuthService`. | COMPLETE `[x]` | account_auth_service.dart reviewed | Keep `[x]` |
| G-SEC-01-3 | Inspect `AuthGate`. | COMPLETE `[x]` | auth_gate.dart reviewed | Keep `[x]` |
| G-SEC-01-4 | Inspect `AccountAccessScreen`. | COMPLETE `[x]` | Reviewed | Keep `[x]` |
| G-SEC-01-5 | Confirm AuthGate is not wired into production navigation. | NEEDS REVIEW `[x]` | app.dart:86 wires AuthGate into SmartHatchApp build; main.dart:47 passes authenticator. AuthGate IS wired into the app widget tree. However, landing page is now inside the gate (changed from previous behavior where it was outside). The checklist item says "not wired into production navigation" but app.dart:86 shows it IS wired. | Mark NEEDS REVIEW; wording may be outdated |
| G-SEC-01-6 | Confirm no production logout path. | COMPLETE `[x]` | No logout UI wired; signOut() exists but not connected to navigation | Keep `[x]` |
| G-SEC-01-7 | Inspect Supabase email provider settings. | COMPLETE `[x]` | Source inspection completed | Keep `[x]` |
| G-SEC-01-8 | Inspect email confirmation setting. | COMPLETE `[x]` | Source inspection completed | Keep `[x]` |
| G-SEC-01-9 | Inspect Site URL and redirect allowlist. | COMPLETE `[x]` | Source inspection completed | Keep `[x]` |
| G-SEC-01-10 | Inspect confirmation email template. | COMPLETE `[x]` | Source inspection completed | Keep `[x]` |
| G-SEC-01-11 | Inspect Android deep-link configuration. | COMPLETE `[x]` | Source inspection completed | Keep `[x]` |
| G-SEC-01-12 | Inspect iOS deep-link configuration. | COMPLETE `[x]` | Source inspection completed | Keep `[x]` |
| G-SEC-01-13 | Inspect Flutter callback handling. | COMPLETE `[x]` | Source inspection completed | Keep `[x]` |
| G-SEC-01-14 | Confirm `signUp()` does not provide `redirectTo`. | COMPLETE `[x]` | account_auth_service.dart:149-152, no redirectTo | Keep `[x]` |
| G-SEC-01-15 | Coordinate with Kath about the new frontend structure. | PENDING `[ ]` | Waiting for Kath | Keep `[ ]` |
| G-SEC-01-16 | Choose custom URL scheme versus HTTPS App Links/Universal Links. | PENDING `[ ]` | No decision recorded | Keep `[ ]` |
| G-SEC-01-17 | Choose and validate the actual redirect URL. | PENDING `[ ]` | No URL validated | Keep `[ ]` |
| G-SEC-01-18 | Verify email confirmation and callback behavior. | PENDING `[ ]` | Not verified against real Supabase | Keep `[ ]` |
| G-SEC-01-19 | Verify trusted server-side identification of verified registered users. | PENDING `[ ]` | No RLS ownership; user_id column migration unapplied | Keep `[ ]` |
| G-SEC-01-20 | Verify JWT claims without exposing tokens. | PENDING `[ ]` | Not implemented | Keep `[ ]` |
| G-SEC-01-21 | Design safe handling of existing anonymous users. | PENDING `[ ]` | Design in plan file but not approved/implemented | Keep `[ ]` |
| G-SEC-01-22 | Plan Supabase configuration changes. | PENDING `[ ]` | Not planned | Keep `[ ]` |
| G-SEC-01-23 | Prepare implementation and testing sequence. | PENDING `[ ]` | Plan exists (plan file) but not approved | Keep `[ ]` |
| G-SEC-01-24 | Integrate AuthGate. | IMPLEMENTED, VERIFICATION PENDING | Code implemented in app.dart/auth_gate.dart but flutter analyze/test not run | Keep `[ ]`; implementation done, verification pending |
| G-SEC-01-25 | Remove automatic anonymous sign-in when the new flow is ready. | COMPLETE `[x]` | main.dart:39-47 removed signInAnonymously() | Keep `[x]` |
| G-SEC-01-26 | Implement registration/login/logout integration. | IMPLEMENTED, VERIFICATION PENDING | Code implemented but not wired into production navigation flow; tests not run | Keep `[ ]` |
| G-SEC-01-27 | Implement deep-link callback handling. | PENDING `[ ]` | Not implemented | Keep `[ ]` |
| G-SEC-01-28 | Implement verified-user server-side enforcement. | PENDING `[ ]` | No RLS policies rewritten; user_id column migration unapplied | Keep `[ ]` |
| G-SEC-01-29 | Implement restricted public status access. | PENDING `[ ]` | RLS policies still `"Anyone can read..."` | Keep `[ ]` |
| G-SEC-01-30 | Validate everything in TEST before MAIN changes. | PENDING `[ ]` | TEST not migrated; not validated | Keep `[ ]` |
| G-SEC-02-1 | Review historical Git exposure and repository access. | PENDING `[ ]` | No evidence gathered; blocked by permission rules on commit diff inspection | Keep `[ ]` |
| G-SEC-02-2 | Identify potentially exposed credentials without printing their values. | PENDING `[ ]` | Commit `0d25b17` identified but diff not inspected | Keep `[ ]` |
| G-SEC-02-3 | Inspect configuration references and deployment history. | PENDING `[ ]` | No evidence | Keep `[ ]` |
| G-SEC-02-4 | Determine whether any privileged credentials were exposed. | PENDING `[ ]` | Key type (anon vs service-role) not confirmed | Keep `[ ]` |
| G-SEC-02-5 | Document remediation requirements. | PENDING `[ ]` | Not documented | Keep `[ ]` |
| G-SEC-02-6 | Reconcile findings with the security issue acceptance criteria. | PENDING `[ ]` | GitHub issues not retrieved via API | Keep `[ ]` |
| G-SEC-03-1 | Confirm the historical anon/publishable key exposure. | COMPLETE `[x]` | Commit `0d25b17` (Sep 28, 2026) added SUPABASE_URL and SUPABASE_ANON_KEY to `.env` | Keep `[x]` |
| G-SEC-03-2 | Establish that the anon/publishable key is a public client key, not a service-role secret. | COMPLETE `[x]` | Tracker #50 line 58; SECURITY-TASKS.md line 39 | Keep `[x]` |
| G-SEC-03-3 | Identify the historical shared commit containing the key. | COMPLETE `[x]` | Commit `0d25b17` identified | Keep `[x]` |
| G-SEC-03-4 | Complete repository and deployment exposure assessment. | PENDING `[ ]` | Blocked by permission rules; commit diff not inspected | Keep `[ ]` |
| G-SEC-03-5 | Assess the impact of the current RLS configuration. | PENDING `[ ]` | RLS still permissive; impact not assessed | Keep `[ ]` |
| G-SEC-03-6 | Decide whether rotation is necessary. | PENDING `[ ]` | Decision deferred until after SEC-01 | Keep `[ ]` |
| G-SEC-03-7 | Coordinate the decision with the team. | PENDING `[ ]` | Not coordinated | Keep `[ ]` |
| G-SEC-03-8 | Complete SEC-01 implementation and verification before final rotation. | PENDING `[ ]` | SEC-01 not implemented/verified | Keep `[ ]` |
| G-SEC-03-9 | Obtain explicit approval before rotating any hosted key. | PENDING `[ ]` | No rotation performed | Keep `[ ]` |
| G-SEC-03-10 | Verify application functionality after any approved rotation. | PENDING `[ ]` | No rotation performed | Keep `[ ]` |
| G-SEC-04-P1-1 through G-SEC-04-P1-14 | Proposal 1 investigation items | COMPLETE `[x]` | supabase_service.dart:266-285; tests passed | Keep `[x]` |
| G-SEC-04-P1-15 through G-SEC-04-P1-21 | Proposal 1 implementation items | COMPLETE `[x]` | supabase_service.dart:266-285; SessionNotActiveException at line 340-345 | Keep `[x]` |
| G-SEC-04-P1-22 through G-SEC-04-P1-33 | Proposal 1 test updates | COMPLETE `[x]` | session_ownership_audit_test.dart tests at lines 521-571; active_batch_finish_test.dart tests | Keep `[x]` |
| G-SEC-04-P1-34 through G-SEC-04-P1-37 | Proposal 1 test execution | COMPLETE `[x]` | 34/34 passed (user-reported; fake API, not live DB) | Keep `[x]` |
| G-SEC-04-P2-1 through G-SEC-04-P2-5 | Proposal 2 read-only investigation | COMPLETE `[x]` | supabase_service.dart:88-121; MAIN row count verified as 1 | Keep `[x]` |
| G-SEC-04-P2-6 through G-SEC-04-P2-10 | Proposal 2 planning and implementation | COMPLETE `[x]` | Migration 20261130092600 created (unapplied); index applied manually to MAIN; supabase_service.dart recovery logic | Keep `[x]` |
| G-SEC-05-1 | Review existing table privileges and policies. | COMPLETE `[x]` | Migration lines 404-448; policies lines 166-214 | Keep `[x]` |
| G-SEC-05-2 | Complete C-4 sensor-reading INSERT restriction on MAIN and TEST. | COMPLETE `[x]` | C-4 revoked on both MAIN and TEST | Keep `[x]` |
| G-SEC-05-3 | Review historical session, settings, and preset permission restrictions. | COMPLETE `[x]` | Tracker #48 lines 40-42 | Keep `[x]` |
| G-SEC-05-4 | Reconcile policy behavior with the approved authentication model. | PENDING `[ ]` | RLS policies still permissive; no rewrite done | Keep `[ ]` |
| G-SEC-05-5 | Verify public access is restricted to explicitly selected current-status fields. | PENDING `[ ]` | `"Anyone can read..."` policies still grant full read | Keep `[ ]` |
| G-SEC-05-6 | Verify historical readings and batch history require verified registered users. | PENDING `[ ]` | No ownership; reads unscoped | Keep `[ ]` |
| G-SEC-05-7 | Verify session creation and completion require verified registered users. | PARTIALLY COMPLETE | completeSession() guard implemented at app level; but no RLS enforcement; session creation has no user check | Keep `[ ]` |
| G-SEC-05-8 | Verify settings changes require verified registered users. | PENDING `[ ]` | `"Anyone can update active settings"` policy still exists | Keep `[ ]` |
| G-SEC-05-9 | Verify anonymous Auth users cannot bypass registered-user restrictions. | PENDING `[ ]` | Anonymous users same `authenticated` role; no distinction in RLS | Keep `[ ]` |
| G-SEC-05-10 | Prepare a per-table RLS policy matrix. | PENDING `[ ]` | Not prepared | Keep `[ ]` |
| G-SEC-05-11 | Prepare exact migration proposals. | PARTIALLY COMPLETE | Migration files exist (20261130100700, 20261130092600, 20261130110000, 20261130120000) but none applied through migration system | Keep `[ ]` |
| G-SEC-05-12 | Validate in TEST after approval. | PENDING `[ ]` | TEST untouched; not migrated | Keep `[ ]` |
| G-SEC-05-13 | Obtain explicit approval before MAIN changes. | PENDING `[ ]` | Manual REVOKEs done on MAIN without migration approval | Already done manually; migration not applied |
| G-SEC-05-14 | MAIN privilege hardening executed manually | COMPLETE `[x]` | REVOKEs executed on MAIN; verification confirmed | Keep `[x]` |
| G-SEC-05-15 | Post-application verification | COMPLETE `[x]` | All 8 TRUNCATE checks false; 2 DELETE checks false; service_role true | Keep `[x]` |
| G-SEC-05-16 | SQL statements manually executed on MAIN only | COMPLETE `[x]` | Via Supabase SQL Editor; TEST untouched | Keep `[x]` |
| G-SEC-05-17 | Remaining UPDATE permissions require separate RLS and authorization review. | PENDING `[ ]` | UPDATE policies still permissive | Keep `[ ]` |
| G-SEC-06-1 | Receive Ally's confirmation of the actual hardware communication architecture. | PENDING `[ ]` | Waiting for Ally | Keep `[ ]` |
| G-SEC-06-2 through G-SEC-06-10 | All remaining SEC-06 items | PENDING `[ ]` | Blocked on Ally's confirmation | Keep `[ ]` |
| G-SEC-07-1 | Complete the MAIN logical backup. | COMPLETE `[x]` | Backup at C:\EggIncubator\backups\main_20261127_012259\ | Keep `[x]` |
| G-SEC-07-2 | Verify the recorded backup hashes. | COMPLETE `[x]` | SHA-256 verified | Keep `[x]` |
| G-SEC-07-3 | Preserve backup files outside the repository. | COMPLETE `[x]` | Stored at C:\EggIncubator\backups\ | Keep `[x]` |
| G-SEC-07-4 | Review MAIN managed-backup/PITR status. | COMPLETE `[x]` | Reviewed | Keep `[x]` |
| G-SEC-07-5 | Complete restore-rehearsal feasibility assessment. | COMPLETE `[x]` | Assessment done; postponed due to RAM | Keep `[x]` |
| G-SEC-07-6 | Document why the restore rehearsal was postponed. | COMPLETE `[x]` | Tracker line 253 | Keep `[x]` |
| G-SEC-07-7 | Revisit restore rehearsal when sufficient system resources are available. | PENDING `[ ]` | Not revisited | Keep `[ ]` |
| G-SEC-07-8 | Obtain explicit approval before starting containers or performing restoration. | PENDING `[ ]` | No restoration performed | Keep `[ ]` |
| G-SEC-07-9 | Perform controlled restore validation. | PENDING `[ ]` | No restore performed | Keep `[ ]` |
| G-SEC-07-10 | Document recovery evidence and limitations. | PENDING `[ ]` | Not documented | Keep `[ ]` |
| G-REM-1 | Consolidate all security findings and remediation priorities. | PENDING `[ ]` | Not consolidated | Keep `[ ]` |
| G-REM-2 | Cross-check each SEC issue against its GitHub acceptance criteria. | PENDING `[ ]` | GitHub issues not retrieved via API | Keep `[ ]` |
| G-REM-3 | Update the central Security Implementation Tracker. | COMPLETE `[x]` (partial) | Tracker exists and is populated | Keep `[x]` (documentation exists) |
| G-REM-4 | Reconcile any remaining discrepancies in the evidence. | PENDING `[ ]` | Not reconciled | Keep `[ ]` |
| H.1-1 through H.1-7 | Implementation readiness | PENDING `[ ]` | Phase H not started | Keep `[ ]` |
| H.2-1 through H.2-5 | Application implementation | PENDING `[ ]` | Phase H not started | Keep `[ ]` |
| H.3-1 through H.3-6 | Database implementation | PENDING `[ ]` | Migration files exist but unapplied | Keep `[ ]` |
| H.4-1 through H.4-8 | Regression and security verification | PENDING `[ ]` | Not executed | Keep `[ ]` |
| H.5-1 through H.5-7 | Final documentation and closure | PENDING `[ ]` | Not done | Keep `[ ]` |

---

## C. Items Eligible to Be Marked COMPLETE

Based on evidence reviewed, **no additional pending checklist item can be legitimately marked COMPLETE** beyond what is already `[x]`. Every remaining `[ ]` item lacks one or more of: implementation evidence, test execution, database verification, external input (Kath/Ally), or explicit approval.

Items already marked `[x]` that are supported by evidence:
- All Phase A, A.1, B, C (items 1-12), D source-review items
- All SEC-01 source inspection items (1-14)
- SEC-03 items 1-3 (key exposure confirmation)
- All SEC-04 Proposal 1 and Proposal 2 items
- SEC-05 items 1-3, 14-16 (manual privilege hardening + verification)
- SEC-07 items 1-6 (backup creation, verification, preservation, PITR review, feasibility assessment, postponement documentation)

---

## D. Items That Must Remain Incomplete

**Phase E (8 items)** — Blocked on Kath's frontend push. No code or structure received.

**Phase F (10 items)** — Blocked on Phase E completion.

**SEC-01 pending decisions/validation (items 15-23)** — Plan at `.kilo/plans/1796021556540-sec01-source-diff-review.md` is explicitly "Not yet approved for implementation." Flutter analysis and tests not run.

**SEC-01 implementation (items 24-30)** — Code partially implemented (AuthGate wired, anonymous sign-in removed, `_prepareForExplicitAuth()` in service) but:
- `flutter analyze` not run
- `flutter test` not run against new auth code
- AuthGate wiring changed landing page behavior (item 5 may need rewording)
- Not integrated into production login/logout flows

**SEC-02 (6 items)** — No evidence gathered. Commit `0d25b17` diff not inspected (permission blocked).

**SEC-03 (items 4-10)** — Repository/deployment exposure assessment incomplete; rotation decision deferred pending SEC-01.

**SEC-05 (items 4-13, 17)** — RLS policies remain 100% permissive in the schema migration. Migration files exist but none applied through migration system. Manual REVOKEs done on MAIN only; TEST untouched.

**SEC-06 (10 items)** — Blocked on Ally's hardware architecture confirmation.

**SEC-07 (items 7-10)** — Restore rehearsal postponed; no restore validation performed.

**Remaining security review (4 items)** — Not started.

**Phase H (all items)** — Not started as a phase.

---

## E. Items Requiring Correction

### E-1: SEC-01 item 5 — "Confirm AuthGate is not wired into production navigation" (line 140)

**Status:** Marked `[x]` but may be outdated.

**Evidence:** `lib/app.dart:84-86` shows:
```dart
home: bypassAuthGate
    ? content
    : AuthGate(authenticator: effectiveAuthenticator, child: content),
```
AuthGate IS wired into `SmartHatchApp.build()`, which is the production app widget. `lib/main.dart:47` passes the `AccountAuthService` authenticator. The previous behavior (landing page outside the gate) has changed — the landing page is now inside AuthGate.

**Correction needed:** This item should be marked NEEDS REVIEW. The statement "AuthGate is not wired into production navigation" is no longer accurate — AuthGate is wired into the app root. However, the authenticator defaults to `SignedOutAuthenticator` when none is provided, and the missing-config path bypasses it. The intent may have been "AuthGate is present but uses a signed-out fallback by default" which is partially true but the wiring exists.

### E-2: SEC-05 item 13 — "Obtain explicit approval before MAIN changes" (line 284)

**Status:** Marked `[x]` but the migration was not applied through the approval channel.

**Evidence:** The REVOKEs were manually executed on MAIN via Supabase SQL Editor (tracker line 243), but the migration file `20261130110000_privilege_hardening.sql` was NOT applied through the migration system. The checklist item says "SQL statements manually executed on MAIN only... migration file not applied through the migration system" which is accurate, but the item is listed under "[x] Completed" while describing a manual, non-migration-path change.

**Correction needed:** Consider splitting into "Manual REVOKEs executed on MAIN (evidence verified)" and "Migration file applied through migration system (PENDING)."

### E-3: SEC-04 Proposal 2 singleton index — discrepancy between checklist and migration status

**Checklist line 265:** "Verify the result after separately approved implementation." marked `[x]`.

**Evidence:** Tracker line 85 states "the singleton index was applied to MAIN and post-migration verification confirmed `active_settings_singleton` exists." However, migration `20261130092600_active_settings_singleton.sql` is untracked/unapplied (STATUS: PENDING in file header). The index was applied manually, not via migration.

**Correction needed:** The item is supported by evidence (index exists on MAIN), but the migration file remains unapplied. Consider adding a note that the index was applied manually outside the migration system.

### E-4: Phase C item 13 — "Reconcile remaining B1, B4, B5, and B7 concerns"

**Status:** Marked `[ ]` but B1, B4, B5, B7 were all reviewed in Phase B (marked Complete).

**Evidence:** Phase B lines 51-58 show all 7 items marked `[x]`. These same concern IDs appear in Phase C as pending reconciliation.

**Correction needed:** This item may be redundant or may refer to a different level of reconciliation. Clarify whether Phase C item 13 duplicates Phase B items or refers to cross-phase reconciliation.

### E-5: Duplicate conceptual items

- Phase C item 9 ("Confirm `sensor_readings` INSERT privilege restriction") and Phase A.1 item 2 ("Verify C-4 sensor-reading INSERT restriction") cover the same control.
- Phase C item 6 ("Confirm one-active-session partial unique index") and SEC-04 Proposal 2 cover related but distinct concerns (index exists vs. application-level guard).

---

## F. Security Implementation Status

### F-1. Approved Decisions (design only, not implemented)

| Decision | Source | Status |
|---|---|---|
| 7-point verified-account + trusted-hardware authorization model | `docs/SECURITY-IMPLEMENTATION-TRACKER.md` #56 lines 123-131 | Approved Nov 30, 2026; design only |
| Public users read only selected current-status fields | Tracker #56 line 125 | Approved; not implemented |
| Historical readings/batch history require verified registered account | Tracker #56 line 126 | Approved; not implemented |
| Session start/complete/settings/hatch count require verified registered account | Tracker #56 lines 127-130 | Approved; not implemented |
| Hardware commands/ingestion require trusted hardware identity | Tracker #56 line 131 | Approved; not implemented |
| Anonymous users are not verified registered users | Tracker #56 line 135 | Approved; not implemented |

### F-2. Implemented Code (in working tree, uncommitted)

| Component | File:Lines | Status |
|---|---|---|
| `completeSession()` conditional guard (`status = 'Active'` + `.select('id')` + `SessionNotActiveException`) | `lib/services/supabase_service.dart:266-285` | Implemented; tests 34/34 vs fake API |
| `SessionNotActiveException` class | `lib/services/supabase_service.dart:340-345` | Implemented |
| `updateActiveSettings()` singleton race recovery (23505 catch + reread + update winner) | `lib/services/supabase_service.dart:66-126` | Implemented; tests vs fake API |
| `_hasValidRegisteredSession` / `_hasAnonymousSession` / `_prepareForExplicitAuth()` | `lib/services/account_auth_service.dart:81-113` | Implemented; tests added but not run |
| AuthGate widget | `lib/screens/startup/auth_gate.dart:1-50` | Implemented; tests pass |
| AuthGate wired into SmartHatchApp | `lib/app.dart:84-86` | Implemented; not verified (flutter analyze not run) |
| Automatic anonymous sign-in removed | `lib/main.dart:39-47` | Implemented |
| `SignedOutAuthenticator` fallback | `lib/services/account_auth_service.dart:239-266` | Implemented |
| AuthAccountService signUp/signIn use `_prepareForExplicitAuth()` | `lib/services/account_auth_service.dart:141-204` | Implemented |

### F-3. Applied Database Changes (MAIN only, manual SQL Editor)

| Change | Evidence | Scope |
|---|---|---|
| REVOKE TRUNCATE from anon,authenticated on 4 legacy tables | `supabase/migrations/20261130110000_privilege_hardening.sql` lines 69-74; tracker line 243 | MAIN only; migration file NOT applied |
| REVOKE DELETE from anon,authenticated on sensor_readings | Same migration lines 77-78; tracker line 243 | MAIN only |
| `active_settings_singleton` partial unique index | Tracker line 85 ("applied to MAIN and post-migration verification confirmed") | MAIN only; migration `20261130092600` NOT applied |
| `incubator_sessions_single_active` partial unique index | Migration `20261012090000` header: "APPLIED 2026-10-12" | MAIN; applied 2026-10-12 |

### F-4. NOT Applied (migration files exist, STATUS: PENDING)

| Migration | Purpose | Status |
|---|---|---|
| `20261130110000_privilege_hardening.sql` | REVOKE TRUNCATE + DELETE (already manually done on MAIN) | PENDING — not applied through migration system |
| `20261130100700_incubator_sessions_update_guard.sql` | RLS: restrict UPDATE to Active→Completed only | PENDING — not applied |
| `20261130092600_active_settings_singleton.sql` | CREATE UNIQUE INDEX active_settings_singleton | PENDING — index applied manually but migration unapplied |
| `20261130120000_sec01_user_id_column.sql` | Add user_id column to incubator_sessions | PENDING — not applied |

### F-5. Verified Security Behavior

| Control | Verification | Limitation |
|---|---|---|
| completeSession() requires Active status | 13 tests in `session_ownership_audit_test.dart` (lines 521-571) + 21 in `active_batch_finish_test.dart` | Fake Supabase REST API, not live DB |
| updateActiveSettings() singleton recovery | 4 tests in `session_ownership_audit_test.dart` (lines 382-519) | Fake API; 23505 message matching not constraint-specific |
| AuthGate opens/closes correctly | 6 tests in `test/auth_gate_test.dart` | Fake authenticator, no real Supabase |
| AccountAuthService sign-in/sign-up behavior | 27 tests in `test/account_auth_service_test.dart` | Mock HTTP client; not run (flutter test not executed) |
| MAIN privilege hardening (TRUNCATE/DELETE revoked) | Post-application verification: 8 TRUNCATE checks false, 2 DELETE checks false | Manual SQL Editor; TEST untouched; migration not applied |

---

## G. Recommended Checklist Updates

### G-1: SEC-01 line 140 — Reword or split

**Current:** `- [x] Confirm AuthGate is not wired into production navigation.`

**Recommended:** Split into two items:
- `- [x] AuthGate widget implemented and wired into SmartHatchApp root.` (evidence: `lib/app.dart:84-86`, `lib/auth_gate.dart`)
- `- [ ] Confirm AuthGate uses SignedOutAuthenticator by default (no automatic gating until authenticator is provided).` (evidence: `lib/app.dart:34-35`)

Or if the intent is to preserve the original meaning: change to NEEDS REVIEW since AuthGate IS now wired into the app widget tree.

### G-2: SEC-05 line 284 — Split manual vs migration

**Current:** `- [x] SQL statements manually executed on MAIN only (project suopuhgtwyqkpupzvdng) via the Supabase SQL Editor; migration file not applied through the migration system; TEST untouched; no application source code changed.`

**Recommended:** Keep as `[x]` (evidence supports it) but add a follow-up item:
- `- [ ] Apply `supabase/migrations/20261130110000_privilege_hardening.sql` through the Supabase migration system on MAIN and TEST.`

### G-3: SEC-05 line 286 — Note manual application

**Current:** `- [x] Post-application verification: all eight TRUNCATE checks false; both DELETE checks false; service_role DELETE and TRUNCATE true on all four tables; SELECT/INSERT/UPDATE unchanged.`

**Recommended:** Keep `[x]` but add note that verification was against MAIN only; TEST unverified.

### G-4: Phase C item 13 — Clarify or remove redundancy

**Current:** `- [ ] Reconcile remaining B1, B4, B5, and B7 concerns.`

**Recommended:** Change to NEEDS REVIEW. Phase B already marked B1-B7 complete `[x]`. Clarify whether this refers to cross-phase reconciliation or is a duplicate.

### G-5: New item — Migration application tracking

Add to SEC-05 or Phase C:
- `- [ ] Apply pending security migrations through migration system: 20261130100700 (update guard), 20261130092600 (singleton index), 20261130120000 (user_id column), 20261130110000 (privilege hardening record).`

---

## H. Final Recommendation

**Number of items that can safely be marked COMPLETE based on current evidence: 0 additional items.**

All remaining `[ ]` items lack sufficient evidence. The items already marked `[x]` are generally supported by evidence, with the following exceptions requiring attention:

| Item | Issue | Recommended action |
|---|---|---|
| SEC-01 line 140 | AuthGate IS wired into app root; statement may be outdated | Reword or mark NEEDS REVIEW |
| SEC-05 line 284 | Manual REVOKEs done; migration not applied through system | Keep `[x]` but add migration follow-up item |
| Phase C item 13 | May duplicate Phase B completion | Mark NEEDS REVIEW or clarify |

**Primary blockers to completing remaining items:**
1. **Kath's frontend** (Phase E, all SEC-01 coordination items) — external dependency
2. **Ally's hardware architecture** (SEC-06, Phase F items 9) — external dependency
3. **Test execution** — `flutter analyze` and `flutter test` not run against new auth code
4. **Migration application** — 4 security migrations exist but none applied through Supabase migration system
5. **TEST database** — untouched; not migrated; not validated
6. **Restore rehearsal** — postponed due to insufficient RAM
7. **RLS policy rewrite** — policies remain 100% permissive; no rewrite designed against approved model

**Recommended next steps (in order):**
1. Run `flutter analyze` and `flutter test` on the modified auth files to verify SEC-01 implementation
2. Obtain explicit approval to apply pending security migrations (starting with TEST)
3. Receive Kath's frontend response to unblock Phase E/F and SEC-01 coordination
4. Receive Ally's hardware architecture confirmation to unblock SEC-06
5. Revisit restore rehearsal when resources are available