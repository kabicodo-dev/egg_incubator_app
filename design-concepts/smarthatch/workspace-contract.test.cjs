'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm'),path=require('node:path');
const source=fs.readFileSync(path.join(__dirname,'workspace-contract.js'),'utf8');
const fixture=()=>JSON.parse(fs.readFileSync(path.join(__dirname,'../../test/fixtures/shared_workspace_v1.json'),'utf8'));
const context=vm.createContext({});vm.runInContext(source+'\nglobalThis.api=SharedWorkspaceContract;',context);
const api=context.api;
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
