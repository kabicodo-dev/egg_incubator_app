'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const path=require('node:path');
const context=vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(__dirname,'elapsed-time.js'),'utf8')+'\nglobalThis.calculator=IncubationElapsed;',context);
const calculate=context.calculator.calculate;
const start='2026-10-26T08:00:00+08:00';
const startMs=Date.parse(start),day=86400000;

test('Day 1 at original Start with zero elapsed progress',()=>{
  const value=calculate(start,startMs,21);assert.equal(value.day,1);assert.equal(value.progressPercent,0);
});
test('day advances only after a completed 24-hour period',()=>{
  assert.equal(calculate(start,startMs+day-1).day,1);
  assert.equal(calculate(start,startMs+day).day,2);
  assert.equal(calculate(start,startMs+2*day).day,3);
});
test('calendar midnight does not advance an 8AM-start day',()=>{
  assert.equal(calculate(start,Date.parse('2026-10-27T00:00:00+08:00')).day,1);
});
test('reported batch changes from Day 11 to Day 12 at 8AM PHT on November 6',()=>{
  assert.equal(calculate(start,Date.parse('2026-11-06T07:59:59+08:00')).day,11);
  assert.equal(calculate(start,Date.parse('2026-11-06T08:00:00+08:00')).day,12);
});
test('explicit timezone offsets describe the same elapsed instant',()=>{
  const now=Date.parse('2026-10-27T00:00:00Z');
  assert.equal(calculate(start,now).day,calculate('2026-10-26T00:00:00Z',now).day);
});
test('reopening later derives from original Start, not app-open time',()=>{
  assert.equal(calculate(start,startMs+5*day).day,6);
  assert.equal(calculate(start,startMs+12*day).day,13);
});
test('day remains uncapped after target duration; only the visual bar is bounded',()=>{
  const value=calculate(start,startMs+28*day,21);
  assert.equal(value.day,29);assert.equal(value.progressPercent,100);
  assert.equal('completed' in value,false);assert.equal('stop' in value,false);
});
test('clock before Start returns unavailable, never invented Day 1',()=>{
  assert.equal(calculate(start,startMs-1).day,null);
  assert.equal(calculate(start,startMs-1).reason,'clock-before-start');
});
test('missing, invalid and timezone-free Start return unavailable',()=>{
  for(const value of [null,undefined,'','not-a-date','2026-10-26T08:00:00','2026-02-30T08:00:00Z'])assert.equal(calculate(value,startMs).day,null);
});
test('invalid clock values are not accepted',()=>{
  for(const now of [NaN,Infinity,null,'2026-11-06',9e15])assert.equal(calculate(start,now).day,null);
});
test('invalid target hides progress without changing elapsed day',()=>{
  const value=calculate(start,startMs+day,0);
  assert.equal(value.day,2);assert.equal(value.progressPercent,null);
});
test('module contains no persistence, networking or controller operations',()=>{
  const source=fs.readFileSync(path.join(__dirname,'elapsed-time.js'),'utf8');
  assert.doesNotMatch(source,/\b(fetch|XMLHttpRequest|WebSocket|localStorage|sessionStorage|supabase|bluetooth|serial)\s*[.(]/);
});
