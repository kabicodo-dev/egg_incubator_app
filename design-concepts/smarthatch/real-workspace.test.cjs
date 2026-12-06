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
const pending=()=>({id:'result',submitted_by:'monitor',eggs_hatched:5,status:'pending_owner_confirmation'});
const owned=()=>({id:'9007199254740993',title:'Owned batch',role:'owner',canManage:true,
  canReview:true,quantity:8,sessionStatus:'Active',results:[pending()]});
const inbox=()=>({records:[],notifications:[{id:'notice',sessionId:'9007199254740993',
  resultId:'result',canReview:true}],invitations:[]});
test('notification Approve opens the exact batch/result context without mutating',async()=>{
  const calls=[],t=setup({async getWorkspace(){return inbox();},
    async getSession(id){calls.push(id);return owned();},async reviewResult(){throw Error('Premature review');}});
  await t.controller.open('notifications');await t.controller.openNotification('notice',true);
  assert.deepEqual(calls,['9007199254740993']);
  assert.equal(t.last().page,'detail');assert.equal(t.last().reviewTarget.resultId,'result');
  assert.equal(t.last().reviewTarget.approve,true);
  assert.match(t.factory.render(t.last()),/Selected result for owner review/);
});
test('notification is rechecked against current owner, result identity and pending state',async()=>{
  for(const mutate of [s=>s.role='monitor',s=>s.results[0].id='other',s=>s.results[0].status='approved']){
    const value=owned();mutate(value);
    const t=setup({async getWorkspace(){return inbox();},async getSession(){return value;}});
    await t.controller.open('notifications');await t.controller.openNotification('notice',false);
    assert.equal(t.last().state,'unavailable');assert.equal(t.last().detail,null);
  }
});
test('forged notification identity and absent owner review capability do not navigate',async()=>{
  let reads=0;const data=inbox();data.notifications[0].canReview=false;
  const t=setup({async getWorkspace(){return data;},async getSession(){reads++;return owned();}});
  await t.controller.open('notifications');await t.controller.openNotification('forged',true);
  await t.controller.openNotification('notice',true);assert.equal(reads,0);
});
test('review needs matching persisted result, reviewer, timestamp and cloud completion',async()=>{
  for(const defect of [null,'count','actor','timestamp','completion']){
    let saved=false,calls=0;
    const t=setup({async getSession(){
      const value=owned();
      if(saved){value.sessionStatus=defect==='completion'?'Active':'Completed';
        Object.assign(value.results[0],{status:'approved',reviewed_by:defect==='actor'?'other':'owner',
          reviewed_at:defect==='timestamp'?null:'2026-12-05T00:00:00Z'});
        if(defect==='count')value.results[0].eggs_hatched=6;
      }return value;
    },async listAccess(){return {members:[]};},async reviewResult(){calls++;saved=true;}});
    await t.controller.open('detail','9007199254740993');
    await t.controller.perform('review',{id:'result',approve:true});
    assert.equal(calls,1);assert.equal(t.last().state,defect?'unavailable':'ready');
    if(defect)assert.equal(t.last().detail,null);
  }
});
test('revoke cannot target membership outside the selected batch access list',async()=>{
  let calls=0;const t=setup({async getSession(){return owned();},
    async listAccess(){return {members:[{id:'mine',status:'active'}]};},
    async revokeMonitor(){calls++;}});
  await t.controller.open('detail','9007199254740993');
  await t.controller.perform('revoke',{id:'another-batch'});assert.equal(calls,0);
});
test('loading access list cannot expose partial detail or allow an early mutation',async()=>{
  let finish,calls=0;const t=setup({async getSession(){return owned();},
    listAccess:()=>new Promise(resolve=>finish=resolve),async inviteMonitor(){calls++;}});
  const read=t.controller.open('detail','9007199254740993');
  await Promise.resolve();await t.controller.perform('invite',{email:'x@example.invalid'});
  assert.equal(calls,0);assert.equal(t.last().detail,null);
  t.swap();finish({members:[]});await read;assert.equal(t.last().detail,null);
});
test('close/clear invalidates pending mutation readback and resets selected batch navigation',async()=>{
  let finish,reads=0;const t=setup({async getSession(){reads++;return owned();},
    async listAccess(){return {members:[]};},reviewResult:()=>new Promise(resolve=>finish=resolve)});
  await t.controller.open('detail','9007199254740993');
  const write=t.controller.perform('review',{id:'result',approve:true});t.controller.clear();
  finish({});await write;
  assert.equal(reads,1);assert.equal(t.last().page,'home');
  assert.equal(t.last().busy,false);assert.equal(t.last().detail,null);
});
test('Disapprove readback retains the returned result and never requires cloud completion',async()=>{
  let saved=false;const t=setup({async getSession(){
    const s=owned();if(saved)Object.assign(s.results[0],{status:'returned',reviewed_by:'owner',reviewed_at:'now'});
    return s;},async listAccess(){return {members:[]};},async reviewResult(id,approve){assert.equal(approve,false);saved=true;}});
  await t.controller.open('detail','9007199254740993');
  await t.controller.perform('review',{id:'result',approve:false});
  assert.equal(t.last().state,'ready');assert.equal(t.last().detail.results[0].status,'returned');
});
test('disposed workspace does not draw or accept a late pending response',async()=>{
  let finish;const t=setup({getWorkspace:()=>new Promise(resolve=>finish=resolve)});
  const read=t.controller.open();const count=t.views.length;t.controller.dispose();
  finish(inbox());await read;assert.equal(t.views.length,count);
});
test('mark-read needs matching persisted notification and never approves its pending result',async()=>{
  for(const wrongSession of [false,true]){
    let saved=false,calls=0;const data=inbox();data.notifications[0].statusText='unread';
    const t=setup({async getWorkspace(){
      const value=structuredClone(data);
      if(saved){value.notifications[0].statusText='read';if(wrongSession)value.notifications[0].sessionId='7';}
      return value;
    },async markNotification(id,state){calls++;assert.equal(id,'notice');assert.equal(state,'read');saved=true;},
    async reviewResult(){throw Error('Read is not approval');}});
    await t.controller.open('notifications');await t.controller.perform('markRead',{id:'forged'});
    assert.equal(calls,0);await t.controller.perform('markRead',{id:'notice'});
    assert.equal(calls,1);assert.equal(t.last().state,wrongSession?'unavailable':'ready');
  }
});
test('invitation acceptance must read back the same invitation and an authorized matching batch',async()=>{
  for(const visible of [false,true]){
    let accepted=false;
    const t=setup({async getWorkspace(){return {invitations:[{id:'invite',sessionId:'9007199254740993',
      canAccept:!accepted,statusText:accepted?'active':'pending'}],records:accepted&&visible?[{id:'9007199254740993'}]:[]};},
      async acceptInvitation(){accepted=true;}});
    await t.controller.open('invitations');await t.controller.perform('accept',{id:'other'});
    assert.equal(accepted,false);await t.controller.perform('accept',{id:'invite'});
    assert.equal(t.last().state,visible?'ready':'unavailable');
  }
});
test('account switch during review readback never loads old access or restores old results',async()=>{
  let finish,reads=0,accessReads=0;
  let signal;const readbackStarted=new Promise(resolve=>signal=resolve);
  const t=setup({getSession(){
    if(++reads===1)return Promise.resolve(owned());
    return new Promise(resolve=>{finish=resolve;signal();});
  },async listAccess(){accessReads++;return {members:[]};},async reviewResult(){}});
  await t.controller.open('detail','9007199254740993');
  const write=t.controller.perform('review',{id:'result',approve:true});
  await readbackStarted;t.swap();finish(owned());await write;
  assert.equal(accessReads,1);assert.equal(t.last().detail,null);
  assert.equal(t.last().page,'home');assert.equal(t.last().busy,false);
});
test('owner navigation survives detail entry and is discarded at account change',async()=>{
  const t=setup({async getSession(){return owned();}});
  await t.controller.open('detail','9007199254740993');
  assert.match(t.factory.render(t.last()),/data-workspace-page="administration"/);
  t.swap();assert.doesNotMatch(t.factory.render(t.last()),/data-workspace-page="administration"/);
});
test('owner result submission readback requires cloud Completed, not only approved result',async()=>{
  for(const completed of [false,true]){
    let saved=false;const t=setup({async getSession(){
      return {id:'7',role:'owner',canSubmit:!saved,quantity:8,
        sessionStatus:saved&&completed?'Completed':'Active',
        results:saved?[{id:'new-result',submitted_by:'owner',eggs_hatched:5,status:'approved'}]:[]};
    },async listAccess(){return {members:[]};},async submitResult(){saved=true;}});
    await t.controller.open('detail','7');await t.controller.perform('submit',{count:5});
    assert.equal(t.last().state,completed?'ready':'unavailable');
  }
});
const auditEvent=()=>({id:'9007199254740994',session_id:'9007199254740993',
  actor_user_id:'owner',target_user_id:null,action:'invite',created_at:'2026-12-05T00:00:00+00:00'});
