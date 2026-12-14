'use strict';
// Offline replay of the focused real-game browser evidence; no playback or rendering.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {createHash}=require('node:crypto');
const probe=require('./studio_sfx_web_probe.cjs');
const digest=b=>createHash('sha256').update(b).digest('hex');
const actions=['idle','move','move-completed','attack','impact'];
const keys=['m02_move','m02_attack','m02_impact'];
const views=[['m02',1280,720,false],['lancha_misilera',844,390,true]];
function audit(receipt,manifest,read){
  assert.equal(receipt.audioOnly,true,'not a focused audio receipt');
  assert.deepEqual(receipt.manifest,manifest,'manifest differs from exact served candidate');
  assert.match(manifest.source_commit,/^[a-f0-9]{40}$/);
  assert.match(manifest.bundle_sha256,/^[a-f0-9]{64}$/);
  assert.match(manifest.m02_source_sha256,/^[a-f0-9]{64}$/);
  assert.equal(receipt.reports.length,views.length);
  const rows=[];
  for(let i=0;i<views.length;i++){
    const [alias,width,height,touch]=views[i],r=receipt.reports[i];
    assert.deepEqual([r.alias,r.width,r.height,r.touch],[alias,width,height,touch],'wrong desktop/touch inventory');
    assert.equal(r.entry.role,'missile_boat');
    assert.equal(r.entry.revision,manifest.m02_revision);
    assert.deepEqual(Object.keys(r.audio),actions,'wrong audio window inventory/order');
    assert.deepEqual(Object.keys(r.audio_hashes),actions,'wrong raw digest inventory/order');
    const confirmed=receipt.tapTrace.filter(t=>t.alias===alias&&t.result==='confirmed');
    assert.deepEqual(confirmed.map(t=>t.key),keys,'wrong native action sequence');
    for(const t of confirmed){assert.equal(t.touch,touch);assert.equal(t.after.serial,t.before+1);assert.equal(t.after.action,t.key);assert.equal(t.selected.canvas,true);}
    for(const action of actions){
      const raw=read(alias+'-audio-'+action+'.json');
      assert.equal(digest(raw),r.audio_hashes[action],'raw audio digest mismatch: '+alias+'/'+action);
      const data=JSON.parse(raw);
      if(action!=='idle')assert.equal(data.mode,'worklet','game action lacks audio-thread observation');
      const summary=action==='idle'||action==='move-completed'?probe.requireQuiet(data,{requireActive:action==='move-completed'}):probe.requireSignal(data);
      assert.deepEqual(summary,r.audio[action],'audio summary mismatch: '+alias+'/'+action);
      if(action!=='move-completed'){
        const frame=read(alias+'-'+action+'.png');
        assert.equal(digest(frame),r.frames[action].frame,'frame digest mismatch: '+alias+'/'+action);
        if(action!=='idle')assert(r.pixelProof[action].changed_pixels>=35,'missing rendered change');
      }
      rows.push({alias,action,sha256:digest(raw),...summary});
    }
  }
  return {status:'PASS',source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,windows:rows};
}
function selfTest(){
  const manifest={source_commit:'a'.repeat(40),bundle_sha256:'b'.repeat(64),m02_source_sha256:'c'.repeat(64),m02_revision:'1.4.6'};
  const files=new Map(),receipt={audioOnly:true,manifest,reports:[],tapTrace:[]};
  for(const [alias,width,height,touch] of views){
    const r={alias,width,height,touch,entry:{role:'missile_boat',revision:'1.4.6'},audio:{},audio_hashes:{},frames:{},pixelProof:{}};
    for(const action of actions){
      const sound=['move','attack','impact'].includes(action);
      const raw={schema:2,mode:'worklet',taps:1,contexts:[{state:'running',rate:48000}],errors:[],overflow:false,samples:Array.from({length:10},(_,i)=>({ms:i*20,peak:sound?.1:0,rms:sound?.01:0,runningTaps:1}))};
      const bytes=Buffer.from(JSON.stringify(raw));files.set(alias+'-audio-'+action+'.json',bytes);r.audio_hashes[action]=digest(bytes);
      r.audio[action]=sound?probe.requireSignal(raw):probe.requireQuiet(raw,{requireActive:action==='move-completed'});
      if(action!=='move-completed'){const frame=Buffer.from(alias+action);files.set(alias+'-'+action+'.png',frame);r.frames[action]={frame:digest(frame)};r.pixelProof[action]={changed_pixels:35};}
    }
    keys.forEach((key,before)=>receipt.tapTrace.push({alias,touch,key,result:'confirmed',before,after:{serial:before+1,action:key},selected:{canvas:true}}));receipt.reports.push(r);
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
  console.log('PASS focused Web evidence replay: 12 contract cases (synthetic fixtures only)');
}
if(require.main===module){
  if(process.argv.includes('--self-test'))selfTest();
  else{
    const [root,siteManifest]=process.argv.slice(2);assert(root&&siteManifest,'usage: audit_sfx_web_evidence.cjs EVIDENCE SITE_MANIFEST');
    const read=name=>fs.readFileSync(path.join(root,name));
    const result=audit(JSON.parse(read('receipt.json')),JSON.parse(fs.readFileSync(siteManifest)),read);
    process.stdout.write(JSON.stringify(result,null,2)+'\n');
  }
}
module.exports={audit};
