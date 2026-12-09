-- ============================================================================
-- SmartHatch — V2 group-testing, Stage D: claim batch 5 to the owner account
-- ============================================================================
-- STATUS: LOCAL REVIEW DRAFT. NOT APPROVED. NOT EXECUTABLE AS-IS.
--
-- TARGET: main `suopuhgtwyqkpupzvdng` / "egg incubator" only.
--
-- PURPOSE
--   Give the already-recorded, completed batch (id 5) its owner so the owner can
--   read it in the app and invite monitors. This is a one-time attribution
--   write. It is NOT a Start, NOT a new batch, NOT a reconciliation of the
--   physical run, and NOT evidence that the controller confirmed anything.
--
-- WHAT IT TOUCHES
--   * public.incubator_sessions.owner_user_id for id 5 only (null -> value).
--   * one public.incubation_ownership row for id 5.
--   Nothing else. No settings row is created or linked: MAIN's single global
--   active_settings row stays archived with session_id = NULL, so batch 5 has no
--   invented setpoints and its preserved `temperature` value is untouched.
--
-- OWNER IDENTITY
--   The account is resolved at execution time from the owner email supplied in
--   the session variable `smarthatch.owner_email`. No address or UUID is stored
--   in this file or in shared documents: the script reads the variable, checks
--   uniqueness and verification, uses the id, and prints only a redacted
--   confirmation. The email is a personal identifier, so it is supplied by the
--   operator from the owner record rather than committed here; changing the
--   owner does not require editing reviewed bytes.
--   If the variable is unset or empty, the script refuses before any write.
--
-- ROLLBACK REALITY (corrected)
--   There is NO owner-lock trigger on MAIN after 01_STAGE_C_SCHEMA.sql.
--   Evidence: the reviewed SHARE-01 migration defines no ownership-lock trigger;
--   the reviewed per-batch migration *defines* public.incubator_sessions_lock_owner()
--   but never attaches it to the table in the reviewed bytes; and stage C
--   installs no such trigger. The earlier plan's statement that a trigger
--   blocks a naive rollback is therefore inaccurate.
--   What actually constrains a rollback:
--     * client roles have no UPDATE privilege on owner_user_id (stage C revokes
--       it), so only service_role/postgres can change it;
--     * nulling sessions.owner_user_id alone would leave the
--       incubation_ownership row in place and desynchronise attribution from
--       authority, then change who can read the batch under the owner-scoped
--       policies.
--   So a "rollback" is a reviewed data correction, not a normal UPDATE. Choose
--   the correction path before executing, and verify the account first.
--
--   -- DECISION REQUIRED: which correction path is authorized if the wrong
--      account is claimed: (a) restore the new pre-change backup from
--      04_BACKUP_RESTORE_PLAN.md, or (b) a separately reviewed forward
--      correction that deletes the single ownership row and re-nulls
--      owner_user_id for id 5 inside one transaction with the same assertions.
--      Do not improvise either at execution time.
-- ============================================================================

begin;

set local lock_timeout = '5s';
set local statement_timeout = '60s';

-- ----------------------------------------------------------------------------
-- 1. GATES AND PREFLIGHT ASSERTIONS (read-only until section 3)
-- ----------------------------------------------------------------------------
do $preflight$
declare
  v_target      text := current_setting('smarthatch.target_ref', true);
  v_approved    text := current_setting('smarthatch.batch5_claim_approved', true);
  v_email       text := lower(btrim(coalesce(current_setting('smarthatch.owner_email', true), '')));
  v_matches     integer;
  v_uid         uuid;
  v_confirmed   timestamptz;
  v_anonymous   boolean;
  v_batch       public.incubator_sessions%rowtype;
  v_sessions    integer;
