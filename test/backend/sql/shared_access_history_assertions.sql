-- Sequential synthetic SQL: grants/RLS/privacy/behavior, not concurrency proof.
begin;
create or replace function public.test_assert(ok boolean,label text)
returns void language plpgsql as $$
begin if ok is distinct from true then raise exception 'assertion_failed: %',label; end if; end;
$$;
create or replace function public.test_expect_error(statement text,expected text)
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
update public.incubation_memberships set status='active'
where id='10000000-0000-0000-0000-000000000001';
insert into public.incubator_sessions(id,egg_type,status,egg_quantity,owner_user_id) values
    (9007199254740993,'Chicken','Completed',12,'00000000-0000-0000-0000-000000000001'),
    (9007199254740994,'Chicken','Completed',12,'00000000-0000-0000-0000-000000000003');
-- Known stored times and deliberately reversed insertion/ID order.
insert into public.incubation_access_audit
    (id,session_id,actor_user_id,action,target_user_id,detail,created_at) values
    (9007199254740994,9007199254740993,'00000000-0000-0000-0000-000000000001',
     'invite',null,'{"invitee_email":"private@example.invalid","token":"DO_NOT_EXPOSE"}','2026-12-01T00:00:00Z'),
    (9007199254740993,9007199254740993,null,
     'private@example.invalid',null,'{"review_note":"DO_NOT_EXPOSE"}','2026-12-01T00:00:00Z'),
    (9007199254740995,9007199254740994,'00000000-0000-0000-0000-000000000003',
     'invite',null,'{}','2026-12-01T00:00:00Z'),
    (9007199254740996,2,null,'invite',null,'{}','2026-12-01T00:00:00Z');
insert into public.incubation_notifications
    (id,recipient_user_id,session_id,type,payload) values
    ('20000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001',
     9007199254740993,'result_pending',
     '{"result_id":"30000000-0000-0000-0000-000000000001"}'),
    ('20000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000001',
     null,'review_fixture','{}');
select public.test_assert(has_function_privilege('authenticated',
    'public.shared_list_access_history(bigint)','execute')
    and not has_function_privilege('anon','public.shared_list_access_history(bigint)','execute'),
    'history RPC authenticated only');
select public.test_assert(not has_table_privilege('authenticated','public.incubation_access_audit','select')
    and not has_any_column_privilege('authenticated','public.incubation_access_audit','select')
    and not has_table_privilege('anon','public.incubation_access_audit','select'),
    'raw audit including detail unavailable');
select public.test_assert(not has_sequence_privilege('authenticated','public.incubation_access_audit_id_seq','usage'),
    'audit sequence remains private');
set role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000001"}',false);
select public.test_assert(public.shared_list_access_history(1)=
    '{"api_version":1,"session_id":"1","events":[]}'::jsonb,'empty history never fabricated');
select public.test_assert(public.shared_list_access_history(9007199254740993)=jsonb_build_object(
    'api_version',1,'session_id','9007199254740993','events',jsonb_build_array(
        jsonb_build_object('id','9007199254740993','session_id','9007199254740993',
            'actor_user_id',null,'target_user_id',null,'action','other',
            'created_at','2026-12-01T00:00:00+00:00'),
        jsonb_build_object('id','9007199254740994','session_id','9007199254740993',
            'actor_user_id','00000000-0000-0000-0000-000000000001','target_user_id',null,
            'action','invite','created_at','2026-12-01T00:00:00+00:00'))),
    'exact sanitized closed shape, lossless IDs, stored attribution/time, deterministic tie order');
select public.test_expect_error('select detail from public.incubation_access_audit','permission denied');
select public.test_expect_error('select public.incubation_write_audit(1,''invite'',null,''{}'')','permission denied');
select public.test_expect_error('select public.shared_list_access_history(9007199254740994)','not_authorized');
select public.test_expect_error('select public.shared_list_access_history(2)','not_authorized');
select public.test_expect_error('select public.shared_list_access_history(999999)','not_authorized');
select public.test_expect_error('select public.shared_list_access_history(null)','not_authorized');
-- Real reviewed RPC writes persist independently of the history projection.
select public.shared_invite_monitor(9007199254740993,'stranger@example.invalid');
select public.test_assert(jsonb_array_length(public.shared_list_access_history(9007199254740993)->'events')=3
    and public.shared_list_access_history(9007199254740993)->'events'->2->>'action'='invite',
    'real invite audit appears with no raw email/detail');
