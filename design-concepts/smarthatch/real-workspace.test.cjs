'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm'),path=require('node:path');
const source=fs.readFileSync(path.join(__dirname,'real-workspace.js'),'utf8');
function setup(port){
  let revision=1,status='signedIn',listener;const views=[];
  const context=vm.createContext({localStorage:{getItem(){throw Error('read');},setItem(){throw Error('write');}}});
  vm.runInContext(source+'\nglobalThis.factory=RealWorkspace;',context);
  const auth={accountId:'owner',get status(){return status;},get accountRevision(){return revision;},subscribe(fn){listener=fn;return ()=>{};}};
  const controller=context.factory.create({auth,port,show:v=>views.push(v)});
  return {controller,views,last:()=>views.at(-1),factory:context.factory,swap(){revision++;listener();},logout(){status='signedOut';listener();}};
}
test('missing contract stays unavailable, never substitutes records',async()=>{
  const t=setup();await t.controller.open();assert.equal(t.last().state,'unavailable');assert.equal(t.last().data,null);
});
test('admin view never lists another owner or grants monitor management',async()=>{
  const t=setup({async getWorkspace(){return {canManageOwned:false,records:[{role:'monitor',title:'Shared'}]};}});
  await t.controller.open('administration');
  const html=t.factory.render(t.last());
  assert.match(html,/No owned-incubation administration/);
  assert.doesNotMatch(html,/data-workspace-invite|data-revoke-monitor|data-review-result/);
});
test('monitor cannot call owner invitation mutation even by controller invocation',async()=>{
  let calls=0;const t=setup({async getSession(){return {id:'7',role:'monitor',canManage:false};},
    async inviteMonitor(){calls++;}});
  await t.controller.open('detail','7');await t.controller.perform('invite',{email:'x@example.invalid'});
  assert.equal(calls,0);
});
test('ambiguous mutation/readback clears cached details and never retries automatically',async()=>{
  let calls=0;const t=setup({async getSession(){return {id:'7',role:'owner',canManage:true};},
    async inviteMonitor(){calls++;throw Error('commit unknown');}});
  await t.controller.open('detail','7');await t.controller.perform('invite',{email:'x@example.invalid'});
  assert.equal(calls,1);assert.equal(t.last().state,'unavailable');
  assert.equal(t.last().detail,null);assert.match(t.last().message,/may already have been saved/);
});
test('result save is confirmed by matching persisted actor/count/status readback',async()=>{
  let saved=false;
  const t=setup({async getSession(){return {id:'7',role:'monitor',canSubmit:!saved,canManage:false,quantity:8,
    results:saved?[{submitted_by:'owner',eggs_hatched:5,status:'pending_owner_confirmation'}]:[]};},
    async listAccess(){return {members:[]};},async submitResult(id,count){assert.equal(id,'7');assert.equal(count,5);saved=true;}});
  await t.controller.open('detail','7');await t.controller.perform('submit',{count:5});
  assert.equal(t.last().state,'ready');assert.match(t.last().message,/confirmed/);
  assert.equal(t.last().detail.results[0].status,'pending_owner_confirmation');
});
test('same-account read and record detail use only supplied authorized port',async()=>{
  const calls=[],t=setup({async getWorkspace(){calls.push('workspace');return {records:[]};},async getSession(id){calls.push(id);return {title:'Server record'};}});
  await t.controller.open('history');assert.equal(t.last().state,'ready');await t.controller.open('detail','9007199254740993');
  assert.deepEqual(calls,['workspace','9007199254740993']);assert.equal(t.last().detail.title,'Server record');
});
test('cross-user swap clears data and ignores old pending read',async()=>{
  let finish;const t=setup({getWorkspace:()=>new Promise(resolve=>finish=resolve)});
  const request=t.controller.open();t.swap();assert.equal(t.last().data,null);finish({records:[{title:'Other user'}]});await request;
  assert.equal(t.last().data,null);assert.equal(t.last().state,'idle');
});
test('logout clears records before an old response completes',async()=>{
  let finish;const t=setup({getWorkspace:()=>new Promise(resolve=>finish=resolve)});
  const request=t.controller.open();t.logout();finish({records:[{}]});await request;assert.equal(t.last().state,'signedOut');assert.equal(t.last().data,null);
});
test('revoked monitor read removes previous details without client-role fallback',async()=>{
  let revoked=false;const t=setup({async getSession(){if(revoked)throw Error('denied');return {title:'Shared record'};}});
  await t.controller.open('detail','1');revoked=true;await t.controller.open('detail','1');
  assert.equal(t.last().state,'unavailable');assert.equal(t.last().detail,null);
});
test('render escapes server content and never manufactures readings or admin actions',()=>{
  const t=setup(),html=t.factory.render({state:'ready',page:'home',data:{records:[{title:'<script>',id:'1',statusText:'Waiting for owner confirmation'}]}});
  assert.match(html,/&lt;script&gt;/);assert.doesNotMatch(html,/admin-setup|36\.3|Start|Stop/);
});
