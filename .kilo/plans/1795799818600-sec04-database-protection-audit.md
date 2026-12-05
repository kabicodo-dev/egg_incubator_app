# SEC-04 Database-Level Session Protection Audit — Plan File

**Mode:** Plan Mode — read-only audit
**Issue:** #51 — SEC-04 close unguarded UPDATE paths
**Repository:** `C:\EggIncubator\egg_incubator_app`
**Plan file:** `.kilo/plans/1795799818600-sec04-database-protection-audit.md`

---

## Verified Facts (from repository evidence)

### GitHub issue #51 (SEC-04) — source: `docs/SECURITY-TASKS.md:97-109`

**Issue title:** Close the unguarded UPDATE paths (MEDIUM · Backend)

**Acceptance criteria:**
1. Status guard added (SQL or service-level).
2. Singleton constraint decision recorded.
3. Characterization tests updated deliberately.

**Evidence cited:**
- `incubator_sessions` and `active_settings` allow `UPDATE` to `anon` (migration lines 202, 198).
- `completeSession()` filters by `id` only — no `status = 'Active'` guard (`lib/services/supabase_service.dart:237-244`). Gap **G5**.
- `active_settings` has no unique constraint → gap **G2**.

---

### Table structure — `public.incubator_sessions` (migration lines 93-107, 156-157)

```sql
CREATE TABLE IF NOT EXISTS "public"."incubator_sessions" (
    "id" bigint NOT NULL,
    "egg_type" "text",
    "start_date" timestamp without time zone DEFAULT "now"(),
    "status" "text" DEFAULT 'Active'::"text",
    "egg_quantity" integer DEFAULT 0 NOT NULL,
    "end_date" timestamp with time zone,
    "eggs_hatched" integer DEFAULT 0,
    "temperature" numeric
);
```
- Primary key on `id` only (line 156-157)
- Partial unique index `incubator_sessions_single_active` on `(status) WHERE status = 'Active'` — already live on MAIN but NOT captured in migration until `20261012090000_incubator_sessions_single_active.sql` (prepared, awaiting D4 approval per BE-01 audit §4)

---

### RLS policies on `incubator_sessions` (migration lines 166-202)

| Policy | Command | USING | WITH CHECK | Role |
|--------|---------|-------|------------|------|
| "Allow all for authenticated users" | FOR ALL | true | true | authenticated |
| "Anyone can insert sessions" | FOR INSERT | — | true | (all) |
| "Anyone can read sessions" | FOR SELECT | true | — | (all) |
| "Anyone can update sessions" | FOR UPDATE | true | true | (all) |

**No DELETE policy exists** → DELETE denied by default for all roles at RLS level.
**RLS ENABLED** on `incubator_sessions` (line 224).

### Grants (migration lines 428-430)
```
GRANT ALL ON TABLE "public"."incubator_sessions" TO "anon";
GRANT ALL ON TABLE "public"."incubator_sessions" TO "authenticated";
GRANT ALL ON TABLE "public"."incubator_sessions" TO "service_role";
```

---

### Application write paths — `incubator_sessions` (lib/services/supabase_service.dart)

| Line | Operation | Method |
|------|-----------|--------|
| 173 | INSERT | `createSession()` |
| 232 | UPDATE | `completeSession()` — only UPDATE path |
| 219, 268, 287, 295, 304 | SELECT | `getSessions`, `getActiveSession`, `getSessionById`, `getTotalSessions`, `getCompletedSessions`, `getTopSpecies` |

**No DELETE path exists anywhere in the application.**
**No other file writes to `incubator_sessions`.** The incubator controller (`incubator_controller.dart:512-536`) `toSyncPayload()` is dead code — never called, writes nothing to Supabase. Arduino/USB writes go to hardware, not Supabase.

---

### Database-level protection assessment

| Question | Answer | Evidence |
|----------|--------|----------|
| Can a Completed session be changed back to Active? | **Yes** — UPDATE policy `Anyone can update sessions` USING(true) WITH CHECK(true) applies to all rows regardless of status | Migration line 202 |
| Can a Completed session's end_date/eggs_hatched be modified? | **Yes** — same UPDATE policy | Migration line 202 |
| Can completed sessions be deleted? | **No** — no DELETE policy → default RSL deny | No DELETE policy in migration |
| Can UPDATE bypass Flutter logic? | **Yes** — any client with anon key can UPDATE directly via Supabase REST | GRANT ALL + RLS UPDATE policy true |
| Does service_role bypass RLS? | **Yes** — but still subject to table GRANT ALL | Supabase architecture |
| Is there a trigger preventing Completed modification? | **No** — no triggers in migration | Migration file scan |
| Is there a database function wrapper? | **No** | Migration file scan |
| Is there column-level privilege? | **No** — GRANT ALL is table-level | Migration lines 428-430 |

