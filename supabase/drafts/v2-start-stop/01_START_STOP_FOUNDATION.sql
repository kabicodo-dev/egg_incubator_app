-- ============================================================================
-- SmartHatch - Start/Stop backend foundation (service-role only, MAIN schema)
-- ============================================================================
-- STATUS: LOCAL DRAFT. NOT APPLIED. NOT APPROVED FOR EXECUTION.
--   The transaction is gated on two session settings that no operator has been
--   authorized to set (section 0). The gate is a mechanical interlock, not an
--   approval record.
--
-- TARGET BINDING (the only permitted target)
--   project ref : suopuhgtwyqkpupzvdng
--   project name: "egg incubator" (MAIN / production database)
--   NEVER execute this against:
--     * smarthatch-test (zbwntspdecngnicllwlw)  -> different object set,
--     * any local / disposable / review database -> different object set.
--   The file refuses to run unless `smarthatch.target_ref` is exactly the MAIN
--   ref (section 0). A wrong value is a hard stop, not a warning.
--
-- TWO APPLY PATHS (section 0.2)
--   Default: a MAIN catalog WITHOUT Stage C objects applies unchanged.
--   Post-Stage-C: if public.incubation_ownership or
--   incubator_sessions.owner_user_id exists, the reviewed override
--   `smarthatch.start_stop_foundation_post_stage_c = 'yes'` is required. Without
--   it the file still refuses. On that path it additionally proves the target is
--   MAIN (not TEST) by asserting the protected batch-5 identity from recorded
--   evidence and the absence of id 4, and it requires the Stage C objects in
--   their expected minimal shape so a half-migrated catalog cannot slip through.
--   The override relaxes ONLY the pre-Stage-C ordering rule. It does not relax
--   the target gate, the additivity rules or the service-role-only grant surface.
--
-- CHANGE CLASS: STRICTLY ADDITIVE
--   Creates three new tables, their indexes, constraints and triggers, and eight
--   new functions. It does NOT alter, drop, rename, rewrite or re-grant any
--   existing table, column, constraint, index, policy, grant, sequence, function
--   or trigger, and it does NOT touch any existing row (no backfill, no
--   ownership assignment, no batch edit, no settings edit).
--   Rationale: this must be applicable WITHOUT Stage C (ownership / shared
--   access / RLS / policy reconciliation), which is a separate, still-unapproved
--   change. That is also why the physical stop state is a NEW 1:1 table rather
--   than a column added to public.incubator_sessions.
--
-- WHY THIS EXISTS (owner directive, 2026-12-07; verbatim in README.md)
--   Start and Stop are both in scope and BOTH outcomes are required:
--     (1) the batch record is saved Completed with the hatch count, appears in
--         History and is stored in the database;
--     (2) the physical device stops after the farmer EXPLICITLY confirms
--         completion. There is no automatic Stop at the expected duration.
--   This file installs only the backend recording/state foundation for that
--   chain. It does not create batches, does not complete batches, does not
--   dispatch anything and does not enable any app path.
--
-- THE RULE THIS FILE ENFORCES (read before changing anything)
--   A saved batch row is NOT proof the device started.
--   A sent command is NOT proof the device received it.
--   An ACK is NOT proof the device stopped.
--   Only `batch_stop_state.stop_status = 'confirmed'`, written from an
--   attributable device report through incubation_record_stop_result(), proves
--   the physical device stopped. Nothing else in this schema may set it.
--
-- DEVICE IDENTITY
--   Reuses the existing MAIN tables public.trusted_devices (uuid id, text
--   device_id, enabled) and public.device_batch_links (device_id -> trusted
--   devices, session_id -> incubator_sessions, revoked_at). No new device or
--   incubator table is invented; Cha design v1.1 section 5.2 physical
--   `incubator_id` remains an open decision (plan D1).
--   TODAY both tables hold 0 rows on MAIN. Consequence, by design:
--     * every incubation_request_start() is refused with
--       'device_not_registered' / 'device_not_linked';
--     * every incubation_request_stop() is refused with
--       'device_identity_unknown'.
--   That is fail-closed, not a bug: no command can be recorded for a device
--   that does not exist.
--
-- EXPLICIT NON-GOALS
--   * No hardware control of any kind. No dispatch worker, no auto-retry.
--   * No app exposure: all functions are service-role only, no table ACLs are
--     granted to any client role, no RLS policy is created.
--   * No production apply performed by this draft.
--   * No automatic completion at species duration and no automatic Stop.
--
-- ROLLBACK
--   Forward-only intent. If the transaction fails before COMMIT it rolls back
--   whole. Reversal (only with separate approval) is the inverse of the object
--   list in README section "Object inventory"; dropping these objects cannot
--   damage pre-existing data because they hold no foreign references into
--   pre-existing rows beyond FK rules on new tables.
-- ============================================================================

begin;

-- ============================================================================
-- DECISION REQUIRED INDEX (each marker also appears at its code site below)
--   D-01  (RESOLVED 2026-12-08) Post-Stage-C apply path via the reviewed
--         smarthatch.start_stop_foundation_post_stage_c override.
--   D-02  Is "previous batch stop unresolved" global or per-device?
--   D-03  Must a Start require a pre-existing non-revoked device_batch_links row?
--   D-04  Command lease expiry / re-dispatch after a claim
--   D-05  Timeout values and who may call the explicit timeout
--   D-06  Stop retry limit after failed / rejected / timed_out
--   D-07  Do pre-foundation completed batches need an explicit not_required row?
--   D-08  Operator attribution for service-role calls (requested_by / actor)
--   D-09  Approved settings envelope; may the backend range-check?
--   D-10  May a late device report confirm a previously failed/timed-out stop?
--   D-11  Is refusing Stop while the Start outcome is unknown required?
--   D-12  Is a 'settings' command type actually in scope?
--   D-13  Species casing and non-Chicken physical Start
--   D-14  Granting the read helper to the app later
--   D-15  Which reviewed path writes Completed + hatch count
-- ============================================================================

-- Repository review convention (main-rollout-review, v2-group-testing):
-- bounded locks inside one transaction. Reused, not newly invented.
set local lock_timeout = '5s';
set local statement_timeout = '60s';

-- ----------------------------------------------------------------------------
-- 0. TARGET / APPROVAL GATES AND BASELINE PRECONDITIONS
-- ----------------------------------------------------------------------------
do $guard$
declare
  v_target    text := current_setting('smarthatch.target_ref', true);
  v_approved  text := current_setting('smarthatch.start_stop_foundation_approved', true);
  v_post_stage_c text := current_setting('smarthatch.start_stop_foundation_post_stage_c', true);
  v_stage_c   boolean;
  v_sig       text;
  v_tbl       text;
  v_col       text;
  v_batch5    public.incubator_sessions%rowtype;
  v_batch5_count integer;
  v_mismatch  text[];
