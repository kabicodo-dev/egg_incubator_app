'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const path=require('node:path');

function setup(){
  let account={id:'test-only',role:'admin'},html='',page='home',feedback=null;
  const context=vm.createContext({
    escapeHtml:value=>String(value).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),
    button:(label,target)=>`<button data-page="${target}">${label}</button>`,
    notice:(title,message)=>`<aside>${title}: ${message}</aside>`,
    currentAccount:()=>account, state:{feedback:null},
    modal:{open:false,close(){this.open=false;}},
    showModal:value=>{html=value;},
    setFeedback:(title,message)=>{feedback={title,message};},
    navigate:value=>{page=value;}, render:()=>{},
  });
  const source=fs.readFileSync(path.join(__dirname,'admin-demo.js'),'utf8');
  vm.runInContext(source+'\nglobalThis.demoUnderTest=AdminDemo;',context);
  const demo=context.demoUnderTest;
  const click=(key,value)=>demo.handleClick({hasAttribute:k=>k===key,dataset:{adminFarmer:value,adminConfirm:value}});
  return {demo,click,html:()=>html,page:()=>page,feedback:()=>feedback,logout:()=>{account=null;demo.reset();}};
}

test('farmer role renders no administration screens',()=>{
  const t=setup();
  t.demo.applyRole('farmer');
  assert.equal(t.demo.isAdmin(),false);
  for(const page of ['admin-tools','admin-farmers','admin-farmer','admin-assign','admin-activity'])
    assert.equal(t.demo.pages[page](),'');
});
test('administrator role opens the farmer table directly',()=>{
  const t=setup();
  t.demo.applyRole('admin');
  const html=t.demo.pages['admin-tools']();
  assert.equal(t.demo.isAdmin(),true);
  assert.match(html,/<table class="management-table">/);
  assert.match(html,/Maria Santos/);
  assert.match(html,/Juan Dela Cruz/);
  assert.match(html,/Liza Mendoza/);
  assert.match(html,/View details/);
  assert.doesNotMatch(html,/What would you like to do/);
});
test('role is derived from the account, never from a client toggle',()=>{
  const source=fs.readFileSync(path.join(__dirname,'admin-demo.js'),'utf8');
  const app=fs.readFileSync(path.join(__dirname,'app.js'),'utf8');
  assert.doesNotMatch(source,/data-demo-role|setRole\(/);
  assert.match(app,/AdminDemo\.applyRole\(account\.role==='admin'\?'admin':'farmer'\)/);
  assert.doesNotMatch(app,/AdminDemo\.toolbar\(/);
});
test('no demo scaffolding wording remains in the shipped screens',()=>{
  const files=['admin-demo.js','app.js','account.js','index.html'];
  const banned=/\b(demo|DEMO|Demo|fictional|Fictional|sample farmer|Sample Farmer|in preview|in demo|preview session)\b/;
  for(const file of files){
    // Asset filenames are not user-visible copy.
    const text=fs.readFileSync(path.join(__dirname,file),'utf8')
      .replace(/admin-demo\.(js|css)/g,'')
      .replace(/data-admin-/g,'');
    assert.doesNotMatch(text,banned,`${file} still contains demo wording`);
  }
});
test('sidebar has no preview note and offers log out',()=>{
  const html=fs.readFileSync(path.join(__dirname,'index.html'),'utf8');
  const app=fs.readFileSync(path.join(__dirname,'app.js'),'utf8');
  const css=fs.readFileSync(path.join(__dirname,'admin-demo.css'),'utf8');
  assert.doesNotMatch(html,/website-sidebar-note/);
  assert.match(app,/data-logout aria-label="Log out"/);
  assert.match(css,/\.website-sidebar \{[^}]*overflow: hidden/);
});
test('unknown or ineligible accounts cannot be assigned',()=>{
  const t=setup();t.demo.applyRole('admin');
  t.demo.handleSubmit({id:'admin-assignment'},new Map([['farmer','member-unknown']]));
  assert.equal(t.html(),'');
  assert.match(t.demo.pages['admin-assign'](),/Not assigned/);
});
test('assignment requires review, then commits and preserves the record',()=>{
  const t=setup();t.demo.applyRole('admin');
  t.demo.handleSubmit({id:'admin-assignment'},new Map([['farmer','member-maria']]));
  assert.match(t.html(),/Assign Chicken Batch 01\?/);
  assert.match(t.demo.pages['admin-assign'](),/Not assigned/);
  t.click('data-admin-confirm','member-maria');
  assert.match(t.demo.pages['admin-assign'](),/Maria Santos/);
  assert.match(t.demo.pages['admin-assign'](),/Chicken Batch 01/);
  assert.match(t.feedback().title,/Record assigned/);
});
test('a second farmer cannot take an already assigned record',()=>{
  const t=setup();t.demo.applyRole('admin');
  t.click('data-admin-confirm','member-maria');
  t.click('data-admin-confirm','member-juan');
  assert.doesNotMatch(t.demo.pages['admin-assign'](),/Juan Dela Cruz/);
});
test('removal clears access, keeps the record and logs the change',()=>{
  const t=setup();t.demo.applyRole('admin');
  t.click('data-admin-confirm','member-maria');
  t.click('data-admin-confirm','remove');
  assert.match(t.demo.pages['admin-assign'](),/Not assigned/);
  assert.match(t.demo.pages['admin-assign'](),/Chicken Batch 01/);
  const log=t.demo.pages['admin-activity']();
  assert.match(log,/Record access removed/);
  assert.match(log,/record was preserved/);
  assert.match(log,/Record access assigned/);
});
test('farmer role cannot commit or read the access log',()=>{
  const t=setup();
  t.demo.applyRole('farmer');
  assert.equal(t.demo.handleClick({hasAttribute:k=>k==='data-admin-confirm',dataset:{adminConfirm:'member-maria'}}),true);
  assert.equal(t.demo.pages['admin-assign'](),'');
  t.demo.applyRole('admin');
  assert.match(t.demo.pages['admin-activity'](),/No access changes yet/);
  t.logout();
  t.demo.applyRole('admin');
  assert.match(t.demo.pages['admin-activity'](),/No access changes yet/);
});
test('search and email-status filters narrow the table and can be cleared',()=>{
  const t=setup();t.demo.applyRole('admin');
  t.demo.handleSubmit({id:'admin-farmer-search'},new Map([['verification','verified']]));
  assert.match(t.demo.pages['admin-tools'](),/4 of 4 farmers shown/);
  t.demo.handleSubmit({id:'admin-farmer-search'},new Map([['verification','pending']]));
  assert.match(t.demo.pages['admin-tools'](),/No matching farmers/);
  t.demo.handleSubmit({id:'admin-farmer-search'},new Map([['search','maria'],['verification','all']]));
  assert.match(t.demo.pages['admin-tools'](),/1 of 4 farmers shown/);
  t.click('data-admin-clear','');
  assert.match(t.demo.pages['admin-tools'](),/4 of 4 farmers shown/);
});
test('search input is escaped',()=>{
  const t=setup();t.demo.applyRole('admin');
  t.demo.handleSubmit({id:'admin-farmer-search'},new Map([['search','<img onerror=alert(1)>']]));
  const html=t.demo.pages['admin-tools']();
  assert.match(html,/&lt;img/);
  assert.doesNotMatch(html,/<img onerror/);
});
test('farmer details show one account and offer assignment',()=>{
  const t=setup();t.demo.applyRole('admin');
  t.click('data-admin-farmer','member-liza');
  const html=t.demo.pages['admin-farmer']();
  assert.match(html,/Liza Mendoza/);
  assert.match(html,/liza\.mendoza@example\.com/);
  assert.match(html,/class="button primary" data-page="admin-assign"/);
  assert.doesNotMatch(html,/data-admin-farmer=/);
});
test('administration module performs no storage, network or hardware access',()=>{
  const source=fs.readFileSync(path.join(__dirname,'admin-demo.js'),'utf8');
  assert.doesNotMatch(source,/\b(fetch|XMLHttpRequest|WebSocket|localStorage|sessionStorage|supabase|bluetooth|serial)\s*[.(]/);
});
test('Poppins is declared locally and headings do not fall back',()=>{
  const html=fs.readFileSync(path.join(__dirname,'index.html'),'utf8');
  const fonts=fs.readFileSync(path.join(__dirname,'fonts.css'),'utf8');
  assert.match(html,/<link rel="stylesheet" href="fonts\.css">\s*<link rel="stylesheet" href="style\.css">/);
  assert.equal((fonts.match(/@font-face/g)||[]).length,4);
  assert.match(fonts,/h1,\s*h2,\s*h3,\s*h4[\s\S]*font-family: Poppins, sans-serif;/);
  assert.match(fonts,/#modal h2/);
  assert.doesNotMatch(fonts,/Manrope/);
});
test('sidebar never closes and titles stay orange',()=>{
  const html=fs.readFileSync(path.join(__dirname,'index.html'),'utf8');
  const source=fs.readFileSync(path.join(__dirname,'app.js'),'utf8');
  const css=fs.readFileSync(path.join(__dirname,'admin-demo.css'),'utf8');
  assert.doesNotMatch(html,/data-website-(menu|close)/);
  assert.doesNotMatch(source,/closeWebsiteMenu|website-menu-open/);
  assert.doesNotMatch(css,/translateX\(-100%\)/);
  assert.match(css,/adoption-topbar h1[^}]+color: var\(--title-orange\)/);
});
test('admin sign-in offers email and password, not a role toggle',()=>{
  const html=fs.readFileSync(path.join(__dirname,'account.js'),'utf8');
  assert.match(html,/mode==='admin'/);
  assert.match(html,/Administrator sign in/);
  assert.match(html,/data-auth="admin-setup"/);
  assert.match(html,/does not have administrator access/);
  assert.match(html,/An administrator account already exists in this browser/);
  assert.doesNotMatch(html,/Browser-only demo/);
});
test('admin name and email are configurable, never the password',()=>{
  const config=fs.readFileSync(path.join(__dirname,'admin-config.js'),'utf8');
  const account=fs.readFileSync(path.join(__dirname,'account.js'),'utf8');
  const html=fs.readFileSync(path.join(__dirname,'index.html'),'utf8');
  assert.match(config,/name:\s*''/);
  assert.match(config,/email:\s*''/);
  assert.doesNotMatch(config,/password\s*[:=]/i);
  assert.match(html,/src="admin-config\.js"/);
  assert.match(account,/value="\$\{escapeHtml\(defaults\.email\)\}"/);
  assert.match(account,/value="\$\{escapeHtml\(defaults\.name\)\}"/);
  assert.doesNotMatch(account,/ADMIN_ACCESS\.password/);
});
test('configured defaults prefill the setup form and are escaped',()=>{
  const load=adminAccess=>{
    let html='';
    const context=vm.createContext({
      showModal:value=>{html=value;},modal:{classList:{add(){}},scrollTop:0},
      escapeHtml:value=>String(value).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),
      ADMIN_ACCESS:adminAccess,
      STORE_KEY:'test.store',
      localStorage:{getItem:()=>null,setItem(){}},
    });
    vm.runInContext(fs.readFileSync(path.join(__dirname,'account.js'),'utf8'),context);
    context.authDialog('admin-setup');
    return html;
  };
  const configured=load(Object.freeze({name:'Alex Rivera',email:'alex.rivera@example.com'}));
  assert.match(configured,/value="Alex Rivera"/);
  assert.match(configured,/value="alex\.rivera@example\.com"/);
  const blank=load(undefined);
  assert.match(blank,/id="auth-email"[^>]*value=""/);
  const escaped=load(Object.freeze({name:'A <b>',email:'x"@example.com'}));
  assert.match(escaped,/value="A &lt;b&gt;"/);
  assert.doesNotMatch(escaped,/<b>/);
});
