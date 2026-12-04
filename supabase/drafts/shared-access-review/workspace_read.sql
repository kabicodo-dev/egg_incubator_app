-- LOCAL REVIEW ONLY / NOT DEPLOYABLE. Apply after batch_access.sql.
-- Read projection only: no assignment, creation, source mapping or admin policy.
begin;
do $$
begin
    if current_setting('smarthatch.disposable_local_review',true) is distinct from 'yes' then
        raise exception 'disposable_local_review_required';
    end if;
    if not exists (select 1 from pg_attribute
        where attrelid='public.incubator_sessions'::regclass and attname='start_date'
        and atttypid='timestamp without time zone'::regtype and not attisdropped) then
        raise exception 'start_storage_requires_review';
    end if;
end;
$$;

-- Private projection, called only after the public entrypoints verify identity.
-- Still checks scope itself. Never expose a SECURITY DEFINER row serializer.
create or replace function public.incubation_workspace_session(p_session_id bigint)
returns jsonb language plpgsql stable security definer
set search_path = pg_catalog, pg_temp
as $$
declare v_session public.incubator_sessions%rowtype;
        v_owner boolean; v_settings jsonb; v_results jsonb;
begin
    if not public.incubation_can_read(p_session_id) then raise exception 'not_authorized'; end if;
    select * into v_session from public.incubator_sessions where id=p_session_id;
    if not found then raise exception 'not_authorized'; end if;
    v_owner := public.incubation_is_owner(p_session_id);
    select jsonb_build_object('session_id',b.session_id::text,
        'target_temperature',b.target_temperature,'target_humidity',b.target_humidity,
        'incubation_days',b.incubation_days,'updated_by',b.updated_by,'updated_at',b.updated_at)
    into v_settings from public.incubation_batch_settings b where session_id=p_session_id;
    select coalesce(jsonb_agg(jsonb_build_object(
        'id',r.id,'session_id',r.session_id::text,'submitted_by',r.submitted_by,
        'submitted_at',r.submitted_at,'eggs_hatched',r.eggs_hatched,'status',r.status,
        'reviewed_by',r.reviewed_by,'reviewed_at',r.reviewed_at,'review_note',r.review_note)
        order by r.submitted_at,r.id),'[]'::jsonb)
    into v_results from public.incubation_results r where session_id=p_session_id;
    return jsonb_build_object(
        'id',v_session.id::text,'egg_type',v_session.egg_type,
        'status',v_session.status,'egg_quantity',v_session.egg_quantity,
        'eggs_hatched',v_session.eggs_hatched,'end_date',v_session.end_date,
        'role',case when v_owner then 'owner' else 'monitor' end,
        'start',jsonb_build_object(
            'value',to_jsonb(v_session)->'start_date',
            'storage_type','timestamp_without_time_zone','timezone',null,
            'provenance','legacy_session_start_date','confirmed_instant',null),
        'capabilities',jsonb_build_object(
            'can_manage_access',v_owner,
            'can_edit_settings',v_owner and coalesce(v_session.status='Active',false),
            'can_submit_result',coalesce(v_session.status='Active',false) and not exists(
                select 1 from public.incubation_results r where r.session_id=p_session_id
                and r.status in ('pending_owner_confirmation','approved')),
            'can_review_result',v_owner and exists(
                select 1 from public.incubation_results r where r.session_id=p_session_id
                and r.status='pending_owner_confirmation')),
        'settings',v_settings,'results',v_results,
        'telemetry',jsonb_build_object('available',false,
            'reason','trusted_source_contract_unavailable',
            'temperature',null,'humidity',null,'acquired_at',null,'turning',null));
end;
$$;

create or replace function public.shared_get_session(p_session_id bigint)
returns jsonb language plpgsql stable security definer
set search_path = pg_catalog, pg_temp
as $$
declare v_uid uuid := public.incubation_require_verified_uid();
begin
    return jsonb_build_object('api_version',1,
        'session',public.incubation_workspace_session(p_session_id));
end;
$$;

create or replace function public.shared_get_workspace()
returns jsonb language plpgsql stable security definer
set search_path = pg_catalog, pg_temp
as $$
declare v_uid uuid := public.incubation_require_verified_uid();
        v_account jsonb; v_sessions jsonb; v_invitations jsonb; v_manage_owned boolean;
begin
    -- Metadata is presentation only. No metadata role/admin field is consulted.
    select jsonb_build_object('user_id',u.id,'email',u.email,'email_verified',true,
        'display_name',case when jsonb_typeof(to_jsonb(u)->'raw_user_meta_data'->'display_name')='string'
            then nullif(btrim(to_jsonb(u)->'raw_user_meta_data'->>'display_name'),'') end)
    into v_account from auth.users u where u.id=v_uid;
    select coalesce(jsonb_agg(public.incubation_workspace_session(s.id) order by s.id),'[]'::jsonb)
    into v_sessions from public.incubator_sessions s where public.incubation_can_read(s.id);
    -- D42: "Admin" is own-incubation owner management, not a global account role.
    -- Entry through a separate sign-in form cannot create an ownership binding.
    select exists(select 1 from public.incubator_sessions s
        where public.incubation_is_owner(s.id)) into v_manage_owned;
    -- Only the caller's invitations, never an owner's list of other emails.
    -- Effective expiry is projected without mutating stored status/audit.
    select coalesce(jsonb_agg(jsonb_build_object(
        'id',m.id,'session_id',m.session_id::text,'invitee_email',m.invitee_email,
        'status',case when m.status='pending' and m.expires_at<=now() then 'expired' else m.status end,
        'invited_at',m.invited_at,'expires_at',m.expires_at,'accepted_at',m.accepted_at,
        'can_accept',m.status='pending' and m.expires_at>now())
        order by m.invited_at,m.id),'[]'::jsonb)
    into v_invitations from public.incubation_memberships m
    where m.invitee_email=public.incubation_current_verified_email()
      and (m.user_id is null or m.user_id=v_uid);
    return jsonb_build_object('api_version',1,'account',v_account,
        'capabilities',jsonb_build_object(
            'application_admin',false,'can_manage_all_farmers',false,
            'can_manage_owned_incubations',v_manage_owned,
            'administration_available',v_manage_owned,
            'administration_unavailable_reason',
                case when v_manage_owned then null else 'owned_incubation_assignment_required' end,
            'can_create_session',false,'can_claim_legacy_records',false,
            'can_control_hardware',false),
        'sessions',v_sessions,'invitations',v_invitations);
end;
$$;

revoke all on function public.incubation_workspace_session(bigint),
    public.shared_get_session(bigint),public.shared_get_workspace()
from public, anon, authenticated;
grant execute on function public.shared_get_session(bigint),public.shared_get_workspace()
to authenticated;
commit;