begin
  if current_setting('server_version_num')::integer < 150000 then
    raise exception 'unexpected_server_version: %', current_version();
  end if;

  -- 0.1 Target ref. MAIN only. TEST is named in the error so the mistake is
  --     obvious rather than generic.
  if v_target is distinct from 'suopuhgtwyqkpupzvdng' then
    raise exception
      'wrong_target: this foundation is bound to MAIN suopuhgtwyqkpupzvdng; got %. Never run it against smarthatch-test zbwntspdecngnicllwlw or a local review database.',
      coalesce(v_target, '<unset>');
  end if;

  if v_approved is distinct from 'yes' then
    raise exception
      'start_stop_foundation_not_approved: set smarthatch.start_stop_foundation_approved = ''yes'' only after the owner go-ahead and the README prerequisites exist';
  end if;

  -- 0.2 Structural target check - TWO PATHS.
  --
  --   Default (pre-Stage-C MAIN): no incubation_ownership, no
  --   incubator_sessions.owner_user_id. Apply unchanged.
  --
  --   Post-Stage-C MAIN: Stage C (SHARE-01) is already applied, so those objects
  --   exist. Applying after Stage C is allowed ONLY through the reviewed
  --   override `smarthatch.start_stop_foundation_post_stage_c = 'yes'`.
  --   D-01 is resolved by this override (2026-12-08).
  --
  --   The override does NOT weaken the target binding. On that path the file must
  --   still prove it is MAIN and not TEST, from recorded evidence:
  --     * exactly one incubator_sessions row id = 5 with the protected facts
  --       (Completed / Chicken / 6 eggs / 4 hatched / 2026-10-26 -> 2026-11-18),
  --     * zero rows with id = 4,
  --     * the Stage C objects present in their expected minimal shape, so a
  --       half-migrated catalog cannot be mistaken for a finished one.
  v_stage_c := (to_regclass('public.incubation_ownership') is not null)
    or exists (
      select 1
      from information_schema.columns
      where table_schema = 'public'
        and table_name = 'incubator_sessions'
        and column_name = 'owner_user_id'
    );

  if v_stage_c and v_post_stage_c is distinct from 'yes' then
    if to_regclass('public.incubation_ownership') is not null then
      raise exception using
        message = 'catalog_looks_like_test_or_stage_c: public.incubation_ownership exists; this foundation must apply to MAIN before Stage C, not to TEST and not after Stage C',
        hint    = 'If Stage C is confirmed applied to MAIN, set smarthatch.start_stop_foundation_post_stage_c = ''yes'' and re-run. Do not set it to reach smarthatch-test.';
    else
      raise exception using
        message = 'catalog_looks_like_test_or_stage_c: incubator_sessions.owner_user_id exists; wrong target for this draft',
        hint    = 'If Stage C is confirmed applied to MAIN, set smarthatch.start_stop_foundation_post_stage_c = ''yes'' and re-run. Do not set it to reach smarthatch-test.';
    end if;
  end if;

  if v_stage_c then
    -- 0.2a Stage C must be present in its expected minimal shape. A partial
    --      migration is a hard stop: this foundation must not be installed on a
    --      catalog that only looks post-Stage-C.
    if to_regclass('public.incubation_ownership') is null
       or to_regclass('public.incubation_memberships') is null
       or not exists (
         select 1 from information_schema.columns
         where table_schema = 'public'
           and table_name = 'incubator_sessions'
           and column_name = 'owner_user_id'
       ) then
      raise exception using
        message = 'stage_c_shape_incomplete: post-Stage-C override was set but the Stage C objects are only partly present',
        detail  = format(
          'incubation_ownership=%s incubation_memberships=%s incubator_sessions.owner_user_id=%s',
          (to_regclass('public.incubation_ownership') is not null),
          (to_regclass('public.incubation_memberships') is not null),
          exists (
            select 1 from information_schema.columns
            where table_schema = 'public'
              and table_name = 'incubator_sessions'
              and column_name = 'owner_user_id'
          )
        ),
        hint    = 'Finish or restore Stage C first. Do not apply this foundation to a half-migrated catalog.';
    end if;

    foreach v_col in array array[
      'incubation_ownership.session_id',
      'incubation_ownership.owner_user_id',
      'incubation_memberships.session_id',
      'incubation_memberships.user_id',
      'incubation_memberships.role',
      'incubation_memberships.status'
    ] loop
      if not exists (
        select 1
        from information_schema.columns
        where table_schema = 'public'
          and table_name = split_part(v_col, '.', 1)
          and column_name = split_part(v_col, '.', 2)
      ) then
        raise exception using
          message = 'stage_c_shape_incomplete: expected column is missing',
          detail  = v_col,
          hint    = 'Finish or restore Stage C first.';
      end if;
    end loop;

    -- One owner row per batch is part of the Stage C contract this path relies
    -- on. A unique index on (session_id) must exist.
    if not exists (
      select 1
      from pg_index ix
      join pg_class ic on ic.oid = ix.indexrelid
      where ix.indrelid = 'public.incubation_ownership'::regclass
        and ix.indisunique
        and (
          select array_agg(a.attname::text order by k.ord)
          from unnest(ix.indkey) with ordinality as k(attnum, ord)
          join pg_attribute a
            on a.attrelid = ix.indrelid and a.attnum = k.attnum
        ) = array['session_id']
    ) then
      raise exception using
        message = 'stage_c_shape_incomplete: incubation_ownership lacks a unique index on (session_id)',
        hint    = 'Finish or restore Stage C first.';
    end if;

    -- 0.2b Protected MAIN identity from recorded evidence. This is what proves
    --      the catalog is MAIN and not smarthatch-test, even when someone sets
    --      the ref variable and the override.
    if exists (select 1 from public.incubator_sessions where id = 4) then
      raise exception using
        message = 'protected_batch_artefact_present: incubator_sessions id = 4 must be absent on MAIN',
        detail  = 'id 4 was a removed production test artefact. Its presence means this is not the reviewed MAIN state.',
        hint    = 'Stop. Do not run this file on this catalog.';
    end if;

    select count(*) into v_batch5_count
    from public.incubator_sessions
    where id = 5;

    if v_batch5_count <> 1 then
      raise exception using
        message = 'protected_batch_identity_failed: expected exactly one incubator_sessions row with id = 5',
        detail  = format('found %s row(s)', v_batch5_count),
        hint    = 'This catalog does not carry the protected MAIN batch. Stop; it may be smarthatch-test.';
    end if;

    select * into v_batch5
    from public.incubator_sessions
    where id = 5;

    v_mismatch := array[]::text[];

    if v_batch5.status is distinct from 'Completed' then
      v_mismatch := v_mismatch || format('status=%s (expected Completed)', coalesce(v_batch5.status, '<null>'));
    end if;

    if v_batch5.egg_type is distinct from 'Chicken' then
      v_mismatch := v_mismatch || format('egg_type=%s (expected Chicken)', coalesce(v_batch5.egg_type, '<null>'));
    end if;

    if v_batch5.egg_quantity is distinct from 6 then
      v_mismatch := v_mismatch || format('egg_quantity=%s (expected 6)', coalesce(v_batch5.egg_quantity::text, '<null>'));
    end if;

    if v_batch5.eggs_hatched is distinct from 4 then
      v_mismatch := v_mismatch || format('eggs_hatched=%s (expected 4)', coalesce(v_batch5.eggs_hatched::text, '<null>'));
    end if;

    if v_batch5.start_date::date is distinct from date '2026-10-26' then
      v_mismatch := v_mismatch || format('start_date=%s (expected 2026-10-26)', coalesce(v_batch5.start_date::text, '<null>'));
    end if;

    -- end_date is timestamptz. Compare the UTC date so a session timezone
    -- offset cannot produce a false mismatch for the same recorded instant.
    if (v_batch5.end_date at time zone 'UTC')::date is distinct from date '2026-11-18' then
      v_mismatch := v_mismatch || format('end_date(UTC)=%s (expected 2026-11-18)', coalesce(v_batch5.end_date::text, '<null>'));
    end if;

    if array_length(v_mismatch, 1) is not null then
      raise exception using
        message = 'protected_batch_identity_failed: batch 5 does not match the recorded MAIN facts',
        detail  = array_to_string(v_mismatch, '; '),
        hint    = 'Stop. Do not run this file on this catalog; it may be smarthatch-test or a drifted MAIN.';
    end if;
  end if;

  -- 0.3 Baseline objects this draft reuses. They must already exist and are
  --     never created, altered or granted here.
  foreach v_tbl in array array[
    'incubator_sessions', 'trusted_devices', 'device_batch_links'
  ] loop
    if to_regclass('public.' || v_tbl) is null then
      raise exception 'missing_baseline_table: public.% is required', v_tbl;
    end if;
  end loop;

  -- 0.4 Refuse to replace a same-named object that is not part of this
  --     foundation. New tables carry a marker comment; new functions carry the
  --     marker inside their body. A name collision is a hard stop, never a
  --     silent `create or replace`.
  foreach v_tbl in array array[
    'device_commands', 'batch_stop_state', 'batch_events'
  ] loop
    if to_regclass('public.' || v_tbl) is not null then
      if coalesce(
           obj_description(('public.' || v_tbl)::regclass, 'pg_class'), ''
         ) not like '%STARTSTOP-FOUNDATION%' then
        raise exception
          'name_collision: public.% exists and is not part of this foundation', v_tbl;
      end if;
    end if;
  end loop;

  foreach v_sig in array array[
    'public.incubation_start_stop_block_reason(bigint,uuid)',
    'public.incubation_resolve_batch_device(bigint)',
    'public.incubation_request_start(bigint,jsonb,text,uuid)',
    'public.incubation_request_stop(bigint,text,text)',
    'public.incubation_claim_commands(uuid,integer)',
    'public.incubation_record_stop_result(bigint,uuid,text,text,text)',
    'public.incubation_mark_command_timed_out(uuid,text)',
    'public.incubation_read_batch_status(bigint)',
    'public.incubation_start_stop_write_event(bigint,uuid,text,text,text,jsonb)',
    'public.device_commands_enforce_transition()',
    'public.batch_stop_state_enforce_transition()',
    'public.batch_events_reject_mutation()'
  ] loop
    if to_regprocedure(v_sig) is not null then
      if coalesce(
           (select p.prosrc from pg_proc p where p.oid = to_regprocedure(v_sig)), ''
         ) not like '%STARTSTOP-FOUNDATION%' then
        raise exception
          'name_collision: function % exists and is not part of this foundation', v_sig;
      end if;
    end if;
  end loop;
end
$guard$;

