-- LOCAL REVIEW ONLY / NOT DEPLOYABLE. Apply after containment.sql.
-- Approved 2026-12-02: unexpired pending + active reserve five slots;
-- settings belong to an established batch, not a global physical-unit row.
-- No backfill, batch creation, owner assignment, source ingestion or commands.
begin;
do $$
begin
    if current_setting('smarthatch.disposable_local_review', true) is distinct from 'yes' then
        raise exception 'disposable_local_review_required';
    end if;
    if exists (select 1 from public.incubation_results where status='approved'
               group by session_id having count(*)>1)
       or exists (
           select 1 from public.incubation_results r
           join public.incubator_sessions s on s.id=r.session_id
           where s.egg_quantity <= 0 or r.eggs_hatched > s.egg_quantity
       )
       or exists (
           select 1 from public.incubation_memberships
           where status='active' or (status='pending' and expires_at>now())
           group by session_id having count(*)>5
       ) then
        raise exception 'existing_shared_data_requires_review';
    end if;
end;
$$;

-- New tables avoid inventing links for preserved legacy global records.
create table public.incubation_batch_settings (
    session_id bigint primary key references public.incubator_sessions(id) on delete restrict,
    target_temperature numeric not null,
    target_humidity numeric not null,
    incubation_days integer not null check (incubation_days > 0),
    updated_by uuid not null references auth.users(id),
    updated_at timestamptz not null default now()
);
create table public.incubation_batch_readings (
    id uuid primary key default gen_random_uuid(),
    session_id bigint not null references public.incubator_sessions(id) on delete restrict,
    current_temperature numeric,
    current_humidity numeric,
    acquired_at timestamptz,
    received_at timestamptz not null default now(),
    source_evidence jsonb not null
);
create index incubation_batch_readings_session_idx
on public.incubation_batch_readings(session_id, received_at desc);

alter table public.incubation_batch_settings enable row level security;
alter table public.incubation_batch_readings enable row level security;
revoke all on table public.incubation_batch_settings, public.incubation_batch_readings
from public, anon, authenticated;
grant select on table public.incubation_batch_settings, public.incubation_batch_readings
to authenticated;
create policy batch_settings_read on public.incubation_batch_settings
for select to authenticated using (public.incubation_can_read(session_id));
create policy batch_readings_read on public.incubation_batch_readings
for select to authenticated using (public.incubation_can_read(session_id));
-- No ingestion function or write grant. Even verified owners cannot supply
-- trusted telemetry through a direct INSERT or a new RPC.

-- Reference presets retain their existing read-only visibility; broad legacy
-- TRUNCATE/sequence privileges must not allow clients to destroy the catalog.
revoke all on table public.incubator_presets from public, anon, authenticated;
grant select on table public.incubator_presets to anon, authenticated;

create or replace function public.incubation_require_verified_uid()
returns uuid language plpgsql stable security definer
set search_path = pg_catalog, pg_temp
as $$
begin
    if not public.incubation_is_verified_user() then
        raise exception 'verification_required';
    end if;
    return auth.uid();
end;
$$;

-- Ownership transfer is out of scope. Freeze both attribution and authority;
-- future legacy assignment needs its own reviewed, attributable admin process.
create or replace function public.incubation_prevent_owner_change()
returns trigger language plpgsql
set search_path = pg_catalog, pg_temp
as $$
begin
    if new.owner_user_id is distinct from old.owner_user_id then
        raise exception 'ownership_immutable';
    end if;
    return new;
end;
$$;
create trigger incubation_session_owner_immutable
before update of owner_user_id on public.incubator_sessions
for each row execute function public.incubation_prevent_owner_change();
create trigger incubation_authority_owner_immutable
before update of owner_user_id on public.incubation_ownership
for each row execute function public.incubation_prevent_owner_change();

create or replace function public.incubation_sessions_assign_owner()
returns trigger language plpgsql security definer
set search_path = pg_catalog, pg_temp
as $$
declare v_uid uuid;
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
$$;

