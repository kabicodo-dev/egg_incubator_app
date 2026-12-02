'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const path=require('node:path');
const source=fs.readFileSync(path.join(__dirname,'real-account-auth.js'),'utf8');
const config={url:'https://abcdefghijklmnopqrst.supabase.co',publicKey:'sb_publishable_mock-only'};
const good=()=>({expires_at:200,user:{email:'test@example.com',email_confirmed_at:'confirmed',is_anonymous:false}});
function setup(overrides={}){
  const calls=[];let handler,options,unsubscribed=false;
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
    now:()=>100000,createClient(...args){options=args[2];return {auth};}});
  return {adapter,calls,options,factory:context.factory,event:s=>handler('SIGNED_IN',s),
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
test('no local-store migration, redirect choice or recovery implementation; real entry is isolated',()=>{
  assert.doesNotMatch(source,/localStorage|STORE_KEY|emailRedirectTo|resetPasswordForEmail|exchangeCodeForSession/);
  const html=fs.readFileSync(path.join(__dirname,'index.html'),'utf8');
  assert.match(html,/src="real-account-auth.js"/);
  assert.doesNotMatch(html,/src="(?:account.js|app.js|admin-demo.js|account-boundary.js)"/);
});