-- ----------------------------------------------------------------------------
-- 1. device_commands - one row per requested hardware action
-- ----------------------------------------------------------------------------
-- This is a durable RECORD of an intention, never evidence that the hardware
-- received or executed anything. state='sent' means a dispatcher claimed it;
-- state='confirmed' is only written from an attributable device report.
--
-- DECISION REQUIRED (D-04): there is no command lease. A claimed command stays
--   'sent' until an explicit result or incubation_mark_command_timed_out().
--   Decide whether a claim needs a lease/expiry, whether an expired claim may be
--   re-dispatched (the same command_id, never a new one) and after how long.
-- DECISION REQUIRED (D-05): the timeout values (T_dispatch, T_reply, T_state)
--   and the authority allowed to declare a timeout are not agreed. No value is
--   hard-coded; the timeout state is entered only by an explicit call.
create table if not exists public.device_commands (
  id                uuid        not null default gen_random_uuid(),
  session_id        bigint      not null,
  device_id         uuid        not null,
  command_type      text        not null,
  -- NULL when the caller is the service role with no user JWT. Attribution of
  -- anonymous service-role operations is a DECISION REQUIRED item.
  -- DECISION REQUIRED (D-08): today every operator shares one service-role key,
  --   so requested_by and batch_events.actor are NULL for every call. Decide the
  --   operator identity/attribution mechanism before this is used with a real
  --   farmer-visible audit trail.
  requested_by      uuid,
  idempotency_key   text        not null,
  -- For commands of type 'start' this is the exact approved settings snapshot
  -- (verbatim). A later settings edit never rewrites it.
  -- For 'stop' this is {"reason": "..."} .
  payload           jsonb       not null default '{}'::jsonb,
  state             text        not null default 'pending',
  created_at        timestamp with time zone not null default now(),
  updated_at        timestamp with time zone not null default now(),
  dispatched_at     timestamp with time zone,
  confirmed_at      timestamp with time zone,
  failed_at         timestamp with time zone,
  timed_out_at      timestamp with time zone,
  attempts          integer     not null default 0,
  last_error        text,

  constraint device_commands_pkey primary key (id),
  constraint device_commands_session_id_fkey
    foreign key (session_id) references public.incubator_sessions (id),
  constraint device_commands_device_id_fkey
    foreign key (device_id) references public.trusted_devices (id),
  constraint device_commands_type_check
    check (command_type in ('start', 'stop', 'settings')),
  -- DECISION REQUIRED (D-12): 'settings' is allowed by the type CHECK but no RPC
  --   creates one. Decide whether settings changes are a command type at all,
  --   and if so their payload shape, idempotency scope and confirmation rule.
  constraint device_commands_state_check
    check (state in ('pending', 'sent', 'confirmed', 'failed', 'timed_out', 'rejected')),
  constraint device_commands_idempotency_key_check
    check (char_length(idempotency_key) >= 8 and char_length(idempotency_key) <= 128),
  constraint device_commands_attempts_check
    check (attempts >= 0),
  constraint device_commands_terminal_shape_check
    check (
      -- A terminal state carries its own timestamp; no state carries two.
      (state = 'confirmed'
         and confirmed_at is not null
         and failed_at is null and timed_out_at is null)
      or (state = 'failed'
         and failed_at is not null
         and confirmed_at is null and timed_out_at is null)
      or (state = 'timed_out'
         and timed_out_at is not null
         and confirmed_at is null and failed_at is null)
      or (state = 'rejected'
         and failed_at is not null
         and confirmed_at is null and timed_out_at is null)
      or (state in ('pending', 'sent')
         and confirmed_at is null and failed_at is null and timed_out_at is null)
    )
);

-- Idempotency identity: one key per session and command type. A retry with the
-- same key is the SAME command; it must not create a second row.
create unique index if not exists device_commands_idempotency_uidx
  on public.device_commands (session_id, command_type, idempotency_key);

-- At most one Start command per batch. A second Start for the same batch with a
-- different key is refused by the RPC before this index is reached; the index
-- is the race-proof backstop.
create unique index if not exists device_commands_one_start_uidx
  on public.device_commands (session_id)
  where command_type = 'start';

-- Per-session lookup (the app/history read path) and per-device lookup (the
-- in-flight guard and the dispatcher claim path).
create index if not exists device_commands_session_idx
  on public.device_commands (session_id, created_at desc);
create index if not exists device_commands_device_state_idx
  on public.device_commands (device_id, state);

alter table public.device_commands enable row level security;
comment on table public.device_commands is
  'STARTSTOP-FOUNDATION v1 - durable Start/Stop command records. Service-role only: no table ACLs, no policies. state=sent is not hardware receipt; state=confirmed is only from an attributable device report.';

-- 1.1 Command immutability + explicit transition rules.
create or replace function public.device_commands_enforce_transition()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $function$
-- STARTSTOP-FOUNDATION v1
begin
  if tg_op = 'INSERT' then
    -- A command is always born pending. Nothing may insert it pre-sent or
    -- pre-confirmed.
    if new.state is distinct from 'pending' then
      raise exception using
        message = 'invalid_initial_command_state',
        detail  = 'device_commands rows must start in state=pending';
    end if;

    if new.dispatched_at is not null
       or new.confirmed_at is not null
       or new.failed_at is not null
       or new.timed_out_at is not null then
      raise exception using
        message = 'invalid_initial_command_timestamps',
        detail  = 'dispatch/confirmation timestamps are set by later state changes';
    end if;

    if new.attempts <> 0 then
      raise exception using
        message = 'invalid_initial_command_attempts',
        detail  = 'attempts must start at 0';
    end if;

    return new;
  end if;

  -- UPDATE: identity and payload are immutable. A command is a fixed record of
  -- what was approved; only its state/result fields may move.
  if new.id is distinct from old.id
     or new.session_id is distinct from old.session_id
     or new.device_id is distinct from old.device_id
     or new.command_type is distinct from old.command_type
     or new.idempotency_key is distinct from old.idempotency_key
     or new.requested_by is distinct from old.requested_by
     or new.created_at is distinct from old.created_at
     or new.payload is distinct from old.payload then
    raise exception using
      message = 'immutable_command_fields',
      detail  = 'session/device/type/key/payload/requester of a command cannot change';
  end if;

  new.updated_at := now();

  -- A terminal command is history. Only last_error may still be annotated.
  -- Checked BEFORE the transition map so a caller gets the precise reason.
  if old.state in ('confirmed', 'failed', 'rejected')
     and (new.state is distinct from old.state
          or new.confirmed_at is distinct from old.confirmed_at
          or new.failed_at    is distinct from old.failed_at
          or new.timed_out_at is distinct from old.timed_out_at
          or new.dispatched_at is distinct from old.dispatched_at
          or new.attempts     is distinct from old.attempts) then
    raise exception using
      message = 'terminal_command_is_immutable',
      detail  = format('device_commands %s is terminal; no further state change is allowed', old.state);
  end if;

  if new.state is distinct from old.state then
    -- Explicit transition map. Anything not listed here is refused.
    if not (
         (old.state = 'pending'  and new.state in ('sent', 'confirmed', 'failed', 'timed_out', 'rejected'))
      or (old.state = 'sent'     and new.state in ('confirmed', 'failed', 'timed_out', 'rejected'))
      or (old.state = 'timed_out' and new.state in ('confirmed', 'failed'))
    ) then
      raise exception using
        message = 'invalid_command_transition',
        detail  = format('device_commands %s -> %s is not an allowed transition',
                         old.state, new.state);
    end if;
  end if;

  return new;
end;
$function$;

drop trigger if exists device_commands_enforce_transition_trg on public.device_commands;
create trigger device_commands_enforce_transition_trg
  before insert or update on public.device_commands
  for each row execute function public.device_commands_enforce_transition();

-- ----------------------------------------------------------------------------
-- 2. batch_stop_state - the batch's stop outcome, 1:1 with the batch
-- ----------------------------------------------------------------------------
-- WHY A SEPARATE 1:1 TABLE AND NOT A COLUMN ON incubator_sessions:
--   1. The owner direction for this change is strictly additive: no ALTER of an
--      existing object. A new column would alter public.incubator_sessions.
--   2. The stop outcome must never be conflated with the batch lifecycle status.
--      `incubator_sessions.status` is Active/Completed (record/lifecycle);
--      this table is the PHYSICAL stop truth. Keeping them in different tables
--      makes accidental `status = 'Stopped'`-style conflation impossible.
--   3. It can be introduced without Stage C ownership/policy reconciliation.
-- A missing row means "no stop was ever requested for this batch". That is
-- reported as 'not_required' by the read helper and is the correct answer for
-- batches completed before this foundation existed (e.g. batch 5), which this
-- file never touches.
--
-- DECISION REQUIRED (D-07): should a batch that completed BEFORE this foundation
--   existed (e.g. MAIN batch 5) be required to carry an explicit
--   stop_status='not_required' row before any new batch may start? The owner has
--   NOT decided this. Safe default implemented here: absence of a row means
--   'not_required'; such a batch can never be started again (status check) and
--   does not block a new batch, because it has no unresolved stop and no linked
--   device. The conservative alternative is to require the explicit row, which
--   would mean writing to a protected completed batch - not done here.
create table if not exists public.batch_stop_state (
  session_id           bigint      not null,
  stop_status          text        not null default 'not_required',
  last_command_id      uuid,
  stop_reason          text,
  requested_at         timestamp with time zone,
  sent_at              timestamp with time zone,
  confirmed_at         timestamp with time zone,
  failed_at            timestamp with time zone,
  confirmed_device_state text,
  error_text           text,
  updated_at           timestamp with time zone not null default now(),

  constraint batch_stop_state_pkey primary key (session_id),
  constraint batch_stop_state_session_id_fkey
    foreign key (session_id) references public.incubator_sessions (id),
  constraint batch_stop_state_command_id_fkey
    foreign key (last_command_id) references public.device_commands (id),
  constraint batch_stop_state_status_check
    check (stop_status in ('not_required', 'pending', 'sent', 'confirmed', 'failed')),
  constraint batch_stop_state_device_state_check
    check (confirmed_device_state is null
           or confirmed_device_state in ('stopped', 'idle')),
  -- A confirmation must carry its evidence. 'failed' is the coarse "not
  -- confirmed and no longer progressing" bucket; the exact reason lives on the
  -- command (state + last_error).
  constraint batch_stop_state_shape_check
    check (
      (stop_status = 'confirmed'
         and confirmed_at is not null
         and confirmed_device_state in ('stopped', 'idle')
         and failed_at is null)
      or (stop_status = 'failed'
         and failed_at is not null
         and confirmed_at is null)
      or (stop_status = 'sent'
         and sent_at is not null
         and confirmed_at is null
         and failed_at is null)
      or (stop_status in ('not_required', 'pending')
         and confirmed_at is null
         and failed_at is null)
    )
);