-- Cap lock also protects writes by privileged callers; existing expired pending
-- rows do not reserve slots even before the next lazy-expiry sweep.
create or replace function public.incubation_memberships_enforce_limit()
returns trigger language plpgsql security definer
set search_path = pg_catalog, pg_temp
as $$
declare v_count integer;
begin
    if not (new.status = 'active' or
            (new.status = 'pending' and new.expires_at > now())) then
        return new;
    end if;
    perform 1 from public.incubator_sessions where id = new.session_id for update;
    perform 1 from public.incubation_ownership where session_id = new.session_id for update;
    if not found then raise exception 'unclaimed_session'; end if;
    select count(*) into v_count from public.incubation_memberships m
    where m.session_id = new.session_id and m.id <> new.id
      and (m.status = 'active' or (m.status = 'pending' and m.expires_at > now()));
    if v_count >= 5 then raise exception 'monitor_limit_reached'; end if;
    return new;
end;
$$;
drop trigger incubation_memberships_enforce_limit_trg on public.incubation_memberships;
create trigger incubation_memberships_enforce_limit_trg
before insert or update of status, session_id, expires_at
on public.incubation_memberships for each row
execute function public.incubation_memberships_enforce_limit();

-- Internal sweep: only invoked after verified owner authorization/session lock.
-- Not a scheduler or broadly executable cross-session maintenance RPC.
create or replace function public.incubation_expire_pending(p_session_id bigint)
returns void language plpgsql security definer
set search_path = pg_catalog, pg_temp
as $$
declare m record; v_owner uuid;
begin
    perform public.incubation_require_verified_uid();
    if not public.incubation_is_owner(p_session_id) then raise exception 'not_authorized'; end if;
    select owner_user_id into v_owner from public.incubation_ownership where session_id=p_session_id;
    for m in
        update public.incubation_memberships set status='expired'
        where session_id=p_session_id and status='pending' and expires_at <= now()
        returning id, user_id
    loop
        perform public.incubation_write_audit(p_session_id,'invitation_expired',m.user_id,
            jsonb_build_object('membership_id',m.id));
        perform public.incubation_emit_notification(v_owner,p_session_id,'invitation_expired',
            jsonb_build_object('membership_id',m.id),'expired:' || m.id::text);
    end loop;
end;
$$;

create or replace function public.shared_save_batch_settings(
    p_session_id bigint, p_temperature numeric, p_humidity numeric, p_days integer
)
returns jsonb language plpgsql security definer
set search_path = pg_catalog, pg_temp
as $$
declare v_uid uuid := public.incubation_require_verified_uid();
        v_settings public.incubation_batch_settings%rowtype;
begin
    if not public.incubation_is_owner(p_session_id) then raise exception 'not_authorized'; end if;
    perform 1 from public.incubator_sessions where id=p_session_id for update;
    if not public.incubation_is_owner(p_session_id) then raise exception 'not_authorized'; end if;
    -- No operating/safety thresholds or approved species profiles are invented.
    if p_temperature is null or p_humidity is null or p_days is null or p_days <= 0
       or p_temperature::text in ('NaN','Infinity','-Infinity')
       or p_humidity::text in ('NaN','Infinity','-Infinity') then
        raise exception 'invalid_settings';
    end if;
    if not exists (select 1 from public.incubator_sessions where id=p_session_id and status='Active') then
        raise exception 'invalid_state';
    end if;
    insert into public.incubation_batch_settings
        (session_id,target_temperature,target_humidity,incubation_days,updated_by)
    values (p_session_id,p_temperature,p_humidity,p_days,v_uid)
    on conflict (session_id) do update set target_temperature=excluded.target_temperature,
        target_humidity=excluded.target_humidity,incubation_days=excluded.incubation_days,
        updated_by=excluded.updated_by,updated_at=now()
    returning * into v_settings;
    perform public.incubation_write_audit(p_session_id,'batch_settings_saved',v_uid,
        to_jsonb(v_settings));
    return to_jsonb(v_settings);
end;
$$;

create or replace function public.shared_invite_monitor(p_session_id bigint, p_email text)
returns jsonb language plpgsql security definer
set search_path = pg_catalog, pg_temp
as $$
declare v_uid uuid := public.incubation_require_verified_uid();
        v_email text := lower(btrim(coalesce(p_email,'')));
        m public.incubation_memberships%rowtype;
