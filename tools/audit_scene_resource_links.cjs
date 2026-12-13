#!/usr/bin/env node
"use strict";
// Direct scene resource links only. Not a GDScript parser or Godot import test.
const STAGED_SCENE="tests/android_update_persistence/runner.tscn";
const STAGED_TARGET="qa_android_update/runner.gd";
const STAGED_SOURCE="tests/android_update_persistence/runner.gd";
const STAGING_WORKFLOW=".github/workflows/android-update-emulator-qa.yml";
const STAGING_COPY="cp tests/android_update_persistence/runner.{gd,tscn} qa_android_update/";
function audit(files,read){
    if(!Array.isArray(files)||new Set(files).size!==files.length)throw Error("Invalid file inventory");
    const tracked=new Set(files),issues=[],staged=[],scenes=files.filter(p=>p.endsWith(".tscn")).sort();
    const counts={scene_files:scenes.length,scene_external_declarations:0,project_links:0};
    const bad=(file,reason,target)=>issues.push({file,reason,target});
    function resolve(file,target){
        if(tracked.has(target))return;
        if(file===STAGED_SCENE&&target===STAGED_TARGET&&tracked.has(STAGED_SOURCE)&&tracked.has(STAGING_WORKFLOW)){
            const workflow=read(STAGING_WORKFLOW);
            if(workflow.split(/\r?\n/).some(line=>line.trim()===STAGING_COPY)){
                staged.push({file,target,source:STAGED_SOURCE,workflow:STAGING_WORKFLOW});
                return;
            }
        }
        bad(file,"missing_resource",target);
    }
    for(const file of scenes){
        const content=read(file);
        if(typeof content!=="string"||!content.startsWith("[gd_scene ")){bad(file,"invalid_scene_header","");continue;}
        const ids=new Set();
        for(const line of content.split(/\r?\n/)){
            if(!line.startsWith("[ext_resource "))continue;
            counts.scene_external_declarations++;
            const path=line.match(/\bpath="res:\/\/([^"\\]+)"/),id=line.match(/\bid="([^"\\]+)"/);
            if(!path||!id||!line.endsWith("]")){bad(file,"unsupported_external_declaration",line);continue;}
            if(ids.has(id[1]))bad(file,"duplicate_external_id",id[1]);
            ids.add(id[1]);
            resolve(file,path[1]);
        }
        for(const m of content.matchAll(/\bExtResource\("([^"\\]+)"\)/g)){
            if(!ids.has(m[1]))bad(file,"undeclared_external_id",m[1]);
        }
    }
    if(!tracked.has("project.godot"))bad("project.godot","missing_project","");
    else{
        const config=read("project.godot").split(/\r?\n/).filter(l=>!l.trim().startsWith(";")).join("\n");
        for(const m of config.matchAll(/"res:\/\/([^"\\]+)"/g)){counts.project_links++;resolve("project.godot",m[1]);}
        const main=config.match(/^run\/main_scene="res:\/\/([^"]+)"\s*$/m);
        if(!main||!main[1].endsWith(".tscn"))bad("project.godot","missing_or_unsupported_main_scene","");
    }
    return {scope:"direct_text_scene_and_project_links_only",...counts,staged_references:staged,issues,pass:issues.length===0,engine_import_verified:false,limitations:["No transitive GDScript preloads, runtime paths, UID resolution, import availability or export certification.","Staging exception verifies tracked source and an exact copy command, not successful execution of that workflow."]};
}
module.exports={audit};
if(require.main===module){
    const {execFileSync}=require("node:child_process");
    const git=args=>execFileSync("git",args,{encoding:"utf8",maxBuffer:32*1024*1024});
    try{
        const ref=process.argv[2];
        if(!ref||ref.startsWith("-")||process.argv.length!==3)throw Error("Usage: node tools/audit_scene_resource_links.cjs commit");
        const sha=git(["rev-parse","--verify",ref+"^{commit}"]).trim();
        const files=git(["ls-tree","-r","--name-only","-z",sha]).split("\0").filter(Boolean);
        const result=audit(files,path=>git(["show",sha+":"+path]));
        console.log(JSON.stringify({source_commit:sha,...result},null,2));
        if(!result.pass)process.exitCode=1;
    }catch(e){console.error(e.message);process.exitCode=2;}
}
