-- ============================================================================
-- SHARE-01 baseline - shared incubation access (owner / monitor model)
-- ============================================================================
-- STATUS: RECONSTRUCTED on 2026-12-03 from the live smarthatch-test catalog
--         (project ref zbwntspdecngnicllwlw). The original SQL was applied to
--         TEST outside this repository; this file restores source-of-truth so a
--         fresh environment can reproduce the model.
--
-- TARGET
--   smarthatch-test ONLY. MAIN (`egg incubator`, suopuhgtwyqkpupzvdng) still
--   runs the legacy anonymous profile and must NOT apply this file or the
--   December hardening migrations that depend on it.
--
-- WHAT THIS CREATES
--   * incubator_sessions.owner_user_id and its one-active-batch-per-owner index
--   * incubation_ownership, incubation_memberships, incubation_results,
--     incubation_notifications, incubation_access_audit
--   * incubation_* / shared_* helper and lifecycle functions
--   * RLS policies for the owner / monitor model (SHARE-01 v0.2, D32)
--   * the grants captured from TEST at reconstruction time
--
-- IDEMPOTENCY
--   Every object is created only when absent, or dropped and recreated with
--   IF EXISTS. Replaying this file on TEST is a no-op apart from dropping and
--   recreating the same policies, triggers and functions.
--
-- NOTE
--   This is the pre-hardening baseline. SEC-01 / #48 hardening is applied by
--   later migrations (20261203000000 and 20261203000100), which tighten the
--   policies and grants created here.
--
-- VALIDATION (2026-12-03)
--   Replayed inside a rolled-back transaction on TEST after dropping the
--   SHARE-01 and December hardening objects. The resulting catalog was compared
--   with the captured pre-hardening catalog: columns, indexes, policies,
--   triggers, function identities, table grants and function ACLs all matched
--   (7/7 checks). The transaction ended with ROLLBACK; TEST data and the
--   post-hardening policies were left unchanged.
--
--   One deliberate tightening versus the observed TEST state: PUBLIC/anon
--   EXECUTE on the trigger function public.incubator_sessions_lock_owner() is
--   revoked here. Trigger functions do not need client EXECUTE.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 0. Owner link and one-active-batch-per-owner on incubator_sessions
-- ---------------------------------------------------------------------------
alter table public.incubator_sessions
  add column if not exists owner_user_id uuid;

do $guard$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'incubator_sessions_owner_user_id_fkey'
      and conrelid = 'public.incubator_sessions'::regclass
  ) then
    alter table public.incubator_sessions
      add constraint incubator_sessions_owner_user_id_fkey
      foreign key (owner_user_id) references auth.users(id);
  end if;
end
$guard$;

create index if not exists incubator_sessions_owner_idx
  on public.incubator_sessions (owner_user_id);

-- SHARE-01 replaces the global one-active index with one active batch per owner.
drop index if exists public.incubator_sessions_single_active;
create unique index if not exists incubator_sessions_single_active_per_owner
  on public.incubator_sessions (owner_user_id)
  where status = 'Active';

-- ---------------------------------------------------------------------------
-- 1. Tables
-- ---------------------------------------------------------------------------
create table if not exists public.incubation_ownership (
  session_id bigint not null,
  owner_user_id uuid not null,
  created_at timestamptz not null default now(),
  constraint incubation_ownership_pkey primary key (session_id),
  constraint incubation_ownership_session_id_fkey
    foreign key (session_id) references public.incubator_sessions(id) on delete cascade,
  constraint incubation_ownership_owner_user_id_fkey
    foreign key (owner_user_id) references auth.users(id)
);

