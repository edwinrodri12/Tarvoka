#!/usr/bin/env node
// Package launch guard. No build or deployment on its own.
const fs=require("node:fs"),path=require("node:path"),cp=require("node:child_process"),crypto=require("node:crypto");
const PIN={
  "schema": 1,
  "status": "pending_native",
  "source_commit": "f1b2c7b2d517916dce1dd0df8f932f67231e72db",
  "source_tree": "291fe7aa0cdfae478ccc7f796c501955a660e925",
  "native_run_id": 49436172083,
  "native_artifact": null,
  "public_deploy": false
};
const SUITES=[
  "test_a04_combat_drone_v1",
  "test_a04_confirmed_actions",
  "test_a04_inspection_playback_v1",
  "test_a04_shared_studio_tactical",
  "test_bastion_v8_audio",
  "test_display_preferences",
  "test_m08_confirmed_motion_v1",
  "test_m08_live_map_v1",
  "test_m08_studio_controls_v1",
  "test_sfx_a04_studio",
  "test_sfx_a04_tactical",
  "test_sfx_a08_payload",
  "test_sfx_baked_bank",
  "test_sfx_foundation_v1",
  "test_sfx_isolated_core",
  "test_sfx_live_battle",
  "test_sfx_m02_studio",
  "test_sfx_m02_tactical",
  "test_sfx_m06_mixed_live",
  "test_sfx_m06_tactical",
  "test_sfx_m08_native_hit_wreck",
  "test_sfx_m08_preview",
  "test_sfx_m08_tactical_move",
  "test_sfx_master_bus_order",
  "test_sfx_mix_headroom",
  "test_sfx_native_controls",
  "test_sfx_native_wrecks",
  "test_sfx_naval_studio_pause",
  "test_sfx_populated_save_state",
  "test_sfx_service_studio",
  "test_sfx_shared_naval_studio",
  "test_sfx_unified_actual_main"
];
const ARTIFACT="tarvoka-reconciled-a04-m08-unified-audio-native";
const WORKFLOW="TARVOKA reconciled A04 M08 and unified audio native regression";
const BRANCH="qa/sfx-a04-reconciled-20261215";
function need(ok,why){if(!ok)throw Error(why);}
function equal(a,b){return JSON.stringify(a)===JSON.stringify(b);}
function validLaunch(x){
  need(x&&equal(Object.keys(x).sort(),Object.keys(PIN).sort()),"launch schema");
  need(x.schema===1&&x.status==="ready"&&x.public_deploy===false,"native launch not authorized");
  need(x.source_commit===PIN.source_commit&&x.source_tree===PIN.source_tree&&x.native_run_id===PIN.native_run_id,"wrong pinned source or native run");
  const a=x.native_artifact;
  need(a&&equal(Object.keys(a).sort(),["id","zip_sha256"])&&Number.isSafeInteger(a.id)&&a.id>0&&/^[a-f0-9]{64}$/.test(a.zip_sha256),"invalid native artifact identity");
}
function validRun(x,r){
  need(r&&r.id===x.native_run_id&&r.head_sha===x.source_commit&&r.head_branch===BRANCH&&r.name===WORKFLOW&&r.path===".github/workflows/sfx-m08-staged-native.yml"&&r.status==="completed"&&r.conclusion==="success","native run not successful/exact");
}
function validArtifact(x,a){
  need(a&&a.id===x.native_artifact.id&&a.name===ARTIFACT&&a.expired===false&&a.digest==="sha256:"+x.native_artifact.zip_sha256&&a.workflow_run?.id===x.native_run_id&&a.workflow_run?.head_sha===x.source_commit,"native artifact not exact");
}
function lines(s){need(typeof s==="string"&&s.trim().length>0,"empty evidence");return s.trimEnd().split("\n").map(x=>x.replace(/\r$/,""));}
function verifySuites(planned,executed,summary,inventory){
  need(equal(lines(planned).sort(),SUITES)&&equal(lines(executed).sort(),SUITES),"planned/executed suites differ");
  const rows=lines(summary);
  need(rows.every(x=>x.startsWith("PASS "))&&equal(rows.map(x=>x.slice(5)).sort(),SUITES),"native suite summary differs");
  need(equal(lines(inventory).sort(),SUITES.filter(x=>x.startsWith("test_sfx_"))),"SFX suite inventory differs");
}
function parseManifest(raw){
  const rows=new Map();
  for(const l of lines(raw)){
    const m=l.match(/^([a-f0-9]{64})  (.+)$/);
    need(m&&m[2].split("/").every(x=>x!==""&&x!=="."&&x!=="..")&&!m[2].includes("\\")&&!m[2].includes("\0")&&!rows.has(m[2]),"unsafe or duplicate source checksum");
    rows.set(m[2],m[1]);
  }
  return rows;
}
function masterProof(m){
  need(m&&m.legacy===false&&m.failures===0&&m.physical_audio_tested===false,"corrected native master not proved");
  const l=m.layout;
  need(l&&Number.isInteger(l.parent)&&l.parent>0&&["sfx","ambience","music","ui"].every(x=>Number.isInteger(l[x])&&l[x]>l.parent)&&new Set(Object.values(l)).size===5,"master routing order differs");
  need(Array.isArray(m.windows)&&m.windows.length===8,"master windows inventory");
  for(const [bus,cue] of [["TarvokaSFX","engine_tracked"],["TarvokaAmbience","rain"]]){
    const rows=m.windows.filter(x=>x.bus===bus&&x.cue===cue);
    need(equal(rows.map(x=>x.master).sort((a,b)=>a-b),[0,25,50,100]),"master levels differ");
    need(rows.every(x=>Number.isFinite(x.rms)&&x.rms>=0&&Number.isFinite(x.peak)&&x.peak>=x.rms&&Number.isInteger(x.frames)&&x.frames>0&&Number.isFinite(x.rate)&&x.rate>0),"invalid native float capture");
    const full=rows.find(x=>x.master===100).rms;
    need(full>0.001,"silent full volume");
    for(const x of rows)if(x.master===0)need(x.rms<=0.0001,"master mute leak");else need(Math.abs(x.rms/full-x.master/100)<0.12,"master gain mismatch");
  }
}
function nativeEvidence(x,read){
  need(read("source-commit.txt").trim()===x.source_commit,"native evidence commit differs");
  verifySuites(read("planned-suites.txt"),read("executed-suites.txt"),read("suite-summary.txt"),read("sfx-suite-inventory.txt"));
  need(lines(read("reconciliation-boundaries.log")).filter(x=>x.startsWith("PASS shared conflict mutation rejected ")).length===12,"missing overlap mutation evidence");
  masterProof(JSON.parse(read("master-gain.json")));
  return parseManifest(read("source.sha256"));
}
// Independently replay the exact native suite declarations and archived logs.
const HEADROOM=['idle','single_tank','eight_explosion_default','eight_explosion_max','eight_tank_max','eight_cannon_max_request','two_pools_tank','staggered_explosion','mixed_with_rain','muted','restored_idle'];
const PCM_ID='d134a4239abe4e5b492a7aff60477e6e217922d1cef777346f23a24083ad8661';
const ERRORS=/SCRIPT ERROR:|ERROR:|Parse Error:|Assertion failed|ObjectDB instances leaked|resources still in use/;
const CONFLICTS=['@header','@header','_confirm_3d_order','_display_role','_process','_set_damage','_studio_quick_stop','_studio_run_animation','_switch_category','close_view','open_from_board','open_from_state'].sort();
function suitePatterns(workflow){
  const rows=new Map();
  for(const line of workflow.split('\n')){
    if(!/^          native test_/.test(line))continue;
    const m=line.match(/^          native (test_[a-z0-9_]+) '([^']+)' (headless|display)(?: "\$P")?$/);
    need(m&&!rows.has(m[1]),'invalid or duplicate native suite declaration');
    rows.set(m[1],m[2]);
  }
  need(equal([...rows.keys()].sort(),SUITES),'native workflow suite inventory differs');
  return rows;
}
function verifyNativeLogs(workflow,read){
  const patterns=suitePatterns(workflow);
  for(const [suite,pattern] of patterns){
    const log=read(suite+'.log');
    need(new RegExp(pattern,'m').test(log)&&!ERRORS.test(log),'native suite log missing/failing '+suite);
  }
  need(read('test_display_preferences.log').includes('PASS persistent display preferences:'),'display preference receipt missing');
  for(const name of ['import','bake','atlas','atlas-import','isolated-import','isolated-bake']){
    const log=read(name+'.log');
    need(!ERRORS.test(log)&&!log.includes('Import failed'),'native preparation failed '+name);
    if(name.endsWith('bake'))need(log.includes('PASS SFX baked resources: 67 cues, 18 loops, 3352912 PCM bytes'),'bank bake receipt missing '+name);
  }
  need(read('pages-yaml.log').includes('PASS Pages strict YAML, unique keys, exact branch isolation'),'strict Pages validation missing');
  const overlap=lines(read('reconciliation-boundaries.log'));
  const names=overlap.filter(x=>x.startsWith('PASS shared conflict mutation rejected ')).map(x=>x.slice('PASS shared conflict mutation rejected '.length));
  need(equal(names.sort(),CONFLICTS),'overlap mutation identities differ');
  need(overlap.some(x=>x.startsWith('PASS negative route mutation rejected')),'route mutation proof missing');
  return patterns.size;
}
function pcmProof(p,ref,hash){
  need(ref.schema===1&&ref.sample_rate===22050&&ref.count===67&&ref.pcm_bytes===3352912&&ref.identity_sha256===PCM_ID,'wrong certified PCM reference');
  need(p.schema===1&&p.sample_rate===22050&&p.count===67&&p.pcm_bytes===3352912&&p.loops===18&&p.reference_comparison===true&&p.baked_comparison===true&&p.identity_sha256===PCM_ID,'native PCM receipt differs');
  const names=Object.keys(p.cues).sort();
  need(names.length===67&&names.every(n=>/^[a-z0-9_]+$/.test(n)),'PCM cue inventory differs');
  const ordered={};let total=0;
  for(const n of names){
    const row=p.cues[n];
    need(equal(Object.keys(row).sort(),['bytes','pcm_sha256'])&&Number.isSafeInteger(row.bytes)&&row.bytes>0&&row.bytes%2===0&&/^[a-f0-9]{64}$/.test(row.pcm_sha256),'invalid PCM cue receipt '+n);
    ordered[n]={bytes:row.bytes,pcm_sha256:row.pcm_sha256};total+=row.bytes;
  }
  need(total===3352912&&hash(JSON.stringify(ordered))===PCM_ID,'native PCM canonical digest differs');
}
function headroomProof(h){
  need(h.status==='PASS_CAPTURE_INTEGRITY'&&equal(h.overrange_scenarios,[])&&equal(h.near_fullscale_scenarios,[]),'native headroom not proved');
  need(Array.isArray(h.windows)&&equal(h.windows.map(r=>r.name),HEADROOM),'headroom window inventory differs');
  for(const r of h.windows){
    need(r.quiet===['idle','muted','restored_idle'].includes(r.name),'wrong headroom scenario '+r.name);
    need(Number.isFinite(r.peak)&&r.peak>=0&&r.peak<=.90&&Number.isFinite(r.rms)&&r.rms>=0&&r.rms<=r.peak+1e-8&&r.overrange_frames===0&&r.near_fullscale_frames===0&&Number.isSafeInteger(r.frames)&&r.frames>0&&Number.isFinite(r.rate)&&r.rate>=22050&&r.rate<=192000&&/^[a-f0-9]{64}$/.test(r.sha256),'invalid native headroom '+r.name);
    if(r.quiet)need(r.peak<=.0001,'native idle leak '+r.name);
    else need(r.peak>=.01&&r.rms>=.0003,'native signal missing '+r.name);
  }
}
function replaySelfTest(){
  const workflow=SUITES.map(n=>"          native "+n+" 'PASS fixture' display").join('\n');
  const files=Object.fromEntries(SUITES.map(n=>[n+'.log','PASS fixture']));
  files['test_display_preferences.log']+='\nPASS persistent display preferences: fixture';
  for(const n of ['import','bake','atlas','atlas-import','isolated-import','isolated-bake'])files[n+'.log']='PASS SFX baked resources: 67 cues, 18 loops, 3352912 PCM bytes';
  files['pages-yaml.log']='PASS Pages strict YAML, unique keys, exact branch isolation';
  files['reconciliation-boundaries.log']=CONFLICTS.map(n=>'PASS shared conflict mutation rejected '+n).join('\n')+'\nPASS negative route mutation rejected';
  const reader=n=>{need(Object.hasOwn(files,n),'missing '+n);return files[n];};
  need(verifyNativeLogs(workflow,reader)===32,'valid log fixture');
  const ref={schema:1,sample_rate:22050,count:67,pcm_bytes:3352912,identity_sha256:PCM_ID};
  const p={...ref,loops:18,reference_comparison:true,baked_comparison:true,cues:{}};
  for(let i=0;i<67;i++)p.cues['cue_'+String(i).padStart(2,'0')]={bytes:i===66?3352912-66*50000:50000,pcm_sha256:'a'.repeat(64)};
  // Fixture-only digest oracle; production always uses SHA-256.
  const fixtureHash=s=>s===JSON.stringify(p.cues)?PCM_ID:'wrong';
  pcmProof(p,ref,fixtureHash);
  const h={status:'PASS_CAPTURE_INTEGRITY',overrange_scenarios:[],near_fullscale_scenarios:[],windows:HEADROOM.map(name=>{const quiet=['idle','muted','restored_idle'].includes(name);return {name,quiet,peak:quiet?0:.5,rms:quiet?0:.01,overrange_frames:0,near_fullscale_frames:0,frames:48000,rate:48000,sha256:'b'.repeat(64)};})};
  headroomProof(h);
  const tests=[
    ()=>verifyNativeLogs(workflow.replace('PASS fixture','FAIL fixture'),reader),
    ()=>verifyNativeLogs(workflow,n=>n===SUITES[0]+'.log'?'PASS fixture\nERROR: regression':reader(n)),
    ()=>verifyNativeLogs(workflow,n=>n==='test_display_preferences.log'?'PASS fixture':reader(n)),
    ()=>verifyNativeLogs(workflow,n=>n==='isolated-bake.log'?'not baked':reader(n)),
    ()=>verifyNativeLogs(workflow,n=>n==='reconciliation-boundaries.log'?reader(n).replace('_confirm_3d_order','wrong'):reader(n)),
    ()=>pcmProof({...p,loops:17},ref,fixtureHash),
    ()=>pcmProof({...p,cues:{...p.cues,cue_00:{bytes:50002,pcm_sha256:'a'.repeat(64)}}},ref,fixtureHash),
    ()=>pcmProof({...p,cues:{...p.cues,cue_00:{bytes:50000,pcm_sha256:'c'.repeat(64)}}},ref,fixtureHash),
    ()=>headroomProof({...h,windows:h.windows.slice(1)}),
    ()=>headroomProof({...h,windows:h.windows.map((r,i)=>i? r:{...r,peak:.91})}),
    ()=>headroomProof({...h,windows:h.windows.map((r,i)=>i? r:{...r,quiet:false})}),
    ()=>headroomProof({...h,overrange_scenarios:['idle']})
  ];
  for(const fn of tests){let rejected=false;try{fn()}catch{rejected=true}need(rejected,'invalid native replay accepted');}
  return {positive:3,negative:tests.length};
}

