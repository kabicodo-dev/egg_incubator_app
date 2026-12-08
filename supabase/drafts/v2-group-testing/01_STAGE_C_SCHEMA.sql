-- ============================================================================
-- SmartHatch — V2 group-testing, Stage C: reconciled schema change
-- ============================================================================
-- STATUS: LOCAL REVIEW DRAFT. NOT APPROVED. NOT EXECUTABLE AS-IS.
--   The transaction below is deliberately gated on two session settings that no
--   operator has been authorized to set (see section 0). Removing or bypassing
--   those gates is not a deployment step.
--
-- TARGET BINDING (the only permitted target)
--   project ref : suopuhgtwyqkpupzvdng
--   project name: "egg incubator" (MAIN / production)
--   Never execute this against smarthatch-test (zbwntspdecngnicllwlw) or any
--   disposable/local review database; those have a different object set.
--
-- EVIDENCE THIS FILE IS BUILT AGAINST (dated, read-only)
--   E1 ..\..\..\..\smarthatch-v2-feedback\PRODUCTION_READONLY_SNAPSHOT_20261207.json
--      PostgreSQL 17.11, 8 public tables, 0 public routines, 0 user triggers,
--      exact columns/constraints/indexes/policies/ACLs.
--   E2 ..\..\..\..\smarthatch-v2-feedback\PRODUCTION_READONLY_COUNTS_AND_ACLS_20261207.json
--      Counts, table ACL summaries, observed policy list, privilege probes,
--      batch 5 facts, batch 4 absent, empty migration ledger.
--   E3 Reviewed local migrations (bytes re-read for this draft):
--      supabase/migrations/20261107120000_shared_incubation_access.sql (SHARE-01)
--      supabase/migrations/20261012090000_incubator_sessions_single_active.sql
--      supabase/drafts/shared-access-review/{containment,batch_access,
--        workspace_read,access_history_read}.sql
--      git object 3fe5d93:supabase/migrations/20261205000000_per_batch_settings_and_start_incubation.sql
--      git object 03daa49:supabase/migrations/20261202000000_sec05_trusted_sensor_ingestion.sql
--      git object b411477:supabase/migrations/20261204000000_sec06_batch_scoped_sensor_readings.sql
--      (the last three are absent from the working trees that were handed over;
--      they were read from local git objects, not from a hosted project.)
--
-- WHAT THIS FILE DOES, IN ORDER
--   0  Target/approval gates and baseline preconditions (fail closed)
--   1  One-active-batch guards: keep the global unit guard, add the per-owner
--      guard reconstructed from the reviewed TEST design
--   2  incubator_sessions.owner_user_id (additive, nullable)
--   3  SHARE-01 tables + indexes
--   4  SHARE-01 access helpers (verified-account hardened)
--   5  SHARE-01 triggers, incl. monitor slot cap and result-count bound
--   6  active_settings becomes one row per batch (no backfill of batch 5)
--   7  RLS reconciliation: DROP the named production policies, create scoped
--      replacements, reset client ACLs
--   8  SEC-05: close the legacy public INSERT path on sensor_readings
--   9  SEC-06: DROP the three production `*_select_authenticated` policies and
--      install the reviewed owner/monitor policies, grants and link index
--  10  Server-side completion-count bound for the direct UPDATE path
--  11  Runtime helpers: expiry sweep, invitations list, access list (count
--      contract), accept/revoke, results, notifications, audit projection
--  12  Function EXECUTE restrictions (Start/settings stay server-only)
--  13  Unconditional postconditions inside the same transaction
--
-- WHAT THIS FILE DELIBERATELY DOES NOT DO
--   * No new workspace/reading/monitor/ownership table. No duplicate of the
--     approved SHARE-01 or SEC-06 sets.
--   * No start_requests, hardware_events, physical-incubator/incubator_id,
--     per-device credential or ingest-RPC tables. Those are Stage D+ and are
--     blocked on the open decisions in Cha's plan (D1, D4, D6, D7) and the
--     safety items (D9).
--   * No batch creation, no Start, no id 4 row, no sequence reset, no backfill,
--     no owner assignment (that is 02_BATCH5_CLAIM.sql), no data deletion.
--   * No change to incubator_presets visibility (see section 7 note).
--   * No Supabase CLI, no `supabase db push`, no migration-ledger stamping.
--
-- ROLLBACK: see 04_BACKUP_RESTORE_PLAN.md. The forward path is intentionally
--   additive; a statement failure before COMMIT rolls the whole transaction
--   back. Do not "roll back" by re-opening permissive policies or grants.
-- ============================================================================

begin;

-- Repository review convention (main-rollout-review): bounded locks inside one
-- transaction. Values are reused from that reviewed candidate, not invented here.
set local lock_timeout = '5s';
set local statement_timeout = '60s';

-- ----------------------------------------------------------------------------
-- 0. GATES AND BASELINE PRECONDITIONS
-- ----------------------------------------------------------------------------
-- Mechanical interlocks only. They are NOT an approval record and they do not
-- replace 04_BACKUP_RESTORE_PLAN.md or the owner's written go-ahead.
do $guard$
declare
  v_target      text := current_setting('smarthatch.target_ref', true);
  v_approved    text := current_setting('smarthatch.stage_c_execution_approved', true);
  v_new_state   boolean;
  v_tbl         text;
  v_def         text;
  v_policies    text[];
  v_sessions    integer;
  v_settings    integer;
  v_batch       public.incubator_sessions%rowtype;
begin
  if current_setting('server_version_num')::integer < 170000 then
    raise exception 'unexpected_server_version: %', current_version();
  end if;

  if v_target is distinct from 'suopuhgtwyqkpupzvdng' then
    raise exception
      'wrong_target: set smarthatch.target_ref = ''suopuhgtwyqkpupzvdng'' after verifying the project in the dashboard';
  end if;

  if v_approved is distinct from 'yes' then
    raise exception
      'stage_c_execution_not_approved: this file is a review draft; do not run it until the approvals listed in README.md exist';
  end if;

  foreach v_tbl in array array[
    'active_settings', 'incubator_presets', 'incubator_sessions', 'sensor_readings',
    'trusted_devices', 'device_batch_links', 'incubation_sensor_readings',
    'ingest_nonces'
  ] loop
    if to_regclass(format('public.%I', v_tbl)) is null then
      raise exception 'missing_expected_table: public.%', v_tbl;
    end if;
  end loop;

  if not exists (
    select 1 from information_schema.columns
    where table_schema = 'auth' and table_name = 'users'
      and column_name = 'is_anonymous'
  ) then
    raise exception 'missing_auth_column: auth.users.is_anonymous';
  end if;

  -- Protected batch facts (owner-reported record, frozen for this change).
  select * into v_batch from public.incubator_sessions where id = 5;
  if not found then
    raise exception 'protected_batch_missing: id 5';
  end if;
  if v_batch.egg_type is distinct from 'Chicken'
     or v_batch.egg_quantity is distinct from 6
     or v_batch.eggs_hatched is distinct from 4
     or v_batch.status is distinct from 'Completed'
     or v_batch.start_date is distinct from timestamp '2026-10-26 00:00:00'
     or v_batch.end_date is distinct from timestamptz '2026-11-18 00:00:00+00' then
    raise exception 'protected_batch_changed: id 5 does not match the recorded facts';
  end if;

  if exists (select 1 from public.incubator_sessions where id = 4) then
    raise exception 'deleted_test_batch_present: id 4 must not exist';
  end if;

  select count(*) into v_sessions from public.incubator_sessions;
  if v_sessions <> 1 then
    raise exception 'unexpected_session_count: expected exactly 1 row, found %', v_sessions;
  end if;

  if exists (select 1 from public.incubator_sessions where status = 'Active') then
    raise exception 'unexpected_active_session: no Active batch may exist at cutover';
  end if;

  -- First application vs. re-application of this same draft.
  v_new_state :=
    to_regclass('public.incubation_ownership') is not null
    or exists (
      select 1 from information_schema.columns
      where table_schema = 'public' and table_name = 'incubator_sessions'
        and column_name = 'owner_user_id'
    );

  if not v_new_state then
    -- Exact dated baseline (E1/E2). Any drift means a different candidate and a
    -- renewed review, not a tolerant run.
    -- (No owner can exist here: v_new_state is false only when neither the
    -- ownership table nor the owner column exists. `%rowtype` above therefore
    -- must not reference owner_user_id, which does not exist on the baseline.)

    if exists (
      select 1 from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public'
    ) then
      raise exception 'baseline_drift: public schema already contains routines';
    end if;

    if exists (
      select 1 from pg_trigger t
      join pg_class c on c.oid = t.tgrelid
      join pg_namespace n on n.oid = c.relnamespace
      where n.nspname = 'public' and not t.tgisinternal
    ) then
      raise exception 'baseline_drift: public schema already contains user triggers';
    end if;

    select pg_get_indexdef(i.indexrelid) into v_def
    from pg_index i
    join pg_class c on c.oid = i.indexrelid
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relname = 'incubator_sessions_single_active';
    if v_def is null
       or v_def not like 'CREATE UNIQUE INDEX%'
       or v_def not like '%WHERE (status = ''Active''::text)%' then
      raise exception 'unexpected_one_active_index: %', coalesce(v_def, '(absent)');
    end if;

    if not exists (
      select 1 from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
      where n.nspname = 'public' and c.relname = 'active_settings_singleton'
    ) then
      raise exception 'baseline_drift: active_settings_singleton index is absent';
    end if;

    select count(*) into v_settings from public.active_settings;
    if v_settings <> 1 then
      raise exception 'unexpected_settings_count: expected exactly 1 row, found %', v_settings;
    end if;

    if exists (
      select 1 from information_schema.columns
      where table_schema = 'public' and table_name = 'active_settings'
        and column_name = 'session_id'
    ) then
      raise exception 'baseline_drift: active_settings.session_id already exists';
    end if;

    -- D1: the read-only evidence never captured the sequence catalog or column
    -- defaults, so the existence of a sequence behind
    -- incubation_sensor_readings.id is an inference from the reviewed SEC-06
    -- bytes, not a measurement. Accept either state explicitly instead of
    -- discovering it 110 statements later:
    --   * a serial/identity sequence resolvable by pg_get_serial_sequence, or
    --   * no sequence at all, which is only safe while the table is empty
    --     (future ingest must then supply ids explicitly).
    -- Anything else is refused here, before any DDL runs.
    if not exists (
      select 1 from information_schema.columns
      where table_schema = 'public' and table_name = 'incubation_sensor_readings'
        and column_name = 'id'
    ) then
      raise exception 'missing_expected_column: public.incubation_sensor_readings.id';
    end if;

    if pg_get_serial_sequence('public.incubation_sensor_readings', 'id') is null then
      if exists (select 1 from public.incubation_sensor_readings) then
        raise exception
          'readings_id_sequence_unresolved: incubation_sensor_readings has rows but no resolvable id sequence; future ingest cannot allocate ids — capture pg_sequences and column defaults before proceeding';
      end if;
      raise notice 'readings id sequence absent and table empty: the sequence grant will be skipped';
    else
      raise notice 'readings id sequence resolved: %', pg_get_serial_sequence('public.incubation_sensor_readings', 'id');
    end if;

    -- Exact policy inventory on the eight tables (names, commands, roles).
    select array_agg(format('%s|%s|%s|%s', tablename, policyname, cmd, array_to_string(roles, ','))
                     order by tablename, policyname)
    into v_policies
    from pg_policies
    where schemaname = 'public'
      and tablename in (
        'active_settings', 'incubator_presets', 'incubator_sessions',
        'sensor_readings', 'trusted_devices', 'device_batch_links',
        'incubation_sensor_readings', 'ingest_nonces');

    if v_policies is distinct from array[
      'active_settings|Anyone can insert active settings|INSERT|public',
      'active_settings|Anyone can read active settings|SELECT|public',
      'active_settings|Anyone can update active settings|UPDATE|public',
      'active_settings|Authenticated users can insert settings|INSERT|authenticated',
      'active_settings|Authenticated users can read settings|SELECT|authenticated',
      'active_settings|Authenticated users can update settings|UPDATE|authenticated',
      'device_batch_links|device_batch_links_select_authenticated|SELECT|authenticated',
      'incubation_sensor_readings|incubation_sensor_readings_select_authenticated|SELECT|authenticated',
      'incubator_presets|Anyone can read presets|SELECT|public',
      'incubator_sessions|Anyone can insert sessions|INSERT|public',
      'incubator_sessions|Anyone can read sessions|SELECT|public',
      'incubator_sessions|Only complete active sessions|UPDATE|public',
      'ingest_nonces|ingest_nonces_select_none|SELECT|authenticated',
      'sensor_readings|Anyone can insert sensor readings|INSERT|public',
      'sensor_readings|Anyone can read sensor readings|SELECT|public',
      'trusted_devices|trusted_devices_select_authenticated|SELECT|authenticated'
    ]::text[] then
      raise exception 'unexpected_policy_set: %', coalesce(array_to_string(v_policies, ' ; '), '(none)');
    end if;
  end if;
