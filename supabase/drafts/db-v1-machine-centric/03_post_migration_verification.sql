-- ============================================================================
-- SmartHatch DB v1 — POST-MIGRATION VERIFICATION   *** DRAFT / READ-ONLY ***
-- ============================================================================
-- PURPOSE: run IMMEDIATELY after 01_migration.sql commits. Asserts the approved
--          end state; any failed assertion raises and names the violation.
--          Also re-emits the baseline measures for manual comparison with the
--          saved 00_pre_migration_verification.sql output.
--
-- READ-ONLY: BEGIN TRANSACTION READ ONLY … ROLLBACK — cannot change anything.
-- TARGET — two distinct invocations; all POST-* assertions apply UNCHANGED:
--   (A) PROPOSED SCRATCH PATH — PENDING SEPARATE AUTHORIZATION (local, per 09
--       Option A1):
--           supabase db query -f <this file>     (DEFAULT target = LOCAL; no project
--           ref, no --remote/--db-url; see README §Safety guards)
--   (B) FUTURE PRODUCTION (NOT approved, separate authorization):
--           supabase db query --linked --project-ref suopuhgtwyqkpupzvdng -f <this file>
-- ============================================================================

BEGIN TRANSACTION READ ONLY;
SET LOCAL statement_timeout = '60s';

DO $post$
DECLARE
    v integer;
    fn text;
    -- functions that MUST carry a pinned search_path (security audit §07)
    pinned constant text[] := ARRAY[
      'incubation_is_incubator_member','incubation_is_incubator_owner',
      'incubation_is_owner','incubation_is_member','incubation_can_read',
      'incubation_is_active_monitor','incubation_current_verified_email',
      'incubation_session_is_claimed',
      'incubation_membership_summary','incubation_emit_notification',
      'incubation_write_audit','incubation_sessions_assign_owner',
      'incubation_sessions_register_owner','incubator_sessions_lock_owner',
      'incubation_memberships_normalize_email','incubation_memberships_enforce_limit',
      'incubation_memberships_require_owner','incubation_results_apply_approval',
      'shared_invite_monitor','shared_revoke_monitor','shared_accept_invitation',
      'shared_list_access','shared_submit_result','shared_review_result',
      'shared_list_notifications','shared_mark_notification','rls_auto_enable'];
      -- 27 names = every public function the migration creates (item 10).
