-- ============================================================================
-- SCRIPT A — Anonymous authorization tests (SEC-01, Revision 3)
-- ============================================================================
-- TARGET: smarthatch-test (zbwntspdecngnicllwlw) ONLY. MAIN is strictly off-limits.
-- MODE: Static SQL preparation. Execute inside a single BEGIN ... ROLLBACK.
--       Never COMMIT. No DDL, no DML writes, no grants/policy/function changes.
-- CONTEXT: Anonymous = no JWT, auth.uid() IS NULL, PostgreSQL role `anon`.
--          Cannot be genuinely reproduced via SET ROLE inside a DO block;
--          catalog inspection is the primary verification method. Behavioral
--          probes self-skip (SKIP) if the connection is not genuinely anonymous.
-- ERROR HANDLING: Every PL/pgSQL variable is declared inside the DO block where
--                 it is used. GET STACKED DIAGNOSTICS uses a text variable for
--                 RETURNED_SQLSTATE. 42501 = permission denial; zero rows =
--                 RLS filtering (not a denial); any other SQLSTATE = TEST ERROR.
-- ============================================================================
BEGIN;

-- ---------------------------------------------------------------------------
-- Context verification: establish whether this connection is genuinely anonymous.
-- SET ROLE is NOT used as a substitute for a real anonymous request.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_cur_user text;
    v_sess_user text;
    v_uid uuid;
    v_sqlstate text;
BEGIN
    SELECT current_user, session_user, auth.uid()
    INTO v_cur_user, v_sess_user, v_uid;

    IF v_uid IS NULL AND v_cur_user = 'anon' THEN
        RAISE NOTICE 'CONTEXT PASS — connection is anonymous (auth.uid() IS NULL, current_user=anon, session_user=%)', v_sess_user;
    ELSIF v_uid IS NULL AND v_cur_user <> 'anon' THEN
        RAISE NOTICE 'CONTEXT BLOCKED — superuser RLS bypass risk: auth.uid() IS NULL but current_user=% (expected anon); cannot verify anonymous context.', v_cur_user;
    ELSE
        RAISE NOTICE 'CONTEXT SKIP — connection is authenticated (auth.uid()=%, current_user=%, session_user=%); anonymous behavioral tests cannot be genuinely reproduced through this connection. Catalog checks remain valid.', v_uid, v_cur_user, v_sess_user;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'CONTEXT TEST ERROR — %', v_sqlstate;
END;
$$;

-- ---------------------------------------------------------------------------
-- TEST A1 — CATALOG CHECK: incubator_sessions.egg_quantity column exists.
--           Proves grant/policy/schema existence only, not runtime RLS enforcement.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_exists boolean;
    v_sqlstate text;
BEGIN
    SELECT EXISTS (
        SELECT 1
        FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'incubator_sessions'
          AND column_name = 'egg_quantity'
    ) INTO v_exists;

    IF v_exists THEN
        RAISE NOTICE 'A1 PASS — incubator_sessions.egg_quantity column exists.';
    ELSE
        RAISE NOTICE 'A1 FAIL — incubator_sessions.egg_quantity column is MISSING.';
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'A1 TEST ERROR — %', v_sqlstate;
END;
$$;

-- ---------------------------------------------------------------------------
-- TEST A2 — CATALOG CHECK: anon holds NO table grants on incubator_sessions.
--           Proves grant existence only, not runtime RLS enforcement.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_grant_count integer;
    v_sqlstate text;
BEGIN
    SELECT count(*)
    INTO v_grant_count
    FROM information_schema.role_table_grants
    WHERE table_schema = 'public'
      AND table_name = 'incubator_sessions'
      AND grantee = 'anon';

    IF v_grant_count = 0 THEN
        RAISE NOTICE 'A2 PASS — anon holds no table grants on incubator_sessions.';
    ELSE
        RAISE NOTICE 'A2 FAIL — anon holds % table grant(s) on incubator_sessions.', v_grant_count;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'A2 TEST ERROR — %', v_sqlstate;