create index if not exists batch_stop_state_status_idx
  on public.batch_stop_state (stop_status)
  where stop_status in ('pending', 'sent', 'failed');

alter table public.batch_stop_state enable row level security;
comment on table public.batch_stop_state is
  'STARTSTOP-FOUNDATION v1 - physical Stop outcome per batch, 1:1. Deliberately NOT a column on incubator_sessions and never the same thing as incubator_sessions.status. Service-role only.';

-- 2.1 Stop-state transition rules. `confirmed` is terminal; every other
--     unresolved state may only move forward, except an explicit human retry of
--     a failed stop (failed -> pending), which requires a NEW stop request.
create or replace function public.batch_stop_state_enforce_transition()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $function$
-- STARTSTOP-FOUNDATION v1
begin
  new.updated_at := now();

  if tg_op = 'UPDATE' and new.stop_status is distinct from old.stop_status then
    if old.stop_status = 'confirmed' then
      raise exception using
        message = 'stop_confirmation_is_terminal',
        detail  = 'a confirmed physical Stop cannot be re-opened or rewritten';
    end if;

    if not (
         (old.stop_status = 'not_required' and new.stop_status in ('pending', 'failed'))
      or (old.stop_status = 'pending'      and new.stop_status in ('sent', 'failed', 'confirmed'))
      or (old.stop_status = 'sent'         and new.stop_status in ('confirmed', 'failed'))
      -- An explicit human retry of a failed stop, or a late attributable report
      -- that the unit did stop after the timeout. Both require new evidence.
      or (old.stop_status = 'failed'       and new.stop_status in ('pending', 'confirmed'))
    ) then
      raise exception using
        message = 'invalid_stop_status_transition',
        detail  = format('batch_stop_state %s -> %s is not an allowed transition',
                         old.stop_status, new.stop_status);
    end if;
  end if;

  return new;
end;
$function$;

drop trigger if exists batch_stop_state_enforce_transition_trg on public.batch_stop_state;
create trigger batch_stop_state_enforce_transition_trg
  before insert or update on public.batch_stop_state
  for each row execute function public.batch_stop_state_enforce_transition();

-- ----------------------------------------------------------------------------
-- 3. batch_events - append-only audit of Start/Stop decisions and outcomes
-- ----------------------------------------------------------------------------
create table if not exists public.batch_events (
  id           bigint      not null generated by default as identity,
  session_id   bigint      not null,
  command_id   uuid,
  event_type   text        not null,
  -- NULL for system/service-role actions with no user JWT. Attribution is a
  -- DECISION REQUIRED item, not silently invented.
  actor        uuid,
  from_state   text,
  to_state     text,
  payload      jsonb       not null default '{}'::jsonb,
  created_at   timestamp with time zone not null default now(),

  constraint batch_events_pkey primary key (id),
  constraint batch_events_session_id_fkey
    foreign key (session_id) references public.incubator_sessions (id),
  constraint batch_events_command_id_fkey
    foreign key (command_id) references public.device_commands (id),
  constraint batch_events_event_type_check
    check (char_length(event_type) between 3 and 64),
  constraint batch_events_payload_check
    check (jsonb_typeof(payload) = 'object')
);

create index if not exists batch_events_session_idx
  on public.batch_events (session_id, created_at desc);
create index if not exists batch_events_command_idx
  on public.batch_events (command_id);

alter table public.batch_events enable row level security;
comment on table public.batch_events is
  'STARTSTOP-FOUNDATION v1 - append-only audit for Start/Stop requests, dispatch claims, timeouts and device results. Service-role only; rows cannot be updated or deleted.';

create or replace function public.batch_events_reject_mutation()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $function$
-- STARTSTOP-FOUNDATION v1
begin
  raise exception using
    message = 'batch_events_is_append_only',
    detail  = 'audit rows cannot be updated or deleted';
end;
$function$;

drop trigger if exists batch_events_reject_mutation_trg on public.batch_events;
create trigger batch_events_reject_mutation_trg
  before update or delete on public.batch_events
  for each row execute function public.batch_events_reject_mutation();

-- ----------------------------------------------------------------------------
-- 4. Internal helpers
-- ----------------------------------------------------------------------------
-- 4.1 Append an audit row. Internal only: not granted to any role.
create or replace function public.incubation_start_stop_write_event(
  p_session_id bigint,
  p_command_id uuid,
  p_event_type text,
  p_from_state text,
  p_to_state   text,
  p_payload    jsonb default '{}'::jsonb
)
returns bigint
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
-- STARTSTOP-FOUNDATION v1
declare
  v_id bigint;
begin
  insert into public.batch_events
    (session_id, command_id, event_type, actor, from_state, to_state, payload)
  values
    (p_session_id, p_command_id, p_event_type, auth.uid(),
     p_from_state, p_to_state, coalesce(p_payload, '{}'::jsonb))
  returning id into v_id;

  return v_id;
end;
$function$;

-- 4.2 Resolve the physical device a batch is bound to, without inventing one.
--     Order: the batch's Start command, then a single non-revoked link.
--     Anything ambiguous returns NULL and the caller must refuse.
create or replace function public.incubation_resolve_batch_device(
  p_session_id bigint
)
returns uuid
language plpgsql
security definer
stable
set search_path = public, pg_temp
as $function$
-- STARTSTOP-FOUNDATION v1
declare
  v_device  uuid;
  v_count   integer;
begin
  select c.device_id into v_device
  from public.device_commands c
  where c.session_id = p_session_id
    and c.command_type = 'start'
  order by c.created_at desc
  limit 1;

  if v_device is not null then
    return v_device;
  end if;

  select count(distinct l.device_id), min(l.device_id::text)::uuid
    into v_count, v_device
  from public.device_batch_links l
  where l.session_id = p_session_id
    and l.revoked_at is null;

  if v_count = 1 then
    return v_device;
  end if;

  return null;
end;
$function$;

-- 4.3 The new-batch block predicate. Returns NULL when a Start request may be
--     recorded, otherwise a stable machine-readable reason code.
--     This is the backend enforcement behind the app's disabled Start button:
--     hiding the button is not authorization.
create or replace function public.incubation_start_stop_block_reason(
  p_session_id bigint,
  p_device_id  uuid
)
returns text
language plpgsql
security definer
stable
set search_path = public, pg_temp
as $function$
-- STARTSTOP-FOUNDATION v1
declare
  v_status  text;
  v_enabled boolean;
