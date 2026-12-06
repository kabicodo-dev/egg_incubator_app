-- ============================================================================
-- Per-batch settings + atomic start RPC
-- ============================================================================
-- STATUS: PENDING until applied to TEST, then MAIN.
--
-- PREREQUISITES
--   SHARE-01 (incubation_ownership / incubation_is_owner) and SEC-01
--   (active_settings.owner_user_id, verified-account helpers) must already be
--   applied. TEST has both; MAIN receives them earlier in the same chain.
--
-- WHY
--   1. SEC-01 made active_settings owner-scoped, but SEC-04 also created a
--      GLOBAL singleton index on ((1)). Two verified owners therefore cannot
--      each keep their own setpoints: the second insert hits 23505 and the
--      second update is denied by the owner policy.
--   2. Starting a batch is currently two client writes (session, then
--      settings). A failure between them leaves a batch with no setpoints.
--   3. The client's 23505 singleton-recovery path is no longer meaningful.
--
-- EFFECTS
--   * active_settings gains session_id (one settings row per batch).
--   * The global singleton index is dropped and replaced by a unique index on
--     session_id.
--   * Settings reads are scoped by incubation_can_read(session_id); all
--     writes go through the start/update RPCs (SECURITY DEFINER).
--   * start_incubation() creates the session, ownership row and settings row
--     in one transaction, enforcing verified identity, 6-12 eggs and one
--     active batch per owner.
--   * update_incubation_settings() edits only the caller-owned batch.
--   * The owner lock trigger now allows a one-time null -> value claim so the
--     legacy session can be assigned to a real account.
--   * incubation_claim_legacy_session() is ported for that one-time claim.
--
-- ROLLBACK (manual, emergency only)
--   drop function if exists public.start_incubation(text,integer,timestamp,numeric,numeric,integer);
--   drop function if exists public.update_incubation_settings(bigint,text,numeric,numeric,integer);
--   drop index if exists public.active_settings_session_uidx;
--   alter table public.active_settings drop column if exists session_id;
--   create unique index if not exists active_settings_singleton
--     on public.active_settings ((1));
--   Recreate the SEC-01 active_settings policies before reopening the app.
-- ============================================================================

do $guard$
begin
  if to_regclass('public.incubation_ownership') is null
     or to_regprocedure('public.incubation_is_owner(bigint)') is null then
    raise exception
      'per-batch settings require the SHARE-01 baseline (incubation_ownership / incubation_is_owner)';
  end if;

  if not exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'active_settings'
      and column_name = 'owner_user_id'
  ) then
    raise exception
      'per-batch settings require SEC-01 (active_settings.owner_user_id)';
  end if;
end
$guard$;

-- ---------------------------------------------------------------------------
-- 1. active_settings becomes one row per batch
-- ---------------------------------------------------------------------------
alter table public.active_settings
  add column if not exists session_id bigint;

-- Link the legacy global row to the active batch when one exists. Only a
-- single unlinked row is adopted: with several stray rows there is no way to
-- tell which batch each belongs to, and linking them all would collide with
-- the per-session unique index below.
do $link$
declare
  v_session_id bigint;
  v_unlinked   integer;
begin
  select count(*) into v_unlinked
  from public.active_settings
  where session_id is null;

  select id into v_session_id
  from public.incubator_sessions
  where status = 'Active'
  order by id desc
  limit 1;

  if v_unlinked = 1 and v_session_id is not null then
    update public.active_settings a
       set session_id = v_session_id,
           owner_user_id = coalesce(
             a.owner_user_id,
             (select s.owner_user_id
                from public.incubator_sessions s
               where s.id = v_session_id)
           )
     where a.session_id is null;
  end if;
end
$link$;

do $fk$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'active_settings_session_id_fkey'
      and conrelid = 'public.active_settings'::regclass
  ) then
    alter table public.active_settings
      add constraint active_settings_session_id_fkey
      foreign key (session_id)
      references public.incubator_sessions(id)
      on delete cascade;
  end if;
end
$fk$;

drop index if exists public.active_settings_singleton;

create unique index if not exists active_settings_session_uidx
  on public.active_settings (session_id)
  where session_id is not null;

-- ---------------------------------------------------------------------------
-- 2. Settings RLS: read with the batch; writes are RPC-only
-- ---------------------------------------------------------------------------
drop policy if exists active_settings_select_verified on public.active_settings;
drop policy if exists active_settings_insert_owner on public.active_settings;
drop policy if exists active_settings_update_owner on public.active_settings;

drop policy if exists active_settings_select_batch on public.active_settings;
create policy active_settings_select_batch
  on public.active_settings
  for select
  to authenticated
  using (
    session_id is not null
    and public.incubation_can_read(session_id)
  );