create table if not exists public.incubation_memberships (
  id uuid not null default gen_random_uuid(),
  session_id bigint not null,
  invitee_email text not null,
  user_id uuid,
  role text not null default 'monitor',
  status text not null default 'pending',
  invited_by uuid not null,
  invited_at timestamptz not null default now(),
  accepted_at timestamptz,
  revoked_at timestamptz,
  revoked_by uuid,
  expires_at timestamptz not null default (now() + interval '7 days'),
  constraint incubation_memberships_pkey primary key (id),
  constraint incubation_memberships_role_check check (role = 'monitor'),
  constraint incubation_memberships_status_check
    check (status = any (array['pending', 'active', 'revoked', 'declined', 'expired'])),
  constraint incubation_memberships_session_id_fkey
    foreign key (session_id) references public.incubator_sessions(id) on delete cascade,
  constraint incubation_memberships_user_id_fkey
    foreign key (user_id) references auth.users(id) on delete set null,
  constraint incubation_memberships_invited_by_fkey
    foreign key (invited_by) references auth.users(id),
  constraint incubation_memberships_revoked_by_fkey
    foreign key (revoked_by) references auth.users(id)
);

create table if not exists public.incubation_results (
  id uuid not null default gen_random_uuid(),
  session_id bigint not null,
  submitted_by uuid not null,
  submitted_at timestamptz not null default now(),
  eggs_hatched integer not null,
  status text not null default 'pending_owner_confirmation',
  reviewed_by uuid,
  reviewed_at timestamptz,
  review_note text,
  constraint incubation_results_pkey primary key (id),
  constraint incubation_results_eggs_hatched_check check (eggs_hatched >= 0),
  constraint incubation_results_status_check
    check (status = any (array['pending_owner_confirmation', 'approved', 'returned'])),
  constraint incubation_results_session_id_fkey
    foreign key (session_id) references public.incubator_sessions(id) on delete cascade,
  constraint incubation_results_submitted_by_fkey
    foreign key (submitted_by) references auth.users(id),
  constraint incubation_results_reviewed_by_fkey
    foreign key (reviewed_by) references auth.users(id)
);

create table if not exists public.incubation_notifications (
  id uuid not null default gen_random_uuid(),
  recipient_user_id uuid not null,
  session_id bigint,
  type text not null,
  payload jsonb not null default '{}'::jsonb,
  action_state text not null default 'unread',
  created_at timestamptz not null default now(),
  dedupe_key text,
  constraint incubation_notifications_pkey primary key (id),
  constraint incubation_notifications_action_state_check
    check (action_state = any (array['unread', 'read', 'actioned', 'dismissed'])),
  constraint incubation_notifications_recipient_user_id_fkey
    foreign key (recipient_user_id) references auth.users(id) on delete cascade,
  constraint incubation_notifications_session_id_fkey
    foreign key (session_id) references public.incubator_sessions(id) on delete cascade
);

create table if not exists public.incubation_access_audit (
  id bigserial not null,
  session_id bigint,
  actor_user_id uuid,
  action text not null,
  target_user_id uuid,
  detail jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  constraint incubation_access_audit_pkey primary key (id),
  constraint incubation_access_audit_session_id_fkey
    foreign key (session_id) references public.incubator_sessions(id) on delete cascade,
  constraint incubation_access_audit_actor_user_id_fkey
    foreign key (actor_user_id) references auth.users(id),
  constraint incubation_access_audit_target_user_id_fkey
    foreign key (target_user_id) references auth.users(id)
);

-- ---------------------------------------------------------------------------
-- 2. Supporting indexes
-- ---------------------------------------------------------------------------
create index if not exists incubation_memberships_session_status_idx
  on public.incubation_memberships (session_id, status);

create unique index if not exists incubation_memberships_open_email_uidx
  on public.incubation_memberships (session_id, invitee_email)
  where status in ('pending', 'active');

create index if not exists incubation_memberships_user_idx
  on public.incubation_memberships (user_id);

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

-- ---------------------------------------------------------------------------
-- 3. Functions (verbatim from the live TEST catalog)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.incubation_current_verified_email()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
    select lower(trim(u.email))
    from auth.users u
    where u.id = auth.uid()
      and u.email is not null
      and u.email_confirmed_at is not null;
$function$;

CREATE OR REPLACE FUNCTION public.incubation_is_owner(p_session_id bigint)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
    select exists (
        select 1
        from public.incubation_ownership o
        where o.session_id = p_session_id
          and o.owner_user_id = auth.uid()
    );
$function$;

