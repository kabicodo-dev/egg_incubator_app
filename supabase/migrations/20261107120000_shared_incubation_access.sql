-- ============================================================================
-- SmartHatch — Shared Incubator Access (contract v0.2)
-- ============================================================================
-- STATUS: NOT APPLIED — source only, no database connection was made.
-- SCOPE:  smarthatch-test only (reference `zbwntspdecngnicllwlw`). Never apply
--         this to the production "egg incubator" project without a separate,
--         explicitly scoped change.
-- SOURCE: docs/contracts/SmartHatch_Shared_Incubator_Access_AGREEMENT_v0.2.md
--
-- WHAT THIS MIGRATION DOES
--   * Adds per-incubation ownership and monitor memberships keyed to the
--     existing public.incubator_sessions.id (bigint).
--   * Adds one nullable column to the existing table:
--     public.incubator_sessions.owner_user_id (uuid → auth.users). No existing
--     column is removed, renamed or rewritten. New sessions are owned by their
--     creator via the two triggers below; existing rows keep owner_user_id
--     NULL and remain unclaimed/read-only. Ownership is NOT client-claimable:
--     there is no INSERT grant or INSERT policy on incubation_ownership, and
--     rows are created only by the session INSERT trigger or by an explicitly
--     authorized admin/service-role assignment.
--   * Enforces v0.2 rules server-side: maximum 5 concurrent (pending/active)
--     monitors, verified-email acceptance, one open result per session,
--     owner-only review, owner-recorded results final immediately, persistent
--     notifications and an append-only access audit trail.
--   * All client-facing writes go through SECURITY DEFINER RPCs. Tables are
--     RLS-protected and granted to `authenticated` only; `anon` gets nothing.
--
-- ASSUMPTIONS (see the delivery summary for the full list)
--   * "One incubation record" == one public.incubator_sessions row.
--   * Invitations expire lazily: an expired pending row is denied at accept
--     time and is swept to `expired` the next time the owner invites someone
--     for that session. There is no scheduled job in this migration.
--   * Approval completes the session only when it is still `Active`; an
--     already-completed/corrected session is never overwritten.
--   * Sessions that existed before this migration have owner_user_id = NULL.
--     They stay unclaimed and read-only under the new ownership tables until a
--     separately authorized admin assigns an owner. The migration deliberately
--     provides no client path to claim them (contract §10).
--
-- ROLLBACK (documented only; not part of the forward path)
--   drop trigger public.incubation_sessions_register_owner_trg on public.incubator_sessions;
--   drop trigger public.incubation_sessions_assign_owner_trg on public.incubator_sessions;
--   drop function public.incubation_sessions_register_owner();
--   drop function public.incubation_sessions_assign_owner();
--   drop index public.incubator_sessions_owner_idx;
--   alter table public.incubator_sessions drop column if exists owner_user_id;
--   drop table public.incubation_access_audit;
--   drop table public.incubation_notifications;
--   drop table public.incubation_results;
--   drop table public.incubation_memberships;
--   drop table public.incubation_ownership;
--   drop function public.shared_mark_notification(uuid, text);
--   drop function public.shared_list_notifications(integer);
--   drop function public.shared_review_result(uuid, boolean, text);
--   drop function public.shared_submit_result(bigint, integer);
--   drop function public.shared_accept_invitation(uuid);
--   drop function public.shared_revoke_monitor(uuid);
--   drop function public.shared_list_access(bigint);
--   drop function public.shared_invite_monitor(bigint, text);
--   drop function public.incubation_membership_summary(public.incubation_memberships);
--   drop function public.incubation_write_audit(bigint, text, uuid, jsonb);
--   drop function public.incubation_emit_notification(uuid, bigint, text, jsonb, text);
--   drop function public.incubation_results_apply_approval();
--   drop function public.incubation_memberships_enforce_limit();
--   drop function public.incubation_memberships_normalize_email();
--   drop function public.incubation_session_is_claimed(bigint);
--   drop function public.incubation_current_verified_email();
--   drop function public.incubation_can_read(bigint);
--   drop function public.incubation_is_active_monitor(bigint);
--   drop function public.incubation_is_owner(bigint);
-- ============================================================================


-- ----------------------------------------------------------------------------
-- 0. EXISTING SESSION OWNER LINK (additive, nullable)
-- ----------------------------------------------------------------------------
-- New sessions are owned by their creator (see the two session triggers in
-- section 4). Pre-existing rows are NOT backfilled: their owner_user_id stays
-- NULL so they remain unclaimed/read-only until an authorized admin assigns an
-- owner. There is intentionally no client-facing claim path.
--
-- NOTE: this column records provenance/attribution only. Authorization always
-- reads public.incubation_ownership (no client INSERT/UPDATE/DELETE grant), so
-- the pre-existing, broader RLS on incubator_sessions cannot be used to
-- escalate ownership by editing this column.
alter table public.incubator_sessions
    add column if not exists owner_user_id uuid references auth.users (id);

create index if not exists incubator_sessions_owner_idx
    on public.incubator_sessions (owner_user_id);


-- ----------------------------------------------------------------------------
-- 1. TABLES
-- ----------------------------------------------------------------------------

-- 1.1 Exactly one owner per incubation record.
create table if not exists public.incubation_ownership (
    session_id    bigint primary key
                  references public.incubator_sessions (id) on delete cascade,
    owner_user_id uuid not null references auth.users (id),
    created_at    timestamptz not null default now()
);

