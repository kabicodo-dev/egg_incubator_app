-- ============================================================================
-- Shared access hardening — P0 remediation for 20261107120000
-- ============================================================================
-- STATUS: NOT APPLIED. Review candidate only.
--
-- WHY THIS EXISTS
--   The shared-access migration (`20261107120000_shared_incubation_access.sql`)
--   adds owner/monitor tables and RPCs, but it does not remove the legacy
--   `USING (true)` policies and grants on `incubator_sessions`,
--   `active_settings` and `sensor_readings`. A caller can therefore ignore the
--   RPCs and read/write legacy rows directly. The review of 2026-12-02 also
--   found that memberships/results can be written directly, that anonymous
--   identities pass the `auth.uid() is not null` checks, and that the session
--   owner can be spoofed on insert.
--
--   This migration closes those paths. It does not add features and does not
--   change the Flutter client.
--
-- PREREQUISITES
--   1. `20261107120000_shared_incubation_access.sql` is applied.
--   2. The pre-checks in STEP 0 are run and their output reviewed.
--   3. The signed-in app build is released. Legacy clients still sign in
--      anonymously; they will lose read/write access to the legacy tables when
--      STEP 3 runs. Plan the deploy order deliberately.
--
-- SCOPE
--   * Verified, non-anonymous identity helper and hardened access helpers.
--   * Session ownership forced on insert; spoofed owner ids rejected.
--   * Result approval restricted to the owner and to Active sessions.
--   * Egg count validated against the session quantity in the database.
--   * One approved result per session.
--   * Legacy policies replaced with owner/monitor-scoped policies.
--   * Anonymous access removed; telemetry writes limited to authenticated.
--   * Memberships/results become RPC-only again.
--
-- NOT IN SCOPE (requires a decision, see the accompanying review record)
--   * `active_settings` and `sensor_readings` have no session/owner column, so
--     they remain project-global. They are limited to verified accounts, not
--     scoped per incubation.
--   * Monitor cap: the trigger counts pending + active (stricter than the
--     contract wording). Unchanged; the UI label needs to match.
--   * Accepted memberships do not expire; only pending invitations do.
--   * Email delivery of invitations.
--   * Global one-active-batch rule (D1/D2). Unchanged.
--
-- ROLLBACK
--   No down-migration is shipped. To revert, restore the policies and grants
--   from `20261107120000_shared_incubation_access.sql` section 7/8 and drop:
--     drop trigger if exists incubation_results_validate_count_trg on public.incubation_results;
--     drop function if exists public.incubation_results_validate_count();
--     drop function if exists public.incubation_is_verified_user();
--     drop function if exists public.incubation_require_verified_uid();
--     drop function if exists public.incubation_expire_stale_invitations(bigint);
--     drop function if exists public.incubation_claim_legacy_session(bigint, uuid);
--     drop index if exists public.incubation_results_approved_uidx;
--   Dropping the policies leaves the legacy tables without any policy, which
--   denies all access — restore the legacy policies before reopening the app.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- STEP 0 — PRE-CHECKS (read-only). Run first; stop on any unexpected row.
-- ----------------------------------------------------------------------------
-- 0a. Approved results must be unique per session before the unique index.
--     SELECT session_id, count(*) AS approved_count
--     FROM public.incubation_results
--     WHERE status = 'approved'
--     GROUP BY session_id
--     HAVING count(*) > 1;
--
-- 0b. Egg counts must already fit their session.
--     SELECT r.id, r.session_id, r.eggs_hatched, s.egg_quantity
--     FROM public.incubation_results r
--     JOIN public.incubator_sessions s ON s.id = r.session_id
--     WHERE r.eggs_hatched < 0
--        OR (s.egg_quantity IS NOT NULL AND r.eggs_hatched > s.egg_quantity);
--
-- 0c. At most one Active session (global rule, D1/D2).
--     SELECT id, egg_type, status FROM public.incubator_sessions WHERE status = 'Active';
--
-- 0d. Current policy surface, for the before/after report.
--     SELECT tablename, policyname, roles, cmd, qual, with_check
--     FROM pg_policies
--     WHERE schemaname = 'public'
--     ORDER BY tablename, policyname;
-- ----------------------------------------------------------------------------