BEGIN
    -- ── 1. Global one-active preserved; per-owner never created ────────────
    IF NOT EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='public'
                     AND indexname='incubator_sessions_single_active') THEN
        RAISE EXCEPTION 'POST-1 FAIL: global one-active index missing.';
    END IF;
    IF EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='public'
                 AND indexname='incubator_sessions_single_active_per_owner') THEN
        RAISE EXCEPTION 'POST-1b FAIL: forbidden per-owner index exists.';
    END IF;

    -- ── 2. Policy matrix matches the approved design ───────────────────────
    SELECT count(*) INTO v FROM pg_policies
     WHERE schemaname='public' AND tablename='incubator_sessions';
    IF v <> 3 THEN RAISE EXCEPTION 'POST-2 FAIL: sessions should have exactly 3 policies (no DELETE), found %', v; END IF;
    IF EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public'
                 AND tablename='incubator_sessions' AND cmd='DELETE') THEN
        RAISE EXCEPTION 'POST-2b FAIL: client DELETE policy on sessions exists.';
    END IF;
    SELECT count(*) INTO v FROM pg_policies
     WHERE schemaname='public'
       AND policyname IN ('Allow all for authenticated users','Anyone can insert sessions',
         'Anyone can read sessions','Anyone can update sessions',
         'Anyone can insert active settings','Anyone can read active settings',
         'Anyone can update active settings','Authenticated users can insert settings',
         'Authenticated users can read settings','Authenticated users can update settings',
         'Anyone can insert sensor readings','Anyone can read sensor readings',
         'Anyone can read presets');
    IF v <> 0 THEN RAISE EXCEPTION 'POST-2c FAIL: % legacy permissive policies survived', v; END IF;
    SELECT count(*) INTO v FROM pg_policies WHERE schemaname='public';
    IF v <> 14 THEN RAISE EXCEPTION 'POST-2d FAIL: expected 14 policies total, found %', v; END IF;
    SELECT count(*) INTO v FROM pg_policies
     WHERE schemaname='public' AND (roles @> '{public}' OR roles @> '{anon}');
    IF v <> 0 THEN RAISE EXCEPTION 'POST-2e FAIL: anon/public policy present (%)', v; END IF;

    -- ── 3. Session id=4 preserved, associated, owner NULL, provenance absent
    IF (SELECT count(*) FROM public.incubator_sessions
         WHERE id=4 AND incubator_id=1 AND owner_user_id IS NULL
           AND status='Completed' AND egg_type='Chicken'
           AND start_date = '2026-10-31T17:57:13.164'
           AND egg_quantity=6 AND eggs_hatched=5) <> 1 THEN
        RAISE EXCEPTION 'POST-3 FAIL: session id=4 values changed, association missing, or owner was set.';
    END IF;
    IF EXISTS (SELECT 1 FROM public.incubation_ownership WHERE session_id = 4) THEN
        RAISE EXCEPTION 'POST-3b FAIL: a provenance record was invented for session id=4 (forbidden).';
    END IF;

    -- ── 4. Constraints present ─────────────────────────────────────────────
    IF to_regclass('public.active_settings_singleton') IS NULL THEN
        RAISE EXCEPTION 'POST-4 FAIL: settings singleton index missing.';
    END IF;
    SELECT count(*) INTO v FROM pg_constraint WHERE conname IN
        ('incubator_sessions_hatch_bounds','incubator_sessions_status_valid',
         'incubator_sessions_end_after_start','incubation_memberships_incubator_user_uidx');
    IF v <> 4 THEN RAISE EXCEPTION 'POST-4b FAIL: expected 4 new constraints, found %', v; END IF;
    -- (CHECK constraints are validated on creation; FK validation is checked
    --  implicitly because all rows satisfy it or Step 13 would have aborted.)

    -- ── 5. Provisioning: two DISTINCT active owners, guard armed ───────────
    SELECT count(*) INTO v FROM public.incubation_memberships
     WHERE incubator_id=1 AND role='owner' AND status='active';
    IF v < 2 THEN RAISE EXCEPTION 'POST-5 FAIL: fewer than 2 active owners (%)', v; END IF;
    SELECT count(DISTINCT user_id) INTO v FROM public.incubation_memberships
     WHERE incubator_id=1 AND role='owner' AND status='active';
    IF v < 2 THEN RAISE EXCEPTION 'POST-5b FAIL: owners are not DISTINCT accounts'; END IF;
    IF EXISTS (SELECT 1 FROM public.incubation_memberships m
                WHERE m.role='owner' AND m.status='active'
                  AND NOT EXISTS (SELECT 1 FROM auth.users u
                                   WHERE u.id = m.user_id
                                     AND u.email_confirmed_at IS NOT NULL
                                     AND u.is_anonymous = false)) THEN
        RAISE EXCEPTION 'POST-5c FAIL: an owner membership belongs to a missing/unverified/anonymous account.';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='incubation_memberships_require_owner_trg') THEN
        RAISE EXCEPTION 'POST-5d FAIL: last-owner protection trigger missing.';
    END IF;

    -- ── 6. Grants tightened (defense in depth) ─────────────────────────────
    IF has_table_privilege('authenticated','public.incubation_memberships','INSERT')
       OR has_table_privilege('authenticated','public.incubation_memberships','UPDATE')
       OR has_table_privilege('authenticated','public.incubation_results','INSERT')
       OR has_table_privilege('authenticated','public.incubation_ownership','SELECT')
       OR has_table_privilege('anon','public.incubators','SELECT')
       OR has_table_privilege('authenticated','public.sensor_readings','INSERT')
       OR has_table_privilege('authenticated','public.sensor_readings','UPDATE')
       OR has_table_privilege('authenticated','public.sensor_readings','DELETE') THEN
        RAISE EXCEPTION 'POST-6 FAIL: a protected-table grant was not narrowed as approved.';
    END IF;

    -- ── 6b. Legacy-table ceilings: TRUNCATE/DELETE never for clients ───────
    --         (RLS does NOT filter TRUNCATE — security review item 1)
    IF has_table_privilege('anon','public.incubator_sessions','TRUNCATE')
       OR has_table_privilege('authenticated','public.incubator_sessions','TRUNCATE')
       OR has_table_privilege('authenticated','public.active_settings','TRUNCATE')
       OR has_table_privilege('authenticated','public.incubator_presets','TRUNCATE')
       OR has_table_privilege('authenticated','public.sensor_readings','TRUNCATE')
       OR has_table_privilege('authenticated','public.incubator_sessions','MAINTAIN')
       OR has_table_privilege('authenticated','public.active_settings','MAINTAIN')
       OR has_table_privilege('authenticated','public.incubator_presets','MAINTAIN')
       OR has_table_privilege('authenticated','public.sensor_readings','MAINTAIN')
       OR has_table_privilege('authenticated','public.incubator_sessions','DELETE')
       OR has_table_privilege('authenticated','public.active_settings','DELETE')
       OR has_table_privilege('authenticated','public.incubator_presets','INSERT')
       OR has_table_privilege('authenticated','public.incubator_presets','UPDATE')
       OR has_table_privilege('anon','public.incubator_sessions','SELECT')
       OR has_table_privilege('anon','public.active_settings','SELECT')
       OR has_table_privilege('anon','public.incubator_presets','SELECT')
       OR has_table_privilege('anon','public.sensor_readings','SELECT')
       OR has_sequence_privilege('anon','public.incubator_sessions_id_seq','USAGE')
       OR has_sequence_privilege('anon','public.active_settings_id_seq','USAGE')
       OR has_sequence_privilege('anon','public.incubator_presets_id_seq','USAGE')
       OR has_sequence_privilege('anon','public.sensor_readings_id_seq','USAGE') THEN
        RAISE EXCEPTION 'POST-6b FAIL: legacy-table client ceiling incomplete (TRUNCATE/MAINTAIN/DELETE/write/anon grants).';
    END IF;

    -- ── 6c. Approved-result concurrency backstop (review item 2) ────────────
    IF to_regclass('public.incubation_results_final_uidx') IS NULL THEN
        RAISE EXCEPTION 'POST-6c FAIL: approved-result unique backstop index missing.';
    END IF;

    -- ── 6d. RLS event function must RAISE, never swallow (review item 5) ────
    IF NOT EXISTS (SELECT 1 FROM pg_proc p
                    JOIN pg_namespace n ON n.oid = p.pronamespace
                   WHERE n.nspname = 'public' AND p.proname = 'rls_auto_enable'
                     AND p.prosrc LIKE '%RAISE EXCEPTION%FAILED to enable RLS%') THEN
        RAISE EXCEPTION 'POST-6d FAIL: rls_auto_enable still swallows failures.';
    END IF;

    -- ── 7. Function EXECUTE rights follow the audit matrix ─────────────────
    IF has_function_privilege('anon','public.shared_submit_result(bigint,integer)','EXECUTE')
       OR has_function_privilege('anon','public.shared_invite_monitor(smallint,text)','EXECUTE')
       OR has_function_privilege('authenticated','public.incubation_write_audit(bigint,text,uuid,jsonb)','EXECUTE')
       OR has_function_privilege('authenticated','public.incubation_emit_notification(uuid,bigint,text,jsonb,text)','EXECUTE')
       OR has_function_privilege('authenticated','public.rls_auto_enable()','EXECUTE') THEN
        RAISE EXCEPTION 'POST-7 FAIL: an internal/anon EXECUTE right exists that the audit forbids.';
    END IF;
    IF NOT has_function_privilege('authenticated','public.shared_accept_invitation(uuid)','EXECUTE')
       OR NOT has_function_privilege('authenticated','public.incubation_is_incubator_member(smallint)','EXECUTE') THEN
        RAISE EXCEPTION 'POST-7b FAIL: client-callable functions lost their EXECUTE grant.';
    END IF;

    -- ── 8. Every audited function pins its search_path ─────────────────────
    FOREACH fn IN ARRAY pinned LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_proc p
                        JOIN pg_namespace n ON n.oid = p.pronamespace
                       WHERE n.nspname='public' AND p.proname = fn
                         AND p.proconfig IS NOT NULL
                         AND array_to_string(p.proconfig, ',') LIKE '%search_path%') THEN
            RAISE EXCEPTION 'POST-8 FAIL: function % has no pinned search_path', fn;
        END IF;
    END LOOP;

    -- ── 9. Trigger set complete ────────────────────────────────────────────
    SELECT count(*) INTO v FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname='public' AND NOT t.tgisinternal
       AND t.tgname IN ('incubation_memberships_normalize_email_trg',
                        'incubation_memberships_enforce_limit_trg',
                        'incubation_memberships_require_owner_trg',
                        'incubation_sessions_assign_owner_trg',
                        'incubation_sessions_register_owner_trg',
                        'incubator_sessions_lock_owner_trg',
                        'incubation_results_apply_approval_trg');
    IF v <> 7 THEN RAISE EXCEPTION 'POST-9 FAIL: expected 7 triggers, found %', v; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_event_trigger WHERE evtname='ensure_rls') THEN
        RAISE EXCEPTION 'POST-9b FAIL: ensure_rls event trigger missing.';
    END IF;