-- 1.2 Monitor invitations. `user_id` stays null until the invited account is
--     known (existing verified account at invite time, or on acceptance).
--     ON DELETE SET NULL keeps the invitation/audit row when an invitee
--     account is deleted, which invalidates access without reassigning it.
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
    invited_by    uuid not null references auth.users (id),
    invited_at    timestamptz not null default now(),
    accepted_at   timestamptz,
    revoked_at    timestamptz,
    revoked_by    uuid references auth.users (id),
    expires_at    timestamptz not null default (now() + interval '7 days')
);

-- 1.3 Hatch results. A monitor submission is provisional; an owner submission
--     is final immediately (enforced by the RPC, see section 6).
create table if not exists public.incubation_results (
    id           uuid primary key default gen_random_uuid(),
    session_id   bigint not null
                 references public.incubator_sessions (id) on delete cascade,
    submitted_by uuid not null references auth.users (id),
    submitted_at timestamptz not null default now(),
    eggs_hatched integer not null
                 constraint incubation_results_eggs_hatched_check
                 check (eggs_hatched >= 0),
    status       text not null default 'pending_owner_confirmation'
                 constraint incubation_results_status_check
                 check (status in ('pending_owner_confirmation', 'approved', 'returned')),
    reviewed_by  uuid references auth.users (id),
    reviewed_at  timestamptz,
    review_note  text
);

-- 1.4 Persistent, attributable, actionable notifications (in-app only).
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

-- 1.5 Append-only access trail. Rows are written by the RPCs below only.
create table if not exists public.incubation_access_audit (
    id             bigserial primary key,
    session_id     bigint references public.incubator_sessions (id) on delete cascade,
    actor_user_id  uuid references auth.users (id),
    action         text not null,
    target_user_id uuid references auth.users (id),
    detail         jsonb not null default '{}'::jsonb,
    created_at     timestamptz not null default now()
);


-- ----------------------------------------------------------------------------
-- 2. INDEXES AND UNIQUENESS
-- ----------------------------------------------------------------------------

-- Duplicate pending/active invitations for the same email + session are
-- idempotent (the RPC returns the existing row). Revoked/expired/declined
-- history rows are deliberately not covered, so they remain as audit trail.
create unique index if not exists incubation_memberships_open_email_uidx
    on public.incubation_memberships (session_id, invitee_email)
    where status in ('pending', 'active');

create index if not exists incubation_memberships_user_idx
    on public.incubation_memberships (user_id);

create index if not exists incubation_memberships_session_status_idx
    on public.incubation_memberships (session_id, status);

-- At most one result awaiting owner confirmation per incubation record.
create unique index if not exists incubation_results_open_uidx
    on public.incubation_results (session_id)
    where status = 'pending_owner_confirmation';

create index if not exists incubation_results_session_idx
    on public.incubation_results (session_id, submitted_at desc);

-- Duplicate notifications for the same event are deduplicated.
create unique index if not exists incubation_notifications_dedupe_uidx
    on public.incubation_notifications (recipient_user_id, dedupe_key)
    where dedupe_key is not null;

create index if not exists incubation_notifications_recipient_idx
    on public.incubation_notifications (recipient_user_id, created_at desc);

create index if not exists incubation_access_audit_session_idx
    on public.incubation_access_audit (session_id, created_at desc);


-- ----------------------------------------------------------------------------
-- 3. ACCESS HELPER FUNCTIONS
-- All are SECURITY DEFINER so RLS policies can consult auth.users and sibling
-- tables without granting direct table access to the caller. They are granted
-- to `authenticated` because policy expressions run as the calling role.
-- ----------------------------------------------------------------------------

-- Normalized verified email of the current user, or null when unverified.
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
      and u.email_confirmed_at is not null;
$$;

-- Has this incubation record already been claimed by an owner?
create or replace function public.incubation_session_is_claimed(p_session_id bigint)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
    select exists (
        select 1
        from public.incubation_ownership o
        where o.session_id = p_session_id
    );
$$;

-- Is the current user the owner of this incubation record?
create or replace function public.incubation_is_owner(p_session_id bigint)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
    select exists (
        select 1
        from public.incubation_ownership o
        where o.session_id = p_session_id
          and o.owner_user_id = auth.uid()
    );
$$;

-- Is the current user an accepted, active, verified-email monitor?
create or replace function public.incubation_is_active_monitor(p_session_id bigint)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
    select exists (
        select 1
        from public.incubation_memberships m
        join auth.users u on u.id = auth.uid()
        where m.session_id = p_session_id
          and m.user_id = auth.uid()
          and m.role = 'monitor'
          and m.status = 'active'
          and m.invitee_email = lower(trim(u.email))
          and u.email_confirmed_at is not null
          and (m.expires_at is null or m.accepted_at is not null)
    );
$$;

-- Owner or active monitor may read the incubation record.
create or replace function public.incubation_can_read(p_session_id bigint)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
    select public.incubation_is_owner(p_session_id)
        or public.incubation_is_active_monitor(p_session_id);
$$;

-- Owner-safe membership projection (never exposes user_id, so the invite
-- response cannot reveal whether an email already has an account).
create or replace function public.incubation_membership_summary(
    p_membership public.incubation_memberships
)
returns jsonb
language sql
stable
set search_path = public, pg_temp
as $$
    select jsonb_build_object(
        'id',           p_membership.id,
        'session_id',   p_membership.session_id,
        'invitee_email', p_membership.invitee_email,
        'role',         p_membership.role,
        'status',       p_membership.status,
        'invited_by',   p_membership.invited_by,
        'invited_at',   p_membership.invited_at,
        'accepted_at',  p_membership.accepted_at,
        'revoked_at',   p_membership.revoked_at,
        'expires_at',   p_membership.expires_at
    );
$$;


-- ----------------------------------------------------------------------------
-- 4. TRIGGERS
-- ----------------------------------------------------------------------------