-- ----------------------------------------------------------------------------
-- STEP 1 — VERIFIED IDENTITY
-- ----------------------------------------------------------------------------

-- A real account: authenticated, not an anonymous Supabase user, with a
-- confirmed email. Anonymous users have a non-null auth.uid(), so the old
-- `auth.uid() is not null` checks never excluded them.
create or replace function public.incubation_is_verified_user()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
    select auth.uid() is not null
       and coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) = false
       and exists (
           select 1
           from auth.users u
           where u.id = auth.uid()
             and u.email_confirmed_at is not null
       );
$$;

-- Raises instead of returning false, for RPC entry points.
create or replace function public.incubation_require_verified_uid()
returns uuid
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
    v_uid uuid := auth.uid();
begin
    if v_uid is null then
        raise exception 'not_authorized';
    end if;

    if not public.incubation_is_verified_user() then
        raise exception 'verification_required';
    end if;

    return v_uid;
end;
$$;

-- Redefined: verified email only, never for anonymous identities.
create or replace function public.incubation_current_verified_email()
returns text
language sql
stable
security definer
set search_path = public, pg_temp
as $$
    select lower(trim(u.email))
    from auth.users u
    where u.id = auth.uid()
      and u.email is not null
      and u.email_confirmed_at is not null
      and coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) = false;
$$;

-- Redefined: ownership only counts for a verified owner.
create or replace function public.incubation_is_owner(p_session_id bigint)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
    select public.incubation_is_verified_user()
       and exists (
           select 1
           from public.incubation_ownership o
           where o.session_id = p_session_id
             and o.owner_user_id = auth.uid()
       );
$$;

-- Redefined: a monitor must be accepted, active, verified, and still match the
-- invited email. Removed the `expires_at is null or accepted_at is not null`
-- clause, which was always true for active rows.
create or replace function public.incubation_is_active_monitor(p_session_id bigint)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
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
$$;


-- ----------------------------------------------------------------------------
-- STEP 2 — TRIGGER GUARDS
-- ----------------------------------------------------------------------------

-- Ownership is forced to the caller. An explicit different owner id is a
-- spoofing attempt and is rejected; service-role/admin inserts (auth.uid() is
-- null) may still set an owner explicitly.
create or replace function public.incubation_sessions_assign_owner()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
    if auth.uid() is not null then
        if not public.incubation_is_verified_user() then
            raise exception 'verification_required';
        end if;

        if new.owner_user_id is not null and new.owner_user_id <> auth.uid() then
            raise exception 'not_authorized';
        end if;

        new.owner_user_id := auth.uid();
    end if;

    return new;
end;
$$;

-- Approval completes an Active session exactly once, only for the owner.
-- The previous version completed any session on any approved row, whoever
-- inserted it.
create or replace function public.incubation_results_apply_approval()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
    if new.status <> 'approved' then
        return new;
    end if;

    -- OLD is unassigned for INSERT triggers, so only an UPDATE can be a no-op.
    if tg_op = 'UPDATE' then
        if old.status = 'approved' then
            return new;
        end if;
    end if;

    if auth.uid() is not null and not public.incubation_is_owner(new.session_id) then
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
$$;

-- Server-side egg-count bound. The client check is not a control.
create or replace function public.incubation_results_validate_count()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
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
$$;

drop trigger if exists incubation_results_validate_count_trg on public.incubation_results;
create trigger incubation_results_validate_count_trg
    before insert or update
    on public.incubation_results
    for each row
    execute function public.incubation_results_validate_count();


-- ----------------------------------------------------------------------------
-- STEP 3 — CONSTRAINTS
-- ----------------------------------------------------------------------------

-- One approved result per session. Pre-check 0a must be empty.
create unique index if not exists incubation_results_approved_uidx
    on public.incubation_results (session_id)
    where status = 'approved';

do $$
begin
    if not exists (
        select 1
        from pg_constraint
        where conrelid = 'public.incubation_results'::regclass
          and conname = 'incubation_results_eggs_hatched_nonnegative'
    ) then
        alter table public.incubation_results
            add constraint incubation_results_eggs_hatched_nonnegative
            check (eggs_hatched >= 0);
    end if;