END;
$$;

-- ---------------------------------------------------------------------------
-- TEST A3 — CATALOG CHECK: anon holds NO table grants on legacy tables
--           (sensor_readings, incubator_presets, active_settings).
--           Proves grant existence only, not runtime RLS enforcement.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_total_grants integer;
    v_sqlstate text;
BEGIN
    SELECT count(*)
    INTO v_total_grants
    FROM information_schema.role_table_grants
    WHERE table_schema = 'public'
      AND table_name IN ('sensor_readings', 'incubator_presets', 'active_settings')
      AND grantee = 'anon';

    IF v_total_grants = 0 THEN
        RAISE NOTICE 'A3 PASS — anon holds no table grants on sensor_readings, incubator_presets, or active_settings.';
    ELSE
        RAISE NOTICE 'A3 FAIL — anon holds % table grant(s) across sensor_readings, incubator_presets, active_settings.', v_total_grants;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'A3 TEST ERROR — %', v_sqlstate;
END;
$$;

-- ---------------------------------------------------------------------------
-- TEST A4 — CATALOG CHECK: anon holds NO EXECUTE on any shared_* / incubation_* RPC.
--           Proves function ACL existence only, not runtime RPC enforcement.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    r record;
    v_sqlstate text;
BEGIN
    FOR r IN
        SELECT n.nspname || '.' || p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')' AS funcsig
        FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public'
          AND (p.proname LIKE 'shared_%' OR p.proname LIKE 'incubation_%')
    LOOP
        IF NOT has_function_privilege('anon', r.funcsig::regprocedure, 'EXECUTE') THEN
            RAISE NOTICE 'A4 PASS — anon has no EXECUTE on %.', r.funcsig;
        ELSE
            RAISE NOTICE 'A4 FAIL — anon holds EXECUTE on %.', r.funcsig;
        END IF;
    END LOOP;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'A4 TEST ERROR — %', v_sqlstate;
END;
$$;

-- ---------------------------------------------------------------------------
-- TEST A5 — CATALOG CHECK: no RLS policy on incubator_sessions targets anon.
--           Proves policy existence only, not runtime RLS enforcement.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_anon_policy_count integer;
    v_sqlstate text;
BEGIN
    SELECT count(*)
    INTO v_anon_policy_count
    FROM pg_policy pol
    JOIN pg_roles r ON r.oid = pol.polrole
    WHERE pol.polrelid = 'public.incubator_sessions'::regclass
      AND r.rolname = 'anon';

    IF v_anon_policy_count = 0 THEN
        RAISE NOTICE 'A5 PASS — no RLS policy on incubator_sessions targets anon.';
    ELSE
        RAISE NOTICE 'A5 FAIL — % RLS policy(ies) on incubator_sessions target anon.', v_anon_policy_count;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'A5 TEST ERROR — %', v_sqlstate;
END;
$$;

-- ---------------------------------------------------------------------------
-- TEST A6 — CATALOG CHECK: no RLS policy on legacy tables targets anon.
--           Proves policy existence only, not runtime RLS enforcement.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_anon_policy_count integer;
    v_sqlstate text;
BEGIN
    SELECT count(*)
    INTO v_anon_policy_count
    FROM pg_policy pol
    JOIN pg_roles r ON r.oid = pol.polrole
    JOIN pg_class c ON c.oid = pol.polrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname IN ('sensor_readings', 'incubator_presets', 'active_settings')
      AND r.rolname = 'anon';

    IF v_anon_policy_count = 0 THEN
        RAISE NOTICE 'A6 PASS — no RLS policy on legacy tables targets anon.';
    ELSE
        RAISE NOTICE 'A6 FAIL — % RLS policy(ies) on legacy tables target anon.', v_anon_policy_count;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'A6 TEST ERROR — %', v_sqlstate;
END;
$$;

