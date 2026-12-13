extends "res://tests/test_guard_pack_textile_review.gd"
const Panels=preload("res://scripts/ui/InfantryGuardShoulderPanelReview.gd")
const PANEL_OUT:String="res://build/qa/guard-shoulder-panel"

func _panel_frame(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(PANEL_OUT+"/"+label+".png")==OK,"capture "+label)
    return im.get_data()

func _panel_uv(old:ArrayMesh,new_mesh:ArrayMesh)->bool:
    if old.get_faces()!=new_mesh.get_faces() or old.get_aabb()!=new_mesh.get_aabb():return false
    var before:Array=old.surface_get_arrays(0)
    var after:Array=new_mesh.surface_get_arrays(0)
    if before[Mesh.ARRAY_VERTEX]!=after[Mesh.ARRAY_VERTEX]:return false
    var uv:PackedVector2Array=after[Mesh.ARRAY_TEX_UV]
    if uv.size()!=132:return false
    var broad:int=0
    for i in range(0,uv.size(),3):
        var quiet:bool=true
        var detail:bool=true
        for j in range(3):
            var p:Vector2=uv[i+j]
            quiet=quiet and p.x>=.85 and Panels._height(p)==0.0
            detail=detail and p.x>=.059 and p.x<=.761 and p.y>=.099 and p.y<=.901
        if not (quiet or detail) or absf((uv[i+1]-uv[i]).cross(uv[i+2]-uv[i]))<1e-9:return false
        if detail:broad+=1
    return broad==12