select public.test_assert(not (public.shared_list_access_history(9007199254740993)::text like '%example.invalid%'),
    'sensitive details and unknown actions not disclosed');
do $$
declare n jsonb;
begin
    select i into n from jsonb_array_elements(public.shared_list_notifications()->'notifications') i
        where i->>'id'='20000000-0000-0000-0000-000000000001';
    perform public.test_assert(n->'session_id'='"9007199254740993"'::jsonb
        and n->>'type'='result_pending'
        and n->'payload'='{"result_id":"30000000-0000-0000-0000-000000000001"}'::jsonb,
        'notification large ID string; stable type/payload/result UUID');
    n := public.shared_mark_notification('20000000-0000-0000-0000-000000000001','read');
    perform public.test_assert(n->'session_id'='"9007199254740993"'::jsonb
        and n->'payload'='{"result_id":"30000000-0000-0000-0000-000000000001"}'::jsonb,
        'mark notification large ID string; payload untouched');
    perform public.test_assert(public.shared_mark_notification(
        '20000000-0000-0000-0000-000000000002','read')->'session_id'='null'::jsonb,
        'nullable notification scope remains null');
end;
$$;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000002"}',false);
select public.test_expect_error('select public.shared_list_access_history(1)','not_authorized');
select public.test_expect_error('select public.shared_mark_notification(''20000000-0000-0000-0000-000000000001'',''read'')','not_found');
select public.test_assert(not exists(select 1 from jsonb_array_elements(
    public.shared_list_notifications()->'notifications') i
    where i->>'id'='20000000-0000-0000-0000-000000000001'),'notification recipients isolated');
select public.shared_submit_result(1,6);
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000001"}',false);
select public.test_assert(exists(select 1 from jsonb_array_elements(
    public.shared_list_notifications()->'notifications') i
    where i->>'type'='result_pending' and i->'session_id'='"1"'::jsonb
    and exists(select 1 from public.incubation_results r where r.id::text=i->'payload'->>'result_id'
        and r.session_id=1 and r.status='pending_owner_confirmation')),
    'real result notification keeps durable result reference');
select public.test_assert(public.shared_list_access_history(1)->'events'->0->>'action'='submit'
    and public.shared_list_access_history(1)->'events'->0->>'actor_user_id'=
        '00000000-0000-0000-0000-000000000002','actual result submit actor preserved');
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000003","role":"admin"}',false);
select public.test_expect_error('select public.shared_list_access_history(1)','not_authorized');
select public.test_assert(jsonb_array_length(public.shared_list_access_history(9007199254740994)->'events')=1,
    'another owner sees only their own audit');
do $$
declare claims text;
begin
    foreach claims in array array['{}',
        '{"sub":"00000000-0000-0000-0000-000000000004"}',
        '{"sub":"00000000-0000-0000-0000-000000000005"}',
        '{"sub":"00000000-0000-0000-0000-000000000001","is_anonymous":true}']
    loop
        perform set_config('request.jwt.claims',claims,false);
        perform public.test_expect_error('select public.shared_list_access_history(1)','verification_required');
    end loop;
end;
$$;
reset role;
set role anon;
select public.test_expect_error('select public.shared_list_access_history(1)','permission denied');
reset role;
-- RLS independently contains a hypothetical future SELECT grant; do not retain it.
grant select on public.incubation_access_audit to authenticated;
set role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000001"}',false);
select public.test_assert(not exists(select 1 from public.incubation_access_audit
    where session_id in (2,9007199254740994)),'RLS owner cannot read foreign/unassigned audit');
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000002"}',false);
select public.test_assert((select count(*)=0 from public.incubation_access_audit),'RLS accepted monitor has no audit');
reset role;
update public.incubation_memberships set status='revoked'
where id='10000000-0000-0000-0000-000000000001';
set role authenticated;
select public.test_expect_error('select public.shared_list_access_history(1)','not_authorized');
reset role;
update public.incubation_memberships set status='pending',accepted_at=null
where id='10000000-0000-0000-0000-000000000001';
set role authenticated;
select public.test_expect_error('select public.shared_list_access_history(1)','not_authorized');
reset role;
rollback;
begin read only;
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000001"}',true);
select public.shared_list_access_history(1);
rollback;
select 'PASS: access-history and notification wire SQL assertions' as result;