-- 4.1 Normalize invitee_email to lower(trim(email)) on write.
create or replace function public.incubation_memberships_normalize_email()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
    if new.invitee_email is not null then
        new.invitee_email := lower(trim(new.invitee_email));
    end if;
    return new;
end;
$$;

drop trigger if exists incubation_memberships_normalize_email_trg on public.incubation_memberships;
create trigger incubation_memberships_normalize_email_trg
    before insert or update of invitee_email
    on public.incubation_memberships
    for each row
    execute function public.incubation_memberships_normalize_email();

-- 4.2 Server-side cap: at most 5 pending+active monitors per session.
--     NOTE: this counts pending invitations together with active monitors, so
--     it is STRICTER than the contract's wording "maximum 5 active monitors".
--     The stricter behavior is intentional (a pending invite reserves a slot
--     so a burst of invitations cannot over-subscribe a session). UI labels
--     should therefore read "invited or active" rather than "active only".
--     Locking the ownership row serializes concurrent invites without relying
--     on the UI.
create or replace function public.incubation_memberships_enforce_limit()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
    v_open_count integer;
begin
    if new.status is null or new.status not in ('pending', 'active') then
        return new;
    end if;

    perform 1
    from public.incubation_ownership o
    where o.session_id = new.session_id
    for update;

    select count(*)
    into v_open_count
    from public.incubation_memberships m
    where m.session_id = new.session_id
      and m.status in ('pending', 'active')
      and m.id <> new.id;

    if v_open_count >= 5 then
        raise exception 'monitor_limit_reached';
    end if;

    return new;
end;
$$;

drop trigger if exists incubation_memberships_enforce_limit_trg on public.incubation_memberships;
create trigger incubation_memberships_enforce_limit_trg
    before insert or update of status, session_id
    on public.incubation_memberships
    for each row
    execute function public.incubation_memberships_enforce_limit();

-- 4.3 Safety net: any transition of a result to `approved` (from the RPC or a
--     direct owner update) completes an Active session exactly once. The RPC
--     below also performs this explicitly; the `status = 'Active'` guard makes
--     the operation idempotent and prevents overwriting an existing completion.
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

    -- OLD is unassigned for INSERT triggers; only an UPDATE can be a no-op.
    if tg_op = 'UPDATE' then
        if old.status = 'approved' then
            return new;
        end if;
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

drop trigger if exists incubation_results_apply_approval_trg on public.incubation_results;
create trigger incubation_results_apply_approval_trg
    after insert or update of status
    on public.incubation_results
    for each row
    execute function public.incubation_results_apply_approval();

-- 4.4 Own new sessions by their creator. An explicit owner supplied by a
--     service-role/admin insert is preserved; anonymous inserts stay NULL and
--     therefore unclaimed. Existing rows are never touched by this trigger.
create or replace function public.incubation_sessions_assign_owner()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
    if new.owner_user_id is null and auth.uid() is not null then
        new.owner_user_id := auth.uid();
    end if;
    return new;
end;
$$;

drop trigger if exists incubation_sessions_assign_owner_trg on public.incubator_sessions;
create trigger incubation_sessions_assign_owner_trg
    before insert
    on public.incubator_sessions
    for each row
    execute function public.incubation_sessions_assign_owner();

-- 4.5 Mirror the session owner into incubation_ownership. SECURITY DEFINER so
--     the inserting client never needs (and never receives) write access to
--     the ownership table. The PK conflict clause preserves one owner per
--     session if an admin/service-role row already exists.
create or replace function public.incubation_sessions_register_owner()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
    if new.owner_user_id is not null then
        insert into public.incubation_ownership (session_id, owner_user_id)
        values (new.id, new.owner_user_id)
        on conflict (session_id) do nothing;
    end if;
    return new;
end;
$$;

drop trigger if exists incubation_sessions_register_owner_trg on public.incubator_sessions;
create trigger incubation_sessions_register_owner_trg
    after insert
    on public.incubator_sessions
    for each row
    execute function public.incubation_sessions_register_owner();


-- ----------------------------------------------------------------------------
-- 5. INTERNAL WRITE HELPERS (used only by the SECURITY DEFINER RPCs)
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
set search_path = public, pg_temp
as $$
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
$$;

