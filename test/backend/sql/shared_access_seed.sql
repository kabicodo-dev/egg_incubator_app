-- Run as postgres after the historical base migration; no client identity.
insert into public.incubator_sessions
(id,egg_type,status,egg_quantity,eggs_hatched,owner_user_id) values
(1,'Chicken','Active',12,0,'00000000-0000-0000-0000-000000000001'),
(2,'Chicken','Completed',6,5,null);
insert into public.incubation_memberships
(id,session_id,invitee_email,user_id,invited_by,status,accepted_at) values
('10000000-0000-0000-0000-000000000001',1,'monitor@example.invalid',
 '00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000001','active',now());
insert into public.incubation_notifications(recipient_user_id,session_id,type)
values ('00000000-0000-0000-0000-000000000001',1,'review_fixture');
-- Explicit grants test the column-level cleanup on the new tables too.
grant update(status) on public.incubation_results to authenticated;
grant update(action_state) on public.incubation_notifications to public;
set smarthatch.disposable_local_review = 'yes';
