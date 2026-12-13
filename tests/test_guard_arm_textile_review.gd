extends "res://tests/test_guard_leg_panel_review.gd"
const Uniform=preload("res://scripts/ui/InfantryGuardArmTextileReview.gd")
const ArmPanels=preload("res://scripts/ui/InfantryGuardShoulderPanelReview.gd")
const U_OUT:String="res://build/qa/guard-arm-textile"

func _u_frame(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(U_OUT+"/"+label+".png")==OK,"uniform capture "+label)
    return im.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(U_OUT))==OK,"output")
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not Uniform.select(actor,true),"default excluded")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor) or not LegBevel.select(actor,true):
            check(false,"certified beveled base");actor.free();continue
        var base:Dictionary=_state(actor)
        var budget:int=_visible_triangles(actor)
        var originals:Array[ArrayMesh]=[]
        var materials:Array[StandardMaterial3D]=[]
        for label in Uniform.PIECES:
            var p:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
            originals.append(p.mesh as ArrayMesh)
            materials.append(p.material_override as StandardMaterial3D)
        if not ArmPanels.select(actor,true):
            check(false,"seated shoulders");actor.free();continue
        var legs_only:Dictionary=_state(actor)
        var fixed:MeshInstance3D=actor.find_child(Uniform.FIXED[0],true,false) as MeshInstance3D
        fixed.hide()
        var bad:Dictionary=_state(actor)
        check(not Uniform.select(actor,true) and _state(actor)==bad and not actor.has_meta(Uniform.BANK),"missing badge rejected")
        fixed.show()
        if not Uniform.select(actor,true):
            check(false,"uniform active");actor.free();continue
        var combined:Dictionary=_state(actor)
        var maps:Dictionary={}
        var atlases:Array[Texture2D]=[]
        var keys:Array[String]=[]
        for i in range(Uniform.PIECES.size()):
            var p:MeshInstance3D=actor.find_child(Uniform.PIECES[i],true,false) as MeshInstance3D
            keys.append(str(actor.get_path_to(p)))
            check(p.mesh.get_faces()==originals[i].get_faces() and p.mesh.get_aabb()==originals[i].get_aabb(),"exact geometry")
            var mat:StandardMaterial3D=p.material_override as StandardMaterial3D
            check(not _pack_maps(mat,materials[i]).is_empty(),"mipmapped textile PBR")
            maps["%d:%d:%d"%[mat.albedo_texture.get_instance_id(),mat.roughness_texture.get_instance_id(),mat.normal_texture.get_instance_id()]]=true
            atlases.append(mat.albedo_texture)
        check(maps.size()==2 and atlases[0]==atlases[1] and atlases[2]==atlases[3] and atlases[0]!=atlases[2],"two paired material atlases")
        check(atlases[0].get_image().get_data()!=atlases[2].get_image().get_data(),"distinct sleeve and forearm pattern")
        var changed:int=0
        for key in legs_only:
            if legs_only[key]==combined[key]:continue
            changed+=1
            check(key in keys,"only uniform changed")
            for k in ["parent","transform","visible","bounds"]:check(legs_only[key][k]==combined[key][k],"preserve "+k)
        check(changed==4 and legs_only.size()==combined.size() and _visible_triangles(actor)==budget,"exact budget")
        check(ArmPanels.select(actor,false),"shoulder restore while uniform active")
        var uniform_only:Dictionary=_state(actor)
        check(ArmPanels.select(actor,true) and _state(actor)==combined,"shoulder warm restore on UV-only thigh")
        check(Uniform.select(actor,false) and _state(actor)==legs_only,"uniform restore with shoulders active")
        check(Uniform.select(actor,true) and _state(actor)==combined,"combined warm restore")
        var part:MeshInstance3D=actor.find_child(Uniform.PIECES[3],true,false) as MeshInstance3D
        var mat:StandardMaterial3D=part.material_override as StandardMaterial3D
        mat.normal_scale=.5
        check(not Uniform.select(actor,false) and not Uniform.select(actor,true) and _state(actor)==combined,"tampered material rejected")
        mat.normal_scale=1.0
        check(ArmPanels.select(actor,false) and _state(actor)==uniform_only and Uniform.select(actor,false) and _state(actor)==base,"exact combined restore")
        check(Uniform.select(actor,true) and ArmPanels.select(actor,true) and _state(actor)==combined,"reverse activation order")
        var poses:int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",actor,kind,phase,heading),"pose")
                    var posed:Dictionary=_state(actor)
                    check(Uniform.select(actor,false) and Uniform.select(actor,true) and _state(actor)==posed,"exact pose-local warm restore")
                    var e:Dictionary=_error(actor)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"contact")
                    poses+=1
        for stage in range(5):
            check(Family.set_damage(actor,stage),"damage")
            for key in keys:
                var p:MeshInstance3D=actor.get_node(NodePath(key)) as MeshInstance3D
                check(p.mesh.get_instance_id()==combined[key]["mesh"] and p.material_override.get_instance_id()==combined[key]["material"],"uniform retained")
        rows.append({"faction":faction,"poses":poses,"damage":5,"parts":4,"triangle_delta":0,"texture_sets":maps.size(),"texture_bytes":maps.size()*152915})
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
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"native studio")
    var actor:Node3D=studio.model_root
    check(_leg_press(studio,"Hombreras PBR") and actor.has_meta(ArmPanels.FLAG),"native shoulder panels")
    await process_frame
    await process_frame
    studio.set_process(false)
    var view:SubViewport=studio.preview
    var camera:Camera3D=studio.camera
    var center:Vector3=Vector3.ZERO
    for label in Uniform.PIECES:
        var p:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
        center+=p.to_global(p.mesh.get_aabb().get_center())
    center/=4.0
    var views:Dictionary={}
    for spec in [[Vector3(0,.12,-1),"front"],[Vector3(.9,.12,-.4),"oblique"],[Vector3(-.2,.12,1),"rear"]]:
        var label:String=spec[1]
        var direction:Vector3=(actor.global_transform.basis*(spec[0] as Vector3)).normalized()
        camera.projection=Camera3D.PROJECTION_ORTHOGONAL
        camera.size=1.15
        camera.near=.05
        camera.far=100.0
        camera.global_position=center+direction*6.0
        camera.look_at(center,Vector3.UP)
        var region:=Rect2i()
        for part_name in Uniform.PIECES:
            var p:MeshInstance3D=actor.find_child(part_name,true,false) as MeshInstance3D
            var rect:Rect2i=_pack_rect(p,camera,view.size)
            region=rect if not region.has_area() else region.merge(rect)
        var baseline:Dictionary=_state(actor)
        var pose:Transform3D=camera.global_transform
        var zoom:float=camera.size
        var before:PackedByteArray=await _u_frame(view,label+"_original")
        check(_leg_press(studio,"Mangas PBR") and actor.has_meta(Uniform.FLAG),"native uniform control")
        var activation:Dictionary=studio.call("_guard_web_controls_snapshot").get("last_arm_textile_selection",{})
        check(activation.get("accepted")==true and activation.get("requested")==true and activation.get("active")==true and activation.get("same_actor")==true and activation.get("same_camera")==true and activation.get("same_viewport")==true,"actual arm activation receipt")
        var after:PackedByteArray=await _u_frame(view,label+"_candidate")
        var proof:Dictionary=_pixel_proof(before,after,view.size,region)
        check(_pixel_gate(proof),"localized textile raster")
        check(_leg_press(studio,"Mangas PBR") and not actor.has_meta(Uniform.FLAG) and _state(actor)==baseline,"native exact restore")
        check(studio.model_root==actor and studio.preview==view and camera.global_transform==pose and camera.size==zoom,"same actor and camera")
        var restoration:Dictionary=studio.call("_guard_web_controls_snapshot").get("last_arm_textile_selection",{})
        check(restoration.get("serial",-1)==int(activation.get("serial",-2))+1 and restoration.get("accepted")==true and restoration.get("requested")==false and restoration.get("active")==false and restoration.get("same_actor")==true and restoration.get("same_camera")==true and restoration.get("same_viewport")==true,"actual arm restoration receipt")
        var restored:PackedByteArray=await _u_frame(view,label+"_restored")
        check(restored==before,"exact raster restore")
        views[label]=proof
    studio.set_process(true)
    root.size=Vector2i(844,390)
    await process_frame
    await process_frame
    check(studio.call("_guard_web_controls_snapshot").get("buttons",{}).get("arm_textile",{}).get("label_fits")==true,"mobile label fits")
    check(_leg_press(studio,"Mangas PBR") and actor.has_meta(Uniform.FLAG),"mobile control")
    check(_leg_press(studio,"Mangas PBR") and not actor.has_meta(Uniform.FLAG),"mobile restore")
    studio.free()
    var other:Node3D=Models.build("infantry_engineer",0,true,8)
    root.add_child(other)
    check(not Uniform.select(other,true),"specialist isolated")
    other.free()
    var file:FileAccess=FileAccess.open(U_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"views":views,"failures":failures,"native_button":true},"  "))
        file.close()
    if failures==0:print("PASS GUARD ARM TEXTILE")
    quit(0 if failures==0 else 1)