begin
    if not public.incubation_is_owner(p_session_id) then raise exception 'not_authorized'; end if;
    perform 1 from public.incubator_sessions where id=p_session_id for update;
    if not public.incubation_is_owner(p_session_id) then raise exception 'not_authorized'; end if;
    if v_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' then raise exception 'invalid_email'; end if;
    if v_email = public.incubation_current_verified_email() then raise exception 'invalid_email'; end if;
    perform public.incubation_expire_pending(p_session_id);
    select * into m from public.incubation_memberships
    where session_id=p_session_id and invitee_email=v_email and status in ('pending','active');
    if found then
        return jsonb_build_object('status',m.status,'deduplicated',true,
            'membership',public.incubation_membership_summary(m));
    end if;
    -- Do not pre-link/expose account existence; verified acceptance links user_id.
    insert into public.incubation_memberships(session_id,invitee_email,invited_by)
    values (p_session_id,v_email,v_uid) returning * into m;
    perform public.incubation_write_audit(p_session_id,'invite',null,
        jsonb_build_object('membership_id',m.id,'invitee_email',v_email));
    -- Inbox discovery via verified email; outbound delivery remains unimplemented.
    return jsonb_build_object('status',m.status,'membership',public.incubation_membership_summary(m));
end;
$$;

create or replace function public.shared_accept_invitation(p_membership_id uuid)
returns jsonb language plpgsql security definer
set search_path = pg_catalog, pg_temp
as $$
declare v_uid uuid := public.incubation_require_verified_uid();
        v_session bigint; v_owner uuid; m public.incubation_memberships%rowtype;
begin
    select session_id into v_session from public.incubation_memberships
    where id=p_membership_id and invitee_email=public.incubation_current_verified_email()
      and (user_id is null or user_id=v_uid);
    if not found then raise exception 'not_authorized'; end if;
    perform 1 from public.incubator_sessions where id=v_session for update;
    select * into m from public.incubation_memberships where id=p_membership_id for update;
    if m.invitee_email is distinct from public.incubation_current_verified_email()
       or (m.user_id is not null and m.user_id <> v_uid) then raise exception 'not_authorized'; end if;
    if m.status='active' and m.user_id=v_uid then
        return jsonb_build_object('status','active','membership',public.incubation_membership_summary(m));
    end if;
    if m.status='expired' or (m.status='pending' and m.expires_at <= now()) then
        raise exception 'invitation_expired';
    end if;
    if m.status <> 'pending' then raise exception 'invalid_state'; end if;
    update public.incubation_memberships set status='active',user_id=v_uid,accepted_at=now()
    where id=m.id returning * into m;
    perform public.incubation_write_audit(v_session,'accept',v_uid,jsonb_build_object('membership_id',m.id));
    select owner_user_id into v_owner from public.incubation_ownership where session_id=v_session;
    perform public.incubation_emit_notification(v_owner,v_session,'invitation_accepted',
        jsonb_build_object('membership_id',m.id),'accepted:' || m.id::text);
    return jsonb_build_object('status','active','membership',public.incubation_membership_summary(m));
end;
$$;

create or replace function public.shared_revoke_monitor(p_membership_id uuid)
returns jsonb language plpgsql security definer
set search_path = pg_catalog, pg_temp
as $$
declare v_uid uuid := public.incubation_require_verified_uid();
        v_session bigint; m public.incubation_memberships%rowtype;
begin
    select session_id into v_session from public.incubation_memberships where id=p_membership_id;
    if not public.incubation_is_owner(v_session) then raise exception 'not_authorized'; end if;
    perform 1 from public.incubator_sessions where id=v_session for update;
    if not public.incubation_is_owner(v_session) then raise exception 'not_authorized'; end if;
    select * into m from public.incubation_memberships where id=p_membership_id for update;
    if m.status='revoked' then
        return jsonb_build_object('status','already_revoked','membership',public.incubation_membership_summary(m));
    end if;
    if m.status not in ('pending','active') then raise exception 'invalid_state'; end if;
    update public.incubation_memberships set status='revoked',revoked_by=v_uid,revoked_at=now()
    where id=m.id returning * into m;
    perform public.incubation_write_audit(v_session,'revoke',m.user_id,jsonb_build_object('membership_id',m.id));
    perform public.incubation_emit_notification(m.user_id,v_session,'access_revoked',
        jsonb_build_object('membership_id',m.id),'revoked:' || m.id::text);
    return jsonb_build_object('status','revoked','membership',public.incubation_membership_summary(m));
