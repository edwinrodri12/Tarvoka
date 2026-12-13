extends "res://tests/test_guard_shoulder_panel_review.gd"
const Exterior=preload("res://scripts/ui/InfantryGuardEquipmentShellReview.gd")
const Soles=preload("res://scripts/ui/InfantryGuardSoleSurfaceReview.gd")
const SHELL_OUT:String="res://build/qa/guard-equipment-shell"

func _shell_capture(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(SHELL_OUT+"/"+label+".png")==OK,"capture "+label)
    return im.get_data()

func _sealed(mesh:ArrayMesh)->bool:
    var f:PackedVector3Array=mesh.get_faces()
    if f.size()!=132:return false
    var edges:Dictionary={}
    for i in range(0,f.size(),3):
        if (f[i+1]-f[i]).cross(f[i+2]-f[i]).length_squared()<1e-14:return false
        for j in range(3):
            var a:String=str(f[i+j])
            var b:String=str(f[i+(j+1)%3])
            var key:String=a+"|"+b if a<b else b+"|"+a
            var row:Vector2i=edges.get(key,Vector2i.ZERO)
            row.x+=1
            row.y+=1 if a<b else -1
            edges[key]=row
    for key in edges:
        if edges[key]!=Vector2i(2,0):return false
    return edges.size()==66