end
$guard$;

-- ----------------------------------------------------------------------------
-- 1. ONE-ACTIVE-BATCH GUARDS
-- ----------------------------------------------------------------------------
-- Correction against Cha's plan §3.0/Appendix A: the reviewed local SHARE-01
-- bytes do NOT drop `incubator_sessions_single_active` and do NOT create a
-- per-owner replacement. The global guard therefore survives SHARE-01 and is
-- asserted in section 0. The statement below is a no-op safety net for the
-- (reviewed, not expected) case that it is absent; it does not create a second
-- competing index with a different name.
create unique index if not exists incubator_sessions_single_active
  on public.incubator_sessions (status)
  where (status = 'Active');

-- ----------------------------------------------------------------------------
-- 2. OWNER COLUMN (SHARE-01 §0, additive/nullable, no backfill)
-- ----------------------------------------------------------------------------
alter table public.incubator_sessions
  add column if not exists owner_user_id uuid;

-- D2 — delete behaviour of the auth.users link. The reviewed SHARE-01 shape used
-- the default NO ACTION, which (measured in rehearsal) makes `delete from
-- auth.users` fail once a batch is owned. This draft states the rule instead of
-- inheriting it: ownership attribution and result provenance are RESTRICT —
-- deleting an account that owns a batch or submitted a result is refused by
-- design, and must be preceded by a reviewed transfer/close procedure. Losing
-- that link silently would turn a protected batch into an unowned row with no
-- attribution, which is worse than a refused delete.
--
-- -- DECISION REQUIRED (D2): confirm the account-deletion policy before Stage C.
--   Consequence of the implemented choice (RESTRICT on ownership/provenance,
--   SET NULL on invitation/audit links):
--     * deleting an account that owns a batch, or that submitted a result,
--       fails with a foreign-key error until ownership is transferred or the
--       record is anonymised through a reviewed procedure;
--     * deleting a monitor succeeds; their invitations lose `invited_by` and
--       audit rows keep the event but lose the actor/target ids (see the table
--       definitions in section 3);
--     * no batch, result, invitation or audit event is ever deleted implicitly.
--   Alternative (full SET NULL / cascade): account deletion always succeeds, but
--   batches can become permanently unowned and result provenance is lost. That
--   is a data-integrity decision, not a schema detail; do not switch silently.
do $owner_fk$
begin
  if exists (
    select 1 from pg_constraint
    where conrelid = 'public.incubator_sessions'::regclass
      and conname = 'incubator_sessions_owner_user_id_fkey'
      and confdeltype <> 'r'
  ) then
    alter table public.incubator_sessions
      drop constraint incubator_sessions_owner_user_id_fkey;
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.incubator_sessions'::regclass
      and conname = 'incubator_sessions_owner_user_id_fkey'
  ) then
    alter table public.incubator_sessions
      add constraint incubator_sessions_owner_user_id_fkey
      foreign key (owner_user_id) references auth.users (id) on delete restrict;
  end if;
end
$owner_fk$;

create index if not exists incubator_sessions_owner_idx
  on public.incubator_sessions (owner_user_id);

-- The per-owner rule is the reviewed TEST design. Its exact TEST name and
-- definition were not present in the bytes available here, so it is
-- reconstructed as a partial unique index. Both guards are kept: the global
-- index protects the single physical unit, the per-owner index protects one
-- account from holding two Active batches once multi-unit work exists. This
-- index needs the column added immediately above, so it cannot precede it.
-- -- DECISION REQUIRED: confirm that this reconstructed per-owner index
--   (name + definition) matches the TEST object before MAIN is treated as
--   equivalent to TEST. If TEST uses a different name/definition, substitute it
--   here rather than keeping both spellings.
create unique index if not exists incubator_sessions_one_active_per_owner
  on public.incubator_sessions (owner_user_id)
  where (status = 'Active' and owner_user_id is not null);

-- ----------------------------------------------------------------------------
-- 3. SHARE-01 TABLES AND INDEXES (exact reviewed shapes)
-- ----------------------------------------------------------------------------
create table if not exists public.incubation_ownership (
  session_id    bigint primary key
                references public.incubator_sessions (id) on delete cascade,
  -- D2: authority row — blocks account deletion by design (see section 2).
  owner_user_id uuid not null references auth.users (id) on delete restrict,
  created_at    timestamptz not null default now()
);

create table if not exists public.incubation_memberships (
  id            uuid primary key default gen_random_uuid(),
  session_id    bigint not null
                references public.incubator_sessions (id) on delete cascade,
  invitee_email text not null,
  user_id       uuid references auth.users (id) on delete set null,
  role          text not null default 'monitor'
                constraint incubation_memberships_role_check
                check (role = 'monitor'),
  status        text not null default 'pending'
                constraint incubation_memberships_status_check
                check (status in ('pending', 'active', 'revoked', 'declined', 'expired')),
  -- D2: the invitation record survives account deletion; only the inviter link
  -- is released. The RPCs always supply invited_by, so dropping NOT NULL does
  -- not create a client path.
  invited_by    uuid references auth.users (id) on delete set null,
  invited_at    timestamptz not null default now(),
  accepted_at   timestamptz,
  revoked_at    timestamptz,
  revoked_by    uuid references auth.users (id) on delete set null,
  expires_at    timestamptz not null default (now() + interval '7 days')
);

create table if not exists public.incubation_results (
  id           uuid primary key default gen_random_uuid(),
  session_id   bigint not null
               references public.incubator_sessions (id) on delete cascade,
  -- D2: hatch-result provenance blocks account deletion by design.
  submitted_by uuid not null references auth.users (id) on delete restrict,
  submitted_at timestamptz not null default now(),
  eggs_hatched integer not null
               constraint incubation_results_eggs_hatched_check
               check (eggs_hatched >= 0),
  status       text not null default 'pending_owner_confirmation'
               constraint incubation_results_status_check
               check (status in ('pending_owner_confirmation', 'approved', 'returned')),
  reviewed_by  uuid references auth.users (id) on delete set null,
  reviewed_at  timestamptz,
  review_note  text
);

