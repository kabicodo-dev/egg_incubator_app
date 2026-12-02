-- ============================================================================
-- SEC-01 / #48 — Owner-only authorization hardening (verified accounts)
-- ============================================================================
-- STATUS: PENDING until applied to TEST. MAIN is NOT a target of this file.
--
-- TARGET / PREREQUISITE
--   SHARE-01 v0.2 / D32 owner-monitor model must already exist on TEST:
--   incubation_ownership, incubation_memberships, incubation_results,
--   incubation_notifications, incubation_access_audit, and the
--   incubation_* helper functions. This migration does NOT create that
--   baseline; it hardens it.
--
-- APPROVED RULE (SHARE-01 v0.2 + D32)
--   * Owner: sole authority to complete / approve a hatch result.
--   * Monitor: may read a shared batch and submit a provisional result only;
--     cannot complete, approve, change settings, or delete.
--   * Anonymous / unverified: no incubator access.
--
-- GAPS THIS CLOSES
--   1. incubation_is_owner() did not require a verified email, so an
--      unverified account that owned a row still passed owner checks.
--   2. incubator_sessions INSERT/SELECT trusted owner_user_id / auth.uid()
--      without an email-verification check.
--   3. active_settings had permissive PUBLIC INSERT/UPDATE/SELECT policies and
--      no owner link: any anon-key holder could change target temperature,
--      humidity and incubation days.
--   4. sensor_readings and incubator_presets were world-readable.
--   5. incubation_notifications exposed rows to unverified recipients.
--   6. incubation_* tables granted client write privileges that no policy
--      allows; they are revoked here for a least-privilege posture.
--
-- NOT CHANGED
--   * invitation / result / approval lifecycle RPCs and their SECURITY DEFINER
--     semantics (shared_invite_monitor, shared_submit_result,
--     shared_review_result, ...). #51's completion guard still applies.
--
-- ROLLBACK (manual, emergency only)
--   Recreate the previous permissive policies from
--   supabase/drafts/ROUND-28_MAIN_AUTH_RLS_READ_ONLY_INSPECTION.md and
--   re-grant table UPDATE/SELECT to anon. This reopens the documented risk.
-- ============================================================================

do $guard$
begin
  if to_regclass('public.incubation_ownership') is null
     or to_regprocedure('public.incubation_is_owner(bigint)') is null then
    raise exception
      'SEC-01 hardening requires the SHARE-01 baseline on TEST (incubation_ownership / incubation_is_owner). Do not run this on MAIN.';
  end if;
end
$guard$;

-- ---------------------------------------------------------------------------
-- 1. Owner identity requires a verified, non-anonymous account
-- ---------------------------------------------------------------------------
create or replace function public.incubation_is_owner(p_session_id bigint)
returns boolean
language sql
stable
security definer
set search_path to 'public', 'pg_temp'
as $function$
    select public.incubation_current_verified_email() is not null
       and exists (
           select 1
           from public.incubation_ownership o
           where o.session_id = p_session_id
             and o.owner_user_id = auth.uid()
       );
$function$;

-- SECURITY DEFINER so settings policies can tell whether an active batch
-- exists without being limited by the caller's row visibility.
create or replace function public.incubation_has_active_session()
returns boolean
language sql
stable
security definer
set search_path to 'public', 'pg_temp'
as $function$
    select exists (
        select 1 from public.incubator_sessions where status = 'Active'
    );
$function$;

create or replace function public.incubation_is_active_session_owner()
returns boolean
language sql
stable
security definer
set search_path to 'public', 'pg_temp'
as $function$
    select public.incubation_current_verified_email() is not null
       and exists (
           select 1
           from public.incubator_sessions s
           join public.incubation_ownership o on o.session_id = s.id
           where s.status = 'Active'
             and o.owner_user_id = auth.uid()
       );
$function$;

-- ---------------------------------------------------------------------------
-- 2. Session INSERT / SELECT require a verified owner or active monitor
-- ---------------------------------------------------------------------------
drop policy if exists "incubator_sessions_insert" on public.incubator_sessions;
create policy "incubator_sessions_insert"
  on public.incubator_sessions
  for insert
  to authenticated
  with check (
    public.incubation_current_verified_email() is not null
    and owner_user_id = auth.uid()
  );

drop policy if exists "incubator_sessions_select" on public.incubator_sessions;
create policy "incubator_sessions_select"
  on public.incubator_sessions
  for select
  to authenticated
  using (
    public.incubation_is_owner(id)
    or public.incubation_is_active_monitor(id)
  );

-- ---------------------------------------------------------------------------
-- 3. active_settings becomes owner-owned and owner-writable
-- ---------------------------------------------------------------------------
alter table public.active_settings
  add column if not exists owner_user_id uuid;

