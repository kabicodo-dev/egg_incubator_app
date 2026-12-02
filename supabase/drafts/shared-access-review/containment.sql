-- REVIEW ONLY / NOT DEPLOYABLE. Not a feature-complete SHARE-01 migration.
-- Apply ONLY in a disposable LOCAL test database after the base shared-access
-- schema. Never run the archived original hardening candidate.
-- No row backfill, owner assignment, lifecycle change, or cloud operation.
begin;

-- Explicit opt-in prevents accidental execution by ordinary migration runners.
do $$
begin
    if current_setting('smarthatch.disposable_local_review', true)
       is distinct from 'yes' then
        raise exception 'disposable_local_review_required';
    end if;
    if exists (
        select 1 from public.incubator_sessions s
        left join public.incubation_ownership o on o.session_id = s.id
        where s.owner_user_id is distinct from o.owner_user_id
    ) then
        raise exception 'ownership_mirror_conflict_requires_review';
    end if;
end;
$$;

create or replace function public.incubation_is_verified_user()
returns boolean
language sql stable security definer
set search_path = pg_catalog, pg_temp
as $$
    select exists (
        select 1 from auth.users u
        where u.id = auth.uid()
          and u.email is not null
          and btrim(u.email) <> ''
          and u.email_confirmed_at is not null
          and u.is_anonymous is false
    )
    and coalesce(auth.jwt() ->> 'is_anonymous', 'false') = 'false';
$$;

create or replace function public.incubation_current_verified_email()
returns text
language sql stable security definer
set search_path = pg_catalog, pg_temp
as $$
    select lower(btrim(u.email)) from auth.users u
    where u.id = auth.uid()
      and public.incubation_is_verified_user();
$$;

create or replace function public.incubation_is_owner(p_session_id bigint)
returns boolean
language sql stable security definer
set search_path = pg_catalog, pg_temp
as $$
    select public.incubation_is_verified_user() and exists (
        select 1 from public.incubation_ownership o
        where o.session_id = p_session_id and o.owner_user_id = auth.uid()
    );
$$;

create or replace function public.incubation_is_active_monitor(p_session_id bigint)
returns boolean
language sql stable security definer
set search_path = pg_catalog, pg_temp
as $$
    select public.incubation_is_verified_user() and exists (
        select 1 from public.incubation_memberships m
        where m.session_id = p_session_id
          and m.user_id = auth.uid()
          and m.role = 'monitor'
          and m.status = 'active'
          and m.accepted_at is not null
          and m.invitee_email = public.incubation_current_verified_email()
    );
$$;

-- Table REVOKE does NOT remove independently granted column privileges.
-- PUBLIC is a grant recipient too; revoke all three explicitly at both levels.
do $$
declare
    t text;
    c record;
    policy_row record;
    f record;
    sequence_name text;
begin
    foreach t in array array[
        'incubator_sessions', 'active_settings', 'sensor_readings',
        'incubation_ownership', 'incubation_memberships', 'incubation_results',
        'incubation_notifications', 'incubation_access_audit'
    ] loop
        execute format('alter table public.%I enable row level security', t);
        execute format('revoke all privileges on table public.%I from public, anon, authenticated', t);
        for c in
            select attname from pg_attribute
            where attrelid = format('public.%I', t)::regclass
              and attnum > 0 and not attisdropped
        loop
            execute format(
                'revoke select (%I), insert (%I), update (%I), references (%I) on table public.%I from public, anon, authenticated',
                c.attname, c.attname, c.attname, c.attname, t);
            sequence_name := pg_get_serial_sequence(format('public.%I', t), c.attname);
            if sequence_name is not null then
                execute format('revoke all privileges on sequence %s from public, anon, authenticated', sequence_name);
            end if;
        end loop;
        for policy_row in
            select policyname from pg_policies
            where schemaname = 'public' and tablename = t
        loop
            execute format('drop policy %I on public.%I', policy_row.policyname, t);
        end loop;
    end loop;

    -- SECURITY DEFINER RPCs bypass table ACL/RLS. Disable ALL shared entry
    -- points and internal helpers before selectively regranting read helpers.
    -- This is deliberate containment, NOT a claim that the RPCs were repaired.
    for f in
        select p.oid::regprocedure as signature
        from pg_proc p join pg_namespace n on n.oid = p.pronamespace
        where n.nspname = 'public'
          and (p.proname like 'shared\_%' escape '\'
               or p.proname like 'incubation\_%' escape '\')
    loop
        execute format('revoke all privileges on function %s from public, anon, authenticated', f.signature);
    end loop;
end;
$$;

grant execute on function public.incubation_is_verified_user(),
    public.incubation_current_verified_email(),
    public.incubation_is_owner(bigint),
    public.incubation_is_active_monitor(bigint),
    public.incubation_can_read(bigint) to authenticated;

-- Only scoped read access is restored. No writes even for owners: freezes
-- provenance and cascade deletion until audited mutation RPCs are reviewed.
grant select on table public.incubator_sessions, public.incubation_ownership,
    public.incubation_memberships, public.incubation_results,
    public.incubation_notifications, public.incubation_access_audit
    to authenticated;

create policy review_sessions_read on public.incubator_sessions
for select to authenticated using (public.incubation_can_read(id));
create policy review_ownership_read on public.incubation_ownership
for select to authenticated using (public.incubation_is_owner(session_id));
create policy review_memberships_read on public.incubation_memberships
for select to authenticated using (
    public.incubation_is_verified_user() and (
        public.incubation_is_owner(session_id)
        or user_id = auth.uid()
        or invitee_email = public.incubation_current_verified_email()
    )
);
create policy review_results_read on public.incubation_results
for select to authenticated using (public.incubation_can_read(session_id));
create policy review_notifications_read on public.incubation_notifications
for select to authenticated using (
    public.incubation_is_verified_user() and recipient_user_id = auth.uid()
);
create policy review_audit_read on public.incubation_access_audit
for select to authenticated using (public.incubation_is_owner(session_id));

-- Unscoped settings/readings intentionally receive NO policy or grant.
-- Presets and existing single-active index are unchanged.
commit;
