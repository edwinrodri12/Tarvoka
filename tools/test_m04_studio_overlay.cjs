"use strict";
// Execute actual published host transformations; never overwrite or deploy.
const assert=require("node:assert/strict");
const fs=require("node:fs");
const m04=require("./prepare_m04_studio_overlay.cjs");
const m07=require("./prepare_m07_v16_studio_overlay.cjs");
const m08=require("./prepare_m08_studio_overlay.cjs");
const base=fs.readFileSync("scripts/publishing/CampUnifiedStudioAdapterV1.gd.txt","utf8");
const with07=m07.applyOverlay(base,m07.CHANGES);
const with08=m08.applyOverlay(with07,m08.CHANGES);
let rejected=0;
for(const host of [base,with07,with08]){
  const out=m04.applyOverlay(host);
  assert.equal(m04.applyOverlay(out,true),host);
  assert.match(out,/const M04_STUDIO_ROLE:="m04_frigate"/);
  assert.match(out,/\("1\.3" if lod==13 else "1\.2"\)/);
  assert.match(out,/role_picker\.set_item_metadata\(_m04_index,M04_STUDIO_ROLE\)/);
  assert.match(out,/FrigateFrame\.fit\(camera,candidate,preview,points,_zoom\)/);
  assert.equal(out.includes('const M08_STUDIO_ROLE:='),host.includes('const M08_STUDIO_ROLE:='));
  if(host===with08){
    assert.ok(out.indexOf("    _m08_create_controls()\n")<out.indexOf("    _m04_create_controls()\n"));
    assert.ok(out.includes('M03_STUDIO_ROLE,M08_STUDIO_ROLE,M04_STUDIO_ROLE'));
  }
  for(const [old] of m04.changes(host.includes('const M08_STUDIO_ROLE:='))){
    assert.throws(()=>m04.applyOverlay(host.replace(old,"")),/missing or ambiguous M04 anchor/);
    assert.throws(()=>m04.applyOverlay(host+"\n"+old),/missing or ambiguous M04 anchor/);
    rejected+=2;
  }
}
assert.equal(rejected,90);
console.log("PASS M04 overlay: base, M07, M07+M08 composition, exact reversal and 90 rejected anchors");
