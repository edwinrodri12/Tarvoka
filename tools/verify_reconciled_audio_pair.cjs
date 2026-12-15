'use strict';
const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process'),crypto=require('node:crypto'),assert=require('node:assert/strict');
const Browser=require('./check_a04_reconciled_audio_web.cjs');
const Native=require('./verify_reconciled_audio_package.cjs');
const Naval=require('./naval_pause_audio.cjs');
const SOURCE="f1b2c7b2d517916dce1dd0df8f932f67231e72db";
const SFX="d134a4239abe4e5b492a7aff60477e6e217922d1cef777346f23a24083ad8661";
const MUSIC="ac84953c60f1c7106c826ce7b643cf27cb7a1337d41630d806e54c1944a50c83";
const LOOPS="boat_light desert_air drone_rotor engine_tracked engine_wheeled fire_loop forest_air jet_heavy jet_light rain rotor_heavy rotor_light ship_heavy snow_wind submarine urban_air waves wind".split(" ").sort();
const ABIS=["x86_64","arm64-v8a"];
function need(ok,why){if(!ok)throw Error(why);}
function eq(a,b){return JSON.stringify(a)===JSON.stringify(b);}
function digest(x){return typeof x==="string"&&/^[a-f0-9]{64}$/.test(x);}
const NAVAL_LABELS=['move','attack','impact'].flatMap(k=>['active','paused','resumed','complete'].map(s=>k+'-'+s));
function checkNavalProof(n,bundle){
  need(n?.status==='PASS'&&n.role==='submarine'&&n.source_commit===SOURCE&&n.bundle_sha256===bundle,'M06 exact-package proof missing');
  need(Array.isArray(n.windows)&&n.windows.length===24,'M06 window count differs');
  for(const [i,w] of n.windows.entries()){
    const label=NAVAL_LABELS[i%12],alias=i<12?'m06':'submarino';
    const audible=label.endsWith('-active')||label==='move-resumed';
    need(w.alias===alias&&w.label===label&&digest(w.sha256)&&Number.isSafeInteger(w.sample_count)&&w.sample_count>=8&&Number.isSafeInteger(w.signal_samples)&&w.signal_samples<=w.sample_count,'M06 window identity differs');
    need(audible?w.signal_samples>=2:w.signal_samples===0&&w.observed_samples===w.sample_count,'M06 destination state differs');
  }
}
function compare(x){
  need(x.eligibility.status==="PASS_EXACT_NATIVE_PACKAGE_ELIGIBILITY"&&x.eligibility.source_commit===SOURCE&&x.eligibility.native_run_id===49436172083&&x.eligibility.suites===32&&x.eligibility.native_logs===32&&x.eligibility.native_pcm_identity===SFX&&x.eligibility.native_headroom_windows===11&&x.eligibility.native_headroom_replayed===true&&digest(x.eligibility.native_headroom_sha256)&&x.eligibility.master_native_corrected===true&&x.eligibility.public_deploy===false&&x.eligibility.release_approved===false,"native eligibility missing");
  need(x.android.status==="PASS_INDEPENDENT_PACKAGE_REPLAY_ONLY"&&x.android.source_commit===SOURCE&&x.android.source_bytes_independently_verified===true&&x.android.signature_independently_verified===true&&x.android.release_approved===false,"independent Android replay incomplete");
  need(x.web.status==="PASS_ACTUAL_WEB_PCK_PCM_IDENTITY"&&x.web.all_internal_checksums_verified===true&&x.web.build_receipt_verified===true&&x.web.count===67&&x.web.pcm_bytes===3352912&&x.web.pcm_identity_sha256===SFX&&eq(x.web.loop_cues,LOOPS),"Web PCM identity differs");
  need(x.web.pck_sha256===x.bundle&&digest(x.bundle),"Web PCK hash differs");
  need(x.browser.status==="PASS_A04_REAL_WEB_DESTINATION"&&x.browser.source_commit===SOURCE&&x.browser.bundle_sha256===x.bundle&&x.browser.published===false&&x.browser.physical_audio_tested===false&&x.browser.reports.length===2,"actual browser evidence missing");
  for(const [i,r] of x.browser.reports.entries()){
    need(eq([r.width,r.height],i?[390,844]:[1280,720])&&Object.keys(r.windows).length===17&&eq(r.errors,[]),"browser window inventory differs");
    need(r.transfer?.sha256===x.bundle&&Number.isSafeInteger(r.transfer.bytes)&&r.transfer.bytes>0&&r.transfer.bytes===x.browser.reports[0].transfer.bytes,"A04 actual browser package identity differs");
  }
  checkNavalProof(x.naval,x.bundle);
  need(eq(Object.keys(x.android.packages).sort(),ABIS.slice().sort()),"Android ABI inventory differs");
  for(const abi of ABIS){
    const p=x.android.packages[abi],d=x.direct[abi];
    need(digest(x.apk[abi])&&p.apk_sha256===x.apk[abi]&&d.apk_sha256===x.apk[abi],"APK digest mismatch "+abi);
    need(p.music_identity===MUSIC&&p.sfx_identity===SFX&&eq(p.loop_cues,LOOPS)&&eq(p.music_contexts,["battle_loop.wav","campaign_loop.wav","menu_loop.wav"]),"Android loop or music identity differs "+abi);
    need(d.status==="PASS_ACTUAL_PACKAGED_PCM"&&d.sfx_count===67&&d.sfx_pcm_bytes===3352912&&d.sfx_loops===18&&d.sfx_identity_sha256===SFX&&d.music_count===12&&d.music_pcm_frames===1528948,"Android direct PCM differs "+abi);
  }
  return {status:"PASS_EXACT_CROSS_PLATFORM_QA_PACKAGES",source_commit:SOURCE,native_run_id:x.eligibility.native_run_id,sfx_identity_sha256:SFX,sfx_count:67,sfx_pcm_bytes:3352912,loop_cues:LOOPS,android_music_identity:MUSIC,android_original_audio_resources:12,android_original_pcm_frames:1528948,packages:{...x.apk,web_pck:x.bundle},browser_windows:58,a04_browser_windows:34,m06_browser_windows:24,native_headroom_windows:11,native_headroom_sha256:x.eligibility.native_headroom_sha256,physical_audio_tested:false,android_device_tested:false,public_deploy:false,release_approved:false};
}
function selfTest(){
  const apk={x86_64:"a".repeat(64),"arm64-v8a":"b".repeat(64)},bundle="c".repeat(64);
  const x={eligibility:{status:"PASS_EXACT_NATIVE_PACKAGE_ELIGIBILITY",source_commit:SOURCE,native_run_id:49436172083,suites:32,native_logs:32,native_pcm_identity:SFX,native_headroom_windows:11,native_headroom_replayed:true,native_headroom_sha256:'d'.repeat(64),master_native_corrected:true,public_deploy:false,release_approved:false},android:{status:"PASS_INDEPENDENT_PACKAGE_REPLAY_ONLY",source_commit:SOURCE,source_bytes_independently_verified:true,signature_independently_verified:true,release_approved:false,packages:{}},web:{status:"PASS_ACTUAL_WEB_PCK_PCM_IDENTITY",all_internal_checksums_verified:true,build_receipt_verified:true,count:67,pcm_bytes:3352912,pcm_identity_sha256:SFX,loop_cues:LOOPS,pck_sha256:bundle},browser:{status:"PASS_A04_REAL_WEB_DESTINATION",source_commit:SOURCE,bundle_sha256:bundle,published:false,physical_audio_tested:false,reports:[[1280,720],[390,844]].map(([width,height])=>({width,height,transfer:{sha256:bundle,bytes:123},windows:Object.fromEntries(Array.from({length:17},(_,i)=>["w"+i,{}])),errors:[]}))},apk,bundle,direct:{}};
  for(const abi of ABIS){
    x.android.packages[abi]={apk_sha256:apk[abi],music_identity:MUSIC,sfx_identity:SFX,loop_cues:LOOPS,music_contexts:["battle_loop.wav","campaign_loop.wav","menu_loop.wav"]};
    x.direct[abi]={status:"PASS_ACTUAL_PACKAGED_PCM",apk_sha256:apk[abi],sfx_count:67,sfx_pcm_bytes:3352912,sfx_loops:18,sfx_identity_sha256:SFX,music_count:12,music_pcm_frames:1528948};
  }
  x.naval={status:'PASS',role:'submarine',source_commit:SOURCE,bundle_sha256:bundle,windows:['m06','submarino'].flatMap(alias=>NAVAL_LABELS.map(label=>({alias,label,sha256:'e'.repeat(64),sample_count:12,observed_samples:12,signal_samples:label.endsWith('-active')||label==='move-resumed'?3:0})))};
  need(compare(x).release_approved===false,"QA cannot approve release");
  const mutations=[
    v=>v.eligibility.master_native_corrected=false,v=>v.eligibility.native_headroom_replayed=false,v=>v.eligibility.native_logs=31,v=>v.eligibility.native_headroom_sha256='x',v=>v.eligibility.source_commit="x",v=>v.android.signature_independently_verified=false,
    v=>v.web.pcm_identity_sha256="x",v=>v.web.loop_cues=v.web.loop_cues.slice(1),v=>v.web.pck_sha256="x",
    v=>v.browser.bundle_sha256="x",v=>v.browser.reports.pop(),v=>delete v.browser.reports[0].windows.w1,v=>v.browser.reports[0].transfer.sha256="x",v=>v.browser.reports[1].transfer.bytes++,
    v=>delete v.naval,v=>v.naval.bundle_sha256="x",v=>v.naval.windows.pop(),v=>v.naval.windows[12].alias="m06",v=>v.naval.windows[1].signal_samples=3,v=>v.naval.windows[0].signal_samples=0,v=>v.naval.windows[1].observed_samples=11,
    v=>v.android.packages.x86_64.apk_sha256="x",v=>v.android.packages["arm64-v8a"].music_identity="x",v=>v.direct["arm64-v8a"].sfx_count=66,v=>v.direct.x86_64.music_count=11
  ];
  for(const fn of mutations){const bad=JSON.parse(JSON.stringify(x));fn(bad);let rejected=false;try{compare(bad)}catch{rejected=true}need(rejected,"cross-platform mutation accepted");}
  return {positive:1,negative:mutations.length};
}

