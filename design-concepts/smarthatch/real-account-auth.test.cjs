'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const path=require('node:path');
const source=fs.readFileSync(path.join(__dirname,'real-account-auth.js'),'utf8');
const config={url:'https://abcdefghijklmnopqrst.supabase.co',publicKey:'sb_publishable_mock-only'};
const good=()=>({expires_at:200,user:{email:'test@example.com',email_confirmed_at:'confirmed',is_anonymous:false}});
function setup(overrides={},runtime={}){
  const calls=[],rpcCalls=[];let handler,options,unsubscribed=false;
  const auth={
    onAuthStateChange(fn){handler=fn;return {data:{subscription:{unsubscribe(){unsubscribed=true;}}}};},
    async getSession(){calls.push('getSession');return {data:{session:good()}};},
    async signUp(input){calls.push(['signUp',input]);return {data:{user:{id:'new'},session:null}};},
    async signInWithPassword(input){calls.push(['signIn',input]);return {data:{session:good()}};},
    async signOut(input){calls.push(['signOut',input]);return {};},
    ...overrides
  };
  const context=vm.createContext({URL,atob,Date});
  vm.runInContext(source+'\nglobalThis.factory=RealAccountAuth;',context);
  const adapter=context.factory.create({config,expectedProjectRef:'abcdefghijklmnopqrst',
    now:()=>100000,...runtime,createClient(...args){options=args[2];return {auth,async rpc(name,args){rpcCalls.push([name,args]);return runtime.rpc?runtime.rpc(name,args):{data:{mock:true}};}};}});
  return {adapter,calls,rpcCalls,options,factory:context.factory,event:s=>handler('SIGNED_IN',s),
    unsubscribed:()=>unsubscribed};
}
const credentials={email:' test@example.com ',password:' untrimmed '};
test('missing, mismatched or privileged config fails before SDK construction',()=>{
  const {factory}=setup();let calls=0;
  for(const value of [undefined,{}, {...config,url:'https://wrong.supabase.co'},
    {...config,publicKey:'sb_secret_forbidden'}, {...config,url:config.url+'/?code=secret'}]){
    assert.throws(()=>factory.create({config:value,expectedProjectRef:'abcdefghijklmnopqrst',
      createClient(){calls++;}}),e=>e.code==='unavailable');
  }
  assert.equal(calls,0);
});
test('client is memory-only with URL callbacks and automatic refresh disabled',()=>{
  const t=setup();
  assert.deepEqual(JSON.parse(JSON.stringify(t.options)),{auth:{
    persistSession:false,autoRefreshToken:false,detectSessionInUrl:false}});
  assert.equal(t.calls.length,0);
  assert.equal(t.adapter.status,'signedOut');
});
test('signup only uses email/password and returns verification pending without session',async()=>{
  const t=setup();
  assert.equal(await t.adapter.signUp({...credentials,role:'admin',records:['virtual']}),'verificationRequired');
  assert.deepEqual(JSON.parse(JSON.stringify(t.calls[0])),
    ['signUp',{email:'test@example.com',password:' untrimmed '}]);
  assert.equal(t.adapter.status,'signedOut');
});
test('login validates session and switching requires logout',async()=>{
  const t=setup();
  assert.equal(await t.adapter.signIn(credentials),'signedIn');
  await assert.rejects(t.adapter.signIn(credentials),e=>e.code==='rejected');
  await t.adapter.signOut();
  assert.equal(t.adapter.status,'signedOut');
  assert.deepEqual(JSON.parse(JSON.stringify(t.calls.at(-1))),['signOut',{scope:'local'}]);
  assert.equal(await t.adapter.signIn(credentials),'signedIn');
});
test('restoration rejects anonymous, expired, missing expiry/email and unverified sessions',async()=>{
  const variants=[null,{...good(),expires_at:99},{...good(),expires_at:undefined},
    {...good(),user:{...good().user,is_anonymous:true}},
    {...good(),user:{...good().user,email:''}}];
  for(const session of variants){
    const t=setup({async getSession(){return {data:{session}};}});
    assert.equal(await t.adapter.restoreSession(),'signedOut');
  }
  const t=setup();t.event({...good(),user:{...good().user,email_confirmed_at:null}});
  assert.equal(t.adapter.status,'verificationRequired');
  await assert.rejects(t.adapter.signIn(credentials),e=>e.code==='rejected');
});
test('local status events notify subscribers and disposal unsubscribes',()=>{
  const t=setup(),events=[];
  const remove=t.adapter.subscribe(s=>events.push(s));
  t.event(good());assert.deepEqual(events,['signedIn']);
  remove();t.event(null);assert.deepEqual(events,['signedIn']);
  t.adapter.dispose();t.event(good());
  assert.equal(t.adapter.status,'signedOut');assert.equal(t.unsubscribed(),true);
});
test('duplicate requests are rejected and logout prevents a late login response',async()=>{
  let finish;const t=setup({signInWithPassword:()=>new Promise(resolve=>{finish=resolve;})});
  const request=t.adapter.signIn(credentials);
  await assert.rejects(t.adapter.signUp(credentials),e=>e.code==='rejected');
  await t.adapter.signOut();t.event(good());finish({data:{session:good()}});
  await assert.rejects(request,e=>e.code==='rejected');
  assert.equal(t.adapter.status,'signedOut');
});
test('stale restoration does not replace or clear a later provider account',async()=>{
  let finish;const t=setup({getSession:()=>new Promise(resolve=>finish=resolve)});
  const restoring=t.adapter.restoreSession();
  t.event({...good(),user:{...good().user,id:'new-account'}});
  finish({data:{session:{...good(),user:{...good().user,id:'old-account'}}}});
  await assert.rejects(restoring,e=>e.code==='rejected');
  assert.equal(t.adapter.accountId,'new-account');
});
test('stale login response never overwrites a different provider account',async()=>{
  let finish;const t=setup({signInWithPassword:()=>new Promise(resolve=>finish=resolve)});
  const login=t.adapter.signIn(credentials);
  t.event({...good(),user:{...good().user,id:'new-account'}});
  finish({data:{session:{...good(),user:{...good().user,id:'old-account'}}}});
  await assert.rejects(login,e=>e.code==='rejected');
  assert.equal(t.adapter.accountId,'new-account');
});
test('verification evidence drift invalidates an in-flight private response',async()=>{
  let finish;const t=setup({}, {rpc:()=>new Promise(resolve=>finish=resolve)});
  t.event({...good(),user:{...good().user,id:'owner'}});
  const request=t.adapter.data.getWorkspace();
  t.event({...good(),user:{...good().user,id:'owner',email_confirmed_at:'changed'}});
  finish({data:{private:'old'}});
  await assert.rejects(request,e=>e.code==='rejected');
});
test('notification state port uses same client and never treats read as approval',async()=>{
  const t=setup();t.event(good());
  const id='00000000-0000-0000-0000-000000000001';
  await t.adapter.data.markNotification(id,'read');
  assert.deepEqual(JSON.parse(JSON.stringify(t.rpcCalls)),[['shared_mark_notification',{
    p_notification_id:id,p_state:'read'}]]);
  for(const state of ['approved','actioned','dismissed'])
    assert.throws(()=>t.adapter.data.markNotification(id,state),e=>e.code==='invalidInput');
});
test('history uses only the same verified memory client with a lossless session argument',async()=>{
  const t=setup();
  await assert.rejects(t.adapter.data.listAccessHistory('9007199254740993'),e=>e.code==='rejected');
  t.event(good());await t.adapter.data.listAccessHistory('9007199254740993');
  assert.deepEqual(JSON.parse(JSON.stringify(t.rpcCalls)),[['shared_list_access_history',{
    p_session_id:'9007199254740993'}]]);
  for(const value of [9007199254740993,'01','0','-1'])
    assert.throws(()=>t.adapter.data.listAccessHistory(value),e=>e.code==='invalidInput');
});
test('provider failures are sanitized and email confirmation is distinct',async()=>{
  for(const [error,code] of [[{code:'email_not_confirmed',message:'secret'},'verificationRequired'],
    [{status:400,message:'secret'},'rejected'],[{status:503,message:'secret'},'unavailable']]){
    const t=setup({async signInWithPassword(){return {error};}});
    await assert.rejects(t.adapter.signIn(credentials),e=>e.code===code&&!e.message.includes('secret'));
  }
});
test('invalid input is rejected before Auth calls and invalid login evidence never opens a session',async()=>{
  const t=setup();
  for(const input of [{email:'bad',password:'pw'},{email:'a@example.com',password:''},undefined])
    await assert.rejects(t.adapter.signIn(input),e=>e.code==='invalidInput');
  assert.equal(t.calls.length,0);
  for(const session of [null,{...good(),expires_at:99},
    {...good(),user:{...good().user,is_anonymous:true}},
    {...good(),user:{...good().user,email_confirmed_at:null}}]){
    const a=setup({async signInWithPassword(){return {data:{session}};}});
    await assert.rejects(a.adapter.signIn(credentials),
      e=>['unavailable','verificationRequired'].includes(e.code));
    assert.notEqual(a.adapter.status,'signedIn');
  }
});
test('verified Auth never enables real workspace/sync/admin',async()=>{
  const t=setup();await t.adapter.signIn(credentials);
  assert.equal(t.adapter.workspaceReady,false);
  for(const method of ['enterWorkspace','sync','authorizeAdmin'])
    assert.throws(()=>t.adapter[method]({role:'admin',records:['virtual']}),e=>e.code==='REAL_WORKSPACE_NOT_READY');
});
test('SDK signed-in callback before login response is not mistaken for logout cancellation',async()=>{
  let t;
  t=setup({async signInWithPassword(){t.event(good());return {data:{session:good()}};}});
  assert.equal(await t.adapter.signIn(credentials),'signedIn');
});
test('data port reuses the only memory client, requires verified login and preserves bigint IDs',async()=>{
  const t=setup();
  await assert.rejects(t.adapter.data.getWorkspace());
  await t.adapter.signIn(credentials);
  await t.adapter.data.getWorkspace();await t.adapter.data.getSession('9007199254740993');
  assert.deepEqual(JSON.parse(JSON.stringify(t.rpcCalls)),[
    ['shared_get_workspace',{}],['shared_get_session',{p_session_id:'9007199254740993'}]]);
  for(const id of [1,'01','0','-1','9223372036854775808'])await assert.rejects(t.adapter.data.getSession(id));
  await t.adapter.signOut();await assert.rejects(t.adapter.data.getWorkspace());
  assert.equal(t.rpcCalls.length,2);
  assert.equal(t.adapter.client,undefined);assert.equal(t.adapter.session,undefined);
});
test('expiry timer and resume check notify private views without a new request',async()=>{
  let clock=100000,timer,delay,cancelled=0;
  const t=setup({}, {now:()=>clock,schedule(fn,ms){timer=fn;delay=ms;return 7;},cancel(){cancelled++;}});
  const events=[];t.adapter.subscribe(value=>events.push(value));
  await t.adapter.signIn(credentials);assert.equal(delay,100000);
  clock=200000;timer();assert.equal(t.adapter.status,'signedOut');assert.equal(events.at(-1),'signedOut');
  clock=100000;await t.adapter.signIn(credentials);clock=201000;
  assert.equal(t.adapter.checkSession(),'signedOut');assert.equal(events.at(-1),'signedOut');
  assert.ok(cancelled>0);
});
test('pending data response is rejected after switch, logout or expiry',async()=>{
  for(const operation of ['switch','logout','expire']){
    let finish,clock=100000,timer;
    const t=setup({}, {now:()=>clock,schedule(fn){timer=fn;return 1;},cancel(){},
      rpc:()=>new Promise(resolve=>finish=resolve)});
    await t.adapter.signIn(credentials);const pending=t.adapter.data.getWorkspace();
    if(operation==='switch')t.event({...good(),user:{...good().user,email:'another@example.com'}});
    if(operation==='logout')await t.adapter.signOut();
    if(operation==='expire'){clock=200000;timer();}
    finish({data:{private:'old account'}});
    await assert.rejects(pending,e=>e.code==='rejected');
  }
});
test('no local-store migration, redirect choice or recovery implementation; real entry is isolated',()=>{
  assert.doesNotMatch(source,/localStorage|STORE_KEY|emailRedirectTo|resetPasswordForEmail|exchangeCodeForSession/);
  const html=fs.readFileSync(path.join(__dirname,'index.html'),'utf8');
  assert.match(html,/src="real-account-auth.js"/);
  assert.doesNotMatch(html,/src="(?:account.js|app.js|admin-demo.js|account-boundary.js)"/);
});
