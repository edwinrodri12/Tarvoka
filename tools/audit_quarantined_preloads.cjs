#!/usr/bin/env node
"use strict";
// Narrow preflight: literal res:// preload references to explicitly quarantined
// scripts. This is not a complete GDScript parser or an import receipt.
const QUARANTINE=["scripts/ui/BastionStudioAdapter.gd","scripts/ui/CivilianCityStudioAdapter.gd"];
function tokens(source){
    if(typeof source!=="string")throw Error("Expected source text");
    const out=[];let i=0,line=1;
    while(i<source.length){
        const c=source[i];
        if(c==="\n"){i++;line++;continue;}
        if(/\s/.test(c)){i++;continue;}
        if(c==="#"){while(i<source.length&&source[i]!=="\n")i++;continue;}
        if(c==="'"||c==='"'){
            const start=line,delimiter=source.slice(i,i+3)===c.repeat(3)?c.repeat(3):c;
            i+=delimiter.length;let value="",escaped=false,closed=false;
            while(i<source.length){
                if(source.slice(i,i+delimiter.length)===delimiter){i+=delimiter.length;closed=true;break;}
                if(source[i]==="\\"){escaped=true;value+=source.slice(i,i+2);i+=2;continue;}
                if(source[i]==="\n")line++;
                value+=source[i++];
            }
            out.push({type:escaped||!closed?"unsupported_string":"string",value,line:start});
            continue;
        }
        const ident=source.slice(i).match(/^[A-Za-z_][A-Za-z0-9_]*/);
        if(ident){out.push({type:"ident",value:ident[0],line});i+=ident[0].length;continue;}
        out.push({type:"punct",value:c,line});i++;
    }
    return out;
}
function inspect(path,source,quarantine=QUARANTINE){
    if(quarantine.includes(path))return [];
    const forbidden=new Set(quarantine.map(p=>"res://"+p));
    const t=tokens(source),issues=[];
    for(let i=0;i<t.length-3;i++){
        const [a,b,c,d]=t.slice(i,i+4);
        if(a.type==="ident"&&a.value==="preload"&&b.type==="punct"&&b.value==="("&&c.type==="string"&&d.type==="punct"&&d.value===")"&&forbidden.has(c.value)){
            issues.push({path,line:a.line,target:c.value,reason:"literal_preload_of_quarantined_script"});
        }
    }
    return issues;
}
function audit(sources,quarantine=QUARANTINE){
    if(!Array.isArray(quarantine)||quarantine.length===0||new Set(quarantine).size!==quarantine.length||quarantine.some(p=>typeof p!=="string"||!/^scripts\/[A-Za-z0-9_/-]+\.gd$/.test(p)||p.includes("..")))throw Error("Invalid quarantine list");
    const issues=Object.entries(sources).flatMap(([p,s])=>inspect(p,s,quarantine));
    return {scope:"literal_preloads_of_explicit_quarantine_only",quarantine:[...quarantine],source_files_examined:Object.keys(sources).length,issues,pass:issues.length===0,engine_import_verified:false};
}
module.exports={tokens,inspect,audit,QUARANTINE};
if(require.main===module){
    const {execFileSync}=require("node:child_process");
    const git=args=>execFileSync("git",args,{encoding:"utf8",maxBuffer:32*1024*1024});
    try{
        const ref=process.argv[2];
        if(!ref||ref.startsWith("-")||process.argv.length!==3)throw Error("Usage: node tools/audit_quarantined_preloads.cjs commit");
        const sha=git(["rev-parse","--verify",ref+"^{commit}"]).trim();
        const found=new Set();
        for(const p of QUARANTINE){
            let raw="";
            try{raw=git(["grep","-l","-z","-F","res://"+p,sha,"--","*.gd"]);}
            catch(e){if(e.status!==1)throw e;}
            for(const item of raw.split("\0").filter(Boolean)){
                if(!item.startsWith(sha+":"))throw Error("Unexpected Git path prefix");
                found.add(item.slice(sha.length+1));
            }
        }
        const sources=Object.fromEntries([...found].sort().map(p=>[p,git(["show",sha+":"+p])]));
        const result=audit(sources);
        console.log(JSON.stringify({source_commit:sha,...result},null,2));
        if(!result.pass)process.exitCode=1;
    }catch(e){console.error(e.message);process.exitCode=2;}
}