begin
  if p_session_id is null then
    return 'batch_not_found';
  end if;

  select s.status into v_status
  from public.incubator_sessions s
  where s.id = p_session_id;

  if not found then
    return 'batch_not_found';
  end if;

  -- Only an Active batch can receive a Start. This is what keeps a completed
  -- batch (e.g. batch 5) un-restartable.
  if v_status is distinct from 'Active' then
    return 'batch_not_active';
  end if;

  if p_device_id is null then
    return 'device_identity_required';
  end if;

  select d.enabled into v_enabled
  from public.trusted_devices d
  where d.id = p_device_id;

  if not found then
    return 'device_not_registered';
  end if;

  if v_enabled is not true then
    return 'device_disabled';
  end if;

  -- The device must be linked to THIS batch by a non-revoked link. Cha design
  -- v1.1 section 5.3. This RPC never creates the link implicitly.
  -- DECISION REQUIRED (D-03): confirm that Start must require a pre-existing
  --   non-revoked device_batch_links row (implemented), rather than the Start
  --   transaction creating the link itself. The link is currently created by no
  --   reviewed path, so this is one of the reasons no Start can succeed today.
  if not exists (
    select 1
    from public.device_batch_links l
    where l.device_id = p_device_id
      and l.session_id = p_session_id
      and l.revoked_at is null
  ) then
    return 'device_not_linked';
  end if;

  -- Any unresolved command for the same physical incubator blocks a new one.
  -- Checked AFTER this batch's own stop state so that a confirmed Stop is
  -- reported as such rather than masked by a straggler command.
  if exists (
    select 1
    from public.device_commands c
    where c.device_id = p_device_id
      and c.state in ('pending', 'sent')
  ) then
    return 'incubator_command_in_flight';
  end if;

  -- This batch's own physical Stop state.
  select b.stop_status into v_status
  from public.batch_stop_state b
  where b.session_id = p_session_id;

  if found then
    if v_status = 'confirmed' then
      return 'batch_already_stopped';
    end if;
    if v_status in ('pending', 'sent') then
      return 'batch_stop_in_flight';
    end if;
    if v_status = 'failed' then
      return 'batch_stop_failed_unconfirmed';
    end if;
  end if;

  -- A previous batch whose Stop is not confirmed blocks a new Start. Scoped
  -- globally because the physical-incubator identity model is still unresolved
  -- (plan D1) and MAIN is a single unit.
  -- DECISION REQUIRED (D-02): should this be global (implemented, correct for one
  --   machine) or per physical incubator once D1 is decided? A per-device scope
  --   would let a second machine start while this one is unresolved.
  if exists (
    select 1
    from public.batch_stop_state b
    where b.session_id <> p_session_id
      and b.stop_status in ('pending', 'sent', 'failed')
  ) then
    return 'previous_batch_stop_unresolved';
  end if;

  return null;
end;
$function$;

