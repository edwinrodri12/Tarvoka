'use strict';
// Offline replay of the focused real-game browser evidence; no playback or rendering.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {createHash}=require('node:crypto');
const probe=require('./studio_sfx_web_probe.cjs');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const digest=b=>createHash('sha256').update(b).digest('hex');
const actions=['idle','move','move-completed','attack','impact'];
const keys=['m02_move','m02_attack','m02_impact'];
const fullKeys=[...keys,'m02_lod6','m02_lod13','damage_2','damage_3','damage_4','stop','m02_attack','m02_lod6','m02_lod13','damage_0'];
const fullActions=[...actions,'sink','wreck-blocked-attack','restored-idle'];
const damagePairs=[['damage3','damage2','damage3'],['sink','damage3','sink'],['restoration','sink','restored']];
const views=[['m02',1280,720,false],['lancha_misilera',844,390,true]];
function pixelProof(rawIdle,rawAction,idle,action,width,height){
  const a=PNG.sync.read(rawIdle),b=PNG.sync.read(rawAction);
  assert.equal(a.width,width);assert.equal(a.height,height);
  assert.equal(b.width,width);assert.equal(b.height,height);
  assert.deepEqual(idle.crop,action.crop,'moved viewport crop');
  const [x0,y0,x1,y1]=action.crop;
  assert(action.crop.every(Number.isSafeInteger)&&x0>=0&&y0>=0&&x1<=width&&y1<=height&&x1-x0>=80&&y1-y0>=80,'invalid viewport crop');
  const rows=(image)=>{const rows=[];for(let y=y0;y<y1;y++)rows.push(image.data.subarray((y*width+x0)*4,(y*width+x1)*4));return Buffer.concat(rows);};
  const x=rows(a),y=rows(b);
  assert.equal(digest(x),idle.viewport,'idle viewport digest mismatch');
  assert.equal(digest(y),action.viewport,'action viewport digest mismatch');
  let changed_pixels=0,warm_changed_pixels=0;
  for(let i=0;i<x.length;i+=4){
    const r=y[i],g=y[i+1],blue=y[i+2];
    if(Math.max(Math.abs(x[i]-r),Math.abs(x[i+1]-g),Math.abs(x[i+2]-blue))>=12){
      changed_pixels++;if(r>130&&r>g+20&&g>blue+10)warm_changed_pixels++;
    }
  }
  return {changed_pixels,warm_changed_pixels};
}
function requireCompositor(r,action,gesture,read){
  const frame=r.frames[action],c=frame.compositor;
  assert(c&&Number.isFinite(c.ms)&&Number.isSafeInteger(c.dispatch_ms)&&Number.isSafeInteger(c.ack_ms)&&Number.isSafeInteger(c.completed_ms),'missing compositor provenance');
  assert(c.dispatch_ms<=c.ms&&c.ms<=c.completed_ms&&c.dispatch_ms<=c.ack_ms&&c.ack_ms<=c.completed_ms,'frame outside native gesture');
  assert.equal(c.dispatch_ms,gesture.dispatch_ms);assert.equal(c.ack_ms,gesture.ack_ms);assert.equal(c.serial,gesture.after.serial);
  const trace=JSON.parse(read(r.alias+'-'+action+'-compositor.json'));
  for(const k of ['dispatch_ms','ack_ms','completed_ms','serial'])assert.equal(trace[k],c[k],'compositor trace '+k);
  assert.equal(trace.frames.length,c.candidate_count);assert(trace.frames.length>=1&&trace.frames.length<=120,'invalid compositor frame count');
  assert(trace.frames.every(f=>Number.isFinite(f.ms)&&f.ms>=c.dispatch_ms&&f.ms<=c.completed_ms&&/^[a-f0-9]{64}$/.test(f.frame)&&Number.isSafeInteger(f.changed_pixels)&&f.changed_pixels>=0&&Number.isSafeInteger(f.warm_changed_pixels)&&f.warm_changed_pixels>=0&&f.warm_changed_pixels<=f.changed_pixels),'invalid compositor candidates');
  assert(trace.frames.some(f=>f.frame===frame.frame&&f.ms===c.ms&&f.changed_pixels===r.pixelProof[action].changed_pixels&&f.warm_changed_pixels===r.pixelProof[action].warm_changed_pixels),'selected compositor frame not in gesture trace');
  assert.equal(Math.max(...trace.frames.map(f=>f.changed_pixels)),r.pixelProof[action].changed_pixels,'selected frame not maximal in gesture');
  const raw=read(r.alias+'-'+action+'-native-history.json');
  assert.equal(digest(raw),frame.native_history_sha256,'native history digest mismatch');
  const native=JSON.parse(raw);
  for(const k of ['dispatch_ms','completed_ms','serial'])assert.equal(native[k],c[k],'native history '+k);
  assert(native.history&&native.history.overflow===false&&Array.isArray(native.history.rows)&&native.history.rows.length<=4096,'invalid native history inventory');
  const rows=native.history.rows.filter(s=>s.serial===c.serial&&s.action===gesture.key&&s.ms>=c.dispatch_ms&&s.ms<=c.completed_ms);
  assert(rows.length&&rows.every((s,i)=>Number.isSafeInteger(s.ms)&&(!i||s.ms>=rows[i-1].ms)&&s.actor===r.entry.actor&&s.stage===gesture.stage&&s.lod===gesture.lod&&['playing','wake','attack','impact','foam'].every(k=>typeof s[k]==='boolean')),'invalid native phase scope');
  const phase=s=>s.playing===true&&(action==='move'?s.wake===true:action==='attack'?s.attack===true:s.impact===true&&s.foam===true);
  const first=rows.findIndex(phase);
  assert(first>=0&&rows.slice(first+1).some(s=>s.playing===false),'native action lacks observed phase and completion');
  assert.equal(rows.filter(phase).length,frame.native_phase_samples,'native phase sample count differs');
}
function auditDamage(r,gestures,read){
  const snap=(name,stage,lod,key)=>{
    const s=r[name];assert(s&&s.role===r.entry.role&&s.revision===r.entry.revision&&s.stage===stage&&s.lod===lod&&typeof s.actor==='string'&&s.actor.length>0,'invalid native '+name+' state');
    const g=gestures[key];assert(g&&s.last?.serial===g.after.serial&&s.last.action===g.key,'wrong native '+name+' receipt');
    return s;
  };
  const low=snap('low',0,6,3),high=snap('high',0,13,4),d2=snap('damage2',2,13,5),d3=snap('damage3',3,13,6),
    sink=snap('sink',4,13,7),settled=snap('settled',4,13,7),stopped=snap('stopped',4,13,8),
    blocked=snap('blocked',4,13,9),wreckLow=snap('wreckLow',4,6,10),wreckHigh=snap('wreckHigh',4,13,11),restored=snap('repaired',0,13,12);
  assert(low.actor!==r.entry.actor&&high.actor!==low.actor,'LOD did not replace native actor');
  assert(d2.playing===false&&d3.playing===false&&d2.sink_phase===0&&d3.sink_phase===0,'damage stage did not settle');
  assert(Number.isFinite(sink.sink_y)&&sink.sink_y< -1&&Number.isFinite(settled.sink_y)&&settled.sink_y< -2&&settled.sink_phase===1&&settled.playing===false,'native sink did not complete');
  for(const w of [stopped,blocked,wreckLow,wreckHigh])assert(w.sink_phase===1&&w.sink_y===settled.sink_y,'wreck pose not preserved');
  assert(stopped.foam===false&&blocked.playing===false&&blocked.attack===false,'wreck still active after stop or blocked attack');
  assert(wreckLow.actor!==settled.actor&&wreckHigh.actor!==wreckLow.actor,'wreck LOD did not replace native actor');
  assert(restored.playing===false&&restored.sink_phase===0&&restored.sink_y===0&&restored.wake===false&&restored.foam===false,'restored unit retains wreck effects');
  assert.deepEqual(Object.keys(r.frames),['idle','move','attack','impact','damage2','damage3','sink','restored'],'full raster inventory mismatch');
  assert.deepEqual(Object.keys(r.pixelProof),['move','attack','impact','damage3','sink','restoration'],'full pixel inventory mismatch');
  for(const [label,from,to] of damagePairs){
    const a=read(r.alias+'-'+from+'.png'),b=read(r.alias+'-'+to+'.png');
    assert.equal(digest(a),r.frames[from].frame,'damage source frame digest mismatch');
    assert.equal(digest(b),r.frames[to].frame,'damage target frame digest mismatch');
    const proof=pixelProof(a,b,r.frames[from],r.frames[to],r.width,r.height);
    assert.deepEqual(proof,r.pixelProof[label],'independent full raster mismatch');
    assert(proof.changed_pixels>=35,'insufficient damage raster change');
    if(label==='damage3')assert(proof.warm_changed_pixels>=20,'insufficient actual warm fire pixels');
  }
  assert.notEqual(r.frames.idle.viewport,r.frames.sink.viewport,'sink identical to idle');
  return {alias:r.alias,actions:gestures.length,pixelProof:r.pixelProof,settled_y:settled.sink_y};
}
function audit(receipt,manifest,read,{full=false}={}){
  assert.equal(receipt.audioOnly,!full,full?'not a full Web receipt':'not a focused audio receipt');
  assert.deepEqual(receipt.manifest,manifest,'manifest differs from exact served candidate');
  assert.match(manifest.source_commit,/^[a-f0-9]{40}$/);
  assert.match(manifest.bundle_sha256,/^[a-f0-9]{64}$/);
  assert.match(manifest.m02_source_sha256,/^[a-f0-9]{64}$/);
  assert.equal(receipt.reports.length,views.length);
  const rows=[],damage=[];
  for(let i=0;i<views.length;i++){
    const [alias,width,height,touch]=views[i],r=receipt.reports[i];
    assert.deepEqual([r.alias,r.width,r.height,r.touch],[alias,width,height,touch],'wrong desktop/touch inventory');
    assert.equal(r.entry.role,'missile_boat');
    assert.equal(r.entry.revision,manifest.m02_revision);
    const inventory=full?fullActions:actions;
    assert.deepEqual(Object.keys(r.audio),inventory,'wrong audio window inventory/order');
    assert.deepEqual(Object.keys(r.audio_hashes),inventory,'wrong raw digest inventory/order');
    const confirmed=receipt.tapTrace.filter(t=>t.alias===alias&&t.result==='confirmed');
    const scrolls=receipt.tapTrace.filter(t=>t.alias===alias&&t.result==='scroll');
    if(touch)assert(scrolls.length>0,'touch test lacks observed native scrollbar traversal');
    for(const s of scrolls){
      assert(s.touch===true&&[-1,1].includes(s.dir)&&s.before_serial===s.after_serial,'invalid scroll receipt');
      assert(s.before.length===4&&s.after.length===4&&s.before.every(Number.isFinite)&&s.after.every(Number.isFinite)&&s.dir*(s.before[1]-s.after[1])>.002,'native control did not move with scrollbar');
      assert(s.hits.length===2&&s.hits.every(h=>h.canvas===true),'scroll hit outside canvas');
      const bytes=read(s.filename);assert.equal(digest(bytes),s.frame,'scroll frame digest mismatch');
      const png=PNG.sync.read(bytes),t=s.thumb,d=s.drag;
      assert.equal(png.width,width);assert.equal(png.height,height);
      assert(t.x===Math.floor(s.canvas.x+s.canvas.width*s.scroll[2])-4&&d.x===t.x&&d.start===(t.lo+t.hi-1)/2&&t.hi-t.lo>=20&&t.lo>=t.top&&t.hi<=t.bottom,'invalid rendered scrollbar bounds');
      assert(s.dir*(d.end-d.start)>=8&&d.end>=t.top&&d.end<t.bottom,'invalid scrollbar travel');
      for(let y=t.lo;y<t.hi;y++)for(let x=t.x-1;x<=t.x+1;x++){
        const i=(y*png.width+x)*4,v=[png.data[i],png.data[i+1],png.data[i+2]];
        assert(Math.min(...v)>=75&&Math.max(...v)-Math.min(...v)<=18,'scroll thumb not visible in actual frame');
      }
    }
    assert.deepEqual(confirmed.map(t=>t.key),full?fullKeys:keys,'wrong native action sequence');
    for(const t of confirmed){assert.equal(t.touch,touch);assert.equal(t.after.serial,t.before+1);assert.equal(t.after.action,t.key);assert.equal(t.selected.canvas,true);}
    if(full)damage.push(auditDamage(r,confirmed,read));
    for(const action of inventory){
      const raw=read(alias+'-audio-'+action+'.json');
      assert.equal(digest(raw),r.audio_hashes[action],'raw audio digest mismatch: '+alias+'/'+action);
      const data=JSON.parse(raw);
      if(action!=='idle')assert.equal(data.mode,'worklet','game action lacks audio-thread observation');
      const quiet=['idle','move-completed','wreck-blocked-attack','restored-idle'].includes(action);
      const summary=quiet?probe.requireQuiet(data,{requireActive:action!=='idle'}):probe.requireSignal(data);
      assert.deepEqual(summary,r.audio[action],'audio summary mismatch: '+alias+'/'+action);
      if(['idle','move','attack','impact'].includes(action)){
        const frame=read(alias+'-'+action+'.png');
        assert.equal(digest(frame),r.frames[action].frame,'frame digest mismatch: '+alias+'/'+action);
        if(action!=='idle'){
          assert(r.pixelProof[action].changed_pixels>=35,'missing rendered change');
          const proof=pixelProof(read(alias+'-idle.png'),frame,r.frames.idle,r.frames[action],width,height);
          assert.deepEqual(proof,r.pixelProof[action],'independent rendered pixel mismatch');
          requireCompositor(r,action,confirmed[keys.indexOf('m02_'+action)],read);
        }
      }
      rows.push({alias,action,sha256:digest(raw),...summary});
    }
  }
  return {status:'PASS',source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,windows:rows,...(full?{damage}: {})};
}
function selfTest(){
  const manifest={source_commit:'a'.repeat(40),bundle_sha256:'b'.repeat(64),m02_source_sha256:'c'.repeat(64),m02_revision:'1.4.6'};
  const files=new Map(),receipt={audioOnly:true,manifest,reports:[],tapTrace:[]};
  for(const [alias,width,height,touch] of views){
    const r={alias,width,height,touch,entry:{role:'missile_boat',revision:'1.4.6',actor:'boat'},audio:{},audio_hashes:{},frames:{},pixelProof:{}};
    for(const action of actions){
      const sound=['move','attack','impact'].includes(action);
      const raw={schema:2,mode:'worklet',taps:1,contexts:[{state:'running',rate:48000}],errors:[],overflow:false,samples:Array.from({length:10},(_,i)=>({ms:i*20,peak:sound?.1:0,rms:sound?.01:0,runningTaps:1}))};
      const bytes=Buffer.from(JSON.stringify(raw));files.set(alias+'-audio-'+action+'.json',bytes);r.audio_hashes[action]=digest(bytes);
      r.audio[action]=sound?probe.requireSignal(raw):probe.requireQuiet(raw,{requireActive:action==='move-completed'});
      if(action!=='move-completed'){
        const image=new PNG({width,height});image.data.fill(0);for(let i=3;i<image.data.length;i+=4)image.data[i]=255;
        if(action!=='idle')for(let i=0;i<35;i++){image.data[i*4]=200;image.data[i*4+1]=100;image.data[i*4+2]=60;}
        const frame=PNG.sync.write(image),name=alias+'-'+action,crop=[0,0,width,height];
        files.set(name+'.png',frame);r.frames[action]={frame:digest(frame),viewport:digest(image.data),crop};
        if(action!=='idle'){
          const serial=keys.indexOf('m02_'+action)+1,dispatch_ms=serial*100,ack_ms=dispatch_ms+5,completed_ms=dispatch_ms+30,ms=dispatch_ms+10;
          const proof={changed_pixels:35,warm_changed_pixels:35};r.pixelProof[action]=proof;
          r.frames[action].compositor={ms,dispatch_ms,ack_ms,completed_ms,serial,candidate_count:1};
          files.set(name+'-compositor.json',Buffer.from(JSON.stringify({dispatch_ms,ack_ms,completed_ms,serial,frames:[{ms,frame:digest(frame),...proof}]})));
          const phase={ms,serial,action:'m02_'+action,actor:'boat',stage:0,lod:13,playing:true,wake:action==='move',attack:action==='attack',impact:action==='impact',foam:action==='impact'};
          const history=Buffer.from(JSON.stringify({dispatch_ms,completed_ms,serial,history:{overflow:false,rows:[phase,{...phase,ms:completed_ms,playing:false,wake:false,attack:false,impact:false,foam:false}]}}));
          files.set(name+'-native-history.json',history);
          r.frames[action].native_history_sha256=digest(history);r.frames[action].native_phase_samples=1;
        }
      }
    }
    if(touch){
      const image=new PNG({width,height});image.data.fill(23);
      for(let y=0;y<height;y++)for(let x=0;x<width;x++){
        const i=(y*width+x)*4;if(x>=width-8&&y>=10&&y<110)image.data[i]=image.data[i+1]=image.data[i+2]=116;
        image.data[i+3]=255;
      }
      const frame=PNG.sync.write(image),filename=alias+'-scroll-fixture.png';
      files.set(filename,frame);
      receipt.tapTrace.push({alias,touch:true,key:'m02_move',result:'scroll',dir:1,before_serial:0,after_serial:0,before:[.6,.93,.99,1.04],after:[.6,.5,.99,.61],hits:[{canvas:true},{canvas:true}],filename,frame:digest(frame),canvas:{x:0,y:0,width,height},scroll:[.6,0,1,1],thumb:{x:width-4,top:0,bottom:height,lo:10,hi:110},drag:{x:width-4,start:59.5,end:119.5}});
    }
    keys.forEach((key,before)=>receipt.tapTrace.push({alias,touch,key,result:'confirmed',before,after:{serial:before+1,action:key},selected:{canvas:true},stage:0,lod:13,dispatch_ms:(before+1)*100,ack_ms:(before+1)*100+5}));receipt.reports.push(r);
  }
  const read=name=>{assert(files.has(name),'missing '+name);return files.get(name);};
  const mutate=(fn,pattern)=>{const copy=structuredClone(receipt);fn(copy);assert.throws(()=>audit(copy,manifest,read),pattern);};
  assert.equal(audit(receipt,manifest,read).windows.length,10);
  mutate(r=>r.audioOnly=false,/focused/);
  mutate(r=>r.reports.reverse(),/inventory/);
  mutate(r=>r.manifest.bundle_sha256='0'.repeat(64),/manifest/);
  mutate(r=>r.tapTrace[0].after.serial=2,/2 !== 1/);
  mutate(r=>r.tapTrace[0].key='damage_2',/sequence/);
  mutate(r=>r.reports[0].audio_hashes.move='0'.repeat(64),/raw audio digest/);
  mutate(r=>r.reports[0].audio.move.signal_samples=0,/summary mismatch/);
  mutate(r=>r.reports[0].frames.move.frame='0'.repeat(64),/frame digest/);
  mutate(r=>r.reports[0].pixelProof.move.changed_pixels=34,/rendered change/);
  mutate(r=>delete r.reports[0].audio.impact,/inventory/);
  assert.throws(()=>audit(receipt,manifest,name=>name.includes('move-completed.json')?Buffer.from('{}'):read(name)),/raw audio digest/);
  mutate(r=>r.reports[0].pixelProof.move.changed_pixels=36,/independent rendered pixel mismatch/);
  mutate(r=>r.reports[0].frames.move.viewport='0'.repeat(64),/viewport digest mismatch/);
  mutate(r=>r.reports[0].frames.move.compositor.ms=99,/outside native gesture/);
  mutate(r=>r.reports[0].frames.move.compositor.serial=2,/2 !== 1/);
  assert.throws(()=>audit(receipt,manifest,name=>{
    if(name!=='m02-move-compositor.json')return read(name);
    const t=JSON.parse(read(name));t.frames[0].frame='0'.repeat(64);return Buffer.from(JSON.stringify(t));
  }),/selected compositor frame not in gesture trace/);
  mutate(r=>r.reports[0].frames.impact.native_phase_samples=2,/sample count/);
  mutate(r=>r.reports[0].frames.impact.native_history_sha256='0'.repeat(64),/native history digest/);
  const altered=(edit,pattern)=>{
    const copy=structuredClone(receipt),name='m02-impact-native-history.json';
    const v=JSON.parse(read(name));edit(v);
    const raw=Buffer.from(JSON.stringify(v));copy.reports[0].frames.impact.native_history_sha256=digest(raw);
    assert.throws(()=>audit(copy,manifest,n=>n===name?raw:read(n)),pattern);
  };
  altered(v=>v.history.rows[0].foam=false,/lacks observed phase/);
  altered(v=>v.history.rows[0].serial=2,/lacks observed phase/);
  altered(v=>v.history.rows[0].actor='other',/invalid native phase scope/);
  altered(v=>v.history.rows.pop(),/lacks observed phase/);
  mutate(r=>r.tapTrace=r.tapTrace.filter(t=>t.result!=='scroll'),/lacks observed native scrollbar/);
  mutate(r=>{const s=r.tapTrace.find(t=>t.result==='scroll');s.after=s.before;},/did not move/);
  mutate(r=>{r.tapTrace.find(t=>t.result==='scroll').after_serial=1;},/invalid scroll receipt/);
  mutate(r=>{r.tapTrace.find(t=>t.result==='scroll').frame='0'.repeat(64);},/scroll frame digest/);
  console.log('PASS focused Web evidence replay: 27 contract cases (synthetic fixtures only)');
  const complete=structuredClone(receipt);complete.audioOnly=false;
  for(const r of complete.reports){
    const [alias,width,height,touch]=[r.alias,r.width,r.height,r.touch];
    const confirmed=complete.tapTrace.filter(t=>t.alias===alias&&t.result==='confirmed');
    fullKeys.slice(3).forEach((key,i)=>{
      const before=i+3,t={alias,touch,key,result:'confirmed',before,after:{serial:before+1,action:key},selected:{canvas:true},stage:0,lod:13,dispatch_ms:(before+1)*100,ack_ms:(before+1)*100+5};
      complete.tapTrace.push(t);confirmed.push(t);
    });
    const state=(stage,lod,actor,i,y=0,phase=0)=>({...r.entry,stage,lod,actor,playing:false,sink_y:y,sink_phase:phase,wake:false,attack:false,impact:false,foam:false,last:{...confirmed[i].after}});
    r.low=state(0,6,'low',3);r.high=state(0,13,'high',4);r.damage2=state(2,13,'high',5);r.damage3=state(3,13,'high',6);
    r.sink=state(4,13,'high',7,-1.5,.7);r.settled=state(4,13,'high',7,-2.1,1);r.stopped=state(4,13,'high',8,-2.1,1);
    r.blocked=state(4,13,'high',9,-2.1,1);r.wreckLow=state(4,6,'wreck-low',10,-2.1,1);r.wreckHigh=state(4,13,'wreck-high',11,-2.1,1);r.repaired=state(0,13,'wreck-high',12);
    for(const action of fullActions.slice(actions.length)){
      const sound=action==='sink',raw={schema:2,mode:'worklet',taps:1,contexts:[{state:'running',rate:48000}],errors:[],overflow:false,samples:Array.from({length:10},(_,i)=>({ms:i*20,peak:sound?.1:0,rms:sound?.01:0,runningTaps:1}))};
      const bytes=Buffer.from(JSON.stringify(raw));files.set(alias+'-audio-'+action+'.json',bytes);r.audio_hashes[action]=digest(bytes);r.audio[action]=sound?probe.requireSignal(raw):probe.requireQuiet(raw,{requireActive:true});
    }
    for(const [name,start] of [['damage2',0],['damage3',35],['sink',70],['restored',105]]){
      const image=new PNG({width,height});image.data.fill(0);for(let i=3;i<image.data.length;i+=4)image.data[i]=255;
      for(let i=start;i<start+35;i++){image.data[i*4]=200;image.data[i*4+1]=100;image.data[i*4+2]=60;}
      const raw=PNG.sync.write(image);files.set(alias+'-'+name+'.png',raw);
      r.frames[name]={frame:digest(raw),viewport:digest(image.data),crop:[0,0,width,height]};
    }
    for(const [name,from,to] of damagePairs)r.pixelProof[name]=pixelProof(read(alias+'-'+from+'.png'),read(alias+'-'+to+'.png'),r.frames[from],r.frames[to],width,height);
  }
  const fullMutate=(edit,pattern)=>{const copy=structuredClone(complete);edit(copy);assert.throws(()=>audit(copy,manifest,read,{full:true}),pattern);};
  const fullResult=audit(complete,manifest,read,{full:true});assert.equal(fullResult.windows.length,16);assert.equal(fullResult.damage.length,2);
  fullMutate(r=>r.reports[0].settled.sink_phase=.9,/did not complete/);
  fullMutate(r=>r.reports[0].blocked.attack=true,/wreck still active/);
  fullMutate(r=>r.reports[0].wreckLow.sink_y=-1,/wreck pose/);
  fullMutate(r=>r.reports[0].repaired.foam=true,/retains wreck/);
  fullMutate(r=>r.reports[0].damage3.last.serial=2,/wrong native damage3/);
  fullMutate(r=>r.reports[0].pixelProof.damage3.warm_changed_pixels=0,/full raster mismatch/);
  fullMutate(r=>r.reports[0].audio_hashes.sink='0'.repeat(64),/raw audio digest/);
  fullMutate(r=>delete r.reports[0].audio['restored-idle'],/inventory/);
  console.log('PASS full Web evidence replay: 9 additional contract cases (synthetic fixtures only)');
}
if(require.main===module){
  if(process.argv.includes('--self-test'))selfTest();
  else{
    const [root,siteManifest]=process.argv.slice(2).filter(x=>x!=='--full');assert(root&&siteManifest,'usage: audit_sfx_web_evidence.cjs EVIDENCE SITE_MANIFEST [--full]');
    const read=name=>fs.readFileSync(path.join(root,name));
    const result=audit(JSON.parse(read('receipt.json')),JSON.parse(fs.readFileSync(siteManifest)),read,{full:process.argv.includes('--full')});
    process.stdout.write(JSON.stringify(result,null,2)+'\n');
  }
}
module.exports={audit};
