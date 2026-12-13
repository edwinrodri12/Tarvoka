#!/usr/bin/env node
"use strict";
// Read-only exact Git media inventory. PASS is not a rights clearance or APK receipt.
const SHA=/^[0-9a-f]{40}$/;
const MEDIA=/\.(?:png|webp|jpe?g|svg|ttf|otf|woff2?|wav|ogg|mp3|flac|opus|m4a|aac|aiff?|mid|midi|glb|gltf|fbx|obj|blend|mp4|webm|pck)$/i;
const PREFIXES={brand:"assets/branding/",factions:"assets/factions/",headquarters:"assets/buildings/hq_v15/",audio_candidate:"assets/audio/"};
const ok=(c,m)=>{if(!c)throw Error(m)};
const hash=v=>typeof v==="string"&&SHA.test(v);
const nonempty=v=>typeof v==="string"&&v.trim().length>0;
const obj=v=>v!==null&&typeof v==="object"&&!Array.isArray(v);
const count=v=>Number.isSafeInteger(v)&&v>=0;
const pathOK=p=>nonempty(p)&&!p.startsWith("/")&&!p.includes("\\")&&!/[\x00-\x1f\x7f]/.test(p)&&p.split("/").every(x=>x&&x!=="."&&x!=="..");
function index(snapshot){
    ok(obj(snapshot)&&hash(snapshot.source_commit)&&hash(snapshot.tree)&&snapshot.truncated===false&&Array.isArray(snapshot.entries),"Incomplete tree or malformed snapshot");
    const out=new Map();
    for(const e of snapshot.entries){
        ok(obj(e)&&pathOK(e.path)&&hash(e.sha)&&nonempty(e.mode)&&nonempty(e.type),"Malformed tree entry");
        ok(!out.has(e.path),"Duplicate tree entry: "+e.path);
        if(e.type==="blob")ok(count(e.size),"Invalid blob size: "+e.path);
        out.set(e.path,e);
    }
    return out;
}
function checkGroup(g,tree,seen){
    ok(obj(g)&&Object.hasOwn(PREFIXES,g.group),"Unknown group");
    ok(g.review_state==="documented_origin_not_commercial_clearance","Unsubstantiated rights state");
    ok(nonempty(g.documented_origin)&&Array.isArray(g.open_items)&&g.open_items.length>0&&g.open_items.every(nonempty),"Missing unresolved review");
    ok(Array.isArray(g.evidence)&&g.evidence.length>0&&Array.isArray(g.assets)&&g.assets.length>0,"Empty evidence or assets");
    const evidence=new Set();
    for(const row of g.evidence){
        ok(obj(row)&&pathOK(row.path)&&hash(row.git_blob),"Malformed evidence");
        ok(!evidence.has(row.path),"Duplicate evidence "+row.path);evidence.add(row.path);
        const actual=tree.get(row.path);
        ok(actual&&actual.type==="blob"&&["100644","100755"].includes(actual.mode)&&actual.sha===row.git_blob,"Evidence changed or missing: "+row.path);
    }
    let total=0;
    for(const row of g.assets){
        ok(obj(row)&&pathOK(row.path)&&row.path.startsWith(PREFIXES[g.group])&&MEDIA.test(row.path)&&hash(row.git_blob)&&count(row.bytes)&&row.bytes>0,"Malformed or misplaced media");
        ok(!seen.has(row.path),"Duplicate media: "+row.path);seen.add(row.path);
        const actual=tree.get(row.path);
        ok(actual&&actual.type==="blob"&&["100644","100755"].includes(actual.mode)&&actual.sha===row.git_blob&&actual.size===row.bytes,"Media changed or missing: "+row.path);
        total+=row.bytes;ok(count(total),"Unsafe byte sum");
    }
    ok(g.asset_count===g.assets.length&&g.bytes===total,"Group totals mismatch: "+g.group);
    return total;
}
function fullCoverage(tree,seen,filter){
    const actual=[...tree.values()].filter(e=>MEDIA.test(e.path)&&filter(e.path));
    ok(actual.every(e=>e.type==="blob"&&seen.has(e.path))&&actual.length===seen.size,"Unreviewed or missing media: "+actual.filter(e=>!seen.has(e.path)).map(e=>e.path).join(", "));
}
function verify(manifest,main,candidate,observedMain=main){
    ok(obj(manifest)&&manifest.schema===1&&obj(manifest.main)&&obj(manifest.candidate_audio),"Unsupported manifest schema");
    const m=manifest.main,c=manifest.candidate_audio,mi=index(main),ci=index(candidate),oi=index(observedMain);
    ok(m.source_commit===main.source_commit&&m.tree===main.tree&&c.source_commit===candidate.source_commit&&c.tree===candidate.tree,"Source commit/tree mismatch");
    ok(c.integrated===false&&c.group?.group==="audio_candidate","Candidate integration not established");
    ok(Array.isArray(m.groups)&&m.groups.length===3&&new Set(m.groups.map(g=>g.group)).size===3&&m.groups.every(g=>["brand","factions","headquarters"].includes(g.group)),"Main group coverage mismatch");
    const seen=new Set(),audio=new Set();
    const total=m.groups.reduce((n,g)=>n+checkGroup(g,mi,seen),0);
    const audioBytes=checkGroup(c.group,ci,audio);
    ok(m.media_count===seen.size&&m.bytes===total,"Main totals mismatch");
    fullCoverage(mi,seen,()=>true);fullCoverage(ci,audio,p=>p.startsWith("assets/audio/"));
    // Compare a later main independently: documentation-only advances are allowed
    // only when the full media set and every recorded evidence blob are unchanged.
    const issues=[];
    try{
        const observedSeen=new Set();
        for(const g of m.groups)checkGroup(g,oi,observedSeen);
        fullCoverage(oi,observedSeen,()=>true);
    }catch(e){issues.push(e.message);}
    const candidateMediaOnMain=[...audio].filter(p=>oi.has(p));
    return {scope:"exact_tracked_media_and_evidence_not_legal_clearance",main_source:main.source_commit,observed_main:observedMain.source_commit,candidate_source:candidate.source_commit,main_media:seen.size,main_bytes:total,candidate_audio:audio.size,candidate_audio_bytes:audioBytes,observed_main_matches_manifest:issues.length===0,observed_main_issues:issues,candidate_media_paths_on_observed_main:candidateMediaOnMain,commercial_rights_cleared:false,apk_verified:false};
}
module.exports={verify,MEDIA};
if(require.main===module){
    const fs=require("node:fs"),{execFileSync}=require("node:child_process");
    const git=args=>execFileSync("git",args,{encoding:"utf8",maxBuffer:32*1024*1024});
    const snapshot=ref=>{
        ok(nonempty(ref)&&!ref.startsWith("-"),"Invalid ref");
        const source_commit=git(["rev-parse","--verify",ref+"^{commit}"]).trim(),tree=git(["rev-parse","--verify",source_commit+"^{tree}"]).trim();
        const entries=git(["ls-tree","-rlz",source_commit]).split("\0").filter(Boolean).map(line=>{
            const split=line.indexOf("\t"),[mode,type,sha,size]=line.slice(0,split).trim().split(/\s+/);
            return {path:line.slice(split+1),mode,type,sha,size:size==="-"?null:Number(size)};
        });
        return {source_commit,tree,entries,truncated:false};
    };
    try{
        const args=process.argv.slice(2);
        ok(args.length===2,"Usage: node tools/audit_release_asset_provenance.cjs manifest.json observed-main-ref");
        const m=JSON.parse(fs.readFileSync(args[0],"utf8")),r=verify(m,snapshot(m.main.source_commit),snapshot(m.candidate_audio.source_commit),snapshot(args[1]));
        console.log(JSON.stringify(r,null,2));
        if(!r.observed_main_matches_manifest||r.candidate_media_paths_on_observed_main.length)process.exitCode=1;
    }catch(e){console.error(e.message);process.exitCode=2;}
}