-- Backfill from the active batch owner, else the most recent batch owner.
update public.active_settings a
set owner_user_id = coalesce(
  (
    select o.owner_user_id
    from public.incubation_ownership o
    join public.incubator_sessions s on s.id = o.session_id
    where s.status = 'Active'
    order by s.id desc
    limit 1
  ),
  (
    select o.owner_user_id
    from public.incubation_ownership o
    join public.incubator_sessions s on s.id = o.session_id
    order by s.id desc
    limit 1
  )
)
where a.owner_user_id is null;

create or replace function public.active_settings_assign_owner()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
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
set search_path to 'public', 'pg_temp'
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

drop policy if exists "Anyone can insert active settings" on public.active_settings;
drop policy if exists "Anyone can read active settings" on public.active_settings;
drop policy if exists "Anyone can update active settings" on public.active_settings;
drop policy if exists "Authenticated users can insert settings" on public.active_settings;
drop policy if exists "Authenticated users can read settings" on public.active_settings;
drop policy if exists "Authenticated users can update settings" on public.active_settings;

create policy "active_settings_select_verified"
  on public.active_settings
  for select
  to authenticated
  using (public.incubation_current_verified_email() is not null);

create policy "active_settings_insert_owner"
  on public.active_settings
  for insert
  to authenticated
  with check (
    owner_user_id = auth.uid()
    and public.incubation_current_verified_email() is not null
    and (
      public.incubation_is_active_session_owner()
      or not public.incubation_has_active_session()
    )
  );

create policy "active_settings_update_owner"
  on public.active_settings
  for update
  to authenticated
  using (
    owner_user_id = auth.uid()
    and public.incubation_current_verified_email() is not null
  )
  with check (
    owner_user_id = auth.uid()
    and public.incubation_current_verified_email() is not null
  );

revoke all on public.active_settings from anon;
revoke insert, update, delete, truncate, references, trigger
  on public.active_settings from authenticated;
grant select, insert on public.active_settings to authenticated;
grant update (egg_type, target_temperature, target_humidity, incubation_days)
  on public.active_settings to authenticated;

-- ---------------------------------------------------------------------------
-- 4. sensor_readings: verified read; append-only via the trusted writer only
-- ---------------------------------------------------------------------------
drop policy if exists "Anyone can read sensor readings" on public.sensor_readings;
drop policy if exists "Anyone can insert sensor readings" on public.sensor_readings;

create policy "sensor_readings_select_verified"
  on public.sensor_readings
  for select
  to authenticated
  using (public.incubation_current_verified_email() is not null);

revoke all on public.sensor_readings from anon;
revoke insert, update, delete, truncate, references, trigger
  on public.sensor_readings from authenticated;
grant select on public.sensor_readings to authenticated;

-- ---------------------------------------------------------------------------
-- 5. incubator_presets: verified read-only reference data
-- ---------------------------------------------------------------------------
drop policy if exists "Anyone can read presets" on public.incubator_presets;

create policy "incubator_presets_select_verified"
  on public.incubator_presets
  for select
  to authenticated
  using (public.incubation_current_verified_email() is not null);

revoke all on public.incubator_presets from anon;
revoke insert, update, delete, truncate, references, trigger
  on public.incubator_presets from authenticated;
grant select on public.incubator_presets to authenticated;

-- ---------------------------------------------------------------------------
-- 6. Notifications / ownership: verified recipients only; RPC-only writes
-- ---------------------------------------------------------------------------
drop policy if exists "incubation_notifications_select_recipient" on public.incubation_notifications;
create policy "incubation_notifications_select_recipient"
  on public.incubation_notifications
  for select
  to authenticated
  using (
    recipient_user_id = auth.uid()
    and public.incubation_current_verified_email() is not null
  );

drop policy if exists "incubation_ownership_select_owner" on public.incubation_ownership;
create policy "incubation_ownership_select_owner"
  on public.incubation_ownership
  for select
  to authenticated
  using (public.incubation_is_owner(session_id));

revoke all on public.incubation_ownership,
              public.incubation_memberships,
              public.incubation_results,
              public.incubation_notifications,
              public.incubation_access_audit
  from anon;

revoke insert, update, delete, truncate, references, trigger
  on public.incubation_ownership from authenticated;
revoke insert, update, delete, truncate, references, trigger
  on public.incubation_memberships from authenticated;
revoke insert, update, delete, truncate, references, trigger
  on public.incubation_results from authenticated;
revoke insert, update, delete, truncate, references, trigger
  on public.incubation_notifications from authenticated;
revoke insert, update, delete, truncate, references, trigger
  on public.incubation_access_audit from authenticated;

grant select on public.incubation_ownership,
                 public.incubation_memberships,
                 public.incubation_results,
                 public.incubation_notifications,
                 public.incubation_access_audit
  to authenticated;
