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
function audit(path, sources) {
  const [base, main, staged, candidate] = sources.map(functions);
  const names=new Set([...base.keys(),...main.keys(),...staged.keys(),...candidate.keys()]);
  const conflicts=[];
  for (const name of names) {
    const b=base.get(name), m=main.get(name), s=staged.get(name), c=candidate.get(name);
    if (m!==b && s!==b) {
      conflicts.push(name);
      if (c===undefined) throw new Error(path+": dropped conflict "+name);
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
  return {functions:candidate.size,conflicts:conflicts.sort()};
}
const refs=["135c3c64c0ebbe2eb23ae12ec701fbb036c66882","debfdd85556b605f05e8ede92ef83d8e881b6b2f","3b61138852ec21a4e1613b662208391fd2a9fa50"];
for (const path of Object.keys(ALLOWED)) {
  const sources=refs.map(ref=>cp.execFileSync("git",["show",ref+":"+path],{encoding:"utf8",maxBuffer:4*1024*1024}));
  sources.push(fs.readFileSync(path,"utf8"));
  console.log("PASS reconciliation boundaries",path,JSON.stringify(audit(path,sources)));
  if (path.endsWith("Battle3DMapView.gd")) {
    const changed=sources[3].replace('_claim_target_audio(actions,id,"submarine")','_claim_target_audio(actions,id,"ucav")');
    let rejected=false;
    try { audit(path,[...sources.slice(0,3),changed]); } catch { rejected=true; }
    if (!rejected) throw new Error("negative cross-role mutation was accepted");
    console.log("PASS negative route mutation rejected");
  }
}