end;
$$;

-- Every result mutation takes the session lock. Client tables remain read-only.
-- Initial results are immutable after owner approval; correction API not enabled.
create or replace function public.incubation_results_validate_count()
returns trigger language plpgsql security definer
set search_path = pg_catalog, pg_temp
as $$
declare v_quantity integer; v_status text;
begin
    if tg_op='UPDATE' then
        if new.session_id is distinct from old.session_id
           or new.submitted_by is distinct from old.submitted_by
           or new.submitted_at is distinct from old.submitted_at
           or new.eggs_hatched is distinct from old.eggs_hatched
           or new.id is distinct from old.id
           or old.status <> 'pending_owner_confirmation'
           or new.status not in ('approved','returned') then
            raise exception 'result_immutable';
        end if;
    end if;
    select egg_quantity,status into v_quantity,v_status
    from public.incubator_sessions where id=new.session_id for update;
    if v_quantity is null or v_quantity <= 0
       or new.eggs_hatched is null or new.eggs_hatched < 0
       or new.eggs_hatched > v_quantity then raise exception 'invalid_quantity'; end if;
    if v_status is distinct from 'Active' then raise exception 'invalid_state'; end if;
    if exists (select 1 from public.incubation_results
               where session_id=new.session_id and status='approved' and id<>new.id) then
        raise exception 'result_already_final';
    end if;
    return new;
end;
$$;
create trigger incubation_results_validate_count_trg before insert or update
on public.incubation_results for each row execute function public.incubation_results_validate_count();

create or replace function public.incubation_results_apply_approval()
returns trigger language plpgsql security definer
set search_path = pg_catalog, pg_temp
as $$
begin
    if new.status <> 'approved' then return new; end if;
    perform public.incubation_require_verified_uid();
    if not public.incubation_is_owner(new.session_id) then raise exception 'not_authorized'; end if;
    -- Cloud lifecycle only. No physical command, source-evidence release, or
    -- DB02-MANUAL-RESULT-0.2 receipt is produced by this SHARE-01 transition.
    update public.incubator_sessions set status='Completed',end_date=coalesce(end_date,now()),eggs_hatched=new.eggs_hatched
    where id=new.session_id and status='Active';
    if not found then raise exception 'invalid_state'; end if;
    return new;
end;
$$;

create or replace function public.shared_submit_result(p_session_id bigint, p_eggs_hatched integer)
returns jsonb language plpgsql security definer
set search_path = pg_catalog, pg_temp
as $$
declare v_uid uuid := public.incubation_require_verified_uid();
        v_owner uuid; v_is_owner boolean; r public.incubation_results%rowtype;
begin
    if not public.incubation_can_read(p_session_id) then raise exception 'not_authorized'; end if;
    perform 1 from public.incubator_sessions where id=p_session_id for update;
    if not public.incubation_can_read(p_session_id) then raise exception 'not_authorized'; end if;
    if exists (select 1 from public.incubation_results where session_id=p_session_id
               and status='pending_owner_confirmation') then raise exception 'open_result_exists'; end if;
    v_is_owner := public.incubation_is_owner(p_session_id);
    select owner_user_id into v_owner from public.incubation_ownership where session_id=p_session_id;
    insert into public.incubation_results(session_id,submitted_by,eggs_hatched,status,reviewed_by,reviewed_at)
    values (p_session_id,v_uid,p_eggs_hatched,
            case when v_is_owner then 'approved' else 'pending_owner_confirmation' end,
            case when v_is_owner then v_uid end,case when v_is_owner then now() end)
    returning * into r;
    perform public.incubation_write_audit(p_session_id,'submit',v_uid,
        jsonb_build_object('result_id',r.id,'eggs_hatched',r.eggs_hatched,'final',v_is_owner));
    if v_is_owner then
        perform public.incubation_write_audit(p_session_id,'approve',v_uid,
            jsonb_build_object('result_id',r.id,'self_approved',true));
    else
        perform public.incubation_emit_notification(v_owner,p_session_id,'result_pending',
            jsonb_build_object('result_id',r.id),'result_pending:' || r.id::text);
    end if;
    return jsonb_build_object('status',r.status,'result',to_jsonb(r));
