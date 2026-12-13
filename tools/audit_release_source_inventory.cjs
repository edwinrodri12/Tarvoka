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
    return {scope:"static_source_inventory_only_not_runtime_or_art_approval",logical_roles:logical.length,active_families:active.length,proposed_family:proposed[1],factory_literals:visual.length,families,candidate_aliases:aliases,campaign:{declared_chapters:Number(chapterCount[1]),scene_ids:chapterScenes,missing:missingChapters,common_catalog_ids:catalogIds,common_catalog_missing:missingCatalog},audio:{media_files:audioFiles,named_paths:audioNamed,display_preference_keys:prefs,audio_preference_keys:audioControls,standalone_audio_preference_keys:standaloneAudioKeys,main_audio_bridge_reference:audioBridgeReferenced,source_audio_binding:audioBindingFound,settings_audio_term_lines:s.settings.split("\n").filter(line=>/\b(?:audio|music|sound|volume|mute|sonido|música|musica|volumen|silencio)\b/i.test(line))},limits:["Direct source allocation only; does not resolve dynamic aliases, external publishing overlays or branch candidates.","A scene file is not a completed playthrough.","Audio filename search does not prove absence of procedural audio.","No engine, hardware, public deployment or commercial certification."]};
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
