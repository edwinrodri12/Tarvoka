#!/usr/bin/env node
"use strict";
// Local candidate only. Apply after the existing M07/M08 overlays when present.
// Never overwrite the input or deploy Pages.
const fs=require("node:fs");
const path=require("node:path");
const METHODS=String.raw`
# M04: one native unit picker, camera, viewport and quick panel.
func _m04_create_controls()->void:
    if role_picker==null or studio_quick_panel==null or studio_animation_panel==null or m04_controls!=null:
        return
    _m04_index=role_picker.item_count
    role_picker.add_item("M04 · Fragata · EN REVISIÓN")
    role_picker.set_item_metadata(_m04_index,M04_STUDIO_ROLE)
    m04_controls=FrigateControls.new()
    studio_quick_panel.add_child(m04_controls)
    studio_quick_panel.move_child(m04_controls,studio_animation_panel.get_index()+1)
    m04_controls.rebuild_requested.connect(_m04_rebuild)
    m04_controls.hide()

func _m04_open()->void:
    if m04_controls==null or preview==null or category_picker==null or category_picker.selected!=0:
        return
    if m04_controls.faction_picker.selected<0 or m04_controls.faction_picker.selected>=m04_controls.faction_picker.item_count:
        m04_controls.faction_picker.select(0)
    if m04_controls.lod_picker.selected<0 or m04_controls.lod_picker.selected>=FrigateControls.LEVELS.size():
        m04_controls.lod_picker.select(2)
    if _role!=M04_STUDIO_ROLE:
        _display_role("line")
        if is_instance_valid(camera):
            _m04_saved_camera=camera.global_transform
            _m04_saved_projection=camera.projection
            _m04_saved_size=camera.size
            _m04_camera_owned=true
        _role=M04_STUDIO_ROLE
        m04_controls.select_damage(0)
    role_picker.select(_m04_index)
    _m04_rebuild(m04_controls.faction_picker.selected-1,FrigateControls.LEVELS[m04_controls.lod_picker.selected])

func _m04_rebuild_failed()->void:
    if is_instance_valid(model_root) and model_root.has_meta("m04_studio_faction"):
        m04_controls.faction_picker.select(int(model_root.get_meta("m04_studio_faction"))+1)
        m04_controls.lod_picker.select(FrigateControls.LEVELS.find(int(model_root.get_meta("m04_lod"))))
        if status_label!=null:
            status_label.text="M04 · cambio rechazado; vista anterior conservada"
        return
    _display_role("line")
    var fallback:int=NavalArt.ROLES.find("line")
    if fallback>=0 and fallback<role_picker.item_count:
        role_picker.select(fallback)
    if status_label!=null:
        status_label.text="M04 · vista no disponible"

func _m04_rebuild(faction:int,lod:int)->void:
    if _role!=M04_STUDIO_ROLE or m04_controls==null or preview==null or category_picker==null or category_picker.selected!=0 or not is_instance_valid(camera):
        return
    if faction< -1 or faction>=CampStyle.FACTIONS.size() or lod not in FrigateControls.LEVELS:
        _m04_rebuild_failed()
        return
    var candidate:Node3D=FrigateArt.build(faction,lod)
    if not is_instance_valid(candidate):
        _m04_rebuild_failed()
        return
    if candidate.get_meta("m04_art_revision","")!=("1.3" if lod==13 else "1.2") or int(candidate.get_meta("m04_lod",-1))!=lod or int(candidate.get_meta("m04_faction",-2))!=faction:
        candidate.free()
        _m04_rebuild_failed()
        return
    candidate.rotation_degrees.y=_yaw
    preview.add_child(candidate)
    var points:PackedVector3Array=FrigateFrame.capture_new_model(candidate)
    var old_transform:Transform3D=camera.global_transform
    var old_projection:Camera3D.ProjectionType=camera.projection
    var old_size:float=camera.size
    if points.is_empty() or not FrigateFrame.fit(camera,candidate,preview,points,_zoom) or not m04_controls.attach_model(candidate,faction):
        camera.global_transform=old_transform
        camera.projection=old_projection
        camera.size=old_size
        candidate.free()
        _m04_rebuild_failed()
        return
    var previous:Node3D=model_root
    model_root=candidate
    model_root.set_meta("m04_studio_faction",faction)
    _m04_points=points
    if is_instance_valid(previous):
        if previous.get_parent()!=null:
            previous.get_parent().remove_child(previous)
        previous.queue_free()
    role_picker.set_item_text(_m04_index,"M04 · Fragata · V%s EN REVISIÓN"%str(candidate.get_meta("m04_art_revision")))
    _update_details()
    _refresh_unified_studio_navigation()

func _m04_leave()->void:
    if m04_controls==null:
        return
    if _role==M04_STUDIO_ROLE:
        _destroyer_restore_generic_faction()
        if is_instance_valid(_destroyer_water):
            _destroyer_water.hide()
    if _m04_camera_owned:
        if is_instance_valid(camera):
            camera.global_transform=_m04_saved_camera
            camera.projection=_m04_saved_projection
            camera.size=_m04_saved_size
        _m04_camera_owned=false
    m04_controls.detach_model()
    m04_controls.hide()
    _m04_points=PackedVector3Array()

func _m04_sync()->void:
    if m04_controls==null:
        return
    var active:bool=_role==M04_STUDIO_ROLE and category_picker!=null and category_picker.selected==0
    m04_controls.visible=active and studio_active_tab==0
    if not active:
        return
    if studio_animation_panel!=null:
        studio_animation_panel.hide()
    if studio_overview_label!=null:
        studio_overview_label.text="M04 · Fragata · V%s en revisión"%str(model_root.get_meta("m04_art_revision","?")) if is_instance_valid(model_root) else "M04 · Fragata · en revisión"
    if faction_picker!=null:
        if not _destroyer_generic_faction_hidden:
            _destroyer_generic_faction_previous=faction_picker.visible
            _destroyer_generic_faction_hidden=true
        faction_picker.hide()
    if is_instance_valid(_destroyer_water):
        _destroyer_water.show()

func _m04_select_from_url()->void:
    if not OS.has_feature("web") or m04_controls==null:
        return
    var key:String=str(JavaScriptBridge.eval("(new URLSearchParams(window.location.search)).get('unidad') || ''",true)).to_lower().strip_edges()
    if key not in ["m04","frigate","fragata"]:
        return
    category_picker.select(0)
    _switch_category(0)
    _m04_open()
    if _role!=M04_STUDIO_ROLE or not is_instance_valid(model_root) or not model_root.has_meta("m04_studio_faction"):
        return
    _studio_select_tab(0)
    var damage:String=str(JavaScriptBridge.eval("(new URLSearchParams(window.location.search)).get('dano') || ''",true))
    if damage in ["0","1","2","3","4"]:
        m04_controls.select_damage(damage.to_int())
    await get_tree().process_frame
    await get_tree().process_frame
    if _role==M04_STUDIO_ROLE and is_instance_valid(model_root):
        _update_camera()
        if _m04_qa_enabled():
            JavaScriptBridge.eval("window.__tarvokaM04Entry = "+JSON.stringify(_m04_entry_evidence()),true)
            var menu:PopupMenu=role_picker.get_popup()
            if not menu.visibility_changed.is_connected(_m04_selector_report):
                menu.visibility_changed.connect(_m04_selector_report)
                menu.id_focused.connect(_m04_selector_focus)
                role_picker.item_selected.connect(_m04_selector_focus)
            _m04_selector_report()

func _m04_qa_enabled()->bool:
    return OS.has_feature("web") and bool(JavaScriptBridge.eval("new URLSearchParams(location.search).get('m04_qa')==='1' && /^[a-f0-9]{40}$/.test(new URLSearchParams(location.search).get('rev') || '')",true))

func _m04_selector_focus(_index:int)->void:
    _m04_selector_report.call_deferred()

func _m04_selector_report()->void:
    if not _m04_qa_enabled() or not is_instance_valid(role_picker) or not is_instance_valid(preview) or not is_instance_valid(model_root):
        return
    var menu:PopupMenu=role_picker.get_popup()
    var screen:Rect2=get_viewport().get_visible_rect()
    var bounds:Rect2=role_picker.get_global_rect()
    if not screen.has_area() or not bounds.has_area():
        return
    var center:Vector2=(bounds.get_center()-screen.position)/screen.size
    var bastion_index:int=-1
    for i in range(role_picker.item_count):
        if role_picker.get_item_text(i).begins_with("Bastión P06"):
            bastion_index=i
            break
    var info:Dictionary={"role":_role,"selected":role_picker.selected,"frigate_index":_m04_index,"bastion_index":bastion_index,"items":role_picker.item_count,"menu_open":menu.visible,"focused":menu.get_focused_item(),"picker_x":center.x,"picker_y":center.y,"model_id":str(model_root.get_instance_id()),"viewport_id":str(preview.get_instance_id()),"same_viewport":model_root.get_parent()==preview,"frigate":model_root.has_meta("m04_studio_faction")}
    if not menu.visible and _role==M04_STUDIO_ROLE and bool(info["frigate"]):
        info["model"]=_m04_entry_evidence()
    JavaScriptBridge.eval("window.__tarvokaM04Selector = "+JSON.stringify(info),true)

func _m04_entry_evidence()->Dictionary:
    if _role!=M04_STUDIO_ROLE or not is_instance_valid(model_root) or not model_root.has_meta("m04_studio_faction"):
        return {}
    var info:Dictionary={"role":_role,"revision":str(model_root.get_meta("m04_art_revision")),"lod":int(model_root.get_meta("m04_lod")),"stage":int(model_root.get_meta("m04_damage")),"same_selector":role_picker.selected==_m04_index,"same_viewport":model_root.get_parent()==preview,"factions":m04_controls.faction_picker.item_count,"lod_states":m04_controls.lod_picker.item_count,"damage_states":m04_controls.damage_picker.item_count,"controls_visible":m04_controls.is_visible_in_tree(),"frame_points":_m04_points.size(),"viewport_width":preview.size.x,"viewport_height":preview.size.y}
    var mapped:int=0
    var meshes:int=0
    var alpha:int=0
    for item in model_root.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if not part.is_visible_in_tree() or part.mesh==null:
            continue
        meshes+=1
        var mat:=part.material_override as StandardMaterial3D
        if mat==null or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
            alpha+=1
        elif mat.normal_enabled and mat.normal_texture!=null:
            mapped+=1
    var sprites:int=0
    for item in model_root.find_children("*","Sprite3D",true,false):
        if (item as Sprite3D).is_visible_in_tree():
            sprites+=1
    var smoke:=model_root.get_node("Buque/Damage/Smoke") as Node3D
    var flame:=model_root.get_node("Buque/Damage/Flame") as Node3D
    info["visible_smoke"]=smoke.is_visible_in_tree()
    info["visible_fire"]=flame.is_visible_in_tree()
    info["visible_sprites"]=sprites
    info["normal_mapped_meshes"]=mapped
    info["visible_meshes"]=meshes
    info["unexpected_alpha"]=alpha
    var lo:=Vector2(INF,INF)
    var hi:=Vector2(-INF,-INF)
    var depths:=Vector2(INF,-INF)
    for p in _m04_points:
        var world:Vector3=model_root.to_global(p)
        var pixel:Vector2=camera.unproject_position(world)
        var depth:float=-camera.to_local(world).z
        lo=lo.min(pixel)
        hi=hi.max(pixel)
        depths.x=minf(depths.x,depth)
        depths.y=maxf(depths.y,depth)
    var dim:Vector2=Vector2(preview.size)
    info["envelope"]={"left":lo.x/dim.x,"top":lo.y/dim.y,"right":hi.x/dim.x,"bottom":hi.y/dim.y,"min_depth":depths.x,"max_depth":depths.y,"near":camera.near,"far":camera.far}
    info["controls_in_quick_panel"]=m04_controls.get_parent()==studio_quick_panel
    info["generic_animation_hidden"]=not studio_animation_panel.visible
    info["generic_faction_hidden"]=not faction_picker.visible
    info["water_visible"]=is_instance_valid(_destroyer_water) and _destroyer_water.visible
    var min_touch:float=INF
    var actions:int=0
    for item in m04_controls.find_children("*","BaseButton",true,false):
        var button:=item as BaseButton
        if button.is_visible_in_tree():
            min_touch=minf(min_touch,button.size.y)
            actions+=1
    info["min_touch_height"]=min_touch if actions>0 else 0.0
    info["visible_actions"]=actions
    return info

`;
function changes(hasM08){
  const tail=hasM08?"_m08":"_m03";
  const roles='["patrol",M07_STUDIO_ROLE,M03_STUDIO_ROLE'+(hasM08?",M08_STUDIO_ROLE":"")+']';
  const inactive="elif not patrol_active and not landing_active and not corvette_active"+(hasM08?" and not usv_active":"");
  return [
    ['const M03_STUDIO_ROLE := "m03_corvette"','const M03_STUDIO_ROLE := "m03_corvette"\nconst FrigateArt=preload("res://scripts/ui/M04FrigateV1.gd")\nconst FrigateControls=preload("res://scripts/ui/M04StudioControlsV1.gd")\nconst FrigateFrame=preload("res://scripts/ui/M04StudioFrameV1.gd")\nconst M04_STUDIO_ROLE:="m04_frigate"\nvar m04_controls:FrigateControls\nvar _m04_index:int=-1\nvar _m04_points:PackedVector3Array=PackedVector3Array()\nvar _m04_camera_owned:bool=false\nvar _m04_saved_camera:Transform3D=Transform3D.IDENTITY\nvar _m04_saved_projection:Camera3D.ProjectionType=Camera3D.PROJECTION_ORTHOGONAL\nvar _m04_saved_size:float=1.0'],
    ["    "+tail+"_create_controls()\n","    "+tail+"_create_controls()\n    _m04_create_controls()\n"],
    ['        call_deferred("'+tail+'_select_from_url")','        call_deferred("'+tail+'_select_from_url")\n        call_deferred("_m04_select_from_url")'],
    ["func _switch_category(index: int) -> void:\n","func _switch_category(index: int) -> void:\n    if index!=0:\n        _m04_leave()\n"],
    ["if _role in "+roles+" and is_instance_valid(model_root):","if _role in "+roles.slice(0,-1)+",M04_STUDIO_ROLE] and is_instance_valid(model_root):"],
    ["if _role in "+roles+":","if _role in "+roles.slice(0,-1)+",M04_STUDIO_ROLE]:"],
    ["func _update_camera() -> void:\n","func _update_camera() -> void:\n    if _role==M04_STUDIO_ROLE and is_instance_valid(camera):\n        FrigateFrame.fit(camera,model_root,preview,_m04_points,_zoom)\n        return\n"],
    ["func _reset_camera() -> void:\n","func _reset_camera() -> void:\n    if _role==M04_STUDIO_ROLE:\n        _yaw=-32.0\n        _zoom=1.0\n        if is_instance_valid(model_root):\n            model_root.rotation_degrees.y=_yaw\n        _update_camera()\n        return\n"],
    ["func _update_details() -> void:\n","func _update_details() -> void:\n    if _role==M04_STUDIO_ROLE and is_instance_valid(model_root):\n        if detail_label!=null:\n            detail_label.text=\"M04 · Fragata · %d mallas reales\"%NavalArt.inspect_meshes(model_root)\n        if status_label!=null:\n            status_label.text=\"Modelo nativo V%s · candidato visual\"%str(model_root.get_meta(\"m04_art_revision\",\"?\"))\n        return\n"],
    ["    var corvette_active: bool = _role == M03_STUDIO_ROLE and category_picker != null and category_picker.selected == 0","    var frigate_active:bool=_role==M04_STUDIO_ROLE and category_picker!=null and category_picker.selected==0\n    var corvette_active: bool = _role == M03_STUDIO_ROLE and category_picker != null and category_picker.selected == 0"],
    [inactive+":",inactive+" and not frigate_active:"],
    ["    "+tail+"_sync()\n","    "+tail+"_sync()\n    _m04_sync()\n"],
    ["func _display_role(role: String) -> void:\n","func _display_role(role: String) -> void:\n    if role==M04_STUDIO_ROLE:\n        _m04_open()\n        return\n    _m04_leave()\n"],
    ["func _on_role(index: int) -> void:\n","func _on_role(index: int) -> void:\n    if _m04_index>=0 and index==_m04_index:\n        _m04_open()\n        return\n"],
    ["func _m03_create_controls() -> void:",METHODS+"func _m03_create_controls() -> void:"]
  ];
}
function applyOverlay(input,reverse=false){
  if(typeof input!=="string")throw Error("source must be text");
  const cs=changes(input.includes('const M08_STUDIO_ROLE:='));
  let out=input;
  for(const pair of reverse?[...cs].reverse():cs){
    const [old,replacement]=reverse?[pair[1],pair[0]]:pair;
    const index=out.indexOf(old);
    if(index<0||index!==out.lastIndexOf(old))throw Error("missing or ambiguous M04 anchor: "+old.slice(0,100));
    out=out.slice(0,index)+replacement+out.slice(index+old.length);
  }
  return out;
}
function main(args){
  if(args.length!==2)throw Error("usage: node prepare_m04_studio_overlay.cjs INPUT OUTPUT");
  const input=path.resolve(args[0]),output=path.resolve(args[1]);
  if(input===output||fs.existsSync(output))throw Error("refusing overwrite");
  const source=fs.readFileSync(input,"utf8"),result=applyOverlay(source);
  if(applyOverlay(result,true)!==source)throw Error("reverse verification failed");
  fs.writeFileSync(output,result,{flag:"wx"});
  console.log("PASS M04 local shared Studio candidate; not compiled or deployed");
}
module.exports={applyOverlay,changes};
if(require.main===module)main(process.argv.slice(2));
