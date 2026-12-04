'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const vm=require('node:vm');
const source=name=>fs.readFileSync(path.join(__dirname,name),'utf8');
function load(mode='local'){
  const saved=JSON.stringify({schema:1,accounts:[{id:'virtual-only',name:'Local',email:'local@example.com',hash:'verifier',role:'admin',records:[{id:'virtual-record'}]}]});
  let reads=0,writes=0;
  const context=vm.createContext({
    STORE_KEY:'smarthatch.virtual.accounts.v1',state:{userId:'virtual-only'},
    localStorage:{getItem(){reads++;return saved;},setItem(){writes++;}},
    fetch(){throw Error('Network must not be used');},
  });
  vm.runInContext(source('account-boundary.js').replace("AccountBoundary.create('local');",`AccountBoundary.create('${mode}');`)+
    source('account.js')+'\nglobalThis.boundary=WebsiteAccounts;globalThis.factory=AccountBoundary;',context);
  return {context,saved,reads:()=>reads,writes:()=>writes};
}
test('real auth, restoration, sync and admin deny local identities without I/O',()=>{
  for(const mode of ['local','real']){
    const t=load(mode);
    assert.equal(t.context.boundary.cloudReady,false);
    for(const method of ['signUp','signIn','restoreSession','sync','authorizeAdmin']){
      assert.throws(()=>t.context.boundary[method]({id:'virtual-only',role:'admin',email:'local@example.com',records:[{id:'virtual-record'}]}),
        error=>error.code==='REAL_ACCOUNT_NOT_READY');
    }
    assert.equal(t.reads(),0);
    assert.equal(t.writes(),0);
  }
});
test('real mode cannot read or mutate the virtual account store',()=>{
  const t=load('real');
  assert.throws(()=>t.context.currentAccount(),error=>error.code==='REAL_ACCOUNT_NOT_READY');
  assert.throws(()=>t.context.writeStore({schema:1,accounts:[]}),error=>error.code==='REAL_ACCOUNT_NOT_READY');
  assert.equal(t.reads(),0);
  assert.equal(t.writes(),0);
});
test('local records and role remain local and unchanged',()=>{
  const t=load();
  assert.equal(JSON.stringify(t.context.readStore()),t.saved);
  assert.equal(t.context.currentAccount().role,'admin');
  assert.equal(t.writes(),0);
  assert.equal(Object.isFrozen(t.context.boundary),true);
  assert.throws(()=>t.context.factory.create('supabase'),/Unsupported account mode/);
  assert.throws(()=>t.context.factory.create(),/Unsupported account mode/);
});
test('boundary loads before callers and is included in static allowlists',()=>{
  const html=source('preview.html');
  assert.ok(html.indexOf('src="account-boundary.js"')<html.indexOf('src="app.js"'));
  for(const file of ['serve-admin-preview.py','stage-day11.py'])
    assert.match(source(file),/'account-boundary\.js'/);
  assert.match(source('app.js'),/function enterAccount\(id\)\{WebsiteAccounts\.requireLocal\(\)/);
  assert.doesNotMatch(source('account-boundary.js'),/localStorage|sessionStorage|URLSearchParams|https?:|supabase/i);
});
test('APK remains unavailable and D41 telemetry/sync are not claimed verified',()=>{
  const html=source('index.html');
  assert.doesNotMatch(html,/href="downloads\/[^"]+\.apk"/);
  assert.match(html,/disabled aria-describedby="apk-status"/);
  assert.match(html,/not a claim of live synchronization/);
  assert.match(html,/Uno → ESP32 → Wi-Fi → Supabase/);
  assert.doesNotMatch(html,/Bluetooth monitoring is the intended/);
  assert.doesNotMatch(html,/app is the part that can talk to the incubator/);
});