revoke all on public.active_settings from anon;
-- SEC-01 granted UPDATE at column level, which a table-level REVOKE does not
-- remove. Revoke the columns explicitly; RLS also has no UPDATE policy left.
revoke update (egg_type, target_temperature, target_humidity, incubation_days)
  on public.active_settings from authenticated;
revoke insert, update, delete, truncate, references, trigger
  on public.active_settings from authenticated;
grant select on public.active_settings to authenticated;

-- ---------------------------------------------------------------------------
-- 3. Verified-account helpers (ported from the reviewed hardening draft)
-- ---------------------------------------------------------------------------
create or replace function public.incubation_is_verified_user()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $function$
  select auth.uid() is not null
     and coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) = false
     and exists (
       select 1
       from auth.users u
       where u.id = auth.uid()
         and u.email_confirmed_at is not null
     );
$function$;

create or replace function public.incubation_is_active_monitor(p_session_id bigint)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $function$
  select public.incubation_is_verified_user()
     and exists (
       select 1
       from public.incubation_memberships m
       join auth.users u on u.id = auth.uid()
       where m.session_id = p_session_id
         and m.user_id = auth.uid()
         and m.role = 'monitor'
         and m.status = 'active'
         and m.accepted_at is not null
         and m.invitee_email = lower(trim(u.email))
         and u.email_confirmed_at is not null
     );
$function$;

-- A null owner may be claimed exactly once; an assigned owner is immutable.
-- Client UPDATE grants never include owner_user_id, so this only widens the
-- admin/security-definer path used by the legacy claim.
create or replace function public.incubator_sessions_lock_owner()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $function$
begin
  if old.owner_user_id is not null
     and new.owner_user_id is distinct from old.owner_user_id then
    raise exception 'owner_user_id cannot be changed';
  end if;
  return new;
end;
$function$;