-- ---------------------------------------------------------------------------
-- TEST A7 — CATALOG CHECK: incubator_sessions.egg_quantity column definition
--           (type integer, default 0, NOT NULL).
--           Proves schema definition only, not runtime behavior.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_data_type text;
    v_column_default text;
    v_is_nullable text;
    v_sqlstate text;
BEGIN
    SELECT data_type, column_default, is_nullable
    INTO v_data_type, v_column_default, v_is_nullable
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'incubator_sessions'
      AND column_name = 'egg_quantity';

    IF v_data_type = 'integer' AND v_column_default = '0' AND v_is_nullable = 'NO' THEN
        RAISE NOTICE 'A7 PASS — incubator_sessions.egg_quantity: integer, default 0, NOT NULL.';
    ELSE
        RAISE NOTICE 'A7 FAIL — incubator_sessions.egg_quantity: type=%, default=%, nullable=% (expected integer, 0, NO).', v_data_type, v_column_default, v_is_nullable;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'A7 TEST ERROR — %', v_sqlstate;
END;
$$;

-- ---------------------------------------------------------------------------
-- TEST A8 — Behavioral: anonymous SELECT incubator_sessions.
--           Requires BOTH auth.uid() IS NULL AND current_user = 'anon'.
--           Self-skips if the connection is not genuinely anonymous.
--           Zero rows = RLS filtering (not a denial); 42501 = permission denial.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_uid uuid;
    v_cur_user text;
    v_count integer;
    v_sqlstate text;
BEGIN
    SELECT current_user, auth.uid() INTO v_cur_user, v_uid;

    IF v_uid IS NULL AND v_cur_user = 'anon' THEN
        BEGIN
            SELECT count(*) INTO v_count FROM public.incubator_sessions;
            RAISE NOTICE 'A8 INFO — anon SELECT incubator_sessions returned % rows (RLS-filtered zero rows, not a 42501 denial).', v_count;
        EXCEPTION
            WHEN insufficient_privilege THEN
                RAISE NOTICE 'A8 PASS — anon SELECT incubator_sessions denied (42501).';
            WHEN OTHERS THEN
                GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
                RAISE NOTICE 'A8 TEST ERROR — %', v_sqlstate;
        END;
    ELSE
        RAISE NOTICE 'A8 SKIP — connection is not genuinely anonymous (auth.uid()=%, current_user=%); behavioral anonymous SELECT not attempted.', v_uid, v_cur_user;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'A8 TEST ERROR — %', v_sqlstate;
END;
$$;

-- ---------------------------------------------------------------------------
-- TEST A9 — Behavioral: anonymous SELECT sensor_readings.
--           Self-skips if the connection is not genuinely anonymous.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_uid uuid;
    v_cur_user text;
    v_count integer;
    v_sqlstate text;
BEGIN
    SELECT current_user, auth.uid() INTO v_cur_user, v_uid;

    IF v_uid IS NULL AND v_cur_user = 'anon' THEN
        BEGIN
            SELECT count(*) INTO v_count FROM public.sensor_readings;
            RAISE NOTICE 'A9 INFO — anon SELECT sensor_readings returned % rows (RLS-filtered zero rows, not a 42501 denial).', v_count;
        EXCEPTION
            WHEN insufficient_privilege THEN
                RAISE NOTICE 'A9 PASS — anon SELECT sensor_readings denied (42501).';
            WHEN OTHERS THEN
                GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
                RAISE NOTICE 'A9 TEST ERROR — %', v_sqlstate;
        END;
    ELSE
        RAISE NOTICE 'A9 SKIP — connection is not genuinely anonymous (auth.uid()=%, current_user=%); behavioral anonymous SELECT not attempted.', v_uid, v_cur_user;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'A9 TEST ERROR — %', v_sqlstate;
END;
$$;

ROLLBACK;
-- NOTE: This script MUST be executed inside a BEGIN ... ROLLBACK transaction.
-- The ROLLBACK above ensures no test changes persist. No DDL, DML writes,
-- grants, policy, function, or trigger changes are made by this script.
-- ============================================================================
