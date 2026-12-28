-- BEHAVIORAL SQL TESTS; actual execution levels are recorded in the review.
-- Helpers live only in a disposable local test database; SECURITY INVOKER.
create function public.test_assert(ok boolean, label text)
returns void language plpgsql as $$
begin if ok is distinct from true then raise exception 'assertion_failed: %',label; end if; end;
$$;
create function public.test_expect_error(statement text, expected text)
returns void language plpgsql as $$
declare caught boolean := false;
begin
    begin execute statement;
    exception when others then
        caught := true;
        if position(expected in sqlerrm)=0 then
            raise exception 'wrong_error: wanted %, got %',expected,sqlerrm;
        end if;
    end;
    if not caught then raise exception 'expected_error_not_raised: %',expected; end if;
end;
$$;
select set_config('request.jwt.claims','{}',false);
-- Previous containment assertions revoked the synthetic monitor.
update public.incubation_memberships set status='active' where user_id='00000000-0000-0000-0000-000000000002';
select public.test_assert((select count(*) from public.incubation_batch_settings)=0,'no settings backfill');
select public.test_assert((select count(*) from public.incubation_batch_readings)=0,'no readings backfill');
select public.test_assert((select count(*) from public.active_settings)=1,'legacy settings preserved');
select public.test_assert((select count(*) from public.sensor_readings)=1,'legacy reading preserved');
do $$
declare t text; role_name text; c record; privilege text; f record;
begin
    foreach role_name in array array['anon','authenticated'] loop
        foreach t in array array['incubation_batch_settings','incubation_batch_readings','incubator_presets'] loop
            foreach privilege in array array['INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
                perform public.test_assert(not has_table_privilege(role_name,'public.' || t,privilege),'new table ACL');
            end loop;
            for c in select attname from pg_attribute
                where attrelid=('public.' || t)::regclass and attnum>0 and not attisdropped
            loop
                foreach privilege in array array['INSERT','UPDATE','REFERENCES'] loop
                    perform public.test_assert(not has_column_privilege(role_name,'public.' || t,c.attname,privilege),'new column ACL');
                end loop;
                if role_name='anon' and t<>'incubator_presets' then
                    perform public.test_assert(not has_column_privilege(role_name,'public.' || t,c.attname,'SELECT'),'anon new column read');
                end if;
            end loop;
        end loop;
        for f in select oid from pg_class where relnamespace='public'::regnamespace and relkind='S'
        loop
            perform public.test_assert(not has_sequence_privilege(role_name,f.oid,'USAGE,SELECT,UPDATE'),'no client sequence privileges');
        end loop;
        for f in select oid from pg_proc where pronamespace='public'::regnamespace
            and proname in ('shared_list_access','shared_list_notifications','shared_mark_notification')
        loop
            perform public.test_assert(
                has_function_privilege(role_name,f.oid,'EXECUTE') = (role_name='authenticated'),
                'reviewed RPC authenticated-only');
        end loop;
    end loop;
end;
$$;
select public.test_expect_error(
    $$insert into public.incubation_batch_settings values(999,37,55,21,'00000000-0000-0000-0000-000000000001',now())$$,
    'foreign key');
select public.test_expect_error(
    $$insert into public.incubation_batch_readings(session_id,source_evidence) values(999,'{"fixture":true}')$$,
    'foreign key');
select public.test_expect_error(
    $$update public.incubator_sessions set owner_user_id='00000000-0000-0000-0000-000000000003' where id=1$$,
    'ownership_immutable');
select public.test_expect_error(
    $$update public.incubation_ownership set owner_user_id='00000000-0000-0000-0000-000000000003' where session_id=1$$,
    'ownership_immutable');

-- Synthetic privileged insertion is TEST DATA, not an enabled ingestion path.
insert into public.incubation_batch_readings(session_id,current_temperature,source_evidence)
values (1,37,'{"fixture":true}'),(2,36,'{"fixture":true}');

set role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000001"}',false);
select public.shared_save_batch_settings(1,37.5,55,21);
select public.test_assert((select count(*) from public.incubation_batch_settings)=1,'owner saved scoped settings');
select public.test_assert((select count(*) from public.incubation_batch_readings)=1,'owner no unclaimed readings');
select public.test_expect_error('select public.shared_save_batch_settings(2,37,55,21)','not_authorized');
select public.test_expect_error('select public.shared_save_batch_settings(1,37,55,0)','invalid_settings');
select public.test_expect_error(
    $$insert into public.incubation_batch_readings(session_id,source_evidence) values(1,'{}')$$,'permission denied');
select public.test_expect_error(
    $$update public.incubation_batch_settings set target_temperature=99 where session_id=1$$,'permission denied');

-- One active monitor + four unexpired pending = five reserved slots.
select public.shared_invite_monitor(1,'stranger@example.invalid');
select public.shared_invite_monitor(1,'slot-a@example.invalid');
select public.shared_invite_monitor(1,'slot-b@example.invalid');
select public.shared_invite_monitor(1,'slot-c@example.invalid');
select public.test_assert(not exists(select 1 from public.incubation_memberships
    where expires_at-invited_at <> interval '7 days'),'seven-day invitation default');
select public.test_expect_error(
    $$select public.shared_invite_monitor(1,'sixth@example.invalid')$$,'monitor_limit_reached');
select public.test_assert((select count(*) from public.incubation_memberships where status in ('active','pending'))=5,'cap five');
-- Duplicate invitation is idempotent and does not consume a sixth slot.
select public.shared_invite_monitor(1,'SLOT-A@example.invalid');
reset role;
update public.incubation_memberships set expires_at=now()-interval '1 second'
where invitee_email='slot-a@example.invalid';
insert into auth.users values
('00000000-0000-0000-0000-000000000006','slot-a@example.invalid',now(),false);
set role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000006"}',false);
select public.test_expect_error(
    $$select public.shared_accept_invitation((select id from public.incubation_memberships where invitee_email='slot-a@example.invalid'))$$,
    'invitation_expired');
reset role;
set role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000001"}',false);
select public.shared_invite_monitor(1,'replacement@example.invalid');
select public.test_assert((select count(*) from public.incubation_memberships where status='expired')=1,'expiry persisted');
select public.test_assert((select count(*) from public.incubation_memberships
    where status='active' or (status='pending' and expires_at>now()))=5,'expiry frees slot');
select public.test_assert((select count(*) from public.incubation_access_audit where action='invitation_expired')=1,'expiry audited');
select public.test_assert((select count(*) from public.incubation_notifications where type='invitation_expired')=1,'expiry notification');

-- All enabled RPC entry points must reject an unverified or anonymous caller
-- BEFORE any resource lookup; no subjectless/malformed-JWT fallback to owner.
do $identity_checks$
declare claims text; statement text;
begin
    foreach claims in array array[
        '{}',
        '{"sub":"00000000-0000-0000-0000-000000000004"}',
        '{"sub":"00000000-0000-0000-0000-000000000005"}',
        '{"sub":"00000000-0000-0000-0000-000000000001","is_anonymous":true}'
    ] loop
        perform set_config('request.jwt.claims',claims,false);
        foreach statement in array array[
            'select public.shared_save_batch_settings(1,37,55,21)',
            $$select public.shared_invite_monitor(1,'no@example.invalid')$$,
            $$select public.shared_accept_invitation('10000000-0000-0000-0000-000000000001')$$,
            $$select public.shared_revoke_monitor('10000000-0000-0000-0000-000000000001')$$,
            'select public.shared_submit_result(1,5)',
            $$select public.shared_review_result('10000000-0000-0000-0000-000000000099',true,null)$$,
            'select public.shared_list_access(1)',
            'select public.shared_list_notifications(20)',
            $$select public.shared_mark_notification('10000000-0000-0000-0000-000000000099','read')$$
        ] loop
            perform public.test_expect_error(statement,'verification_required');
        end loop;
        perform public.test_assert((select count(*) from public.incubation_batch_settings)=0,'unverified no settings');
        perform public.test_assert((select count(*) from public.incubation_batch_readings)=0,'unverified no readings');
    end loop;
end;
$identity_checks$;

select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000003"}',false);
select public.test_assert((select count(*) from public.incubation_batch_readings)=0,'stranger no readings');
select public.shared_accept_invitation((select id from public.incubation_memberships where invitee_email='stranger@example.invalid'));
select public.test_assert((select count(*) from public.incubation_batch_settings)=1,'accepted monitor settings read');
select public.test_assert((select count(*) from public.incubation_batch_readings)=1,'accepted monitor scoped readings');
select public.test_assert(jsonb_array_length(public.shared_list_access(1)->'members')=2,
    'monitor sees own membership plus another accepted monitor');
select public.test_assert(exists (
    select 1 from jsonb_array_elements(public.shared_list_access(1)->'members') m
    where m->>'invitee_email'='***@***' and m->>'status'='active'
    and not (m ? 'invited_by') and not (m ? 'expires_at')),
    'other accepted member minimal and email masked');
select public.test_assert(not exists (
    select 1 from jsonb_array_elements(public.shared_list_access(1)->'members') m
    where m->>'invitee_email' in ('monitor@example.invalid','slot-b@example.invalid')
       or m->>'status'='pending'),
    'no other accepted email or private pending invitation exposed');
select public.test_assert(not has_table_privilege('authenticated',
    'public.incubation_memberships','INSERT,UPDATE,DELETE'),
    'read-only shared membership listing grants no mutations');
select public.test_assert((public.shared_list_access(1)->>'is_owner')::boolean is false,
    'monitor is not owner in access envelope');
reset role;
update auth.users set email='changed@example.invalid' where id='00000000-0000-0000-0000-000000000003';
set role authenticated;
select public.test_assert((select count(*) from public.incubation_batch_readings)=0,'email drift denies access');
select public.test_expect_error(
    $$select public.shared_accept_invitation((select id from public.incubation_memberships where user_id=auth.uid()))$$,
    'not_authorized');
reset role;
update auth.users set email='stranger@example.invalid' where id='00000000-0000-0000-0000-000000000003';
set role authenticated;
select public.test_expect_error('select public.shared_save_batch_settings(1,39,55,21)','not_authorized');
select public.test_expect_error(
    $$select public.shared_invite_monitor(1,'unauthorized@example.invalid')$$,'not_authorized');
select public.test_expect_error(
    $$select public.shared_revoke_monitor('10000000-0000-0000-0000-000000000001')$$,'not_authorized');
select public.test_expect_error(
    $$insert into public.incubation_batch_readings(session_id,source_evidence) values(1,'{}')$$,'permission denied');
select public.test_expect_error(
    $$update public.incubation_batch_settings set target_temperature=99$$,'permission denied');
select public.test_expect_error(
    $$update public.incubator_sessions set status='Completed' where id=1$$,'permission denied');
select public.test_expect_error('select public.shared_submit_result(1,13)','invalid_quantity');
select public.test_expect_error('select public.shared_submit_result(1,-1)','invalid_quantity');
select public.test_expect_error('select public.shared_submit_result(1,null)','invalid_quantity');
select public.shared_submit_result(1,5);
select public.test_assert((select status from public.incubator_sessions where id=1)='Active','provisional stays Active');
select public.test_assert((select end_date from public.incubator_sessions where id=1) is null,'provisional no end_date');
select public.test_expect_error('select public.shared_submit_result(1,6)','open_result_exists');
select public.test_expect_error(
    $$select public.shared_review_result((select id from public.incubation_results where status='pending_owner_confirmation'),true,null)$$,
    'not_authorized');
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000001"}',false);
select public.shared_review_result((select id from public.incubation_results where status='pending_owner_confirmation'),false,'review fixture');
select public.test_assert((select status from public.incubator_sessions where id=1)='Active','return stays Active');
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000003"}',false);
select public.shared_submit_result(1,6);
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000001"}',false);
select public.shared_review_result((select id from public.incubation_results where status='pending_owner_confirmation'),true,null);
select public.test_assert(jsonb_array_length(public.shared_list_notifications(20)->'notifications')>0,
    'owner inbox uses Flutter envelope');
select public.test_assert((public.shared_mark_notification(
    (select id from public.incubation_notifications where recipient_user_id=auth.uid() limit 1),'read')
    ->>'action_state')='read','recipient notification state change');
select public.test_expect_error(
    $$select public.shared_mark_notification(
        (select id from public.incubation_results where status='approved'),'read')$$,
    'not_found');
select public.test_assert((select status='Completed' and eggs_hatched=6 and end_date is not null
    from public.incubator_sessions where id=1),'owner approval completes CLOUD record');
select public.test_assert((select count(*) from public.incubation_results)=2,'returned trail retained');
select public.test_expect_error('select public.shared_submit_result(1,7)','invalid_state');
select public.shared_revoke_monitor((select id from public.incubation_memberships where invitee_email='stranger@example.invalid'));
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000003"}',false);
select public.test_assert((select count(*) from public.incubation_batch_settings)=0,'revoked settings read denied');
select public.test_assert((select count(*) from public.incubation_batch_readings)=0,'revoked readings denied');
reset role;
select public.test_expect_error(
    $$update public.incubation_results set eggs_hatched=7 where status='approved'$$,'result_immutable');
select public.test_assert((select count(*) from public.incubator_sessions)=2,'no duplicate batch created');
select public.test_assert((select owner_user_id is null and status='Completed' and eggs_hatched=5
    from public.incubator_sessions where id=2),'legacy history unassigned and unchanged');
select public.test_assert((select count(*) from public.active_settings)=1,'legacy settings still retained');
select public.test_assert((select count(*) from public.sensor_readings)=1,'legacy readings still retained');
select public.test_assert((select count(*) from public.incubator_presets)=3,'legacy presets retained');
select public.test_assert((select count(*) from pg_indexes where indexname='incubator_sessions_single_active')=1,'single-active index EXISTS');
-- New cloud Active is now admissible to the INDEX, not authorized to hardware.
begin;
select set_config('request.jwt.claims','{}',false);
insert into public.incubator_sessions(id,egg_type,status,egg_quantity) values(99,'Chicken','Active',12);
rollback;
select 'PASS: disposable batch access SQL assertions' as result;
