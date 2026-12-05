-- ============================================================================
-- SmartHatch DB v1 — MACHINE-CENTRIC SHARED-ACCESS MIGRATION   *** DRAFT ***
-- ============================================================================
-- STATUS: DRAFT — NOT APPROVED FOR EXECUTION. Local review copy only.
-- REVISION (security review, same date): legacy-table TRUNCATE/DELETE ceilings;
--   shared_submit_result row lock + status recheck under lock + approved-result
--   unique backstop; revoke RPC monitor-only target + per-incubator lock;
--   require_owner serializes on the incubators row before counting; accept
--   explicitly rejects anonymous accounts and handles duplicate acceptance;
--   rls_auto_enable now ABORTS the DDL instead of swallowing failures;
--   assign_owner always derives provenance from auth.uid(); claim probe is
--   membership-scoped; pre/post verification aligned (27 pinned functions).
--         (supabase/drafts/ is deliberately outside supabase/migrations/ so
--          no `db push`/`db reset` can ever pick this file up automatically.)
--
-- TARGET — two distinct invocations; the Step-0 guards below apply UNCHANGED
--   to both, and the scratch stack must be built to the production baseline
--   (08 §4 + 09 Option A1) so every guard passes honestly:
--   (A) PROPOSED SCRATCH PATH — PENDING SEPARATE AUTHORIZATION (local stack):
--           supabase db query -f <this file>   (DEFAULT target = LOCAL; no flags —
--           never --local/--remote/--project-ref/--db-url in the scratch path;
--           CLI version + Target-line confirmation: README §Safety guards)
--       No project ref, no hosted target; the local CLI resolves the stack
--       from config.toml (never pass --project-ref in a scratch invocation).
--   (B) FUTURE PRODUCTION INVOCATION — NOT approved, NOT executed; requires
--       separate written authorization + the full README readiness gates:
--           supabase db query --linked --project-ref suopuhgtwyqkpupzvdng -f <this file>
--       Before any such run, re-run `supabase projects list` and confirm the
--       destination row: egg incubator / suopuhgtwyqkpupzvdng / ACTIVE_HEALTHY.
--   NEVER run against smarthatch-test (zbwntspdecngnicllwlw): the Step-0 guards
--   below fail closed there (that project already has incubation_* objects, has
--   no supabase_migrations schema, and has no session id=4 baseline row), so the
--   transaction aborts atomically with zero changes.
--
-- TRANSACTION: the whole file runs in ONE transaction (BEGIN … COMMIT).
--   * Any error, guard failure or unfilled placeholder aborts and rolls back
--     everything automatically (pre-COMMIT rollback = zero manual cleanup).
--   * Every statement used here is transactional PostgreSQL DDL/DML. No
--     non-transactional operations (no CREATE INDEX CONCURRENTLY, no VACUUM,
--     no ALTER TYPE … USING) are used — see README "Transactional analysis".
--   * Out-of-band, NON-transactional prerequisites (backup, restore rehearsal,
--     account creation/e-mail confirmation, Flutter release) are listed in the
--     README and must be complete BEFORE this file is run.
--
-- PLACEHOLDERS (fill before running; the file fails to parse / raises until
-- all three are replaced — nothing is ever guessed or invented):
--   1) {{ REQUIRED INPUT: incubator display name … }}            (Step 2)
--   2) {{ REQUIRED INPUT: verified email account UUID 1 }}       (Step 12)
--   3) {{ REQUIRED INPUT: verified email account UUID 2 }}       (Step 12)
--   The two UUIDs must be DISTINCT, EXIST in auth.users, have
--   email_confirmed_at IS NOT NULL, and is_anonymous = false. Step 12 re-checks
--   all of this and aborts if any condition fails.
--
-- APPROVED DESIGN DECISIONS ENCODED HERE (see README decision log):
--   * one incubators row (id = 1) represents the one physical SmartHatch
--   * sessions belong to the incubator via incubator_id, NOT to a user
--   * roles: owner + monitor ONLY — 'operator' deliberately NOT in v1
--   * owner_user_id = creator provenance only; never an access gate
--   * session id=4 preserved with owner_user_id = NULL; no provenance invented
--   * global incubator_sessions_single_active index is NEVER touched
--   * no test-project rows or test auth users are transferred (none exist here)
--   * legacy permissive policies are dropped in the SAME transaction that
--     creates their replacements (no intermediate open window exists)
-- ============================================================================

BEGIN;

-- ═══════════════════════════════════════════════════════════════════════════
-- STEP 0 — WRONG-PROJECT / WRONG-STATE GUARDS (fail closed, read-only checks)
--   Conditions test the PRODUCTION BASELINE, which a restored scratch (08 §4)
--   shares by design; the failure messages retain their original wording.
-- ═══════════════════════════════════════════════════════════════════════════
DO $guard$
BEGIN
  -- (a) Production marker: the CLI-maintained migration bookkeeping schema
  --     exists on the production project but NOT on smarthatch-test.
  IF to_regnamespace('supabase_migrations') IS NULL THEN
    RAISE EXCEPTION 'GUARD A FAILED: supabase_migrations schema absent -> not the production project. ABORTING (no changes).';
  END IF;

  -- (b) Prior-run / test-project markers: none of our objects may exist yet.
  IF to_regclass('public.incubators') IS NOT NULL
     OR to_regclass('public.incubation_memberships') IS NOT NULL
     OR to_regclass('public.incubation_results') IS NOT NULL THEN
    RAISE EXCEPTION 'GUARD B FAILED: machine-centric objects already present (already applied, or this is the test project). ABORTING.';
  END IF;

  -- (c) Production data baseline (recorded 2026-11-25, read-only inspection):
  --     the one preserved history row must be present exactly as documented.
  IF (SELECT count(*) FROM public.incubator_sessions
       WHERE id = 4 AND status = 'Completed' AND egg_type = 'Chicken'
         AND egg_quantity = 6 AND eggs_hatched = 5) <> 1 THEN
    RAISE EXCEPTION 'GUARD C FAILED: production session id=4 baseline mismatch. STOP: re-baseline with read-only inspection and re-review before changing this guard.';
  END IF;
  IF (SELECT count(*) FROM public.incubator_sessions) < 1
     OR (SELECT count(*) FROM public.incubator_presets) <> 3
     OR (SELECT count(*) FROM public.active_settings) <> 1 THEN
    RAISE EXCEPTION 'GUARD C2 FAILED: row-count baseline mismatch (sessions>=1, presets=3, settings=1 expected). ABORTING.';
  END IF;
  -- Test project holds only 4 auth users; production 65+ (grows over time).
  IF (SELECT count(*) FROM auth.users) < 65 THEN
    RAISE EXCEPTION 'GUARD C3 FAILED: auth.users count below production baseline — this is not the production project. ABORTING.';
  END IF;

  -- (d) The global one-active safeguard must exist, and the test project's
  --     per-owner variant must NOT (approved: never adopt the per-owner index).
  IF NOT EXISTS (SELECT 1 FROM pg_indexes
       WHERE schemaname = 'public' AND indexname = 'incubator_sessions_single_active') THEN
    RAISE EXCEPTION 'GUARD D FAILED: global one-active index missing. ABORTING (it must never be recreated by this script either — it already exists).';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_indexes
       WHERE schemaname = 'public' AND indexname = 'incubator_sessions_single_active_per_owner') THEN
    RAISE EXCEPTION 'GUARD D2 FAILED: per-owner active index present — this does not match the approved design. ABORTING.';
  END IF;

  -- (e) The four legacy permissive session policies must exist so Step 10 can
  --     drop them (their verbatim DDL is also in 02_rollback.sql).
  IF (SELECT count(*) FROM pg_policies
       WHERE schemaname = 'public' AND tablename = 'incubator_sessions'
         AND policyname IN ('Allow all for authenticated users','Anyone can insert sessions',
                            'Anyone can read sessions','Anyone can update sessions')) <> 4 THEN
    RAISE EXCEPTION 'GUARD E FAILED: legacy session policies not as expected. ABORTING.';
  END IF;
END
$guard$;

-- ═══════════════════════════════════════════════════════════════════════════
-- STEP 1 — Auto-RLS helper + event trigger (verbatim from the test project;
--          SECURITY DEFINER with pinned search_path pg_catalog; enables RLS on
--          every future public table so no table can silently ship unprotected)
-- ═══════════════════════════════════════════════════════════════════════════
CREATE OR REPLACE FUNCTION public.rls_auto_enable()
 RETURNS event_trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  cmd record;
  tbl name;
BEGIN
   FOR cmd IN
     SELECT *
     FROM pg_event_trigger_ddl_commands()
     WHERE command_tag IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
       AND object_type IN ('table','partitioned table')
   LOOP
      IF cmd.schema_name IS NOT NULL AND cmd.schema_name IN ('public') AND cmd.schema_name NOT IN ('pg_catalog','information_schema') AND cmd.schema_name NOT LIKE 'pg_toast%' AND cmd.schema_name NOT LIKE 'pg_temp%' THEN
      BEGIN
        SELECT c.relname INTO tbl FROM pg_catalog.pg_class c WHERE c.oid = cmd.objid;
        EXECUTE format('alter table if exists %I.%I enable row level security', cmd.schema_name, tbl);
        RAISE LOG 'rls_auto_enable: enabled RLS on %', cmd.object_identity;
      EXCEPTION
        WHEN OTHERS THEN
          -- SECURITY CORRECTION (review item 5): never swallow a failure.
          -- If RLS cannot be enabled the table must NOT come into existence:
          -- re-raising aborts the triggering CREATE TABLE and its transaction,
          -- so a public table can never silently ship unprotected.
          RAISE EXCEPTION 'rls_auto_enable: FAILED to enable RLS on %: %',
                          cmd.object_identity, SQLERRM;
      END;
      ELSE
        RAISE LOG 'rls_auto_enable: skip % (either system schema or not in enforced list: %.)', cmd.object_identity, cmd.schema_name;
      END IF;
   END LOOP;
