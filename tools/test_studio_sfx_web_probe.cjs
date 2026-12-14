'use strict';
// Deterministic QA contract, not a claim of game sound playback.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {requireSignal,requireQuiet}=require('./studio_sfx_web_probe.cjs');
function report({active=true,audible=false}={}){
  return {schema:2,contexts:[{state:active?'running':'suspended',rate:48000}],taps:active?1:0,errors:[],overflow:false,
    samples:Array.from({length:12},(_,i)=>({ms:20*i,peak:audible?.05:0,rms:audible?.01:0,runningTaps:active?1:0}))};
}
test('initial idle may precede browser audio unlock',()=>assert.equal(requireQuiet(report({active:false})).signal_samples,0));
test('real observed silence and signal are distinguished',()=>{
  assert.equal(requireQuiet(report(),{requireActive:true}).observed_samples,12);
  assert.equal(requireSignal(report({audible:true})).signal_samples,12);
  assert.throws(()=>requireSignal(report()),/no sustained/);
  assert.throws(()=>requireQuiet(report({audible:true}),{requireActive:true}),/unexpected destination/);
});
test('no destination or suspended context cannot prove post-action silence',()=>{
  assert.throws(()=>requireQuiet(report({active:false}),{requireActive:true}),/active destination/);
  const r=report();r.contexts[0].state='suspended';
  assert.throws(()=>requireQuiet(r,{requireActive:true}),/active destination/);
  r.contexts[0].state='running';r.taps=0;
  assert.throws(()=>requireQuiet(r,{requireActive:true}),/active destination/);
});
test('partial loss of observation cannot prove motor completion',()=>{
  const r=report();r.samples[4].runningTaps=0;
  assert.throws(()=>requireQuiet(r,{requireActive:true}),/observation interrupted/);
});
test('unobserved nonzero samples, stale schema and invalid clock are rejected',()=>{
  const r=report({audible:true});r.samples[5].runningTaps=0;
  assert.throws(()=>requireSignal(r),/invalid PCM/);
  const old=report();delete old.schema;assert.throws(()=>requireQuiet(old),/insufficient/);
  const duplicate=report();duplicate.samples[4].ms=duplicate.samples[3].ms;
  assert.throws(()=>requireQuiet(duplicate),/invalid PCM/);
  const short=report();short.samples.forEach((s,i)=>s.ms=i);
  assert.throws(()=>requireQuiet(short),/duration/);
});
test('overflow, analyser errors and malformed destination inventory are rejected',()=>{
  const r=report();r.overflow=true;assert.throws(()=>requireQuiet(r),/bounded budget/);
  const fault=report();fault.errors.push('test fault');assert.throws(()=>requireQuiet(fault),/probe errors/);
  const bad=report();bad.taps=65;assert.throws(()=>requireQuiet(bad),/inventory/);
});
