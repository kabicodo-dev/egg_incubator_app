'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const path=require('node:path');
const read=name=>fs.readFileSync(path.join(__dirname,name),'utf8');
const credentials={email:'real@example.com',password:'mock-password',confirm:'mock-password'};
test('landing account actions have scoped narrow-screen wrapping',()=>{
  assert.match(read('preview.html'),/<body class="local-preview-page">/);
  assert.match(read('account-page.css'),/\.landing-nav \.landing-account\s*\{[^}]*flex-wrap:\s*wrap/);
});
function setup({missing=false,result='signedIn',failure=null}={}){
  const views=[],calls=[],events={};let status='signedOut',storageCalls=0,sessionListener;
  const document={querySelector:()=>null,addEventListener(name,fn){events[name]=fn;}};
  const context=vm.createContext({
    // Any accidental storage or network use is an immediate test failure.
    localStorage:{getItem(){storageCalls++;throw Error('No local account reads');},
      setItem(){storageCalls++;throw Error('No local account writes');}},
    fetch(){throw Error('No network');}
  });
  vm.runInContext(read('main-account-page.js')+'\nglobalThis.factory=MainAccountPage;',context);
  const adapter={
    get status(){return status;},
    subscribe(fn){sessionListener=fn;},
    async signIn(input){calls.push(['signIn',input]);if(failure)throw Error(failure);status=result;return result;},
    async signUp(input){calls.push(['signUp',input]);status=result==='verificationRequired'?'signedOut':result;return result;},
    async signOut(){calls.push(['signOut']);status='signedOut';sessionListener();},
    dispose(){calls.push(['dispose']);}
  };
  const controller=context.factory.create({config:missing?null:{mock:true},
    adapterFactory(config){calls.push(['factory',config]);if(!config)throw Error('missing');return adapter;},
    show:value=>views.push(JSON.parse(JSON.stringify(value)))});
  return {controller,calls,views,last:()=>views.at(-1),storageCalls:()=>storageCalls,
    event(value){status=value;sessionListener();},adapter,context,document};
}
test('missing public configuration shows unavailable with no Auth operation or local fallback',async()=>{
  const t=setup({missing:true});t.controller.open('signup');
  assert.equal(t.last().status,'unavailable');
  assert.match(t.last().message,/No sign-in or signup request was sent/);
  await t.controller.submit(credentials);
  assert.deepEqual(t.calls.map(c=>c[0]),['factory']);
  assert.equal(t.storageCalls(),0);
});
test('main login passes only credentials, stops at account readiness and logs out',async()=>{
  const t=setup();t.controller.open();await t.controller.submit({...credentials,role:'admin',batches:['virtual']});
  assert.equal(t.last().status,'signedIn');
  assert.deepEqual(JSON.parse(JSON.stringify(t.calls[1])),['signIn',{
    email:credentials.email,password:credentials.password}]);
  assert.doesNotMatch(JSON.stringify(t.calls),/virtual|admin|batches/);
  await t.controller.logout();assert.equal(t.last().status,'signedOut');
  assert.equal(t.storageCalls(),0);
});
test('signup reports verification pending without claiming sent email or chosen callback',async()=>{
  const t=setup({result:'verificationRequired'});t.controller.open('signup');
  await t.controller.submit(credentials);
  assert.equal(t.last().status,'signedOut');
  assert.match(t.last().message,/If you receive a verification email/);
  assert.match(t.last().message,/have not been configured or verified/);
  assert.deepEqual(Object.keys(t.calls[1][1]).sort(),['email','password']);
});
test('signup validates confirmation and safe adapter error is visible',async()=>{
  const t=setup({failure:'Account service unavailable.'});t.controller.open('signup');
  await t.controller.submit({...credentials,confirm:'different'});
  assert.match(t.last().message,/passwords do not match/);
  assert.equal(t.calls.length,1);
  t.controller.open('login');await t.controller.submit(credentials);
  assert.match(t.last().message,/Account service unavailable/);
  assert.equal(t.last().busy,false);
});
test('closing account dialog does not reopen on a late request or event',async()=>{
  const t=setup();let finish;
  t.adapter.signIn=()=>new Promise(resolve=>{finish=resolve;});
  t.controller.open();const request=t.controller.submit(credentials);
  t.controller.close();const count=t.views.length;
  t.event('signedIn');finish('signedIn');await request;
  assert.equal(t.views.length,count);
  t.controller.open();assert.equal(t.last().status,'signedIn');
});
test('main and preview have disjoint Auth scripts and no main simulator routes',()=>{
  const main=read('index.html'),preview=read('preview.html'),page=read('main-account-page.js');
  assert.doesNotMatch(main,/preview\.html|local simulator|local admin|administrator setup/i);
  for(const file of ['app.js','account.js','admin-config.js','admin-demo.js','account-boundary.js']){
    assert.doesNotMatch(main,new RegExp(`src="${file.replaceAll('.','\\.')}"`));
    assert.match(preview,new RegExp(`src="${file.replaceAll('.','\\.')}"`));
  }
  for(const file of ['real-account-auth.js','main-account-page.js','public-config.js','vendor/supabase-2.120.0.js']){
    assert.match(main,new RegExp(`src="${file.replaceAll('.','\\.')}"`));
    assert.doesNotMatch(preview,new RegExp(`src="${file.replaceAll('.','\\.')}"`));
  }
  assert.doesNotMatch(main,/data-auth=|data-page=|id="app"/);
  assert.match(main,/data-real-auth="admin">Admin sign in/);
  assert.doesNotMatch(page,/\b(localStorage|sessionStorage|AdminDemo|enterAccount|navigate|STORE_KEY)\b/);
  assert.match(page,/RealWorkspace\.create/);
  assert.match(preview,/Local simulator preview/);
  assert.match(preview,/href="index.html"/);
  assert.match(preview,/connect-src 'none'/);
  assert.match(read('app.js'),/STORE_KEY='smarthatch\.virtual\.accounts\.v1'/);
});
test('real workspace navigation and fields retain narrow-panel wrapping guards',()=>{
  const css=read('account-page.css');
  assert.match(css,/\.real-account-panel nav\s*\{[^}]*flex-wrap:\s*wrap/);
  assert.match(css,/\.real-account-panel fieldset\s*\{[^}]*min-inline-size:\s*0/);
  assert.match(css,/\.real-account-panel\s*\{[^}]*overflow-wrap:\s*anywhere/);
  assert.match(css,/\.real-account-panel input\s*\{[^}]*max-width:\s*100%/);
});
test('all main/preview resources are explicit and default config is unavailable',()=>{
  for(const file of ['index.html','preview.html','public-config.js','main-account-page.js','account-page.css']){
    for(const script of ['serve-admin-preview.py','stage-day11.py'])
      assert.ok(read(script).includes(`'${file}'`));
  }
  assert.match(read('public-config.js'),/const REAL_ACCOUNT_CONFIG=null;/);
  assert.doesNotMatch(read('public-config.js'),/https:\/\/|sb_publishable_|eyJ/);
  assert.doesNotMatch(read('main-account-page.js'),/emailRedirectTo|resetPasswordForEmail|exchangeCodeForSession|location\.hash|location\.search/);
  assert.match(read('main-account-page.js'),/const PROJECT_REF='suopuhgtwyqkpupzvdng'/);
  assert.match(read('index.html'),/data-real-auth="admin">Admin sign in/);
  assert.doesNotMatch(read('main-account-page.js'),/expectedProjectRef:config/);
  assert.match(read('main-account-page.js'),/visibilitychange/);
  assert.match(read('main-account-page.js'),/pageshow/);
});
test('default release list excludes local account/admin source; historical test opt-in is explicit',()=>{
  const stage=read('stage-day11.py'),main=stage.match(/MAIN_FILES = \[([\s\S]*?)\]/)[1];
  for(const file of ['preview.html','app.js','account.js','admin-demo.js','admin-config.js','account-boundary.js'])
    assert.ok(!main.includes(`'${file}'`));
  for(const file of ['main-account-page.js','real-account-auth.js','real-workspace.js'])
    assert.ok(main.includes(`'${file}'`));
  assert.match(stage,/SMARTHATCH_INCLUDE_TEST_PREVIEW/);
});
test('actual same-client DOM login reads the shared workspace without simulator fallback',async()=>{
  let html='',requests=0,providerCalls=0;
  const events={},closeListeners={};
  const dialog={open:false,setAttribute(){},showModal(){this.open=true;},
    close(){this.open=false;closeListeners.close?.();},
    addEventListener(name,fn){closeListeners[name]=fn;}};
  const body={set innerHTML(value){html=value;}};
  const document={
    querySelector(selector){return selector==='#modal'?dialog:body;},
    querySelectorAll(){return [];},
    addEventListener(name,fn){events[name]=fn;}
  };
  const auth={onAuthStateChange(){return {data:{subscription:{unsubscribe(){}}}};},
    async signInWithPassword(){requests++;return {data:{session:{
      expires_at:Math.floor(Date.now()/1000)+3600,
       user:{id:'00000000-0000-0000-0000-000000000001',email:'real@example.com',email_confirmed_at:'confirmed',is_anonymous:false}}}};},
    async signOut(){return {};}
  };
  const context=vm.createContext({URL,atob,Date,document,window:{addEventListener(){}},
    supabase:{createClient(){providerCalls++;return {auth,rpc:async name=>({data:name==='shared_get_workspace'
      ?JSON.parse(fs.readFileSync(path.join(__dirname,'../../test/fixtures/shared_workspace_v1.json'),'utf8'))
      :{notifications:[]}})};}},
    FormData:class{get(name){return credentials[name];}},
    localStorage:{getItem(){throw Error('Local read');},setItem(){throw Error('Local write');}},
    fetch(){throw Error('Network forbidden');}
  });
  vm.runInContext(read('real-account-auth.js')+'\n'+read('real-workspace.js')+'\n'+read('workspace-contract.js')+'\n'+read('public-config.js')+'\n'+read('main-account-page.js'),context);
  const click=attrs=>events.click({target:{closest:()=>({
    hasAttribute:name=>Object.hasOwn(attrs,name),dataset:{realAuth:attrs['data-real-auth']}
  })}});
  click({'data-real-auth':'login'});
  assert.match(html,/Account access unavailable/);assert.equal(providerCalls,0);
  // Separate context is required: config is source-loaded once, never a local-store toggle.
  const configured=vm.createContext({...context,
     REAL_ACCOUNT_CONFIG:{url:'https://suopuhgtwyqkpupzvdng.supabase.co',
       publicKey:'sb_publishable_mock',expectedProjectRef:'ignored-caller-value'}});
  vm.runInContext(read('real-account-auth.js')+'\n'+read('real-workspace.js')+'\n'+read('workspace-contract.js')+'\n'+read('main-account-page.js'),configured);
  click({'data-real-auth':'login'});assert.match(html,/id="real-auth-form"/);
  events.submit({target:{id:'real-auth-form'},preventDefault(){}});
  // Allow the mocked async Auth/controller pipeline to settle; no timers/network.
  await new Promise(resolve=>setImmediate(resolve));
  assert.equal(requests,1);assert.equal(providerCalls,1);
  assert.match(html,/Home/);assert.match(html,/9007199254740993/);
  assert.match(html,/Administration/);
  assert.doesNotMatch(html,/data-page=|data-auth=|admin-setup|36\.3|Chicken incubation/);
  click({'data-auth':'admin-setup'});
  assert.doesNotMatch(html,/admin-setup|Create administrator account/);
});
test('preview reads the original local account/batch namespace without mutation or conversion',()=>{
  const saved=JSON.stringify({schema:1,accounts:[{
    id:'existing-local',name:'Local Farmer',email:'local@example.com',hash:'existing-verifier',
    role:'admin',batches:[{id:'original-virtual',type:'quail',eggs:8,hatched:3,
      status:'Completed',start:'2026-01-01'}]}]});
  let writes=0;
  const modal={addEventListener(){}};
  const context=vm.createContext({
    document:{querySelector(selector){return selector==='#modal'?modal:{};},
      addEventListener(){},querySelectorAll(){return [];}},
    window:{addEventListener(){},setInterval(){}},location:{hostname:'localhost'},
    localStorage:{getItem(key){assert.equal(key,'smarthatch.virtual.accounts.v1');return saved;},
      setItem(){writes++;throw Error('Must not rewrite preserved records');}},
    fetch(){throw Error('No network');}
  });
  for(const file of ['account-boundary.js','app.js','account.js'])
    vm.runInContext(read(file),context);
  vm.runInContext("state.userId='existing-local';globalThis.historyUnderTest=legacyHistory();globalThis.savedUnderTest=JSON.stringify(readStore());",context);
  assert.equal(context.savedUnderTest,saved);
  assert.match(context.historyUnderTest,/original-virtual/);
  assert.match(context.historyUnderTest,/Virtual record/);
  assert.match(context.historyUnderTest,/Hatched: 3/);
  assert.equal(writes,0);
});
test('same-account Admin notification review requires fresh context and explicit count confirmation',async()=>{
  const w=JSON.parse(fs.readFileSync(path.join(__dirname,'../../test/fixtures/shared_workspace_v1.json'),'utf8'));
  const resultId='00000000-0000-0000-0000-000000000002',noticeId='00000000-0000-0000-0000-000000000003';
  const session=w.sessions[0];
  session.capabilities.can_review_result=true;session.capabilities.can_submit_result=false;
  session.results=[{id:resultId,session_id:session.id,submitted_by:'monitor',eggs_hatched:5,
    submitted_at:'2026-12-05T00:00:00Z',status:'pending_owner_confirmation'}];
  let html='',approved=false,allowConfirm=false;const events={},dialogEvents={},calls=[],confirms=[];
  const dialog={open:false,setAttribute(){},showModal(){this.open=true;},
    close(){this.open=false;dialogEvents.close?.();},addEventListener(name,fn){dialogEvents[name]=fn;}};
  const document={querySelector:s=>s==='#modal'?dialog:{set innerHTML(v){html=v;}},
    querySelectorAll:()=>[],addEventListener(name,fn){events[name]=fn;}};
  const context=vm.createContext({URL,atob,Date,document,window:{addEventListener(){}},
    REAL_ACCOUNT_CONFIG:{url:'https://suopuhgtwyqkpupzvdng.supabase.co',publicKey:'sb_publishable_mock'},
    confirm(message){confirms.push(message);return allowConfirm;},
    FormData:class{get(name){return credentials[name];}},
    fetch(){throw Error('No network');},
    localStorage:{getItem(){throw Error('No simulator read');},setItem(){throw Error('No simulator write');}},
    supabase:{createClient:()=>({auth:{
      onAuthStateChange(){return {data:{subscription:{unsubscribe(){}}}};},
      async signInWithPassword(){return {data:{session:{expires_at:Math.floor(Date.now()/1000)+3600,
        user:{id:w.account.user_id,email:'owner@example.invalid',email_confirmed_at:'confirmed',is_anonymous:false}}}};},
      async signOut(){return {};}
    },async rpc(name,args){
      calls.push([name,args]);
      if(name==='shared_get_workspace')return {data:structuredClone(w)};
      if(name==='shared_list_notifications')return {data:{notifications:[{id:noticeId,session_id:session.id,
        type:'result_pending',payload:{result_id:resultId},action_state:approved?'actioned':'unread'}]}};
      if(name==='shared_get_session'){assert.equal(args.p_session_id,'9007199254740993');return {data:{api_version:1,session:structuredClone(session)}};}
      if(name==='shared_list_access')return {data:{session_id:session.id,is_owner:true,members:[]}};
      if(name==='shared_list_access_history')return {data:{api_version:1,session_id:session.id,events:[{
        id:'-9223372036854775808',session_id:session.id,actor_user_id:w.account.user_id,
        target_user_id:null,action:'invite',created_at:'2026-12-05T00:00:00+00:00'
      }]}};
      if(name==='shared_review_result'){
        approved=true;session.status='Completed';session.capabilities.can_review_result=false;
        Object.assign(session.results[0],{status:'approved',reviewed_by:w.account.user_id,reviewed_at:'2026-12-05T01:00:00Z'});
        return {data:{status:'approved'}};
      }
      throw Error('Unexpected RPC '+name);
    }})}
  });
  vm.runInContext(['real-account-auth.js','real-workspace.js','workspace-contract.js','main-account-page.js'].map(read).join('\n'),context);
  const click=attrs=>events.click({target:{closest:()=>({hasAttribute:n=>Object.hasOwn(attrs,n),
    dataset:Object.fromEntries(Object.entries(attrs).map(([k,v])=>[k.slice(5).replace(/-([a-z])/g,(_,c)=>c.toUpperCase()),v]))})}});
  const settle=()=>new Promise(resolve=>setImmediate(resolve));
  click({'data-real-auth':'admin'});assert.match(html,/Admin sign in/);
  events.submit({target:{id:'real-auth-form'},preventDefault(){}});await settle();
  assert.match(html,/>Administration</);assert.match(html,/data-workspace-page="history"/);
  click({'data-workspace-page':'notifications'});await settle();
  assert.match(html,/Unread notification/);assert.match(html,/data-open-notification/);
  click({'data-open-notification':noticeId,'data-approve':'true'});await settle();
  assert.match(html,/Selected result for owner review/);assert.match(html,/Hatched: 5 of 8/);
  assert.match(html,/Owner access history/);assert.match(html,/Your current account/);
  click({'data-access-history-refresh':''});await settle();
  assert.equal(calls.filter(c=>c[0]==='shared_list_access_history').length,2);
  assert.equal(calls.filter(c=>c[0]==='shared_review_result').length,0);
  click({'data-review-result':resultId,'data-approve':'true','data-count':'5'});await settle();
  assert.equal(approved,false);assert.match(confirms.at(-1),/5 hatched eggs/);
  allowConfirm=true;click({'data-review-result':resultId,'data-approve':'true','data-count':'5'});await settle();
  assert.equal(calls.filter(c=>c[0]==='shared_review_result').length,1);
  assert.match(html,/Saved change confirmed/);assert.match(html,/Completed/);
  click({'data-real-close':''});assert.equal(html,'');assert.equal(dialog.open,false);
  click({'data-enter':''});await settle();
  assert.match(html,/>Home</);assert.doesNotMatch(html,/Selected result for owner review/);
});