function selfTest(){
  const x={...PIN,status:"ready",native_artifact:{id:123,zip_sha256:"a".repeat(64)}};
  const run={id:x.native_run_id,head_sha:x.source_commit,head_branch:BRANCH,name:WORKFLOW,path:".github/workflows/sfx-m08-staged-native.yml",status:"completed",conclusion:"success"};
  const artifact={id:123,name:ARTIFACT,expired:false,digest:"sha256:"+"a".repeat(64),workflow_run:{id:x.native_run_id,head_sha:x.source_commit}};
  const m={legacy:false,failures:0,physical_audio_tested:false,layout:{parent:1,sfx:2,ambience:3,music:4,ui:5},windows:[]};
  for(const [bus,cue] of [["TarvokaSFX","engine_tracked"],["TarvokaAmbience","rain"]])for(const master of [100,50,25,0])m.windows.push({bus,cue,master,rms:master/1000,peak:master/500,frames:4800,rate:48000});
  const sorted=SUITES.join("\n")+"\n",summary=SUITES.map(n=>"PASS "+n).join("\n")+"\n",inventory=SUITES.filter(n=>n.startsWith("test_sfx_")).join("\n")+"\n";
  validLaunch(x);validRun(x,run);validArtifact(x,artifact);verifySuites(sorted,sorted,summary,inventory);masterProof(m);
  const mutations=[
    ()=>validLaunch(PIN),()=>validLaunch({...x,public_deploy:true}),()=>validLaunch({...x,source_commit:"b".repeat(40)}),()=>validLaunch({...x,native_run_id:49426463750}),
    ()=>validRun(x,{...run,status:"queued"}),()=>validRun(x,{...run,conclusion:"failure"}),()=>validRun(x,{...run,head_sha:"b".repeat(40)}),()=>validRun(x,{...run,path:"wrong.yml"}),
    ()=>validArtifact(x,{...artifact,expired:true}),()=>validArtifact(x,{...artifact,digest:"sha256:"+"b".repeat(64)}),()=>validArtifact(x,{...artifact,workflow_run:{...artifact.workflow_run,id:1}}),
    ()=>verifySuites(sorted,sorted.replace(SUITES[0],SUITES[1]),summary,inventory),()=>verifySuites(sorted,sorted,summary.replace("PASS ","FAIL "),inventory),()=>verifySuites(sorted,sorted,summary,inventory.replace("test_sfx_","wrong_")),
    ()=>parseManifest("a".repeat(64)+"  ../evil"),()=>parseManifest(("a".repeat(64)+"  a\n").repeat(2)),()=>parseManifest("bad  path"),
    ()=>masterProof({...m,legacy:true}),()=>masterProof({...m,layout:{...m.layout,sfx:0}}),()=>masterProof({...m,windows:m.windows.slice(1)}),
    ()=>masterProof({...m,windows:m.windows.map(r=>r.master===0?{...r,rms:.01}:r)}),()=>masterProof({...m,windows:m.windows.map(r=>r.master===50?{...r,rms:.09}:r)})
  ];
  for(const [i,fn] of mutations.entries()){let rejected=false;try{fn()}catch{rejected=true}need(rejected,"negative launch case accepted "+i);}
  const replay=replaySelfTest();return {positive:5+replay.positive,negative:mutations.length+replay.negative,suites:SUITES.length};
}

