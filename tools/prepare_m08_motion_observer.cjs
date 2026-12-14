'use strict';
// QA-only observer for an already assembled host. No input or action API.
const fs=require('node:fs'),crypto=require('node:crypto'),assert=require('node:assert/strict');
const sha=b=>crypto.createHash('sha256').update(b).digest('hex');
const fieldsAnchor='var m08_controls:SurfaceDroneControls\n';
const fields=fieldsAnchor+[
 'var _m08_motion_serial:int=0',
 'var _m08_motion_frame:int=0',
 'var _m08_motion_reported:int=-1',
 'var _m08_motion_last_ms:int=0',
 'var _m08_motion_last:String=""',
 'var _m08_motion_buttons:Dictionary={}',
 ''
].join('\n');
const createAnchor='    m08_controls.hide()\n\nfunc _m08_open()->void:';
const create=createAnchor.replace('\n\n','\n    _m08_motion_observe_controls()\n\n');
const methodsAnchor='func _m08_qa_enabled()->bool:';
const methods="\n# QA-only evidence; observes existing native signals and rendered frames.\nfunc _m08_motion_observe_controls()->void:\n    if not OS.has_feature(\"web\") or not _m08_qa_enabled():\n        return\n    if not bool(JavaScriptBridge.eval(\"new URLSearchParams(location.search).get('m08_motion_qa')==='1'\",true)):\n        return\n    for label in [\"Navegar\",\"Detener\",\"Explorar\",\"Impacto\",\"Hundimiento\",\"Reparar\"]:\n        var b:Button=m08_controls.find_child(label,true,false) as Button\n        if b==null:\n            continue\n        _m08_motion_buttons[label]=b\n        b.pressed.connect(_m08_motion_pressed.bind(label))\n    if not RenderingServer.frame_post_draw.is_connected(_m08_motion_after_draw):\n        RenderingServer.frame_post_draw.connect(_m08_motion_after_draw)\n\nfunc _m08_motion_pressed(label:String)->void:\n    _m08_motion_serial+=1\n    _m08_motion_last=label\n\nfunc _m08_motion_after_draw()->void:\n    if not is_inside_tree() or _role!=M08_STUDIO_ROLE or not is_instance_valid(m08_controls) or not is_instance_valid(model_root) or not is_instance_valid(preview):\n        return\n    if not model_root.has_meta(\"m08_studio_faction\") or model_root.get_parent()!=preview:\n        return\n    _m08_motion_frame+=1\n    var now:int=Time.get_ticks_msec()\n    if _m08_motion_reported==_m08_motion_serial and now-_m08_motion_last_ms<50:\n        return\n    _m08_motion_reported=_m08_motion_serial\n    _m08_motion_last_ms=now\n    var screen:Rect2=get_viewport().get_visible_rect()\n    if not screen.has_area():\n        return\n    var bounds:Dictionary={}\n    for label in _m08_motion_buttons:\n        var b:Button=_m08_motion_buttons[label] as Button\n        if not is_instance_valid(b) or not b.is_visible_in_tree() or b.disabled:\n            continue\n        var r:Rect2=b.get_global_rect().intersection(screen)\n        var ancestor:Node=b.get_parent()\n        while is_instance_valid(ancestor) and ancestor!=self:\n            if ancestor is Control and (ancestor as Control).clip_contents:\n                r=r.intersection((ancestor as Control).get_global_rect())\n            ancestor=ancestor.get_parent()\n        if r.has_area():\n            var p:Vector2=(r.get_center()-screen.position)/screen.size\n            bounds[label]=[p.x,p.y]\n    var wake:Node3D=model_root.get_node_or_null(\"Estela\") as Node3D\n    var rotor:Node3D=model_root.get_node_or_null(\"Buque/Propulsor_-1/Rotor\") as Node3D\n    var sensor:Node3D=model_root.get_node_or_null(\"Buque/SensorGiratorio\") as Node3D\n    if wake==null or rotor==null or sensor==null:\n        return\n    var snapshot:Dictionary={\n        \"actor\":str(model_root.get_instance_id()),\"viewport\":str(preview.get_instance_id()),\n        \"serial\":_m08_motion_serial,\"frame\":_m08_motion_frame,\"last\":_m08_motion_last,\n        \"action\":str(m08_controls.get(\"_action\")),\"playing\":bool(m08_controls.get(\"_playing\")),\n        \"phase\":float(m08_controls.get(\"_phase\")),\"wake\":wake.is_visible_in_tree(),\n        \"rotor\":rotor.rotation.z,\"sensor\":sensor.rotation.y,\n        \"stage\":int(model_root.get_meta(\"m08_damage\",-1)),\n        \"panel_processing\":m08_controls.is_processing(),\n        \"viewport_update_mode\":preview.render_target_update_mode,\n        \"viewport_width\":preview.size.x,\"viewport_height\":preview.size.y,\n        \"buttons\":bounds,\"sample_ms\":now\n    }\n    JavaScriptBridge.eval(\"window.__tarvokaM08Motion = \"+JSON.stringify(snapshot),true)\n\n"+methodsAnchor;
function unique(source,a,b){assert.equal(source.split(a).length,2,'nonunique anchor '+a.slice(0,70));return source.replace(a,b)}
function instrument(source,expected){
 assert.match(expected,/^[a-f0-9]{64}$/);assert.equal(sha(source),expected,'input host SHA');
 assert.ok(!source.includes('_m08_motion_observe_controls'),'observer already present');
 const out=unique(unique(unique(source,fieldsAnchor,fields),createAnchor,create),methodsAnchor,methods);
 assert.equal(out.split('window.__tarvokaM08Motion = ').length,2,'single observation output');
 assert.ok(out.includes('RenderingServer.frame_post_draw.connect(_m08_motion_after_draw)'));
 assert.equal(reverse(out),source,'byte exact reversal');
 return out;
}
function reverse(source){return unique(unique(unique(source,methods,methodsAnchor),create,createAnchor),fields,fieldsAnchor)}
function selfTest(source,expected){
 const out=instrument(source,expected);assert.notEqual(out,source);assert.equal(reverse(out),source);
 let rejects=0;
 for(const bad of [source.replace(fieldsAnchor,''),source.replace(createAnchor,'broken anchor'),source.replace(methodsAnchor,''),source+fieldsAnchor,source+'\n# _m08_motion_observe_controls\n']){
  assert.throws(()=>instrument(bad,sha(bad)));rejects++;
 }
 assert.throws(()=>instrument(source,'0'.repeat(64)));rejects++;
 assert.throws(()=>instrument(out,sha(out)));rejects++;
 return {original_sha256:expected,instrumented_sha256:sha(out),negative_cases:rejects,scope:'source transformation only; Godot compilation and actual WebGL still required'};
}
module.exports={instrument,reverse,selfTest};
if(require.main===module){
 const [input,expected,output]=process.argv.slice(2);
 if(!input||!expected||!output)throw Error('usage: node prepare_m08_motion_observer.cjs INPUT EXPECTED_SHA NEW_OUTPUT');
 const source=fs.readFileSync(input,'utf8');
 const report=selfTest(source,expected);
 fs.writeFileSync(output,instrument(source,expected),{flag:'wx'});
 console.log(JSON.stringify(report,null,2));
}
