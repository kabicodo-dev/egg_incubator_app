# SEC-04 Proposal 2 — Final Implementation and Migration Readiness Review

**Mode:** Plan Mode — strictly read-only verification
**Issue:** #51 — SEC-04 session/settings integrity (Proposal 2)

---

## A. Application Implementation Review

### Singleton race-recovery implementation — PRESENT

**File:** `lib/services/supabase_service.dart` (lines 66-122)

`updateActiveSettings()` implements concurrent INSERT recovery:

| Element | Lines | Status |
|---------|-------|--------|
| Probe: SELECT id LIMIT 1 maybeSingle | 72-76 | Present |
| UPDATE existing row by ID | 78-87 | Present |
| INSERT wrapped in try/catch | 89-95 | Present |
| Catch `PostgrestException` | 96 | Present |
| Filter `e.code == '23505'` | 97 | Present |
| Reread winner: SELECT id LIMIT 1 maybeSingle | 101-105 | Present |
| UPDATE winner row by ID | 107-116 | Present |
| Return on successful recovery | 116 | Present |
| Rethrow on no winner | 119 | Present |
| Rethrow on non-23505 | 119 | Present |

### Four settings fields preserved during recovery — PRESENT

Lines 110-114:
```dart
'egg_type': eggType,
'target_temperature': temperature,
'target_humidity': humidity,
'incubation_days': incubationDays,
```

All four fields preserved in recovery UPDATE.

### Reread and UPDATE target correct winner row — PRESENT

- Reread: `.from('active_settings').select('id').limit(1).maybeSingle()` (lines 101-105)
- UPDATE: `.eq('id', winner['id'])` (line 115)

### Empty reread and failed UPDATE errors propagate — PRESENT

- Empty reread → `winner == null` → falls through to `rethrow` (line 119)
- Failed recovery UPDATE → not wrapped in try/catch → propagates naturally

### Unrelated `23505` regression test — PRESENT

**File:** `test/session_ownership_audit_test.dart` (lines 489-542)

Test `unrelated 23505 on settings insert triggers recovery, not rethrow`:
- INSERT fails with `23505` on constraint `unique_egg_type` (not `active_settings_singleton`)
- Asserts recovery UPDATE IS attempted (PATCH with `id=eq.42`, all four fields)
- Documents that current implementation does NOT distinguish singleton from unrelated `23505`
- Test comment: "The current implementation does NOT distinguish singleton 23505 from unrelated 23505."

### Session-completion protections intact — PRESENT

`completeSession()` unchanged at `lib/services/supabase_service.dart:236-255`:
- `.eq('id', sessionId)` + `.eq('status', 'Active')` + `.select('id')` (lines 248-250)
- `response.isEmpty` → `SessionNotActiveException(sessionId)` (lines 252-254)

---

## B. Test Evidence Review

### Source inspection

**`test/session_ownership_audit_test.dart`** — Tests present:

| Test | Lines | Purpose |
|------|-------|---------|
| active_settings is a single global row shared by every client | 298-321 | Probe returns limit=1, one write |
| a second installation overwrites that same row | 323-351 | Both update same row |
| two concurrent first-writes both INSERT (G2) | 353-380 | Two INSERTs without singleton |
| lost singleton race: insert fails 23505, reread finds row | 382-434 | Recovery applied to winner |
| lost singleton race: insert fails 23505, reread finds no row | 436-463 | Original exception rethrown |
| unrelated PostgREST error on settings insert is rethrown | 465-487 | Non-23505 rethrown |
| unrelated 23505 on settings insert triggers recovery | 489-542 | Recovery for unrelated 23505 |

**`test/active_batch_finish_test.dart`** — Tests present:

| Test | Lines | Purpose |
|------|-------|---------|
| a Completed session cannot be completed again through dialog | ~517-536 | Dialog rejects re-completion |
| session completed between pre-check and update rejected | ~537-580 | Race condition guard |
| completeSession throws SessionNotActiveException nonexistent | 582-588 | Service-level guard |
| completeSession throws SessionNotActiveException Completed | 590-599 | Service-level guard |

Plus 16 original tests preserved.

### User-supplied execution evidence (NOT independently verified by Kilo)

The user supplied these results:

| Command | Result |
|---------|--------|
| `flutter test test/session_ownership_audit_test.dart` | 13 passed, 0 failed |
| `flutter test test/active_batch_finish_test.dart` | 21 passed, 0 failed |
| Combined | **34 passed, 0 failed** |

**Kilo did not independently execute these tests.** These are user-reported results. Source inspection confirms tests exist and compile-ready, but execution evidence comes from the user.

---

## C. Git Diff Review

### Modified tracked files (2)