END;
$function$;

CREATE EVENT TRIGGER ensure_rls
  ON ddl_command_end
  WHEN TAG IN ('CREATE TABLE','CREATE TABLE AS','SELECT INTO')
  EXECUTE FUNCTION public.rls_auto_enable();

-- ═══════════════════════════════════════════════════════════════════════════
-- STEP 2 — The physical incubator identity (one row, id = 1)
-- ═══════════════════════════════════════════════════════════════════════════
CREATE TABLE public.incubators (
    id         smallint PRIMARY KEY,
    name       text NOT NULL,
    created_at timestamp with time zone NOT NULL DEFAULT now(),
    -- v1 supports exactly ONE physical machine; a second incubator requires a
    -- reviewed migration (this check is the machine-count invariant).
    CONSTRAINT incubators_single_machine CHECK (id = 1)
);
ALTER TABLE public.incubators ENABLE ROW LEVEL SECURITY;  -- explicit, idempotent (event trigger also fires)

DO $seed$
DECLARE
  v_name text := '{{ REQUIRED INPUT: incubator display name — e.g. SmartHatch-01 }}';
BEGIN
  IF v_name LIKE '%{{%' OR length(trim(v_name)) = 0 THEN
    RAISE EXCEPTION 'PLACEHOLDER NOT REPLACED: set the incubator display name in Step 2 before execution.';
  END IF;
  INSERT INTO public.incubators (id, name) VALUES (1, v_name);
END
$seed$;

-- ═══════════════════════════════════════════════════════════════════════════
-- STEP 3 — Sessions: provenance column + incubator association
--   SECURITY NOTES:
--   * owner_user_id is PROVENANCE ONLY (approved decision 6). No policy below
--     ever reads it as an access gate; access is membership-based.
--   * Existing rows (incl. session id=4) keep owner_user_id = NULL forever —
--     the original creator is unknown and will not be invented (decision 7).
--   * The single UPDATE backfills ONLY the brand-new column from NULL to the
--     seed incubator; it modifies no pre-existing value of any existing column.
-- ═══════════════════════════════════════════════════════════════════════════
ALTER TABLE public.incubator_sessions
  ADD COLUMN IF NOT EXISTS owner_user_id uuid;   -- provenance

ALTER TABLE public.incubator_sessions
  ADD CONSTRAINT incubator_sessions_owner_user_id_fkey
  FOREIGN KEY (owner_user_id) REFERENCES auth.users(id);

CREATE INDEX IF NOT EXISTS incubator_sessions_owner_idx
  ON public.incubator_sessions USING btree (owner_user_id);

ALTER TABLE public.incubator_sessions
  ADD COLUMN IF NOT EXISTS incubator_id smallint DEFAULT 1
  REFERENCES public.incubators(id);

-- Explicit backfill (defensive; the DEFAULT already covers fast-path fills):
UPDATE public.incubator_sessions SET incubator_id = 1 WHERE incubator_id IS NULL;

ALTER TABLE public.incubator_sessions ALTER COLUMN incubator_id SET NOT NULL;
ALTER TABLE public.incubator_sessions ALTER COLUMN incubator_id SET DEFAULT 1;

-- ═══════════════════════════════════════════════════════════════════════════
-- STEP 4 — Session integrity constraints (each verified against live data on
--          2026-11-25 before inclusion — see README "compatibility" column)
-- ═══════════════════════════════════════════════════════════════════════════
-- hatched <= set: prod row 5<=6 passes; NULL eggs_hatched passes (=not recorded)
ALTER TABLE public.incubator_sessions
  ADD CONSTRAINT incubator_sessions_hatch_bounds
  CHECK (eggs_hatched >= 0 AND eggs_hatched <= egg_quantity);

-- status vocabulary: only 'Active'/'Completed' exist in both projects today.
-- A typo can no longer dodge the partial unique index by falling off 'Active'.
ALTER TABLE public.incubator_sessions
  ADD CONSTRAINT incubator_sessions_status_valid
  CHECK (status IN ('Active','Completed'));

-- completion cannot precede start. Session timezone is UTC (verified), so the
-- timestamptz vs timestamp comparison is well-defined; prod row passes.
ALTER TABLE public.incubator_sessions
  ADD CONSTRAINT incubator_sessions_end_after_start
  CHECK (end_date IS NULL OR end_date >= start_date);