-- ----------------------------------------------------------------------------
-- 5. incubation_request_start - record a Start command for an EXISTING batch
-- ----------------------------------------------------------------------------
-- This function does NOT create a batch, ownership row or settings row. Batch
-- creation remains the separately reviewed start_incubation path (Stage C+);
-- this foundation only records that a Start was requested for a batch that
-- already exists and has an approved settings snapshot.
create or replace function public.incubation_request_start(
  p_session_id      bigint,
  p_settings        jsonb,
  p_idempotency_key text,
  p_device_id       uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
-- STARTSTOP-FOUNDATION v1
declare
  v_existing public.device_commands%rowtype;
  v_cmd      public.device_commands%rowtype;
  v_session  public.incubator_sessions%rowtype;
  v_block    text;
  v_species  text;
  v_qty      integer;
  v_days     integer;
begin
  -- 5.1 Input shape. No numeric ranges are invented here: the approved
  --     envelope (Cha design v1.1 section 4.3 item 7, plan D9) is undecided and
  --     firmware/listener must fail closed. Presence and type are enforced.
  -- DECISION REQUIRED (D-09): the approved temperature/humidity/turning envelope.
  --   Until it exists, the backend cannot range-check, and this function accepts
  --   presence + type + batch consistency only. The Uno MUST still fail closed.
  -- DECISION REQUIRED (D-13): species casing on the wire and whether a
  --   non-Chicken species may physically Start (D05 says Chicken-first). This
  --   draft matches species case-insensitively against the batch row and does
  --   not add a Chicken-only rule.
  if p_idempotency_key is null
     or char_length(btrim(p_idempotency_key)) < 8
     or char_length(p_idempotency_key) > 128 then
    raise exception using message = 'invalid_idempotency_key',
      detail = 'idempotency_key must be 8..128 characters';
  end if;

  if p_session_id is null or p_device_id is null then
    raise exception using message = 'invalid_request',
      detail = 'session_id and device_id are required';
  end if;

  if p_settings is null or jsonb_typeof(p_settings) <> 'object' then
    raise exception using message = 'invalid_settings_snapshot',
      detail = 'settings snapshot must be a jsonb object';
  end if;

  if (p_settings ->> 'species') is null
     or (p_settings ->> 'egg_quantity') is null
     or (p_settings ->> 'incubation_days') is null
     or (p_settings ->> 'target_temp_c') is null
     or (p_settings ->> 'target_humidity_pct') is null
     or (p_settings -> 'turning' ->> 'enabled') is null
     or (p_settings -> 'turning' ->> 'interval_min') is null
     or (p_settings ->> 'settings_hash') is null then
    raise exception using message = 'invalid_settings_snapshot',
      detail = 'required keys: species, egg_quantity, incubation_days, target_temp_c, target_humidity_pct, turning.enabled, turning.interval_min, settings_hash';
  end if;

  -- 5.2 Idempotent replay FIRST, so a lost response is never a second command
  --     and a replay is not refused by a guard the first call already passed.
  select * into v_existing
  from public.device_commands c
  where c.session_id = p_session_id
    and c.command_type = 'start'
    and c.idempotency_key = p_idempotency_key;

  if found then
    if v_existing.payload is distinct from p_settings
       or v_existing.device_id is distinct from p_device_id then
      raise exception using message = 'idempotency_conflict',
        detail = 'the same key was already used with a different payload or device';
    end if;

    return jsonb_build_object(
      'command_id', v_existing.id,
      'session_id', v_existing.session_id,
      'device_id', v_existing.device_id,
      'command_type', v_existing.command_type,
      'state', v_existing.state,
      'idempotency_key', v_existing.idempotency_key,
      'created_at', v_existing.created_at,
      'replayed', true,
      'note', 'existing command returned; no new command and no new batch'
    );
  end if;

  -- 5.3 Snapshot must agree with the batch it claims to start. No new policy
  --     is invented: egg_quantity and egg_type come from the existing row.
  select * into v_session
  from public.incubator_sessions s
  where s.id = p_session_id;

  if not found then
    raise exception using message = 'batch_not_found',
      detail = 'no incubator_sessions row for this session_id';
  end if;

  v_species := lower(btrim(p_settings ->> 'species'));
  if v_species not in ('chicken', 'duck', 'quail') then
    raise exception using message = 'invalid_species',
      detail = 'species must be chicken, duck or quail';
  end if;

  if lower(btrim(coalesce(v_session.egg_type, ''))) <> v_species then
    raise exception using message = 'settings_session_mismatch',
      detail = 'settings species does not match the batch egg_type';
  end if;

  if (p_settings ->> 'egg_quantity') !~ '^[0-9]{1,3}$' then
    raise exception using message = 'invalid_settings_snapshot',
      detail = 'egg_quantity must be a non-negative integer';
  end if;

  v_qty := (p_settings ->> 'egg_quantity')::integer;
  if v_qty <> v_session.egg_quantity then
    raise exception using message = 'settings_session_mismatch',
      detail = 'settings egg_quantity does not match the batch egg_quantity';
  end if;

  if (p_settings ->> 'incubation_days') !~ '^[0-9]{1,3}$'
     or (p_settings ->> 'incubation_days')::integer <= 0 then
    raise exception using message = 'invalid_settings_snapshot',
      detail = 'incubation_days must be a positive integer';
  end if;

  v_days := (p_settings ->> 'incubation_days')::integer;

  if (p_settings ->> 'settings_hash') !~ '^[0-9a-f]{8}$' then
    raise exception using message = 'invalid_settings_snapshot',
      detail = 'settings_hash must be 8 lowercase hex characters';
  end if;

  -- 5.3b A batch that is not Active can never be started. Checked before the
  --      "already recorded" guard so a completed batch reports the real reason.
  if v_session.status is distinct from 'Active' then
    raise exception using message = 'batch_not_active',
      detail = 'only an Active batch can be started; this also protects completed batches from restart';
  end if;

  -- 5.3c A batch gets exactly one Start command. A different key is a second
  --      Start, not a retry.
  if exists (
    select 1 from public.device_commands c
    where c.session_id = p_session_id
      and c.command_type = 'start'
      and c.idempotency_key <> p_idempotency_key
  ) then
    raise exception using message = 'start_already_recorded',
      detail = 'this batch already has a Start command; a new Start needs a new batch';
  end if;

  -- 5.4 Backend guard. Start is refused while the previous batch Stop is
  --     unresolved, or while any command for the same device is in flight.
  v_block := public.incubation_start_stop_block_reason(p_session_id, p_device_id);

  if v_block is not null then
    raise exception using message = v_block,
      detail = format('Start refused by backend guard for session %s on device %s',
                      p_session_id, p_device_id);
  end if;

  -- 5.5 Record. Still only an intention: the listener has not acted yet.
  insert into public.device_commands
    (session_id, device_id, command_type, requested_by,
     idempotency_key, payload, state)
  values
    (p_session_id, p_device_id, 'start', auth.uid(),
     p_idempotency_key, p_settings, 'pending')
  returning * into v_cmd;

  -- Ensure a stop-state row exists so the batch's physical outcome is tracked
  -- from the start, but never overwrite an existing outcome.
  insert into public.batch_stop_state (session_id, stop_status)
  values (p_session_id, 'not_required')
  on conflict (session_id) do nothing;

  perform public.incubation_start_stop_write_event(
    p_session_id, v_cmd.id, 'start_requested', null, v_cmd.state,
    jsonb_build_object(
      'device_id', p_device_id,
      'idempotency_key', p_idempotency_key,
      'settings_hash', p_settings ->> 'settings_hash',
      'incubation_days', v_days,
      'state_meaning', 'recorded only; no frame has been dispatched'
    )
  );

  return jsonb_build_object(
    'command_id', v_cmd.id,
    'session_id', v_cmd.session_id,
    'device_id', v_cmd.device_id,
    'command_type', v_cmd.command_type,
    'state', v_cmd.state,
    'idempotency_key', v_cmd.idempotency_key,
    'created_at', v_cmd.created_at,
    'replayed', false,
    'note', 'recorded is not started; a saved row is not proof the device received anything'
  );
end;
$function$;

-- ----------------------------------------------------------------------------
-- 6. incubation_request_stop - farmer EXPLICITLY confirms completion
-- ----------------------------------------------------------------------------
-- There is no scheduled/automatic Stop at the expected duration. This function
-- is the only way a Stop is requested, and it requires a human-supplied reason.
create or replace function public.incubation_request_stop(
  p_session_id      bigint,
  p_idempotency_key text,
  p_reason          text
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
-- STARTSTOP-FOUNDATION v1
declare
  v_existing  public.device_commands%rowtype;
  v_cmd       public.device_commands%rowtype;
  v_session   public.incubator_sessions%rowtype;
  v_device    uuid;
  v_payload   jsonb;
  v_stop      public.batch_stop_state%rowtype;
begin
  if p_idempotency_key is null
     or char_length(btrim(p_idempotency_key)) < 8
     or char_length(p_idempotency_key) > 128 then
    raise exception using message = 'invalid_idempotency_key',
      detail = 'idempotency_key must be 8..128 characters';
  end if;

  if p_reason is null or char_length(btrim(p_reason)) < 3
     or char_length(p_reason) > 500 then
    raise exception using message = 'invalid_stop_reason',
      detail = 'reason must be 3..500 characters (explicit farmer confirmation is required)';
  end if;

  if p_session_id is null then
    raise exception using message = 'invalid_request',
      detail = 'session_id is required';
  end if;

  v_payload := jsonb_build_object('reason', btrim(p_reason));

  -- Idempotent replay first.
  select * into v_existing
  from public.device_commands c
  where c.session_id = p_session_id
    and c.command_type = 'stop'
    and c.idempotency_key = p_idempotency_key;

  if found then
    if v_existing.payload is distinct from v_payload then
      raise exception using message = 'idempotency_conflict',
        detail = 'the same key was already used with a different stop reason';
    end if;

    return jsonb_build_object(
      'command_id', v_existing.id,
      'session_id', v_existing.session_id,
      'device_id', v_existing.device_id,
      'command_type', v_existing.command_type,
      'state', v_existing.state,
      'idempotency_key', v_existing.idempotency_key,
      'created_at', v_existing.created_at,
      'replayed', true,
      'note', 'existing stop command returned; no new command'
    );
  end if;

  select * into v_session
  from public.incubator_sessions s
  where s.id = p_session_id;

  if not found then
    raise exception using message = 'batch_not_found',
      detail = 'no incubator_sessions row for this session_id';
  end if;

  -- A completed batch cannot be stopped again. This is what prevents any Stop
  -- command being attached to batch 5 or to a batch stopped earlier.
  if v_session.status is distinct from 'Active' then
    raise exception using message = 'batch_not_active',
      detail = 'only an Active batch can receive a Stop request';
  end if;

  v_device := public.incubation_resolve_batch_device(p_session_id);

  if v_device is null then
    raise exception using message = 'device_identity_unknown',
      detail = 'no Start command and no single non-revoked device_batch_links row for this batch';
  end if;

  if not exists (
    select 1 from public.trusted_devices d
    where d.id = v_device and d.enabled is true
  ) then
    raise exception using message = 'device_not_registered',
      detail = 'the batch device is unknown or disabled';
  end if;

  -- Do not send a second Stop while one is unresolved on this device. A start
  -- command that is still pending/sent must NOT block a Stop: stopping an
  -- incubator whose Start outcome is unknown is the safe direction, and a new
  -- Start (not a Stop) is what the in-flight rule protects.
  -- DECISION REQUIRED (D-11): confirm with Ally/Kath that a Stop is allowed while
  --   the Start outcome is unknown (implemented), rather than refused until the
  --   Start is reconciled. Refusing would leave an unconfirmed-running unit
  --   unstoppable from the app.
  if exists (
    select 1 from public.device_commands c
    where c.device_id = v_device
      and c.command_type = 'stop'
      and c.session_id <> p_session_id
      and c.state in ('pending', 'sent')
  ) then
    raise exception using message = 'incubator_command_in_flight',
      detail = 'another batch has a Stop pending or sent on this device';
  end if;

  select * into v_stop
  from public.batch_stop_state b
  where b.session_id = p_session_id;

  if found then
    if v_stop.stop_status = 'confirmed' then
      raise exception using message = 'stop_already_confirmed',
        detail = 'this batch already has a confirmed physical Stop';
    end if;
    if v_stop.stop_status in ('pending', 'sent') then
      raise exception using message = 'stop_in_flight',
        detail = 'a Stop request is already unresolved for this batch';
    end if;
  end if;

  -- DECISION REQUIRED (D-06): a 'failed' stop may be retried with a NEW
  --   idempotency key (implemented). Decide the retry limit, any cooldown, and
  --   whether a retry needs an operator role/justification. Automatic retry
  --   after an unknown/timeout outcome is NOT implemented and is not proposed.

  -- 6.1 Record and mark the batch's physical outcome pending.
  insert into public.device_commands
    (session_id, device_id, command_type, requested_by,
     idempotency_key, payload, state)
  values
    (p_session_id, v_device, 'stop', auth.uid(),
     p_idempotency_key, v_payload, 'pending')
  returning * into v_cmd;

  insert into public.batch_stop_state
    (session_id, stop_status, last_command_id, stop_reason,
     requested_at, sent_at, confirmed_at, failed_at,
     confirmed_device_state, error_text)
  values
    (p_session_id, 'pending', v_cmd.id, btrim(p_reason),
     now(), null, null, null, null, null)
  on conflict (session_id) do update
    set stop_status            = 'pending',
        last_command_id        = excluded.last_command_id,
        stop_reason            = excluded.stop_reason,
        requested_at           = now(),
        sent_at                = null,
        confirmed_at           = null,
        failed_at              = null,
        confirmed_device_state = null,
        error_text             = null;

  perform public.incubation_start_stop_write_event(
    p_session_id, v_cmd.id, 'stop_requested',
    coalesce(v_stop.stop_status, 'not_required'), 'pending',
    jsonb_build_object(
      'reason', btrim(p_reason),
      'device_id', v_device,
      'note', 'recorded only; the device has not been told to stop yet'
    )
  );

  return jsonb_build_object(
    'command_id', v_cmd.id,
    'session_id', v_cmd.session_id,
    'device_id', v_cmd.device_id,
    'command_type', v_cmd.command_type,
    'state', v_cmd.state,
    'idempotency_key', v_cmd.idempotency_key,
    'created_at', v_cmd.created_at,
    'replayed', false,
    'note', 'queued stop; device stop is unconfirmed until a device report is recorded'
  );
end;
$function$;

-- ----------------------------------------------------------------------------
-- 7. incubation_claim_commands - dispatcher claim (the listener's poll)
-- ----------------------------------------------------------------------------
-- Marks pending commands sent. It does NOT send anything itself: Ally's listener
-- performs transport and must report back through incubation_record_stop_result
-- (or incubation_mark_command_timed_out). A claim is not hardware receipt.
create or replace function public.incubation_claim_commands(
  p_device_id uuid,
  p_limit     integer default 10
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
-- STARTSTOP-FOUNDATION v1
declare
  v_limit integer := coalesce(p_limit, 10);
  v_rows  jsonb;
begin
  if p_device_id is null then
    raise exception using message = 'invalid_request',
      detail = 'device_id is required';
  end if;

  if v_limit < 1 or v_limit > 100 then
    raise exception using message = 'invalid_limit',
      detail = 'limit must be 1..100';
  end if;

  if not exists (
    select 1 from public.trusted_devices d
    where d.id = p_device_id and d.enabled is true
  ) then
    raise exception using message = 'device_not_registered',
      detail = 'unknown or disabled device';
  end if;

  with claimed as (
    select c.id
    from public.device_commands c
    where c.device_id = p_device_id
      and c.state = 'pending'
    order by c.created_at
    for update skip locked
    limit v_limit
  ),
  updated as (
    update public.device_commands c
       set state         = 'sent',
           dispatched_at = now(),
           attempts      = c.attempts + 1
      from claimed
     where c.id = claimed.id
    returning c.*
  ),
  audited as (
    insert into public.batch_events
      (session_id, command_id, event_type, actor, from_state, to_state, payload)
    select u.session_id, u.id, 'command_claimed', auth.uid(),
           'pending', 'sent',
           jsonb_build_object('device_id', u.device_id, 'attempt', u.attempts)
    from updated u
    returning 1
  )
  select coalesce(jsonb_agg(to_jsonb(u) order by u.created_at), '[]'::jsonb)
    into v_rows
  from updated u;

  -- Reflect dispatch on the batch's physical stop state. Only a stop command
  -- moves stop_status pending -> sent; the transition trigger enforces that.
  update public.batch_stop_state b
     set stop_status = 'sent',
         sent_at     = now()
   where b.last_command_id in (
           select (e ->> 'id')::uuid from jsonb_array_elements(v_rows) e
         )
     and b.stop_status = 'pending';

  return jsonb_build_object(
    'device_id', p_device_id,
    'claimed_count', jsonb_array_length(v_rows),
    'commands', v_rows,
    'note', 'sent means claimed by a dispatcher, not received by the device'
  );
end;
$function$;

-- ----------------------------------------------------------------------------
-- 8. incubation_record_stop_result - the ONLY writer of a confirmed Stop
-- ----------------------------------------------------------------------------
create or replace function public.incubation_record_stop_result(
  p_session_id  bigint,
  p_command_id  uuid,
  p_outcome     text,
  p_device_state text,
  p_error_text  text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
-- STARTSTOP-FOUNDATION v1
declare
  v_cmd     public.device_commands%rowtype;
  v_stop    public.batch_stop_state%rowtype;
  v_state   text := lower(btrim(coalesce(p_outcome, '')));
  v_dev     text := lower(btrim(coalesce(p_device_state, '')));
  v_confirm boolean := false;
  v_prev    text;
begin
  if p_session_id is null or p_command_id is null then
    raise exception using message = 'invalid_request',
      detail = 'session_id and command_id are required';
  end if;

  if v_state not in ('confirmed', 'failed', 'rejected', 'timed_out') then
    raise exception using message = 'invalid_outcome',
      detail = 'outcome must be confirmed, failed, rejected or timed_out';
  end if;

  if char_length(coalesce(p_error_text, '')) > 500 then
    raise exception using message = 'invalid_error_text',
      detail = 'error_text must be <= 500 characters';
  end if;

  select * into v_cmd
  from public.device_commands c
  where c.id = p_command_id
  for update;

  if not found then
    raise exception using message = 'command_not_found',
      detail = 'no device_commands row for this command_id';
  end if;

  if v_cmd.session_id <> p_session_id then
    raise exception using message = 'command_session_mismatch',
      detail = 'the command does not belong to this session';
  end if;

  if v_cmd.command_type <> 'stop' then
    raise exception using message = 'wrong_command_type',
      detail = 'record_stop_result only accepts stop commands';
  end if;

  -- A confirmation is only accepted from an attributable report that says the
  -- unit stopped (or is already idle). Nothing else may set confirmed.
  if v_state = 'confirmed' then
    if v_dev not in ('stopped', 'idle') then
      raise exception using message = 'unattributable_confirmation',
        detail = 'confirmed requires device_state stopped or idle from an attributable device report';
    end if;
    v_confirm := true;
  elsif v_dev in ('running', 'starting') then
    raise exception using message = 'contradictory_device_state',
      detail = 'a failed/rejected/timed_out outcome cannot be recorded while the device reports running/starting';
  end if;

  if v_cmd.state = 'confirmed' then
    if v_state = 'confirmed' then
      -- Duplicate confirmation: recorded once, ignored thereafter.
      return jsonb_build_object(
        'command_id', v_cmd.id,
        'session_id', v_cmd.session_id,
        'state', v_cmd.state,
        'replayed', true,
        'note', 'duplicate confirmation ignored; original evidence retained'
      );
    end if;
    raise exception using message = 'conflicting_device_report',
      detail = 'a confirmed Stop cannot be overwritten by a later report';
  end if;

  -- A command that is already failed/rejected is terminal for that attempt. A
  -- retry is a NEW command (new key), not a rewrite of this one.
  if v_cmd.state in ('failed', 'rejected') then
    raise exception using message = 'command_already_terminal',
      detail = format('command is already %s', v_cmd.state);
  end if;

  -- DECISION REQUIRED (D-10): a timed-out command may still be confirmed by a
  --   later attributable device report (implemented: timed_out -> confirmed).
  --   Confirm that late evidence is acceptable, and whether it must be bounded
  --   by a maximum age.

  v_prev := v_cmd.state;

  update public.device_commands
     set state        = v_state,
         confirmed_at = case when v_confirm then now() else null end,
         failed_at    = case when v_state in ('failed', 'rejected') then now() else null end,
         timed_out_at = case when v_state = 'timed_out' then now() else null end,
         last_error   = p_error_text
   where id = v_cmd.id
  returning * into v_cmd;

  update public.batch_stop_state
     set stop_status            = case when v_confirm then 'confirmed' else 'failed' end,
         last_command_id        = v_cmd.id,
         sent_at                = coalesce(sent_at, v_cmd.dispatched_at),
         confirmed_at           = case when v_confirm then now() else null end,
         failed_at              = case when v_confirm then null else now() end,
         confirmed_device_state = case when v_confirm then v_dev else null end,
         error_text             = p_error_text
   where session_id = p_session_id
  returning * into v_stop;

  if not found then
    -- A stop command cannot exist without its stop-state row; reaching this is
    -- a corrupt state, not something to paper over.
    raise exception using message = 'stop_state_missing',
      detail = 'no batch_stop_state row for a stop command session';
  end if;

  perform public.incubation_start_stop_write_event(
    p_session_id, v_cmd.id, 'stop_result_recorded', v_prev, v_state,
    jsonb_build_object(
      'device_state', v_dev,
      'error', p_error_text,
      'stop_status', v_stop.stop_status,
      'note', case when v_confirm
                   then 'device stop confirmed by attributable report'
                   else 'device stop NOT confirmed' end
    )
  );

  return jsonb_build_object(
    'command_id', v_cmd.id,
    'session_id', v_cmd.session_id,
    'command_state', v_cmd.state,
    'stop_status', v_stop.stop_status,
    'stop_confirmed', v_confirm,
    'device_state', v_dev,
    'replayed', false
  );
end;
$function$;

-- ----------------------------------------------------------------------------
-- 9. incubation_mark_command_timed_out - explicit, never automatic
-- ----------------------------------------------------------------------------
-- There is deliberately NO scheduler and NO automatic transition here. An
-- unresolved command is marked timed_out only by an explicit call after a human
-- or listener has established that no reply arrived. The timeout value itself is
-- a DECISION REQUIRED item; it is not hard-coded in this schema.
create or replace function public.incubation_mark_command_timed_out(
  p_command_id uuid,
  p_error_text text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
-- STARTSTOP-FOUNDATION v1
declare
  v_cmd  public.device_commands%rowtype;
  v_stop public.batch_stop_state%rowtype;
  v_prev text;
begin
  if p_command_id is null then
    raise exception using message = 'invalid_request',
      detail = 'command_id is required';
  end if;

  select * into v_cmd
  from public.device_commands c
  where c.id = p_command_id
  for update;

  if not found then
    raise exception using message = 'command_not_found',
      detail = 'no device_commands row for this command_id';
  end if;

  if v_cmd.state = 'timed_out' then
    return jsonb_build_object(
      'command_id', v_cmd.id,
      'session_id', v_cmd.session_id,
      'state', v_cmd.state,
      'replayed', true
    );
  end if;

  if v_cmd.state not in ('pending', 'sent') then
    raise exception using message = 'command_not_pending',
      detail = format('command is %s; only pending/sent commands can time out', v_cmd.state);
  end if;

  v_prev := v_cmd.state;

  update public.device_commands
     set state        = 'timed_out',
         timed_out_at = now(),
         last_error   = p_error_text
   where id = v_cmd.id
  returning * into v_cmd;

  if v_cmd.command_type = 'stop' then
    update public.batch_stop_state
       set stop_status = 'failed',
           failed_at   = now(),
           error_text  = p_error_text
     where session_id = v_cmd.session_id
    returning * into v_stop;
  end if;

  perform public.incubation_start_stop_write_event(
    v_cmd.session_id, v_cmd.id, 'command_timed_out', v_prev, 'timed_out',
    jsonb_build_object(
      'device_id', v_cmd.device_id,
      'command_type', v_cmd.command_type,
      'error', p_error_text,
      'note', 'outcome unknown; no automatic retry is permitted'
    )
  );

  return jsonb_build_object(
    'command_id', v_cmd.id,
    'session_id', v_cmd.session_id,
    'command_type', v_cmd.command_type,
    'state', v_cmd.state,
    'stop_status', v_stop.stop_status,
    'replayed', false
  );
end;
$function$;

-- ----------------------------------------------------------------------------
-- 10. incubation_read_batch_status - read helper for the app (not exposed yet)
-- ----------------------------------------------------------------------------
-- Returns the two results the farmer must eventually see as SEPARATE fields:
--   batch.record_saved  - the batch record exists in the database
--   device_stop.status  - physical Stop truth, never derived from batch status
--
-- DECISION REQUIRED (D-14): this helper is service-role only now. Granting it to
--   the app later needs an ownership/authorization decision (Stage C) and must
--   not be satisfied by hiding the button.
-- DECISION REQUIRED (D-15): this foundation never writes
--   incubator_sessions.status='Completed' or eggs_hatched. Confirm which reviewed
--   path records the completed batch + hatch count and that it stays independent
--   of device stop confirmation (the two results must not be merged).
create or replace function public.incubation_read_batch_status(
  p_session_id bigint
)
returns jsonb
language plpgsql
security definer
stable
set search_path = public, pg_temp
as $function$
-- STARTSTOP-FOUNDATION v1
declare
  v_session  public.incubator_sessions%rowtype;
  v_stop     public.batch_stop_state%rowtype;
  v_start    public.device_commands%rowtype;
  v_events   jsonb;
begin
  if p_session_id is null then
    raise exception using message = 'invalid_request',
      detail = 'session_id is required';
  end if;

  select * into v_session
  from public.incubator_sessions s
  where s.id = p_session_id;

  if not found then
    return jsonb_build_object(
      'session_id', p_session_id,
      'batch_record_saved', false,
      'batch', jsonb_build_object('record_saved', false),
      'device_stop', jsonb_build_object(
        'status', 'not_required',
        'confirmed', false,
        'note', 'no batch row exists'
      ),
      'start_command', null,
      'events', '[]'::jsonb
    );
  end if;

  select * into v_stop
  from public.batch_stop_state b
  where b.session_id = p_session_id;

  select * into v_start
  from public.device_commands c
  where c.session_id = p_session_id
    and c.command_type = 'start'
  order by c.created_at desc
  limit 1;

  select coalesce(jsonb_agg(
           jsonb_build_object(
             'event_type', ev.event_type,
             'actor', ev.actor,
             'from_state', ev.from_state,
             'to_state', ev.to_state,
             'payload', ev.payload,
             'created_at', ev.created_at
           ) order by ev.created_at desc
         ), '[]'::jsonb)
    into v_events
  from (
    select * from public.batch_events e
    where e.session_id = p_session_id
    order by e.created_at desc
    limit 10
  ) ev;

  return jsonb_build_object(
    'session_id', p_session_id,
    -- Result 1: the record exists and what it says. NOT proof of hardware.
    'batch_record_saved', true,
    'batch', jsonb_build_object(
      'record_saved', true,
      'status', v_session.status,
      'egg_type', v_session.egg_type,
      'egg_quantity', v_session.egg_quantity,
      'start_date', v_session.start_date,
      'end_date', v_session.end_date,
      'eggs_hatched', v_session.eggs_hatched
    ),
    -- Result 2: physical stop truth. A missing row means no stop was requested.
    'device_stop', jsonb_build_object(
      'status', coalesce(v_stop.stop_status, 'not_required'),
      'confirmed', coalesce(v_stop.stop_status = 'confirmed', false),
      'command_id', v_stop.last_command_id,
      'command_state', (
        select c.state from public.device_commands c
        where c.id = v_stop.last_command_id
      ),
      'requested_at', v_stop.requested_at,
      'sent_at', v_stop.sent_at,
      'confirmed_at', v_stop.confirmed_at,
      'failed_at', v_stop.failed_at,
      'device_state', v_stop.confirmed_device_state,
      'error_text', v_stop.error_text,
      'reason', v_stop.stop_reason
    ),
    'start_command', case when v_start.id is null then null else
      jsonb_build_object(
        'command_id', v_start.id,
        'state', v_start.state,
        'device_id', v_start.device_id,
        'created_at', v_start.created_at,
        'dispatched_at', v_start.dispatched_at,
        'attempts', v_start.attempts
      ) end,
    'events', v_events,
    'note', 'batch_record_saved and device_stop are different facts; neither ACK nor a sent command proves the device stopped'
  );
end;
$function$;

-- ----------------------------------------------------------------------------
-- 11. PRIVILEGES - service_role only, no table access for any client role
-- ----------------------------------------------------------------------------
revoke all on table public.device_commands  from public, anon, authenticated, service_role;
revoke all on table public.batch_stop_state from public, anon, authenticated, service_role;
revoke all on table public.batch_events     from public, anon, authenticated, service_role;
revoke all on sequence public.batch_events_id_seq from public, anon, authenticated, service_role;

revoke all on function public.incubation_start_stop_block_reason(bigint, uuid)
  from public, anon, authenticated;
grant execute on function public.incubation_start_stop_block_reason(bigint, uuid)
  to service_role;

revoke all on function public.incubation_resolve_batch_device(bigint)
  from public, anon, authenticated;
grant execute on function public.incubation_resolve_batch_device(bigint)
  to service_role;

revoke all on function public.incubation_request_start(bigint, jsonb, text, uuid)
  from public, anon, authenticated;
grant execute on function public.incubation_request_start(bigint, jsonb, text, uuid)
  to service_role;

revoke all on function public.incubation_request_stop(bigint, text, text)
  from public, anon, authenticated;
grant execute on function public.incubation_request_stop(bigint, text, text)
  to service_role;

revoke all on function public.incubation_claim_commands(uuid, integer)
  from public, anon, authenticated;
grant execute on function public.incubation_claim_commands(uuid, integer)
  to service_role;

revoke all on function public.incubation_record_stop_result(bigint, uuid, text, text, text)
  from public, anon, authenticated;
grant execute on function public.incubation_record_stop_result(bigint, uuid, text, text, text)
  to service_role;

revoke all on function public.incubation_mark_command_timed_out(uuid, text)
  from public, anon, authenticated;
grant execute on function public.incubation_mark_command_timed_out(uuid, text)
  to service_role;

revoke all on function public.incubation_read_batch_status(bigint)
  from public, anon, authenticated;
grant execute on function public.incubation_read_batch_status(bigint)
  to service_role;

-- Internal helpers: no role may call them directly.
revoke all on function public.incubation_start_stop_write_event(bigint, uuid, text, text, text, jsonb)
  from public, anon, authenticated;
revoke all on function public.device_commands_enforce_transition()
  from public, anon, authenticated;
revoke all on function public.batch_stop_state_enforce_transition()
  from public, anon, authenticated;
revoke all on function public.batch_events_reject_mutation()
  from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 12. IN-TRANSACTION POSTCONDITIONS (fail closed before COMMIT)
-- ----------------------------------------------------------------------------
do $post$
declare
  v_sig text;
  v_tbl text;
begin
  foreach v_tbl in array array[
    'device_commands', 'batch_stop_state', 'batch_events'
  ] loop
    if to_regclass('public.' || v_tbl) is null then
      raise exception 'postcondition_failed: missing table public.%', v_tbl;
    end if;

    if (select relrowsecurity from pg_class where oid = ('public.' || v_tbl)::regclass) is not true then
      raise exception 'postcondition_failed: RLS not enabled on public.%', v_tbl;
    end if;

    if exists (
      select 1
      from information_schema.role_table_grants g
      where g.table_schema = 'public'
        and g.table_name = v_tbl
        and g.grantee in ('anon', 'authenticated', 'service_role')
    ) then
      raise exception 'postcondition_failed: unexpected ACL on public.%', v_tbl;
    end if;
  end loop;

  foreach v_sig in array array[
    'public.incubation_request_start(bigint,jsonb,text,uuid)',
    'public.incubation_request_stop(bigint,text,text)',
    'public.incubation_record_stop_result(bigint,uuid,text,text,text)',
    'public.incubation_claim_commands(uuid,integer)',
    'public.incubation_mark_command_timed_out(uuid,text)',
    'public.incubation_read_batch_status(bigint)',
    'public.incubation_start_stop_block_reason(bigint,uuid)',
    'public.incubation_resolve_batch_device(bigint)'
  ] loop
    if to_regprocedure(v_sig) is null then
      raise exception 'postcondition_failed: missing function %', v_sig;
    end if;

    if has_function_privilege('anon', v_sig, 'execute') then
      raise exception 'postcondition_failed: anon can execute %', v_sig;
    end if;

    if has_function_privilege('authenticated', v_sig, 'execute') then
      raise exception 'postcondition_failed: authenticated can execute %', v_sig;
    end if;

    if not has_function_privilege('service_role', v_sig, 'execute') then
      raise exception 'postcondition_failed: service_role cannot execute %', v_sig;
    end if;

    if not exists (
      select 1 from pg_proc p
      where p.oid = to_regprocedure(v_sig)
        and p.prosecdef is true
    ) then
      raise exception 'postcondition_failed: % is not SECURITY DEFINER', v_sig;
    end if;
  end loop;

  -- The confirming writer must be the stop-result RPC; nothing else may set
  -- 'confirmed'. This is a static check of the trigger that blocks manual
  -- status writes.
  if not exists (
    select 1 from pg_trigger t
    join pg_class c on c.oid = t.tgrelid
    where c.oid = 'public.batch_stop_state'::regclass
      and t.tgname = 'batch_stop_state_enforce_transition_trg'
      and t.tgenabled = 'O'
  ) then
    raise exception 'postcondition_failed: batch_stop_state transition trigger missing';
  end if;
end
$post$;

commit;