const sha=bytes=>crypto.createHash("sha256").update(bytes).digest("hex");
const run=(exe,args,options={})=>cp.execFileSync(exe,args,{encoding:"utf8",maxBuffer:32*1024*1024,...options});
const api=endpoint=>JSON.parse(run("gh",["api","repos/edwinrodri12/Tarvoka/actions/"+endpoint]));
function main(){
  if(process.argv.includes("--self-test")){console.log("PASS native package preflight self-test",JSON.stringify(selfTest()));return;}
  const [launchFile,candidate,out]=process.argv.slice(2);
  need(launchFile&&candidate&&out,"usage: guard launch.json exact-checkout output-dir");
  const launch=JSON.parse(fs.readFileSync(launchFile,"utf8"));validLaunch(launch);
  const git=(...args)=>run("git",["-C",candidate,...args]).trim();
  need(git("rev-parse","HEAD")===launch.source_commit&&git("rev-parse","HEAD^{tree}")===launch.source_tree,"wrong candidate checkout");
  need(git("status","--porcelain")==="","candidate checkout not clean");
  validRun(launch,api("runs/"+launch.native_run_id));
  validArtifact(launch,api("artifacts/"+launch.native_artifact.id));
  fs.mkdirSync(out,{recursive:true});
  const zip=path.join(out,"native-evidence.zip");
  const fd=fs.openSync(zip,"wx");try{cp.execFileSync("gh",["api","repos/edwinrodri12/Tarvoka/actions/artifacts/"+launch.native_artifact.id+"/zip"],{stdio:["ignore",fd,"inherit"]});}finally{fs.closeSync(fd);}
  need(run("sha256sum",[zip]).split(/\s+/)[0]===launch.native_artifact.zip_sha256,"native evidence archive hash mismatch");
  const files=lines(run("unzip",["-Z1",zip]));
  need(new Set(files).size===files.length&&files.every(n=>!n.startsWith("/")&&!n.includes("\\")&&!n.split("/").includes("..")),"unsafe native archive inventory");
  const root=files.filter(n=>n==="source-commit.txt"||n==="evidence/source-commit.txt");
  need(root.length===1,"ambiguous native evidence root");
  const prefix=root[0].slice(0,-"source-commit.txt".length);
  const readBytes=name=>{need(files.includes(prefix+name),"missing native evidence "+name);return cp.execFileSync("unzip",["-p",zip,prefix+name],{maxBuffer:32*1024*1024});};
  const read=name=>readBytes(name).toString("utf8");
  const rows=nativeEvidence(launch,read);
  const inventory=run("git",["-C",candidate,"ls-files","-z","--","*.gd","*.tscn","project.godot","assets/audio/v1/*","docs/sfx_pcm_v32_reference.json","tools/*.py","tools/*.cjs","tools/*.sh",".github/workflows/sfx-m08-staged-native.yml",".github/workflows/tarvoka-3d-pages.yml"]).split("\0").filter(Boolean).sort();
  need(equal([...rows.keys()].sort(),inventory),"native manifest coverage differs from exact checkout");
  const base=fs.realpathSync(candidate);
  for(const [name,digest] of rows){const file=fs.realpathSync(path.join(base,name));need(file.startsWith(base+path.sep)&&fs.statSync(file).isFile()&&sha(fs.readFileSync(file))===digest,"native source mismatch "+name);}
  const nativeLogs=verifyNativeLogs(fs.readFileSync(path.join(base,".github/workflows/sfx-m08-staged-native.yml"),"utf8"),read);
  const isolated="isolated-receipts/";
  const pcm=JSON.parse(read(isolated+"pcm-identity.json"));
  pcmProof(pcm,JSON.parse(fs.readFileSync(path.join(base,"docs/sfx_pcm_v32_reference.json"),"utf8")),sha);
  const originalHeadroom=JSON.parse(read(isolated+"headroom-independent.json"));
  headroomProof(originalHeadroom);
  const replayRoot=path.join(out,"headroom-replay");
  fs.mkdirSync(replayRoot);
  fs.writeFileSync(path.join(replayRoot,"headroom.json"),readBytes(isolated+"headroom.json"));
  for(const name of HEADROOM){
    const filename="headroom_"+name+".f32le";
    fs.writeFileSync(path.join(replayRoot,filename),readBytes(isolated+filename));
  }
  const replayLog=run("python3",[path.join(base,"tools/audit_sfx_mix_headroom.py"),replayRoot,"--require-headroom"]);
  const replay=JSON.parse(fs.readFileSync(path.join(replayRoot,"headroom-independent.json"),"utf8"));
  headroomProof(replay);
  need(equal(replay,originalHeadroom),"independent native headroom replay differs from archived receipt");
  fs.writeFileSync(path.join(out,"native-headroom-replay.log"),replayLog);
  const replayBytes=JSON.stringify(replay,null,2)+"\n";
  fs.writeFileSync(path.join(out,"native-headroom-replay.json"),replayBytes);
  const proof={status:"PASS_EXACT_NATIVE_PACKAGE_ELIGIBILITY",source_commit:launch.source_commit,source_tree:launch.source_tree,native_run_id:launch.native_run_id,native_artifact_id:launch.native_artifact.id,native_artifact_sha256:launch.native_artifact.zip_sha256,source_manifest_sha256:sha(Buffer.from(read("source.sha256"))),source_files:rows.size,suites:SUITES.length,native_logs:nativeLogs,native_pcm_identity:PCM_ID,native_headroom_windows:HEADROOM.length,native_headroom_replayed:true,native_headroom_sha256:sha(replayBytes),master_native_corrected:true,physical_audio_tested:false,public_deploy:false,release_approved:false};
  fs.writeFileSync(path.join(out,"native-eligibility.json"),JSON.stringify(proof,null,2)+"\n");
  fs.writeFileSync(path.join(out,"native-source.sha256"),read("source.sha256"));
  if(process.env.GITHUB_OUTPUT)fs.appendFileSync(process.env.GITHUB_OUTPUT,"source="+launch.source_commit+"\n");
  console.log("PASS exact native package eligibility",JSON.stringify(proof));
}
if(require.main===module)main();
module.exports={validLaunch,validRun,validArtifact,verifySuites,parseManifest,masterProof,nativeEvidence,suitePatterns,verifyNativeLogs,pcmProof,headroomProof,selfTest};
