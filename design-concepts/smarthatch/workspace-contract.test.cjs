'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm'),path=require('node:path');
const source=fs.readFileSync(path.join(__dirname,'workspace-contract.js'),'utf8');
const fixture=()=>JSON.parse(fs.readFileSync(path.join(__dirname,'../../test/fixtures/shared_workspace_v1.json'),'utf8'));
const context=vm.createContext({});vm.runInContext(source+'\nglobalThis.api=SharedWorkspaceContract;',context);
const api=context.api;
const uuid='00000000-0000-0000-0000-000000000001';
test('website and Android consume the same exact ID/account fixture',()=>{
  const w=fixture(),value=api.workspace(w,w.account.user_id);
  assert.equal(value.records[0].id,'9007199254740993');
  assert.equal(value.canManageOwned,true);
  assert.equal(value.records[0].reportedStart,w.sessions[0].start.value);
});
test('wrong identity/global capability/numeric ID/mismatched nested ID fail closed',()=>{
  const original=fixture();
  assert.throws(()=>api.workspace(original,'another'));
  for(const mutate of [
    w=>w.capabilities.application_admin=true,
    w=>w.sessions[0].id=9007199254740993,
    w=>w.sessions[0].settings={session_id:'7'},
    w=>w.capabilities.can_manage_owned_incubations=false,
  ]){const w=fixture();mutate(w);assert.throws(()=>api.workspace(w,w.account.user_id));}
});
test('detail response must match requested exact session identity',()=>{
  assert.throws(()=>api.session({api_version:1,session:fixture().sessions[0]},'7'));
});
test('access read rejects another session or malformed membership',async()=>{
  const auth={data:{async listAccess(){return {session_id:'8',is_owner:true,members:[]};}}};
  const port=api.createPort(auth);
  await assert.rejects(port.listAccess('7'));
  auth.data.listAccess=async()=>({session_id:'7',is_owner:true,members:[
    {session_id:'8',id:'membership',role:'monitor',invitee_email:'x@example.invalid',status:'active'}
  ]});
  await assert.rejects(port.listAccess('7'));
});
test('read port uses only same-client Auth data and checks account continuity',async()=>{
  const w=fixture(),calls=[],auth={accountId:w.account.user_id,data:{
    async getWorkspace(){calls.push('workspace');return w;},
    async listNotifications(){calls.push('notifications');return {notifications:[]};},
    async getSession(id){calls.push(id);return {api_version:1,session:w.sessions[0]};}
  }};
  const port=api.createPort(auth);
  assert.equal((await port.getWorkspace()).records[0].id,'9007199254740993');
  await port.getSession('9007199254740993');
  assert.deepEqual(calls,['workspace','notifications','9007199254740993']);
  auth.data.getWorkspace=async()=>{auth.accountId='changed';return w;};
  await assert.rejects(port.getWorkspace());
});
test('notifications require lossless decimal session IDs, even for safe JSON numbers',()=>{
  const raw={id:uuid,session_id:'9007199254740993',type:'result_pending',
    payload:{result_id:uuid},action_state:'unread'};
  const n=api.notification(raw);
  assert.equal(n.sessionId,'9007199254740993');assert.equal(n.resultId,uuid);
  for(const value of [7,9007199254740993,'-0','01','9223372036854775808'])
    assert.throws(()=>api.notification({...raw,session_id:value}));
  assert.throws(()=>api.notification({...raw,payload:{}}));
});
test('notification review capability requires matching owned batch and pending result',async()=>{
  const w=fixture(),record=w.sessions[0];
  record.results=[{id:uuid,session_id:record.id,submitted_by:'monitor',eggs_hatched:5,status:'pending_owner_confirmation'}];
  record.capabilities.can_review_result=true;
  const n={id:uuid,session_id:record.id,type:'result_pending',
    payload:{result_id:record.results[0]?.id||'missing'},action_state:'unread'};
  const auth={accountId:w.account.user_id,data:{
    async getWorkspace(){return w;},async listNotifications(){return {notifications:[n]};}
  }};
  const port=api.createPort(auth);
  const first=(await port.getWorkspace()).notifications[0];
  assert.equal(first.canReview,true);
  n.session_id='7';
  assert.equal((await port.getWorkspace()).notifications[0].canReview,false);
});
test('legacy numeric notification sessions disable only the inbox, not farmer records',async()=>{
  const w=fixture(),auth={accountId:w.account.user_id,data:{
    async getWorkspace(){return w;},
    async listNotifications(){return {notifications:[{id:'notification',session_id:7,
      type:'result_pending',payload:{result_id:'result'},action_state:'unread'}]};}
  }};
  const value=await api.createPort(auth).getWorkspace();
  assert.equal(value.records[0].id,'9007199254740993');
  assert.equal(value.notificationsUnavailable,true);assert.equal(value.notifications.length,0);
});
test('monitor review capability and actionable nonpending invitation fail closed',()=>{
  const w=fixture(),s=w.sessions[0];s.role='monitor';
  s.capabilities.can_manage_access=false;s.capabilities.can_review_result=true;
  assert.throws(()=>api.record(s));
  const fresh=fixture();fresh.invitations=[{id:'membership',session_id:'7',status:'expired',can_accept:true}];
  assert.throws(()=>api.workspace(fresh,fresh.account.user_id));
});
const historyFixture=()=>({api_version:1,session_id:'9007199254740993',events:[{
  id:'-9223372036854775808',session_id:'9007199254740993',actor_user_id:uuid,
  target_user_id:null,action:'invite',created_at:'2026-12-05T00:00:00+00:00'
}]});
test('access history accepts exact signed bigint event IDs and nullable stored attribution',()=>{
  for(const id of ['-9223372036854775808','0','9007199254740993','9223372036854775807']){
    const raw=historyFixture();raw.events[0].id=id;
    const events=api.accessHistory(raw,raw.session_id);
    assert.equal(events[0].id,id);assert.equal(events[0].target_user_id,null);
  }
});
test('access history rejects numeric/noncanonical/out-of-range IDs and wrong sessions',()=>{
  for(const id of [1,9007199254740993,'01','+1','-0','-9223372036854775809','9223372036854775808']){
    const raw=historyFixture();raw.events[0].id=id;
    assert.throws(()=>api.accessHistory(raw,raw.session_id));
  }
  const raw=historyFixture();raw.session_id='7';
  assert.throws(()=>api.accessHistory(raw,'9007199254740993'));
  const wrongNested=historyFixture();wrongNested.events[0].session_id='7';
  assert.throws(()=>api.accessHistory(wrongNested,wrongNested.session_id));
});
test('closed history envelope rejects privacy fields, wrong versions, invalid UUID/actions/time and duplicates',()=>{
  for(const mutate of [
    w=>w.detail='private',w=>w.api_version=2,w=>w.events={},
    w=>w.events[0].email='private@example.invalid',
    w=>w.events[0].detail={note:'private'},
    w=>w.events[0].actor_user_id='name',
    w=>w.events[0].target_user_id='name',
    w=>w.events[0].action='raw private text',
    w=>w.events[0].created_at='2026-12-05T00:00:00',
    w=>w.events[0].created_at='invalid',
    w=>w.events.push({...w.events[0]})
  ]){
    const w=historyFixture();mutate(w);assert.throws(()=>api.accessHistory(w,w.session_id));
  }
});
test('history narrow port preserves request ID and rejects switched-account response',async()=>{
  const raw=historyFixture(),calls=[],auth={accountId:uuid,accountRevision:1,data:{
    async listAccessHistory(id){calls.push(id);return raw;}
  }};
  const port=api.createPort(auth);
  assert.equal((await port.listAccessHistory(raw.session_id))[0].id,'-9223372036854775808');
  assert.deepEqual(calls,['9007199254740993']);
  auth.data.listAccessHistory=async()=>{auth.accountRevision++;return raw;};
  await assert.rejects(port.listAccessHistory(raw.session_id));
});
test('nullable notification session is never recovered from nested legacy payload',()=>{
  for(const type of ['result_pending','result_approved','result_returned']){
    const raw={id:uuid,session_id:null,type,payload:{result_id:uuid,session_id:9007199254740993},action_state:'unread'};
    const n=api.notification(raw);assert.equal(n.sessionId,null);assert.equal(n.resultId,uuid);
    assert.throws(()=>api.notification({...raw,payload:{result_id:'bad'}}));
  }
});
