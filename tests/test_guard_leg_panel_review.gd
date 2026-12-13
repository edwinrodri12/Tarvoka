extends "res://tests/test_guard_shoulder_panel_review.gd"
const Legs=preload("res://scripts/ui/InfantryGuardLegPanelReview.gd")
const LegBevel=preload("res://scripts/ui/InfantryGuardLowerBodyReview.gd")
const LEG_OUT:String="res://build/qa/guard-leg-panel"

func _leg_capture(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(LEG_OUT+"/"+label+".png")==OK,"leg capture "+label)
    return im.get_data()

func _leg_press(studio:Control,label:String)->bool:
    var buttons:Array[Button]=[]
    for n in studio._guard_grip_panel.find_children("*","Button",true,false):
        var b:Button=n as Button
        if b.text==label:buttons.append(b)
    if buttons.size()!=1 or not buttons[0].is_visible_in_tree() or buttons[0].disabled:return false
    buttons[0].pressed.emit()
    return true

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LEG_OUT))==OK,"output")
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not Legs.select(actor,true),"default excluded")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor):
            check(false,"certified base");actor.free();continue
        check(not Legs.select(actor,true),"requires bevel")
        if not LegBevel.select(actor,true):
            check(false,"beveled base");actor.free();continue
        var base:Dictionary=_state(actor)
        var budget:int=_visible_triangles(actor)
        var badge:MeshInstance3D=actor.find_child(Legs.FIXED[2],true,false) as MeshInstance3D
        badge.hide()
        var bad:Dictionary=_state(actor)
        check(not Legs.select(actor,true) and _state(actor)==bad and not actor.has_meta(Legs.BANK),"hidden faction badge rejected")
        badge.show()
        var originals:Array[ArrayMesh]=[]
        var materials:Array[StandardMaterial3D]=[]
        for label in Legs.PIECES:
            var p:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
            originals.append(p.mesh as ArrayMesh)
            materials.append(p.material_override as StandardMaterial3D)
        if not Legs.select(actor,true):
            check(false,"activate leg PBR");actor.free();continue
        var active:Dictionary=_state(actor)
        var keys:Array[String]=[]
        var maps:Dictionary={}
        var textures:Array[Texture2D]=[]
        var seats:Array[Dictionary]=[]
        for i in range(Legs.PIECES.size()):
            var p:MeshInstance3D=actor.find_child(Legs.PIECES[i],true,false) as MeshInstance3D
            keys.append(str(actor.get_path_to(p)))
            check(_panel_uv(originals[i],p.mesh as ArrayMesh),"same 44 triangles with valid UVs")
            var mat:StandardMaterial3D=p.material_override as StandardMaterial3D
            check(not _pack_maps(mat,materials[i]).is_empty(),"valid PBR mipmapped maps")
            maps["%d:%d:%d"%[mat.albedo_texture.get_instance_id(),mat.roughness_texture.get_instance_id(),mat.normal_texture.get_instance_id()]]=true
            textures.append(mat.albedo_texture)
            if Legs.PIECES[i].begins_with("Bolsillo"):
                var seated:Dictionary=Legs.pocket_seat(actor,p,base[keys[i]]["transform"],originals[i])
                check(not seated.is_empty() and p.transform==seated.get("target") and seated.get("clearance",0.0)>=.01999 and seated.get("overlap",0.0)>=.015,"measured pocket envelope and embedding")
                if not seated.is_empty():seats.append({"shift":seated["shift"],"clearance":seated["clearance"],"overlap":seated["overlap"]})
        check(maps.size()==2 and textures[0]==textures[1] and textures[2]==textures[3] and textures[0]!=textures[2],"two distinct shared material motifs")
        check(textures[0].get_image().get_data()!=textures[2].get_image().get_data(),"polymer and textile differ")
        var changed:int=0
        for key in base:
            if base[key]==active[key]:continue
            changed+=1
            check(key in keys,"only four intended pieces")
            for k in ["parent","visible","bounds"]:check(base[key][k]==active[key][k],"preserve "+k)
            if not str(key).contains("BolsilloPierna"):check(base[key]["transform"]==active[key]["transform"],"preserve knee transform")
        check(seats.size()==2 and changed==4 and base.size()==active.size() and _visible_triangles(actor)==budget,"zero extra triangles")
        check(not LegBevel.select(actor,false) and _state(actor)==active,"reject conflicting bevel restore")
        var last:MeshInstance3D=actor.find_child(Legs.PIECES[3],true,false) as MeshInstance3D
        var mat:StandardMaterial3D=last.material_override as StandardMaterial3D
        mat.normal_scale=.5
        check(not Legs.select(actor,false) and not Legs.select(actor,true) and _state(actor)==active,"modified PBR rejected")
        mat.normal_scale=1.0
        var old_rough:Texture2D=mat.roughness_texture
        mat.roughness_texture=mat.albedo_texture
        check(not Legs.select(actor,false) and _state(actor)==active,"substituted texture rejected")
        mat.roughness_texture=old_rough
        check(Legs.select(actor,false) and _state(actor)==base,"exact restore")
        check(Legs.select(actor,true) and _state(actor)==active,"warm reuse")
        var poses:int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",actor,kind,phase,heading),"pose")
                    var e:Dictionary=_error(actor)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"grip unchanged")
                    poses+=1
        for stage in range(5):
            check(Family.set_damage(actor,stage),"damage")
            for key in keys:
                var p:MeshInstance3D=actor.get_node(NodePath(key)) as MeshInstance3D
                check(p.mesh.get_instance_id()==active[key]["mesh"] and p.material_override.get_instance_id()==active[key]["material"],"retained leg panel")
        rows.append({"faction":faction,"poses":poses,"damage":5,"parts":4,"triangle_delta":0,"texture_sets":maps.size(),"texture_bytes":maps.size()*152915,"pocket_seats":seats})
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
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"actual native studio")
    var actor:Node3D=studio.model_root
    check(HeadComparison.select(actor,true) and Lens.select(actor,true) and Chest.select(actor,true) and Textile.select(actor,true) and Panels.select(actor,true),"other PBR controls")
    check(_leg_press(studio,"Biselado inferior · comparar") and actor.has_meta(LegBevel.FLAG),"native bevel prerequisite")
    await process_frame
    await process_frame
    studio.set_process(false)
    var camera:Camera3D=studio.camera
    var view:SubViewport=studio.preview
    var center:Vector3=Vector3.ZERO
    for label in Legs.PIECES:
        var p:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
        center+=p.to_global(p.mesh.get_aabb().get_center())
    center/=float(Legs.PIECES.size())
    var views:Dictionary={}
    for spec in [[Vector3(0,.12,-1),"front"],[Vector3(.9,.12,-.4),"oblique"],[Vector3(-.9,.12,-.4),"opposite"]]:
        var label:String=spec[1]
        var direction:Vector3=(actor.global_transform.basis*(spec[0] as Vector3)).normalized()
        camera.projection=Camera3D.PROJECTION_ORTHOGONAL
        camera.size=.95
        camera.near=.05
        camera.far=100.0
        camera.global_position=center+direction*6.0
        camera.look_at(center,Vector3.UP)
        var region:=Rect2i()
        for part_name in Legs.PIECES:
            var p:MeshInstance3D=actor.find_child(part_name,true,false) as MeshInstance3D
            var rect:Rect2i=_pack_rect(p,camera,view.size)
            region=rect if not region.has_area() else region.merge(rect)
        var baseline:Dictionary=_state(actor)
        var pose:Transform3D=camera.global_transform
        var size:float=camera.size
        var before:PackedByteArray=await _leg_capture(view,label+"_original")
        check(_leg_press(studio,"Piernas PBR") and actor.has_meta(Legs.FLAG),"native PBR control")
        var active:Dictionary=_state(actor)
        for part_name in Legs.PIECES:
            var p:MeshInstance3D=actor.find_child(part_name,true,false) as MeshInstance3D
            region=region.merge(_pack_rect(p,camera,view.size))
        var click:Dictionary=studio.call("_guard_web_controls_snapshot").get("last_leg_panel_selection",{})
        check(click.get("accepted")==true and click.get("active")==true and click.get("same_actor")==true and click.get("same_camera")==true and click.get("same_viewport")==true,"actual native click receipt")
        check(_leg_press(studio,"Biselado inferior · comparar") and _state(actor)==active and actor.has_meta(LegBevel.FLAG),"native dependency protected")
        var after:PackedByteArray=await _leg_capture(view,label+"_candidate")
        var proof:Dictionary=_pixel_proof(before,after,view.size,region)
        check(_pixel_gate(proof),"localized leg PBR raster "+label)
        check(_leg_press(studio,"Piernas PBR") and not actor.has_meta(Legs.FLAG) and _state(actor)==baseline,"native restore")
        check(studio.model_root==actor and studio.preview==view and camera.global_transform==pose and camera.size==size,"camera and actor unchanged")
        var restored:PackedByteArray=await _leg_capture(view,label+"_restored")
        check(restored==before,"exact restored raster")
        views[label]=proof
    studio.set_process(true)
    root.size=Vector2i(844,390)
    await process_frame
    await process_frame
    check(studio.call("_guard_web_controls_snapshot").get("buttons",{}).get("leg_panel",{}).get("label_fits")==true,"landscape label fits")
    check(_leg_press(studio,"Piernas PBR") and actor.has_meta(Legs.FLAG),"landscape activation")
    check(_leg_press(studio,"Piernas PBR") and not actor.has_meta(Legs.FLAG),"landscape restore")
    check(_leg_press(studio,"Biselado inferior · comparar") and not actor.has_meta(LegBevel.FLAG),"base bevel reversible again")
    studio.free()
    var other:Node3D=Models.build("infantry_engineer",0,true,8)
    root.add_child(other)
    check(not Legs.select(other,true) and not other.has_meta(Legs.BANK),"specialist isolated")
    other.free()
    var file:FileAccess=FileAccess.open(LEG_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"views":views,"failures":failures,"native_button":true,"scope":"optional leg PBR over existing bevel; no tactical defaults"}, "  "))
        file.close()
    if failures==0:print("PASS GUARD LEG PANEL PBR")
    quit(0 if failures==0 else 1)
