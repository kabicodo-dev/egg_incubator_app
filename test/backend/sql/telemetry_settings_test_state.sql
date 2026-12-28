-- Disposable local emulation of the verified TEST per-batch state that the
-- new migrations depend on. NOT a production schema dump.
--
-- TEST already has active_settings.session_id, active_settings.owner_user_id,
-- a partial unique index and the batch-scoped SELECT policy (applied by an
-- earlier candidate chain). This file reproduces only those prerequisites so
-- 20261210090100 can be exercised locally. It also clears the fixture's
-- placeholder presets (egg_type only) so the catalog seed migration is the
-- source of the three approved rows in this chain.

alter table public.active_settings
  add column if not exists session_id bigint
    references public.incubator_sessions (id),
  add column if not exists owner_user_id uuid
    references auth.users (id);

create unique index if not exists active_settings_session_uidx
  on public.active_settings (session_id)
  where session_id is not null;

-- The fixture emulates legacy broad grants, including to PUBLIC. 20261208000000
-- revokes client INSERT but not the PUBLIC pseudo-role; remove it here so the
-- local direct-insert assertion reflects the intended lockdown.
revoke insert on table public.incubator_sessions from public;
revoke insert (id, egg_type, start_date, status, egg_quantity, end_date, eggs_hatched, temperature, owner_user_id)
  on public.incubator_sessions from public;

-- SEC-01 owner-assignment/lock triggers (verbatim behavior).
create or replace function public.active_settings_assign_owner()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
begin
  if new.owner_user_id is null then
    new.owner_user_id := auth.uid();
  end if;
  return new;
end;
$function$;

create or replace function public.active_settings_lock_owner()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $function$
begin
  if new.owner_user_id is distinct from old.owner_user_id then
    raise exception 'owner_user_id cannot be changed';
  end if;
  return new;
end;
$function$;

drop trigger if exists active_settings_assign_owner_trg on public.active_settings;
create trigger active_settings_assign_owner_trg
  before insert on public.active_settings
  for each row execute function public.active_settings_assign_owner();

drop trigger if exists active_settings_lock_owner_trg on public.active_settings;
create trigger active_settings_lock_owner_trg
  before update on public.active_settings
  for each row execute function public.active_settings_lock_owner();

-- Match TEST: batch-scoped SELECT, no legacy ALL policy.
drop policy if exists legacy_open on public.active_settings;
drop policy if exists active_settings_select_batch on public.active_settings;
create policy active_settings_select_batch
  on public.active_settings
  for select
  to authenticated
  using (
    session_id is not null
    and public.incubation_can_read(session_id)
  );

-- The fixture's preset placeholders carry no settings; the seed migration
-- inserts the approved rows in this chain.
delete from public.incubator_presets;

-- The seed inserts explicit session ids 1 and 2; advance the identity sequence
-- so a new Start does not collide with them.
select setval(
  pg_get_serial_sequence('public.incubator_sessions', 'id'),
  coalesce((select max(id) from public.incubator_sessions), 1)
);
