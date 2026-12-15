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
  return {positive:5,negative:mutations.length,suites:SUITES.length};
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
  const read=name=>{need(files.includes(prefix+name),"missing native evidence "+name);return run("unzip",["-p",zip,prefix+name]);};
  const rows=nativeEvidence(launch,read);
  const inventory=run("git",["-C",candidate,"ls-files","-z","--","*.gd","*.tscn","project.godot","assets/audio/v1/*","docs/sfx_pcm_v32_reference.json","tools/*.py","tools/*.cjs","tools/*.sh",".github/workflows/sfx-m08-staged-native.yml",".github/workflows/tarvoka-3d-pages.yml"]).split("\0").filter(Boolean).sort();
  need(equal([...rows.keys()].sort(),inventory),"native manifest coverage differs from exact checkout");
  const base=fs.realpathSync(candidate);
  for(const [name,digest] of rows){const file=fs.realpathSync(path.join(base,name));need(file.startsWith(base+path.sep)&&fs.statSync(file).isFile()&&sha(fs.readFileSync(file))===digest,"native source mismatch "+name);}
  const proof={status:"PASS_EXACT_NATIVE_PACKAGE_ELIGIBILITY",source_commit:launch.source_commit,source_tree:launch.source_tree,native_run_id:launch.native_run_id,native_artifact_id:launch.native_artifact.id,native_artifact_sha256:launch.native_artifact.zip_sha256,source_manifest_sha256:sha(Buffer.from(read("source.sha256"))),source_files:rows.size,suites:SUITES.length,master_native_corrected:true,physical_audio_tested:false,public_deploy:false,release_approved:false};
  fs.writeFileSync(path.join(out,"native-eligibility.json"),JSON.stringify(proof,null,2)+"\n");
  fs.writeFileSync(path.join(out,"native-source.sha256"),read("source.sha256"));
  if(process.env.GITHUB_OUTPUT)fs.appendFileSync(process.env.GITHUB_OUTPUT,"source="+launch.source_commit+"\n");
  console.log("PASS exact native package eligibility",JSON.stringify(proof));
}
if(require.main===module)main();
module.exports={validLaunch,validRun,validArtifact,verifySuites,parseManifest,masterProof,nativeEvidence,selfTest};