func _press_equipment(studio:Control,label:String)->bool:
    var buttons:Array[Button]=[]
    for node in studio._guard_grip_panel.find_children("*","Button",true,false):
        var b:Button=node as Button
        if b.text==label:buttons.append(b)
    if buttons.size()!=1 or not buttons[0].is_visible_in_tree() or buttons[0].disabled:return false
    buttons[0].pressed.emit()
    return true

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHELL_OUT))==OK,"output")
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not Exterior.select(actor,true),"tactical default excluded")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor) or not HeadComparison.select(actor,true) or not Lens.select(actor,true) or not Chest.select(actor,true) or not Textile.select(actor,true) or not Panels.select(actor,true) or not Soles.select(actor,true):
            check(false,"certified layers");actor.free();continue
        var gun:Node3D=actor.find_child("ArmamentoRig",true,false) as Node3D
        var base:Dictionary=_state(actor)
        var budget:int=_visible_triangles(actor)
        var fixed:MeshInstance3D=gun.get_node("FaccionMarcadorFusil") as MeshInstance3D
        fixed.hide()
        var invalid:Dictionary=_state(actor)
        check(not Exterior.select(actor,true) and _state(actor)==invalid and not actor.has_meta(Exterior.BANK),"reject missing faction marker")
        fixed.show()
        if not Exterior.select(actor,true):
            check(false,"apply fictional shell");actor.free();continue
        var active:Dictionary=_state(actor)
        var expected:Array[String]=[]
        for label in Exterior.PIECES:
            var p:MeshInstance3D=gun.get_node(NodePath(label)) as MeshInstance3D
            var key:String=str(actor.get_path_to(p))
            expected.append(key)
            check(p.mesh is ArrayMesh and _sealed(p.mesh as ArrayMesh),"sealed shell "+label)
            check(p.mesh.get_aabb().is_equal_approx(base[key]["bounds"]),"preserve bounds")
            var mat:StandardMaterial3D=p.material_override as StandardMaterial3D
            check(mat.normal_enabled and mat.normal_texture!=null and mat.albedo_texture!=null and mat.roughness_texture!=null and mat.roughness_texture_channel==BaseMaterial3D.TEXTURE_CHANNEL_RED,"PBR shell")
        var contact:MeshInstance3D=gun.get_node(NodePath(Exterior.CONTACT)) as MeshInstance3D
        var contact_key:String=str(actor.get_path_to(contact))
        check(contact.mesh is BoxMesh and Exterior._box_regions(contact.mesh as BoxMesh).size()==6,"original contact primitive and six UV faces")
        check(base[contact_key]["mesh"]==active[contact_key]["mesh"] and base[contact_key]["material"]!=active[contact_key]["material"],"contact material only")
        var contact_mat:StandardMaterial3D=contact.material_override as StandardMaterial3D
        check(contact_mat.normal_enabled and contact_mat.albedo_texture!=null and contact_mat.roughness_texture!=null and contact_mat.normal_texture!=null,"visible exterior PBR maps")
        var changed:int=0
        for key in base:
            if base[key]==active[key]:continue
            changed+=1
            check(key in expected or key==contact_key,"only shell and outer contact material changed")
            for f in ["parent","transform","visible"]:check(base[key][f]==active[key][f],"preserve "+f)
        check(changed==4 and base.size()==active.size() and _visible_triangles(actor)==budget+Exterior.EXTRA_TRIANGLES,"bounded geometry")
        var saved:Dictionary=actor.get_meta(Exterior.BANK)
        actor.set_meta(Exterior.BANK,{"rows":1})
        check(not Exterior.select(actor,false) and _state(actor)==active,"malformed bank rejected atomically")
        actor.set_meta(Exterior.BANK,saved)
        contact.hide()
        var malformed:Dictionary=_state(actor)
        check(not Exterior.select(actor,false) and not Exterior.select(actor,true) and _state(actor)==malformed,"hidden contact rejected atomically")
        contact.show()
        check(Exterior.select(actor,false) and _state(actor)==base,"exact restore")
        check(Exterior.select(actor,true) and _state(actor)==active,"warm reuse")
        var poses:int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",actor,kind,phase,heading),"pose")
                    var e:Dictionary=_error(actor)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"physical grip unchanged")
                    poses+=1
        for stage in range(5):
            check(Family.set_damage(actor,stage),"damage")
            for key in expected+[contact_key]:
                var p:MeshInstance3D=actor.get_node(NodePath(key)) as MeshInstance3D
                check(p.mesh.get_instance_id()==active[key]["mesh"] and p.material_override.get_instance_id()==active[key]["material"],"retained shell")
        rows.append({"faction":faction,"poses":poses,"damage":5,"added_triangles":Exterior.EXTRA_TRIANGLES,"shells":3,"contact_material_only":true})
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
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"actual studio")
    var actor:Node3D=studio.model_root
    check(HeadComparison.select(actor,true) and Lens.select(actor,true) and Chest.select(actor,true) and Textile.select(actor,true) and Panels.select(actor,true) and Soles.select(actor,true),"other finishes coexist")
    await process_frame
    await process_frame
    check(studio.call("_guard_web_controls_snapshot").get("buttons",{}).get("equipment_shell",{}).get("label_fits")==true,"desktop label fits")
    studio.set_process(false)
    var gun:Node3D=actor.find_child("ArmamentoRig",true,false) as Node3D
    var view:SubViewport=studio.preview
    var camera:Camera3D=studio.camera
    var center:Vector3=gun.to_global(Vector3.ZERO)
    var views:Dictionary={}
    for spec in [[Vector3(.25,.45,-1),"side"],[Vector3(.25,.45,1),"opposite"],[Vector3(-.65,.65,-1),"oblique"]]:
        var label:String=spec[1]
        var dir:Vector3=(gun.global_transform.basis*(spec[0] as Vector3)).normalized()
        camera.projection=Camera3D.PROJECTION_ORTHOGONAL
        camera.size=1.35
        camera.near=.05
        camera.far=100.0
        camera.global_position=center+dir*5.0
        camera.look_at(center,Vector3.UP)
        var base:Dictionary=_state(actor)
        var region:=Rect2i()
        for part_name in Exterior.PIECES+[Exterior.CONTACT]:
            var part:MeshInstance3D=gun.get_node(NodePath(part_name)) as MeshInstance3D
            var r:Rect2i=_pack_rect(part,camera,view.size)
            region=r if not region.has_area() else region.merge(r)
        var before:PackedByteArray=await _shell_capture(view,label+"_original")
        var entry:Dictionary=studio.call("_guard_entry_evidence")
        var pose:Transform3D=camera.global_transform
        var zoom:float=camera.size
        check(_press_equipment(studio,"Equipo PBR") and actor.has_meta(Exterior.FLAG),"activate native equipment "+label)
        var current:Dictionary=studio.call("_guard_entry_evidence")
        var detail:Dictionary=current.get("equipment_shell",{})
        check(detail.get("active")==true and detail.get("parts",[]).size()==4 and detail.get("hardware")==entry.get("equipment_shell",{}).get("hardware"),"actual equipment evidence")
        check(current.get("visible_triangles")==int(entry.get("visible_triangles",0))+Exterior.EXTRA_TRIANGLES,"exact triangle delta")
        for key in entry:
            if key not in ["equipment_shell","visible_triangles"]:check(current.get(key)==entry[key],"independent "+key)
        var after:PackedByteArray=await _shell_capture(view,label+"_candidate")
        var proof:Dictionary=_pixel_proof(before,after,view.size,region)
        check(_pixel_gate(proof),"localized exterior raster "+label)
        check(_press_equipment(studio,"Equipo PBR") and not actor.has_meta(Exterior.FLAG) and _state(actor)==base,"restore "+label)
        check(studio.call("_guard_entry_evidence")==entry and camera.global_transform==pose and camera.size==zoom and studio.preview==view and studio.model_root==actor,"exact native actor and camera")
        var restored:PackedByteArray=await _shell_capture(view,label+"_restored")
        check(restored==before,"exact raster "+label)
        views[label]=proof
    studio.set_process(true)
    root.size=Vector2i(844,390)
    await process_frame
    await process_frame
    check(studio.call("_guard_web_controls_snapshot").get("buttons",{}).get("equipment_shell",{}).get("label_fits")==true,"landscape equipment label fits")
    var base:Dictionary=_state(actor)
    check(_press_equipment(studio,"Equipo PBR") and actor.has_meta(Exterior.FLAG),"mobile equipment activate")
    var live:Dictionary=studio.call("_guard_equipment_shell_evidence")
    check(_press_equipment(studio,"Suelas PBR") and not actor.has_meta(Soles.FLAG),"independent sole restore")
    check(studio.call("_guard_equipment_shell_evidence")==live,"sole switch preserves equipment")
    check(_press_equipment(studio,"Suelas PBR") and actor.has_meta(Soles.FLAG),"independent sole activation")
    check(_press_equipment(studio,"Equipo PBR") and _state(actor)==base,"mobile exact restore")
    check(_press_equipment(studio,"Equipo PBR") and actor.has_meta(Exterior.FLAG),"active before role switch")
    var retired:WeakRef=weakref(actor)
    studio.call("_display_role","infantry_engineer")
    await process_frame
    var specialist:Node3D=studio.model_root
    studio.call("_guard_equipment_shell_button")
    check(studio.model_root==specialist and not specialist.has_meta(Exterior.FLAG) and studio.call("_guard_equipment_shell_evidence").is_empty(),"role isolation")
    await process_frame
    await process_frame
    check(retired.get_ref()==null,"retired actor released")
    studio.free()
    var other:Node3D=Models.build("infantry_engineer",0,true,8)
    root.add_child(other)
    check(not Exterior.select(other,true) and not other.has_meta(Exterior.BANK),"specialist excluded")
    other.free()
    var file:FileAccess=FileAccess.open(SHELL_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"views":views,"failures":failures,"native_button":true,"scope":"optional exterior fictional equipment shell; no combat changes"},"  "))
        file.close()
    if failures==0:print("PASS GUARD EQUIPMENT SHELL PBR")
    quit(0 if failures==0 else 1)