CREATE OR REPLACE FUNCTION public.incubation_is_active_monitor(p_session_id bigint)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION public.incubation_can_read(p_session_id bigint)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
    select public.incubation_is_owner(p_session_id)
        or public.incubation_is_active_monitor(p_session_id);
$function$;

CREATE OR REPLACE FUNCTION public.incubation_membership_summary(p_membership incubation_memberships)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION public.incubation_session_is_claimed(p_session_id bigint)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
    select exists (
        select 1
        from public.incubation_ownership o
        where o.session_id = p_session_id
    );
$function$;

CREATE OR REPLACE FUNCTION public.incubation_emit_notification(p_recipient_user_id uuid, p_session_id bigint, p_type text, p_payload jsonb, p_dedupe_key text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION public.incubation_write_audit(p_session_id bigint, p_action text, p_target_user_id uuid, p_detail jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
    insert into public.incubation_access_audit
        (session_id, actor_user_id, action, target_user_id, detail)
    values
        (p_session_id, auth.uid(), p_action, p_target_user_id,
         coalesce(p_detail, '{}'::jsonb));
end;
$function$;

CREATE OR REPLACE FUNCTION public.incubation_memberships_normalize_email()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
    if new.invitee_email is not null then
        new.invitee_email := lower(trim(new.invitee_email));
    end if;
    return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.incubation_memberships_enforce_limit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION public.incubation_results_apply_approval()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
    if new.status <> 'approved' then
        return new;
    end if;
    if tg_op = 'UPDATE' and old.status = 'approved' then
        return new;
    end if;

    update public.incubator_sessions
       set status       = 'Completed',
           end_date     = coalesce(end_date, now()),
           eggs_hatched = new.eggs_hatched
     where id = new.session_id
       and status in ('Active', 'Completed');

    return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.incubation_sessions_assign_owner()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
    if new.owner_user_id is null and auth.uid() is not null then
        new.owner_user_id := auth.uid();
    end if;
    return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.incubation_sessions_register_owner()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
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

CREATE OR REPLACE FUNCTION public.incubator_sessions_lock_owner()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  if new.owner_user_id is distinct from old.owner_user_id then
    raise exception 'owner_user_id cannot be changed';
  end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION public.shared_accept_invitation(p_membership_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION public.shared_invite_monitor(p_session_id bigint, p_email text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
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
$function$;

CREATE OR REPLACE FUNCTION public.shared_list_access(p_session_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION public.shared_list_notifications(p_limit integer DEFAULT 50)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION public.shared_mark_notification(p_notification_id uuid, p_state text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION public.shared_review_result(p_result_id uuid, p_approve boolean, p_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION public.shared_revoke_monitor(p_membership_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION public.shared_submit_result(p_session_id bigint, p_eggs_hatched integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
$function$;

-- ---------------------------------------------------------------------------
-- 4. Triggers
-- ---------------------------------------------------------------------------
drop trigger if exists incubation_memberships_enforce_limit_trg on public.incubation_memberships;
create trigger incubation_memberships_enforce_limit_trg
  before insert or update of status, session_id on public.incubation_memberships
  for each row execute function public.incubation_memberships_enforce_limit();

drop trigger if exists incubation_memberships_normalize_email_trg on public.incubation_memberships;
create trigger incubation_memberships_normalize_email_trg
  before insert or update of invitee_email on public.incubation_memberships
  for each row execute function public.incubation_memberships_normalize_email();

drop trigger if exists incubation_results_apply_approval_trg on public.incubation_results;
create trigger incubation_results_apply_approval_trg
  after insert or update of status on public.incubation_results
  for each row execute function public.incubation_results_apply_approval();

drop trigger if exists incubation_sessions_assign_owner_trg on public.incubator_sessions;
create trigger incubation_sessions_assign_owner_trg
  before insert on public.incubator_sessions
  for each row execute function public.incubation_sessions_assign_owner();

drop trigger if exists incubation_sessions_register_owner_trg on public.incubator_sessions;
create trigger incubation_sessions_register_owner_trg
  after insert on public.incubator_sessions
  for each row execute function public.incubation_sessions_register_owner();

drop trigger if exists incubator_sessions_lock_owner_trg on public.incubator_sessions;
create trigger incubator_sessions_lock_owner_trg
  before update on public.incubator_sessions
  for each row execute function public.incubator_sessions_lock_owner();

-- ---------------------------------------------------------------------------
-- 5. Row level security
-- ---------------------------------------------------------------------------
alter table public.incubation_ownership enable row level security;
alter table public.incubation_memberships enable row level security;
alter table public.incubation_results enable row level security;
alter table public.incubation_notifications enable row level security;
alter table public.incubation_access_audit enable row level security;
alter table public.incubator_sessions enable row level security;

-- ---------------------------------------------------------------------------
-- 6. Policies
-- ---------------------------------------------------------------------------
drop policy if exists "Anyone can insert sessions" on public.incubator_sessions;
drop policy if exists "Anyone can read sessions" on public.incubator_sessions;
drop policy if exists "Anyone can update sessions" on public.incubator_sessions;
drop policy if exists "Allow all for authenticated users" on public.incubator_sessions;

drop policy if exists "incubator_sessions_insert" on public.incubator_sessions;
create policy "incubator_sessions_insert"
  on public.incubator_sessions
  for insert
  to authenticated
  with check (owner_user_id = auth.uid());

drop policy if exists "incubator_sessions_select" on public.incubator_sessions;
create policy "incubator_sessions_select"
  on public.incubator_sessions
  for select
  to authenticated
  using (owner_user_id = auth.uid() or public.incubation_can_read(id));

drop policy if exists "incubator_sessions_update_owner" on public.incubator_sessions;
create policy "incubator_sessions_update_owner"
  on public.incubator_sessions
  for update
  to authenticated
  using (public.incubation_is_owner(id))
  with check (public.incubation_is_owner(id));

drop policy if exists "incubator_sessions_delete_owner" on public.incubator_sessions;
create policy "incubator_sessions_delete_owner"
  on public.incubator_sessions
  for delete
  to authenticated
  using (public.incubation_is_owner(id));

drop policy if exists "incubation_ownership_select_owner" on public.incubation_ownership;
create policy "incubation_ownership_select_owner"
  on public.incubation_ownership
  for select
  to authenticated
  using (owner_user_id = auth.uid());

drop policy if exists "incubation_memberships_select_owner_or_member" on public.incubation_memberships;
create policy "incubation_memberships_select_owner_or_member"
  on public.incubation_memberships
  for select
  to authenticated
  using (
    public.incubation_is_owner(session_id)
    or user_id = auth.uid()
    or invitee_email = public.incubation_current_verified_email()
  );

drop policy if exists "incubation_results_select_owner_or_monitor" on public.incubation_results;
create policy "incubation_results_select_owner_or_monitor"
  on public.incubation_results
  for select
  to authenticated
  using (public.incubation_can_read(session_id));

drop policy if exists "incubation_notifications_select_recipient" on public.incubation_notifications;
create policy "incubation_notifications_select_recipient"
  on public.incubation_notifications
  for select
  to authenticated
  using (recipient_user_id = auth.uid());

drop policy if exists "incubation_access_audit_select_owner" on public.incubation_access_audit;
create policy "incubation_access_audit_select_owner"
  on public.incubation_access_audit
  for select
  to authenticated
  using (public.incubation_is_owner(session_id));

-- ---------------------------------------------------------------------------
-- 7. Grants (captured pre-hardening; later migrations tighten these)
-- ---------------------------------------------------------------------------
-- Supabase default privileges grant ALL on new public tables to anon and
-- authenticated. Remove those defaults before applying the captured grants.
revoke all on public.incubation_ownership,
              public.incubation_memberships,
              public.incubation_results,
              public.incubation_notifications,
              public.incubation_access_audit
  from anon, authenticated;

grant select on public.incubation_ownership to authenticated;
grant select, insert, update, delete on public.incubation_memberships to authenticated;
grant select, insert on public.incubation_results to authenticated;
grant select on public.incubation_notifications to authenticated;
grant select on public.incubation_access_audit to authenticated;

grant all on public.incubation_ownership to service_role;
grant all on public.incubation_memberships to service_role;
grant all on public.incubation_results to service_role;
grant all on public.incubation_notifications to service_role;
grant all on public.incubation_access_audit to service_role;
grant usage, select on sequence public.incubation_access_audit_id_seq to service_role;

-- Function execute privileges, matching the captured ACLs.
revoke all on function public.incubation_can_read(bigint) from public, anon, authenticated;
revoke all on function public.incubation_current_verified_email() from public, anon, authenticated;
revoke all on function public.incubation_emit_notification(uuid, bigint, text, jsonb, text) from public, anon, authenticated;
revoke all on function public.incubation_is_active_monitor(bigint) from public, anon, authenticated;
revoke all on function public.incubation_is_owner(bigint) from public, anon, authenticated;
revoke all on function public.incubation_membership_summary(public.incubation_memberships) from public, anon, authenticated;
revoke all on function public.incubation_memberships_enforce_limit() from public, anon, authenticated;
revoke all on function public.incubation_memberships_normalize_email() from public, anon, authenticated;
revoke all on function public.incubation_results_apply_approval() from public, anon, authenticated;
revoke all on function public.incubation_session_is_claimed(bigint) from public, anon, authenticated;
revoke all on function public.incubation_sessions_assign_owner() from public, anon, authenticated;
revoke all on function public.incubation_sessions_register_owner() from public, anon, authenticated;
revoke all on function public.incubation_write_audit(bigint, text, uuid, jsonb) from public, anon, authenticated;
revoke all on function public.incubator_sessions_lock_owner() from public, anon, authenticated;
revoke all on function public.shared_accept_invitation(uuid) from public, anon, authenticated;
revoke all on function public.shared_invite_monitor(bigint, text) from public, anon, authenticated;
revoke all on function public.shared_list_access(bigint) from public, anon, authenticated;
revoke all on function public.shared_list_notifications(integer) from public, anon, authenticated;
revoke all on function public.shared_mark_notification(uuid, text) from public, anon, authenticated;
revoke all on function public.shared_review_result(uuid, boolean, text) from public, anon, authenticated;
revoke all on function public.shared_revoke_monitor(uuid) from public, anon, authenticated;
revoke all on function public.shared_submit_result(bigint, integer) from public, anon, authenticated;

grant execute on function public.incubation_can_read(bigint) to authenticated, service_role;
grant execute on function public.incubation_current_verified_email() to authenticated, service_role;
grant execute on function public.incubation_is_active_monitor(bigint) to authenticated, service_role;
grant execute on function public.incubation_is_owner(bigint) to authenticated, service_role;
grant execute on function public.incubation_session_is_claimed(bigint) to authenticated, service_role;
grant execute on function public.shared_accept_invitation(uuid) to authenticated, service_role;
grant execute on function public.shared_invite_monitor(bigint, text) to authenticated, service_role;
grant execute on function public.shared_list_access(bigint) to authenticated, service_role;
grant execute on function public.shared_list_notifications(integer) to authenticated, service_role;
grant execute on function public.shared_mark_notification(uuid, text) to authenticated, service_role;
grant execute on function public.shared_review_result(uuid, boolean, text) to authenticated, service_role;
grant execute on function public.shared_revoke_monitor(uuid) to authenticated, service_role;
grant execute on function public.shared_submit_result(bigint, integer) to authenticated, service_role;

grant execute on function public.incubation_emit_notification(uuid, bigint, text, jsonb, text) to service_role;
grant execute on function public.incubation_membership_summary(public.incubation_memberships) to service_role;
grant execute on function public.incubation_memberships_enforce_limit() to service_role;
grant execute on function public.incubation_memberships_normalize_email() to service_role;
grant execute on function public.incubation_results_apply_approval() to service_role;
grant execute on function public.incubation_sessions_assign_owner() to service_role;
grant execute on function public.incubation_sessions_register_owner() to service_role;
grant execute on function public.incubation_write_audit(bigint, text, uuid, jsonb) to service_role;
grant execute on function public.incubator_sessions_lock_owner() to service_role;