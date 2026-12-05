-- ============================================================================
-- SmartHatch DB v1 — ROLLBACK   *** DRAFT / NOT AUTHORIZED FOR EXECUTION ***
-- ============================================================================
-- READ THE THREE MODES BEFORE RUNNING ANYTHING.
--
-- MODE A — AUTOMATIC (pre-COMMIT): if 01_migration.sql fails at ANY point
--   before its COMMIT, PostgreSQL aborts the transaction and EVERY statement
--   rolls back automatically. No action, no script, zero residue. This covers
--   guard failures, placeholder failures, constraint violations, syntax errors.
--
-- MODE B — TARGETED POST-COMMIT ROLLBACK (the script below): used when the
--   migration COMMITTED but verification/behavior is wrong. It is deliberately
--   DATA-PRESERVING:
--     * restores all 13 legacy permissive policies VERBATIM (captured from the
--       2026-11-25 production catalog, so the old app behaves exactly as before)
--     * removes every policy, trigger, function and event trigger this
--       migration created, and the settings singleton index
--     * restores the EXACT original legacy privilege set using explicit
--       eight-privilege table GRANTs and three-privilege sequence GRANTs (NO
--       GRANT ALL), and PROVES completeness in B3 with entry-count, type and
--       grantability assertions against the 2026-11-25 baseline (128 table +
--       48 sequence entries). Claim discipline: restoration is ASSERTED by
--       these checks, PROVEN only when B3 passes in an actual run. Residual
--       limitation: sequence grant-option bits were not in the original
--       snapshot, so sequence entries are verified by privilege set only.
--     * NEVER drops a TABLE, NEVER drops a COLUMN, NEVER deletes a row:
--       memberships / audit / notifications / results / ownership records and
--       the incubator_id / owner_user_id values written AFTER cutover survive.
--       Those kept objects become INERT: RLS stays enabled with zero policies
--       (= deny-all for clients) and no callable functions remain.
--   CONSEQUENCE (the honest limitation): after Mode B the schema is NOT
--   byte-identical to the pre-migration schema — it contains extra inert
--   tables/columns/constraints. Full schema fidelity + full data fidelity can
--   ONLY be achieved by Mode C (restore from backup), which DESTROYS every row
--   written after cutover. Choose with the decision table in README §Rollback.
--
-- MODE C — FULL RESTORE FROM BACKUP: replay the pre-migration pg_dump
--   (procedure in 08_backup_and_recovery.md). Fast and total, but discards ALL
--   post-migration activity (new sessions, memberships, notifications…).
--   Requires explicit separate authorization; never run automatically.
--
-- FAILURE SEMANTICS: this script also runs in ONE transaction. If Mode B itself
--   fails midway it rolls back and the database REMAINS in the migrated state
--   (safe: fix the script and retry — a failed rollback changes nothing).
--
-- NEVER in any mode: TRUNCATE, DROP TABLE, DROP COLUMN, DROP the global
--   incubator_sessions_single_active index, or delete provisioning rows
--   without a separate, explicit data-destruction approval.
-- ============================================================================

-- INVOCATION — two distinct targets; guard conditions identical for both:
--   (A) PROPOSED SCRATCH PATH — PENDING SEPARATE AUTHORIZATION:
--       supabase db query -f <this file>   (DEFAULT target = LOCAL; no flags —
--       --local deprecated v3/removed v4; see README §Safety)
--       (no project ref; scratch must be baseline-restored per 08 §4 — the
--        guards below PASS there because the scratch IS the baseline)
--   (B) FUTURE PRODUCTION (NOT approved):  supabase db query --linked
--       --project-ref suopuhgtwyqkpupzvdng -f <this file>
-- ═══════════════════════════════════════════════════════════════════════════
BEGIN;

-- ── Guard: correct target (production OR baseline-faithful scratch), migration
--          actually applied, global index intact — identical conditions ─────
DO $g$
BEGIN
  IF to_regnamespace('supabase_migrations') IS NULL THEN
    RAISE EXCEPTION 'ROLLBACK GUARD A: not the production project. ABORTING.';
  END IF;
  IF to_regclass('public.incubators') IS NULL THEN
    RAISE EXCEPTION 'ROLLBACK GUARD B: migration objects absent — nothing to roll back. ABORTING.';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='public'
                   AND indexname='incubator_sessions_single_active') THEN
    RAISE EXCEPTION 'ROLLBACK GUARD C: global one-active index missing — unexpected state, investigate manually.';
  END IF;
