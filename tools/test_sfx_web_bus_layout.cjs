'use strict';
// Execute only the Bus class from the exact archived Godot 4.3 JS, using
// a simulated node graph. This proves routing, not audible browser output.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const file=process.argv[2];assert(file,'usage: test_sfx_web_bus_layout.cjs index.js');
const js=fs.readFileSync(file,'utf8'),prefix='Bus:class Bus{',suffix='},sampleFinishedCallback:';
const start=js.indexOf(prefix),end=js.indexOf(suffix,start);assert(start>=0&&end>start,'exact Godot bus class unavailable');
const code=js.slice(start+4,end+1);
function create(){
  class Node{constructor(){this.connections=new Set();this.gain={value:1};}connect(node){this.connections.add(node);return node;}disconnect(){this.connections.clear();}}
  const destination=new Node(),GodotAudio={buses:[],ctx:{destination,createGain:()=>new Node()}};
  GodotAudio.Bus=vm.runInNewContext('('+code+')',{GodotAudio});
  function reaches(node,target,seen=new Set()){if(node===target)return true;if(seen.has(node))return false;seen.add(node);return [...node.connections].some(n=>reaches(n,target,seen));}
  const B=GodotAudio.Bus;B.setCount(1);const master=B.getBus(0);
  return {B,master,destination,reaches};
}
{
  const {B,master,destination,reaches}=create();B.addAt(-1);B.getBus(1).setSend(B.getBus(0));B.addAt(-1);B.getBus(2).setSend(B.getBus(0));
  assert.notEqual(B.getBus(0),master,'legacy append must reproduce reordered Master');
  assert.equal(reaches(master.getOutputNode(),destination),false,'legacy route must reproduce disconnected Master');
  console.log('PASS exact legacy engine reproduces reordered and disconnected Master');
}
{
  const {B,master,destination,reaches}=create();B.setCount(2);const fx=B.getBus(1);fx.setSend(B.getBus(0));B.setCount(3);const ambience=B.getBus(2);ambience.setSend(B.getBus(0));
  assert.equal(B.getBus(0),master);assert.equal(B.getBus(1),fx);assert.equal(B.getBus(2),ambience);
  assert(reaches(master.getOutputNode(),destination));assert(reaches(fx.getOutputNode(),destination));assert(reaches(ambience.getOutputNode(),destination));
  fx.mute(true);assert.equal(fx.getOutputNode().gain.value,0);assert.equal(master.getOutputNode().gain.value,1);assert.equal(ambience.getOutputNode().gain.value,1);
  console.log('PASS count growth preserves exact engine Master/SFX/ambience routes and mute isolation');
}