func _press_panels(studio:Control)->bool:
    var buttons:Array[Button]=[]
    for node in studio._guard_grip_panel.find_children("*","Button",true,false):
        var b:Button=node as Button
        if b.text=="Hombreras PBR":buttons.append(b)
    if buttons.size()!=1 or not buttons[0].is_visible_in_tree() or buttons[0].disabled:return false
    buttons[0].pressed.emit()
    return true

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PANEL_OUT))==OK,"output")
    check(Panels.mesh_with_uv(null)==null,"missing mesh rejected")
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not Panels.select(actor,true),"tactical default excluded")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor) or not HeadComparison.select(actor,true) or not Lens.select(actor,true) or not Chest.select(actor,true) or not Textile.select(actor,true):
            check(false,"existing layers");actor.free();continue
        var pads:Array[MeshInstance3D]=[]
        var originals:Array[ArrayMesh]=[]
        var materials:Array[StandardMaterial3D]=[]
        for label in Panels.PIECES:
            var part:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
            pads.append(part)
            originals.append(part.mesh as ArrayMesh)
            materials.append(part.material_override as StandardMaterial3D)
        var base:Dictionary=_state(actor)
        var budget:int=_visible_triangles(actor)
        var missing:MeshInstance3D=actor.find_child("V3_IdentidadMangaMapa_1",true,false) as MeshInstance3D
        missing.hide()
        var invalid:Dictionary=_state(actor)
        check(not Panels.select(actor,true) and _state(actor)==invalid and not actor.has_meta(Panels.BANK),"cold invalid badge rejected")
        missing.show()
        if not Panels.select(actor,true):
            check(false,"paired panel selection");actor.free();continue
        var active:Dictionary=_state(actor)
        var keys:Array[String]=[]
        var material_ids:Dictionary={}
        var map_ids:Dictionary={}
        var maps_ok:bool=true
        for i in range(pads.size()):
            var part:MeshInstance3D=pads[i]
            keys.append(str(actor.get_path_to(part)))
            check(_panel_uv(originals[i],part.mesh as ArrayMesh),"44 triangle geometry and 12 planar faces "+Panels.PIECES[i])
            maps_ok=maps_ok and not _pack_maps(part.material_override as StandardMaterial3D,materials[i]).is_empty()
            material_ids[part.material_override.get_instance_id()]=true
            var mat:StandardMaterial3D=part.material_override as StandardMaterial3D
            if mat.albedo_texture!=null and mat.roughness_texture!=null and mat.normal_texture!=null:
                map_ids["%d:%d:%d"%[mat.albedo_texture.get_instance_id(),mat.roughness_texture.get_instance_id(),mat.normal_texture.get_instance_id()]]=true
        check(maps_ok,"bounded scalar roughness and quiet UV island")
        if materials[0]==materials[1]:check(pads[0].material_override==pads[1].material_override,"share identical source coating")
        else:check(material_ids.size()==2,"preserve distinct source materials")
        var expected_sets:int=1 if materials[0].roughness==materials[1].roughness else 2
        check(map_ids.size()==expected_sets,"share exact roughness atlas without tint loss")
        var changed:int=0
        for key in base:
            if base[key]==active[key]:continue
            changed+=1
            check(key in keys,"only molded shoulder pads")
            for field in ["parent","transform","visible","bounds"]:check(base[key][field]==active[key][field],"preserve "+field)
        check(changed==2 and base.size()==active.size() and _visible_triangles(actor)==budget,"same geometry budget")
        var original_transform:Transform3D=pads[1].transform
        pads[1].position.x+=.001
        var bad:Dictionary=_state(actor)
        check(not Panels.select(actor,false) and _state(actor)==bad,"reject late pad mutation atomically")
        pads[1].transform=original_transform
        var bank:Dictionary=actor.get_meta(Panels.BANK)
        for malformed in [{"rows":1},{"rows":[false,false],"hardware":bank["hardware"]},{"rows":[bank["rows"][1],bank["rows"][0]],"hardware":bank["hardware"]}]:
            actor.set_meta(Panels.BANK,malformed)
            check(not Panels.select(actor,true) and not Panels.select(actor,false) and _state(actor)==active,"malformed resource bank rejected")
        actor.set_meta(Panels.BANK,bank)
        actor.set_meta(Panels.FLAG,false)
        check(not Panels.select(actor,false) and not Panels.select(actor,true) and _state(actor)==active,"false active marker rejected")
        actor.set_meta(Panels.FLAG,true)
        var coat:StandardMaterial3D=pads[1].material_override as StandardMaterial3D
        coat.normal_scale=.5
        check(not Panels.select(actor,false) and not Panels.select(actor,true) and _state(actor)==active,"altered normal strength rejected")
        coat.normal_scale=1.0
        var rough:Texture2D=coat.roughness_texture
        coat.roughness_texture=coat.albedo_texture
        check(not Panels.select(actor,false) and not Panels.select(actor,true) and _state(actor)==active,"substituted atlas rejected")
        coat.roughness_texture=rough
        check(Panels.select(actor,false) and _state(actor)==base,"exact restore")
        check(Panels.select(actor,true) and _state(actor)==active,"warm resource reuse")
        var poses:int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",actor,kind,phase,heading),"pose")
                    var e:Dictionary=_error(actor)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"grip")
                    poses+=1
        for stage in range(5):
            check(Family.set_damage(actor,stage),"damage")
            for i in range(pads.size()):
                check(pads[i].mesh.get_instance_id()==active[keys[i]]["mesh"] and pads[i].material_override.get_instance_id()==active[keys[i]]["material"],"retain both panels during damage")
        rows.append({"faction":faction,"poses":poses,"damage":5,"triangle_delta":0,"panels":2,"texture_sets":map_ids.size(),"materials":material_ids.size(),"texture_bytes":map_ids.size()*152915,"maps_ok":maps_ok,"integrity_faults":6})
        actor.free()
    root.size=Vector2i(1280,720)
    var scene:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:quit(1);return
    var studio:Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    studio.call("_display_role","line")
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"actual native scene")
    var actor:Node3D=studio.model_root
    check(HeadComparison.select(actor,true) and Lens.select(actor,true) and MaskShellReview.select(actor,true) and HelmetDetail.select(actor,true) and EarPanel.select(actor,true) and Chest.select(actor,true) and Textile.select(actor,true),"all previous optional panels coexist")
    await process_frame
    await process_frame
    check(studio.call("_guard_web_controls_snapshot").get("buttons",{}).get("shoulder_panel",{}).get("label_fits")==true,"desktop shoulder label fits")
    studio.set_process(false)
    var left:MeshInstance3D=actor.find_child(Panels.PIECES[0],true,false) as MeshInstance3D
    var right:MeshInstance3D=actor.find_child(Panels.PIECES[1],true,false) as MeshInstance3D
    var view:SubViewport=studio.preview
    var camera:Camera3D=studio.camera
    var center:Vector3=(left.to_global(left.mesh.get_aabb().get_center())+right.to_global(right.mesh.get_aabb().get_center()))*.5
    var views:Dictionary={}
    for spec in [[Vector3(0,.25,-1),"front"],[Vector3(.8,.32,-1),"oblique"],[Vector3(-.8,.32,-1),"opposite"]]:
        var label:String=spec[1]
        var direction:Vector3=(actor.global_transform.basis*(spec[0] as Vector3)).normalized()
        camera.projection=Camera3D.PROJECTION_ORTHOGONAL
        camera.size=1.55
        camera.near=.05
        camera.far=100.0
        camera.global_position=center+direction*6.0
        camera.look_at(center,Vector3.UP)
        var original:Dictionary=_state(actor)
        var region:Rect2i=_pack_rect(left,camera,view.size).merge(_pack_rect(right,camera,view.size))
        var before:PackedByteArray=await _panel_frame(view,label+"_original")
        var entry:Dictionary=studio.call("_guard_entry_evidence")
        var pose:Transform3D=camera.global_transform
        var zoom:float=camera.size
        check(_press_panels(studio) and actor.has_meta(Panels.FLAG),"native shoulder button "+label)
        var current:Dictionary=studio.call("_guard_entry_evidence")
        var panels:Dictionary=current.get("shoulder_panel",{})
        check(panels.get("active")==true and panels.get("parts",[]).size()==2 and panels.get("hardware")==entry.get("shoulder_panel",{}).get("hardware"),"native panel evidence")
        for key in entry:
            if key!="shoulder_panel":check(current.get(key)==entry[key],"independent "+key)
        var after:PackedByteArray=await _panel_frame(view,label+"_candidate")
        var proof:Dictionary=_pixel_proof(before,after,view.size,region)
        check(_pixel_gate(proof),"localized shoulder raster "+label)
        check(_press_panels(studio) and not actor.has_meta(Panels.FLAG) and _state(actor)==original,"native restore "+label)
        check(studio.call("_guard_entry_evidence")==entry and camera.global_transform==pose and camera.size==zoom and studio.preview==view and studio.model_root==actor,"exact native actor and camera")
        var restored:PackedByteArray=await _panel_frame(view,label+"_restored")
        check(restored==before,"exact raster "+label)
        views[label]=proof
    studio.set_process(true)
    root.size=Vector2i(844,390)
    await process_frame
    await process_frame
    check(studio.call("_guard_web_controls_snapshot").get("buttons",{}).get("shoulder_panel",{}).get("label_fits")==true,"landscape shoulder label fits")
    var mobile:Dictionary=_state(actor)
    check(_press_panels(studio) and actor.has_meta(Panels.FLAG),"mobile native activate")
    check(_press_panels(studio) and _state(actor)==mobile,"mobile native restore")
    check(_press_panels(studio) and actor.has_meta(Panels.FLAG),"active before role switch")
    var retired:WeakRef=weakref(actor)
    studio.call("_display_role","infantry_engineer")
    await process_frame
    var specialist:Node3D=studio.model_root
    studio.call("_guard_shoulder_panel_button")
    check(studio.model_root==specialist and not specialist.has_meta(Panels.FLAG) and studio.call("_guard_shoulder_panel_evidence").is_empty(),"role isolation")
    await process_frame
    await process_frame
    check(retired.get_ref()==null,"retired actor released")
    studio.free()
    var other:Node3D=Models.build("infantry_engineer",0,true,8)
    root.add_child(other)
    check(not Panels.select(other,true) and not other.has_meta(Panels.BANK),"specialist excluded")
    other.free()
    var file:FileAccess=FileAccess.open(PANEL_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"views":views,"failures":failures,"native_button":true,"scope":"paired optional molded shoulder PBR; tactical default unchanged"},"  "))
        file.close()
    if failures==0:print("PASS GUARD SHOULDER PANEL PBR")
    quit(0 if failures==0 else 1)