END
$g$;

-- ═══════════════════════════════════════════════════════════════════════════
-- B1 — Remove everything this migration created that holds NO row data
-- ═══════════════════════════════════════════════════════════════════════════

-- B1a. Drop the 14 migration-created policies (legacy ones restored in B2)
DROP POLICY IF EXISTS incubators_select_members              ON public.incubators;
DROP POLICY IF EXISTS incubator_sessions_select_member       ON public.incubator_sessions;
DROP POLICY IF EXISTS incubator_sessions_insert_owner        ON public.incubator_sessions;
DROP POLICY IF EXISTS incubator_sessions_update_owner        ON public.incubator_sessions;
DROP POLICY IF EXISTS incubation_memberships_select_owner    ON public.incubation_memberships;
DROP POLICY IF EXISTS incubation_memberships_select_self     ON public.incubation_memberships;
DROP POLICY IF EXISTS incubation_access_audit_select_owner   ON public.incubation_access_audit;
DROP POLICY IF EXISTS incubation_notifications_select_recipient ON public.incubation_notifications;
DROP POLICY IF EXISTS incubation_results_select_member       ON public.incubation_results;
DROP POLICY IF EXISTS active_settings_select_members         ON public.active_settings;
DROP POLICY IF EXISTS active_settings_insert_owner           ON public.active_settings;
DROP POLICY IF EXISTS active_settings_update_owner           ON public.active_settings;
DROP POLICY IF EXISTS sensor_readings_select_members         ON public.sensor_readings;
DROP POLICY IF EXISTS incubator_presets_select_members       ON public.incubator_presets;

-- B1b. Triggers first (functions cannot drop while triggers depend on them)
DROP TRIGGER IF EXISTS incubation_results_apply_approval_trg   ON public.incubation_results;
DROP TRIGGER IF EXISTS incubator_sessions_lock_owner_trg       ON public.incubator_sessions;
DROP TRIGGER IF EXISTS incubation_sessions_register_owner_trg  ON public.incubator_sessions;
DROP TRIGGER IF EXISTS incubation_sessions_assign_owner_trg    ON public.incubator_sessions;
DROP TRIGGER IF EXISTS incubation_memberships_require_owner_trg ON public.incubation_memberships;
DROP TRIGGER IF EXISTS incubation_memberships_enforce_limit_trg ON public.incubation_memberships;
DROP TRIGGER IF EXISTS incubation_memberships_normalize_email_trg ON public.incubation_memberships;

-- B1c. Event trigger before its function
DROP EVENT TRIGGER IF EXISTS ensure_rls;

-- B1d. Functions (reverse dependency order; plpgsql bodies carry no
--      cross-function dependencies, SQL-language ones are dropped first)
DROP FUNCTION IF EXISTS public.shared_invite_monitor(smallint,text);
DROP FUNCTION IF EXISTS public.shared_revoke_monitor(uuid);
DROP FUNCTION IF EXISTS public.shared_accept_invitation(uuid);
DROP FUNCTION IF EXISTS public.shared_list_access(smallint);
DROP FUNCTION IF EXISTS public.shared_submit_result(bigint,integer);
DROP FUNCTION IF EXISTS public.shared_review_result(uuid,boolean,text);
DROP FUNCTION IF EXISTS public.shared_list_notifications(integer);
DROP FUNCTION IF EXISTS public.shared_mark_notification(uuid,text);
DROP FUNCTION IF EXISTS public.incubation_can_read(bigint);          -- SQL fn
DROP FUNCTION IF EXISTS public.incubation_is_member(bigint);         -- SQL fn
DROP FUNCTION IF EXISTS public.incubation_is_owner(bigint);          -- SQL fn
DROP FUNCTION IF EXISTS public.incubation_is_active_monitor(bigint); -- SQL fn
DROP FUNCTION IF EXISTS public.incubation_is_incubator_member(smallint);
DROP FUNCTION IF EXISTS public.incubation_is_incubator_owner(smallint);
DROP FUNCTION IF EXISTS public.incubation_current_verified_email();
DROP FUNCTION IF EXISTS public.incubation_session_is_claimed(bigint);
DROP FUNCTION IF EXISTS public.incubation_membership_summary(public.incubation_memberships);
DROP FUNCTION IF EXISTS public.incubation_emit_notification(uuid,bigint,text,jsonb,text);
DROP FUNCTION IF EXISTS public.incubation_write_audit(bigint,text,uuid,jsonb);
DROP FUNCTION IF EXISTS public.incubation_sessions_assign_owner();
DROP FUNCTION IF EXISTS public.incubation_sessions_register_owner();
DROP FUNCTION IF EXISTS public.incubator_sessions_lock_owner();
DROP FUNCTION IF EXISTS public.incubation_memberships_normalize_email();
DROP FUNCTION IF EXISTS public.incubation_memberships_enforce_limit();
DROP FUNCTION IF EXISTS public.incubation_memberships_require_owner();
DROP FUNCTION IF EXISTS public.incubation_results_apply_approval();
DROP FUNCTION IF EXISTS public.rls_auto_enable();

