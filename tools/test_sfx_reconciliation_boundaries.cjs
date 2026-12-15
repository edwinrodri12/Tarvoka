// Verify function ownership during audio/main reconciliation. No runtime claims.
const fs=require("node:fs");
const cp=require("node:child_process");
function functions(source) {
  const lines=source.split("\n"), out=new Map();
  let name="@header", part=[];
  function flush() {
    if (out.has(name)) throw new Error("duplicate function "+name);
    out.set(name,part.join("\n").trimEnd());
  }
  for (const line of lines) {
    const match=line.match(/^(?:static )?func ([A-Za-z0-9_]+)\(/);
    if (match) {
      while (part.length && (!part.at(-1).trim() || part.at(-1).startsWith("#"))) part.pop();
      flush(); name=match[1]; part=[line];
    } else part.push(line);
  }
  flush();
  return out;
}
const ALLOWED = {
  "scripts/ui/Battle3DMapView.gd": new Set(["_play_m08_effects","_bind_m08_hit_audio","_bind_m08_wreck_audio","_play_a04_effects","_resume_a04_wrecks"]),
  "scripts/ui/BattleTerrain3D.gd": new Set(),
  "scripts/ui/BastionStudioAdapter.gd": new Set(["_studio_quick_action","_a04_rebuild","_a04_trigger"])
};
// Compare actual edit operations, not just function names. The two approved
// A04 inspection audio extensions are normalized to the original art edits.
function delta(before, after) {
  const a=before.split("\n"), b=after.split("\n"), w=b.length+1;
  const d=new Uint16Array((a.length+1)*w);
  for(let i=a.length-1;i>=0;i--) for(let j=b.length-1;j>=0;j--)
    d[i*w+j]=a[i]===b[j]?1+d[(i+1)*w+j+1]:Math.max(d[(i+1)*w+j],d[i*w+j+1]);
  const out=[];
  let i=0,j=0;
  while(i<a.length||j<b.length) {
    if(i<a.length&&j<b.length&&a[i]===b[j]) {i++;j++;continue;}
    if(j<b.length&&(i===a.length||d[i*w+j+1]>d[(i+1)*w+j])) out.push("+"+b[j++]);
    else out.push("-"+a[i++]);
  }
  return out;
}
function normalizeConflict(path,name,body) {
  if(!path.endsWith("BastionStudioAdapter.gd")) return body;
  const replacements=name==="_studio_run_animation"?[
    ['_a04_trigger(action.trim_prefix("a04_"))','_a04_control.trigger(action.trim_prefix("a04_"))']
  ]:name==="_process"?[
    ['            if _a04_control.advance(delta):\n                var after_a04:Dictionary=_a04_control.snapshot()\n                _sfx_preview_tick(float(after_a04["progress"]) if after_a04["playing"] else 1.0)\n                if not after_a04["playing"]:\n                    _update_details()',
     '            _a04_control.advance(delta)\n            if not _a04_control.snapshot().get("playing",false):\n                _update_details()']
  ]:[];
  for(const [from,to] of replacements) {
    if(body.split(from).length!==2) throw Error(path+": missing exact audio extension "+name);
    body=body.replace(from,to);
  }
  return body;
}
function checkConflict(path,name,base,main,staged,candidate) {
  if([base,main,staged,candidate].some(x=>typeof x!=="string")) throw Error(path+": missing conflict "+name);
  const normalized=normalizeConflict(path,name,candidate);
  const expected=delta(base,main), actual=delta(staged,normalized);
  if(JSON.stringify(expected)!==JSON.stringify(actual)) throw Error(path+": conflict delta differs in "+name);
  // Changes must be placed after pre-existing cleanup, not before an early return.
  const lifecycle={"_studio_quick_stop":"_a04_control.stop()","_display_role":"_a04_control.clear()","_switch_category":"_a04_control.clear()","_set_damage":"_a04_control.set_damage(stage)"};
  if(path.endsWith("BastionStudioAdapter.gd")&&lifecycle[name]) {
    const cancel=candidate.indexOf("_sfx_preview_cancel()"), action=candidate.indexOf(lifecycle[name]);
    if(cancel<0||action<=cancel) throw Error("audio cancellation order: "+name);
    if(name==="_display_role"&&candidate.indexOf("P06Audio.stop(model_root)")>action) throw Error("P06 cancellation order");
  }
}

function audit(path, sources) {
  const [base, main, staged, candidate] = sources.map(functions);
  const names=new Set([...base.keys(),...main.keys(),...staged.keys(),...candidate.keys()]);
  const conflicts=[];
  for (const name of names) {
    const b=base.get(name), m=main.get(name), s=staged.get(name), c=candidate.get(name);
    if (m!==b && s!==b) {
      conflicts.push(name);
      checkConflict(path,name,b,m,s,c);
      continue;
    }
    if (ALLOWED[path].has(name)) continue;
    const expected=m!==b?m:s;
    if (c!==expected) throw new Error(path+": misplaced or unexpected change in "+name);
  }
  if (path.endsWith("Battle3DMapView.gd")) {
    for (const [name,role] of [["_play_m02_effects","missile_boat"],["_play_m06_effects","submarine"],["_play_a04_effects","ucav"]]) {
      const fn=candidate.get(name);
      for (const fragment of ["_claim_target_audio(actions,id,\""+role+"\")","claim_native_counter_sfx","claim_native_sfx","_claim_wreck_audio(actions,actor"]) {
        if (!fn.includes(fragment)) throw new Error("missing "+name+" route "+fragment);
      }
    }
    const a04=candidate.get("_play_a04_effects");
    if (a04.includes("submarine")||a04.includes("missile_boat")) throw new Error("cross-role A04 route");
    if (!candidate.get("_resume_m06_wrecks").includes('entry["sfx"].cancel()')) throw new Error("M06 lost carried lease cleanup");
    if (!candidate.get("_resume_a04_wrecks").includes('entry["sfx"].cancel()')||!a04.includes('str(entry.get("id","")),"ucav"')) throw new Error("A04 lost wreck ownership");
  }
  return {functions:candidate.size,conflicts:conflicts.sort(),exactConflictDeltas:conflicts.length};
}
const refs=["135c3c64c0ebbe2eb23ae12ec701fbb036c66882","debfdd85556b605f05e8ede92ef83d8e881b6b2f","3b61138852ec21a4e1613b662208391fd2a9fa50"];
for (const path of Object.keys(ALLOWED)) {
  const sources=refs.map(ref=>cp.execFileSync("git",["show",ref+":"+path],{encoding:"utf8",maxBuffer:4*1024*1024}));
  sources.push(fs.readFileSync(path,"utf8"));
  console.log("PASS reconciliation boundaries",path,JSON.stringify(audit(path,sources)));
  // Negative mutation for EVERY shared conflict, not just two route names.
  const report=audit(path,sources);
  for(const name of report.conflicts) {
    const start=name==="@header"?0:sources[3].indexOf("func "+name+"(");
    let end=sources[3].indexOf("\nfunc ",start+1);
    if(end<0) end=sources[3].length;
    const lines=sources[3].slice(start,end).split("\n");
    const i=lines.findIndex(l=>l.includes("A04")||l.includes("a04"));
    if(i<0) throw Error("missing mutation target "+name);
    lines.splice(i,1);
    const changed=sources[3].slice(0,start)+lines.join("\n")+sources[3].slice(end);
    let rejected=false;
    try { audit(path,[...sources.slice(0,3),changed]); } catch { rejected=true; }
    if(!rejected) throw Error("shared conflict mutation escaped "+name);
    console.log("PASS shared conflict mutation rejected",name);
  }
  if (path.endsWith("Battle3DMapView.gd")) {
    const changed=sources[3].replace('_claim_target_audio(actions,id,"submarine")','_claim_target_audio(actions,id,"ucav")');
    let rejected=false;
    try { audit(path,[...sources.slice(0,3),changed]); } catch { rejected=true; }
    if (!rejected) throw new Error("negative cross-role mutation was accepted");
    console.log("PASS negative route mutation rejected");
  }
}
