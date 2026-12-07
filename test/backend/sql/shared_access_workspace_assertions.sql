-- Synthetic read-contract checks after all previous nine-RPC assertions.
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
-- Real auth.users has this field; the minimal auth fixture intentionally did not.
alter table auth.users add column raw_user_meta_data jsonb default '{}';
update auth.users set raw_user_meta_data=
    '{"display_name":"  Farmer Name  ","role":"admin","application_admin":true}'
where id='00000000-0000-0000-0000-000000000001';
update auth.users set raw_user_meta_data=
    '{"role":"admin","can_manage_owned_incubations":true}'
where id='00000000-0000-0000-0000-000000000003';
update public.incubation_memberships set status='active'
where id='10000000-0000-0000-0000-000000000001';
insert into public.incubation_memberships
    (session_id,invitee_email,user_id,invited_by,status,accepted_at)
values (1,'stranger@example.invalid','00000000-0000-0000-0000-000000000003',
    '00000000-0000-0000-0000-000000000001','revoked',now());
-- Establish persisted settings/result independently: previous assertion files
-- deliberately roll back their synthetic mutations.
set role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000001"}',false);
select public.shared_save_batch_settings(1,37.5,55,21);
select public.shared_submit_result(1,6);
reset role;
select set_config('request.jwt.claims','{}',false);
insert into public.incubator_sessions
    (id,egg_type,status,egg_quantity,owner_user_id,start_date)
values (9007199254740993,'Chicken','Active',12,
    '00000000-0000-0000-0000-000000000001','2026-10-26 08:00:00');
-- No implicit mapping to the old global settings or old readings.
set role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000001","email":"forged@example.invalid"}',false);
select public.test_assert(
    public.shared_get_workspace()->'account'->>'email'='owner@example.invalid',
    'verified database identity overrides JWT email');
select public.test_assert(
    public.shared_get_workspace()->'account'->>'display_name'='Farmer Name',
    'metadata display only');
select public.test_assert(
    public.shared_get_workspace()->'capabilities'->>'application_admin'='false'
    and public.shared_get_workspace()->'capabilities'->>'can_manage_all_farmers'='false',
    'owner and forged metadata never grant application admin');
select public.test_assert(
    public.shared_get_workspace()->'capabilities'->>'can_manage_owned_incubations'='true'
    and public.shared_get_workspace()->'capabilities'->>'administration_available'='true'
    and public.shared_get_workspace()->'capabilities'->'administration_unavailable_reason'='null'::jsonb,
    'verified existing owner gets own-incubation admin alias only');
select public.test_assert(
    jsonb_array_length(public.shared_get_workspace()->'sessions')=2,
    'owner sees established owned sessions only');
select public.test_assert(
    public.shared_get_workspace()->'sessions'->1->'id'='"9007199254740993"'::jsonb,
    'large ID canonical string in workspace');
select public.test_assert(
    public.shared_get_session(9007199254740993)->'session'->'id'='"9007199254740993"'::jsonb,
    'large ID canonical string in detail');
select public.test_assert(
    public.shared_get_session(9007199254740993)->'session'->'settings'='null'::jsonb
    and public.shared_get_session(9007199254740993)->'session'->'results'='[]'::jsonb,
    'no guessed global settings or result');
select public.test_assert(
    public.shared_get_session(9007199254740993)->'session'->'start'=
    '{"value":"2026-10-26T08:00:00","storage_type":"timestamp_without_time_zone",
      "timezone":null,"provenance":"legacy_session_start_date","confirmed_instant":null}'::jsonb,
    'original timezone-less text retained without fabricated instant');
select public.test_assert(
    public.shared_get_session(1)->'session'->'telemetry'->>'available'='false'
    and public.shared_get_session(1)->'session'->'telemetry'->'temperature'='null'::jsonb,
    'existing fixture readings not promoted to trusted telemetry');
select public.test_assert(
    public.shared_get_session(1)->'session'->'settings'->'session_id'='"1"'::jsonb
    and public.shared_get_session(1)->'session'->'results'->0->'session_id'='"1"'::jsonb
    and public.shared_get_session(1)->'session'->'results'->0->>'status'='approved',
    'persisted settings and result trail with string session references');
select public.test_assert(
    public.shared_get_session(1)->'session'->'capabilities'->>'can_submit_result'='false',
    'completed result cannot be corrected through submit capability');
select public.shared_save_batch_settings(9007199254740993,37.5,55,21);
select public.shared_invite_monitor(9007199254740993,'monitor@example.invalid');
select public.shared_invite_monitor(9007199254740993,'stranger@example.invalid');
select public.test_assert(
    public.shared_list_access(9007199254740993)->'session_id'='"9007199254740993"'::jsonb
    and public.shared_list_access(9007199254740993)->'members'->0->'session_id'=
        '"9007199254740993"'::jsonb,
    'corrected access read also preserves canonical bigint strings');

-- Pending invitation is visible to invitee, but does not grant batch access.
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000002"}',false);
select public.test_assert(jsonb_array_length(public.shared_get_workspace()->'sessions')=1,
    'monitor sees only accepted batch');
select public.test_assert(
    public.shared_get_workspace()->'capabilities'->>'can_manage_owned_incubations'='false',
    'accepted monitor is not an owner administrator');
select public.test_assert(
    exists(select 1 from jsonb_array_elements(public.shared_get_workspace()->'invitations') i
        where i->'session_id'='"9007199254740993"'::jsonb),
    'invitation large ID string');