-- ═══════════════════════════════════════════════════════════════════════════
-- STEP 5 — active_settings singleton (closes documented gap G2 / SEC-04 #51).
--          Existing single row validates the index. The Flutter insert path
--          must handle 23505 on first concurrent write (cutover checklist).
-- ═══════════════════════════════════════════════════════════════════════════
CREATE UNIQUE INDEX active_settings_singleton
  ON public.active_settings ((1));

-- ═══════════════════════════════════════════════════════════════════════════
-- STEP 6 — Audit sequence + the five protected tables (final machine-centric
--          shape). RLS is enabled by the Step-1 event trigger on each CREATE;
--          enabled again explicitly below for idempotent certainty.
--          Deviations from the test schema are marked [DEVIATION] and listed
--          in 07_security_definer_audit.md — none removes a security check.
-- ═══════════════════════════════════════════════════════════════════════════
CREATE SEQUENCE public.incubation_access_audit_id_seq
  AS bigint START WITH 1 INCREMENT BY 1 NO MINVALUE NO MAXVALUE CACHE 1;

CREATE TABLE public.incubation_memberships (
    id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    incubator_id   smallint NOT NULL REFERENCES public.incubators(id),
    invitee_email  text NOT NULL,
    user_id        uuid REFERENCES auth.users(id) ON DELETE SET NULL,
    invited_by     uuid REFERENCES auth.users(id),   -- [DEVIATION] nullable: server-side
                                                         -- provisioning has no inviter
    role           text NOT NULL DEFAULT 'monitor'
                   CONSTRAINT incubation_memberships_role_check
                     CHECK (role IN ('owner','monitor')),   -- v1 roles ONLY: no operator
    status         text NOT NULL DEFAULT 'pending'
                   CONSTRAINT incubation_memberships_status_check
                     CHECK (status IN ('pending','active','revoked','declined','expired')),
    invited_at     timestamp with time zone NOT NULL DEFAULT now(),
    accepted_at    timestamp with time zone,
    expires_at     timestamp with time zone,             -- [DEVIATION] nullable: applies to
                                                         -- PENDING invites; active members
                                                         -- do not silently expire
    revoked_at     timestamp with time zone,
    revoked_by     uuid REFERENCES auth.users(id),
    -- Membership uniqueness per (incubator, user). Pending invitations carry
    -- user_id IS NULL, which PostgreSQL allows to repeat; duplicate *invites*
    -- are blocked by the partial unique index on (incubator, invitee_email)
    -- below — this is the approved pending-invitation handling.
    CONSTRAINT incubation_memberships_incubator_user_uidx UNIQUE (incubator_id, user_id)
);

CREATE TABLE public.incubation_access_audit (
    id             bigint PRIMARY KEY DEFAULT nextval('public.incubation_access_audit_id_seq'::regclass),
    session_id     bigint REFERENCES public.incubator_sessions(id) ON DELETE CASCADE,
    actor_user_id  uuid REFERENCES auth.users(id),
    target_user_id uuid REFERENCES auth.users(id),
    action         text NOT NULL,
    detail         jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at     timestamp with time zone NOT NULL DEFAULT now()
);
ALTER SEQUENCE public.incubation_access_audit_id_seq
  OWNED BY public.incubation_access_audit.id;

CREATE TABLE public.incubation_notifications (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    recipient_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    session_id        bigint REFERENCES public.incubator_sessions(id) ON DELETE CASCADE,
    type              text NOT NULL,
    payload           jsonb NOT NULL DEFAULT '{}'::jsonb,
    action_state      text NOT NULL DEFAULT 'unread'
                      CONSTRAINT incubation_notifications_action_state_check
                        CHECK (action_state IN ('unread','read','actioned','dismissed')),
    dedupe_key        text,
    created_at        timestamp with time zone NOT NULL DEFAULT now()
);

-- Provenance: which account created which session. NO client policy will be
-- attached (approved decision 6 + §7): readable only through SECURITY DEFINER
-- functions. Historical session id=4 intentionally has NO row here.
CREATE TABLE public.incubation_ownership (
    session_id     bigint PRIMARY KEY REFERENCES public.incubator_sessions(id) ON DELETE CASCADE,
    owner_user_id  uuid NOT NULL REFERENCES auth.users(id),
    created_at     timestamp with time zone NOT NULL DEFAULT now()
);

CREATE TABLE public.incubation_results (
    id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    session_id   bigint NOT NULL REFERENCES public.incubator_sessions(id) ON DELETE CASCADE,
    submitted_by uuid NOT NULL REFERENCES auth.users(id),
    eggs_hatched integer NOT NULL
                 CONSTRAINT incubation_results_eggs_hatched_check CHECK (eggs_hatched >= 0),
    status       text NOT NULL DEFAULT 'pending_owner_confirmation'
                 CONSTRAINT incubation_results_status_check
                   CHECK (status IN ('pending_owner_confirmation','approved','returned')),
    submitted_at timestamp with time zone NOT NULL DEFAULT now(),
    reviewed_by  uuid REFERENCES auth.users(id),
    reviewed_at  timestamp with time zone,
    review_note  text
);

ALTER TABLE public.incubation_memberships   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.incubation_access_audit  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.incubation_notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.incubation_ownership     ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.incubation_results       ENABLE ROW LEVEL SECURITY;

-- ═══════════════════════════════════════════════════════════════════════════
-- STEP 7 — Indexes. NOTE: incubator_sessions_single_active_per_owner is
--          deliberately NOT created (approved decision 8). The pre-existing
--          global incubator_sessions_single_active index is untouched.
-- ═══════════════════════════════════════════════════════════════════════════
CREATE UNIQUE INDEX incubation_memberships_open_email_uidx
    ON public.incubation_memberships (incubator_id, invitee_email)
    WHERE status IN ('pending','active');
CREATE INDEX incubation_memberships_incubator_status_idx
    ON public.incubation_memberships (incubator_id, status);
CREATE INDEX incubation_memberships_user_idx
    ON public.incubation_memberships (user_id);

CREATE INDEX incubation_access_audit_session_idx
    ON public.incubation_access_audit (session_id, created_at DESC);

CREATE UNIQUE INDEX incubation_notifications_dedupe_uidx
    ON public.incubation_notifications (recipient_user_id, dedupe_key)
    WHERE dedupe_key IS NOT NULL;
CREATE INDEX incubation_notifications_recipient_idx
    ON public.incubation_notifications (recipient_user_id, created_at DESC);

CREATE UNIQUE INDEX incubation_results_open_uidx
    ON public.incubation_results (session_id)
    WHERE status = 'pending_owner_confirmation';
CREATE INDEX incubation_results_session_idx
    ON public.incubation_results (session_id, submitted_at DESC);

-- CONCURRENCY BACKSTOP (review item 2): at most ONE approved result per session.
-- Combined with the session row lock in shared_submit_result(), a racing
-- duplicate submission can never record a second final result — the unique
-- index rejects it even if application logic regresses.
CREATE UNIQUE INDEX incubation_results_final_uidx
    ON public.incubation_results (session_id)
    WHERE status = 'approved';

-- ═══════════════════════════════════════════════════════════════════════════
-- STEP 8 — Functions. Order matters: SQL-language helpers after their tables,
--          plpgsql RPCs last. Every SECURITY DEFINER function pins search_path.
-- ═══════════════════════════════════════════════════════════════════════════

-- ── Membership predicates (the ONLY things policies consult) ───────────────
-- SECURITY DEFINER: reads incubation_memberships without that table's own RLS
-- (avoids recursive policy evaluation); everything is scoped to auth.uid() —
-- a caller can only ever learn a fact about THEMSELVES.
CREATE OR REPLACE FUNCTION public.incubation_is_incubator_member(p_incubator_id smallint)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
    select exists (
        select 1 from public.incubation_memberships m
        where m.incubator_id = p_incubator_id
          and m.user_id = auth.uid()
          and m.status = 'active'
    );
$function$;

-- ROLE CHECK: owner-only predicate; monitors always get false. This is the
-- single choke point that keeps monitors away from owner-level RPCs.
CREATE OR REPLACE FUNCTION public.incubation_is_incubator_owner(p_incubator_id smallint)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
    select exists (
        select 1 from public.incubation_memberships m
        where m.incubator_id = p_incubator_id
          and m.user_id = auth.uid()
          and m.role = 'owner'
          and m.status = 'active'
    );
$function$;

-- Session -> incubator helpers. SECURITY DEFINER reads incubator_sessions as
-- its owner, so the sessions RLS policies are never re-entered (no recursion).
-- SEMANTIC CHANGE vs the test schema: "owner" now means owner-ROLE MEMBER OF
-- THE SESSION'S INCUBATOR, not creator-of-that-one-row (approved decisions 3/6).
CREATE OR REPLACE FUNCTION public.incubation_is_owner(p_session_id bigint)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
    select exists (
        select 1 from public.incubator_sessions s
        join public.incubation_memberships m
          on m.incubator_id = s.incubator_id
        where s.id = p_session_id
          and m.user_id = auth.uid()
          and m.role = 'owner'
          and m.status = 'active'
    );
$function$;

CREATE OR REPLACE FUNCTION public.incubation_is_member(p_session_id bigint)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
    select exists (
        select 1 from public.incubator_sessions s
        join public.incubation_memberships m
          on m.incubator_id = s.incubator_id
        where s.id = p_session_id
          and m.user_id = auth.uid()
          and m.status = 'active'
    );
$function$;

-- Retained name from the test schema; now = any active member (owner/monitor).
CREATE OR REPLACE FUNCTION public.incubation_can_read(p_session_id bigint)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
    select public.incubation_is_member(p_session_id);
$function$;

-- Retained: active membership with the monitor role (used by future flows and
-- by 04_rls_security_test_plan.md probes; grants: authenticated only).
CREATE OR REPLACE FUNCTION public.incubation_is_active_monitor(p_session_id bigint)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
    select exists (
        select 1 from public.incubator_sessions s
        join public.incubation_memberships m
          on m.incubator_id = s.incubator_id
        where s.id = p_session_id
          and m.user_id = auth.uid()
          and m.role = 'monitor'
          and m.status = 'active'
    );
$function$;

-- Retained verbatim from the test schema (confirmed-email self-identity only;
-- reads auth.users, hence DEFINER; exposes nothing but the caller's own row).
CREATE OR REPLACE FUNCTION public.incubation_current_verified_email()
 RETURNS text LANGUAGE sql STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
    select lower(trim(u.email))
    from auth.users u
    where u.id = auth.uid()
      and u.email is not null
      and u.email_confirmed_at is not null;
$function$;

-- Provenance lookup. SECURITY CORRECTION (review item 7): scoped to the
-- caller's authorized incubator — an authenticated non-member (or anyone probing
-- out-of-scope session ids) always gets FALSE, so the function is no longer an
-- existence oracle outside the caller's scope. Retained for future claim flows.
CREATE OR REPLACE FUNCTION public.incubation_session_is_claimed(p_session_id bigint)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
    select exists (
        select 1
        from public.incubation_ownership o
        join public.incubator_sessions s on s.id = o.session_id
        where o.session_id = p_session_id
          and exists (
              select 1 from public.incubation_memberships m
               where m.incubator_id = s.incubator_id
                 and m.user_id = auth.uid()
                 and m.status = 'active'
          )
    );
$function$;

-- Summary projection for RPC responses. NOT SECURITY DEFINER (returns only
-- what the caller was already authorized to read upstream).
CREATE OR REPLACE FUNCTION public.incubation_membership_summary(p_membership public.incubation_memberships)
 RETURNS jsonb LANGUAGE sql STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
    select jsonb_build_object(
        'id', p_membership.id, 'incubator_id', p_membership.incubator_id,
        'invitee_email', p_membership.invitee_email, 'role', p_membership.role,
        'status', p_membership.status, 'invited_at', p_membership.invited_at,
        'accepted_at', p_membership.accepted_at, 'expires_at', p_membership.expires_at,
        'revoked_at', p_membership.revoked_at
    );
$function$;

-- ── Internal writers (EXECUTE restricted to postgres/service_role) ─────────
CREATE OR REPLACE FUNCTION public.incubation_emit_notification(p_recipient_user_id uuid, p_session_id bigint, p_type text, p_payload jsonb, p_dedupe_key text)
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
    if p_recipient_user_id is null then return; end if;
    insert into public.incubation_notifications
        (recipient_user_id, session_id, type, payload, dedupe_key)
    values (p_recipient_user_id, p_session_id, p_type, coalesce(p_payload,'{}'::jsonb), p_dedupe_key)
    on conflict do nothing;
end;
$function$;

CREATE OR REPLACE FUNCTION public.incubation_write_audit(p_session_id bigint, p_action text, p_target_user_id uuid, p_detail jsonb)
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
    -- session_id is nullable: incubator-level actions (invite/revoke) log with
    -- NULL session and carry incubator_id inside detail jsonb.
    insert into public.incubation_access_audit
        (session_id, actor_user_id, action, target_user_id, detail)
    values (p_session_id, auth.uid(), p_action, p_target_user_id, coalesce(p_detail,'{}'::jsonb));
end;
$function$;

-- ── Session provenance triggers (stamp ONLY; never an access gate) ─────────
CREATE OR REPLACE FUNCTION public.incubation_sessions_assign_owner()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
    -- SECURITY CORRECTION (review item 6): provenance is ALWAYS derived from
    -- the authenticated caller. Any owner_user_id supplied by a client is
    -- overwritten, so an insert can never claim another user as its creator.
    -- With no caller (service path) the provenance stays NULL rather than
    -- being fabricated; historical NULL creators are never touched (the
    -- lock_owner trigger forbids any later change).
    if auth.uid() is not null then
        new.owner_user_id := auth.uid();
    else
        new.owner_user_id := null;
    end if;
    return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.incubation_sessions_register_owner()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
    if new.owner_user_id is not null then
        insert into public.incubation_ownership (session_id, owner_user_id)
        values (new.id, new.owner_user_id)
        on conflict (session_id) do nothing;
    end if;
    return new;
end;
$function$;

-- HARDENED vs test schema: also locks incubator_id (a batch's machine
-- association must never be rewritten by a client UPDATE) and pins search_path.
CREATE OR REPLACE FUNCTION public.incubator_sessions_lock_owner()
 RETURNS trigger LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if new.owner_user_id is distinct from old.owner_user_id then
    raise exception 'owner_user_id cannot be changed';
  end if;
  if new.incubator_id is distinct from old.incubator_id then
    raise exception 'incubator_id cannot be changed';
  end if;
  return new;
end;
$function$;

-- ── Membership triggers ────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.incubation_memberships_normalize_email()
 RETURNS trigger LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
    if new.invitee_email is not null then
        new.invitee_email := lower(trim(new.invitee_email));
    end if;
    return new;
end;
$function$;

-- Open-invite cap (5) per incubator, serialized on the incubators row.
CREATE OR REPLACE FUNCTION public.incubation_memberships_enforce_limit()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
    v_open_count integer;
begin
    if new.status is null or new.status not in ('pending','active') then
        return new;
    end if;
    perform 1 from public.incubators i where i.id = new.incubator_id for update;
    select count(*) into v_open_count
      from public.incubation_memberships m
     where m.incubator_id = new.incubator_id
       and m.status in ('pending','active')
       and m.id <> new.id;
    if v_open_count >= 5 then
        raise exception 'monitor_limit_reached';
    end if;
    return new;
end;
$function$;

-- SAFETY NET (approved §4): the incubator may never be left without an active
-- owner. Fires after any membership change; blocks revoking/deleting/demoting
-- the LAST active owner — owner replacement must always add-then-revoke.
CREATE OR REPLACE FUNCTION public.incubation_memberships_require_owner()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
    v_incubator smallint;
    v_count integer;
begin
    v_incubator := coalesce(new.incubator_id, old.incubator_id);
    -- SECURITY CORRECTION (review item 3): SERIALIZE this incubator's membership
    -- changes BEFORE counting. Without this lock two concurrent revokes of the
    -- two owners could each observe the other's owner as still active (MVCC)
    -- and both succeed, leaving zero owners. Locking the incubators row forces
    -- the second transaction to wait and re-count against committed state.
    perform 1 from public.incubators i where i.id = v_incubator for update;
    select count(*) into v_count
      from public.incubation_memberships m
     where m.incubator_id = v_incubator
       and m.role = 'owner' and m.status = 'active';
    if v_count = 0 then
        raise exception 'owner_count_required: refusing to leave incubator % without an active owner', v_incubator;
    end if;
    return coalesce(new, old);
end;
$function$;

-- ── Result approval trigger (SECURITY DEFINER by design: completing a batch
--    from an approved result must work for the definer path regardless of the
--    caller's row privileges; authorization was already checked in the RPC) ──
CREATE OR REPLACE FUNCTION public.incubation_results_apply_approval()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
    if new.status <> 'approved' then return new; end if;
    if tg_op = 'UPDATE' and old.status = 'approved' then return new; end if;
    update public.incubator_sessions
       set status = 'Completed',
           end_date = coalesce(end_date, now()),
           eggs_hatched = new.eggs_hatched
     where id = new.session_id and status in ('Active','Completed');
    return new;
end;
$function$;

-- ═══════════════════════════════════════════════════════════════════════════
-- STEP 8b — Client-callable RPCs (SECURITY DEFINER; every owner-level RPC is
--           guarded by incubation_is_incubator_owner / incubation_is_owner,
--           which require role='owner' AND status='active' — a monitor calling
--           them directly receives 'not_authorized'. Revoked/expired members
--           fail every predicate because only status='active' matches.)
-- ═══════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION public.shared_invite_monitor(p_incubator_id smallint, p_email text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
    v_uid        uuid := auth.uid();
    v_email      text;
    v_user_id    uuid;
    v_existing   public.incubation_memberships%rowtype;
    v_membership public.incubation_memberships%rowtype;
    v_open_count integer;
begin
    if v_uid is null then raise exception 'not_authorized'; end if;
    -- OWNER-ROLE GUARD (monitor -> not_authorized)
    if not public.incubation_is_incubator_owner(p_incubator_id) then
        raise exception 'not_authorized';
    end if;
    v_email := lower(trim(coalesce(p_email,'')));
    if v_email = '' or v_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' then
        raise exception 'invalid_email';
    end if;
    -- lazy expiry frees email/limit slots
    update public.incubation_memberships set status = 'expired'
     where incubator_id = p_incubator_id and status = 'pending'
       and expires_at is not null and expires_at <= now();
    select * into v_existing from public.incubation_memberships m
     where m.incubator_id = p_incubator_id and m.invitee_email = v_email
       and m.status in ('pending','active') limit 1;
    if found then
        return jsonb_build_object('status', v_existing.status, 'deduplicated', true,
                                  'membership', public.incubation_membership_summary(v_existing));
    end if;
    select count(*) into v_open_count from public.incubation_memberships m
     where m.incubator_id = p_incubator_id and m.status in ('pending','active');
    if v_open_count >= 5 then raise exception 'monitor_limit_reached'; end if;
    -- link an existing VERIFIED account when the email already belongs to one
    select u.id into v_user_id from auth.users u
     where lower(trim(u.email)) = v_email and u.email_confirmed_at is not null limit 1;
    begin
        insert into public.incubation_memberships
            (incubator_id, invitee_email, user_id, role, status, invited_by, expires_at)
        values (p_incubator_id, v_email, v_user_id, 'monitor', 'pending', v_uid,
                now() + interval '7 days')
        returning * into v_membership;
    exception when unique_violation then
        select * into v_existing from public.incubation_memberships m
         where m.incubator_id = p_incubator_id and m.invitee_email = v_email
           and m.status in ('pending','active') limit 1;
        if found then
            return jsonb_build_object('status', v_existing.status, 'deduplicated', true,
                                      'membership', public.incubation_membership_summary(v_existing));
        end if;
        raise;
    end;
    perform public.incubation_write_audit(null, 'invite', v_membership.user_id,
        jsonb_build_object('incubator_id', p_incubator_id,
                           'membership_id', v_membership.id, 'invitee_email', v_email));
    if v_membership.user_id is not null then
        perform public.incubation_emit_notification(v_membership.user_id, null, 'invitation',
            jsonb_build_object('membership_id', v_membership.id, 'incubator_id', p_incubator_id),
            'invitation:' || v_membership.id::text);
    end if;
    return jsonb_build_object('status','pending','membership',
                              public.incubation_membership_summary(v_membership));
end;
$function$;

CREATE OR REPLACE FUNCTION public.shared_revoke_monitor(p_membership_id uuid)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
    v_uid        uuid := auth.uid();
    v_membership public.incubation_memberships%rowtype;
begin
    if v_uid is null then raise exception 'not_authorized'; end if;
    select * into v_membership from public.incubation_memberships m
     where m.id = p_membership_id for update;
    if not found then raise exception 'not_found'; end if;
    -- OWNER-ROLE GUARD on the membership's incubator (monitor -> not_authorized)
    if not public.incubation_is_incubator_owner(v_membership.incubator_id) then
        raise exception 'not_authorized';
    end if;
    -- MONITOR-ONLY TARGET (review item 3): this RPC can never revoke an owner
    -- (or any other role) — owner membership changes are server-side
    -- provisioning decisions only; the require-owner trigger stays the backstop
    -- for direct SQL paths.
    if v_membership.role <> 'monitor' then
        raise exception 'invalid_target';
    end if;
    -- SERIALIZE membership changes for this incubator before any state change,
    -- so the require-owner counting trigger below runs against committed state.
    perform 1 from public.incubators i where i.id = v_membership.incubator_id for update;
    if v_membership.status = 'revoked' then
        return jsonb_build_object('status','already_revoked',
                                  'membership', public.incubation_membership_summary(v_membership));
    end if;
    if v_membership.status not in ('pending','active') then raise exception 'invalid_state'; end if;
    update public.incubation_memberships
       set status = 'revoked', revoked_at = now(), revoked_by = v_uid
     where id = p_membership_id returning * into v_membership;
    -- NOTE: revoking the LAST active owner is refused by the require-owner
    -- trigger above (owner_count_required) — add-then-revoke is mandatory.
    perform public.incubation_write_audit(null, 'revoke', v_membership.user_id,
        jsonb_build_object('incubator_id', v_membership.incubator_id,
                           'membership_id', v_membership.id,
                           'invitee_email', v_membership.invitee_email));
    if v_membership.user_id is not null then
        perform public.incubation_emit_notification(v_membership.user_id, null, 'access_revoked',
            jsonb_build_object('membership_id', v_membership.id,
                               'incubator_id', v_membership.incubator_id),
            'access_revoked:' || v_membership.id::text);
    end if;
    return jsonb_build_object('status','revoked',
                              'membership', public.incubation_membership_summary(v_membership));
end;
$function$;

CREATE OR REPLACE FUNCTION public.shared_accept_invitation(p_membership_id uuid)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
    v_uid              uuid := auth.uid();
    v_email            text;
    v_email_confirmed  timestamptz;
    v_membership       public.incubation_memberships%rowtype;
    v_other_open_count integer;
    v_owner            record;
    v_anon             boolean;
begin
    if v_uid is null then raise exception 'not_authorized'; end if;
    select u.email, u.email_confirmed_at, u.is_anonymous
      into v_email, v_email_confirmed, v_anon
      from auth.users u where u.id = v_uid;
    if v_email is null then raise exception 'not_authorized'; end if;
    -- NON-ANONYMOUS GUARD (review item 4): identical identity rule as owner
    -- provisioning (Step 12). An anonymous account is rejected explicitly,
    -- before any e-mail logic, with its own error for unambiguous testing.
    if v_anon then
        raise exception 'anonymous_account_not_allowed';
    end if;
    -- CONFIRMED-EMAIL GUARD: unverified accounts can never activate
    if v_email_confirmed is null then raise exception 'email_not_verified'; end if;
    select * into v_membership from public.incubation_memberships m
     where m.id = p_membership_id for update;
    if not found then raise exception 'not_found'; end if;
    if v_membership.status = 'active' then
        if v_membership.user_id = v_uid then
            return jsonb_build_object('status','active',
                                      'membership', public.incubation_membership_summary(v_membership));
        end if;
        raise exception 'not_authorized';
    end if;
    if lower(trim(v_email)) <> v_membership.invitee_email then raise exception 'not_authorized'; end if;
    if v_membership.user_id is not null and v_membership.user_id <> v_uid then
        raise exception 'not_authorized';
    end if;
    if v_membership.status = 'expired'
       or (v_membership.status = 'pending' and v_membership.expires_at is not null
           and v_membership.expires_at <= now()) then
        raise exception 'invitation_expired';
    end if;
    if v_membership.status <> 'pending' then raise exception 'not_authorized'; end if;
    select count(*) into v_other_open_count from public.incubation_memberships m
     where m.incubator_id = v_membership.incubator_id
       and m.status in ('pending','active') and m.id <> v_membership.id;
    if v_other_open_count >= 5 then raise exception 'monitor_limit_reached'; end if;
    -- SAFE DUPLICATE HANDLING (review item 13): if this account already holds
    -- an active membership for this incubator ((incubator_id,user_id) unique),
    -- refuse with a clean domain error instead of surfacing a raw 23505.
    begin
        update public.incubation_memberships
           set status = 'active', user_id = v_uid, accepted_at = now()
         where id = p_membership_id returning * into v_membership;
    exception when unique_violation then
        raise exception 'membership_conflict';
    end;
    perform public.incubation_write_audit(null, 'accept', v_uid,
        jsonb_build_object('incubator_id', v_membership.incubator_id,
                           'membership_id', v_membership.id,
                           'invitee_email', v_membership.invitee_email));
    for v_owner in
        select user_id from public.incubation_memberships
         where incubator_id = v_membership.incubator_id
           and role = 'owner' and status = 'active' and user_id is not null
    loop
        perform public.incubation_emit_notification(v_owner.user_id, null, 'invitation_accepted',
            jsonb_build_object('membership_id', v_membership.id,
                               'incubator_id', v_membership.incubator_id, 'user_id', v_uid),
            'invitation_accepted:' || v_membership.id::text);
    end loop;
    return jsonb_build_object('status','active',
                              'membership', public.incubation_membership_summary(v_membership));
end;
$function$;

CREATE OR REPLACE FUNCTION public.shared_list_access(p_incubator_id smallint)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
    v_uid        uuid := auth.uid();
    v_is_owner   boolean;
    v_open_count integer;
    v_members    jsonb;
begin
    if v_uid is null then raise exception 'not_authorized'; end if;
    -- ANY ACTIVE MEMBER may list access; e-mail addresses are masked for
    -- non-owners (monitors see x***@domain) — privacy preserved.
    if not public.incubation_is_incubator_member(p_incubator_id) then
        raise exception 'not_authorized';
    end if;
    v_is_owner := public.incubation_is_incubator_owner(p_incubator_id);
    select count(*) into v_open_count from public.incubation_memberships m
     where m.incubator_id = p_incubator_id and m.status in ('pending','active');
    select coalesce(jsonb_agg(
               public.incubation_membership_summary(m)
               || jsonb_build_object('invitee_email',
                      case when v_is_owner then m.invitee_email
                           else left(split_part(m.invitee_email,'@',1),1) || '***@'
                                || split_part(m.invitee_email,'@',2) end)
               order by m.invited_at), '[]'::jsonb)
    into v_members
    from public.incubation_memberships m
    where m.incubator_id = p_incubator_id;
    return jsonb_build_object('incubator_id', p_incubator_id, 'is_owner', v_is_owner,
                              'member_limit', 5, 'member_count', v_open_count,
                              'members', v_members);
end;
$function$;

-- MONITOR PATH REMOVED (approved §2: monitors are read-only) + QUANTITY BOUND
-- (approved §6): the test schema let monitors submit provisional results and
-- never compared against egg_quantity. Both corrected here.
CREATE OR REPLACE FUNCTION public.shared_submit_result(p_session_id bigint, p_eggs_hatched integer)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
    v_uid           uuid := auth.uid();
    v_owner_user_id uuid;
    v_session       public.incubator_sessions%rowtype;
    v_result        public.incubation_results%rowtype;
begin
    if v_uid is null then raise exception 'not_authorized'; end if;
    if p_eggs_hatched is null or p_eggs_hatched < 0 then raise exception 'invalid_quantity'; end if;
    -- OWNER-ROLE GUARD first: non-members/non-owners get not_authorized and
    -- learn nothing about whether the session exists (no existence oracle).
    if not public.incubation_is_owner(p_session_id) then raise exception 'not_authorized'; end if;
    -- CONCURRENCY (review item 2): lock the session row FIRST so concurrent
    -- submissions/completions for the same batch serialize on this lock, then
    -- run every state check against the freshly locked (committed) row.
    select * into v_session from public.incubator_sessions s
     where s.id = p_session_id for update;
    if not found then raise exception 'not_found'; end if;
    -- QUANTITY BOUND re-checked under the lock: hatched <= original manifest
    if p_eggs_hatched > v_session.egg_quantity then raise exception 'invalid_quantity'; end if;
    -- STATUS RECHECK under the lock: the submission that LOSES the race sees
    -- status = 'Completed' here and fails cleanly — no conflicting results.
    if v_session.status <> 'Active' then raise exception 'invalid_state'; end if;
    -- Duplicate guard #1 (under the lock): one open result at a time.
    -- Duplicate guard #2 = incubation_results_final_uidx (Step 7): at most one
    -- APPROVED result per session, enforced by the database itself.
    if exists (select 1 from public.incubation_results r
                where r.session_id = p_session_id
                  and r.status = 'pending_owner_confirmation') then
        raise exception 'open_result_exists';
    end if;
    select o.owner_user_id into v_owner_user_id from public.incubation_ownership o
     where o.session_id = p_session_id;
    -- Owner-recorded result: final immediately (no self-approval loop)
    insert into public.incubation_results (session_id, submitted_by, eggs_hatched, status, reviewed_by, reviewed_at)
    values (p_session_id, v_uid, p_eggs_hatched, 'approved', v_uid, now())
    returning * into v_result;
    update public.incubator_sessions
       set status = 'Completed', end_date = coalesce(end_date, now()), eggs_hatched = p_eggs_hatched
     where id = p_session_id and status = 'Active';
    perform public.incubation_write_audit(p_session_id, 'submit', v_owner_user_id,
        jsonb_build_object('result_id', v_result.id, 'eggs_hatched', p_eggs_hatched, 'final', true));
    perform public.incubation_write_audit(p_session_id, 'approve', v_uid,
        jsonb_build_object('result_id', v_result.id, 'eggs_hatched', p_eggs_hatched, 'self_approved', true));
    return jsonb_build_object('status','approved','result', to_jsonb(v_result));
end;
$function$;

CREATE OR REPLACE FUNCTION public.shared_review_result(p_result_id uuid, p_approve boolean, p_note text DEFAULT NULL::text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
    v_uid    uuid := auth.uid();
    v_result public.incubation_results%rowtype;
begin
    if v_uid is null then raise exception 'not_authorized'; end if;
    if p_approve is null then raise exception 'invalid_state'; end if;
    -- CONCURRENCY NOTE (review item 2): shared_submit_result locks the SESSION
    -- row first; this function locks the RESULT row first and only then updates
    -- the session. submit_result never locks result rows, so no lock cycle can
    -- form — a submit racing this review sees the still-pending row and fails
    -- with open_result_exists, or (after commit) with invalid_state.
    select * into v_result from public.incubation_results r where r.id = p_result_id for update;
    if not found then raise exception 'not_found'; end if;
    -- OWNER-ROLE GUARD (monitor -> not_authorized)
    if not public.incubation_is_owner(v_result.session_id) then raise exception 'not_authorized'; end if;
    if v_result.status <> 'pending_owner_confirmation' then raise exception 'invalid_state'; end if;
    if p_approve then
        update public.incubation_results
           set status = 'approved', reviewed_by = v_uid, reviewed_at = now(), review_note = p_note
         where id = p_result_id returning * into v_result;
        update public.incubator_sessions
           set status = 'Completed', end_date = coalesce(end_date, now()), eggs_hatched = v_result.eggs_hatched
         where id = v_result.session_id and status = 'Active';
        perform public.incubation_write_audit(v_result.session_id, 'approve', v_result.submitted_by,
            jsonb_build_object('result_id', v_result.id, 'eggs_hatched', v_result.eggs_hatched,
                               'review_note', p_note));
        update public.incubation_notifications set action_state = 'actioned'
         where recipient_user_id = v_uid
           and dedupe_key = 'result_pending:' || v_result.id::text
           and action_state <> 'actioned';
        if v_result.submitted_by <> v_uid then
            perform public.incubation_emit_notification(v_result.submitted_by, v_result.session_id,
                'result_approved',
                jsonb_build_object('result_id', v_result.id, 'session_id', v_result.session_id,
                                   'eggs_hatched', v_result.eggs_hatched),
                'result_approved:' || v_result.id::text);
        end if;
        return jsonb_build_object('status','approved','result', to_jsonb(v_result));
    end if;
    update public.incubation_results
       set status = 'returned', reviewed_by = v_uid, reviewed_at = now(), review_note = p_note
     where id = p_result_id returning * into v_result;
    perform public.incubation_write_audit(v_result.session_id, 'return', v_result.submitted_by,
        jsonb_build_object('result_id', v_result.id, 'eggs_hatched', v_result.eggs_hatched,
                           'review_note', p_note));
    update public.incubation_notifications set action_state = 'actioned'
     where recipient_user_id = v_uid
       and dedupe_key = 'result_pending:' || v_result.id::text
       and action_state <> 'actioned';
    if v_result.submitted_by <> v_uid then
        perform public.incubation_emit_notification(v_result.submitted_by, v_result.session_id,
            'result_returned',
            jsonb_build_object('result_id', v_result.id, 'session_id', v_result.session_id),
            'result_returned:' || v_result.id::text);
    end if;
    return jsonb_build_object('status','returned','result', to_jsonb(v_result));
end;
$function$;

-- Retained from the test schema: recipient-scoped, no membership re-check
-- (approved §7: notifications are recipient-scoped; revoked members keep
-- visibility of their own history — logged as accepted decision D-NOTIF).
CREATE OR REPLACE FUNCTION public.shared_list_notifications(p_limit integer DEFAULT 50)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
    v_uid    uuid := auth.uid();
    v_limit  integer;
    v_items  jsonb;
    v_unread integer;
begin
    if v_uid is null then raise exception 'not_authorized'; end if;
    v_limit := least(greatest(coalesce(p_limit,50),1),200);
    select coalesce(jsonb_agg(jsonb_build_object(
               'id', n.id, 'session_id', n.session_id, 'type', n.type,
               'payload', n.payload, 'action_state', n.action_state,
               'created_at', n.created_at) order by n.created_at desc), '[]'::jsonb)
    into v_items
    from (select * from public.incubation_notifications
           where recipient_user_id = v_uid order by created_at desc limit v_limit) n;
    select count(*) into v_unread from public.incubation_notifications
     where recipient_user_id = v_uid and action_state = 'unread';
    return jsonb_build_object('notifications', v_items, 'unread_count', v_unread);
end;
$function$;

CREATE OR REPLACE FUNCTION public.shared_mark_notification(p_notification_id uuid, p_state text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
    v_uid          uuid := auth.uid();
    v_notification public.incubation_notifications%rowtype;
begin
    if v_uid is null then raise exception 'not_authorized'; end if;
    if p_state is null or p_state not in ('unread','read','actioned','dismissed') then
        raise exception 'invalid_state';
    end if;
    -- RECIPIENT GUARD: only the recipient's own row can be updated
    update public.incubation_notifications
       set action_state = p_state
     where id = p_notification_id and recipient_user_id = v_uid
     returning * into v_notification;
    if not found then raise exception 'not_found'; end if;
    return to_jsonb(v_notification);
end;
$function$;

-- ═══════════════════════════════════════════════════════════════════════════
-- STEP 9 — Triggers
-- ═══════════════════════════════════════════════════════════════════════════
CREATE TRIGGER incubation_memberships_normalize_email_trg
 BEFORE INSERT OR UPDATE ON public.incubation_memberships
 FOR EACH ROW EXECUTE FUNCTION public.incubation_memberships_normalize_email();

CREATE TRIGGER incubation_memberships_enforce_limit_trg
 BEFORE INSERT OR UPDATE ON public.incubation_memberships
 FOR EACH ROW EXECUTE FUNCTION public.incubation_memberships_enforce_limit();

CREATE TRIGGER incubation_memberships_require_owner_trg
 AFTER INSERT OR UPDATE OR DELETE ON public.incubation_memberships
 FOR EACH ROW EXECUTE FUNCTION public.incubation_memberships_require_owner();

CREATE TRIGGER incubation_sessions_assign_owner_trg
 BEFORE INSERT ON public.incubator_sessions
 FOR EACH ROW EXECUTE FUNCTION public.incubation_sessions_assign_owner();

CREATE TRIGGER incubation_sessions_register_owner_trg
 AFTER INSERT ON public.incubator_sessions
 FOR EACH ROW EXECUTE FUNCTION public.incubation_sessions_register_owner();

CREATE TRIGGER incubator_sessions_lock_owner_trg
 BEFORE UPDATE ON public.incubator_sessions
 FOR EACH ROW EXECUTE FUNCTION public.incubator_sessions_lock_owner();

CREATE TRIGGER incubation_results_apply_approval_trg
 AFTER INSERT OR UPDATE ON public.incubation_results
 FOR EACH ROW EXECUTE FUNCTION public.incubation_results_apply_approval();

-- ═══════════════════════════════════════════════════════════════════════════
-- STEP 10 — RLS POLICY CUTOVER (14 create + 13 drop, ATOMIC — one transaction,
--           so no observable state exists where either the old permissive or
--           the new scoped policies are missing/applied alone).
--           Permissive policies OR together: creating the new ones BEFORE
--           dropping the old ones would keep the table OPEN until the drop —
--           which is exactly why both happen here before COMMIT.
-- ═══════════════════════════════════════════════════════════════════════════

-- ── 10a. Create the approved scoped policies ───────────────────────────────
CREATE POLICY incubators_select_members ON public.incubators
  FOR SELECT TO authenticated
  USING (incubation_is_incubator_member(id));

CREATE POLICY incubator_sessions_select_member ON public.incubator_sessions
  FOR SELECT TO authenticated
  USING (incubation_is_incubator_member(incubator_id));   -- shared view (req 2/3)

CREATE POLICY incubator_sessions_insert_owner ON public.incubator_sessions
  FOR INSERT TO authenticated
  WITH CHECK (incubation_is_incubator_owner(incubator_id));  -- owners start batches

CREATE POLICY incubator_sessions_update_owner ON public.incubator_sessions
  FOR UPDATE TO authenticated
  USING (incubation_is_incubator_owner(incubator_id))
  WITH CHECK (incubation_is_incubator_owner(incubator_id)); -- owners finish/manage
-- NO DELETE POLICY: no client may delete sessions (history is lifecycle data).

CREATE POLICY incubation_memberships_select_owner ON public.incubation_memberships
  FOR SELECT TO authenticated
  USING (incubation_is_incubator_owner(incubator_id));      -- owners administer

CREATE POLICY incubation_memberships_select_self ON public.incubation_memberships
  FOR SELECT TO authenticated
  USING (user_id = auth.uid()
         OR (invitee_email = incubation_current_verified_email()
             AND incubation_current_verified_email() IS NOT NULL));
-- monitors see their own membership; invitees see their own pending invite.
-- NO write policies: membership writes only via the secured RPCs above.

CREATE POLICY incubation_access_audit_select_owner ON public.incubation_access_audit
  FOR SELECT TO authenticated
  USING (incubation_is_incubator_owner(1));                 -- owner-only audit read
-- NO write policies: audit rows only via SECURITY DEFINER internals.

CREATE POLICY incubation_notifications_select_recipient ON public.incubation_notifications
  FOR SELECT TO authenticated
  USING (recipient_user_id = auth.uid());                   -- recipient-scoped

CREATE POLICY incubation_results_select_member ON public.incubation_results
  FOR SELECT TO authenticated
  USING (incubation_can_read(session_id));                  -- members read results
-- NO write policies: results written only via secured RPCs.

CREATE POLICY active_settings_select_members ON public.active_settings
  FOR SELECT TO authenticated
  USING (incubation_is_incubator_member(1));                -- members read settings

CREATE POLICY active_settings_insert_owner ON public.active_settings
  FOR INSERT TO authenticated
  WITH CHECK (incubation_is_incubator_owner(1));            -- owners write settings

CREATE POLICY active_settings_update_owner ON public.active_settings
  FOR UPDATE TO authenticated
  USING (incubation_is_incubator_owner(1))
  WITH CHECK (incubation_is_incubator_owner(1));
-- NO DELETE POLICY on settings.

CREATE POLICY sensor_readings_select_members ON public.sensor_readings
  FOR SELECT TO authenticated
  USING (incubation_is_incubator_member(1));
-- NO INSERT/UPDATE/DELETE: sensor writes go through the trusted bridge/service
-- path only (approved §7). The bridge must use service_role.

CREATE POLICY incubator_presets_select_members ON public.incubator_presets
  FOR SELECT TO authenticated
  USING (incubation_is_incubator_member(1));
-- [DECISION D-PRESETS] member-only implemented (no pre-auth caller exists in
-- lib/: getPresets is used only by species/setup/history screens, all behind
-- the AuthGate). FALLBACK if the team prefers public reference data — comment
-- out the DROP of "Anyone can read presets" below and comment out this policy:
--     CREATE POLICY "Anyone can read presets" ON public.incubator_presets
--       FOR SELECT TO public USING (true);

-- ── 10b. Drop the legacy permissive policies (verbatim DDL preserved in
--          02_rollback.sql so they can be restored exactly) ──────────────────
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

-- ═══════════════════════════════════════════════════════════════════════════
-- STEP 11 — Grants / ACLs (defense in depth: RLS is the gate; grants are the
--           ceiling. Default ACLs on creation grant anon+authenticated FULL
--           rights, so every new object is explicitly narrowed here to the
--           approved matrix in 07_security_definer_audit.md.)
-- ═══════════════════════════════════════════════════════════════════════════

-- Tables: anon gets NOTHING anywhere; authenticated per approved matrix.
REVOKE ALL ON TABLE public.incubators             FROM anon, authenticated;
GRANT SELECT ON TABLE public.incubators           TO authenticated;

REVOKE ALL ON TABLE public.incubation_memberships FROM anon, authenticated;
GRANT SELECT ON TABLE public.incubation_memberships TO authenticated;   -- writes = RPC only

REVOKE ALL ON TABLE public.incubation_access_audit FROM anon, authenticated;
GRANT SELECT ON TABLE public.incubation_access_audit TO authenticated; -- reads via owner policy

REVOKE ALL ON TABLE public.incubation_notifications FROM anon, authenticated;
GRANT SELECT ON TABLE public.incubation_notifications TO authenticated;-- writes = RPC only

REVOKE ALL ON TABLE public.incubation_ownership FROM anon, authenticated;
-- no grants: provenance is internal (definer functions only)

REVOKE ALL ON TABLE public.incubation_results FROM anon, authenticated;
GRANT SELECT ON TABLE public.incubation_results TO authenticated;      -- writes = RPC only

-- Legacy tables: sensor client writes DENIED at grant level too (approved §7).
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON TABLE public.sensor_readings FROM anon, authenticated;
GRANT SELECT ON TABLE public.sensor_readings TO authenticated;   -- members only (anon has no policy)

-- ═══════════════════════════════════════════════════════════════════════════
-- STEP 11b — LEGACY-TABLE CLIENT CEILINGS (security review items 1 + 2)
--   RLS does NOT apply to TRUNCATE, and grants remain the ceiling even where
--   RLS denies row access — so client roles must not HOLD these privileges on
--   ANY existing table: incubator_sessions, active_settings, incubator_presets,
--   sensor_readings. MAINTAIN (PG17 VACUUM/ANALYZE-class rights) is revoked
--   with them so the post-migration client grant equals the approved matrix
--   exactly; Mode B restores the full original set explicitly (02 B1f/B3).
-- ═══════════════════════════════════════════════════════════════════════════
REVOKE MAINTAIN, TRUNCATE, REFERENCES, TRIGGER ON TABLE public.incubator_sessions FROM anon, authenticated;
REVOKE MAINTAIN, TRUNCATE, REFERENCES, TRIGGER ON TABLE public.active_settings    FROM anon, authenticated;
REVOKE MAINTAIN, TRUNCATE, REFERENCES, TRIGGER ON TABLE public.incubator_presets  FROM anon, authenticated;
REVOKE MAINTAIN, TRUNCATE, REFERENCES, TRIGGER ON TABLE public.sensor_readings    FROM anon, authenticated;

-- No client DELETE on sessions/settings (the approved matrix has no DELETE
-- policy for them either — grant and policy now agree):
REVOKE DELETE ON TABLE public.incubator_sessions FROM anon, authenticated;
REVOKE DELETE ON TABLE public.active_settings    FROM anon, authenticated;
-- Presets are SELECT-only reference data for clients:
REVOKE INSERT, UPDATE, DELETE ON TABLE public.incubator_presets FROM anon, authenticated;

-- anon holds NO grant-backed access anywhere in the approved matrix (every
-- policy is TO authenticated; these revocations remove the ceiling too):
REVOKE ALL ON TABLE public.incubator_sessions FROM anon;
REVOKE ALL ON TABLE public.active_settings    FROM anon;
REVOKE ALL ON TABLE public.incubator_presets  FROM anon;
REVOKE ALL ON TABLE public.sensor_readings    FROM anon;

-- anon can never advance the legacy identity sequences:
REVOKE ALL ON SEQUENCE public.incubator_sessions_id_seq FROM anon;
REVOKE ALL ON SEQUENCE public.active_settings_id_seq    FROM anon;
REVOKE ALL ON SEQUENCE public.incubator_presets_id_seq  FROM anon;
REVOKE ALL ON SEQUENCE public.sensor_readings_id_seq    FROM anon;
-- authenticated KEEPS legacy sequence SELECT/UPDATE/USAGE: identity INSERTs by
-- owners require sequence usage — do not revoke (noted in the review report).
-- [D-PRESETS public fallback] if chosen, also re-add:
--     GRANT SELECT ON TABLE public.incubator_presets TO anon;


REVOKE ALL ON SEQUENCE public.incubation_access_audit_id_seq FROM anon, authenticated;
-- postgres/service_role keep default rwU (matches the approved source ACL)

-- Function EXECUTE rights (default ACL grants anon+authenticated+service+pg):
-- client-callable set = membership predicates + verified-email + summary is
-- internal + the 8 shared_* RPCs. Everything else is revoked from clients.
REVOKE ALL ON FUNCTION public.incubation_emit_notification(uuid,bigint,text,jsonb,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.incubation_write_audit(bigint,text,uuid,jsonb)           FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.incubation_membership_summary(public.incubation_memberships) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.incubation_sessions_assign_owner()    FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.incubation_sessions_register_owner()  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.incubator_sessions_lock_owner()       FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.incubation_memberships_normalize_email()   FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.incubation_memberships_enforce_limit()     FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.incubation_memberships_require_owner()     FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.incubation_results_apply_approval()        FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.rls_auto_enable()                          FROM PUBLIC, anon, authenticated;
-- predicates + RPCs: authenticated only (anon revoked):
REVOKE ALL ON FUNCTION public.incubation_is_incubator_member(smallint)        FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.incubation_is_incubator_owner(smallint)         FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.incubation_is_owner(bigint)                     FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.incubation_is_member(bigint)                    FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.incubation_can_read(bigint)                     FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.incubation_is_active_monitor(bigint)            FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.incubation_session_is_claimed(bigint)           FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.incubation_current_verified_email()             FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.shared_invite_monitor(smallint,text)            FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.shared_revoke_monitor(uuid)                     FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.shared_accept_invitation(uuid)                  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.shared_list_access(smallint)                    FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.shared_submit_result(bigint,integer)            FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.shared_review_result(uuid,boolean,text)         FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.shared_list_notifications(integer)              FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.shared_mark_notification(uuid,text)             FROM PUBLIC, anon;

-- ═══════════════════════════════════════════════════════════════════════════
-- STEP 12 — INITIAL OWNER PROVISIONING (server-side, approved §4)
--           Two DISTINCT verified accounts become active owners. Nothing is
--           invented: invitee_email is read FROM auth.users for each UUID.
--           Unverified/anonymous/missing accounts abort the whole migration.
-- ═══════════════════════════════════════════════════════════════════════════
DO $provision$
DECLARE
    v_owner_1 text := '{{ REQUIRED INPUT: verified email account UUID 1 }}';
    v_owner_2 text := '{{ REQUIRED INPUT: verified email account UUID 2 }}';
    v_id      uuid;
    v_email   text;
BEGIN
    IF v_owner_1 LIKE '%{{%' OR v_owner_2 LIKE '%{{%' THEN
        RAISE EXCEPTION 'PLACEHOLDER NOT REPLACED: both verified owner UUIDs are required (Step 12).';
    END IF;
    v_id := v_owner_1::uuid;   -- invalid text -> conversion error -> rollback
    IF v_id = v_owner_2::uuid THEN
        RAISE EXCEPTION 'SECTION 4 VIOLATION: two DISTINCT owner accounts are required.';
    END IF;
    FOREACH v_id IN ARRAY ARRAY[v_owner_1::uuid, v_owner_2::uuid] LOOP
        SELECT u.email INTO v_email
          FROM auth.users u
         WHERE u.id = v_id
           AND u.email_confirmed_at IS NOT NULL
           AND u.is_anonymous = false;
        IF v_email IS NULL THEN
            RAISE EXCEPTION 'SECTION 4 VIOLATION: account % not found, not e-mail-verified, or anonymous. ABORTING.', v_id;
        END IF;
        INSERT INTO public.incubation_memberships
            (incubator_id, user_id, invitee_email, role, status, invited_by, accepted_at, expires_at)
        VALUES (1, v_id, lower(trim(v_email)), 'owner', 'active', NULL, now(), NULL);
        -- expires_at NULL: active owners do not silently expire (schema note).
    END LOOP;
END
$provision$;

-- ═══════════════════════════════════════════════════════════════════════════
-- STEP 13 — IN-TRANSACTION FINAL ASSERTIONS (any failure = full rollback)
-- ═══════════════════════════════════════════════════════════════════════════
DO $assert$
DECLARE
    v integer;
BEGIN
    -- global index preserved; per-owner index never created
    IF NOT EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='public'
                     AND indexname='incubator_sessions_single_active') THEN
        RAISE EXCEPTION 'ASSERT: global one-active index vanished.';
    END IF;
    IF EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='public'
                 AND indexname='incubator_sessions_single_active_per_owner') THEN
        RAISE EXCEPTION 'ASSERT: forbidden per-owner index present.';
    END IF;

    -- sessions: exactly 3 policies (select/insert/update), NO delete, NO legacy
    SELECT count(*) INTO v FROM pg_policies
     WHERE schemaname='public' AND tablename='incubator_sessions';
    IF v <> 3 THEN RAISE EXCEPTION 'ASSERT: expected 3 session policies, found %', v; END IF;
    SELECT count(*) INTO v FROM pg_policies
     WHERE schemaname='public' AND tablename IN
       ('incubator_sessions','active_settings','sensor_readings','incubator_presets')
       AND policyname IN ('Allow all for authenticated users','Anyone can insert sessions',
         'Anyone can read sessions','Anyone can update sessions',
         'Anyone can insert active settings','Anyone can read active settings',
         'Anyone can update active settings','Authenticated users can insert settings',
         'Authenticated users can read settings','Authenticated users can update settings',
         'Anyone can insert sensor readings','Anyone can read sensor readings',
         'Anyone can read presets');
    IF v <> 0 THEN RAISE EXCEPTION 'ASSERT: % legacy permissive policies still present', v; END IF;

    -- session 4 preserved: incubator-associated, creator NULL, values untouched
    IF (SELECT count(*) FROM public.incubator_sessions
         WHERE id=4 AND incubator_id=1 AND owner_user_id IS NULL
           AND status='Completed' AND egg_type='Chicken'
           AND egg_quantity=6 AND eggs_hatched=5) <> 1 THEN
        RAISE EXCEPTION 'ASSERT: session id=4 was altered or lost.';
    END IF;

    -- integrity constraints present
    IF to_regclass('public.active_settings_singleton') IS NULL THEN
        RAISE EXCEPTION 'ASSERT: settings singleton index missing.';
    END IF;
    IF (SELECT count(*) FROM pg_constraint WHERE conname IN
          ('incubator_sessions_hatch_bounds','incubator_sessions_status_valid',
           'incubator_sessions_end_after_start','incubation_memberships_incubator_user_uidx')) <> 4 THEN
        RAISE EXCEPTION 'ASSERT: one or more approved constraints missing.';
    END IF;

    -- TWO active owners exist (approved §4); require-owner trigger armed
    SELECT count(*) INTO v FROM public.incubation_memberships
     WHERE incubator_id=1 AND role='owner' AND status='active';
    IF v < 2 THEN RAISE EXCEPTION 'ASSERT: fewer than 2 active owners provisioned (found %)', v; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='incubation_memberships_require_owner_trg') THEN
        RAISE EXCEPTION 'ASSERT: last-owner protection trigger missing.';
    END IF;

    -- grants: anon has no session policy; client cannot write protected tables
    SELECT count(*) INTO v FROM pg_policies
     WHERE schemaname='public' AND tablename IN
       ('incubator_sessions','active_settings','sensor_readings','incubator_presets')
       AND (roles @> '{public}' OR roles @> '{anon}');
    IF v <> 0 THEN RAISE EXCEPTION 'ASSERT: anon/public-scoped policy still present (%)', v; END IF;
    IF has_table_privilege('authenticated','public.incubation_memberships','INSERT')
       OR has_table_privilege('authenticated','public.incubation_results','INSERT')
       OR has_table_privilege('authenticated','public.sensor_readings','INSERT') THEN
        RAISE EXCEPTION 'ASSERT: protected-table client write grant not revoked.';
    END IF;

    -- PRIORITY-1 ITEM 1: legacy-table ceilings (RLS never filters TRUNCATE)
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
       OR has_table_privilege('anon','public.sensor_readings','SELECT') THEN
        RAISE EXCEPTION 'ASSERT: legacy-table client ceiling incomplete (TRUNCATE/MAINTAIN/DELETE/write/anon grants).';
    END IF;

    -- PRIORITY-2 ITEM 2 (revocation side): exact post-migration client ACL
    -- shape — anon holds ZERO legacy table/sequence entries; authenticated
    -- holds exactly 8 table entries (sessions 3 + settings 3 + presets 1 +
    -- sensor 1 = INSERT/SELECT/UPDATE only) and keeps its 12 sequence entries.
    SELECT count(*) INTO v
      FROM pg_class c
      CROSS JOIN LATERAL aclexplode(coalesce(c.relacl, acldefault('r', c.relowner)))
             AS a(grantor, grantee, privilege_type, is_grantable)
      JOIN pg_roles r ON r.oid = a.grantee
     WHERE c.relnamespace = 'public'::regnamespace AND c.relkind = 'r'
       AND c.relname IN ('incubator_sessions','active_settings','incubator_presets','sensor_readings')
       AND r.rolname = 'anon';
    IF v <> 0 THEN
        RAISE EXCEPTION 'ASSERT: anon holds % legacy table privileges after revocation (expected 0)', v;
    END IF;
    SELECT count(*) INTO v
      FROM pg_class c
      CROSS JOIN LATERAL aclexplode(coalesce(c.relacl, acldefault('r', c.relowner)))
             AS a(grantor, grantee, privilege_type, is_grantable)
      JOIN pg_roles r ON r.oid = a.grantee
     WHERE c.relnamespace = 'public'::regnamespace AND c.relkind = 'r'
       AND c.relname IN ('incubator_sessions','active_settings','incubator_presets','sensor_readings')
       AND r.rolname = 'authenticated';
    IF v <> 8 THEN
        RAISE EXCEPTION 'ASSERT: authenticated holds % legacy table privileges (expected 8 = INSERT/SELECT/UPDATE x2 + SELECT x2)', v;
    END IF;
    SELECT count(*) INTO v
      FROM pg_class c
      CROSS JOIN LATERAL aclexplode(coalesce(c.relacl, acldefault('S', c.relowner)))
             AS a(grantor, grantee, privilege_type, is_grantable)
      JOIN pg_roles r ON r.oid = a.grantee
     WHERE c.relnamespace = 'public'::regnamespace AND c.relkind = 'S'
       AND c.relname IN ('incubator_sessions_id_seq','active_settings_id_seq',
                         'incubator_presets_id_seq','sensor_readings_id_seq')
       AND r.rolname = 'anon';
    IF v <> 0 THEN
        RAISE EXCEPTION 'ASSERT: anon holds % legacy sequence privileges after revocation (expected 0)', v;
    END IF;

    -- PRIORITY-1 ITEM 2: approved-result concurrency backstop exists
    IF to_regclass('public.incubation_results_final_uidx') IS NULL THEN
        RAISE EXCEPTION 'ASSERT: approved-result unique backstop index missing.';
    END IF;

    -- PRIORITY-1 ITEM 5: the RLS event function must RAISE, never swallow
    IF NOT EXISTS (SELECT 1 FROM pg_proc p
                    JOIN pg_namespace n ON n.oid = p.pronamespace
                   WHERE n.nspname = 'public' AND p.proname = 'rls_auto_enable'
                     AND p.prosrc LIKE '%RAISE EXCEPTION%FAILED to enable RLS%') THEN
        RAISE EXCEPTION 'ASSERT: rls_auto_enable still swallows failures.';
    END IF;

    -- internal functions not callable by clients; RPCs callable by clients
    IF has_function_privilege('anon','public.incubation_write_audit(bigint,text,uuid,jsonb)','EXECUTE')
       OR has_function_privilege('authenticated','public.incubation_write_audit(bigint,text,uuid,jsonb)','EXECUTE') THEN
        RAISE EXCEPTION 'ASSERT: internal audit writer is client-callable.';
    END IF;
    IF has_function_privilege('authenticated','public.shared_submit_result(bigint,integer)','EXECUTE') IS FALSE THEN
        RAISE EXCEPTION 'ASSERT: authenticated lost RPC access it needs.';
    END IF;
    IF has_function_privilege('anon','public.shared_invite_monitor(smallint,text)','EXECUTE') THEN
        RAISE EXCEPTION 'ASSERT: anon can execute owner RPC.';
    END IF;
END
$assert$;

COMMIT;

-- ============================================================================
-- END OF DRAFT MIGRATION — next steps are OUT OF THIS FILE:
--   * run 03_post_migration_verification.sql (read-only) immediately after
--   * schedule 04_rls_security_test_plan.md against the PROPOSED SCRATCH PATH —
--     PENDING SEPARATE AUTHORIZATION first (per 09_test_target_proposal.md) —
--     never smarthatch-test
--   * Flutter cutover per 06_flutter_cutover_checklist.md
--   * rollback: 02_rollback.sql (read its three-mode header first)
-- ============================================================================