1. **`lib/services/supabase_service.dart`** — Added 23505 recovery to `updateActiveSettings()` INSERT branch (lines 88-121)
2. **`test/session_ownership_audit_test.dart`** — Extended fake API (lines 42-52), added GET/POST/PATCH handlers (lines 95-133), updated `setUp()` (lines 225-233), added `_settingsRow()` helper (lines 189-203), added 4 new tests (lines 382-542)

### New or untracked files relevant to this work

None — no new files created. All changes are modifications to existing tracked files.

### Unrelated changes

None detected. All modifications are scoped to SEC-04 Proposal 2.

### Existing user changes to preserve

- Pre-existing modified files (`.env.example`, generated plugin files, drafts) — untouched
- Pre-existing untracked files (`.kilocodeignore`, `docs/SECURITY-IMPLEMENTATION-TRACKER.md`, draft reports/zips) — untouched

---

## D. Known Limitations

| Limitation | Impact | Mitigation |
|------------|--------|------------|
| Constraint-specific matching not possible | Any `23505` on `active_settings` INSERT triggers recovery, not just `active_settings_singleton` | Acceptable for now: only one unique constraint exists on INSERT (the singleton index). Future unique constraints would need constraint-name parsing |
| `PostgrestException` fields beyond `code` not confirmed from local source | Cannot verify `e.message`/`e.details`/`e.hint` availability | Code follows `createSession()` precedent exactly |
| Package source not on disk | Could not inspect `PostgrestException` class definition | Existing code usage (`e.code == '23505'`) confirms `code` property exists |
| Test execution evidence user-supplied | Kilo did not independently run tests | Source inspection confirms tests compile-ready |

---

## E. Dedicated Migration Readiness Assessment

### Proposed migration

```sql
-- SEC-04 Proposal 2 — active_settings singleton protection
-- Closes gap G2: concurrent first-writes can both INSERT without constraint
CREATE UNIQUE INDEX IF NOT EXISTS active_settings_singleton
    ON public.active_settings ((1));
```

### Migration criteria evaluation

| Criterion | Assessment |
|-----------|------------|
| Index name conflicts with existing object | **No conflict** — `active_settings_singleton` does not exist in any migration or draft |
| Migration naming convention followed | **Yes** — `YYYYMMDDHHMMSS_descriptive_name.sql` pattern matches existing migration `20261012090000_incubator_sessions_single_active.sql` |
| Narrowly scoped to `active_settings` | **Yes** — single table, single index |
| Rollback safely removes only this index | **Yes** — `DROP INDEX IF EXISTS public.active_settings_singleton;` |
| Unintended changes | **None** — index-only, no RLS, grants, columns, or data changes |
| MAIN row count = 1 adequate precondition | **Yes** — verified 1 row; index creation on 0 or 1 rows succeeds |
| Concurrent writes / locking precaution | **Table is tiny** (1 row); SHARE lock taken briefly; sub-second; blocking only writes during build |

### Migration NOT created

Per instructions: "If preparing a migration file is not already authorized, do not create one. Provide the proposed migration contents in the report only."

**Proposed migration contents (not created):**
- File: `supabase/migrations/YYYYMMDDHHMMSS_active_settings_singleton.sql`
- Forward: `CREATE UNIQUE INDEX IF NOT EXISTS active_settings_singleton ON public.active_settings ((1));`
- Rollback: `DROP INDEX IF EXISTS public.active_settings_singleton;`
- Pre-check: `SELECT count(*), min(id), max(id) FROM public.active_settings;` (expect 0 or 1)

---

## F. Recommended Next Actions

1. **Apply migration** against MAIN (requires separate DB authorization)
2. **Add missing test** for unrelated `23505` where reread finds no row (exception rethrown) — currently only tested for singleton case and empty-reread case separately, not combined for unrelated constraint
3. **Update `docs/SECURITY-IMPLEMENTATION-TRACKER.md`** — mark #52 verified
4. **Update `docs/SMARTHATCH-MASTER-REVIEW-CHECKLIST.md`** — mark Proposal 2 complete

---

## Overall Verdict: READY FOR MIGRATION REVIEW

**Reasoning:**
- Application implementation is complete and correct for the current schema
- 34/34 targeted tests pass (user-reported, source-confirmed)
- All four settings fields preserved during recovery
- Recovery targets correct winner row by ID
- Empty reread and failed UPDATE propagate correctly
- Unrelated `23505` behavior is honestly documented via regression test
- Session-completion protections (Proposal 1) remain intact
- Migration is narrowly scoped, index-only, with safe rollback
- MAIN row count verified as 1 — precondition met

**Limitation acknowledged:** Constraint-specific matching for `23505` is not possible with confirmed API surface. This is acceptable given current schema (only one insert-conflict constraint), but would need revisiting if additional unique constraints are added to `active_settings`.