---

## Plan

### Required changes (database-level protection for completed sessions)

1. **RLS policy change on `incubator_sessions`:** Replace or supplement `Anyone can update sessions` so that UPDATE is only permitted when `status = 'Active'` (pre-check) AND the new status is `'Completed'` (WITH CHECK). This prevents:
   - Reactivating a Completed session
   - Modifying a Completed session's values
   - Any UPDATE on a non-Active row

   Proposed policy:
   ```sql
   CREATE POLICY "Only update active sessions" ON "public"."incubator_sessions"
     FOR UPDATE TO "authenticated", "anon"
     USING (status = 'Active')
     WITH CHECK (status = 'Completed');
   ```

2. **Keep existing INSERT and SELECT policies unchanged** — they are needed for session creation and reading.

3. **Keep no DELETE policy** — DELETE remains denied by default (desired behavior per SEC-06).

### Optional changes

1. **Column-level privileges** — Not recommended; RLS is sufficient and simpler.
2. **Database trigger** — Not recommended; RLS policy is the idiomatic Supabase approach and easier to audit.
3. **Database function/RPC wrapper** — Not recommended; adds complexity without additional protection beyond RLS.

### Deferred changes

1. **SEC-01 full RLS matrix review** — SEC-04's RLS tightening should be coordinated with SEC-01's broader policy review to avoid conflicts.
2. **SEC-07 reproducible schema** — The single-active index migration (`20261012090000_incubator_sessions_single_active.sql`) is prepared but not applied; this is separate from SEC-04's UPDATE guard.

---

### Exact files affected by future implementation

| File | Change |
|------|--------|
| `supabase/migrations/20260929070513_remote_schema.sql` | Add/update RLS policy on `incubator_sessions` UPDATE (or create a new migration file) |
| New migration file (optional) | `YYYYMMDDHHMMSS_incubator_sessions_update_guard.sql` — cleaner than editing historical migration |

### Read-only SQL queries to verify MAIN and TEST

```sql
-- 1. Check existing RLS policies on incubator_sessions
SELECT polname, polcmd, polqual, polwithcheck, rolname
FROM pg_policy
JOIN pg_roles ON pg_policy.polrole = pg_roles.oid
WHERE polrelid = 'public.incubator_sessions'::regclass;

-- 2. Verify no DELETE policy exists
SELECT polname FROM pg_policy
WHERE polrelid = 'public.incubator_sessions'::regclass
AND polcmd = 'D';

-- 3. Verify grants on incubator_sessions
SELECT grantee, privilege_type
FROM information_schema.role_table_grants
WHERE table_name = 'incubator_sessions';

-- 4. Verify existing data state
SELECT count(*) AS total_rows,
       count(*) FILTER (WHERE status = 'Active') AS active_rows,
       count(*) FILTER (WHERE status = 'Completed') AS completed_rows
FROM public.incubator_sessions;
```

---

### Risks and compatibility concerns

| Risk | Mitigation |
|------|------------|
| RLS policy change breaks existing app flows | The app's `completeSession()` already requires `status = 'Active'` (Proposal 1 implemented), so the pre-check `USING (status = 'Active')` matches app behavior. The WITH CHECK `status = 'Completed'` matches what the app sets. |
| `service_role` bypasses RLS | `service_role` is only used by server-side admin operations, not the Flutter app. Acceptable. |
| `anon` key exposure | Already flagged in SEC-03; RLS tightening is the correct first step per SECURITY-TASKS.md line 42. |
| Conflicts with SEC-01 RLS matrix | SEC-04's narrow UPDATE guard should be coordinated with SEC-01's broader review before deployment. |

### Test requirements

1. Characterization test: UPDATE on Completed session is rejected by database (RLS returns error).
2. Characterization test: UPDATE on Active session to Completed succeeds.
3. Characterization test: UPDATE on Active session to non-Completed status is rejected (WITH CHECK).
4. Existing `completeSession()` tests remain passing (they already test service-level guard).

---

### Items requiring live database verification (NOT performed in this audit)

- Actual RLS policy enforcement on MAIN/TEST (can only be verified by running queries against live databases)
- Whether `service_role` is used anywhere in the application
- Exact row count and status distribution in `incubator_sessions` on MAIN/TEST

---

### Decision gate

This plan is ready for implementation once the team confirms:
1. RLS-based UPDATE guard is the preferred approach (vs. trigger or RPC).
2. SEC-01 coordination won't conflict with this narrow change.
3. Migration file naming and placement convention is acceptable.