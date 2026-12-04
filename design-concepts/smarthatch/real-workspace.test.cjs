'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm'),path=require('node:path');
const source=fs.readFileSync(path.join(__dirname,'real-workspace.js'),'utf8');
function setup(port){
  let revision=1,status='signedIn',listener;const views=[];
  const context=vm.createContext({localStorage:{getItem(){throw Error('read');},setItem(){throw Error('write');}}});
  vm.runInContext(source+'\nglobalThis.factory=RealWorkspace;',context);
  const auth={get status(){return status;},get accountRevision(){return revision;},subscribe(fn){listener=fn;return ()=>{};}};
  const controller=context.factory.create({auth,port,show:v=>views.push(v)});
  return {controller,views,last:()=>views.at(-1),factory:context.factory,swap(){revision++;listener();},logout(){status='signedOut';listener();}};
}
test('missing contract stays unavailable, never substitutes records',async()=>{
  const t=setup();await t.controller.open();assert.equal(t.last().state,'unavailable');assert.equal(t.last().data,null);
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