begin
  if v_target is distinct from 'suopuhgtwyqkpupzvdng' then
    raise exception 'wrong_target: expected suopuhgtwyqkpupzvdng';
  end if;

  if v_email = '' then
    raise exception
      'owner_email_not_set: set smarthatch.owner_email to the recorded owner address before running this claim';
  end if;

  if v_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' then
    raise exception 'owner_email_invalid: smarthatch.owner_email is not a single plain email address';
  end if;

  if v_approved is distinct from 'yes' then
    raise exception
      'batch5_claim_not_approved: this is a review draft; do not run it until the approvals in README.md exist';
  end if;

  -- Stage C must already be applied.
  if to_regclass('public.incubation_ownership') is null then
    raise exception 'stage_c_not_applied: public.incubation_ownership is missing';
  end if;

  -- The deleted production test artifact must still be absent.
  if exists (select 1 from public.incubator_sessions where id = 4) then
    raise exception 'refusing: id 4 exists; do not claim or restore over a deleted artifact';
  end if;

  -- Exactly one session row may exist, and it must be the protected record.
  select count(*) into v_sessions from public.incubator_sessions;
  if v_sessions <> 1 then
    raise exception 'refusing: expected exactly 1 session row, found %', v_sessions;
  end if;

  select * into v_batch from public.incubator_sessions where id = 5;
  if not found then
    raise exception 'refusing: protected batch id 5 is missing';
  end if;

  if v_batch.egg_type is distinct from 'Chicken' then
    raise exception 'refusing: batch 5 egg_type is not Chicken';
  end if;
  if v_batch.egg_quantity is distinct from 6 then
    raise exception 'refusing: batch 5 egg_quantity is not 6';
  end if;
  if v_batch.eggs_hatched is distinct from 4 then
    raise exception 'refusing: batch 5 eggs_hatched is not 4';
  end if;
  if v_batch.status is distinct from 'Completed' then
    raise exception 'refusing: batch 5 status is not Completed';
  end if;
  if v_batch.start_date is distinct from timestamp '2026-10-26 00:00:00' then
    raise exception 'refusing: batch 5 start_date differs from the recorded 2026-10-26';
  end if;
  if v_batch.end_date is distinct from timestamptz '2026-11-18 00:00:00+00' then
    raise exception 'refusing: batch 5 end_date differs from the recorded 2026-11-18';
  end if;

  -- No Active batch may exist: this step must not be confused with a Start.
  if exists (select 1 from public.incubator_sessions where status = 'Active') then
    raise exception 'refusing: an Active batch exists; claim is not a Start and must not touch it';
  end if;

  -- Resolve the owner account from the recorded email, at execution time.
  select count(*) into v_matches
  from auth.users u
  where lower(btrim(u.email)) = v_email;

  if v_matches = 0 then
    raise exception 'owner_account_not_found: no auth.users row has the recorded verified email';
  end if;
  if v_matches > 1 then
    raise exception 'owner_account_not_unique: % accounts share the recorded email', v_matches;
  end if;

  select u.id, u.email_confirmed_at, u.is_anonymous
  into v_uid, v_confirmed, v_anonymous
  from auth.users u
  where lower(btrim(u.email)) = v_email;

  if v_uid is null then
    raise exception 'owner_account_not_found';
  end if;
  if v_confirmed is null then
    raise exception 'owner_account_not_verified: email_confirmed_at is null';
  end if;
  if coalesce(v_anonymous, false) then
    raise exception 'owner_account_anonymous: refusing an anonymous account';
  end if;

  -- Idempotent re-run safety: the same owner already claimed is a no-op;
  -- a different owner is a hard stop.
  if v_batch.owner_user_id is not null and v_batch.owner_user_id <> v_uid then
    raise exception 'refusing: batch 5 is already owned by a different account';
  end if;

  if exists (
    select 1 from public.incubation_ownership o
    where o.session_id = 5 and o.owner_user_id <> v_uid
  ) then
    raise exception 'refusing: an ownership row for batch 5 names a different account';
  end if;

  -- Redacted evidence only; never print the UUID or the email.
  raise notice 'preflight_ok: one verified non-anonymous account matches smarthatch.owner_email (id digest: %)',
    substr(md5(v_uid::text), 1, 8);
end
$preflight$;

-- ----------------------------------------------------------------------------
-- 2. LOCK THE ROW
-- ----------------------------------------------------------------------------
select s.id
from public.incubator_sessions s
where s.id = 5
for update;

-- ----------------------------------------------------------------------------
-- 3. FORWARD WRITE (attribution only)
-- ----------------------------------------------------------------------------
do $claim$
declare
  v_email     text := lower(btrim(coalesce(current_setting('smarthatch.owner_email', true), '')));
  v_uid       uuid;
  v_rows      integer;
