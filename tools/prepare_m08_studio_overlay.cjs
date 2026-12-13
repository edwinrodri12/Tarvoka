"use strict";
// Offline preview candidate. Never overwrite the shared host or deploy.
const CHANGES=[
  [
    "const CampArt = preload(\"res://scripts/ui/CampModels3DV1.gd\")",
    "const CampArt = preload(\"res://scripts/ui/CampModels3DV1.gd\")\nconst SurfaceDroneArt=preload(\"res://scripts/ui/M08SurfaceDroneV1.gd\")\nconst SurfaceDroneControls=preload(\"res://scripts/ui/M08StudioControlsV1.gd\")\nconst SurfaceDroneFrame=preload(\"res://scripts/ui/M08StudioFrameV1.gd\")\nconst M08_STUDIO_ROLE:=\"m08_usv\"\nvar m08_controls:SurfaceDroneControls\nvar _m08_index:int=-1\nvar _m08_points:PackedVector3Array=PackedVector3Array()\nvar _m08_camera_owned:bool=false\nvar _m08_saved_camera:Transform3D=Transform3D.IDENTITY\nvar _m08_saved_projection:Camera3D.ProjectionType=Camera3D.PROJECTION_ORTHOGONAL\nvar _m08_saved_size:float=1.0"
  ],
  [
    "    _m03_create_controls()\n",
    "    _m03_create_controls()\n    _m08_create_controls()\n"
  ],
  [
    "        call_deferred(\"_m03_select_from_url\")",
    "        call_deferred(\"_m03_select_from_url\")\n        call_deferred(\"_m08_select_from_url\")"
  ],
  [
    "func _switch_category(index: int) -> void:\n",
    "func _switch_category(index: int) -> void:\n    if index!=0:\n        _m08_leave()\n"
  ],
  [
    "if _role in [\"patrol\",M07_STUDIO_ROLE,M03_STUDIO_ROLE] and is_instance_valid(model_root):",
    "if _role in [\"patrol\",M07_STUDIO_ROLE,M03_STUDIO_ROLE,M08_STUDIO_ROLE] and is_instance_valid(model_root):"
  ],
  [
    "if _role in [\"patrol\",M07_STUDIO_ROLE,M03_STUDIO_ROLE]:",
    "if _role in [\"patrol\",M07_STUDIO_ROLE,M03_STUDIO_ROLE,M08_STUDIO_ROLE]:"
  ],
  [
    "func _update_camera() -> void:\n",
    "func _update_camera() -> void:\n    if _role==M08_STUDIO_ROLE and is_instance_valid(camera):\n        SurfaceDroneFrame.fit(camera,model_root,preview,_m08_points,_zoom)\n        return\n"
  ],
  [
    "func _update_details() -> void:\n",
    "func _update_details() -> void:\n    if _role==M08_STUDIO_ROLE and is_instance_valid(model_root):\n        if detail_label!=null:\n            detail_label.text=\"M08 · Dron naval · %d mallas reales\"%NavalArt.inspect_meshes(model_root)\n        if status_label!=null:\n            status_label.text=\"Modelo nativo V%s · candidato visual\"%str(model_root.get_meta(\"m08_art_revision\",\"?\"))\n        return\n"
  ],
  [
    "    var corvette_active: bool = _role == M03_STUDIO_ROLE and category_picker != null and category_picker.selected == 0",
    "    var corvette_active: bool = _role == M03_STUDIO_ROLE and category_picker != null and category_picker.selected == 0\n    var usv_active:bool=_role==M08_STUDIO_ROLE and category_picker!=null and category_picker.selected==0"
  ],
  [
    "        elif not patrol_active and not landing_active and not corvette_active:",
    "        elif not patrol_active and not landing_active and not corvette_active and not usv_active:"
  ],
  [
    "    _m03_sync()\n",
    "    _m03_sync()\n    _m08_sync()\n"
  ],
  [
    "func _display_role(role: String) -> void:\n",
    "func _display_role(role: String) -> void:\n    if role==M08_STUDIO_ROLE:\n        _m08_open()\n        return\n    _m08_leave()\n"
  ],
  [
    "func _on_role(index: int) -> void:\n",
    "func _on_role(index: int) -> void:\n    if _m08_index>=0 and index==_m08_index:\n        _m08_open()\n        return\n"
  ],
  [
    "func _m03_create_controls() -> void:",
    "\n# M08 additive candidate: one native selector, camera and preview.\nfunc _m08_create_controls()->void:\n    if role_picker==null or studio_quick_panel==null or studio_animation_panel==null or m08_controls!=null:\n        return\n    _m08_index=role_picker.item_count\n    role_picker.add_item(\"M08 · Dron naval · EN REVISIÓN\")\n    role_picker.set_item_metadata(_m08_index,M08_STUDIO_ROLE)\n    m08_controls=SurfaceDroneControls.new()\n    studio_quick_panel.add_child(m08_controls)\n    studio_quick_panel.move_child(m08_controls,studio_animation_panel.get_index()+1)\n    m08_controls.rebuild_requested.connect(_m08_rebuild)\n    m08_controls.hide()\n\nfunc _m08_open()->void:\n    if m08_controls==null or preview==null or category_picker==null or category_picker.selected!=0:\n        return\n    if m08_controls.faction_picker.selected<0 or m08_controls.faction_picker.selected>=m08_controls.faction_picker.item_count:\n        m08_controls.faction_picker.select(0)\n    if m08_controls.lod_picker.selected<0 or m08_controls.lod_picker.selected>=SurfaceDroneControls.LEVELS.size():\n        m08_controls.lod_picker.select(2)\n    if _role!=M08_STUDIO_ROLE:\n        _display_role(\"line\")\n        if is_instance_valid(camera):\n            _m08_saved_camera=camera.global_transform\n            _m08_saved_projection=camera.projection\n            _m08_saved_size=camera.size\n            _m08_camera_owned=true\n        _role=M08_STUDIO_ROLE\n        m08_controls.select_damage(0)\n    role_picker.select(_m08_index)\n    _m08_rebuild(m08_controls.faction_picker.selected-1,SurfaceDroneControls.LEVELS[m08_controls.lod_picker.selected])\n\nfunc _m08_rebuild_failed()->void:\n    if is_instance_valid(model_root) and model_root.has_meta(\"m08_studio_faction\"):\n        m08_controls.faction_picker.select(int(model_root.get_meta(\"m08_studio_faction\"))+1)\n        m08_controls.lod_picker.select(SurfaceDroneControls.LEVELS.find(int(model_root.get_meta(\"m08_lod\"))))\n        if status_label!=null:\n            status_label.text=\"M08 · cambio rechazado; vista anterior conservada\"\n        return\n    _display_role(\"line\")\n    var fallback:int=NavalArt.ROLES.find(\"line\")\n    if fallback>=0 and fallback<role_picker.item_count:\n        role_picker.select(fallback)\n    if status_label!=null:\n        status_label.text=\"M08 · vista no disponible\"\n\nfunc _m08_rebuild(faction:int,lod:int)->void:\n    if _role!=M08_STUDIO_ROLE or m08_controls==null or preview==null or category_picker==null or category_picker.selected!=0 or not is_instance_valid(camera):\n        return\n    if faction< -1 or faction>=CampStyle.FACTIONS.size() or lod not in SurfaceDroneControls.LEVELS:\n        _m08_rebuild_failed()\n        return\n    var candidate:Node3D=SurfaceDroneArt.build(faction,lod)\n    if not is_instance_valid(candidate):\n        _m08_rebuild_failed()\n        return\n    var expected:String=\"1.4\" if lod==13 else \"1.2\"\n    if candidate.get_meta(\"m08_art_revision\",\"\")!=expected or int(candidate.get_meta(\"m08_lod\",-1))!=lod or (lod==13 and candidate.get_node(\"Buque\").get_meta(\"m08_inspection_finish\",\"\")!=\"1.4\"):\n        candidate.free()\n        _m08_rebuild_failed()\n        return\n    candidate.rotation_degrees.y=_yaw\n    preview.add_child(candidate)\n    var points:PackedVector3Array=SurfaceDroneFrame.capture_new_model(candidate)\n    var old_transform:Transform3D=camera.global_transform\n    var old_projection:Camera3D.ProjectionType=camera.projection\n    var old_size:float=camera.size\n    if points.is_empty() or not SurfaceDroneFrame.fit(camera,candidate,preview,points,_zoom) or not m08_controls.attach_model(candidate,faction):\n        camera.global_transform=old_transform\n        camera.projection=old_projection\n        camera.size=old_size\n        candidate.free()\n        _m08_rebuild_failed()\n        return\n    var previous:Node3D=model_root\n    model_root=candidate\n    model_root.set_meta(\"m08_studio_faction\",faction)\n    _m08_points=points\n    if is_instance_valid(previous):\n        if previous.get_parent()!=null:\n            previous.get_parent().remove_child(previous)\n        previous.queue_free()\n    role_picker.set_item_text(_m08_index,\"M08 · Dron naval · V%s EN REVISIÓN\"%expected)\n    _update_details()\n    _refresh_unified_studio_navigation()\n\nfunc _m08_leave()->void:\n    if m08_controls==null:\n        return\n    if _role==M08_STUDIO_ROLE:\n        _destroyer_restore_generic_faction()\n        if is_instance_valid(_destroyer_water):\n            _destroyer_water.hide()\n    if _m08_camera_owned:\n        if is_instance_valid(camera):\n            camera.global_transform=_m08_saved_camera\n            camera.projection=_m08_saved_projection\n            camera.size=_m08_saved_size\n        _m08_camera_owned=false\n    m08_controls.detach_model()\n    m08_controls.hide()\n    _m08_points=PackedVector3Array()\n\nfunc _m08_sync()->void:\n    if m08_controls==null:\n        return\n    var active:bool=_role==M08_STUDIO_ROLE and category_picker!=null and category_picker.selected==0\n    m08_controls.visible=active and studio_active_tab==0\n    if not active:\n        return\n    if studio_animation_panel!=null:\n        studio_animation_panel.hide()\n    if studio_overview_label!=null and is_instance_valid(model_root):\n        studio_overview_label.text=\"M08 · Dron naval · V%s en revisión\"%str(model_root.get_meta(\"m08_art_revision\",\"?\"))\n    if faction_picker!=null:\n        if not _destroyer_generic_faction_hidden:\n            _destroyer_generic_faction_previous=faction_picker.visible\n            _destroyer_generic_faction_hidden=true\n        faction_picker.hide()\n    if is_instance_valid(_destroyer_water):\n        _destroyer_water.show()\n\nfunc _m08_select_from_url()->void:\n    if not OS.has_feature(\"web\") or m08_controls==null:\n        return\n    var key:String=str(JavaScriptBridge.eval(\"(new URLSearchParams(window.location.search)).get('unidad') || ''\",true)).to_lower()\n    if key not in [\"m08\",\"usv\"]:\n        return\n    category_picker.select(0)\n    _switch_category(0)\n    _m08_open()\n    if _role!=M08_STUDIO_ROLE or not is_instance_valid(model_root) or not model_root.has_meta(\"m08_studio_faction\"):\n        return\n    _studio_select_tab(0)\n    var stage:String=str(JavaScriptBridge.eval(\"(new URLSearchParams(window.location.search)).get('dano') || ''\",true))\n    if stage in [\"0\",\"1\",\"2\",\"3\",\"4\"]:\n        m08_controls.select_damage(stage.to_int())\n    await get_tree().process_frame\n    await get_tree().process_frame\n    if _role==M08_STUDIO_ROLE and is_instance_valid(model_root):\n        _update_camera()\n        _m08_report_entry()\n\nfunc _m08_report_entry()->void:\n    if not OS.has_feature(\"web\") or _role!=M08_STUDIO_ROLE or not is_instance_valid(model_root) or not model_root.has_meta(\"m08_studio_faction\"):\n        return\n    # Read-only evidence only in an explicitly requested revision QA session.\n    if not bool(JavaScriptBridge.eval(\"new URLSearchParams(location.search).get('m08_qa')==='1' && /^[a-f0-9]{40}$/.test(new URLSearchParams(location.search).get('rev') || '')\",true)):\n        return\n    var smoke:Node3D=model_root.get_node(\"Buque/Dano/Humo\")\n    var fire:Node3D=model_root.get_node(\"Buque/Dano/Fuego\")\n    var info:Dictionary={\"role\":_role,\"revision\":str(model_root.get_meta(\"m08_art_revision\")),\"lod\":int(model_root.get_meta(\"m08_lod\")),\"stage\":int(model_root.get_meta(\"m08_damage\")),\"same_selector\":role_picker.selected==_m08_index,\"same_viewport\":model_root.get_parent()==preview,\"factions\":m08_controls.faction_picker.item_count,\"lod_states\":m08_controls.lod_picker.item_count,\"damage_states\":m08_controls.damage_picker.item_count,\"controls_visible\":m08_controls.is_visible_in_tree(),\"frame_points\":_m08_points.size(),\"visible_smoke\":smoke.is_visible_in_tree(),\"visible_fire\":fire.is_visible_in_tree(),\"smoke_sprites\":smoke.get_child_count(),\"viewport_width\":preview.size.x,\"viewport_height\":preview.size.y}\n    JavaScriptBridge.eval(\"window.__tarvokaM08Entry = \"+JSON.stringify(info),true)\n\nfunc _m03_create_controls() -> void:"
  ]
];
function applyOverlay(input,changes,reverse=false){if(typeof input!=="string")throw Error("source must be text");let out=input;for(const pair of reverse?[...changes].reverse():changes){const [old,replacement]=reverse?[pair[1],pair[0]]:pair;const i=out.indexOf(old);if(i<0||i!==out.lastIndexOf(old))throw Error("missing or ambiguous M08 anchor: "+old.slice(0,100));out=out.slice(0,i)+replacement+out.slice(i+old.length)}return out}
function main(args){
 const fs=require("node:fs"),path=require("node:path");
 if(args.length!==2)throw Error("usage: node prepare_m08_studio_overlay.cjs INPUT OUTPUT");
 const input=path.resolve(args[0]),output=path.resolve(args[1]);
 if(input===output||fs.existsSync(output))throw Error("refusing overwrite");
 const original=fs.readFileSync(input,"utf8"),result=applyOverlay(original,CHANGES);
 if(applyOverlay(result,CHANGES,true)!==original)throw Error("reverse verification failed");
 fs.writeFileSync(output,result,{flag:"wx"});
 console.log("PASS M08 offline overlay only; no native import or deployment");
}
module.exports={applyOverlay,CHANGES};
if(require.main===module)main(process.argv.slice(2));
