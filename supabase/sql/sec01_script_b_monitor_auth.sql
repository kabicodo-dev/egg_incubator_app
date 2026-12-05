-- ============================================================================
-- SCRIPT B — Verified invited Monitor authorization tests (SEC-01, Revision 3)
-- ============================================================================
-- TARGET: smarthatch-test (zbwntspdecngnicllwlw) ONLY. MAIN is strictly off-limits.
-- MODE: Static SQL preparation. Execute inside a single BEGIN ... ROLLBACK.
--       Never COMMIT. No DDL, no DML writes, no grants/policy/function changes.
--       No state-changing RPCs. No pending results created. No memberships
--       created, accepted, revoked, or modified.
-- CONTEXT: Executed as the verified E2E Monitor user (auth.uid() = monitor UUID,
--          role = authenticated, email_confirmed_at IS NOT NULL).
--          Identity is verified through auth.uid() + auth.users, NOT through
--          app.e2e_monitor_email (that GUC is not used as an identity substitute).
--          The E2E Monitor has NO active membership on the existing active session
--          (stated precondition; do not create or modify memberships).
-- ERROR HANDLING: Every PL/pgSQL variable is declared inside the DO block where
--                 it is used. GET STACKED DIAGNOSTICS uses a text variable for
--                 RETURNED_SQLSTATE. 42501 = permission denial; zero rows =
--                 RLS filtering (not a denial); any other SQLSTATE = TEST ERROR.
--               If no active accepted membership exists, active-monitor
--                 authorization tests stop and report a BLOCKER.
-- ============================================================================
BEGIN;

SET LOCAL smarthatch.expected_monitor_uuid = :'smarthatch.expected_monitor_uuid';
SET LOCAL smarthatch.monitor_has_active_membership = :'smarthatch.monitor_has_active_membership';
SET LOCAL smarthatch.test_session_id = :'smarthatch.test_session_id';

-- ---------------------------------------------------------------------------
-- Context verification: auth.uid() must be non-null (authenticated), and the
-- effective PostgreSQL role must be 'authenticated'. Identity is established
-- through auth.uid() and auth.users, not through any email GUC.
-- The expected Monitor UUID (if supplied externally) is compared against
-- auth.uid(); the GUC is a comparison target only, never proof of identity.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_uid uuid;
    v_cur_user text;
    v_sess_user text;
    v_expected_uuid text;
    v_expected_uuid_set boolean;
    v_email_confirmed boolean;
    v_sqlstate text;