begin
  if v_email = '' then
    raise exception 'owner_email_not_set';
  end if;

  select u.id into v_uid
  from auth.users u
  where lower(btrim(u.email)) = v_email;
  if v_uid is null then
    raise exception 'owner_account_not_found';
  end if;

  update public.incubator_sessions s
     set owner_user_id = v_uid
   where s.id = 5
     and s.owner_user_id is null;
  get diagnostics v_rows = row_count;
  if v_rows > 1 then
    raise exception 'refusing: more than one session row would be updated';
  end if;

  insert into public.incubation_ownership (session_id, owner_user_id)
  values (5, v_uid)
  on conflict (session_id) do nothing;

  -- The legacy global settings row must stay unlinked/archived.
  if exists (select 1 from public.active_settings where session_id is not null) then
    raise exception 'refusing: a settings row is already linked to a batch; review before claiming';
  end if;
end
$claim$;

-- ----------------------------------------------------------------------------
-- 4. POSTFLIGHT ASSERTIONS (same transaction)
-- ----------------------------------------------------------------------------
do $postflight$
declare
  v_email    text := lower(btrim(coalesce(current_setting('smarthatch.owner_email', true), '')));
  v_uid      uuid;
  v_batch    public.incubator_sessions%rowtype;
  v_owners   integer;
  v_sessions integer;
  v_settings integer;
begin
  if v_email = '' then
    raise exception 'owner_email_not_set';
  end if;

  select u.id into v_uid
  from auth.users u
  where lower(btrim(u.email)) = v_email;

  if v_uid is null then
    raise exception 'postflight_failed: the resolved owner account disappeared';
  end if;

  select * into v_batch from public.incubator_sessions where id = 5;

  if v_batch.owner_user_id is distinct from v_uid then
    raise exception 'postflight_failed: batch 5 owner_user_id was not set to the resolved account';
  end if;

  select count(*) into v_owners
  from public.incubation_ownership
  where session_id = 5 and owner_user_id = v_uid;
  if v_owners <> 1 then
    raise exception 'postflight_failed: expected exactly one ownership row for batch 5, found %', v_owners;
  end if;

  if v_batch.egg_type is distinct from 'Chicken'
     or v_batch.egg_quantity is distinct from 6
     or v_batch.eggs_hatched is distinct from 4
     or v_batch.status is distinct from 'Completed'
     or v_batch.start_date is distinct from timestamp '2026-10-26 00:00:00'
     or v_batch.end_date is distinct from timestamptz '2026-11-18 00:00:00+00' then
    raise exception 'postflight_failed: protected batch 5 facts changed';
  end if;

  if exists (select 1 from public.incubator_sessions where id = 4) then
    raise exception 'postflight_failed: id 4 exists';
  end if;

  select count(*) into v_sessions from public.incubator_sessions;
  if v_sessions <> 1 then
    raise exception 'postflight_failed: a session was created (count %)', v_sessions;
  end if;

  if exists (select 1 from public.incubator_sessions where status = 'Active') then
    raise exception 'postflight_failed: an Active batch exists; this step must not start anything';
  end if;

  if to_regclass('public.incubation_batch_settings') is not null
     or to_regclass('public.start_requests') is not null
     or to_regclass('public.hardware_events') is not null then
    raise exception 'postflight_failed: Stage D+ tables must not exist in this stage';
  end if;

  select count(*) into v_settings from public.active_settings;
  if v_settings <> 1 or exists (select 1 from public.active_settings where session_id is not null) then
    raise exception 'postflight_failed: legacy settings row changed or was linked';
  end if;

  raise notice 'postflight_ok: batch 5 attributed; no batch, Start, settings link or id 4 was created';
end
$postflight$;

commit;

-- ============================================================================
-- 5. MANUAL READ-BACK AFTER COMMIT (read-only, run separately)
-- ============================================================================
--   select s.id, s.egg_type, s.egg_quantity, s.eggs_hatched, s.status,
--          s.start_date, s.end_date, (s.owner_user_id is not null) as owned
--   from public.incubator_sessions s order by s.id;
--   select session_id, count(*) from public.incubation_ownership group by session_id;
--   select count(*) from public.incubator_sessions where id = 4;
--
-- Cross-account denial is verified separately in 03_VERIFY_READONLY.sql and in
-- Stage E of the plan (a second verified account must see no batch 5).
-- ============================================================================