create or replace function public.incubation_write_audit(
    p_session_id     bigint,
    p_action         text,
    p_target_user_id uuid,
    p_detail         jsonb
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
    insert into public.incubation_access_audit
        (session_id, actor_user_id, action, target_user_id, detail)
    values
        (p_session_id, auth.uid(), p_action, p_target_user_id,
         coalesce(p_detail, '{}'::jsonb));
end;
$$;


-- ----------------------------------------------------------------------------
-- 6. CLIENT-FACING RPCs (execute granted to authenticated only)
-- ----------------------------------------------------------------------------

-- 6.1 Invite a monitor by email. Idempotent for an existing pending/active
--     invitation; expired pending rows are swept first so the owner can
--     re-invite after the 7-day window.
create or replace function public.shared_invite_monitor(
    p_session_id bigint,
    p_email      text
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
    v_uid        uuid := auth.uid();
    v_email      text;
    v_user_id    uuid;
    v_existing   public.incubation_memberships%rowtype;
    v_membership public.incubation_memberships%rowtype;
    v_open_count integer;
begin
    if v_uid is null then
        raise exception 'not_authorized';
    end if;

    if not public.incubation_is_owner(p_session_id) then
        raise exception 'not_authorized';
    end if;

    v_email := lower(trim(coalesce(p_email, '')));
    if v_email = ''
       or v_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' then
        raise exception 'invalid_email';
    end if;

    -- Lazy expiry: free the email/limit slot for a fresh invitation.
    update public.incubation_memberships
       set status = 'expired'
     where session_id = p_session_id
       and status = 'pending'
       and expires_at <= now();

    select *
    into v_existing
    from public.incubation_memberships m
    where m.session_id = p_session_id
      and m.invitee_email = v_email
      and m.status in ('pending', 'active')
    limit 1;

    if found then
        return jsonb_build_object(
            'status', v_existing.status,
            'deduplicated', true,
            'membership', public.incubation_membership_summary(v_existing)
        );
    end if;

    select count(*)
    into v_open_count
    from public.incubation_memberships m
    where m.session_id = p_session_id
      and m.status in ('pending', 'active');

    if v_open_count >= 5 then
        raise exception 'monitor_limit_reached';
    end if;

    -- Link an existing verified account when the email already belongs to one.
    select u.id
    into v_user_id
    from auth.users u
    where lower(trim(u.email)) = v_email
      and u.email_confirmed_at is not null
    limit 1;

    begin
        insert into public.incubation_memberships
            (session_id, invitee_email, user_id, role, status, invited_by)
        values
            (p_session_id, v_email, v_user_id, 'monitor', 'pending', v_uid)
        returning * into v_membership;
    exception
        when unique_violation then
            -- Concurrent duplicate invite: return the row that won the race.
            select *
            into v_existing
            from public.incubation_memberships m
            where m.session_id = p_session_id
              and m.invitee_email = v_email
              and m.status in ('pending', 'active')
            limit 1;

            if found then
                return jsonb_build_object(
                    'status', v_existing.status,
                    'deduplicated', true,
                    'membership', public.incubation_membership_summary(v_existing)
                );
            end if;

            raise;
    end;

    perform public.incubation_write_audit(
        p_session_id,
        'invite',
        v_membership.user_id,
        jsonb_build_object(
            'membership_id', v_membership.id,
            'invitee_email', v_email
        )
    );

    if v_membership.user_id is not null then
        perform public.incubation_emit_notification(
            v_membership.user_id,
            p_session_id,
            'invitation',
            jsonb_build_object(
                'membership_id', v_membership.id,
                'session_id', p_session_id
            ),
            'invitation:' || v_membership.id::text
        );
    end if;

    return jsonb_build_object(
        'status', 'pending',
        'membership', public.incubation_membership_summary(v_membership)
    );
end;
$$;

-- 6.2 Read the access list. Owners see all rows and full emails; monitors see
--     only current (pending/active) rows with partially masked emails.
create or replace function public.shared_list_access(p_session_id bigint)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
    v_uid           uuid := auth.uid();
    v_is_owner      boolean;
    v_is_monitor    boolean;
    v_owner_user_id uuid;
    v_open_count    integer;
    v_members       jsonb;
begin
    if v_uid is null then
        raise exception 'not_authorized';
    end if;

    v_is_owner   := public.incubation_is_owner(p_session_id);
    v_is_monitor := public.incubation_is_active_monitor(p_session_id);

    if not v_is_owner and not v_is_monitor then
        raise exception 'not_authorized';
    end if;

    select o.owner_user_id
    into v_owner_user_id
    from public.incubation_ownership o
    where o.session_id = p_session_id;

    select count(*)
    into v_open_count
    from public.incubation_memberships m
    where m.session_id = p_session_id
      and m.status in ('pending', 'active');

    select coalesce(
               jsonb_agg(
                   public.incubation_membership_summary(m)
                   || jsonb_build_object(
                          'invitee_email',
                          case
                              when v_is_owner then m.invitee_email
                              else left(split_part(m.invitee_email, '@', 1), 1)
                                   || '***@'
                                   || split_part(m.invitee_email, '@', 2)
                          end
                      )
                   order by m.invited_at
               ),
               '[]'::jsonb
           )
    into v_members
    from public.incubation_memberships m
    where m.session_id = p_session_id
      and (v_is_owner or m.status in ('pending', 'active'));

    return jsonb_build_object(
        'session_id', p_session_id,
        'is_owner', v_is_owner,
        'monitor_limit', 5,
        'monitor_count', v_open_count,
        'owner_user_id', v_owner_user_id,
        'members', v_members
    );
end;
$$;

-- 6.3 Revoke a pending or active membership immediately (history retained).
create or replace function public.shared_revoke_monitor(p_membership_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
    v_uid        uuid := auth.uid();
    v_membership public.incubation_memberships%rowtype;
begin
    if v_uid is null then
        raise exception 'not_authorized';
    end if;

    select *
    into v_membership
    from public.incubation_memberships m
    where m.id = p_membership_id
    for update;

    if not found then
        raise exception 'not_found';
    end if;

    if not public.incubation_is_owner(v_membership.session_id) then
        raise exception 'not_authorized';
    end if;

    if v_membership.status = 'revoked' then
        return jsonb_build_object(
            'status', 'already_revoked',
            'membership', public.incubation_membership_summary(v_membership)
        );
    end if;

    if v_membership.status not in ('pending', 'active') then
        raise exception 'invalid_state';
    end if;

    update public.incubation_memberships
       set status     = 'revoked',
           revoked_at = now(),
           revoked_by = v_uid
     where id = p_membership_id
    returning * into v_membership;

    perform public.incubation_write_audit(
        v_membership.session_id,
        'revoke',
        v_membership.user_id,
        jsonb_build_object(
            'membership_id', v_membership.id,
            'invitee_email', v_membership.invitee_email
        )
    );

    if v_membership.user_id is not null then
        perform public.incubation_emit_notification(
            v_membership.user_id,
            v_membership.session_id,
            'access_revoked',
            jsonb_build_object(
                'membership_id', v_membership.id,
                'session_id', v_membership.session_id
            ),
            'access_revoked:' || v_membership.id::text
        );
    end if;

    return jsonb_build_object(
        'status', 'revoked',
        'membership', public.incubation_membership_summary(v_membership)
    );
end;
$$;

-- 6.4 Accept an invitation. Requires a verified email that matches the
--     invitation, and refuses an expired invitation.
create or replace function public.shared_accept_invitation(p_membership_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
    v_uid              uuid := auth.uid();
    v_email            text;
    v_email_confirmed  timestamptz;
    v_membership       public.incubation_memberships%rowtype;
    v_other_open_count integer;
    v_owner_user_id    uuid;
begin
    if v_uid is null then
        raise exception 'not_authorized';
    end if;

    select u.email, u.email_confirmed_at
    into v_email, v_email_confirmed
    from auth.users u
    where u.id = v_uid;

    if v_email is null then
        raise exception 'not_authorized';
    end if;

    if v_email_confirmed is null then
        raise exception 'email_not_verified';
    end if;

    select *
    into v_membership
    from public.incubation_memberships m
    where m.id = p_membership_id
    for update;

    if not found then
        raise exception 'not_found';
    end if;

    -- Idempotent acceptance by the same account.
    if v_membership.status = 'active' then
        if v_membership.user_id = v_uid then
            return jsonb_build_object(
                'status', 'active',
                'membership', public.incubation_membership_summary(v_membership)
            );
        end if;
        raise exception 'not_authorized';
    end if;

    if lower(trim(v_email)) <> v_membership.invitee_email then
        raise exception 'not_authorized';
    end if;

    if v_membership.user_id is not null and v_membership.user_id <> v_uid then
        raise exception 'not_authorized';
    end if;

    if v_membership.status = 'expired'
       or (v_membership.status = 'pending' and v_membership.expires_at <= now()) then
        raise exception 'invitation_expired';
    end if;

    if v_membership.status <> 'pending' then
        raise exception 'not_authorized';
    end if;

    select count(*)
    into v_other_open_count
    from public.incubation_memberships m
    where m.session_id = v_membership.session_id
      and m.status in ('pending', 'active')
      and m.id <> v_membership.id;

    if v_other_open_count >= 5 then
        raise exception 'monitor_limit_reached';
    end if;

    update public.incubation_memberships
       set status      = 'active',
           user_id     = v_uid,
           accepted_at = now()
     where id = v_membership.id
    returning * into v_membership;

    perform public.incubation_write_audit(
        v_membership.session_id,
        'accept',
        v_uid,
        jsonb_build_object(
            'membership_id', v_membership.id,
            'invitee_email', v_membership.invitee_email
        )
    );

    select o.owner_user_id
    into v_owner_user_id
    from public.incubation_ownership o
    where o.session_id = v_membership.session_id;

    perform public.incubation_emit_notification(
        v_owner_user_id,
        v_membership.session_id,
        'invitation_accepted',
        jsonb_build_object(
            'membership_id', v_membership.id,
            'session_id', v_membership.session_id,
            'user_id', v_uid
        ),
        'invitation_accepted:' || v_membership.id::text
    );

    return jsonb_build_object(
        'status', 'active',
        'membership', public.incubation_membership_summary(v_membership)
    );
end;
$$;

-- 6.5 Record a hatch result. Monitor -> pending owner confirmation.
--     Owner -> approved/final immediately, and the session is completed when
--     it is still Active.
create or replace function public.shared_submit_result(
    p_session_id   bigint,
    p_eggs_hatched integer
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
    v_uid           uuid := auth.uid();
    v_is_owner      boolean;
    v_is_monitor    boolean;
    v_owner_user_id uuid;
    v_session       public.incubator_sessions%rowtype;
    v_result        public.incubation_results%rowtype;
begin
    if v_uid is null then
        raise exception 'not_authorized';
    end if;

    if p_eggs_hatched is null or p_eggs_hatched < 0 then
        raise exception 'invalid_quantity';
    end if;

    v_is_owner   := public.incubation_is_owner(p_session_id);
    v_is_monitor := public.incubation_is_active_monitor(p_session_id);

    if not v_is_owner and not v_is_monitor then
        raise exception 'not_authorized';
    end if;

    select *
    into v_session
    from public.incubator_sessions s
    where s.id = p_session_id;

    if not found then
        raise exception 'not_found';
    end if;

    -- One open result per session, for every role.
    if exists (
        select 1
        from public.incubation_results r
        where r.session_id = p_session_id
          and r.status = 'pending_owner_confirmation'
    ) then
        raise exception 'open_result_exists';
    end if;

    select o.owner_user_id
    into v_owner_user_id
    from public.incubation_ownership o
    where o.session_id = p_session_id;

    -- Owner-recorded result: final immediately, no self-approval loop.
    if v_is_owner then
        insert into public.incubation_results
            (session_id, submitted_by, eggs_hatched, status, reviewed_by, reviewed_at)
        values
            (p_session_id, v_uid, p_eggs_hatched, 'approved', v_uid, now())
        returning * into v_result;

        update public.incubator_sessions
           set status       = 'Completed',
               end_date     = coalesce(end_date, now()),
               eggs_hatched = p_eggs_hatched
         where id = p_session_id
           and status = 'Active';

        perform public.incubation_write_audit(
            p_session_id,
            'submit',
            v_owner_user_id,
            jsonb_build_object(
                'result_id', v_result.id,
                'eggs_hatched', p_eggs_hatched,
                'final', true
            )
        );

        perform public.incubation_write_audit(
            p_session_id,
            'approve',
            v_uid,
            jsonb_build_object(
                'result_id', v_result.id,
                'eggs_hatched', p_eggs_hatched,
                'self_approved', true
            )
        );

        return jsonb_build_object(
            'status', 'approved',
            'result', to_jsonb(v_result)
        );
    end if;

    -- A monitor may record a result only while the batch is in progress;
    -- completed batches are corrected by the owner only.
    if v_session.status is distinct from 'Active' then
        raise exception 'invalid_state';
    end if;

    -- Monitor-recorded result: provisional until the owner decides.
    begin
        insert into public.incubation_results
            (session_id, submitted_by, eggs_hatched, status)
        values
            (p_session_id, v_uid, p_eggs_hatched, 'pending_owner_confirmation')
        returning * into v_result;
    exception
        when unique_violation then
            raise exception 'open_result_exists';
    end;

    perform public.incubation_write_audit(
        p_session_id,
        'submit',
        v_owner_user_id,
        jsonb_build_object(
            'result_id', v_result.id,
            'eggs_hatched', p_eggs_hatched,
            'final', false
        )
    );

    perform public.incubation_emit_notification(
        v_owner_user_id,
        p_session_id,
        'result_pending',
        jsonb_build_object(
            'result_id', v_result.id,
            'session_id', p_session_id,
            'submitted_by', v_uid,
            'eggs_hatched', p_eggs_hatched
        ),
        'result_pending:' || v_result.id::text
    );

    return jsonb_build_object(
        'status', 'pending_owner_confirmation',
        'result', to_jsonb(v_result)
    );
end;
$$;

-- 6.6 Owner reviews a pending result. Approval completes an Active session;
--     return leaves the session Active and asks the monitor to resubmit.
create or replace function public.shared_review_result(
    p_result_id uuid,
    p_approve   boolean,
    p_note      text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
    v_uid    uuid := auth.uid();
    v_result public.incubation_results%rowtype;
begin
    if v_uid is null then
        raise exception 'not_authorized';
    end if;

    if p_approve is null then
        raise exception 'invalid_state';
    end if;

    select *
    into v_result
    from public.incubation_results r
    where r.id = p_result_id
    for update;

    if not found then
        raise exception 'not_found';
    end if;

    if not public.incubation_is_owner(v_result.session_id) then
        raise exception 'not_authorized';
    end if;

    if v_result.status <> 'pending_owner_confirmation' then
        raise exception 'invalid_state';
    end if;

    if p_approve then
        update public.incubation_results
           set status      = 'approved',
               reviewed_by = v_uid,
               reviewed_at = now(),
               review_note = p_note
         where id = p_result_id
        returning * into v_result;

        update public.incubator_sessions
           set status       = 'Completed',
               end_date     = coalesce(end_date, now()),
               eggs_hatched = v_result.eggs_hatched
         where id = v_result.session_id
           and status = 'Active';

        perform public.incubation_write_audit(
            v_result.session_id,
            'approve',
            v_result.submitted_by,
            jsonb_build_object(
                'result_id', v_result.id,
                'eggs_hatched', v_result.eggs_hatched,
                'review_note', p_note
            )
        );

        -- The actionable owner notification has been handled.
        update public.incubation_notifications
           set action_state = 'actioned'
         where recipient_user_id = v_uid
           and dedupe_key = 'result_pending:' || v_result.id::text
           and action_state <> 'actioned';

        if v_result.submitted_by <> v_uid then
            perform public.incubation_emit_notification(
                v_result.submitted_by,
                v_result.session_id,
                'result_approved',
                jsonb_build_object(
                    'result_id', v_result.id,
                    'session_id', v_result.session_id,
                    'eggs_hatched', v_result.eggs_hatched,
                    'reviewed_by', v_uid,
                    'review_note', p_note
                ),
                'result_approved:' || v_result.id::text
            );
        end if;

        return jsonb_build_object(
            'status', 'approved',
            'result', to_jsonb(v_result)
        );
    end if;

    update public.incubation_results
       set status      = 'returned',
           reviewed_by = v_uid,
           reviewed_at = now(),
           review_note = p_note
     where id = p_result_id
    returning * into v_result;

    perform public.incubation_write_audit(
        v_result.session_id,
        'return',
        v_result.submitted_by,
        jsonb_build_object(
            'result_id', v_result.id,
            'eggs_hatched', v_result.eggs_hatched,
            'review_note', p_note
        )
    );

    update public.incubation_notifications
       set action_state = 'actioned'
     where recipient_user_id = v_uid
       and dedupe_key = 'result_pending:' || v_result.id::text
       and action_state <> 'actioned';

    if v_result.submitted_by <> v_uid then
        perform public.incubation_emit_notification(
            v_result.submitted_by,
            v_result.session_id,
            'result_returned',
            jsonb_build_object(
                'result_id', v_result.id,
                'session_id', v_result.session_id,
                'eggs_hatched', v_result.eggs_hatched,
                'reviewed_by', v_uid,
                'review_note', p_note
            ),
            'result_returned:' || v_result.id::text
        );
    end if;

    return jsonb_build_object(
        'status', 'returned',
        'result', to_jsonb(v_result)
    );
end;
$$;

-- 6.7 Notification inbox for the current recipient.
create or replace function public.shared_list_notifications(p_limit integer default 50)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
    v_uid       uuid := auth.uid();
    v_limit     integer;
    v_items     jsonb;
    v_unread    integer;
begin
    if v_uid is null then
        raise exception 'not_authorized';
    end if;

    v_limit := least(greatest(coalesce(p_limit, 50), 1), 200);

    select coalesce(
               jsonb_agg(
                   jsonb_build_object(
                       'id', n.id,
                       'session_id', n.session_id,
                       'type', n.type,
                       'payload', n.payload,
                       'action_state', n.action_state,
                       'created_at', n.created_at
                   )
                   order by n.created_at desc
               ),
               '[]'::jsonb
           )
    into v_items
    from (
        select *
        from public.incubation_notifications
        where recipient_user_id = v_uid
        order by created_at desc
        limit v_limit
    ) n;

    select count(*)
    into v_unread
    from public.incubation_notifications
    where recipient_user_id = v_uid
      and action_state = 'unread';

    return jsonb_build_object(
        'notifications', v_items,
        'unread_count', v_unread
    );
end;
$$;

-- 6.8 Recipient-only notification state change.
create or replace function public.shared_mark_notification(
    p_notification_id uuid,
    p_state           text
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
    v_uid         uuid := auth.uid();
    v_notification public.incubation_notifications%rowtype;
begin
    if v_uid is null then
        raise exception 'not_authorized';
    end if;

    if p_state is null
       or p_state not in ('unread', 'read', 'actioned', 'dismissed') then
        raise exception 'invalid_state';
    end if;

    update public.incubation_notifications
       set action_state = p_state
     where id = p_notification_id
       and recipient_user_id = v_uid
    returning * into v_notification;

    if not found then
        raise exception 'not_found';
    end if;

    return jsonb_build_object(
        'id', v_notification.id,
        'session_id', v_notification.session_id,
        'type', v_notification.type,
        'payload', v_notification.payload,
        'action_state', v_notification.action_state,
        'created_at', v_notification.created_at
    );
end;
$$;


-- ----------------------------------------------------------------------------
-- 7. ROW LEVEL SECURITY
-- ----------------------------------------------------------------------------

-- 7.1 Ownership: read-only for the owner. There is deliberately NO client
--     INSERT policy and no UPDATE/DELETE path. Ownership rows are created only
--     by public.incubation_sessions_register_owner() when a session is
--     inserted, or by an explicitly authorized admin/service-role assignment.
--     This prevents first-come takeover of existing/legacy sessions
--     (contract §10: unclaimed is read-only).
alter table public.incubation_ownership enable row level security;

drop policy if exists incubation_ownership_select_owner on public.incubation_ownership;
create policy incubation_ownership_select_owner on public.incubation_ownership
    for select
    to authenticated
    using (owner_user_id = auth.uid());

-- 7.2 Memberships: owner sees all rows; a member sees their own row (linked
--     account, or a pending invitation matching their verified email).
--     Only the owner may insert/update/delete.
alter table public.incubation_memberships enable row level security;

drop policy if exists incubation_memberships_select_owner_or_member on public.incubation_memberships;
create policy incubation_memberships_select_owner_or_member on public.incubation_memberships
    for select
    to authenticated
    using (
        public.incubation_is_owner(session_id)
        or user_id = auth.uid()
        or invitee_email = public.incubation_current_verified_email()
    );

drop policy if exists incubation_memberships_insert_owner on public.incubation_memberships;
create policy incubation_memberships_insert_owner on public.incubation_memberships
    for insert
    to authenticated
    with check (
        public.incubation_is_owner(session_id)
        and invited_by = auth.uid()
    );

drop policy if exists incubation_memberships_update_owner on public.incubation_memberships;
create policy incubation_memberships_update_owner on public.incubation_memberships
    for update
    to authenticated
    using (public.incubation_is_owner(session_id))
    with check (public.incubation_is_owner(session_id));

drop policy if exists incubation_memberships_delete_owner on public.incubation_memberships;
create policy incubation_memberships_delete_owner on public.incubation_memberships
    for delete
    to authenticated
    using (public.incubation_is_owner(session_id));

-- 7.3 Results: owner and active monitors read; monitors may only create a
--     pending row for themselves; only the owner may review a pending row.
alter table public.incubation_results enable row level security;

drop policy if exists incubation_results_select_owner_or_monitor on public.incubation_results;
create policy incubation_results_select_owner_or_monitor on public.incubation_results
    for select
    to authenticated
    using (public.incubation_can_read(session_id));

drop policy if exists incubation_results_insert_owner_or_monitor on public.incubation_results;
create policy incubation_results_insert_owner_or_monitor on public.incubation_results
    for insert
    to authenticated
    with check (
        submitted_by = auth.uid()
        and (
            public.incubation_is_owner(session_id)
            or (
                public.incubation_is_active_monitor(session_id)
                and status = 'pending_owner_confirmation'
                and reviewed_by is null
                and reviewed_at is null
            )
        )
    );

drop policy if exists incubation_results_update_owner_pending on public.incubation_results;
create policy incubation_results_update_owner_pending on public.incubation_results
    for update
    to authenticated
    using (
        status = 'pending_owner_confirmation'
        and public.incubation_is_owner(session_id)
    )
    with check (
        status in ('approved', 'returned')
        and reviewed_by = auth.uid()
        and public.incubation_is_owner(session_id)
    );

-- 7.4 Notifications: recipient-only read and state change; no client insert.
alter table public.incubation_notifications enable row level security;

drop policy if exists incubation_notifications_select_recipient on public.incubation_notifications;
create policy incubation_notifications_select_recipient on public.incubation_notifications
    for select
    to authenticated
    using (recipient_user_id = auth.uid());

drop policy if exists incubation_notifications_update_recipient on public.incubation_notifications;
create policy incubation_notifications_update_recipient on public.incubation_notifications
    for update
    to authenticated
    using (recipient_user_id = auth.uid())
    with check (recipient_user_id = auth.uid());

-- 7.5 Audit: owner-only read. Append-only from the server; no client writes.
alter table public.incubation_access_audit enable row level security;

drop policy if exists incubation_access_audit_select_owner on public.incubation_access_audit;
create policy incubation_access_audit_select_owner on public.incubation_access_audit
    for select
    to authenticated
    using (public.incubation_is_owner(session_id));


-- ----------------------------------------------------------------------------
-- 8. GRANTS
-- ----------------------------------------------------------------------------

-- 8.1 Tables: remove the project-wide default grants, then grant only what
--     each role needs. `anon` receives no access at all.
revoke all on table public.incubation_ownership    from anon, authenticated;
revoke all on table public.incubation_memberships  from anon, authenticated;
revoke all on table public.incubation_results      from anon, authenticated;
revoke all on table public.incubation_notifications from anon, authenticated;
revoke all on table public.incubation_access_audit from anon, authenticated;

-- Ownership is server-created only: no client INSERT/UPDATE/DELETE grant.
revoke insert on table public.incubation_ownership from authenticated;
grant select on table public.incubation_ownership to authenticated;

grant select, insert, update, delete
    on table public.incubation_memberships to authenticated;

-- Review may only touch the review columns, never eggs_hatched/submitted_by.
grant select, insert on table public.incubation_results to authenticated;
grant update (status, reviewed_by, reviewed_at, review_note)
    on table public.incubation_results to authenticated;

-- A recipient may only change their own action state, never the payload/type.
grant select on table public.incubation_notifications to authenticated;
grant update (action_state)
    on table public.incubation_notifications to authenticated;

grant select
    on table public.incubation_access_audit to authenticated;

-- 8.2 Sequence: audit ids are generated server-side only.
revoke all on sequence public.incubation_access_audit_id_seq
    from anon, authenticated;

-- 8.3 Helper functions used by RLS policies and RPCs.
revoke all on function public.incubation_current_verified_email()
    from public, anon, authenticated;
grant execute on function public.incubation_current_verified_email()
    to authenticated, service_role;

revoke all on function public.incubation_session_is_claimed(bigint)
    from public, anon, authenticated;
grant execute on function public.incubation_session_is_claimed(bigint)
    to authenticated, service_role;

revoke all on function public.incubation_is_owner(bigint)
    from public, anon, authenticated;
grant execute on function public.incubation_is_owner(bigint)
    to authenticated, service_role;

revoke all on function public.incubation_is_active_monitor(bigint)
    from public, anon, authenticated;
grant execute on function public.incubation_is_active_monitor(bigint)
    to authenticated, service_role;

revoke all on function public.incubation_can_read(bigint)
    from public, anon, authenticated;
grant execute on function public.incubation_can_read(bigint)
    to authenticated, service_role;

-- 8.4 Internal helpers and trigger functions: not callable by clients.
revoke all on function public.incubation_membership_summary(public.incubation_memberships)
    from public, anon, authenticated;
revoke all on function public.incubation_emit_notification(uuid, bigint, text, jsonb, text)
    from public, anon, authenticated;
revoke all on function public.incubation_write_audit(bigint, text, uuid, jsonb)
    from public, anon, authenticated;
revoke all on function public.incubation_memberships_normalize_email()
    from public, anon, authenticated;
revoke all on function public.incubation_memberships_enforce_limit()
    from public, anon, authenticated;
revoke all on function public.incubation_results_apply_approval()
    from public, anon, authenticated;
revoke all on function public.incubation_sessions_assign_owner()
    from public, anon, authenticated;
revoke all on function public.incubation_sessions_register_owner()
    from public, anon, authenticated;

-- 8.5 Client RPCs: authenticated only, never anon.
revoke all on function public.shared_invite_monitor(bigint, text)
    from public, anon, authenticated;
grant execute on function public.shared_invite_monitor(bigint, text)
    to authenticated;

revoke all on function public.shared_list_access(bigint)
    from public, anon, authenticated;
grant execute on function public.shared_list_access(bigint)
    to authenticated;

revoke all on function public.shared_revoke_monitor(uuid)
    from public, anon, authenticated;
grant execute on function public.shared_revoke_monitor(uuid)
    to authenticated;

revoke all on function public.shared_accept_invitation(uuid)
    from public, anon, authenticated;
grant execute on function public.shared_accept_invitation(uuid)
    to authenticated;

revoke all on function public.shared_submit_result(bigint, integer)
    from public, anon, authenticated;
grant execute on function public.shared_submit_result(bigint, integer)
    to authenticated;

revoke all on function public.shared_review_result(uuid, boolean, text)
    from public, anon, authenticated;
grant execute on function public.shared_review_result(uuid, boolean, text)
    to authenticated;

revoke all on function public.shared_list_notifications(integer)
    from public, anon, authenticated;
grant execute on function public.shared_list_notifications(integer)
    to authenticated;

revoke all on function public.shared_mark_notification(uuid, text)
    from public, anon, authenticated;
grant execute on function public.shared_mark_notification(uuid, text)
    to authenticated;


-- ----------------------------------------------------------------------------
-- 9. VERIFY (read-only; run manually after a separately authorized apply)
-- ----------------------------------------------------------------------------
--   select tablename, policyname, cmd, roles
--   from pg_policies
--   where schemaname = 'public'
--     and tablename like 'incubation_%'
--   order by tablename, policyname;
--
--   select proname, prosecdef, proconfig
--   from pg_proc
--   where pronamespace = 'public'::regnamespace
--     and (proname like 'incubation%' or proname like 'shared_%')
--   order by proname;
--
--   select indexname, indexdef
--   from pg_indexes
--   where schemaname = 'public'
--     and tablename like 'incubation_%'
--   order by tablename, indexname;
-- ----------------------------------------------------------------------------