END
$post$;

-- Same measures as the pre-baseline (manual side-by-side comparison).
SELECT json_build_object(
  'observed_at', now(),
  'read_only', current_setting('transaction_read_only'),

  'row_counts', (SELECT json_agg(x) FROM (
      SELECT 'incubator_sessions' AS tbl, count(*) AS n, min(id) AS min_id, max(id) AS max_id
      FROM public.incubator_sessions
      UNION ALL SELECT 'active_settings', count(*), min(id), max(id) FROM public.active_settings
      UNION ALL SELECT 'incubator_presets', count(*), min(id), max(id) FROM public.incubator_presets
      UNION ALL SELECT 'sensor_readings',  count(*), min(id), max(id) FROM public.sensor_readings
      UNION ALL SELECT 'incubation_memberships', count(*), min(id::text), max(id::text) FROM public.incubation_memberships
      UNION ALL SELECT 'incubation_ownership', count(*), min(id::text), max(id::text) FROM public.incubation_ownership) x),

  'content_fingerprint', (SELECT json_agg(x) FROM (
      SELECT 'incubator_sessions' AS tbl,
             coalesce(md5(string_agg(row(id, egg_type, start_date, status, egg_quantity,
                                         end_date, eggs_hatched, temperature)::text,
                                      E'\n' ORDER BY id)), 'EMPTY') AS md5
      FROM public.incubator_sessions
      UNION ALL
      SELECT 'active_settings',
             coalesce(md5(string_agg(row(id, egg_type, target_temperature, target_humidity,
                                         incubation_days)::text, E'\n' ORDER BY id)), 'EMPTY')
      FROM public.active_settings
      UNION ALL
      SELECT 'incubator_presets',
             coalesce(md5(string_agg(row(id, egg_type, target_temperature, target_humidity,
                                         incubation_days)::text, E'\n' ORDER BY id)), 'EMPTY')
      FROM public.incubator_presets) x),

  'session4', (SELECT json_agg(x) FROM (
      SELECT id, egg_type, status, start_date, end_date, egg_quantity, eggs_hatched,
             temperature, incubator_id, owner_user_id
      FROM public.incubator_sessions WHERE id = 4) x),

  'owner_memberships', (SELECT json_agg(x) FROM (
      SELECT user_id, role, status, accepted_at FROM public.incubation_memberships
      WHERE role = 'owner' ORDER BY user_id) x),

  'final_policies', (SELECT json_agg(x) FROM (
      SELECT tablename, policyname, roles::text AS roles, cmd, qual, with_check
      FROM pg_policies WHERE schemaname = 'public'
      ORDER BY tablename, policyname) x),

  'final_indexes', (SELECT json_agg(x) FROM (
      SELECT indexname, indexdef FROM pg_indexes
      WHERE schemaname = 'public' ORDER BY indexname) x),

  'sensor_grants_after', (SELECT json_agg(x) FROM (
      SELECT grantee, privilege_type FROM information_schema.table_privileges
      WHERE table_schema='public' AND table_name='sensor_readings'
      ORDER BY grantee, privilege_type) x),

  -- Compare with 00's legacy_acl_before (same aclexplode shape: privilege sets
  -- incl. MAINTAIN, grantor, grantability, tables + sequences). Post-migration
  -- this shows the REDUCED set; Mode B (02 B3) proves the exact original set
  -- comes back.
  'legacy_acl_after', (SELECT json_agg(x) FROM (
      SELECT c.relname AS object,
             CASE c.relkind WHEN 'r' THEN 'table' ELSE 'sequence' END AS kind,
             gr.rolname AS grantor, r.rolname AS grantee,
             a.privilege_type, a.is_grantable
      FROM pg_class c
      CROSS JOIN LATERAL aclexplode(
               coalesce(c.relacl, acldefault(CASE c.relkind WHEN 'r' THEN 'r' ELSE 'S' END, c.relowner)))
             AS a(grantor, grantee, privilege_type, is_grantable)
      JOIN pg_roles r  ON r.oid  = a.grantee
      JOIN pg_roles gr ON gr.oid = a.grantor
      WHERE c.relnamespace = 'public'::regnamespace
        AND c.relkind IN ('r','S')
      ORDER BY 1, 5, 4, 6) x)
) AS payload;

ROLLBACK;