select public.test_assert(not exists(
    select 1 from jsonb_array_elements(public.shared_get_workspace()->'invitations') i
    where i->>'invitee_email'<>'monitor@example.invalid'),'no other emails in own inbox');
select public.test_expect_error('select public.shared_get_session(9007199254740993)','not_authorized');
select public.shared_accept_invitation((
    select id from public.incubation_memberships where session_id=9007199254740993
    and invitee_email='monitor@example.invalid'));
select public.test_assert(
    public.shared_get_session(9007199254740993)->'session'->>'role'='monitor'
    and public.shared_get_session(9007199254740993)->'session'->'capabilities'=
    '{"can_manage_access":false,"can_edit_settings":false,
      "can_submit_result":true,"can_review_result":false}'::jsonb,
    'accepted monitor read and server capabilities');
reset role;
update auth.users set email='changed@example.invalid'
where id='00000000-0000-0000-0000-000000000002';
set role authenticated;
select public.test_expect_error('select public.shared_get_session(9007199254740993)','not_authorized');
select public.test_assert(jsonb_array_length(public.shared_get_workspace()->'sessions')=0,
    'email drift removes all monitor scope');
reset role;
update auth.users set email='monitor@example.invalid'
where id='00000000-0000-0000-0000-000000000002';
update public.incubation_memberships set accepted_at=null
where session_id=9007199254740993 and invitee_email='monitor@example.invalid';
set role authenticated;
select public.test_expect_error('select public.shared_get_session(9007199254740993)','not_authorized');
reset role;
update public.incubation_memberships set accepted_at=now()
where session_id=9007199254740993 and invitee_email='monitor@example.invalid';
set role authenticated;
select public.shared_submit_result(9007199254740993,7);
select public.test_assert(
    public.shared_get_session(9007199254740993)->'session'->'results'->0->'session_id'=
        '"9007199254740993"'::jsonb
    and public.shared_get_session(9007199254740993)->'session'->'capabilities'->>'can_submit_result'='false',
    'large persisted provisional result and no duplicate-submit capability');
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000001"}',false);
select public.test_assert(
    public.shared_get_session(9007199254740993)->'session'->'capabilities'->>'can_review_result'='true',
    'only owner gets pending-review capability');
select public.shared_revoke_monitor((
    select id from public.incubation_memberships where session_id=9007199254740993
    and invitee_email='monitor@example.invalid'));
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000002"}',false);
select public.test_expect_error('select public.shared_get_session(9007199254740993)','not_authorized');
select public.test_assert(jsonb_array_length(public.shared_get_workspace()->'sessions')=1,
    'revoked batch disappears from workspace');
select public.test_expect_error('select public.shared_get_session(2)','not_authorized');
select public.test_expect_error('select public.shared_get_session(999999)','not_authorized');
select public.test_expect_error('select public.shared_get_session(null)','not_authorized');
select public.test_expect_error('select public.incubation_workspace_session(1)','permission denied');

-- User 3 was revoked by preceding suite; a new pending invitation is still not access.
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000003"}',false);
select public.test_assert(jsonb_array_length(public.shared_get_workspace()->'sessions')=0,
    'wrong/revoked user no sessions');
select public.test_assert(
    public.shared_get_workspace()->'capabilities'->>'can_manage_owned_incubations'='false'
    and public.shared_get_workspace()->'capabilities'->>'administration_available'='false'
    and public.shared_get_workspace()->'capabilities'->>'administration_unavailable_reason'=
        'owned_incubation_assignment_required',
    'verified unassigned account gets normal workspace but no own-admin grant');
select public.test_expect_error('select public.shared_get_session(1)','not_authorized');
reset role;
update public.incubation_memberships set expires_at=now()-interval '1 second'
where session_id=9007199254740993 and invitee_email='stranger@example.invalid';
set role authenticated;
select public.test_assert(
    exists(select 1 from jsonb_array_elements(public.shared_get_workspace()->'invitations') i
        where i->>'session_id'='9007199254740993' and i->>'status'='expired'
        and i->>'can_accept'='false'),
    'effective expiry without write sweep');
select public.test_assert((select status='pending' from public.incubation_memberships
    where session_id=9007199254740993 and invitee_email='stranger@example.invalid'),
    'read projection does not write expired status');
do $$
declare claims text;
begin
    foreach claims in array array[
        '{}','{"sub":"00000000-0000-0000-0000-000000000004"}',
        '{"sub":"00000000-0000-0000-0000-000000000005"}',
        '{"sub":"00000000-0000-0000-0000-000000000001","is_anonymous":true}'
    ] loop
        perform set_config('request.jwt.claims',claims,false);
        perform public.test_expect_error('select public.shared_get_workspace()','verification_required');
        perform public.test_expect_error('select public.shared_get_session(1)','verification_required');
    end loop;
end;
$$;
reset role;
set role anon;
select public.test_expect_error('select public.shared_get_workspace()','permission denied');
select public.test_expect_error('select public.shared_get_session(1)','permission denied');
reset role;
select public.test_assert(not has_function_privilege('authenticated',
    'public.incubation_workspace_session(bigint)','execute'),'projection helper private');
select public.test_assert(has_function_privilege('authenticated',
    'public.shared_submit_result(bigint,integer)','execute'),'existing mutation grants preserved');
rollback;
-- Actual transaction-level read-only execution proves no hidden audit/sweep writes.
begin read only;
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000001"}',true);
select public.shared_get_workspace();
select public.shared_get_session(1);
rollback;
select 'PASS: workspace read SQL contract assertions' as result;