create table if not exists public.incubation_notifications (
  id                uuid primary key default gen_random_uuid(),
  recipient_user_id uuid not null references auth.users (id) on delete cascade,
  session_id        bigint references public.incubator_sessions (id) on delete cascade,
  type              text not null,
  payload           jsonb not null default '{}'::jsonb,
  action_state      text not null default 'unread'
                    constraint incubation_notifications_action_state_check
                    check (action_state in ('unread', 'read', 'actioned', 'dismissed')),
  created_at        timestamptz not null default now(),
  dedupe_key        text
);

create table if not exists public.incubation_access_audit (
  id             bigserial primary key,
  session_id     bigint references public.incubator_sessions (id) on delete cascade,
  -- D2: the audit event is append-only evidence and survives account deletion;
  -- the identity links are released rather than blocking the delete forever.
  actor_user_id  uuid references auth.users (id) on delete set null,
  action         text not null,
  target_user_id uuid references auth.users (id) on delete set null,
  detail         jsonb not null default '{}'::jsonb,
  created_at     timestamptz not null default now()
);

create unique index if not exists incubation_memberships_open_email_uidx
  on public.incubation_memberships (session_id, invitee_email)
  where status in ('pending', 'active');

create index if not exists incubation_memberships_user_idx
  on public.incubation_memberships (user_id);

create index if not exists incubation_memberships_session_status_idx
  on public.incubation_memberships (session_id, status);

create unique index if not exists incubation_results_open_uidx
  on public.incubation_results (session_id)
  where status = 'pending_owner_confirmation';

create index if not exists incubation_results_session_idx
  on public.incubation_results (session_id, submitted_at desc);

create unique index if not exists incubation_notifications_dedupe_uidx
  on public.incubation_notifications (recipient_user_id, dedupe_key)
  where dedupe_key is not null;

create index if not exists incubation_notifications_recipient_idx
  on public.incubation_notifications (recipient_user_id, created_at desc);

create index if not exists incubation_access_audit_session_idx
  on public.incubation_access_audit (session_id, created_at desc);

-- ----------------------------------------------------------------------------
-- 4. ACCESS HELPERS
-- ----------------------------------------------------------------------------
-- Verified-account predicates come from the reviewed containment.sql (they add
-- the anonymous/JWT check that SHARE-01 §3 lacked). search_path is pinned.
create or replace function public.incubation_is_verified_user()
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, pg_temp
as $fn$
  select exists (
           select 1 from auth.users u
           where u.id = auth.uid()
             and u.email is not null
             and btrim(u.email) <> ''
             and u.email_confirmed_at is not null
             and u.is_anonymous is false
         )
     and coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) = false;
$fn$;

create or replace function public.incubation_current_verified_email()
returns text
language sql
stable
security definer
set search_path = pg_catalog, pg_temp
as $fn$
  select lower(btrim(u.email))
  from auth.users u
  where u.id = auth.uid()
    and public.incubation_is_verified_user();
$fn$;

create or replace function public.incubation_require_verified_uid()
returns uuid
language plpgsql
stable
security definer
set search_path = pg_catalog, pg_temp
as $fn$
begin
  if not public.incubation_is_verified_user() then
    raise exception 'verification_required';
  end if;
  return auth.uid();
end;
$fn$;

create or replace function public.incubation_session_is_claimed(p_session_id bigint)
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, pg_temp
as $fn$
  select exists (
    select 1 from public.incubation_ownership o where o.session_id = p_session_id
  );
$fn$;

create or replace function public.incubation_is_owner(p_session_id bigint)
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, pg_temp
as $fn$
  select public.incubation_is_verified_user() and exists (
    select 1 from public.incubation_ownership o
    where o.session_id = p_session_id and o.owner_user_id = auth.uid()
  );
$fn$;

create or replace function public.incubation_is_active_monitor(p_session_id bigint)
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, pg_temp
as $fn$
  select public.incubation_is_verified_user() and exists (
    select 1
    from public.incubation_memberships m
    where m.session_id = p_session_id
      and m.user_id = auth.uid()
      and m.role = 'monitor'
      and m.status = 'active'
      and m.accepted_at is not null
      and m.invitee_email = public.incubation_current_verified_email()
  );
$fn$;

create or replace function public.incubation_can_read(p_session_id bigint)
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, pg_temp
as $fn$
  select public.incubation_is_owner(p_session_id)
      or public.incubation_is_active_monitor(p_session_id);
$fn$;

create or replace function public.incubation_membership_summary(
  p_membership public.incubation_memberships
)
returns jsonb
language sql
stable
set search_path = pg_catalog, pg_temp
as $fn$
  select jsonb_build_object(
    'id',            p_membership.id,
    'session_id',    p_membership.session_id::text,
    'invitee_email', p_membership.invitee_email,
    'role',          p_membership.role,
    'status',        p_membership.status,
    'invited_by',    p_membership.invited_by,
    'invited_at',    p_membership.invited_at,
    'accepted_at',   p_membership.accepted_at,
    'revoked_at',    p_membership.revoked_at,
    'expires_at',    p_membership.expires_at
  );
$fn$;

-- ----------------------------------------------------------------------------
-- 5. TRIGGERS
-- ----------------------------------------------------------------------------
create or replace function public.incubation_memberships_normalize_email()
returns trigger
language plpgsql
set search_path = pg_catalog, pg_temp
as $fn$
begin
  if new.invitee_email is not null then
    new.invitee_email := lower(btrim(new.invitee_email));
  end if;
  return new;
end;
$fn$;

drop trigger if exists incubation_memberships_normalize_email_trg on public.incubation_memberships;
create trigger incubation_memberships_normalize_email_trg
  before insert or update of invitee_email
  on public.incubation_memberships
  for each row
  execute function public.incubation_memberships_normalize_email();

-- Approved 2026-12-02 rule: active monitors plus unexpired pending invitations
-- reserve at most five slots. Expired pending rows do not occupy a slot even
-- before the lazy sweep runs. The session lock serializes concurrent invites.
create or replace function public.incubation_memberships_enforce_limit()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $fn$
declare
  v_open_count integer;
begin
  if not (new.status = 'active'
          or (new.status = 'pending' and new.expires_at > now())) then
    return new;
  end if;

  perform 1 from public.incubator_sessions where id = new.session_id for update;
  perform 1 from public.incubation_ownership where session_id = new.session_id for update;
  if not found then
    raise exception 'unclaimed_session';
  end if;

  select count(*) into v_open_count
  from public.incubation_memberships m
  where m.session_id = new.session_id
    and m.id <> new.id
    and (m.status = 'active' or (m.status = 'pending' and m.expires_at > now()));

  if v_open_count >= 5 then
    raise exception 'monitor_limit_reached';
  end if;

  return new;
end;
$fn$;

drop trigger if exists incubation_memberships_enforce_limit_trg on public.incubation_memberships;
create trigger incubation_memberships_enforce_limit_trg
  before insert or update of status, session_id, expires_at
  on public.incubation_memberships
  for each row
  execute function public.incubation_memberships_enforce_limit();

-- Server-side result bound. Rejects an over-count result, and rejects a result
-- that cannot be reviewed (wrong batch state) instead of silently storing one.
create or replace function public.incubation_results_validate_count()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $fn$
declare
  v_quantity integer;
  v_status   text;
begin
  select s.egg_quantity, s.status
  into v_quantity, v_status
  from public.incubator_sessions s
  where s.id = new.session_id;

  if v_quantity is null or v_quantity <= 0
     or new.eggs_hatched is null
     or new.eggs_hatched < 0
     or new.eggs_hatched > v_quantity then
    raise exception 'invalid_quantity';
  end if;

  if v_status is distinct from 'Active' then
    raise exception 'invalid_state';
  end if;

  if exists (
    select 1 from public.incubation_results r
    where r.session_id = new.session_id and r.status = 'approved' and r.id <> new.id
  ) then
    raise exception 'result_already_final';
  end if;

  return new;
end;
$fn$;

drop trigger if exists incubation_results_validate_count_trg on public.incubation_results;
create trigger incubation_results_validate_count_trg
  before insert or update
  on public.incubation_results
  for each row
  execute function public.incubation_results_validate_count();

-- Only the owner may approve, and only a still-Active batch may be completed.
-- The cloud lifecycle transition is not a physical Stop and not a DB02 receipt.
create or replace function public.incubation_results_apply_approval()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $fn$
begin
  if new.status <> 'approved' then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.status = 'approved' then
    return new;
  end if;

  perform public.incubation_require_verified_uid();
  if not public.incubation_is_owner(new.session_id) then
    raise exception 'not_authorized';
  end if;

  update public.incubator_sessions
     set status       = 'Completed',
         end_date     = coalesce(end_date, now()),
         eggs_hatched = new.eggs_hatched
   where id = new.session_id
     and status = 'Active';
  if not found then
    raise exception 'invalid_state';
  end if;

  return new;
end;
$fn$;

drop trigger if exists incubation_results_apply_approval_trg on public.incubation_results;
create trigger incubation_results_apply_approval_trg
  after insert or update of status
  on public.incubation_results
  for each row
  execute function public.incubation_results_apply_approval();

-- New sessions belong to their verified creator. A supplied owner must match.
create or replace function public.incubation_sessions_assign_owner()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $fn$
declare
  v_uid uuid;