test('owner access history is loaded separately; failed refresh clears events but preserves saved details',async()=>{
  let failed=false;const t=setup({async getSession(){return owned();},
    async listAccessHistory(){if(failed)throw Error('denied');return [auditEvent()];}});
  await t.controller.open('detail','9007199254740993');
  assert.equal(t.last().historyStatus,'ready');assert.equal(t.last().history.length,1);
  assert.match(t.factory.render(t.last()),/Your current account/);
  assert.match(t.factory.render(t.last()),/Attribution unavailable/);
  failed=true;await t.controller.loadHistory();
  assert.equal(t.last().state,'ready');assert.equal(t.last().detail.id,'9007199254740993');
  assert.equal(t.last().historyStatus,'unavailable');assert.equal(t.last().history.length,0);
  const html=t.factory.render(t.last());
  assert.match(html,/Access history could not be verified/);assert.match(html,/Owned batch/);
  assert.doesNotMatch(html,/Monitor invited/);
});
test('monitor cannot load or render owner history even with forged UI invocation/history state',async()=>{
  let calls=0;const t=setup({async getSession(){return {...owned(),role:'monitor',canReview:false,canManage:false};},
    async listAccessHistory(){calls++;return [auditEvent()];}});
  await t.controller.open('detail','9007199254740993');await t.controller.loadHistory();
  assert.equal(calls,0);
  const html=t.factory.render({...t.last(),history:[auditEvent()],historyStatus:'ready'});
  assert.doesNotMatch(html,/Owner access history|Refresh access history|Monitor invited|data-review-result|data-workspace-invite/);
});
test('owner history denial keeps details and never fabricates empty-history success',async()=>{
  const t=setup({async getSession(){return owned();},async listAccessHistory(){throw Error('not_authorized');}});
  await t.controller.open('detail','9007199254740993');
  assert.equal(t.last().state,'ready');assert.equal(t.last().historyStatus,'unavailable');
  assert.match(t.factory.render(t.last()),/Access history could not be verified/);
  assert.doesNotMatch(t.factory.render(t.last()),/No saved access-history events were returned/);
});
test('account change while history is pending clears all events and ignores late private history',async()=>{
  let finish,signal;const started=new Promise(resolve=>signal=resolve);
  const t=setup({async getSession(){return owned();},
    listAccessHistory:()=>new Promise(resolve=>{finish=resolve;signal();})});
  const read=t.controller.open('detail','9007199254740993');await started;
  t.swap();finish([auditEvent()]);await read;
  assert.equal(t.last().detail,null);assert.equal(t.last().history.length,0);
  assert.equal(t.last().historyStatus,'idle');
});
test('history attribution rendering never exposes raw UUIDs or invents names/system actors',()=>{
  const t=setup(),event={...auditEvent(),actor_user_id:'00000000-0000-0000-0000-000000000001',
    target_user_id:'00000000-0000-0000-0000-000000000002'};
  const html=t.factory.render({state:'ready',page:'detail',detail:{...owned(),results:[]},
    history:[event],historyStatus:'ready',accountId:'different'});
  assert.match(html,/Another recorded account/);
  assert.doesNotMatch(html,/00000000-|system actor|Kath|Ally|@/i);
});
test('null-session notification has no navigation or review action and nested ID cannot rescue it',async()=>{
  let reads=0;const data=inbox();Object.assign(data.notifications[0],{sessionId:null,title:'Notification',statusText:'unread'});
  const t=setup({async getWorkspace(){return data;},async getSession(){reads++;return owned();}});
  await t.controller.open('notifications');
  assert.doesNotMatch(t.factory.render(t.last()),/data-open-notification/);
  await t.controller.openNotification('notice');await t.controller.openNotification('notice',true);
  assert.equal(reads,0);
});
test('monitor result-outcome notification opens the exact saved result, not an owner approval path',async()=>{
  const data=inbox();data.notifications[0].canReview=false;
  const s={...owned(),role:'monitor',canReview:false,canManage:false};
  s.results[0].status='approved';
  const t=setup({async getWorkspace(){return data;},async getSession(){return s;}});
  await t.controller.open('notifications');await t.controller.openNotification('notice');
  assert.equal(t.last().reviewTarget.resultId,'result');assert.equal(t.last().detail.role,'monitor');
  assert.doesNotMatch(t.factory.render(t.last()),/data-review-result|Owner access history/);
});