end;
$$;

create or replace function public.shared_review_result(p_result_id uuid,p_approve boolean,p_note text default null)
returns jsonb language plpgsql security definer
set search_path = pg_catalog, pg_temp
as $$
declare v_uid uuid := public.incubation_require_verified_uid();
        v_session bigint; r public.incubation_results%rowtype;
begin
    select session_id into v_session from public.incubation_results where id=p_result_id;
    if not public.incubation_is_owner(v_session) then raise exception 'not_authorized'; end if;
    perform 1 from public.incubator_sessions where id=v_session for update;
    if not public.incubation_is_owner(v_session) then raise exception 'not_authorized'; end if;
    select * into r from public.incubation_results where id=p_result_id for update;
    if p_approve is null or r.status <> 'pending_owner_confirmation' then raise exception 'invalid_state'; end if;
    update public.incubation_results set status=case when p_approve then 'approved' else 'returned' end,
        reviewed_by=v_uid,reviewed_at=now(),review_note=p_note
    where id=r.id returning * into r;
    perform public.incubation_write_audit(v_session,case when p_approve then 'approve' else 'return' end,
        r.submitted_by,jsonb_build_object('result_id',r.id,'review_note',p_note));
    update public.incubation_notifications set action_state='actioned'
    where recipient_user_id=v_uid and dedupe_key='result_pending:' || r.id::text;
    perform public.incubation_emit_notification(r.submitted_by,v_session,
        case when p_approve then 'result_approved' else 'result_returned' end,
        jsonb_build_object('result_id',r.id,'review_note',p_note),
        'reviewed:' || r.id::text);
    return jsonb_build_object('status',r.status,'result',to_jsonb(r));
end;
$$;

-- Match the existing Flutter envelopes without enabling legacy write paths.
-- SHARE-01: monitors may see who else has access, read-only. Other accepted
-- monitors expose only minimal membership data and a fixed masked email.
-- Private pending invitation emails remain owner-only.
create or replace function public.shared_list_access(p_session_id bigint)
returns jsonb language plpgsql security definer
set search_path = pg_catalog, pg_temp
as $$
declare v_uid uuid := public.incubation_require_verified_uid();
        v_owner boolean; v_owner_id uuid; v_count integer; v_members jsonb;
begin
    if not public.incubation_can_read(p_session_id) then raise exception 'not_authorized'; end if;
    perform 1 from public.incubator_sessions where id=p_session_id for update;
    if not public.incubation_can_read(p_session_id) then raise exception 'not_authorized'; end if;
    v_owner := public.incubation_is_owner(p_session_id);
    if v_owner then perform public.incubation_expire_pending(p_session_id); end if;
    select owner_user_id into v_owner_id from public.incubation_ownership where session_id=p_session_id;
    select count(*) into v_count from public.incubation_memberships m
    where m.session_id=p_session_id
      and (m.status='active' or (m.status='pending' and m.expires_at>now()));
    select coalesce(jsonb_agg(
        case when v_owner or m.user_id=v_uid then
            public.incubation_membership_summary(m) || jsonb_build_object('session_id',m.session_id::text)
        else jsonb_build_object('id',m.id,'session_id',m.session_id::text,
            'invitee_email','***@***','role',m.role,'status',m.status,'accepted_at',m.accepted_at)
        end order by m.invited_at,m.id),'[]'::jsonb)
    into v_members from public.incubation_memberships m
    where m.session_id=p_session_id and (v_owner or m.user_id=v_uid or (
        m.status='active' and m.accepted_at is not null and m.role='monitor'
        and exists (select 1 from auth.users u where u.id=m.user_id
            and u.email_confirmed_at is not null and u.is_anonymous is false
            and lower(btrim(u.email))=m.invitee_email)));
    return jsonb_build_object('session_id',p_session_id::text,'is_owner',v_owner,
        'monitor_limit',5,'monitor_count',v_count,'owner_user_id',v_owner_id,'members',v_members);