begin
  if auth.uid() is not null then
    v_uid := public.incubation_require_verified_uid();
    if new.owner_user_id is not null and new.owner_user_id <> v_uid then
      raise exception 'not_authorized';
    end if;
    new.owner_user_id := v_uid;
  end if;
  return new;
end;
$fn$;

drop trigger if exists incubation_sessions_assign_owner_trg on public.incubator_sessions;
create trigger incubation_sessions_assign_owner_trg
  before insert
  on public.incubator_sessions
  for each row
  execute function public.incubation_sessions_assign_owner();

create or replace function public.incubation_sessions_register_owner()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $fn$
begin
  if new.owner_user_id is not null then
    insert into public.incubation_ownership (session_id, owner_user_id)
    values (new.id, new.owner_user_id)
    on conflict (session_id) do nothing;
  end if;
  return new;
end;
$fn$;

drop trigger if exists incubation_sessions_register_owner_trg on public.incubator_sessions;
create trigger incubation_sessions_register_owner_trg
  after insert
  on public.incubator_sessions
  for each row
  execute function public.incubation_sessions_register_owner();

-- ----------------------------------------------------------------------------
-- 6. PER-BATCH SETTINGS
-- ----------------------------------------------------------------------------
-- Reused from git object 3fe5d93 (20261205000000), minus the parts that depend
-- on SEC-01 (active_settings.owner_user_id) which is not present on MAIN.
-- The legacy global settings row is deliberately NOT linked to batch 5: there is
-- no Active session, and linking an archived global row would invent batch-5
-- settings. Its `temperature` column stays the preserved saved setting.
alter table public.active_settings
  add column if not exists session_id bigint;

do $fk$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'active_settings_session_id_fkey'
      and conrelid = 'public.active_settings'::regclass
  ) then
    alter table public.active_settings
      add constraint active_settings_session_id_fkey
      foreign key (session_id) references public.incubator_sessions (id)
      on delete cascade;
  end if;
end
$fk$;

drop index if exists public.active_settings_singleton;

create unique index if not exists active_settings_session_uidx
  on public.active_settings (session_id)
  where session_id is not null;

-- -- DECISION REQUIRED: design v1.1 §4.4 also expects active_settings.owner_user_id
--   (SEC-01). MAIN has no such column and no reviewed MAIN-bound definition for
--   it. Decide whether to add it (and its owner policy) before any code reads
--   it; this draft intentionally leaves ownership authoritative in
--   incubation_ownership only.

-- ----------------------------------------------------------------------------
-- 7. RLS RECONCILIATION AND CLIENT ACL RESET
-- ----------------------------------------------------------------------------
-- Reset table, column and sequence privileges for client roles across every
-- table this draft touches. Table-level REVOKE alone does not remove
-- independently granted column privileges, so both levels are cleared and the
-- intended grants are re-issued below.
do $acl$
declare
  t             text;
  c             record;
  seq_name      text;
begin
  foreach t in array array[
    'incubator_sessions', 'active_settings', 'sensor_readings', 'incubator_presets',
    'trusted_devices', 'device_batch_links', 'incubation_sensor_readings', 'ingest_nonces',
    'incubation_ownership', 'incubation_memberships', 'incubation_results',
    'incubation_notifications', 'incubation_access_audit'
  ] loop
    execute format('revoke all privileges on table public.%I from public, anon, authenticated', t);
    for c in
      select attname
      from pg_attribute
      where attrelid = format('public.%I', t)::regclass
        and attnum > 0
        and not attisdropped
    loop
      execute format(
        'revoke select (%I), insert (%I), update (%I), references (%I) on table public.%I from public, anon, authenticated',
        c.attname, c.attname, c.attname, c.attname, t);
      seq_name := pg_get_serial_sequence(format('public.%I', t), c.attname);
      if seq_name is not null then
        execute format('revoke all privileges on sequence %s from public, anon, authenticated', seq_name);
      end if;
    end loop;
  end loop;
end
$acl$;

-- 7.1 incubator_sessions -----------------------------------------------------
-- Production's three permissive policies are dropped by exact name. They use
-- USING (true) on SELECT and WITH CHECK (true) on INSERT for role public, and
-- permissive policies OR together, so an owner/monitor policy alone would have
-- no effect.
drop policy if exists "Anyone can read sessions" on public.incubator_sessions;
drop policy if exists "Anyone can insert sessions" on public.incubator_sessions;
drop policy if exists "Only complete active sessions" on public.incubator_sessions;

drop policy if exists incubator_sessions_select_owner_or_monitor on public.incubator_sessions;
create policy incubator_sessions_select_owner_or_monitor
  on public.incubator_sessions
  for select
  to authenticated
  using (public.incubation_can_read(id));

-- Finish remains a direct UPDATE (single conditional statement + readback in
-- the app), but the server now proves the caller owns the row, that it was
-- Active, and that the result is Completed. Monitors cannot Finish.
drop policy if exists incubator_sessions_update_owner_completion on public.incubator_sessions;
create policy incubator_sessions_update_owner_completion
  on public.incubator_sessions
  for update
  to authenticated
  using (public.incubation_is_owner(id) and status = 'Active')
  with check (public.incubation_is_owner(id) and status = 'Completed');

-- No client INSERT policy is created on purpose. Client session creation is
-- revoked at grant level below; with RLS enabled and no INSERT policy the
-- default is deny if a grant is ever accidentally restored.
grant select on table public.incubator_sessions to authenticated;
grant update (status, end_date, eggs_hatched) on table public.incubator_sessions to authenticated;

-- -- DECISION REQUIRED: revoking client INSERT on incubator_sessions stops any
--   released build that starts a batch by inserting a session directly
--   (lib/services/supabase_service.dart `createSession` in the reviewed
--   checkout). The reviewed UI keeps Start disabled, but released APK
--   binaries were not inspected. Confirm that no build in distribution calls
--   createSession/insert before accepting this revocation. If one does, that
--   build must be retired first; do not re-open the grant as a workaround.
-- -- DECISION REQUIRED: the same question applies to active_settings writes
--   (below): confirm no released build writes global targets. The reviewed
--   checkout has no active_settings write path and no settings UI call.

-- 7.2 active_settings --------------------------------------------------------
drop policy if exists "Anyone can insert active settings" on public.active_settings;
drop policy if exists "Anyone can read active settings" on public.active_settings;
drop policy if exists "Anyone can update active settings" on public.active_settings;
drop policy if exists "Authenticated users can insert settings" on public.active_settings;
drop policy if exists "Authenticated users can read settings" on public.active_settings;
drop policy if exists "Authenticated users can update settings" on public.active_settings;

drop policy if exists active_settings_select_batch on public.active_settings;
create policy active_settings_select_batch
  on public.active_settings
  for select
  to authenticated
  using (session_id is not null and public.incubation_can_read(session_id));

-- Read-only for clients: no INSERT/UPDATE policy and no write grant. Settings
-- writes are RPC-only when the reviewed RPC pair is authorized (section 12).
grant select on table public.active_settings to authenticated;

-- 7.3 incubator_presets ------------------------------------------------------
-- Deliberately unchanged: reference data with no client write path, and
-- narrowing visibility to verified accounts belongs to the D31 anonymous-
-- bootstrap removal, not to this security change. Any client write privilege
-- has already been removed by the ACL reset above.
grant select on table public.incubator_presets to anon, authenticated;

-- 7.4 SHARE-01 tables: client reads only, writes via SECURITY DEFINER RPCs ----
alter table public.incubation_ownership enable row level security;
alter table public.incubation_memberships enable row level security;
alter table public.incubation_results enable row level security;
alter table public.incubation_notifications enable row level security;
alter table public.incubation_access_audit enable row level security;

drop policy if exists incubation_ownership_select_owner on public.incubation_ownership;
create policy incubation_ownership_select_owner
  on public.incubation_ownership
  for select
  to authenticated
  using (owner_user_id = auth.uid());

drop policy if exists incubation_memberships_select_owner_or_member on public.incubation_memberships;
create policy incubation_memberships_select_owner_or_member
  on public.incubation_memberships
  for select
  to authenticated
  using (
    public.incubation_is_verified_user()
    and (
      public.incubation_is_owner(session_id)
      or user_id = auth.uid()
      or invitee_email = public.incubation_current_verified_email()
    )
  );

drop policy if exists incubation_results_select_owner_or_monitor on public.incubation_results;
create policy incubation_results_select_owner_or_monitor
  on public.incubation_results
  for select
  to authenticated
  using (public.incubation_can_read(session_id));

drop policy if exists incubation_notifications_select_recipient on public.incubation_notifications;
create policy incubation_notifications_select_recipient
  on public.incubation_notifications
  for select
  to authenticated
  using (public.incubation_is_verified_user() and recipient_user_id = auth.uid());

grant select on table public.incubation_ownership,
                  public.incubation_memberships,
                  public.incubation_results,
                  public.incubation_notifications
  to authenticated;

-- Raw audit rows can contain invitee emails and free-text notes: no client
-- table grant. Owners read the closed projection in section 11 instead.
revoke all on sequence public.incubation_access_audit_id_seq from anon, authenticated;

-- 7.5 sensor_readings (legacy archive) --------------------------------------
-- SELECT is intentionally left as-is for this stage: the reviewed SEC-05 scope
-- removes the write path only (section 8).
grant select on table public.sensor_readings to anon, authenticated;

