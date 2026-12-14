#!/usr/bin/env python3
"""Diagnostic-only adaptation of the exact M02 browser auditor.
Keep its original action, state and pixel thresholds. Record actual render
progress and all sampled frames, never change native controls or the PCK.
"""
from pathlib import Path
import subprocess

p=Path("tools/check_m02_studio.cjs")
assert subprocess.check_output(["git","hash-object",str(p)],text=True).strip()=="f61501a0be8aaa67ac36a9d83a562970a9d34e75"
s=p.read_text()
def replace(old,new):
    global s
    assert s.count(old)==1,old
    s=s.replace(old,new,1)

replace("function rasterSelfTest(){",r"""// Wait for actual draw activity between the accepted action receipt and
// screenshot. Retain every attempt, including misses and stale framebuffers.
const timingEvidence=[];
async function captureActive(page,cdp,alias,kind,flag,touch){
  const label=alias+'-'+kind, baseline=rasterEvidence.get(alias+'-idle');
  assert(baseline,'native idle framebuffer missing');
  for(let attempt=0;attempt<3;attempt++){
    await wait(page,()=>window.__tarvokaM02Entry?.playing===false);
    await tapNative(page,cdp,'m02_'+kind,touch);
    try{
      await page.waitForFunction(f=>window.__tarvokaM02Entry?.playing===true&&window.__tarvokaM02Entry?.[f]===true,flag,{timeout:4000});
    }catch(e){
      if(e.name!=='TimeoutError')throw e;
      timingEvidence.push({alias,kind,attempt,outcome:'no active state'});
      continue;
    }
    for(let sample=0;sample<3;sample++){
      const before=await page.evaluate(f=>({active:window.__tarvokaM02Entry?.playing===true&&window.__tarvokaM02Entry?.[f]===true,serial:window.__tarvokaM02Entry?.last?.serial,draws:window.__a08CanvasAudit?.draws}),flag);
      if(!before.active)break;
      await page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))));
      const rendered=await page.evaluate(f=>({active:window.__tarvokaM02Entry?.playing===true&&window.__tarvokaM02Entry?.[f]===true,serial:window.__tarvokaM02Entry?.last?.serial,draws:window.__a08CanvasAudit?.draws}),flag);
      const item={alias,kind,attempt,sample,before,rendered};
      if(!rendered.active||rendered.serial!==before.serial||rendered.draws<=before.draws){
        timingEvidence.push({...item,outcome:'no fresh active draw'});
        continue;
      }
      const candidate=label+'-sample-'+attempt+'-'+sample;
      const shot=await capture(page,candidate);
      const after=await page.evaluate(f=>({active:window.__tarvokaM02Entry?.playing===true&&window.__tarvokaM02Entry?.[f]===true,serial:window.__tarvokaM02Entry?.last?.serial,draws:window.__a08CanvasAudit?.draws}),flag);
      const proof=rasterChange(baseline,rasterEvidence.get(candidate));
      const accepted=after.active&&after.serial===before.serial&&proof.changed_pixels>=35;
      timingEvidence.push({...item,after,proof,shot,outcome:accepted?'accepted active frame':'not a confirmed active raster'});
      if(accepted){
        fs.copyFileSync(path.join(out,candidate+'.png'),path.join(out,label+'.png'));
        rasterEvidence.set(label,rasterEvidence.get(candidate));
        return shot;
      }
    }
  }
  throw Error(kind+' still lacks confirmed active raster at original 35-pixel threshold');
}
function rasterSelfTest(){""")
for kind,condition,flag in (
    ("move","window.__tarvokaM02Entry?.wake===true","wake"),
    ("attack","window.__tarvokaM02Entry?.attack===true","attack"),
    ("impact","window.__tarvokaM02Entry?.foam===true&&window.__tarvokaM02Entry?.impact===true","impact"),
):
    old=f"      await tapNative(page,cdp,'m02_{kind}',touch);\n      await wait(page,()=>{condition});\n      frames.{kind}=await capture(page,alias+'-{kind}');"
    replace(old,f"      frames.{kind}=await captureActive(page,cdp,alias,'{kind}','{flag}',touch);")
replace("JSON.stringify({error:String(error),snapshot,trace,errors},null,2)","JSON.stringify({error:String(error),snapshot,trace,timingEvidence,errors},null,2)")
replace("JSON.stringify({manifest,reports,trace},null,2)","JSON.stringify({manifest,reports,trace,timingEvidence},null,2)")
# Keep original audit threshold and all other action assertions untouched.
assert "assert(proof.changed_pixels>=35" in s
assert "proof.warm_changed_pixels>=20" in s
Path("tools/.m02_timing_diagnostic.cjs").write_text(s)
print("PASS generated diagnostic-only M02 auditor, original raster thresholds preserved")