-- B1e. Singleton index: removed so legacy behavior (G2) is fully restored;
--      the single existing row is untouched.
DROP INDEX IF EXISTS public.active_settings_singleton;

-- B1f. EXACT legacy privilege restoration (review item 2 — NO GRANT ALL).
--      Baseline evidence: 2026-11-25 relacl (aclexplode; captured going
--      forward by 00's legacy_acl_before). Every legacy table granted anon AND
--      authenticated exactly these EIGHT privileges (arwdDxtm), non-grantable,
--      granted by postgres:
--        INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN
--      postgres/service_role were NEVER revoked by the migration → untouched
--      here and verified in B3. On sequences only anon was revoked:
--      SELECT, UPDATE, USAGE (rwU); authenticated sequence grants were never
--      revoked and need no restore. Plain GRANT (no WITH GRANT OPTION) yields
--      is_grantable = false, matching the captured baseline for anon/auth.
--      B3 asserts the complete restored set entry-for-entry (128 table + 48
--      sequence entries, types and grantability) — not a few spot checks.
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN
  ON TABLE public.incubator_sessions TO anon, authenticated;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN
  ON TABLE public.active_settings TO anon, authenticated;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN
  ON TABLE public.incubator_presets TO anon, authenticated;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN
  ON TABLE public.sensor_readings TO anon, authenticated;
GRANT SELECT, UPDATE, USAGE ON SEQUENCE public.incubator_sessions_id_seq TO anon;
GRANT SELECT, UPDATE, USAGE ON SEQUENCE public.active_settings_id_seq    TO anon;
GRANT SELECT, UPDATE, USAGE ON SEQUENCE public.incubator_presets_id_seq  TO anon;
GRANT SELECT, UPDATE, USAGE ON SEQUENCE public.sensor_readings_id_seq    TO anon;

-- ═══════════════════════════════════════════════════════════════════════════
-- B2 — Restore the 13 legacy permissive policies VERBATIM
--      (exact definitions captured from the production catalog 2026-11-25;
--       DROP IF EXISTS first because CREATE POLICY has no IF NOT EXISTS)
-- ═══════════════════════════════════════════════════════════════════════════
DROP POLICY IF EXISTS "Allow all for authenticated users" ON public.incubator_sessions;
DROP POLICY IF EXISTS "Anyone can insert sessions"          ON public.incubator_sessions;
DROP POLICY IF EXISTS "Anyone can read sessions"            ON public.incubator_sessions;
DROP POLICY IF EXISTS "Anyone can update sessions"          ON public.incubator_sessions;
DROP POLICY IF EXISTS "Anyone can insert active settings"        ON public.active_settings;
DROP POLICY IF EXISTS "Anyone can read active settings"          ON public.active_settings;
DROP POLICY IF EXISTS "Anyone can update active settings"        ON public.active_settings;
DROP POLICY IF EXISTS "Authenticated users can insert settings"  ON public.active_settings;
DROP POLICY IF EXISTS "Authenticated users can read settings"    ON public.active_settings;
DROP POLICY IF EXISTS "Authenticated users can update settings"  ON public.active_settings;
DROP POLICY IF EXISTS "Anyone can insert sensor readings" ON public.sensor_readings;
DROP POLICY IF EXISTS "Anyone can read sensor readings"   ON public.sensor_readings;
DROP POLICY IF EXISTS "Anyone can read presets" ON public.incubator_presets;

CREATE POLICY "Allow all for authenticated users" ON public.incubator_sessions
  FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Anyone can insert sessions" ON public.incubator_sessions
  FOR INSERT TO public WITH CHECK (true);
CREATE POLICY "Anyone can read sessions" ON public.incubator_sessions
  FOR SELECT TO public USING (true);
CREATE POLICY "Anyone can update sessions" ON public.incubator_sessions
  FOR UPDATE TO public USING (true);

CREATE POLICY "Anyone can insert active settings" ON public.active_settings
  FOR INSERT TO public WITH CHECK (true);
CREATE POLICY "Anyone can read active settings" ON public.active_settings
  FOR SELECT TO public USING (true);
CREATE POLICY "Anyone can update active settings" ON public.active_settings
  FOR UPDATE TO public USING (true);
CREATE POLICY "Authenticated users can insert settings" ON public.active_settings
  FOR INSERT TO authenticated WITH CHECK (true);
CREATE POLICY "Authenticated users can read settings" ON public.active_settings
  FOR SELECT TO authenticated USING (true);
CREATE POLICY "Authenticated users can update settings" ON public.active_settings
  FOR UPDATE TO authenticated USING (true);

CREATE POLICY "Anyone can insert sensor readings" ON public.sensor_readings
  FOR INSERT TO public WITH CHECK (true);
CREATE POLICY "Anyone can read sensor readings" ON public.sensor_readings
  FOR SELECT TO public USING (true);

CREATE POLICY "Anyone can read presets" ON public.incubator_presets
  FOR SELECT TO public USING (true);

-- ═══════════════════════════════════════════════════════════════════════════
-- B3 — Post-rollback assertions (failure = this rollback self-reverts)
-- ═══════════════════════════════════════════════════════════════════════════
DO $a$
DECLARE v integer; v_g integer;
BEGIN
    SELECT count(*) INTO v FROM pg_policies WHERE schemaname='public'
      AND policyname IN ('Allow all for authenticated users','Anyone can insert sessions',
        'Anyone can read sessions','Anyone can update sessions',
        'Anyone can insert active settings','Anyone can read active settings',
        'Anyone can update active settings','Authenticated users can insert settings',
        'Authenticated users can read settings','Authenticated users can update settings',
        'Anyone can insert sensor readings','Anyone can read sensor readings',
        'Anyone can read presets');
    IF v <> 13 THEN RAISE EXCEPTION 'ROLLBACK ASSERT: % of 13 legacy policies restored', v; END IF;

    SELECT count(*) INTO v FROM pg_policies WHERE schemaname='public'
      AND (policyname LIKE 'incubat%member%'
        OR policyname LIKE 'active_settings_%owner'
        OR policyname LIKE 'active_settings_%members'
        OR policyname LIKE 'sensor_readings_%members'
        OR policyname LIKE 'incubator_presets_%members'
        OR policyname LIKE 'incubators_%members'
        OR policyname LIKE 'incubation_%'
        OR policyname LIKE 'incubator_sessions_%member');
    IF v <> 0 THEN RAISE EXCEPTION 'ROLLBACK ASSERT: % migration policies still present', v; END IF;

    IF EXISTS (SELECT 1 FROM pg_event_trigger WHERE evtname='ensure_rls') THEN
        RAISE EXCEPTION 'ROLLBACK ASSERT: event trigger still present';
    END IF;
    IF EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
                WHERE n.nspname='public' AND p.proname LIKE 'shared\_%') THEN
        RAISE EXCEPTION 'ROLLBACK ASSERT: shared_* RPCs still present';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='public'
                     AND indexname='incubator_sessions_single_active') THEN
        RAISE EXCEPTION 'ROLLBACK ASSERT: global one-active index lost during rollback';
    END IF;
    -- Data preservation proof: everything that existed is still here.
    IF (SELECT count(*) FROM public.incubator_sessions) < 1
       OR (SELECT count(*) FROM public.active_settings) <> 1
       OR (SELECT count(*) FROM public.incubator_presets) <> 3 THEN
        RAISE EXCEPTION 'ROLLBACK ASSERT: pre-existing production rows missing — ABORT.';
    END IF;
    -- COMPLETE permission-restoration proof (review item 2 — replaces spot
    -- checks): the EXACT original ACL must be back, entry for entry, against
    -- the 2026-11-25 baseline (re-confirmable via 00's legacy_acl_before):
    --   tables   : 4 tables × 4 grantees × 8 privileges = 128 entries, every
    --              one in {INSERT,SELECT,UPDATE,DELETE,TRUNCATE,REFERENCES,
    --              TRIGGER,MAINTAIN}; anon+authenticated = 64 entries with ZERO
    --              grant-option bits; postgres = 32 entries all grantable;
    --              service_role = 32 entries none grantable.
    --   sequences: 4 sequences × 4 grantees × 3 privileges = 48 entries, every
    --              one in {SELECT,UPDATE,USAGE}; anon+authenticated = 24.
    -- DOCUMENTED LIMITATION: the original snapshot did not capture sequence
    -- grant-option bits (information_schema.sequence_privileges does not exist;
    -- the 2026-11-25 aclexplode selected privilege_type only) — sequence
    -- entries are therefore asserted by privilege set, not grantability.
    -- Until B3 passes in a real run, exact restoration is ASSERTED, not proven.

    -- tables: exact total entry count
    SELECT count(*) INTO v
      FROM pg_class c
      CROSS JOIN LATERAL aclexplode(coalesce(c.relacl, acldefault('r', c.relowner)))
             AS a(grantor, grantee, privilege_type, is_grantable)
      JOIN pg_roles r ON r.oid = a.grantee
     WHERE c.relnamespace = 'public'::regnamespace AND c.relkind = 'r'
       AND c.relname IN ('incubator_sessions','active_settings','incubator_presets','sensor_readings');
    IF v <> 128 THEN
        RAISE EXCEPTION 'ROLLBACK ASSERT: legacy table ACL has % entries, expected 128 (4 tables x 4 roles x 8 privileges)', v;
    END IF;

    -- tables: no privilege outside the original set
    SELECT count(*) INTO v
      FROM pg_class c
      CROSS JOIN LATERAL aclexplode(coalesce(c.relacl, acldefault('r', c.relowner)))
             AS a(grantor, grantee, privilege_type, is_grantable)
     WHERE c.relnamespace = 'public'::regnamespace AND c.relkind = 'r'
       AND c.relname IN ('incubator_sessions','active_settings','incubator_presets','sensor_readings')
       AND a.privilege_type NOT IN ('INSERT','SELECT','UPDATE','DELETE','TRUNCATE',
                                    'REFERENCES','TRIGGER','MAINTAIN');
    IF v <> 0 THEN
        RAISE EXCEPTION 'ROLLBACK ASSERT: % unexpected legacy table privileges restored', v;
    END IF;

    -- tables: anon+authenticated hold exactly 64 entries and NONE grantable
    SELECT count(*), count(*) FILTER (WHERE a.is_grantable) INTO v, v_g
      FROM pg_class c
      CROSS JOIN LATERAL aclexplode(coalesce(c.relacl, acldefault('r', c.relowner)))
             AS a(grantor, grantee, privilege_type, is_grantable)
      JOIN pg_roles r ON r.oid = a.grantee
     WHERE c.relnamespace = 'public'::regnamespace AND c.relkind = 'r'
       AND c.relname IN ('incubator_sessions','active_settings','incubator_presets','sensor_readings')
       AND r.rolname IN ('anon','authenticated');
    IF v <> 64 OR v_g <> 0 THEN
        RAISE EXCEPTION 'ROLLBACK ASSERT: anon/authenticated legacy table grants = % entries (expected 64), % grantable (expected 0)', v, v_g;
    END IF;

    -- tables: postgres untouched (32 entries, all grantable); service_role untouched (32, none grantable)
    SELECT count(*), count(*) FILTER (WHERE a.is_grantable) INTO v, v_g
      FROM pg_class c
      CROSS JOIN LATERAL aclexplode(coalesce(c.relacl, acldefault('r', c.relowner)))
             AS a(grantor, grantee, privilege_type, is_grantable)
      JOIN pg_roles r ON r.oid = a.grantee
     WHERE c.relnamespace = 'public'::regnamespace AND c.relkind = 'r'
       AND c.relname IN ('incubator_sessions','active_settings','incubator_presets','sensor_readings')
       AND r.rolname = 'postgres';
    IF v <> 32 OR v_g <> 32 THEN
        RAISE EXCEPTION 'ROLLBACK ASSERT: postgres legacy table grants = %/% (expected 32/32)', v, v_g;
    END IF;
    SELECT count(*), count(*) FILTER (WHERE a.is_grantable) INTO v, v_g
      FROM pg_class c
      CROSS JOIN LATERAL aclexplode(coalesce(c.relacl, acldefault('r', c.relowner)))
             AS a(grantor, grantee, privilege_type, is_grantable)
      JOIN pg_roles r ON r.oid = a.grantee
     WHERE c.relnamespace = 'public'::regnamespace AND c.relkind = 'r'
       AND c.relname IN ('incubator_sessions','active_settings','incubator_presets','sensor_readings')
       AND r.rolname = 'service_role';
    IF v <> 32 OR v_g <> 0 THEN
        RAISE EXCEPTION 'ROLLBACK ASSERT: service_role legacy table grants = %/% (expected 32/0)', v, v_g;
    END IF;

    -- sequences: exact total + only original privilege types + anon/auth present
    SELECT count(*) INTO v
      FROM pg_class c
      CROSS JOIN LATERAL aclexplode(coalesce(c.relacl, acldefault('S', c.relowner)))
             AS a(grantor, grantee, privilege_type, is_grantable)
     WHERE c.relnamespace = 'public'::regnamespace AND c.relkind = 'S'
       AND c.relname IN ('incubator_sessions_id_seq','active_settings_id_seq',
                         'incubator_presets_id_seq','sensor_readings_id_seq');
    IF v <> 48 THEN
        RAISE EXCEPTION 'ROLLBACK ASSERT: legacy sequence ACL has % entries, expected 48 (4 seqs x 4 roles x 3 privileges)', v;
    END IF;
    SELECT count(*) INTO v
      FROM pg_class c
      CROSS JOIN LATERAL aclexplode(coalesce(c.relacl, acldefault('S', c.relowner)))
             AS a(grantor, grantee, privilege_type, is_grantable)
     WHERE c.relnamespace = 'public'::regnamespace AND c.relkind = 'S'
       AND c.relname IN ('incubator_sessions_id_seq','active_settings_id_seq',
                         'incubator_presets_id_seq','sensor_readings_id_seq')
       AND a.privilege_type NOT IN ('SELECT','UPDATE','USAGE');
    IF v <> 0 THEN
        RAISE EXCEPTION 'ROLLBACK ASSERT: % unexpected legacy sequence privileges restored', v;
    END IF;
    SELECT count(*) INTO v
      FROM pg_class c
      CROSS JOIN LATERAL aclexplode(coalesce(c.relacl, acldefault('S', c.relowner)))
             AS a(grantor, grantee, privilege_type, is_grantable)
      JOIN pg_roles r ON r.oid = a.grantee
     WHERE c.relnamespace = 'public'::regnamespace AND c.relkind = 'S'
       AND c.relname IN ('incubator_sessions_id_seq','active_settings_id_seq',
                         'incubator_presets_id_seq','sensor_readings_id_seq')
       AND r.rolname IN ('anon','authenticated');
    IF v <> 24 THEN
        RAISE EXCEPTION 'ROLLBACK ASSERT: anon/authenticated legacy sequence grants = % entries (expected 24)', v;
    END IF;
END
$a$;

-- Evidence payload (last result set the CLI returns): post-rollback state.
SELECT json_build_object(
  'mode', 'B targeted data-preserving rollback',
  'rolled_back_at', now(),
  'legacy_policy_count', (SELECT count(*) FROM pg_policies WHERE schemaname='public'),
  'inert_tables_kept', (SELECT json_agg(x) FROM (
      SELECT 'incubators' t, count(*) n FROM public.incubators
      UNION ALL SELECT 'incubation_memberships', count(*) FROM public.incubation_memberships
      UNION ALL SELECT 'incubation_access_audit', count(*) FROM public.incubation_access_audit
      UNION ALL SELECT 'incubation_notifications', count(*) FROM public.incubation_notifications
      UNION ALL SELECT 'incubation_ownership', count(*) FROM public.incubation_ownership
      UNION ALL SELECT 'incubation_results', count(*) FROM public.incubation_results) x),
  'session4_intact', (SELECT count(*) FROM public.incubator_sessions
                       WHERE id=4 AND status='Completed' AND egg_quantity=6 AND eggs_hatched=5),
  'global_index_intact', EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='public'
                                   AND indexname='incubator_sessions_single_active'),
  'note', 'Tables/columns and all rows (pre- and post-migration) are KEPT by design; they are inert under RLS with zero policies. Full schema fidelity requires Mode C (backup restore, loses post-cutover rows).'
) AS payload;

COMMIT;