end $$;


-- ----------------------------------------------------------------------------
-- STEP 4 — LEGACY TABLE LOCKDOWN
-- ----------------------------------------------------------------------------

-- Drop every legacy policy on the three legacy tables, whatever its name.
do $$
declare
    p record;
begin
    for p in
        select tablename, policyname
        from pg_policies
        where schemaname = 'public'
          and tablename in ('incubator_sessions', 'active_settings', 'sensor_readings')
    loop
        execute format('drop policy %I on public.%I', p.policyname, p.tablename);
    end loop;
end $$;

-- No anonymous access at all.
revoke all on table public.incubator_sessions,
                  public.active_settings,
                  public.sensor_readings
    from anon;

-- Readings are written by the bridge/app but never updated or deleted by a
-- client. Settings remain project-global reference configuration.
revoke all on table public.active_settings, public.sensor_readings from authenticated;
grant select, insert, update on table public.active_settings to authenticated;
grant select, insert on table public.sensor_readings to authenticated;

revoke all on table public.incubator_sessions from authenticated;
grant select, insert, update, delete on table public.incubator_sessions to authenticated;

-- Sessions: read only when owner or active monitor.
drop policy if exists incubator_sessions_select_scoped on public.incubator_sessions;
create policy incubator_sessions_select_scoped on public.incubator_sessions
    for select
    to authenticated
    using (public.incubation_can_read(id));

drop policy if exists incubator_sessions_insert_own on public.incubator_sessions;
create policy incubator_sessions_insert_own on public.incubator_sessions
    for insert
    to authenticated
    with check (
        public.incubation_is_verified_user()
        and owner_user_id = auth.uid()
    );

drop policy if exists incubator_sessions_update_owner on public.incubator_sessions;
create policy incubator_sessions_update_owner on public.incubator_sessions
    for update
    to authenticated
    using (public.incubation_is_owner(id))
    with check (public.incubation_is_owner(id));

drop policy if exists incubator_sessions_delete_owner on public.incubator_sessions;
create policy incubator_sessions_delete_owner on public.incubator_sessions
    for delete
    to authenticated
    using (public.incubation_is_owner(id));

-- Settings and readings are project-global (no owner/session column yet).
-- They are limited to verified accounts and left otherwise unscoped.
drop policy if exists active_settings_select_verified on public.active_settings;
create policy active_settings_select_verified on public.active_settings
    for select
    to authenticated
    using (public.incubation_is_verified_user());

drop policy if exists active_settings_insert_verified on public.active_settings;
create policy active_settings_insert_verified on public.active_settings
    for insert
    to authenticated
    with check (public.incubation_is_verified_user());

drop policy if exists active_settings_update_verified on public.active_settings;
create policy active_settings_update_verified on public.active_settings
    for update
    to authenticated
    using (public.incubation_is_verified_user())
    with check (public.incubation_is_verified_user());

drop policy if exists sensor_readings_select_verified on public.sensor_readings;
create policy sensor_readings_select_verified on public.sensor_readings
    for select
    to authenticated
    using (public.incubation_is_verified_user());

drop policy if exists sensor_readings_insert_verified on public.sensor_readings;
create policy sensor_readings_insert_verified on public.sensor_readings
    for insert
    to authenticated
    with check (public.incubation_is_verified_user());


-- ----------------------------------------------------------------------------
-- STEP 5 — MEMBERSHIPS AND RESULTS BECOME RPC-ONLY
-- ----------------------------------------------------------------------------

-- The RPC-only claim in the base migration was not true: full DML was granted
-- and owner write policies existed, allowing the owner to change role/user_id
-- or hard-delete an audited row.
revoke insert, update, delete on table public.incubation_memberships from authenticated;
revoke insert, update, delete on table public.incubation_results from authenticated;

drop policy if exists incubation_memberships_insert_owner on public.incubation_memberships;
drop policy if exists incubation_memberships_update_owner on public.incubation_memberships;
drop policy if exists incubation_memberships_delete_owner on public.incubation_memberships;

