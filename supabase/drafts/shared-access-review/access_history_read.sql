-- LOCAL REVIEW ONLY / NOT DEPLOYABLE. Apply after workspace_read.sql.
-- D42 own-incubation history. Existing persisted audit rows only; no backfill.
begin;
do $$
declare c record;
begin
    if current_setting('smarthatch.disposable_local_review',true) is distinct from 'yes' then
        raise exception 'disposable_local_review_required';
    end if;
    -- Raw detail can contain emails/free-text notes. Only the closed RPC
    -- projection is public; table-level REVOKE alone misses column grants.
    revoke all on table public.incubation_access_audit from public, anon, authenticated;
    for c in select attname from pg_attribute
        where attrelid='public.incubation_access_audit'::regclass
        and attnum>0 and not attisdropped
    loop
        execute format(
            'revoke select (%I), insert (%I), update (%I), references (%I) on table public.incubation_access_audit from public, anon, authenticated',
            c.attname,c.attname,c.attname,c.attname);
    end loop;
end;
$$;

create or replace function public.shared_list_access_history(p_session_id bigint)
returns jsonb language plpgsql stable security definer
set search_path = pg_catalog, pg_temp
as $$
declare v_uid uuid := public.incubation_require_verified_uid();
        v_events jsonb;
begin
    if not public.incubation_is_owner(p_session_id) then raise exception 'not_authorized'; end if;
    select coalesce(jsonb_agg(jsonb_build_object(
        'id',a.id::text,'session_id',a.session_id::text,
        'actor_user_id',a.actor_user_id,'target_user_id',a.target_user_id,
        'action',case when a.action in (
            'invite','accept','revoke','submit','approve','return',
            'invitation_expired','batch_settings_saved') then a.action else 'other' end,
        'created_at',a.created_at) order by a.created_at,a.id),'[]'::jsonb)
    into v_events from public.incubation_access_audit a where a.session_id=p_session_id;
    return jsonb_build_object('api_version',1,'session_id',p_session_id::text,'events',v_events);
end;
$$;
revoke all on function public.shared_list_access_history(bigint) from public, anon, authenticated;
grant execute on function public.shared_list_access_history(bigint) to authenticated;
commit;