const json=p=>JSON.parse(fs.readFileSync(p,'utf8'));
const sha=p=>cp.execFileSync('sha256sum',[p],{encoding:'utf8'}).split(/\s+/)[0];
function main(){
  if(process.argv.includes('--self-test')){console.log('PASS cross-platform receipt self-test',JSON.stringify(selfTest()));return;}
  const [root,candidate,out]=process.argv.slice(2);need(root&&candidate&&out,'usage: verifier receipt-root source-checkout output');
  const p=(...parts)=>path.join(root,...parts);
  const Probe=require(path.resolve(candidate,'tools/studio_sfx_web_probe.cjs'));
  const elig=p('native','native-eligibility.json');
  for(const part of ['android','web'])need(fs.readFileSync(elig).equals(fs.readFileSync(p(part,'native-eligibility.json'))),'native eligibility copy differs '+part);
  const replayFile=p('native','native-headroom-replay.json');
  const proof=json(elig);
  need(sha(replayFile)===proof.native_headroom_sha256,'native headroom proof hash differs');
  Native.headroomProof(json(replayFile));
  for(const part of ['android','web'])need(fs.readFileSync(replayFile).equals(fs.readFileSync(p(part,'native-headroom-replay.json'))),'native headroom proof copy differs '+part);
  const identity=json(p('web','export-identity.json')),bundlePath=p('bundle','index.pck'),bundle=sha(bundlePath);
  Browser.checkIdentity(identity,SOURCE,bundle);
  need(fs.readFileSync(p('web','export-identity.json')).equals(fs.readFileSync(p('bundle','a04-qa-identity.json'))),'served identity differs');
  const actualFiles=fs.readdirSync(p('bundle')).sort();
  need(eq(actualFiles,[...Object.keys(identity.files),'a04-qa-identity.json'].sort()),'Web bundle inventory differs');
  for(const [name,digest] of Object.entries(identity.files)){
    need(/^[A-Za-z0-9_.-]+$/.test(name)&&sha(p('bundle',name))===digest,'Web file hash differs '+name);
  }
  const browser=json(p('web','audio','receipt.json'));
  for(const r of browser.reports){
    Browser.checkBrowserTransfer(r.transfer,bundle,fs.statSync(bundlePath).size);
    Browser.checkWindows(r.windows);
    Browser.checkNativeTrace(r);
    for(const [label,record] of Object.entries(r.windows)){
      const bytes=fs.readFileSync(p('web','audio',r.width+'x'+r.height+'-'+label+'.json'));
      const digest=crypto.createHash('sha256').update(bytes).digest('hex');
      need(digest===record.sha256,'raw audio window hash differs '+label);
      const raw=JSON.parse(bytes);need(raw.mode==='worklet','audio-thread receipt required');
      const loud=['move-active','move-resumed','attack-active','impact-active','wreck-active'].includes(label);
      const observed=loud?Probe.requireSignal(raw):Probe.requireQuiet(raw,{requireActive:true});
      assert.deepEqual({sha256:digest,...observed},record,'raw audio summary differs '+label);
    }
  }
  const navalReceipt=json(p('web','m06','receipt.json'));
  need(navalReceipt.private_package===true,'M06 public/legacy receipt cannot certify private package');
  need(identity.m06_revision==='1.5.8'&&identity.m06_entry==='?unidad=m06'&&identity.m06_source_sha256===sha(path.join(candidate,'scripts/ui/M06SubmarineV1.gd')),'M06 source identity differs');
  for(const r of navalReceipt.reports){
    need(r.transfer?.sha256===bundle&&r.transfer.bytes===fs.statSync(bundlePath).size,'M06 actual browser PCK differs');
    need(r.render?.contexts>0&&r.render.lost===0&&r.render.delta>=16,'M06 sustained WebGL proof missing');
  }
  const naval=Naval.audit(navalReceipt,identity,name=>fs.readFileSync(p('web','m06',name)),'submarine');
  assert.deepEqual(naval,json(p('web','m06','independent-audio.json')),'M06 archived independent replay differs');
  const apk={},direct={};
  for(const abi of ABIS){
    const name='TARVOKA-combined-audio-'+abi+'.apk';
    apk[abi]=sha(p('packages',abi,name));direct[abi]=json(p('replay',abi+'-direct-pcm.json'));
    need(fs.readFileSync(p('packages',abi,'source-commit.txt'),'utf8').trim()===SOURCE,'APK source differs');
    need(fs.readFileSync(p('packages',abi,'apk.sha256'),'utf8').trim()===apk[abi]+'  '+name,'APK hash manifest differs');
  }
  const report=compare({eligibility:json(elig),android:json(p('replay','android.json')),web:json(p('replay','web.json')),browser,naval,apk,direct,bundle});
  fs.writeFileSync(out,JSON.stringify(report,null,2)+'\n');console.log('PASS exact cross-platform QA package identity',JSON.stringify(report));
}
if(require.main===module)main();
module.exports={compare,selfTest};
