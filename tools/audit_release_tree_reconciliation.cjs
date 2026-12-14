#!/usr/bin/env node
"use strict";
// Read-only full Git-tree reconciliation. No writes, no inferred conflict resolution.
function reconcile(base,left,right,proposed=null) {
 const sha=/^[a-f0-9]{40}$/;
 const types={"100644":"blob","100755":"blob","120000":"blob","160000":"commit","040000":"tree"};
 function parse(t){
  if(!t||t.truncated!==false||!sha.test(t.sha)||!Array.isArray(t.tree))throw Error("Incomplete or malformed recursive tree");
  const all=new Map(),files=new Map();
  for(const e of t.tree){
   if(!e||typeof e.path!=="string"||e.path.split("/").some(p=>!p||p==="."||p===".."||p.includes("\0")||p.includes("\\"))||!sha.test(e.sha)||!Object.hasOwn(types,e.mode)||types[e.mode]!==e.type||all.has(e.path))throw Error("Invalid or duplicate tree entry");
   all.set(e.path,e);if(e.type!=="tree")files.set(e.path,{mode:e.mode,type:e.type,sha:e.sha});
  }
  for(const p of all.keys()){let i=p.lastIndexOf("/");while(i>=0){const parent=p.slice(0,i);if(all.get(parent)?.type!=="tree")throw Error("Missing or non-directory parent: "+parent);i=parent.lastIndexOf("/");}}
  return files;
 }
 const [b,l,r]=[base,left,right].map(parse);
 const eq=(a,b)=>a===b||!!a&&!!b&&a.sha===b.sha&&a.mode===b.mode&&a.type===b.type;
 const keys=[...new Set([...b.keys(),...l.keys(),...r.keys()])].sort();
 const output=new Map(),conflicts=[],changes=[],structural=[];
 for(const path of keys){
  const old=b.get(path),a=l.get(path),c=r.get(path),lc=!eq(a,old),rc=!eq(c,old);
  if(lc&&rc&&!eq(a,c)){conflicts.push({path,base:old??null,left:a??null,right:c??null});continue;}
  const chosen=rc?c:a;if(chosen)output.set(path,chosen);
  if(lc||rc)changes.push({path,origin:lc&&rc?"identical_both":lc?"left":"right",operation:!chosen?"delete":!old?"add":"modify"});
 }
 for(const path of output.keys()){let i=path.lastIndexOf("/");while(i>=0){const p=path.slice(0,i);if(output.has(p))structural.push({file:p,descendant:path});i=p.lastIndexOf("/");}}
 let mismatches=null;
 if(proposed!==null){const p=parse(proposed);mismatches=[...new Set([...output.keys(),...p.keys()])].sort().filter(k=>!eq(output.get(k),p.get(k))).map(path=>({path,expected:output.get(path)??null,observed:p.get(path)??null}));}
 const clean=conflicts.length===0&&structural.length===0;
 return {scope:"exact_git_blob_mode_reconciliation_only_not_runtime_or_merge_approval",trees:{base:base.sha,left:left.sha,right:right.sha,proposed:proposed?.sha??null},counts:{base:b.size,left:l.size,right:r.size,planned_nonconflicting:output.size,left_only:changes.filter(x=>x.origin==="left").length,right_only:changes.filter(x=>x.origin==="right").length,identical_both:changes.filter(x=>x.origin==="identical_both").length,conflicts:conflicts.length,structural_conflicts:structural.length},clean,proposed_matches:proposed===null?null:clean&&mismatches.length===0,changes,conflicts,structural_conflicts:structural,mismatches};
}
module.exports={reconcile};
if(require.main===module){try{const fs=require("node:fs"),args=process.argv.slice(2);if(args.length<3||args.length>4)throw Error("Usage: node tools/audit_release_tree_reconciliation.cjs base.json left.json right.json [proposed.json]");const result=reconcile(...args.map(p=>JSON.parse(fs.readFileSync(p,"utf8"))));console.log(JSON.stringify(result,null,2));if(!result.clean||result.proposed_matches===false)process.exitCode=1;}catch(e){console.error(e.message);process.exitCode=2;}}
