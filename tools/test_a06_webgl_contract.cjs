'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {REQUIRED,verifyEntry}=require('./a06_webgl_contract.cjs');
const fixture={role:'transport_heli',candidate:true,same_selector:true,lod:13,stage:0,factions:8,damage_states:5,faction:0,meshes:109,triangles:4800,transparent:0,actions:[...REQUIRED],livery_size:[128,48],near:.5,far:24,depth_ok:true,inside_frame:true,model_holder:[.2,0,1,1]};
test('accepts all three actual contract shapes',()=>{
  for(const lod of [6,8,13])assert.doesNotThrow(()=>verifyEntry({...fixture,lod,triangles:{6:2500,8:3600,13:5500}[lod],livery_size:lod===6?[]:[128,48]},lod));
});
const mutations=[{candidate:false},{same_selector:false},{transparent:1},{actions:[...REQUIRED.slice(0,-1),'attack']},{actions:[...REQUIRED.slice(0,-1),REQUIRED[0]]},{livery_size:[1,1]},{inside_frame:false},{depth_ok:false},{triangles:5801},{factions:7},{model_holder:[0,0,2,1]},{model_holder:[0,0,0,1]},{faction:-1},{stage:4}];
for(const [i,mutation] of mutations.entries())test('rejects invalid receipt '+i,()=>assert.throws(()=>verifyEntry({...fixture,...mutation})));

test('keeps both tactical ceilings while permitting premium V1.2 geometry',()=>{
  for(const [lod,limit] of [[6,2700],[8,3800],[13,5800]]){
    const base={...fixture,lod,livery_size:lod===6?[]:[128,48]};
    assert.doesNotThrow(()=>verifyEntry({...base,triangles:limit},lod));
    assert.throws(()=>verifyEntry({...base,triangles:limit+1},lod));
  }
});
