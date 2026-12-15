'use strict';
// Observe the actual shared Godot destination only. No injected audio, game
// commands, synthetic animation or mute manipulation in the browser test.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {createHash}=require('node:crypto');
const Probe=require('./studio_sfx_web_probe.cjs');
const Worklet=require('./studio_sfx_web_worklet.cjs');
const hash=bytes=>createHash('sha256').update(bytes).digest('hex');
const actions=['move','attack','impact'];
const windows=actions.flatMap(k=>[k+'-active',k+'-paused',k+'-resumed',k+'-complete']);
const audible=label=>label.endsWith('-active')||label==='move-resumed';
function marker(kind){return kind==='attack'?.30:kind==='impact'?.20:.15;}
function requireWindow(raw,label){
  assert(windows.includes(label),'unknown pause window '+label);
  assert.equal(raw.mode,'worklet','pause proof requires actual audio-thread samples');
  return audible(label)?Probe.requireSignal(raw):Probe.requireQuiet(raw,{requireActive:true});
}
function assertReceipt(kind,held,resumed,completed){
  assert(held&&held.paused===true&&held.playing===false&&held.active_kind===kind,'wrong held state');
  assert(Number.isFinite(held.phase)&&held.phase>=marker(kind)&&held.phase<.97,'held before sound marker or outside active pose');
  assert(Number.isSafeInteger(held.playback_id)&&held.playback_id>0&&Number.isSafeInteger(held.resumes),'invalid held identity');
  assert(held.last&&Number.isSafeInteger(held.last.serial)&&held.last.action.endsWith('_'+kind),'invalid held gesture');
  assert(resumed&&resumed.playback_id===held.playback_id&&resumed.paused===false&&resumed.resumes===held.resumes+1,'resume changed playback identity');
  assert(resumed.last?.serial===held.last.serial+1&&resumed.last.action===held.last.action,'resume not the next actual native gesture');
  assert(completed&&completed.playing===false&&completed.paused===false&&completed.playback_id===held.playback_id&&completed.completed_id===held.playback_id,'no natural completion of resumed animation');
  assert(completed.last?.serial===resumed.last.serial&&completed.last.action===resumed.last.action,'completion belongs to a different action');
  for(const s of [resumed,completed])assert(s.actor===held.actor&&s.stage===0&&s.role===held.role,'audio proof changed actor or damage stage');
}
async function install(page){await page.addInitScript(Worklet.installStudioWorkletProbe,Worklet.meterSource());}
function session(page,out,alias){
  const reports={},hashes={};
  let active=false;
  return {
    reports,hashes,
    async begin(){assert(!active,'audio window already open');await page.evaluate(()=>window.__tarvokaAudioProbe.begin());active=true;},
    async end(label){
      assert(active&&!Object.hasOwn(reports,label),'missing or duplicate audio window');
      const until=Date.now()+12000;let raw;
      do{
        raw=await page.evaluate(()=>window.__tarvokaAudioProbe.report());
        if(raw.errors.length||raw.overflow||raw.samples.length>=8&&raw.samples.at(-1).ms-raw.samples[0].ms>=100)break;
        if(Date.now()>=until)break;
        await page.waitForTimeout(150);
      }while(true);
      active=false;
      const bytes=Buffer.from(JSON.stringify(raw,null,2));
      fs.writeFileSync(path.join(out,alias+'-pause-audio-'+label+'.json'),bytes);
      hashes[label]=hash(bytes);
      reports[label]=requireWindow(raw,label);
    }
  };
}
// New M06 evidence binds the pre-input phase to the actual pause receipt.
// Historical archives remain replayable, but the new gate demands schema 1.
function assertDispatch(trace,g,report,kind){
  const key='m06_'+kind,held=report.heldPhases[kind].receipt;
  const candidates=trace.filter(t=>t.alias===report.alias&&t.key===key&&t.result==='pause-dispatch');
  assert.equal(candidates.length,1,'missing or duplicate native pause dispatch '+key);
  const event=candidates[0],ack=g[1],d=event.dispatch;
  assert.equal(trace[trace.indexOf(event)+1],ack,'pause dispatch not immediately followed by acknowledgement');
  assert.equal(event.touch,report.touch,'dispatch input type differs');
  assert.deepEqual(d,ack.dispatch,'dispatch acknowledgement identity mismatch');
  assert.equal(d.playback_id,held.playback_id,'dispatch playback identity differs');
  assert.equal(d.serial,ack.before,'dispatch serial differs');
  assert([d.first_phase,d.last_phase,d.first_ms,d.last_ms].every(Number.isFinite),'invalid dispatch samples');
  assert(d.first_phase>=marker(kind)&&d.last_phase>=d.first_phase&&d.last_phase<.90,'dispatch outside active phase');
  assert(d.first_ms>=0&&d.last_ms>=d.first_ms,'dispatch clock regressed');
  assert(ack.phase===held.phase&&ack.phase>=d.last_phase&&ack.phase<.97&&ack.paused===true&&ack.playback_id===held.playback_id,'acknowledged pause phase differs');
  assert(event.point&&[event.point.x,event.point.y].every(Number.isFinite),'invalid dispatch point');
  assert.deepEqual(event.point,ack.point,'dispatch point differs');
}
function audit(receipt,manifest,read,role,{requireDispatch=false}={}){
  const dispatchSchema=receipt.pause_dispatch_schema;
  assert(dispatchSchema===undefined||dispatchSchema===1,'unknown pause dispatch schema');
  if(requireDispatch)assert.equal(dispatchSchema,1,'new M06 pause dispatch schema required');
  if(dispatchSchema===1)assert.equal(role,'submarine','dispatch schema belongs to M06');
  assert.deepEqual(receipt.manifest,manifest,'pause receipt differs from exact served manifest');
  assert.match(manifest.source_commit,/^[a-f0-9]{40}$/);
  assert.match(manifest.bundle_sha256,/^[a-f0-9]{64}$/);
  const code=role==='submarine'?'m06':'m02';
  const aliases=role==='submarine'?['m06','submarino']:['m02','lancha_misilera'];
  assert.match(manifest[code+'_source_sha256'],/^[a-f0-9]{64}$/);
  if(dispatchSchema===1){
    const actual=receipt.trace.filter(t=>t.result==='pause-dispatch').map(t=>t.alias+'|'+t.key).sort();
    const expected=aliases.flatMap(alias=>actions.map(kind=>alias+'|m06_'+kind)).sort();
    assert.deepEqual(actual,expected,'strict dispatch inventory differs');
  }
  assert.equal(receipt.reports.length,2,'desktop and touch required');
  const result=[];
  for(const [i,r] of receipt.reports.entries()){
    assert.deepEqual([r.alias,r.width,r.height,r.touch],[aliases[i],i?844:1280,i?390:720,Boolean(i)],'wrong view identity');
    assert.equal(r.entry.role,role);assert.equal(r.entry.revision,manifest[code+'_revision']);
    assert.deepEqual(Object.keys(r.pause_audio),windows,'pause window inventory mismatch');
    assert.deepEqual(Object.keys(r.pause_audio_hashes),windows,'raw pause window inventory mismatch');
    assert.deepEqual(Object.keys(r.heldPhases),actions,'native hold inventory mismatch');
    for(const kind of actions){
      const h=r.heldPhases[kind];assertReceipt(kind,h.receipt,h.resumed,h.completed);
      assert.equal(h.receipt.actor,r.entry.actor,'different native actor');
      assert.equal(h.phase,h.receipt.phase,'hold phase mismatch');
      const g=receipt.trace.filter(t=>t.alias===r.alias&&t.key===code+'_'+kind&&t.result==='confirmed');
      // The blocked attack on a wreck may be a fourth gesture, but cannot
      // substitute for start/pause/resume at the original D0 actor.
      assert(g.length>=3,'native start/pause/resume receipts missing');
      for(let j=0;j<3;j++){
        assert.equal(g[j].touch,r.touch);assert.equal(g[j].after.serial,g[j].before+1);
        assert.equal(g[j].after.action,code+'_'+kind);
        assert.equal(g[j].stage,0);
      }
      assert.equal(g[0].after.serial+1,g[1].after.serial);
      assert.equal(g[1].after.serial,h.receipt.last.serial);
      assert.equal(g[2].after.serial,h.resumed.last.serial);
      if(dispatchSchema===1){
        assert(h.receipt.stage===0&&h.receipt.role===role,'held actor role or damage differs');
        assert.equal(h.receipt[kind==='move'?'wake':kind],true,'held native visual marker missing');
        assertDispatch(receipt.trace,g,r,kind);
      }
    }
    for(const label of windows){
      const bytes=read(r.alias+'-pause-audio-'+label+'.json');
      assert.equal(hash(bytes),r.pause_audio_hashes[label],'raw pause audio digest mismatch');
      const summary=requireWindow(JSON.parse(bytes),label);
      assert.deepEqual(summary,r.pause_audio[label],'pause audio summary mismatch');
      result.push({alias:r.alias,label,sha256:hash(bytes),...summary});
    }
  }
  return {status:'PASS',role,source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,windows:result,...(dispatchSchema===1?{pause_dispatch_schema:1,verified_dispatches:6}:{})};
}
function selfTest(){
  const manifest={source_commit:'a'.repeat(40),bundle_sha256:'b'.repeat(64),m02_source_sha256:'c'.repeat(64),m02_revision:'1.0.0'};
  const receipt={manifest,reports:[],trace:[]},files=new Map();
  for(const [i,alias] of ['m02','lancha_misilera'].entries()){
    const r={alias,width:i?844:1280,height:i?390:720,touch:!!i,entry:{role:'missile_boat',actor:'actor',revision:'1.0.0'},heldPhases:{},pause_audio:{},pause_audio_hashes:{}};
    for(const [j,kind] of actions.entries()){
      const key='m02_'+kind,serial=j*3+1,phase=.4;
      const held={role:'missile_boat',actor:'actor',stage:0,paused:true,playing:false,active_kind:kind,phase,playback_id:j+1,resumes:0,last:{serial:serial+1,action:key}};
      const resumed={...held,paused:false,playing:true,resumes:1,last:{serial:serial+2,action:key}};
      const completed={...resumed,playing:false,completed_id:j+1};
      r.heldPhases[kind]={phase,receipt:held,resumed,completed};
      for(let k=0;k<3;k++)receipt.trace.push({alias,key,touch:!!i,result:'confirmed',before:serial+k-1,after:{serial:serial+k,action:key},stage:0});
    }
    for(const label of windows){
      const sound=audible(label);
      const raw={schema:2,mode:'worklet',taps:1,contexts:[{state:'running',rate:48000}],errors:[],overflow:false,samples:Array.from({length:10},(_,j)=>({ms:j*20,peak:sound?.1:0,rms:sound?.01:0,runningTaps:1}))};
      const bytes=Buffer.from(JSON.stringify(raw));
      files.set(alias+'-pause-audio-'+label+'.json',bytes);
      r.pause_audio_hashes[label]=hash(bytes);r.pause_audio[label]=requireWindow(raw,label);
    }
    receipt.reports.push(r);
  }
  const read=name=>{assert(files.has(name),'missing '+name);return files.get(name);};
  let cases=0;
  const check=(fn)=>{fn();cases++;};
  const reject=(fn,pattern)=>check(()=>{const r=structuredClone(receipt);fn(r);assert.throws(()=>audit(r,manifest,read,'missile_boat'),pattern);});
  check(()=>assert.equal(audit(receipt,manifest,read,'missile_boat').windows.length,24));
  reject(r=>r.reports[0].heldPhases.attack.receipt.phase=.2,/hold phase|held before/);
  reject(r=>r.reports[0].heldPhases.move.resumed.playback_id=9,/identity/);
  reject(r=>r.reports[0].heldPhases.impact.completed.completed_id=9,/completion/);
  reject(r=>r.reports[1].heldPhases.move.resumed.last.serial+=2,/gesture/);
  reject(r=>r.trace.splice(0,1),/receipts missing/);
  reject(r=>r.reports[0].pause_audio_hashes['move-active']='x',/digest mismatch/);
  reject(r=>delete r.reports[0].pause_audio['attack-resumed'],/inventory/);
  reject(r=>r.reports[0].pause_audio['move-active'].signal_samples=0,/summary mismatch/);
  check(()=>assert.throws(()=>requireWindow(JSON.parse(read('m02-pause-audio-attack-active.json')),'attack-resumed'),/unexpected destination signal/));
  check(()=>assert.throws(()=>requireWindow(JSON.parse(read('m02-pause-audio-move-paused.json')),'move-resumed'),/nonzero/));
  check(()=>{const raw=JSON.parse(read('m02-pause-audio-move-paused.json'));raw.mode='inactive';assert.throws(()=>requireWindow(raw,'move-paused'),/audio-thread/);});
  check(()=>{const raw=JSON.parse(read('m02-pause-audio-move-paused.json'));raw.samples[0].runningTaps=0;assert.throws(()=>requireWindow(raw,'move-paused'),/interrupted/);});
  // Direct independent replay of dispatch, not a second input simulation.
  const held={phase:.5,playback_id:9};
  const report={alias:'m06',touch:false,heldPhases:{attack:{receipt:held}}};
  const dispatch={first_phase:.3,last_phase:.4,first_ms:100,last_ms:101,playback_id:9,serial:4};
  const event={alias:'m06',key:'m06_attack',touch:false,result:'pause-dispatch',dispatch,point:{x:200,y:150}};
  const ack={alias:'m06',key:'m06_attack',touch:false,result:'confirmed',dispatch:{...dispatch},point:{x:200,y:150},before:4,phase:.5,paused:true,playback_id:9};
  const auditDispatch=(mutate)=>{const seq=structuredClone([event,ack]);mutate(seq);assertDispatch(seq,[{},seq.find(t=>t.result==='confirmed')],report,'attack');};
  check(()=>auditDispatch(()=>{}));
  for(const mutate of [
    seq=>seq.shift(),
    seq=>seq.unshift(structuredClone(seq[0])),
    seq=>seq.splice(1,0,{result:'other'}),
    seq=>seq[0].touch=true,
    seq=>seq[0].dispatch.serial=99,
    seq=>{seq[0].dispatch.playback_id=10;seq[1].dispatch.playback_id=10;},
    seq=>{seq[0].dispatch.first_phase=.1;seq[1].dispatch.first_phase=.1;},
    seq=>{seq[0].dispatch.last_ms=99;seq[1].dispatch.last_ms=99;},
    seq=>seq[1].phase=.3,
    seq=>seq[1].paused=false,
    seq=>seq[1].point.x=201
  ])check(()=>assert.throws(()=>auditDispatch(mutate)));
  check(()=>assert.throws(()=>audit(receipt,manifest,read,'missile_boat',{requireDispatch:true}),/schema required/));
  console.log('PASS independent naval pause audio audit: '+cases+' cases');
  // Full strict M06 synthetic evidence: two views, all six actual-input
  // receipts and all 24 audio windows. The fixtures are NOT engine proof.
  const m06manifest={source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,m06_source_sha256:'d'.repeat(64),m06_revision:'1.0.0'};
  const strict={manifest:m06manifest,reports:[],trace:[],pause_dispatch_schema:1};
  const strictFiles=new Map();
  for(const [i,alias] of ['m06','submarino'].entries()){
    const r=structuredClone(receipt.reports[i]);
    const oldAlias=r.alias;
    r.alias=alias;
    r.entry.role='submarine';
    for(const kind of actions){
      const h=r.heldPhases[kind],key='m06_'+kind;
      for(const state of [h.receipt,h.resumed,h.completed]){
        state.role='submarine';
        state.last.action=key;
      }
      h.receipt[kind==='move'?'wake':kind]=true;
      const oldKey='m02_'+kind;
      const g=receipt.trace.filter(t=>t.alias===oldAlias&&t.key===oldKey).map(t=>({...structuredClone(t),alias,key,after:{...t.after,action:key}}));
      const d={first_phase:marker(kind),last_phase:.35,first_ms:100,last_ms:101,playback_id:h.receipt.playback_id,serial:g[1].before};
      const point={x:200,y:150};
      Object.assign(g[1],{dispatch:{...d},point,phase:h.phase,paused:true,playback_id:h.receipt.playback_id});
      strict.trace.push(g[0],{alias,key,touch:r.touch,result:'pause-dispatch',dispatch:d,point:{...point}},g[1],g[2]);
    }
    for(const label of windows)strictFiles.set(alias+'-pause-audio-'+label+'.json',read(oldAlias+'-pause-audio-'+label+'.json'));
    strict.reports.push(r);
  }
  const strictRead=name=>{assert(strictFiles.has(name),'missing strict raw '+name);return strictFiles.get(name);};
  const full=r=>audit(r,m06manifest,strictRead,'submarine',{requireDispatch:true});
  let strictCases=0;
  const strictCheck=fn=>{fn();strictCases++;};
  const strictReject=(mutate,pattern)=>strictCheck(()=>{const r=structuredClone(strict);mutate(r);assert.throws(()=>full(r),pattern);});
  strictCheck(()=>{const result=full(strict);assert.equal(result.verified_dispatches,6);assert.equal(result.windows.length,24);});
  strictReject(r=>delete r.pause_dispatch_schema,/schema required/);
  strictReject(r=>r.trace.push({...r.trace[1],alias:'unknown'}),/dispatch inventory/);
  strictReject(r=>r.trace.splice(1,1),/dispatch inventory/);
  strictReject(r=>r.trace.splice(1,0,structuredClone(r.trace[1])),/dispatch inventory/);
  strictReject(r=>r.trace[1].key='m06_scan',/dispatch inventory/);
  strictReject(r=>r.reports[0].heldPhases.attack.receipt.stage=2,/held actor role or damage/);
  strictReject(r=>r.reports[0].heldPhases.attack.receipt.attack=false,/visual marker missing/);
  strictReject(r=>r.trace[1].touch=true,/input type differs/);
  strictReject(r=>r.trace[2].phase=.39,/acknowledged pause phase differs/);
  strictReject(r=>r.reports[1].pause_audio_hashes['impact-paused']='x',/digest mismatch/);
  strictReject(r=>r.reports[1].pause_audio['impact-paused'].peak=.1,/summary mismatch/);
  console.log('PASS strict M06 full receipt admission: '+strictCases+' cases');
}
module.exports={install,session,marker,assertReceipt,audit};
if(require.main===module){
  if(process.argv.includes('--self-test'))selfTest();
  else{
    const [dir,manifestPath,role]=process.argv.slice(2);
    assert(dir&&manifestPath&&['missile_boat','submarine'].includes(role),'usage: naval_pause_audio.cjs EVIDENCE MANIFEST ROLE');
    const read=name=>fs.readFileSync(path.join(dir,name));
    console.log(JSON.stringify(audit(JSON.parse(read('receipt.json')),JSON.parse(fs.readFileSync(manifestPath)),read,role,{requireDispatch:process.argv.includes('--require-dispatch')}),null,2));
  }
}