-- -- DECISION REQUIRED: production still lets the anon role SELECT the 40-row
--   legacy archive ("Anyone can read sensor readings" USING true). Closing it
--   would break any released build that still reads the legacy table through an
--   anonymous session; that is a separate rollout question, not part of the
--   write-path fix.

-- ----------------------------------------------------------------------------
-- 8. SEC-05: CLOSE THE LEGACY PUBLIC INSERT PATH
-- ----------------------------------------------------------------------------
drop policy if exists "Anyone can insert sensor readings" on public.sensor_readings;
revoke insert, delete, truncate on table public.sensor_readings from anon, authenticated;
revoke all on sequence public.sensor_readings_id_seq from anon, authenticated;

-- -- DECISION REQUIRED (Cha D13): applying this closes the supplied ESP32's
--   direct-to-legacy-table upload, because that firmware posts with the public
--   anon key. Consequence: no new legacy readings arrive until the reviewed
--   device/Edge path exists. Confirm this is accepted now.

-- ----------------------------------------------------------------------------
-- 9. SEC-06 RECONCILIATION (production policy names first)
-- ----------------------------------------------------------------------------
-- Re-running the reviewed SEC-06 migration as-is would NOT fix MAIN: it drops
-- `*_select_owner_or_monitor`, while MAIN holds `*_select_authenticated`. With
-- permissive policies OR-ing together, the USING (true) reads would survive.
drop policy if exists "trusted_devices_select_authenticated" on public.trusted_devices;
drop policy if exists "device_batch_links_select_authenticated" on public.device_batch_links;
drop policy if exists "incubation_sensor_readings_select_authenticated" on public.incubation_sensor_readings;

drop policy if exists ingest_nonces_select_none on public.ingest_nonces;
create policy ingest_nonces_select_none
  on public.ingest_nonces
  for select
  to authenticated
  using (false);

drop policy if exists "trusted_devices_select_owner_or_monitor" on public.trusted_devices;
create policy "trusted_devices_select_owner_or_monitor"
  on public.trusted_devices
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.device_batch_links l
      where l.device_id = trusted_devices.id
        and l.revoked_at is null
        and (
          public.incubation_is_owner(l.session_id)
          or public.incubation_is_active_monitor(l.session_id)
        )
    )
  );

drop policy if exists "device_batch_links_select_owner_or_monitor" on public.device_batch_links;
create policy "device_batch_links_select_owner_or_monitor"
  on public.device_batch_links
  for select
  to authenticated
  using (
    public.incubation_is_owner(session_id)
    or public.incubation_is_active_monitor(session_id)
  );

drop policy if exists "incubation_sensor_readings_select_owner_or_monitor" on public.incubation_sensor_readings;
create policy "incubation_sensor_readings_select_owner_or_monitor"
  on public.incubation_sensor_readings
  for select
  to authenticated
  using (
    public.incubation_is_owner(session_id)
    or public.incubation_is_active_monitor(session_id)
  );

-- One controller must not report for two active batches.
do $link_idx$
begin
  if exists (
    select 1 from public.device_batch_links
    where revoked_at is null
    group by device_id
    having count(*) > 1
  ) then
    raise exception 'device_batch_links_requires_review: a device already has multiple active links';
  end if;
end
$link_idx$;

create unique index if not exists device_batch_links_one_active_per_device
  on public.device_batch_links (device_id)
  where revoked_at is null;

-- -- DECISION REQUIRED (rehearsal observation, not a defect): this index is
--   STRICTER than the reviewed SEC-06 index it complements
--   (`device_batch_links_active_uniq` on (device_id, session_id) WHERE
--   revoked_at IS NULL). With this index a device cannot hold active links to
--   two different batches at the same time; the reviewed pair allowed that as
--   long as the (device, session) pair was unique. The stricter rule is the
--   intended single-controller/single-batch behaviour for this project, but it
--   changes a reviewed contract, so confirm it (or drop this statement and keep
--   only the reviewed pair) before Stage C. No code in this draft depends on
--   the outcome beyond the index's existence check in section 13.

-- Column-level grants only: hardware_key_hash and the admin UUID columns stay
-- backend-only. No client write on any of the four tables.
grant select (id, device_id, enabled, firmware_version, created_at, disabled_at)
  on public.trusted_devices to authenticated;
grant select (id, device_id, session_id, authorized_at, revoked_at)
  on public.device_batch_links to authenticated;
grant select on public.incubation_sensor_readings to authenticated;

grant all on public.trusted_devices to service_role;
grant all on public.device_batch_links to service_role;
grant all on public.incubation_sensor_readings to service_role;
grant all on public.ingest_nonces to service_role;

-- D1: never name the readings sequence literally. The evidence never captured
-- it, so resolve whatever sequence (if any) actually backs the id column. When
-- absent, the table is empty (asserted in section 0) and future ingest must
-- supply ids explicitly; that is reported, not guessed.
do $seq$
declare
  v_seq text := pg_get_serial_sequence('public.incubation_sensor_readings', 'id');
begin
  if v_seq is not null then
    execute format('grant usage, select on sequence %s to service_role', v_seq);
    raise notice 'granted usage, select on % to service_role', v_seq;
  else
    raise notice 'no id sequence on incubation_sensor_readings: sequence grant skipped';
  end if;
end
$seq$;

-- Erratum recorded, not re-implemented here: the reviewed SEC-06 comment calling
-- nonce dedup "exactly-once delivery" is inaccurate for the current non-atomic
-- Edge Function. No executable object in this draft relies on that claim.

-- ----------------------------------------------------------------------------
-- 10. SERVER-SIDE COMPLETION BOUND (direct UPDATE path)
-- ----------------------------------------------------------------------------
-- The app validates the count locally; the database did not. This trigger is the
-- bound Cha's Appendix B sketches, extended to INSERT so a privileged insert
-- cannot bypass it. It does not make cloud completion a physical Stop.
create or replace function public.incubator_sessions_validate_completion()
returns trigger
language plpgsql
set search_path = pg_catalog, pg_temp
as $fn$
begin
  if new.status = 'Completed' then
    if new.eggs_hatched is null
       or new.eggs_hatched < 0
       or new.egg_quantity is null
       or new.eggs_hatched > new.egg_quantity then
      raise exception 'invalid_quantity';
    end if;
  end if;
  return new;
end;
$fn$;

drop trigger if exists incubator_sessions_validate_completion_trg on public.incubator_sessions;
create trigger incubator_sessions_validate_completion_trg
  before insert or update
  on public.incubator_sessions
  for each row
  execute function public.incubator_sessions_validate_completion();