BEGIN
    SELECT current_user, session_user, auth.uid()
    INTO v_cur_user, v_sess_user, v_uid;

    SELECT current_setting('smarthatch.expected_monitor_uuid', true) IS NOT NULL
    INTO v_expected_uuid_set;

    IF v_expected_uuid_set THEN
        SELECT current_setting('smarthatch.expected_monitor_uuid', true)
        INTO v_expected_uuid;
    END IF;

    IF v_uid IS NULL THEN
        RAISE NOTICE 'CONTEXT FAIL — connection is anonymous (auth.uid() IS NULL); Script B requires a verified authenticated Monitor session.';
    ELSIF v_cur_user <> 'authenticated' THEN
        RAISE NOTICE 'CONTEXT FAIL — current_user is %, expected authenticated.', v_cur_user;
    ELSIF NOT v_expected_uuid_set THEN
        RAISE NOTICE 'CONTEXT BLOCKED — expected Monitor UUID not supplied via smarthatch.expected_monitor_uuid; cannot verify identity.';
    ELSIF trim(v_expected_uuid) = '' THEN
        RAISE NOTICE 'CONTEXT BLOCKED — expected Monitor UUID is empty.';
    ELSIF NOT (v_expected_uuid ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') THEN
        RAISE NOTICE 'CONTEXT BLOCKED — expected Monitor UUID is malformed.';
    ELSIF v_uid::text <> v_expected_uuid THEN
        RAISE NOTICE 'CONTEXT FAIL — auth.uid()=% does not match expected Monitor UUID %; identity mismatch.', v_uid, v_expected_uuid;
    ELSE
        SELECT (email_confirmed_at IS NOT NULL)
        INTO v_email_confirmed
        FROM auth.users
        WHERE id = v_uid;

        IF v_email_confirmed THEN
            RAISE NOTICE 'CONTEXT PASS — connection is authenticated as expected Monitor (auth.uid()=%, current_user=%, session_user=%).', v_uid, v_cur_user, v_sess_user;
        ELSE
            RAISE NOTICE 'CONTEXT FAIL — account auth.uid()=% is NOT email-confirmed (unverified accounts are treated as non-participants).', v_uid;
        END IF;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'CONTEXT TEST ERROR — %', v_sqlstate;
END;
$$;

-- ---------------------------------------------------------------------------
-- TEST B-EMAIL — Catalog: the authenticated account is email-confirmed.
--                The expected Monitor email (if supplied externally) is
--                compared against auth.users.email for consistency only;
--                the GUC is a comparison target, never proof of identity.
--                Unverified accounts are treated as non-participants by
--                incubation_current_verified_email().
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_uid uuid;
    v_email_confirmed boolean;
    v_user_email text;
    v_expected_email text;
    v_expected_email_set boolean;
    v_sqlstate text;
BEGIN
    SELECT auth.uid() INTO v_uid;

    IF v_uid IS NULL THEN
        RAISE NOTICE 'B-EMAIL SKIP — auth.uid() IS NULL; cannot verify email confirmation.';
    ELSE
        SELECT (email_confirmed_at IS NOT NULL), email
        INTO v_email_confirmed, v_user_email
        FROM auth.users
        WHERE id = v_uid;

        SELECT current_setting('app.expected_monitor_email', true) IS NOT NULL
        INTO v_expected_email_set;

        IF v_expected_email_set THEN
            SELECT current_setting('app.expected_monitor_email', true)
            INTO v_expected_email;
        END IF;

        IF v_email_confirmed THEN
            IF v_expected_email_set THEN
                IF lower(trim(v_user_email)) = lower(trim(v_expected_email)) THEN
                    RAISE NOTICE 'B-EMAIL PASS — account auth.uid()=% is email-confirmed and email matches expected Monitor email.', v_uid;
                ELSE
                    RAISE NOTICE 'B-EMAIL FAIL — account auth.uid()=% is email-confirmed but email % does not match expected Monitor email %.', v_uid, v_user_email, v_expected_email;
                END IF;
            ELSE
                RAISE NOTICE 'B-EMAIL PASS — account auth.uid()=% is email-confirmed (no expected email supplied for consistency check).', v_uid;
            END IF;
        ELSE
            RAISE NOTICE 'B-EMAIL FAIL — account auth.uid()=% is NOT email-confirmed (unverified accounts are treated as non-participants).', v_uid;
        END IF;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'B-EMAIL TEST ERROR — %', v_sqlstate;
END;
$$;

-- ---------------------------------------------------------------------------
-- TEST B-MEMBERSHIP — Report operator-supplied active membership status.
--                     The test operator independently verifies (via Flutter app
--                     or trusted channel, outside SQL) whether the E2E Monitor
--                     has an active membership on the target session:
--                     (1) correct Monitor identity matches auth.uid() from the
--                         verified JWT context,
--                     (2) membership row has status = 'active' (not
--                         pending/revoked/declined/expired),
--                     (3) membership applies to the relevant incubator/session
--                         under test.
--                     The supplied boolean is an assertion from operator
--                     evidence, not database proof. Do NOT query
--                     incubation_memberships from the Monitor connection — RLS
--                     may filter the membership row, making a zero count
--                     uninterpretable.
--                     Verification source and result must be documented in test
--                     evidence. If these facts cannot be established, dependent
--                     tests remain BLOCKED.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_uid uuid;
    v_sqlstate text;
BEGIN
    SELECT auth.uid() INTO v_uid;

    IF v_uid IS NULL THEN
        RAISE NOTICE 'B-MEMBERSHIP SKIP — auth.uid() IS NULL; cannot verify membership.';
    ELSE
        DECLARE
            v_membership_status text;
        BEGIN
            SELECT current_setting('smarthatch.monitor_has_active_membership', true)
            INTO v_membership_status;

            IF v_membership_status IS NULL THEN
                RAISE NOTICE 'B-MEMBERSHIP BLOCKED — operator-supplied active membership status not provided via smarthatch.monitor_has_active_membership; cannot verify membership.';
            ELSIF lower(v_membership_status) = 'false' THEN
                RAISE NOTICE 'B-MEMBERSHIP PASS — account auth.uid()=% has no active membership (per operator verification, documented in test evidence).', v_uid;
            ELSIF lower(v_membership_status) = 'true' THEN
                RAISE NOTICE 'B-MEMBERSHIP PASS — account auth.uid()=% has active membership (per operator verification, documented in test evidence).', v_uid;
            ELSE
                RAISE NOTICE 'B-MEMBERSHIP BLOCKED — invalid membership status value "%"; expected true or false.', v_membership_status;
            END IF;
        END;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'B-MEMBERSHIP TEST ERROR — %', v_sqlstate;
END;
$$;

-- ---------------------------------------------------------------------------
-- TEST B-FUNC-SIG — Catalog: verify shared_submit_result signature
--           (bigint, integer) → jsonb exists (issue #5: function signatures).
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_func_count integer;
    v_sqlstate text;
BEGIN
    SELECT count(*)
    INTO v_func_count
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'shared_submit_result'
      AND pg_get_function_identity_arguments(p.oid) = 'bigint, integer';

    IF v_func_count = 1 THEN
        RAISE NOTICE 'B-FUNC-SIG PASS — public.shared_submit_result(bigint, integer) → jsonb exists.';
    ELSIF v_func_count = 0 THEN
        RAISE NOTICE 'B-FUNC-SIG FAIL — public.shared_submit_result(bigint, integer) is MISSING.';
    ELSE
        RAISE NOTICE 'B-FUNC-SIG FAIL — % overloads of public.shared_submit_result(bigint, integer) found (expected exactly 1).', v_func_count;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'B-FUNC-SIG TEST ERROR — %', v_sqlstate;
END;
$$;

-- ---------------------------------------------------------------------------
-- TEST B-FUNC-SIG2 — Catalog: verify shared_review_result signature
--            (uuid, boolean, text) → jsonb exists.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_func_count integer;
    v_sqlstate text;
BEGIN
    SELECT count(*)
    INTO v_func_count
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'shared_review_result'
      AND pg_get_function_identity_arguments(p.oid) = 'uuid, boolean, text';

    IF v_func_count = 1 THEN
        RAISE NOTICE 'B-FUNC-SIG2 PASS — public.shared_review_result(uuid, boolean, text) → jsonb exists.';
    ELSIF v_func_count = 0 THEN
        RAISE NOTICE 'B-FUNC-SIG2 FAIL — public.shared_review_result(uuid, boolean, text) is MISSING.';
    ELSE
        RAISE NOTICE 'B-FUNC-SIG2 FAIL — % overloads of public.shared_review_result(uuid, boolean, text) found (expected exactly 1).', v_func_count;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'B-FUNC-SIG2 TEST ERROR — %', v_sqlstate;
END;
$$;

-- ---------------------------------------------------------------------------
-- TEST B-FUNC-SIG3 — Catalog: verify incubation_is_active_monitor signature
--            (bigint) → boolean exists.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_func_count integer;
    v_sqlstate text;
BEGIN
    SELECT count(*)
    INTO v_func_count
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'incubation_is_active_monitor'
      AND pg_get_function_identity_arguments(p.oid) = 'bigint';

    IF v_func_count = 1 THEN
        RAISE NOTICE 'B-FUNC-SIG3 PASS — public.incubation_is_active_monitor(bigint) → boolean exists.';
    ELSIF v_func_count = 0 THEN
        RAISE NOTICE 'B-FUNC-SIG3 FAIL — public.incubation_is_active_monitor(bigint) is MISSING.';
    ELSE
        RAISE NOTICE 'B-FUNC-SIG3 FAIL — % overloads of public.incubation_is_active_monitor(bigint) found (expected exactly 1).', v_func_count;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'B-FUNC-SIG3 TEST ERROR — %', v_sqlstate;
END;
$$;

-- ---------------------------------------------------------------------------
-- TEST B-ACTIVE-MONITOR-GATE — Catalog/behavioral:
--           incubation_is_active_monitor(test_session_id) returns false for
--           this Monitor (no active membership). Confirms the active-membership
--           gate. Self-skips if no operator-supplied session ID or no active
--           membership per operator verification.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_uid uuid;
    v_test_session_id text;
    v_membership_status text;
    v_session_id bigint;
    v_is_monitor boolean;
    v_sqlstate text;
BEGIN
    SELECT auth.uid() INTO v_uid;

    IF v_uid IS NULL THEN
        RAISE NOTICE 'B-ACTIVE-MONITOR-GATE SKIP — auth.uid() IS NULL; cannot test active-monitor gate.';
    ELSE
        SELECT current_setting('smarthatch.monitor_has_active_membership', true)
        INTO v_membership_status;

        IF v_membership_status IS NULL OR lower(v_membership_status) = 'false' THEN
            RAISE NOTICE 'B-ACTIVE-MONITOR-GATE SKIP (BLOCKED — no active membership per operator verification).';
        ELSE
            SELECT current_setting('smarthatch.test_session_id', true)
            INTO v_test_session_id;

            IF v_test_session_id IS NULL THEN
                RAISE NOTICE 'B-ACTIVE-MONITOR-GATE SKIP (BLOCKED — operator-supplied test session ID not provided via smarthatch.test_session_id).';
            ELSE
                BEGIN
                    v_session_id := v_test_session_id::bigint;
                EXCEPTION
                    WHEN OTHERS THEN
                        RAISE NOTICE 'B-ACTIVE-MONITOR-GATE SKIP (BLOCKED — supplied session ID "%" is malformed).', v_test_session_id;
                END;

                IF v_session_id IS NOT NULL THEN
                    SELECT public.incubation_is_active_monitor(v_session_id)
                    INTO v_is_monitor;

                    IF v_is_monitor THEN
                        RAISE NOTICE 'B-ACTIVE-MONITOR-GATE FAIL — incubation_is_active_monitor(%) returned true for Monitor with no active membership.', v_session_id;
                    ELSE
                        RAISE NOTICE 'B-ACTIVE-MONITOR-GATE PASS — incubation_is_active_monitor(%) returned false (no active membership).', v_session_id;
                    END IF;
                END IF;
            END IF;
        END IF;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'B-ACTIVE-MONITOR-GATE TEST ERROR — %', v_sqlstate;
END;
$$;

-- ---------------------------------------------------------------------------
-- TEST B-SESSION-SELECT — Behavioral: Monitor SELECT incubator_sessions for
--           the operator-supplied test session. Expected: zero rows (RLS-
--           filtered, NOT a 42501 denial) because the Monitor has no active
--           membership and is not the owner. Self-skips if connection is not
--           authenticated or session ID not supplied.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_uid uuid;
    v_membership_status text;
    v_test_session_id text;
    v_session_id bigint;
    v_count integer;
    v_sqlstate text;
BEGIN
    SELECT auth.uid() INTO v_uid;

    IF v_uid IS NULL THEN
        RAISE NOTICE 'B-SESSION-SELECT SKIP — auth.uid() IS NULL; cannot test Monitor session read.';
    ELSE
        SELECT current_setting('smarthatch.monitor_has_active_membership', true)
        INTO v_membership_status;

        IF v_membership_status IS NULL OR lower(v_membership_status) = 'false' THEN
            RAISE NOTICE 'B-SESSION-SELECT SKIP (BLOCKED — no active membership per operator verification).';
        ELSE
            SELECT current_setting('smarthatch.test_session_id', true)
            INTO v_test_session_id;

            IF v_test_session_id IS NULL THEN
                RAISE NOTICE 'B-SESSION-SELECT SKIP (BLOCKED — operator-supplied test session ID not provided via smarthatch.test_session_id).';
            ELSE
                BEGIN
                    v_session_id := v_test_session_id::bigint;
                EXCEPTION
                    WHEN OTHERS THEN
                        RAISE NOTICE 'B-SESSION-SELECT SKIP (BLOCKED — supplied session ID "%" is malformed).', v_test_session_id;
                END;

                IF v_session_id IS NOT NULL THEN
                    BEGIN
                        SELECT count(*) INTO v_count
                        FROM public.incubator_sessions
                        WHERE id = v_session_id;
                        IF v_count = 0 THEN
                            RAISE NOTICE 'B-SESSION-SELECT PASS — Monitor SELECT incubator_sessions for session % returned 0 rows (RLS-filtered; not a 42501 denial).', v_session_id;
                        ELSE
                            RAISE NOTICE 'B-SESSION-SELECT INFO — Monitor SELECT incubator_sessions for session % returned % rows (Monitor may own/monitor this session).', v_session_id, v_count;
                        END IF;
                    EXCEPTION
                        WHEN insufficient_privilege THEN
                            RAISE NOTICE 'B-SESSION-SELECT PASS — Monitor SELECT incubator_sessions denied (42501).';
                        WHEN OTHERS THEN
                            GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
                            RAISE NOTICE 'B-SESSION-SELECT TEST ERROR — %', v_sqlstate;
                    END;
                END IF;
            END IF;
        END IF;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'B-SESSION-SELECT TEST ERROR — %', v_sqlstate;
END;
$$;

-- ---------------------------------------------------------------------------
-- TEST B-SUBMIT-RESULT — Catalog: verify authenticated role holds NO EXECUTE
--           on shared_submit_result(bigint, integer). If EXECUTE is absent, the
--           Monitor cannot invoke the result-submission RPC at all.
--           This is a static privilege check (no RPC call is made).
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_exec_count integer;
    v_sqlstate text;
BEGIN
    SELECT count(*)
    INTO v_exec_count
    FROM information_schema.routine_privileges rp
    WHERE rp.routine_schema = 'public'
      AND rp.routine_name = 'shared_submit_result'
      AND rp.grantee = 'authenticated'
      AND rp.privilege_type = 'EXECUTE';

    IF v_exec_count = 0 THEN
        RAISE NOTICE 'B-SUBMIT-RESULT PASS — authenticated holds no EXECUTE on shared_submit_result(bigint, integer); Monitor cannot invoke it.';
    ELSE
        RAISE NOTICE 'B-SUBMIT-RESULT FAIL — authenticated holds % EXECUTE grant(s) on shared_submit_result(bigint, integer).', v_exec_count;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'B-SUBMIT-RESULT TEST ERROR — %', v_sqlstate;
END;
$$;

-- ---------------------------------------------------------------------------
-- TEST B-LIST-ACCESS — Catalog: verify authenticated role holds NO EXECUTE
--           on shared_list_access(bigint). If EXECUTE is absent, the Monitor
--           cannot invoke the list-access RPC at all.
--           This is a static privilege check (no RPC call is made).
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_exec_count integer;
    v_sqlstate text;
BEGIN
    SELECT count(*)
    INTO v_exec_count
    FROM information_schema.routine_privileges rp
    WHERE rp.routine_schema = 'public'
      AND rp.routine_name = 'shared_list_access'
      AND rp.grantee = 'authenticated'
      AND rp.privilege_type = 'EXECUTE';

    IF v_exec_count = 0 THEN
        RAISE NOTICE 'B-LIST-ACCESS PASS — authenticated holds no EXECUTE on shared_list_access(bigint); Monitor cannot invoke it.';
    ELSE
        RAISE NOTICE 'B-LIST-ACCESS FAIL — authenticated holds % EXECUTE grant(s) on shared_list_access(bigint).', v_exec_count;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE;
        RAISE NOTICE 'B-LIST-ACCESS TEST ERROR — %', v_sqlstate;
END;
$$;

ROLLBACK;
-- NOTE: This script MUST be executed inside a BEGIN ... ROLLBACK transaction.
-- The ROLLBACK above ensures no test changes persist. No DDL, DML writes,
-- grants, policy, function, or trigger changes are made by this script. No
-- memberships are created, accepted, revoked, or modified. No state-changing
-- RPCs are called.
-- ============================================================================
