'use strict';
// Executes the Bus class from the actual Godot 4.3 export using a simulated
// gain-node graph. Native array operations follow audio_server.cpp 4.3-stable.
// This is an exact-engine JS contract, NOT a browser audio or GDScript run.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const crypto=require('node:crypto');
const file=process.argv[2];assert(file,'usage: test_sfx_combined_web_bus_order.cjs index.js [SfxMixerV1.gd]');
const js=fs.readFileSync(file,'utf8');
const prefix='Bus:class Bus{',suffix='},sampleFinishedCallback:';
const start=js.indexOf(prefix),end=js.indexOf(suffix,start);
assert(start>=0&&end>start,'exact Godot bus class unavailable');
const code=js.slice(start+4,end+1);
const sha=s=>crypto.createHash('sha256').update(s).digest('hex');
const Master='Master',parent='TarvokaMaster',fx='TarvokaSFX',amb='TarvokaAmbience';
const children=[fx,amb],music='TarvokaMusic',ui='TarvokaEffects',foreign='Foreign';
const layoutNames=[parent,fx,amb,music,ui,foreign];
function create(order){
  class Node{constructor(){this.connections=new Set();this.gain={value:1};}connect(n){this.connections.add(n);return n;}disconnect(){this.connections.clear();}}
  const destination=new Node(),GodotAudio={buses:[],ctx:{destination,createGain:()=>new Node()},db_to_linear:x=>10**(x/20),linear_to_db:x=>20*Math.log10(x)};
  GodotAudio.Bus=vm.runInNewContext('('+code+')',{GodotAudio});
  const B=GodotAudio.Bus; B.setCount(order.length);
  const byName=new Map(order.map((name,i)=>[name,B.getBus(i)]));
  const nameOf=new Map([...byName].map(([name,bus])=>[bus,name]));
  const master=byName.get(Master);
  const names=()=>Array.from(GodotAudio.buses,b=>nameOf.get(b));
  const send=(from,to)=>byName.get(from).setSend(byName.get(to));
  function gain(node,seen=new Set()){
    if(node===destination)return 1;
    assert(!seen.has(node),'audio graph cycle');
    const next=new Set(seen);next.add(node);
    return node.gain.value*[...node.connections].reduce((s,n)=>s+gain(n,next),0);
  }
  return {B,byName,master,names,send,gain:name=>gain(byName.get(name).getInputNode())};
}
function moveNative(a,from,to){
  assert(from>=1&&from<a.length&&to>=1&&to<=a.length);
  if(from===to)return;
  const [bus]=a.splice(from,1);
  a.splice(to<from?to:to-1,0,bus);
}
function corrected(a,web){
  if(children.every(name=>a.indexOf(name)>a.indexOf(parent)))return 0;
  let moves=0;
  for(const name of children){
    const from=a.indexOf(name),to=a.length;
    if(from<to-1){
      moveNative(a,from,to);web.B.move(from,to);moves++;
      assert.deepEqual(web.names(),a,'native and Web index disagreement');
    }
  }
  return moves;
}
function* permutations(items){
  if(!items.length){yield [];return;}
  for(let i=0;i<items.length;i++)for(const tail of permutations(items.filter((_,j)=>j!==i)))yield [items[i],...tail];
}
{
  const a=[Master,fx,amb,parent,music,ui,foreign],w=create(a);
  moveNative(a,3,1);w.B.move(3,1);
  assert.notDeepEqual(w.names(),a,'leftward move must reproduce upstream index defect');
  assert.equal(w.names()[0],parent,'leftward move corrupts Web Master index');
  console.log('PASS reproduces actual Web leftward-move defect');
}
let cases=0,reordered=0;
for(const p of permutations(layoutNames)){
  const order=[Master,...p],native=[...order],w=create(order);
  // Music/UI send to parent as AudioDirector does; unrelated bus stays at Master.
  w.send(music,parent);w.send(ui,parent);
  const oldOthers=order.filter(n=>!children.includes(n));
  const moves=corrected(native,w);if(moves)reordered++;
  assert.deepEqual(native.filter(n=>!children.includes(n)),oldOthers);
  assert.equal(native[0],Master);assert.equal(w.B.getBus(0),w.master);
  assert(children.every(n=>native.indexOf(n)>native.indexOf(parent)));
  assert.equal(corrected(native,w),0,'idempotent rebinding');
  for(const child of children)w.send(child,parent);
  for(const percent of [100,50,25,0]){
    const pbus=w.byName.get(parent);pbus.setVolumeDb(percent?20*Math.log10(percent/100):-80);pbus.mute(!percent);
    for(const name of [fx,amb,music,ui])assert(Math.abs(w.gain(name)-percent/100)<1e-9,'incorrect graph gain '+name);
    assert.equal(w.gain(foreign),1,'unrelated route changed');
  }
  w.byName.get(parent).mute(false);w.byName.get(parent).setVolumeDb(0);
  w.byName.get(fx).mute(true);assert.equal(w.gain(fx),0);assert.equal(w.gain(amb),1);
  w.byName.get(fx).mute(false);
  for(const name of children)w.send(name,Master);
  w.byName.get(parent).mute(true);
  for(const name of children)assert.equal(w.gain(name),1,'standalone fallback broken');
  cases++;
}
assert.equal(cases,720);assert.equal(reordered,480);
if(process.argv[3]){
  const mixer=fs.readFileSync(process.argv[3],'utf8');
  const contract='if AudioServer.get_bus_index(SFX)<=index or AudioServer.get_bus_index(AMBIENCE)<=index:\n        for name in [SFX,AMBIENCE]:\n            var child: int=AudioServer.get_bus_index(name)\n            var count: int=AudioServer.get_bus_count()\n            if child<count-1:\n                AudioServer.move_bus(child,count)';
  assert(mixer.includes(contract),'production rightward-move source contract differs');
  assert.equal((mixer.match(/AudioServer\.move_bus\(/g)||[]).length,1,'unexpected additional move operation');
  console.log('PASS production source uses only explicit rightward move');
}
console.log(JSON.stringify({status:'PASS_EXACT_WEB_JS_BUS_ORDER_CONTRACT',engine_js_sha256:sha(js),bus_class_sha256:sha(code),cases,reordered,already_ordered:cases-reordered,physical_audio_tested:false,browser_audio_tested:false}));