end;
$$;

create or replace function public.shared_list_notifications(p_limit integer default 50)
returns jsonb language plpgsql security definer
set search_path = pg_catalog, pg_temp
as $$
declare v_uid uuid := public.incubation_require_verified_uid();
        v_items jsonb; v_unread integer;
begin
    select coalesce(jsonb_agg(jsonb_build_object(
        'id',n.id,'session_id',n.session_id::text,'type',n.type,'payload',n.payload,
        'action_state',n.action_state,'created_at',n.created_at)
        order by n.created_at desc,n.id),'[]'::jsonb)
    into v_items from (
        select * from public.incubation_notifications where recipient_user_id=v_uid
        order by created_at desc,id limit least(greatest(coalesce(p_limit,50),1),200)
    ) n;
    select count(*) into v_unread from public.incubation_notifications
    where recipient_user_id=v_uid and action_state='unread';
    return jsonb_build_object('notifications',v_items,'unread_count',v_unread);
end;
$$;

create or replace function public.shared_mark_notification(p_notification_id uuid,p_state text)
returns jsonb language plpgsql security definer
set search_path = pg_catalog, pg_temp
as $$
declare v_uid uuid := public.incubation_require_verified_uid();
        n public.incubation_notifications%rowtype;
begin
    if p_state is null or p_state not in ('unread','read','actioned','dismissed') then
        raise exception 'invalid_state';
    end if;
    update public.incubation_notifications set action_state=p_state
    where id=p_notification_id and recipient_user_id=v_uid returning * into n;
    if not found then raise exception 'not_found'; end if;
    -- Notification state never approves a result or changes membership/session.
    return jsonb_build_object('id',n.id,'session_id',n.session_id::text,'type',n.type,
        'payload',n.payload,'action_state',n.action_state,'created_at',n.created_at);
end;
$$;

-- Revoke default PUBLIC grants on NEW functions and legacy explicit grants.
-- Restore only the nine reviewed entrypoints; internal helpers stay private.
do $$
declare f record; t text; c record; sequence_name text;
begin
    for f in select oid::regprocedure signature from pg_proc
        where pronamespace='public'::regnamespace
        and (proname like 'shared\_%' escape '\' or proname like 'incubation\_%' escape '\')
    loop
        execute format('revoke all privileges on function %s from public, anon, authenticated',f.signature);
    end loop;
    foreach t in array array['incubation_batch_settings','incubation_batch_readings','incubator_presets'] loop
        for c in select attname from pg_attribute where attrelid=('public.' || t)::regclass
            and attnum>0 and not attisdropped
        loop
            execute format(
                'revoke select (%I), insert (%I), update (%I), references (%I) on table public.%I from public, anon, authenticated',
                c.attname,c.attname,c.attname,c.attname,t);
            sequence_name := pg_get_serial_sequence(format('public.%I',t),c.attname);
            if sequence_name is not null then
                execute format('revoke all privileges on sequence %s from public, anon, authenticated',sequence_name);
            end if;
        end loop;
    end loop;
end;
$$;
grant execute on function public.incubation_is_verified_user(),
    public.incubation_current_verified_email(),public.incubation_is_owner(bigint),
    public.incubation_is_active_monitor(bigint),public.incubation_can_read(bigint),
    public.shared_save_batch_settings(bigint,numeric,numeric,integer),
    public.shared_invite_monitor(bigint,text),public.shared_accept_invitation(uuid),
    public.shared_revoke_monitor(uuid),public.shared_submit_result(bigint,integer),
    public.shared_review_result(uuid,boolean,text),
    public.shared_list_access(bigint),public.shared_list_notifications(integer),
    public.shared_mark_notification(uuid,text) to authenticated;
commit;
