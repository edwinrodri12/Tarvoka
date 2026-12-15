'use strict';
// Synthetic receipt fixtures: these do not execute a browser or Godot.
function selfTest(c){
  const clone=s=>JSON.parse(JSON.stringify(s));
  const good={role:'loitering',revision:'1.6.0',native_viewport:true,same_selector:true,selector:28,lod:13,stage:0,parts:10,triangles:2016,actor:'100',faction:0,pose:[0,0,0,0,0,0],camera_size:4.3,holder:[.1,.1,.8,.8],tab:0,buttons:Object.fromEntries(c.REQUIRED.map(k=>[k,{}])),body_visible:true,flash:false,smoke:0,playback:{actor_id:'100',damage:0,serial:1,playback_id:0,completed_id:0,playing:false,paused:false,progress:0}};
  c.verify(good,13,0);
  const cases=[
    ['wrong revision',s=>s.revision='1.5.0'],['wrong selector',s=>s.selector=27],
    ['alternate viewport',s=>s.native_viewport=false],['incorrect triangles',s=>s.triangles=2015],
    ['stale actor',s=>s.playback.actor_id='99'],['wrong stage',s=>s.playback.damage=4],
    ['invalid faction',s=>s.faction=8],['invalid holder',s=>s.holder=[0,0,2,1]],
    ['inconsistent playback',s=>{s.playback.playing=true;s.playback.paused=true}],
    ['wrong progress',s=>s.playback.progress=1.1],['hidden settled actor',s=>s.body_visible=false],
    ['missing action',s=>delete s.buttons.a03_lod8],['unexpected action',s=>s.buttons.fake={}],
    ['invalid smoke count',s=>s.smoke=4]
  ];
  const rejected=[];
  for(const [label,mutate] of cases){const s=clone(good);mutate(s);let failed=false;try{c.verify(s,13,0)}catch(e){failed=true}if(!failed)throw Error('Accepted '+label);rejected.push(label);}
  const p=clone(good);Object.assign(p.playback,{paused:true,progress:.2,playback_id:1});p.pose[1]=.1;
  const q=clone(p);Object.assign(q,{actor:'101',lod:8,triangles:640,parts:6});q.playback.actor_id='101';
  c.pausedReplacement(p,q,8);
  for(const [label,mutate] of [['same actor',s=>{s.actor=p.actor;s.playback.actor_id=p.actor}],['lost phase',s=>s.playback.progress=.3],['lost pose',s=>s.pose[1]=.2],['lost faction',s=>s.faction=2]]){
    const s=clone(q);mutate(s);let failed=false;try{c.pausedReplacement(p,s,8)}catch(e){failed=true}if(!failed)throw Error('Accepted '+label);rejected.push(label);
  }
  if(!c.inside([0,0,1,1])||c.inside([0,0,1,0])||c.inside([0,0,2,1]))throw Error('Rectangle contract');
  const point=c.center([.2,.2,.4,.4],{x:10,y:20,width:100,height:200});
  if(Math.abs(point.x-40)>1e-6||Math.abs(point.y-80)>1e-6)throw Error('Click center');
  return {positive:3,rejected:rejected.length,mutations:rejected};
}
module.exports={selfTest};
if(require.main===module)console.log(JSON.stringify(selfTest(require('./a03_browser_contract.cjs')),null,2));
