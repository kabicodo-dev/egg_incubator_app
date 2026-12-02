'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const path=require('node:path');

function setup(){
  let now=Date.parse('2026-11-06T07:59:59+08:00'),replacements=0;
  class Clock extends Date {
    constructor(...args){super(...(args.length?args:[now]));}
    static now(){return now;}
  }
  const day={textContent:''},label={textContent:''},clock={textContent:''};
  const progress={style:{},parentElement:{hidden:false}};
  const content={set innerHTML(_){replacements++;}};
  const modal={addEventListener(){},open:false};
  const documentEvents={},windowEvents={};
  let interval,intervalMs;
  const lists={'[data-elapsed-day]':[day],'[data-elapsed-context]':[label],'[data-elapsed-clock]':[clock],'[data-elapsed-progress]':[progress]};
  const document={
    hidden:false,
    querySelector(selector){return selector==='#content'?content:selector==='#modal'?modal:selector==='[data-elapsed-day]'?day:null;},
    querySelectorAll(selector){return lists[selector]||[];},
    addEventListener(name,callback){documentEvents[name]=callback;}
  };
  const window={
    addEventListener(name,callback){windowEvents[name]=callback;},
    setInterval(callback,ms){interval=callback;intervalMs=ms;}
  };
  const context=vm.createContext({Date:Clock,Intl,document,window,location:{hostname:'localhost'}});
  for(const file of ['elapsed-time.js','app.js'])vm.runInContext(fs.readFileSync(path.join(__dirname,file),'utf8'),context);
  vm.runInContext("state.userId='test-only';",context);
  return {day,label,clock,progress,document,documentEvents,windowEvents,interval:()=>interval(),intervalMs:()=>intervalMs,replacements:()=>replacements,setNow:value=>{now=Date.parse(value);}};
}

test('30-second updater advances at boundary without replacing the page',()=>{
  const t=setup();assert.equal(t.intervalMs(),30000);
  t.interval();assert.equal(t.day.textContent,'11');
  t.setNow('2026-11-06T08:00:00+08:00');t.interval();
  assert.equal(t.day.textContent,'12');assert.equal(t.replacements(),0);
  assert.match(t.label.textContent,/Estimated/);
});
test('hidden tab pauses display updates and resume catches up from original Start',()=>{
  const t=setup();t.interval();t.document.hidden=true;
  t.setNow('2026-11-07T08:00:00+08:00');t.interval();
  assert.equal(t.day.textContent,'11');
  t.document.hidden=false;t.documentEvents.visibilitychange();
  assert.equal(t.day.textContent,'13');assert.equal(t.replacements(),0);
});
test('pageshow refreshes; backward clock clears estimate and recovery unhides progress',()=>{
  const t=setup();t.windowEvents.pageshow();assert.equal(t.day.textContent,'11');
  t.setNow('2026-10-25T08:00:00+08:00');t.interval();
  assert.equal(t.day.textContent,'—');assert.equal(t.progress.parentElement.hidden,true);
  t.setNow('2026-11-06T08:00:00+08:00');t.interval();
  assert.equal(t.day.textContent,'12');assert.equal(t.progress.parentElement.hidden,false);
});
