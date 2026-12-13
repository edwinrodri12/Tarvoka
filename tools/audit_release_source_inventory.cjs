#!/usr/bin/env node
"use strict";
// Read-only static release inventory from an exact Git commit, not the worktree.
// No engine, artifact, artwork approval, or deployment claim.
const SOURCE_PATHS = {
  "families": "scripts/core/UnitFamilies.gd",
  "arsenal": "scripts/core/ModernArsenal.gd",
  "roles": "scripts/core/UnitRoles.gd",
  "models": "scripts/ui/UnitModels3D.gd",
  "terrain": "scripts/ui/BattleTerrain3D.gd",
  "campaign": "scripts/core/CampaignScenarioCatalog.gd",
  "progression": "scripts/core/CampaignProgression.gd",
  "campaign_routes": "tests/campaign_operation_routes.gd",
  "campaign_playtest": "tests/test_playable_campaign_operations.gd",
  "campaign_workflow": ".github/workflows/playable-campaign-c08.yml",
  "settings": "scripts/ui/SettingsHomeScreen.gd",
  "prefs": "scripts/ui/DisplayPreferences.gd"
};
const OPTIONAL_SOURCE_PATHS = {
  audio_prefs: "scripts/audio/AudioPreferences.gd",
  audio_bridge: "scripts/audio/MainAudioBridge.gd",
  audio_director: "scripts/audio/AudioDirector.gd",
  main_scene: "scenes/Main.tscn"
};
function audit(s,files) {
    const requireFact=(ok,msg)=>{if(!ok)throw Error(msg)};
    const unique=(a,label)=>{requireFact(new Set(a).size===a.length,"Duplicate "+label);return a};
    const array=(source,key)=>{
        const m=source.match(new RegExp("^const "+key+"\\s*:?=\\s*\\[([\\s\\S]*?)\\]","m"));
        requireFact(m,"Missing array "+key);
        const out=[...m[1].matchAll(/"([^"]+)"/g)].map(x=>x[1]);
        requireFact(out.length>0,"Empty "+key);
        return unique(out,key);
    };
    const pairs=(matches)=>matches.map(m=>[m[1],m[2]]);
    const base=s.families.match(/^const BASE_CODES\s*:=\s*\{([^}]+)\}/m);
    requireFact(base,"Missing BASE_CODES");
    const codes=[...pairs([...base[1].matchAll(/"([^"]+)":"([^"]+)"/g)]),...pairs([...s.arsenal.matchAll(/"([^"]+)":\s*\{"code":"([^"]+)"/g)])];
    unique(codes.map(x=>x[0]),"legacy role");
    unique(codes.map(x=>x[1]),"legacy code");
    const logical=unique([...array(s.roles,"ORDER"),...array(s.arsenal,"ORDER")],"logical role");
    requireFact(codes.length===logical.length&&logical.every(role=>codes.some(x=>x[0]===role)),"Role/code coverage mismatch");
    const active=array(s.families,"ACTIVE"),visual=array(s.models,"ROLES");
    const roleFor=new Map(codes.map(([role,code])=>[code,role]));
    requireFact(active.every(code=>roleFor.has(code)),"Family missing logical role");
    const start=s.terrain.indexOf("var patrol_visible"),end=s.terrain.indexOf("var altitude: float = 2.45",start);
    requireFact(start>=0&&end>start,"Battle model allocation markers changed");
    const block=s.terrain.slice(start,end);
    requireFact(block.includes("Models.supports(role)")&&block.includes("if model == null:")&&block.includes("CylinderMesh.new()"),"Generic allocation contract changed");
    const routes=new Map();
    for(const m of block.matchAll(/^ {8}(?:if|elif) role\s*==\s*"([^"]+)"([^\n]*):\s*$/gm)){
        requireFact(!routes.has(m[1]),"Duplicate explicit battle route");
        routes.set(m[1],m[2].trim());
    }
    const families=active.map(code=>{
        const role=roleFor.get(code),condition=routes.get(role);
        return {code,role,factory_literal:visual.includes(role),battle_path:condition!==undefined?(condition.includes("MAX_DETAILED_UNITS")?"explicit_slot_limited":condition===""?"explicit":"explicit_conditional"):visual.includes(role)?"generic_slot_limited":"no_direct_route"};
    });
    // An art route for a profile does not establish coverage of its base family.
    const variantBlock=s.families.match(/^const VARIANTS\s*:=\s*\{([\s\S]*?)^\}/m);
    requireFact(variantBlock,"Missing variant registry");
    const variants=[...variantBlock[1].matchAll(/"([^"]+)"\s*:\s*\["([^"]+)","([^"]+)"\]/g)].map(m=>({code:m[1],family_code:m[2],profile_id:m[3]}));
    unique(variants.map(v=>v.code),"variant code");
    requireFact(variants.every(v=>roleFor.has(v.code)&&active.includes(v.family_code)&&!active.includes(v.code)),"Invalid variant family mapping");
    requireFact(logical.length===active.length+variants.length,"Unclassified legacy role");
    const variantByCode=new Map(variants.map(v=>[v.code,v]));
    const allRoles=codes.map(([role,code])=>{
        const variant=variantByCode.get(code),condition=routes.get(role);
        requireFact(active.includes(code)||variant,"Unclassified role "+role);
        return {code,role,family_code:variant?variant.family_code:code,profile_id:variant?variant.profile_id:"base",factory_literal:visual.includes(role),battle_path:condition!==undefined?(condition.includes("MAX_DETAILED_UNITS")?"explicit_slot_limited":condition===""?"explicit":"explicit_conditional"):visual.includes(role)?"generic_slot_limited":"no_direct_route"};
    });
    const candidateAliases=[["G04","piercer","infantry_antitank"],["G11","artillery","mlrs"],["G15","ew","ew_mobile"],["G16","logistics","logistics_mobile"]];
    const aliases=candidateAliases.filter(([code,role,art])=>families.some(x=>x.code===code&&x.role===role&&x.battle_path==="no_direct_route")&&visual.includes(art)).map(([code,role,art])=>({code,role,art,action:"inspect mapping; not automatically approved"}));
    const chapterCount=s.progression.match(/^const CHAPTER_COUNT\s*:=\s*(\d+)/m);
    requireFact(chapterCount,"Missing chapter count");
    const chapterScenes=unique(files.map(path=>path.match(/^scenes\/CampaignChapter(\d+)\.tscn$/)).filter(Boolean).map(x=>Number(x[1])),"chapter scene").sort((a,b)=>a-b);
    const missingChapters=Array.from({length:Number(chapterCount[1])},(_,i)=>i+1).filter(i=>!chapterScenes.includes(i));
    const catalogStart=s.campaign.match(/^const FIRST_CHAPTER\s*:=\s*(\d+)/m);
    const catalogEnd=s.campaign.match(/^const LAST_CHAPTER\s*:=\s*(\d+)/m);
    requireFact(catalogStart&&catalogEnd,"Missing common campaign range");
    const catalogIds=unique([...s.campaign.matchAll(/^ {4}(\d+):(?:preload\(|\{)/gm)].map(m=>Number(m[1])),"campaign catalog ID").sort((a,b)=>a-b);
    const missingCatalog=Array.from({length:Number(catalogEnd[1])-Number(catalogStart[1])+1},(_,i)=>i+Number(catalogStart[1])).filter(i=>!catalogIds.includes(i));
    // Static campaign contract, explicitly not a successful playthrough.
    const timeline=(name)=>{
        const m=s.progression.match(new RegExp("^const "+name+"\\s*:=\\s*\\{([^}]+)\\}","m"));
        requireFact(m,"Missing timeline "+name);
        const rows=[...m[1].matchAll(/(\d+)\s*:\s*"([^"]+)"/g)].map(x=>({chapter:Number(x[1]),code:x[2]}));
        unique(rows.map(x=>x.chapter),name+" chapter");
        unique(rows.map(x=>x.code),name+" code");
        requireFact(rows.every(x=>x.chapter>=1&&x.chapter<=Number(chapterCount[1])),"Timeline chapter outside range");
        return rows;
    };
    const familyTimeline=timeline("FAMILY_INTRODUCTIONS"),profileTimeline=timeline("PROFILE_INTRODUCTIONS"),conditionalTimeline=timeline("CONDITIONAL_INTRODUCTIONS");
    const sameSet=(a,b)=>a.length===b.length&&a.every(x=>b.includes(x));
    requireFact(sameSet(familyTimeline.map(x=>x.code),active),"Family timeline mismatch");
    requireFact(sameSet(profileTimeline.map(x=>x.code),variants.map(x=>x.code)),"Profile timeline mismatch");
    const operationBlock=s.campaign.match(/^const OPERATIONS\s*:=\s*\{([\s\S]*?)^\}/m);
    requireFact(operationBlock,"Missing operation registry");
    const operationRows=[...operationBlock[1].matchAll(/^ {4}(\d+):preload\("res:\/\/([^"]+)"\)/gm)].map(x=>({chapter:Number(x[1]),source:x[2]}));
    const operationIds=unique(operationRows.map(x=>x.chapter),"operation chapter").sort((a,b)=>a-b);
    requireFact(operationRows.length>0,"Empty operation registry");
    const routeBlock=s.campaign_routes.match(/^const ROUTES\s*:=\s*\{([\s\S]*?)^\}/m);
    requireFact(routeBlock,"Missing operation routes");
    const routeRows=[...routeBlock[1].matchAll(/^ {4}(\d+):(\[[\s\S]*?\])/gm)].map(x=>{
        const orders=JSON.parse(x[2]);
        requireFact(Array.isArray(orders)&&orders.length>0&&orders.every(v=>typeof v==="string"&&v.trim().length>0),"Invalid operation route "+x[1]);
        return {chapter:Number(x[1]),orders:orders.length};
    });
    const routeIds=unique(routeRows.map(x=>x.chapter),"operation route chapter").sort((a,b)=>a-b);
    const invalidScenePaths=files.filter(p=>{const m=p.match(/^scenes\/CampaignChapter(\d+)\.tscn$/);return m&&(Number(m[1])<1||Number(m[1])>Number(chapterCount[1])||m[1]!==String(Number(m[1])).padStart(2,"0"));});
    const sourceCoverage={
        planned_families:familyTimeline,planned_profiles:profileTimeline,planned_conditional:conditionalTimeline,
        invalid_scene_paths:invalidScenePaths,
        unexpected_catalog_ids:catalogIds.filter(i=>i<Number(catalogStart[1])||i>Number(catalogEnd[1])),
        operation_ids:operationIds,operation_routes:routeRows,
        missing_operation_routes:operationIds.filter(i=>!routeIds.includes(i)),
        unexpected_operation_routes:routeIds.filter(i=>!operationIds.includes(i)),
        missing_operation_sources:operationRows.filter(x=>!files.includes(x.source)),
        journey_test_source_present:s.campaign_playtest.includes("Journey.through_orders()")&&s.campaign_playtest.includes('progress["completed"] == range(1,51)')&&s.campaign_playtest.includes('Ledger.snapshot()["completed"] == range(1,51)'),
        workflow_invokes_journey:/^\s+tests\/test_playable_campaign_operations\.gd 2>&1/m.test(s.campaign_workflow),
        workflow_requires_journey_receipt:s.campaign_workflow.includes("--require-receipt tests/test_playable_campaign_operations.gd 'PASS playable operations: consecutive gates, support input, resume and archives'"),
        workflow_has_manual_dispatch:/^ {2}workflow_dispatch:/m.test(s.campaign_workflow),
        workflow_has_push_trigger:/^ {2}push:/m.test(s.campaign_workflow),
        runtime_certified:false
    };
    const audioFiles=files.filter(path=>/\.(?:wav|ogg|mp3|flac|opus|m4a|aac|aiff?|mid|midi)$/i.test(path));
    const audioNamed=files.filter(path=>/^(?:scripts|scenes|assets|tests)\//.test(path)&&/audio|music|sound/i.test(path));
    const prefs=array(s.prefs,"FIELDS");
    const audioControls=prefs.filter(key=>/audio|music|sound|volume|mute/i.test(key));
    const standaloneAudioKeys=s.audio_prefs?array(s.audio_prefs,"FIELDS"):[];
    const audioBridgeReferenced=Boolean(s.main_scene&&s.main_scene.includes('res://scripts/audio/MainAudioBridge.gd'));
    const audioBindingFound=Boolean(s.audio_bridge&&s.audio_director&&s.settings.includes("func bind_audio")&&s.audio_bridge.includes('tactical_action_committed')&&s.audio_bridge.includes('set_context('));
    const missingAudioSources=Object.entries(OPTIONAL_SOURCE_PATHS).filter(([key,p])=>files.includes(p)&&!s[key]).map(([key,p])=>p);
    requireFact(missingAudioSources.length===0,"Optional audio source exists but was not read: "+missingAudioSources.join(", "));

    const proposed=s.families.match(/^const PROPOSED_NAVAL_LOGISTICS\s*:=\s*"([^"]+)"/m);
    requireFact(proposed,"Missing conditional family marker");
    requireFact(!active.includes(proposed[1]),"Proposed family now active; review audit");
    requireFact(sameSet(conditionalTimeline.map(x=>x.code),[proposed[1]]),"Conditional timeline mismatch");
    return {scope:"static_source_inventory_only_not_runtime_or_art_approval",logical_roles:logical.length,active_families:active.length,proposed_family:proposed[1],factory_literals:visual.length,families,all_roles:allRoles,candidate_aliases:aliases,campaign:{declared_chapters:Number(chapterCount[1]),scene_ids:chapterScenes,missing:missingChapters,common_catalog_ids:catalogIds,common_catalog_missing:missingCatalog,source_coverage:sourceCoverage},audio:{media_files:audioFiles,named_paths:audioNamed,display_preference_keys:prefs,audio_preference_keys:audioControls,standalone_audio_preference_keys:standaloneAudioKeys,main_audio_bridge_reference:audioBridgeReferenced,source_audio_binding:audioBindingFound,settings_audio_term_lines:s.settings.split("\n").filter(line=>/\b(?:audio|music|sound|volume|mute|sonido|música|musica|volumen|silencio)\b/i.test(line))},limits:["Direct source allocation only; does not resolve dynamic aliases, external publishing overlays or branch candidates.","A scene file is not a completed playthrough.","Audio filename search does not prove absence of procedural audio.","No engine, hardware, public deployment or commercial certification."]};
}

module.exports = {audit, SOURCE_PATHS, OPTIONAL_SOURCE_PATHS};
if (require.main === module) {
    const {execFileSync}=require("node:child_process");
    const git=(args)=>execFileSync("git",args,{encoding:"utf8",maxBuffer:16*1024*1024});
    const ref=process.argv[2]||"HEAD";
    const sha=git(["rev-parse","--verify",ref+"^{commit}"]).trim();
    if(!/^[a-f0-9]{40}$/.test(sha))throw Error("Expected an exact Git commit");
    const files=git(["ls-tree","-r","--name-only","-z",sha]).split("\0").filter(Boolean);
    const sources=Object.fromEntries(Object.entries(SOURCE_PATHS).map(([key,path])=>[key,git(["show",sha+":"+path])]));
    for(const [key,path] of Object.entries(OPTIONAL_SOURCE_PATHS)){
        if(files.includes(path))sources[key]=git(["show",sha+":"+path]);
    }
    console.log(JSON.stringify({source_commit:sha,tracked_paths:files.length,...audit(sources,files)},null,2));
}