create or replace function public.incubation_claim_legacy_session(
  p_session_id    bigint,
  p_owner_user_id uuid
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
begin
  if not exists (
    select 1 from public.incubator_sessions s where s.id = p_session_id
  ) then
    raise exception 'not_found';
  end if;

  if not exists (
    select 1 from auth.users u where u.id = p_owner_user_id
  ) then
    raise exception 'not_found';
  end if;

  if exists (
    select 1
    from public.incubation_ownership o
    where o.session_id = p_session_id
      and o.owner_user_id <> p_owner_user_id
  ) then
    raise exception 'session_already_owned';
  end if;

  update public.incubator_sessions
     set owner_user_id = p_owner_user_id
   where id = p_session_id;

  insert into public.incubation_ownership (session_id, owner_user_id)
  values (p_session_id, p_owner_user_id)
  on conflict (session_id) do nothing;

  -- The linked legacy settings row may predate ownership; stamp it too so the
  -- batch and its setpoints agree on the owner.
  update public.active_settings
     set owner_user_id = p_owner_user_id
   where session_id = p_session_id
     and owner_user_id is null;
end;
$function$;

-- ---------------------------------------------------------------------------
-- 3b. Result integrity helpers (ported from the reviewed hardening draft)
-- ---------------------------------------------------------------------------
-- The baseline approval trigger completed ANY session on ANY approved result,
-- whoever inserted it, and even when the session was already Completed. Only
-- the owner may approve, and only a still-Active batch can be completed.
create or replace function public.incubation_results_apply_approval()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
begin
  if new.status <> 'approved' then
    return new;
  end if;

  if tg_op = 'UPDATE' and old.status = 'approved' then
    return new;
  end if;

  if auth.uid() is not null
     and not public.incubation_is_owner(new.session_id) then
    raise exception 'not_authorized';
  end if;

  if not exists (
    select 1
    from public.incubator_sessions s
    where s.id = new.session_id
      and s.status = 'Active'
  ) then
    raise exception 'invalid_state';
  end if;

  update public.incubator_sessions
     set status       = 'Completed',
         end_date     = coalesce(end_date, now()),
         eggs_hatched = new.eggs_hatched
   where id = new.session_id
     and status = 'Active';

  return new;
end;
$function$;

-- Server-side egg-count bound: a result can never exceed the batch size.
create or replace function public.incubation_results_validate_count()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
declare
  v_quantity integer;
begin
  if new.eggs_hatched is null or new.eggs_hatched < 0 then
    raise exception 'invalid_quantity';
  end if;

  select s.egg_quantity
  into v_quantity
  from public.incubator_sessions s
  where s.id = new.session_id;

  if v_quantity is not null and new.eggs_hatched > v_quantity then
    raise exception 'invalid_quantity';
  end if;

  return new;
end;
$function$;

drop trigger if exists incubation_results_validate_count_trg
  on public.incubation_results;
create trigger incubation_results_validate_count_trg
before insert or update on public.incubation_results
for each row execute function public.incubation_results_validate_count();

-- Persist invitation expiry. Idempotent; safe for a scheduled job later.
create or replace function public.incubation_expire_stale_invitations(
  p_session_id bigint default null
)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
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
$function$;

-- ---------------------------------------------------------------------------
-- 4. Atomic start
-- ---------------------------------------------------------------------------
create or replace function public.start_incubation(
  p_egg_type            text,
  p_egg_quantity        integer,
  p_start_date          timestamp,
  p_target_temperature  numeric,
  p_target_humidity     numeric,
  p_incubation_days     integer
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
declare
  v_uid         uuid := auth.uid();
  v_session_id  bigint;
  v_settings_id bigint;
begin
  if v_uid is null or not public.incubation_is_verified_user() then
    raise exception 'not_authorized';
  end if;

  if p_egg_type is null or length(trim(p_egg_type)) = 0 then
    raise exception 'invalid_species';
  end if;

  if p_egg_quantity is null
     or p_egg_quantity < 6
     or p_egg_quantity > 12 then
    raise exception 'invalid_quantity';
  end if;

  if p_incubation_days is null or p_incubation_days <= 0 then
    raise exception 'invalid_incubation_days';
  end if;

  if exists (
    select 1
    from public.incubator_sessions s
    where s.owner_user_id = v_uid
      and s.status = 'Active'
  ) then
    raise exception 'active_batch_exists';
  end if;

  insert into public.incubator_sessions
    (egg_type, start_date, egg_quantity, temperature, status, owner_user_id)
  values
    (p_egg_type, coalesce(p_start_date, now()::timestamp), p_egg_quantity,
     p_target_temperature, 'Active', v_uid)
  returning id into v_session_id;

  insert into public.active_settings
    (session_id, owner_user_id, egg_type,
     target_temperature, target_humidity, incubation_days)
  values
    (v_session_id, v_uid, p_egg_type,
     p_target_temperature, p_target_humidity, p_incubation_days)
  returning id into v_settings_id;

  return jsonb_build_object(
    'session_id', v_session_id,
    'settings_id', v_settings_id,
    'status', 'Active'
  );

exception
  when unique_violation then
    -- The per-owner active index is the final race guard.
    raise exception 'active_batch_exists';
end;
$function$;

create or replace function public.update_incubation_settings(
  p_session_id          bigint,
  p_egg_type            text,
  p_target_temperature  numeric,
  p_target_humidity     numeric,
  p_incubation_days     integer
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
declare
  v_settings_id bigint;
begin
  if auth.uid() is null or not public.incubation_is_verified_user() then
    raise exception 'not_authorized';
  end if;

  if not public.incubation_is_owner(p_session_id) then
    raise exception 'not_authorized';
  end if;

  if p_egg_type is null or length(trim(p_egg_type)) = 0 then
    raise exception 'invalid_species';
  end if;

  if p_incubation_days is null or p_incubation_days <= 0 then
    raise exception 'invalid_incubation_days';
  end if;

  update public.active_settings
     set egg_type           = p_egg_type,
         target_temperature = p_target_temperature,
         target_humidity    = p_target_humidity,
         incubation_days    = p_incubation_days
   where session_id = p_session_id
  returning id into v_settings_id;

  if v_settings_id is null then
    raise exception 'not_found';
  end if;

  return jsonb_build_object(
    'session_id', p_session_id,
    'settings_id', v_settings_id
  );
end;
$function$;

-- ---------------------------------------------------------------------------
-- 5. Grants
-- ---------------------------------------------------------------------------
revoke all on function public.incubation_is_verified_user()
  from public, anon;
grant execute on function public.incubation_is_verified_user()
  to authenticated;

revoke all on function public.incubation_is_active_monitor(bigint)
  from public, anon, authenticated;
grant execute on function public.incubation_is_active_monitor(bigint)
  to authenticated, service_role;

revoke all on function public.incubator_sessions_lock_owner()
  from public, anon, authenticated;

revoke all on function public.incubation_claim_legacy_session(bigint, uuid)
  from public, anon, authenticated;

revoke all on function public.start_incubation(
  text, integer, timestamp, numeric, numeric, integer)
  from public, anon, authenticated;
grant execute on function public.start_incubation(
  text, integer, timestamp, numeric, numeric, integer)
  to authenticated;

revoke all on function public.update_incubation_settings(
  bigint, text, numeric, numeric, integer)
  from public, anon, authenticated;
grant execute on function public.update_incubation_settings(
  bigint, text, numeric, numeric, integer)
  to authenticated;

revoke all on function public.incubation_results_apply_approval()
  from public, anon, authenticated;
revoke all on function public.incubation_results_validate_count()
  from public, anon, authenticated;
revoke all on function public.incubation_expire_stale_invitations(bigint)
  from public, anon;
grant execute on function public.incubation_expire_stale_invitations(bigint)
  to authenticated, service_role;
