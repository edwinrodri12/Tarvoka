"use strict";
const test=require("node:test"),assert=require("node:assert/strict");
const {execFileSync}=require("node:child_process");
const {audit,SOURCE_PATHS,OPTIONAL_SOURCE_PATHS}=require("./audit_release_source_inventory.cjs");
const git=args=>execFileSync("git",args,{encoding:"utf8",maxBuffer:16*1024*1024});
function load(ref){
    const files=git(["ls-tree","-r","--name-only","-z",ref]).split("\0").filter(Boolean);
    const sources=Object.fromEntries(Object.entries({...SOURCE_PATHS,...OPTIONAL_SOURCE_PATHS}).filter(([k,p])=>files.includes(p)).map(([k,p])=>[k,git(["show",ref+":"+p])]));
    return {sources,files};
}
const base=load("152393b8dd1d9369fa3798370fb965f15c036dbf");
test("exact historical baseline; no visual approval claim",()=>{
    const r=audit(base.sources,base.files);
    assert.equal(r.logical_roles,32);assert.equal(r.active_families,23);assert.equal(r.factory_literals,24);
    assert.equal(r.campaign.scene_ids.length,50);assert.equal(r.campaign.common_catalog_ids.length,37);
    assert.deepEqual(r.audio.media_files,[]);assert.deepEqual(r.audio.settings_audio_term_lines,[]);
    assert.equal(r.audio.main_audio_bridge_reference,false);
    assert.equal(r.families.filter(x=>x.battle_path==="no_direct_route").length,9);
});
test("missing chapter detected",()=>assert.deepEqual(audit(base.sources,base.files.filter(p=>p!=="scenes/CampaignChapter50.tscn")).campaign.missing,[50]));
test("duplicate art role rejected",()=>assert.throws(()=>audit({...base.sources,models:base.sources.models.replace('const ROLES := [','const ROLES := ["line",')},base.files),/Duplicate/));
test("unregistered family rejected",()=>assert.throws(()=>audit({...base.sources,families:base.sources.families.replace('const ACTIVE := [','const ACTIVE := ["M99",')},base.files),/Family/));
test("allocation drift fails closed",()=>assert.throws(()=>audit({...base.sources,terrain:base.sources.terrain.replace("var patrol_visible","var unknown_visible")},base.files),/markers/));
test("duplicate legacy ID rejected",()=>assert.throws(()=>audit({...base.sources,arsenal:base.sources.arsenal.replace('"code":"G02"','"code":"G01"')},base.files),/Duplicate/));
test("separate audio preferences and explicit scene adapter are distinguished",()=>{
    const sources={...base.sources,audio_prefs:'const FIELDS := ["master","music","effects"]',audio_bridge:'tactical_action_committed\nset_context(',audio_director:'extends Node',settings:base.sources.settings+'\nfunc bind_audio():\n    pass',main_scene:'res://scripts/audio/MainAudioBridge.gd'};
    const files=base.files.concat(Object.entries(OPTIONAL_SOURCE_PATHS).filter(([k,p])=>!base.files.includes(p)).map(([k,p])=>p),"assets/audio/v1/menu_loop.wav");
    const r=audit(sources,files);
    assert.deepEqual(r.audio.standalone_audio_preference_keys,["master","music","effects"]);
    assert.equal(r.audio.main_audio_bridge_reference,true);assert.equal(r.audio.source_audio_binding,true);
    assert.deepEqual(r.audio.media_files,["assets/audio/v1/menu_loop.wav"]);
    assert.throws(()=>audit({...sources,audio_prefs:null},files),/Optional audio source/);
});