-- ----------------------------------------------------------------------------
-- 11. RUNTIME HELPERS AND RPCs
-- ----------------------------------------------------------------------------
create or replace function public.incubation_emit_notification(
  p_recipient_user_id uuid,
  p_session_id        bigint,
  p_type              text,
  p_payload           jsonb,
  p_dedupe_key        text
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $fn$
begin
  if p_recipient_user_id is null then
    return;
  end if;
  insert into public.incubation_notifications
    (recipient_user_id, session_id, type, payload, dedupe_key)
  values
    (p_recipient_user_id, p_session_id, p_type,
     coalesce(p_payload, '{}'::jsonb), p_dedupe_key)
  on conflict do nothing;
end;
$fn$;

create or replace function public.incubation_write_audit(
  p_session_id     bigint,
  p_action         text,
  p_target_user_id uuid,
  p_detail         jsonb
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $fn$
begin
  insert into public.incubation_access_audit
    (session_id, actor_user_id, action, target_user_id, detail)
  values
    (p_session_id, auth.uid(), p_action, p_target_user_id,
     coalesce(p_detail, '{}'::jsonb));
end;
$fn$;

-- Lazy expiry, invoked only after owner authorization inside the RPCs below.
-- Not a scheduler and not a cross-session maintenance entry point.
create or replace function public.incubation_expire_stale_invitations(
  p_session_id bigint default null
)
returns integer
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $fn$
declare
  v_count integer;
begin
  update public.incubation_memberships m
     set status = 'expired'
   where m.status = 'pending'
     and m.expires_at is not null
     and m.expires_at <= now()
     and (p_session_id is null or m.session_id = p_session_id);
  get diagnostics v_count = row_count;
  return v_count;
end;
$fn$;

create or replace function public.shared_invite_monitor(
  p_session_id bigint,
  p_email      text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $fn$
declare
  v_uid    uuid;
  v_email  text := lower(btrim(coalesce(p_email, '')));
  v_exist  public.incubation_memberships%rowtype;
  v_member public.incubation_memberships%rowtype;
begin
  v_uid := public.incubation_require_verified_uid();

  if not public.incubation_is_owner(p_session_id) then
    raise exception 'not_authorized';
  end if;

  perform 1 from public.incubator_sessions where id = p_session_id for update;

  if v_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' then
    raise exception 'invalid_email';
  end if;

  if v_email = public.incubation_current_verified_email() then
    raise exception 'invalid_email';
  end if;

  perform public.incubation_expire_stale_invitations(p_session_id);

  select * into v_exist
  from public.incubation_memberships m
  where m.session_id = p_session_id
    and m.invitee_email = v_email
    and m.status in ('pending', 'active')
  limit 1;

  if found then
    return jsonb_build_object(
      'status', v_exist.status,
      'deduplicated', true,
      'membership', public.incubation_membership_summary(v_exist)
    );
  end if;

  -- user_id is intentionally not pre-linked: creating an invitation must not
  -- reveal whether the email already has an account. Acceptance links it.
  insert into public.incubation_memberships
    (session_id, invitee_email, invited_by)
  values
    (p_session_id, v_email, v_uid)
  returning * into v_member;

  perform public.incubation_write_audit(
    p_session_id, 'invite', null,
    jsonb_build_object('membership_id', v_member.id, 'invitee_email', v_email)
  );

  return jsonb_build_object(
    'status', v_member.status,
    'deduplicated', false,
    'membership', public.incubation_membership_summary(v_member)
  );
exception
  when unique_violation then
    select * into v_exist
    from public.incubation_memberships m
    where m.session_id = p_session_id
      and m.invitee_email = v_email
      and m.status in ('pending', 'active')
    limit 1;
    if found then
      return jsonb_build_object(
        'status', v_exist.status,
        'deduplicated', true,
        'membership', public.incubation_membership_summary(v_exist)
      );
    end if;
    raise;
end;
$fn$;

-- Invitee-side discovery. The app can also read incubation_memberships directly
-- under the recipient RLS policy; this RPC is the reviewed stable contract and
-- returns effective (not persisted) expiry.
create or replace function public.shared_list_my_invitations()
returns jsonb
language plpgsql
stable
security definer
set search_path = pg_catalog, pg_temp
as $fn$
declare
  v_uid     uuid := public.incubation_require_verified_uid();
  v_email   text := public.incubation_current_verified_email();
  v_items   jsonb;
begin
  if v_email is null then
    raise exception 'email_not_verified';
  end if;

  select coalesce(
           jsonb_agg(
             jsonb_build_object(
               'id',            m.id,
               'session_id',    m.session_id::text,
               'invitee_email', m.invitee_email,
               'role',          m.role,
               'status',        case when m.status = 'pending' and m.expires_at <= now()
                                     then 'expired' else m.status end,
               'invited_at',    m.invited_at,
               'expires_at',    m.expires_at,
               'accepted_at',   m.accepted_at,
               'can_accept',    m.status = 'pending' and m.expires_at > now(),
               'session',       case when s.id is null then null else
                                  jsonb_build_object(
                                    'id',           s.id::text,
                                    'egg_type',     s.egg_type,
                                    'status',       s.status,
                                    'start_date',   s.start_date,
                                    'egg_quantity', s.egg_quantity
                                  ) end
             )
             order by m.invited_at desc, m.id
           ),
           '[]'::jsonb
         )
  into v_items
  from public.incubation_memberships m
  left join public.incubator_sessions s on s.id = m.session_id
  where m.invitee_email = v_email
    and (m.user_id is null or m.user_id = v_uid)
    and m.role = 'monitor'
    and m.status in ('pending', 'active');

  return jsonb_build_object('api_version', 1, 'invitations', v_items);
end;
$fn$;

-- -- DECISION REQUIRED: the projection above lets a not-yet-accepted invitee see
--   the batch species, status, start date and egg quantity. Decide whether that
--   is acceptable (needed to show "invitation to a Chicken batch") or whether an
--   unaccepted invitee should only see the batch id and species.

-- Access list. Fixes the count contract the app actually parses:
--   * monitor_count        = slots used (active + unexpired pending)  [legacy key]
--   * active_monitor_count = accepted active monitors only
--   * pending_invite_count = unexpired pending invitations
-- Expiry is persisted before counting when the caller is the owner.
create or replace function public.shared_list_access(p_session_id bigint)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $fn$
declare
  v_owner         boolean;
  v_owner_id      uuid;
  v_active_count  integer;
  v_pending_count integer;
  v_members       jsonb;
begin
  perform public.incubation_require_verified_uid();

  if not public.incubation_can_read(p_session_id) then
    raise exception 'not_authorized';
  end if;

  perform 1 from public.incubator_sessions where id = p_session_id for update;

  v_owner := public.incubation_is_owner(p_session_id);
  if v_owner then
    perform public.incubation_expire_stale_invitations(p_session_id);
  end if;

  select o.owner_user_id into v_owner_id
  from public.incubation_ownership o
  where o.session_id = p_session_id;

  select
    count(*) filter (where m.status = 'active'),
    count(*) filter (where m.status = 'pending' and m.expires_at > now())
  into v_active_count, v_pending_count
  from public.incubation_memberships m
  where m.session_id = p_session_id;

  select coalesce(
           jsonb_agg(
             case
               when v_owner or m.user_id = auth.uid() then
                 public.incubation_membership_summary(m)
               else
                 jsonb_build_object(
                   'id',           m.id,
                   'session_id',   m.session_id::text,
                   'invitee_email', '***@***',
                   'role',         m.role,
                   'status',       m.status,
                   'invited_at',   m.invited_at,
                   'accepted_at',  m.accepted_at,
                   'expires_at',   m.expires_at
                 )
             end
             order by m.invited_at, m.id
           ),
           '[]'::jsonb
         )
  into v_members
  from public.incubation_memberships m
  where m.session_id = p_session_id
    and (
      v_owner
      or m.user_id = auth.uid()
      or (m.status = 'active' and m.accepted_at is not null and m.role = 'monitor')
    );

  return jsonb_build_object(
    'session_id',           p_session_id::text,
    'is_owner',             v_owner,
    'monitor_limit',        5,
    'monitor_count',        v_active_count + v_pending_count,
    'active_monitor_count', v_active_count,
    'pending_invite_count', v_pending_count,
    -- D6: a monitor must not receive the owner's auth UUID. The id is only
    -- emitted to the owner; everyone else gets null plus an explicit redaction
    -- flag so a client can tell "not permitted" from "absent".
    -- Cross-component note: lib/services/shared_incubation_access_service.dart
    -- (~line 542) currently throws when owner_user_id is empty, so the monitor
    -- access list needs that parser relaxed to accept a redacted owner id before
    -- the APK depends on this response.
    'owner_user_id',        case when v_owner then v_owner_id end,
    'owner_user_id_redacted', not v_owner,
    'members',              v_members
  );
end;
$fn$;

create or replace function public.shared_accept_invitation(p_membership_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $fn$
declare
  v_uid      uuid := public.incubation_require_verified_uid();
  v_email    text := public.incubation_current_verified_email();
  v_session  bigint;
  v_owner    uuid;
  v_member   public.incubation_memberships%rowtype;
begin
  if v_email is null then
    raise exception 'email_not_verified';
  end if;

  select m.session_id into v_session
  from public.incubation_memberships m
  where m.id = p_membership_id
    and m.invitee_email = v_email
    and (m.user_id is null or m.user_id = v_uid);
  if not found then
    raise exception 'not_authorized';
  end if;

  perform 1 from public.incubator_sessions where id = v_session for update;

  select * into v_member
  from public.incubation_memberships m
  where m.id = p_membership_id
  for update;

  if v_member.invitee_email is distinct from v_email
     or (v_member.user_id is not null and v_member.user_id <> v_uid) then
    raise exception 'not_authorized';
  end if;

  if v_member.status = 'active' and v_member.user_id = v_uid then
    return jsonb_build_object(
      'status', 'active',
      'membership', public.incubation_membership_summary(v_member)
    );
  end if;

  if v_member.status = 'expired'
     or (v_member.status = 'pending' and v_member.expires_at <= now()) then
    raise exception 'invitation_expired';
  end if;

  if v_member.status <> 'pending' then
    raise exception 'invalid_state';
  end if;

  update public.incubation_memberships
     set status      = 'active',
         user_id     = v_uid,
         accepted_at = now()
   where id = v_member.id
  returning * into v_member;

  perform public.incubation_write_audit(
    v_session, 'accept', v_uid,
    jsonb_build_object('membership_id', v_member.id)
  );

  select o.owner_user_id into v_owner
  from public.incubation_ownership o
  where o.session_id = v_session;

  perform public.incubation_emit_notification(
    v_owner, v_session, 'invitation_accepted',
    jsonb_build_object('membership_id', v_member.id),
    'accepted:' || v_member.id::text
  );

  return jsonb_build_object(
    'status', 'active',
    'membership', public.incubation_membership_summary(v_member)
  );
end;
$fn$;

create or replace function public.shared_revoke_monitor(p_membership_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $fn$
declare
  v_uid     uuid := public.incubation_require_verified_uid();
  v_session bigint;
  v_member  public.incubation_memberships%rowtype;
begin
  select m.session_id into v_session
  from public.incubation_memberships m
  where m.id = p_membership_id;

  if not public.incubation_is_owner(v_session) then
    raise exception 'not_authorized';
  end if;

  perform 1 from public.incubator_sessions where id = v_session for update;

  select * into v_member
  from public.incubation_memberships m
  where m.id = p_membership_id
  for update;

  if v_member.status = 'revoked' then
    return jsonb_build_object(
      'status', 'already_revoked',
      'membership', public.incubation_membership_summary(v_member)
    );
  end if;

  if v_member.status not in ('pending', 'active') then
    raise exception 'invalid_state';
  end if;

  update public.incubation_memberships
     set status     = 'revoked',
         revoked_by = v_uid,
         revoked_at = now()
   where id = v_member.id
  returning * into v_member;

  perform public.incubation_write_audit(
    v_session, 'revoke', v_member.user_id,
    jsonb_build_object('membership_id', v_member.id)
  );

  perform public.incubation_emit_notification(
    v_member.user_id, v_session, 'access_revoked',
    jsonb_build_object('membership_id', v_member.id),
    'revoked:' || v_member.id::text
  );

  return jsonb_build_object(
    'status', 'revoked',
    'membership', public.incubation_membership_summary(v_member)
  );
end;
$fn$;

create or replace function public.shared_submit_result(
  p_session_id   bigint,
  p_eggs_hatched integer
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $fn$
declare
  v_uid      uuid := public.incubation_require_verified_uid();
  v_owner    uuid;
  v_is_owner boolean;
  v_result   public.incubation_results%rowtype;
begin
  if not public.incubation_can_read(p_session_id) then
    raise exception 'not_authorized';
  end if;

  perform 1 from public.incubator_sessions where id = p_session_id for update;

  if exists (
    select 1 from public.incubation_results r
    where r.session_id = p_session_id and r.status = 'pending_owner_confirmation'
  ) then
    raise exception 'open_result_exists';
  end if;

  v_is_owner := public.incubation_is_owner(p_session_id);

  select o.owner_user_id into v_owner
  from public.incubation_ownership o
  where o.session_id = p_session_id;

  insert into public.incubation_results
    (session_id, submitted_by, eggs_hatched, status, reviewed_by, reviewed_at)
  values
    (p_session_id, v_uid, p_eggs_hatched,
     case when v_is_owner then 'approved' else 'pending_owner_confirmation' end,
     case when v_is_owner then v_uid end,
     case when v_is_owner then now() end)
  returning * into v_result;

  perform public.incubation_write_audit(
    p_session_id, 'submit', v_uid,
    jsonb_build_object(
      'result_id', v_result.id,
      'eggs_hatched', v_result.eggs_hatched,
      'final', v_is_owner
    )
  );

  if v_is_owner then
    perform public.incubation_write_audit(
      p_session_id, 'approve', v_uid,
      jsonb_build_object('result_id', v_result.id, 'self_approved', true)
    );
  else
    perform public.incubation_emit_notification(
      v_owner, p_session_id, 'result_pending',
      jsonb_build_object('result_id', v_result.id),
      'result_pending:' || v_result.id::text
    );
  end if;

  return jsonb_build_object('status', v_result.status, 'result', to_jsonb(v_result));
end;
$fn$;

create or replace function public.shared_review_result(
  p_result_id uuid,
  p_approve   boolean,
  p_note      text default null
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $fn$
declare
  v_uid     uuid := public.incubation_require_verified_uid();
  v_session bigint;
  v_result  public.incubation_results%rowtype;
begin
  select r.session_id into v_session
  from public.incubation_results r
  where r.id = p_result_id;

  if not public.incubation_is_owner(v_session) then
    raise exception 'not_authorized';
  end if;

  perform 1 from public.incubator_sessions where id = v_session for update;

  select * into v_result
  from public.incubation_results r
  where r.id = p_result_id
  for update;

  if p_approve is null or v_result.status <> 'pending_owner_confirmation' then
    raise exception 'invalid_state';
  end if;

  update public.incubation_results
     set status      = case when p_approve then 'approved' else 'returned' end,
         reviewed_by = v_uid,
         reviewed_at = now(),
         review_note = p_note
   where id = v_result.id
  returning * into v_result;

  perform public.incubation_write_audit(
    v_session,
    case when p_approve then 'approve' else 'return' end,
    v_result.submitted_by,
    jsonb_build_object('result_id', v_result.id, 'review_note', p_note)
  );

  update public.incubation_notifications
     set action_state = 'actioned'
   where recipient_user_id = v_uid
     and dedupe_key = 'result_pending:' || v_result.id::text
     and action_state <> 'actioned';

  if v_result.submitted_by <> v_uid then
    perform public.incubation_emit_notification(
      v_result.submitted_by, v_session,
      case when p_approve then 'result_approved' else 'result_returned' end,
      jsonb_build_object('result_id', v_result.id, 'review_note', p_note),
      'reviewed:' || v_result.id::text
    );
  end if;

  return jsonb_build_object('status', v_result.status, 'result', to_jsonb(v_result));
end;
$fn$;

create or replace function public.shared_list_notifications(p_limit integer default 50)
returns jsonb
language plpgsql
stable
security definer
set search_path = pg_catalog, pg_temp
as $fn$
declare
  v_uid    uuid := public.incubation_require_verified_uid();
  v_items  jsonb;
  v_unread integer;
begin
  select coalesce(
           jsonb_agg(
             jsonb_build_object(
               'id',           n.id,
               'session_id',   n.session_id::text,
               'type',         n.type,
               'payload',      n.payload,
               'action_state', n.action_state,
               'created_at',   n.created_at
             )
             order by n.created_at desc, n.id
           ),
           '[]'::jsonb
         )
  into v_items
  from (
    select *
    from public.incubation_notifications
    where recipient_user_id = v_uid
    order by created_at desc, id
    limit least(greatest(coalesce(p_limit, 50), 1), 200)
  ) n;

  select count(*) into v_unread
  from public.incubation_notifications
  where recipient_user_id = v_uid and action_state = 'unread';

  return jsonb_build_object('notifications', v_items, 'unread_count', v_unread);
end;
$fn$;

create or replace function public.shared_mark_notification(
  p_notification_id uuid,
  p_state           text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $fn$
declare
  v_uid    uuid := public.incubation_require_verified_uid();
  v_notice public.incubation_notifications%rowtype;
begin
  if p_state is null or p_state not in ('unread', 'read', 'actioned', 'dismissed') then
    raise exception 'invalid_state';
  end if;

  update public.incubation_notifications
     set action_state = p_state
   where id = p_notification_id
     and recipient_user_id = v_uid
  returning * into v_notice;

  if not found then
    raise exception 'not_found';
  end if;

  -- Notification state never approves a result or changes membership/session.
  return jsonb_build_object(
    'id',           v_notice.id,
    'session_id',   v_notice.session_id::text,
    'type',         v_notice.type,
    'payload',      v_notice.payload,
    'action_state', v_notice.action_state,
    'created_at',   v_notice.created_at
  );
end;
$fn$;

-- Owner-only, sanitized audit projection (raw detail stays unreadable).
create or replace function public.shared_list_access_history(p_session_id bigint)
returns jsonb
language plpgsql
stable
security definer
set search_path = pg_catalog, pg_temp
as $fn$
declare
  v_uid    uuid := public.incubation_require_verified_uid();
  v_events jsonb;
begin
  if not public.incubation_is_owner(p_session_id) then
    raise exception 'not_authorized';
  end if;

  select coalesce(
           jsonb_agg(
             jsonb_build_object(
               'id',             a.id::text,
               'session_id',     a.session_id::text,
               'actor_user_id',  a.actor_user_id,
               'target_user_id', a.target_user_id,
               'action',         case when a.action in (
                                    'invite', 'accept', 'revoke', 'submit', 'approve',
                                    'return', 'invitation_expired', 'batch_settings_saved')
                                  then a.action else 'other' end,
               'created_at',     a.created_at
             )
             order by a.created_at, a.id
           ),
           '[]'::jsonb
         )
  into v_events
  from public.incubation_access_audit a
  where a.session_id = p_session_id;

  return jsonb_build_object(
    'api_version', 1,
    'session_id', p_session_id::text,
    'events', v_events
  );
end;
$fn$;

-- ----------------------------------------------------------------------------
-- 12. FUNCTION EXECUTE RESTRICTIONS
-- ----------------------------------------------------------------------------
-- Default PUBLIC EXECUTE on new functions is removed for every reviewed entry
-- point, then granted narrowly. Matches the reviewed 25/26 ACL result from the
-- TEST chain (trigger/internal helpers stay unexecutable by clients).
do $acl_fns$
declare
  f record;
begin
  for f in
    select p.oid::regprocedure as signature
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and (
        p.proname like 'shared\_%' escape '\'
        or p.proname like 'incubation\_%' escape '\'
        or p.proname like 'incubator\_%' escape '\'
        or p.proname like 'start\_%' escape '\'
        or p.proname like 'update\_incubation\_settings' escape '\'
      )
  loop
    execute format('revoke all privileges on function %s from public, anon, authenticated', f.signature);
  end loop;
end
$acl_fns$;

-- Policy helpers must be executable by the calling role because RLS expressions
-- run as that role.
grant execute on function public.incubation_is_verified_user(),
                          public.incubation_current_verified_email(),
                          public.incubation_is_owner(bigint),
                          public.incubation_is_active_monitor(bigint),
                          public.incubation_can_read(bigint),
                          public.incubation_session_is_claimed(bigint)
  to authenticated, service_role;

grant execute on function public.shared_list_my_invitations(),
                          public.shared_list_access(bigint),
                          public.shared_invite_monitor(bigint, text),
                          public.shared_accept_invitation(uuid),
                          public.shared_revoke_monitor(uuid),
                          public.shared_submit_result(bigint, integer),
                          public.shared_review_result(uuid, boolean, text),
                          public.shared_list_notifications(integer),
                          public.shared_mark_notification(uuid, text),
                          public.shared_list_access_history(bigint)
  to authenticated;

-- Start and settings stay server-only. Start is disabled for clients in this
-- stage; these signatures exist only if the reviewed per-batch migration was
-- applied, which it is not on MAIN (asserted in section 13).
do $start_gate$
begin
  if to_regprocedure('public.start_incubation(text,integer,timestamp,numeric,numeric,integer)') is not null then
    revoke all on function public.start_incubation(text,integer,timestamp,numeric,numeric,integer)
      from public, anon, authenticated;
    grant execute on function public.start_incubation(text,integer,timestamp,numeric,numeric,integer)
      to service_role;
    raise notice 'start_incubation present: EXECUTE restricted to service_role';
  else
    raise notice 'start_incubation absent: no client Start path exists';
  end if;

  if to_regprocedure('public.update_incubation_settings(bigint,text,numeric,numeric,integer)') is not null then
    revoke all on function public.update_incubation_settings(bigint,text,numeric,numeric,integer)
      from public, anon, authenticated;
    grant execute on function public.update_incubation_settings(bigint,text,numeric,numeric,integer)
      to service_role;
    raise notice 'update_incubation_settings present: EXECUTE restricted to service_role';
  else
    raise notice 'update_incubation_settings absent: no client settings path exists';
  end if;
end
$start_gate$;

-- -- DECISION REQUIRED: whether stage C installs the reviewed per-batch RPC pair
--   at all. Its bytes exist only in local git objects
--   (3fe5d93:20261205000000...), not in the handed-over working trees, and its
--   reviewed body depends on SEC-01 columns MAIN does not have. This draft
--   therefore installs neither function and only guarantees that a client
--   cannot execute them. Keep Start disabled until the Stage D+ contract exists.

-- ----------------------------------------------------------------------------
-- 13. POSTCONDITIONS (always evaluated, same transaction)
-- ----------------------------------------------------------------------------
do $post$
declare
  v_batch    public.incubator_sessions%rowtype;
  v_missing  text;
  v_leaks    text;
  v_policies text[];
  v_sessions integer;
  v_settings integer;
begin
  foreach v_missing in array array[
    'incubation_ownership', 'incubation_memberships', 'incubation_results',
    'incubation_notifications', 'incubation_access_audit'
  ] loop
    if to_regclass(format('public.%I', v_missing)) is null then
      raise exception 'postcondition_failed: missing table public.%', v_missing;
    end if;
  end loop;

  if not exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'incubator_sessions'
      and column_name = 'owner_user_id'
  ) then
    raise exception 'postcondition_failed: incubator_sessions.owner_user_id missing';
  end if;

  if not exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'active_settings'
      and column_name = 'session_id'
  ) then
    raise exception 'postcondition_failed: active_settings.session_id missing';
  end if;

  -- RLS must actually be enabled, otherwise the scoped policies are no-ops.
  select string_agg(c.relname, ', ')
  into v_leaks
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public'
    and c.relkind in ('r', 'p')
    and not c.relrowsecurity
    and c.relname in (
      'incubator_sessions', 'active_settings', 'sensor_readings', 'incubator_presets',
      'trusted_devices', 'device_batch_links', 'incubation_sensor_readings',
      'ingest_nonces', 'incubation_ownership', 'incubation_memberships',
      'incubation_results', 'incubation_notifications', 'incubation_access_audit');
  if v_leaks is not null then
    raise exception 'postcondition_failed: RLS is disabled on: %', v_leaks;
  end if;

  if exists (
    select 1 from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relname = 'active_settings_singleton'
  ) then
    raise exception 'postcondition_failed: global settings singleton index still present';
  end if;

  if not exists (
    select 1 from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relname = 'incubator_sessions_single_active'
  ) then
    raise exception 'postcondition_failed: global one-active guard is absent';
  end if;

  -- The exact production policy names must be gone.
  foreach v_missing in array array[
    'trusted_devices_select_authenticated',
    'device_batch_links_select_authenticated',
    'incubation_sensor_readings_select_authenticated',
    'Anyone can read sessions',
    'Anyone can insert sessions',
    'Only complete active sessions',
    'Anyone can read active settings',
    'Anyone can insert active settings',
    'Anyone can update active settings',
    'Authenticated users can read settings',
    'Authenticated users can insert settings',
    'Authenticated users can update settings',
    'Anyone can insert sensor readings'
  ] loop
    if exists (
      select 1 from pg_policies
      where schemaname = 'public' and policyname = v_missing
    ) then
      raise exception 'postcondition_failed: permissive policy % still present', v_missing;
    end if;
  end loop;

  -- D7: a read-all policy can be re-added later in an equivalent spelling
  -- (`(1 = 1)`, `(true OR false)`, `x IS NOT NULL OR true`), so testing the
  -- literal string 'true' is not enough. Two checks:
  --   1. the exact post-change policy inventory on the 13 tables
  --      (name | command | role) must match, so any added/renamed policy fails;
  --   2. every predicate on the 11 scoped tables is normalised (lower-case,
  --      casts and whitespace/parentheses removed) and rejected if it reduces to
  --      a trivially-true form. This is a detector for known spellings, not a
  --      theorem prover; the inventory check is the primary guard.
  select array_agg(format('%s|%s|%s|%s', tablename, policyname, cmd, array_to_string(roles, ','))
                   order by tablename, policyname)
  into v_policies
  from pg_policies
  where schemaname = 'public'
    and tablename in (
      'active_settings', 'incubator_presets', 'incubator_sessions',
      'sensor_readings', 'trusted_devices', 'device_batch_links',
      'incubation_sensor_readings', 'ingest_nonces', 'incubation_ownership',
      'incubation_memberships', 'incubation_results', 'incubation_notifications',
      'incubation_access_audit');

  if v_policies is distinct from array[
    'active_settings|active_settings_select_batch|SELECT|authenticated',
    'device_batch_links|device_batch_links_select_owner_or_monitor|SELECT|authenticated',
    'incubation_memberships|incubation_memberships_select_owner_or_member|SELECT|authenticated',
    'incubation_notifications|incubation_notifications_select_recipient|SELECT|authenticated',
    'incubation_ownership|incubation_ownership_select_owner|SELECT|authenticated',
    'incubation_results|incubation_results_select_owner_or_monitor|SELECT|authenticated',
    'incubation_sensor_readings|incubation_sensor_readings_select_owner_or_monitor|SELECT|authenticated',
    'incubator_presets|Anyone can read presets|SELECT|public',
    'incubator_sessions|incubator_sessions_select_owner_or_monitor|SELECT|authenticated',
    'incubator_sessions|incubator_sessions_update_owner_completion|UPDATE|authenticated',
    'ingest_nonces|ingest_nonces_select_none|SELECT|authenticated',
    'sensor_readings|Anyone can read sensor readings|SELECT|public',
    'trusted_devices|trusted_devices_select_owner_or_monitor|SELECT|authenticated'
  ]::text[] then
    raise exception 'postcondition_failed: unexpected policy inventory: %',
      coalesce(array_to_string(v_policies, ' ; '), '(none)');
  end if;

  select string_agg(format('%s.%s', p.tablename, p.policyname), ', ')
  into v_leaks
  from (
    select tablename,
           policyname,
           regexp_replace(regexp_replace(lower(coalesce(qual, '')), '::(text|boolean|bool)', '', 'g'),
                          '[[:space:]()]', '', 'g') as q,
           regexp_replace(regexp_replace(lower(coalesce(with_check, '')), '::(text|boolean|bool)', '', 'g'),
                          '[[:space:]()]', '', 'g') as w
    from pg_policies
    where schemaname = 'public'
      and tablename in (
        'incubator_sessions', 'active_settings', 'trusted_devices',
        'device_batch_links', 'incubation_sensor_readings', 'ingest_nonces',
        'incubation_ownership', 'incubation_memberships', 'incubation_results',
        'incubation_notifications', 'incubation_access_audit')
  ) p
  where p.q in ('true', 't', '1=1', 'trueorfalse', 'falseortrue')
     or p.q like '%ortrue'
     or p.q like 'trueor%'
     or p.w in ('true', 't', '1=1', 'trueorfalse', 'falseortrue')
     or p.w like '%ortrue'
     or p.w like 'trueor%';

  if v_leaks is not null then
    raise exception 'postcondition_failed: permissive predicate remains on: %', v_leaks;
  end if;

  -- Protected batch facts unchanged, id 4 still absent, no batch created.
  select * into v_batch from public.incubator_sessions where id = 5;
  if not found
     or v_batch.egg_type is distinct from 'Chicken'
     or v_batch.egg_quantity is distinct from 6
     or v_batch.eggs_hatched is distinct from 4
     or v_batch.status is distinct from 'Completed'
     or v_batch.start_date is distinct from timestamp '2026-10-26 00:00:00'
     or v_batch.end_date is distinct from timestamptz '2026-11-18 00:00:00+00' then
    raise exception 'postcondition_failed: batch 5 changed';
  end if;

  if exists (select 1 from public.incubator_sessions where id = 4) then
    raise exception 'postcondition_failed: id 4 exists';
  end if;

  select count(*) into v_sessions from public.incubator_sessions;
  if v_sessions <> 1 then
    raise exception 'postcondition_failed: session count changed to %', v_sessions;
  end if;

  select count(*) into v_settings from public.active_settings;
  if v_settings <> 1 then
    raise exception 'postcondition_failed: settings row count changed to %', v_settings;
  end if;

  if exists (select 1 from public.active_settings where session_id is not null) then
    raise exception 'postcondition_failed: legacy settings row was linked to a batch';
  end if;

  if not exists (
    select 1 from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relname = 'device_batch_links_one_active_per_device'
  ) then
    raise exception 'postcondition_failed: one-active-device-link index missing';
  end if;

  if to_regprocedure('public.start_incubation(text,integer,timestamp,numeric,numeric,integer)') is not null then
    if has_function_privilege('authenticated',
         'public.start_incubation(text,integer,timestamp,numeric,numeric,integer)', 'EXECUTE') then
      raise exception 'postcondition_failed: authenticated can execute start_incubation';
    end if;
  end if;

  if has_function_privilege('anon', 'public.shared_list_access(bigint)', 'EXECUTE') then
    raise exception 'postcondition_failed: anon can execute shared_list_access';
  end if;
end
$post$;

commit;
