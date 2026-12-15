#!/usr/bin/env node
"use strict";
// Source-scope audit only. Never authorizes native audio, music or release.
// Run in a full checkout containing all three pinned commits:
// node tools/audit_sfx_release_projection.cjs
const {execFileSync}=require("node:child_process");
const SPEC={
  "refs": {
    "main": "b24c4c41435103534de470ebf3cb578387591f3c",
    "integrated": "b2ceb5a9c4bb1680f032bf634a5d9372c8129ff8",
    "projection": "56cf69c00de9cd98f0232eb7d9595c05c2b1f115"
  },
  "counts": {
    "main": 2094,
    "integrated": 2244,
    "projection": 2218
  },
  "mainToIntegrated": 196,
  "mainToProjection": 170,
  "projectionDelta": [
    {
      "path": ".github/workflows/android-playable-smoke-qa.yml",
      "before": "100644:0904b1af051f7e30407d93f5bab8267891be23f9",
      "after": "100644:3cf40ab7753c08b02b29bfaf2dafd744c508b88c"
    },
    {
      "path": ".github/workflows/sfx-android-archive-replay.yml",
      "before": "100644:b6101678d05b99d870b4050618a6e0363759d05d",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-android-touch-qa.yml",
      "before": "100644:606f507fc22ff7abc341c676c149baeb4d45740b",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-audio-main-tree-guard.yml",
      "before": "100644:af0ddd15bf49084700b6ef073bf671b743b5372d",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-combined-dual-abi.yml",
      "before": "100644:ac63ab089dcd88a2a7e39bdb1d6cf8713246c125",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-combined-package-replay.yml",
      "before": "100644:121b1e9ed8507e112cd8c6f4241d0d8c3040db83",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-composed-studio-qa.yml",
      "before": "100644:e25add049bed2dfabd51ecd81d23438b55c85530",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-foundation-v1.yml",
      "before": "100644:d7be0994d17b1495e72782c18a99c29ab93e306c",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-integrated-runtime-qa.yml",
      "before": "100644:cdcdd79808eac3a6d31f742957e55cfa88c18536",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-isolated-core.yml",
      "before": "100644:9f285c8b42ba25f9a6ac80c1741105314ba6e21b",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-isolated-web.yml",
      "before": "100644:ca165b48d637b35444ffc01f6033e5ffcea4dfc1",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-m02-native.yml",
      "before": "100644:e6930cb70bfc9bad7df54ce64b1ad7985fbd3ffb",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-m06-native.yml",
      "before": "100644:363a35a4837b0b3a2ea046af52f3f62cf8ec7348",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-m08-staged-native.yml",
      "before": "100644:f131bc0fea304474512595967592bee3aee97936",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-master-bus-order.yml",
      "before": "100644:01d394badc5e46de676bae1e26bd46fd7aeaf91a",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-naval-studio-pause.yml",
      "before": "100644:9f9908f4782ff5bf3a1c01966109b657a13fdcf2",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-populated-save-qa.yml",
      "before": "100644:07bdb4482fd7e33048a00e305c8b297d733f584b",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-preference-ui-qa.yml",
      "before": "100644:755c4c421bc8768ce3dfe7da4931a213053faead",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-transferred-voice-qa.yml",
      "before": "100644:d99ab5948548eb104f3a917c87b0fd151c55902b",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-unified-candidate-apk.yml",
      "before": "100644:591ee44e09c0ea4463982a78ca46116b95589f13",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-view-retirement.yml",
      "before": "100644:2454e3ba3b0d125e14786c20bdfae8b3cb9538ce",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-web-archive-replay.yml",
      "before": "100644:2ae0c2eb0ea938439ddc7f652d99dd92787d8166",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-web-native-history-replay.yml",
      "before": "100644:de610b6001e89dd2c33680d50cdc2fc344b0ab22",
      "after": null
    },
    {
      "path": ".github/workflows/sfx-web-naval-contract.yml",
      "before": "100644:c7c1d7c9c4cfad138496b2ef967b10710742142e",
      "after": null
    },
    {
      "path": "docs/SFX_DEVELOPMENT_V1.md",
      "before": "100644:95e55f642fd2e48db1f829b0cadddcd3bd8ffb4f",
      "after": "100644:79f7c7ac2723fd7979a1b786be622f23b03c8f6c"
    },
    {
      "path": "qa/audio-main-tree-reconciliation.json",
      "before": "100644:ff18740a9e05d488814ad05c582aad19982c43bc",
      "after": null
    },
    {
      "path": "qa/audio-naval-pages-launch.json",
      "before": "100644:5978a5000b0cbc38c5daff8dde2fba5e84508be6",
      "after": null
    },
    {
      "path": "qa/sfx-master-bus-web-audio-receipt.json",
      "before": "100644:37be1376b1fce44a416375c9cc4bbd5a02453ea3",
      "after": null
    },
    {
      "path": "tools/generate_sfx_composed_qa.cjs",
      "before": "100644:057441b9d46dda217629802f4d46c7e981c378d0",
      "after": "100644:c602b9c2c29582ab58f892538eb16b980cbf6779"
    }
  ],
  "legacyAssets": [
    {
      "path": "assets/audio/v1/attack.wav",
      "before": null,
      "after": "100644:07cc867dec32c253624de6514f69a3ad8c796cea"
    },
    {
      "path": "assets/audio/v1/battle_loop.wav",
      "before": null,
      "after": "100644:dbca5e752e8f4a1c165041be3e1018c0be6e3b4b"
    },
    {
      "path": "assets/audio/v1/campaign_loop.wav",
      "before": null,
      "after": "100644:d35936f50aa78594f84468c823579fa3dce51090"
    },
    {
      "path": "assets/audio/v1/defeat.wav",
      "before": null,
      "after": "100644:47e092f065d9edc2f0cc70af2660040f0b4a6a00"
    },
    {
      "path": "assets/audio/v1/impact.wav",
      "before": null,
      "after": "100644:be10ae390c4e4fde66e0b72c720e9ebdf5ed3af0"
    },
    {
      "path": "assets/audio/v1/menu_loop.wav",
      "before": null,
      "after": "100644:2ec63dc60ccc43fcfbd4ca327f3fb1478995d378"
    },
    {
      "path": "assets/audio/v1/move.wav",
      "before": null,
      "after": "100644:2beeff7f7a3e6f591bb3e12e4cd2fbae502f2abf"
    },
    {
      "path": "assets/audio/v1/turn.wav",
      "before": null,
      "after": "100644:1219ab0c82d6d4db4cee081fee71ea39c06e43cd"
    },
    {
      "path": "assets/audio/v1/ui_accept.wav",
      "before": null,
      "after": "100644:0749ba5057c3686c4ca7f75e6ead3cd30d127425"
    },
    {
      "path": "assets/audio/v1/ui_cancel.wav",
      "before": null,
      "after": "100644:66a965ad75e01cb91a99057ba751a1dcc77f6d0b"
    },
    {
      "path": "assets/audio/v1/ui_denied.wav",
      "before": null,
      "after": "100644:69597e3247d0c78fc95d75e4a7ee6139eab5d9dc"
    },
    {
      "path": "assets/audio/v1/victory.wav",
      "before": null,
      "after": "100644:3c01f31078e177000923ec167a1cace350f854de"
    }
  ],
  "provisionalMusic": [
    "assets/audio/v1/battle_loop.wav",
    "assets/audio/v1/campaign_loop.wav",
    "assets/audio/v1/menu_loop.wav"
  ],
  "legacyCues": [
    "assets/audio/v1/attack.wav",
    "assets/audio/v1/impact.wav",
    "assets/audio/v1/move.wav",
    "assets/audio/v1/turn.wav",
    "assets/audio/v1/ui_accept.wav",
    "assets/audio/v1/ui_cancel.wav",
    "assets/audio/v1/ui_denied.wav",
    "assets/audio/v1/victory.wav",
    "assets/audio/v1/defeat.wav"
  ]
};
function diff(a,b){return [...new Set([...a.keys(),...b.keys()])].sort().filter(k=>a.get(k)!==b.get(k)).map(path=>({path,before:a.get(path)||null,after:b.get(path)||null}));}
function audit(main,integrated,projection,spec){
 const fail=msg=>{throw new Error(msg);};
 for(const [key,t] of Object.entries({main,integrated,projection})){
   if(!(t instanceof Map)||t.size!==spec.counts[key])fail("Unexpected "+key+" tree count");
 }
 const delta=diff(integrated,projection);
 if(JSON.stringify(delta)!==JSON.stringify(spec.projectionDelta))fail("Projection scope or blob/mode drift");
 if(diff(main,integrated).length!==spec.mainToIntegrated||diff(main,projection).length!==spec.mainToProjection)fail("Base delta count drift");
 const assets=diff(main,projection).filter(x=>x.path.startsWith("assets/audio/"));
 if(JSON.stringify(assets)!==JSON.stringify(spec.legacyAssets))fail("Legacy/provisional asset drift");
 if(delta.some(x=>x.path.startsWith("scripts/")||x.path.startsWith("assets/")||x.path.startsWith("scenes/")||x.path==="project.godot"||x.path==="export_presets.cfg"))fail("Runtime drift");
 const workflows=diff(main,projection).filter(x=>x.path.startsWith(".github/workflows/"));
 if(workflows.map(x=>x.path).join("|")!==".github/workflows/android-debug-apk.yml|.github/workflows/android-playable-smoke-qa.yml"||workflows.some(x=>!x.before||!x.after))fail("Unexpected production workflow change");
 return {schema:1,source_scope_pass:true,release_authorized:false,native_audio_verified:false,refs:spec.refs,tracked_counts:spec.counts,main_to_integrated:spec.mainToIntegrated,main_to_projection:spec.mainToProjection,projection_delta:delta.length,excluded_candidate_workflows:delta.filter(x=>x.path.startsWith(".github/workflows/")&&!x.after).length,removed_historical_receipts:delta.filter(x=>x.path.startsWith("qa/")&&!x.after).length,unchanged_runtime_between_candidates:true,production_workflows:workflows.map(x=>x.path),provisional_music:spec.provisionalMusic,legacy_cues:spec.legacyCues,blockers:["provisional music remains in shared runtime","exact native Godot and composed evidence outstanding","main and integrated refs must be reconciled again if they move"]};
}
function mutationTests(m,i,p,spec){
 const cases=[
 ["runtime blob",q=>q.set("scripts/audio/SfxPlayerV1.gd","100644:"+"0".repeat(40))],
 ["runtime mode",q=>q.set("scripts/audio/SfxPlayerV1.gd",q.get("scripts/audio/SfxPlayerV1.gd").replace("100644","100755"))],
 ["restored candidate workflow",q=>{q.set(spec.projectionDelta.find(x=>x.path.includes("sfx-composed-studio")).path,i.get(spec.projectionDelta.find(x=>x.path.includes("sfx-composed-studio")).path));q.delete("docs/SFX_DEVELOPMENT_V1.md");}],
 ["provisional music swap",q=>q.set(spec.provisionalMusic[0],"100644:"+"1".repeat(40))],
 ["unexpected path",q=>{q.delete("docs/SFX_DEVELOPMENT_V1.md");q.set("assets/audio/v1/unreviewed.wav","100644:"+"2".repeat(40));}],
 ["changed package workflow",q=>q.set(".github/workflows/android-debug-apk.yml","100644:"+"3".repeat(40))],
 ["missing effect",q=>{q.delete(spec.legacyCues[0]);q.set("assets/audio/v1/unreviewed.wav","100644:"+"4".repeat(40));}],
 ["projection count",q=>q.delete("scripts/audio/SfxPlayerV1.gd")]
 ];
 return cases.map(([name,mutate])=>{const q=new Map(p);mutate(q);let rejected=false;try{audit(m,i,q,spec)}catch(e){rejected=true;}if(!rejected)throw Error("Accepted mutant: "+name);return name;});
}
function tree(ref){
  const raw=execFileSync("git",["ls-tree","-r","-z","--full-tree",ref],{encoding:"utf8",maxBuffer:16*1024*1024});
  const result=new Map();
  for(const row of raw.split("\0").filter(Boolean)){
    const tab=row.indexOf("\t");
    const meta=row.slice(0,tab).split(" ");
    const path=row.slice(tab+1);
    if(tab<0||meta.length!==3||result.has(path))throw Error("Malformed tree entry");
    result.set(path,meta[0]+":"+meta[2]);
  }
  return result;
}
if(require.main===module){
  try{
    const [m,i,p]=["main","integrated","projection"].map(k=>tree(SPEC.refs[k]));
    const report=audit(m,i,p,SPEC);
    report.rejected_mutants=mutationTests(m,i,p,SPEC);
    console.log(JSON.stringify(report,null,2));
  }catch(e){console.error("FAIL SFX projection: "+e.message);process.exitCode=1;}
}
module.exports={diff,audit,mutationTests,tree,SPEC};
