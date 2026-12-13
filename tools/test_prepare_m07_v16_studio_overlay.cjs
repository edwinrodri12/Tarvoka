#!/usr/bin/env node
"use strict";
// Offline regression on the real pinned host text, not a Godot runtime test.
const assert=require("node:assert/strict");
const fs=require("node:fs");
const path=require("node:path");
const {applyOverlay,CHANGES}=require("./prepare_m07_v16_studio_overlay.cjs");

const source=fs.readFileSync(path.join(__dirname,"../scripts/publishing/CampUnifiedStudioAdapterV1.gd.txt"),"utf8");
const overlay=applyOverlay(source,CHANGES);
const section=(text,start,end)=>{
    const a=text.indexOf(start),b=text.indexOf(end,a+start.length);
    assert.ok(a>=0&&b>a,"missing scoped section");
    return text.slice(a,b);
};
assert.equal(applyOverlay(overlay,CHANGES,true),source,"exact reverse");
assert.equal(CHANGES.length,9);
const rebuild=section(overlay,"func _m07_rebuild(faction","func _m07_leave(");
const failure=section(overlay,"func _m07_rebuild_failed(","func _m07_rebuild(faction");
const entry=section(overlay,"func _m07_select_from_url(","func _m07_selector_report(");
assert.equal((rebuild.match(/_m07_rebuild_failed\(/g)||[]).length,5);
assert.ok(!rebuild.includes("push_error("),"all rebuild failures use rollback");
assert.ok(failure.includes("faction_picker.select(faction_index)")&&failure.includes("lod_picker.select(lod_index)"));
assert.ok(failure.indexOf("return\n    # Initial entry")>=0);
assert.ok(failure.indexOf("return\n    # Initial entry")<failure.indexOf('_display_role("line")'));
assert.ok(failure.includes('NavalArt.ROLES.find("line")'));
assert.ok(rebuild.indexOf('next.has_meta("m07_art_revision")')>=0);
assert.ok(rebuild.indexOf('next.has_meta("m07_art_revision")')<rebuild.indexOf("preview.add_child(next)"));
assert.ok(rebuild.indexOf("LandingFrame.fit(")>=0&&rebuild.indexOf("LandingFrame.fit(")<rebuild.indexOf("previous.queue_free()"));
assert.ok(rebuild.indexOf('model_root.set_meta("m07_studio_committed_faction",faction)')>rebuild.indexOf("model_root=next"));
assert.ok(entry.includes("delete window.__tarvokaM07Entry"));
assert.ok(entry.includes('not model_root.has_meta("m07_studio_committed_faction")'));
assert.ok(entry.includes('and model_root.has_meta("m07_studio_committed_faction")'));
assert.equal(section(overlay,"func _m07_leave(","func _m07_sync("),section(source,"func _m07_leave(","func _m07_sync("));
assert.equal(section(overlay,"func _m03_open(","func _m03_leave("),section(source,"func _m03_open(","func _m03_leave("));
let rejected=0;
for(const [anchor] of CHANGES){
    for(const bad of [source.replace(anchor,""),source.replace(anchor,anchor+anchor)]){
        assert.throws(()=>applyOverlay(bad,CHANGES),/missing or ambiguous scoped M07 anchor/);
        rejected++;
    }
}
assert.equal(rejected,18);
console.log("PASS M07 overlay: reversible transformation, selection rollback, failure receipt guards, unchanged M03/leave; 18 negative anchors");