drop policy if exists incubation_results_insert_owner_or_monitor on public.incubation_results;
drop policy if exists incubation_results_update_owner_pending on public.incubation_results;

-- Select policies and grants are unchanged: the owner and the addressed member
-- may still read their own rows.


-- ----------------------------------------------------------------------------
-- STEP 6 — MAINTENANCE HELPERS
-- ----------------------------------------------------------------------------

-- Persist invitation expiry. Safe and idempotent; callable by any verified
-- account, or from a scheduled job once pg_cron is available.
create or replace function public.incubation_expire_stale_invitations(
    p_session_id bigint default null
)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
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
$$;

-- One-off administration helper for records that predate ownership (for
-- example session id 4 in the main project). Deliberately not executable by
-- `authenticated`: run it from the SQL editor as the postgres role.
create or replace function public.incubation_claim_legacy_session(
    p_session_id    bigint,
    p_owner_user_id uuid
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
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

    update public.incubator_sessions
       set owner_user_id = p_owner_user_id
     where id = p_session_id;

    insert into public.incubation_ownership (session_id, owner_user_id)
    values (p_session_id, p_owner_user_id)
    on conflict (session_id) do nothing;
end;
$$;


-- ----------------------------------------------------------------------------
-- STEP 7 — FUNCTION GRANTS
-- ----------------------------------------------------------------------------

revoke all on function public.incubation_is_verified_user() from public, anon;
grant execute on function public.incubation_is_verified_user() to authenticated;

revoke all on function public.incubation_require_verified_uid() from public, anon;
grant execute on function public.incubation_require_verified_uid() to authenticated;

revoke all on function public.incubation_expire_stale_invitations(bigint) from public, anon;
grant execute on function public.incubation_expire_stale_invitations(bigint) to authenticated;

revoke all on function public.incubation_claim_legacy_session(bigint, uuid) from public, anon, authenticated;

-- Trigger functions are not RPCs.
revoke all on function public.incubation_results_validate_count() from public, anon, authenticated;
revoke all on function public.incubation_sessions_assign_owner() from public, anon, authenticated;
revoke all on function public.incubation_results_apply_approval() from public, anon, authenticated;


-- ----------------------------------------------------------------------------
-- STEP 8 — VERIFY (run after applying)
-- ----------------------------------------------------------------------------
-- 8a. No legacy policies survive.
--     SELECT tablename, policyname FROM pg_policies
--     WHERE schemaname = 'public'
--       AND tablename IN ('incubator_sessions','active_settings','sensor_readings');
--     Expected: only the *_scoped / *_owner / *_verified policies above.
--
-- 8b. Anonymous grants are gone.
--     SELECT table_name, privilege_type FROM information_schema.role_table_grants
--     WHERE table_schema = 'public' AND grantee = 'anon'
--     ORDER BY table_name, privilege_type;
--     Expected: no rows for the three legacy tables.
--
-- 8c. Memberships/results have no client write grants.
--     SELECT table_name, privilege_type FROM information_schema.role_table_grants
--     WHERE table_schema = 'public' AND grantee = 'authenticated'
--       AND table_name IN ('incubation_memberships','incubation_results');
--     Expected: SELECT only.
--
-- 8d. Triggers exist.
--     SELECT tgname FROM pg_trigger
--     WHERE tgrelid IN ('public.incubator_sessions'::regclass,
--                       'public.incubation_results'::regclass)
--       AND NOT tgisinternal;
--
-- 8e. Approved results are unique.
--     SELECT indexname FROM pg_indexes WHERE schemaname='public'
--       AND indexname = 'incubation_results_approved_uidx';
--
-- 8f. Behavioural checks (as a verified non-owner account):
--     * direct INSERT into incubator_sessions with another owner id -> error
--     * direct SELECT of another owner's session -> 0 rows
--     * shared_invite_monitor by a non-owner -> not_authorized
--     * shared_submit_result with eggs_hatched > egg_quantity -> invalid_quantity
--     * second approval for the same session -> invalid_state / unique violation
-- ============================================================================
