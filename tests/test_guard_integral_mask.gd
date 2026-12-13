extends "res://tests/test_guard_integral_finish.gd"

const Lower=Integral.Lower

func press_mask(studio:Control)->bool:
    var button:Button=studio.get("_guard_integral_mask_action") as Button
    if not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled:return false
    if button.text not in ["Máscara integral · comparar","Máscara integral · restaurar"]:return false
    button.pressed.emit()
    return true

func exact_changed_parts(before:Dictionary,after:Dictionary)->bool:
    if before.size()!=after.size():return false
    var changed:Array[String]=[]
    for key in before:
        if not after.has(key):return false
        var a:Array=before[key]
        var b:Array=after[key]
        if a==b:continue
        if a[0]!=b[0] or a[3]!=b[3] or a[4]!=b[4]:return false
        if a[1]==b[1]:return false
        changed.append(str(key).get_file())
    changed.sort()
    var expected:Array[String]=Lower.LABELS.duplicate()
    expected.sort()
    return changed==expected

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT+"/mask"))==OK,"mask output")
    root.size=Vector2i(1280,720)
    var scene:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:quit(1);return
    var studio:Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    var rows:Array[Dictionary]=[]
    var retired:Array[WeakRef]=[]
    var retired_meshes:Array[WeakRef]=[]
    for faction in range(8):
        root.size=Vector2i(1280,720) if faction<4 else Vector2i(844,390)
        studio.call("_display_role","line")
        studio.call("_on_faction",faction)
        check(studio.call("_guard_grip_compare",true,true,true,true,true,true),"mask base protection")
        await process_frame
        var actor:Node3D=studio.model_root
        var view:SubViewport=studio.preview
        var camera:Camera3D=studio.camera
        var prior:Dictionary=state(actor)
        check(not Integral.mask_select(actor,true) and state(actor)==prior,"unowned mask rejected")
        check(studio.call("_studio_apply_guard_entry","acabado-integral"),"mask integral owner")
        var base:Dictionary=state(actor)["rows"]
        var body:Dictionary=Body.part_evidence(actor)
        var base_stats:Dictionary=studio.call("_guard_entry_evidence")
        var camera_pose:Transform3D=camera.global_transform
        var zoom:float=camera.size
        var yaw:float=actor.rotation_degrees.y
        var region:Rect2i=head_region(actor,camera,view.size)
        var prefix:String="mask/f%d_"%faction
        var original:PackedByteArray=await capture(view,prefix+"original")
        check(press_mask(studio),"mask button activate")
        var proof:Dictionary=Lower.evidence(actor)
        var live:Dictionary=state(actor)["rows"]
        var stats:Dictionary=studio.call("_guard_entry_evidence")
        var same_actor:bool=studio.model_root==actor and studio.preview==view and studio.camera==camera
        var same_body:bool=Body.part_evidence(actor)==body
        var same_camera:bool=camera.global_transform==camera_pose and camera.size==zoom and actor.rotation_degrees.y==yaw
        var only_three:bool=exact_changed_parts(base,live)
        check(not proof.is_empty() and proof.get("triangles")==204 and proof.get("new_textures")==0 and same_actor and same_body and same_camera and only_three,"mask only three meshes, no texture additions")
        check(int(stats.get("visible_triangles",0))==int(base_stats.get("visible_triangles",0))-int(proof.get("source_triangles",0))+204 and int(stats.get("visible_triangles",0))<int(base_stats.get("visible_triangles",0)) and stats.get("visible_meshes")==base_stats.get("visible_meshes") and stats.get("transparent_surfaces")==0,"lower triangle count and unchanged mesh inventory")
        region=region.merge(head_region(actor,camera,view.size))
        var candidate:PackedByteArray=await capture(view,prefix+"candidate")
        check(not original.is_empty() and original!=candidate,"visible mask contribution")
        if faction==0:
            var cheek:MeshInstance3D=actor.find_child(Lower.LABELS[0],true,false) as MeshInstance3D
            var old:Material=cheek.material_override
            cheek.material_override=old.duplicate()
            var malformed:Dictionary=state(actor)["rows"]
            check(Lower.evidence(actor).is_empty() and not Integral.mask_select(actor,false) and not Integral.restore(actor) and state(actor)["rows"]==malformed,"foreign material rejected without mutation")
            cheek.material_override=old
            check(state(actor)["rows"]==live,"material negative control restores resource identity")
            malformed={}
        check(press_mask(studio) and Lower.evidence(actor).is_empty() and state(actor)["rows"]==base,"mask button exact restore")
        var restored:PackedByteArray=await capture(view,prefix+"restored")
        check(restored==original and not restored.is_empty(),"mask exact raster return")
        check(press_mask(studio) and Lower.evidence(actor)==proof and state(actor)["rows"]==live,"warm mask reuses resources")
        var warm:PackedByteArray=await capture(view,prefix+"warm")
        check(warm==candidate and not warm.is_empty(),"mask exact warm replay")
        studio.call("_infantry_review_focus",true)
        studio.call("_infantry_review_look",270.0,"side")
        var close_pose:Transform3D=camera.global_transform
        var close_zoom:float=camera.size
        var close_region:Rect2i=head_region(actor,camera,view.size)
        var close_candidate:PackedByteArray=await capture(view,prefix+"close_candidate")
        check(press_mask(studio),"mask restore at same closeup")
        close_region=close_region.merge(head_region(actor,camera,view.size))
        var close_original:PackedByteArray=await capture(view,prefix+"close_original")
        var close_same:bool=camera.global_transform==close_pose and camera.size==close_zoom and close_zoom<zoom
        check(close_same and close_region.has_area() and not close_original.is_empty() and close_original!=close_candidate,"visible same-camera mask closeup")
        check(press_mask(studio) and Lower.evidence(actor)==proof,"mask reopens at closeup")
        studio.call("_infantry_review_focus",false)
        check(not bool(studio.get("_guard_face_focus")) and camera.global_transform.is_equal_approx(camera_pose) and is_equal_approx(camera.size,zoom) and is_equal_approx(actor.rotation_degrees.y,yaw),"mask camera restores")
        for label in Lower.LABELS:
            var mesh_part:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
            if is_instance_valid(mesh_part) and mesh_part.mesh!=null:retired_meshes.append(weakref(mesh_part.mesh))
        var returned:bool=press_integral(studio) and state(actor)["rows"]==prior["rows"] and not actor.has_meta(Lower.FLAG) and not actor.has_meta(Lower.BANK) and not actor.has_meta(Integral.FLAG) and Body.mask(actor)==0
        check(returned,"whole integral restore removes active mask and bank")
        rows.append({"faction":faction,"original_triangles":base_stats.get("visible_triangles"),"candidate_triangles":stats.get("visible_triangles"),"visible_meshes":stats.get("visible_meshes"),"source_triangles":proof.get("source_triangles"),"mask_triangles":proof.get("triangles"),"new_textures":proof.get("new_textures"),"same_actor":same_actor,"same_body":same_body,"same_camera":same_camera,"only_three":only_three,"exact_restore":restored==original,"warm_exact":warm==candidate,"close_same_camera":close_same,"whole_restore":returned,"head_bbox":[region.position.x,region.position.y,region.end.x,region.end.y],"close_head_bbox":[close_region.position.x,close_region.position.y,close_region.end.x,close_region.end.y]})
        prior={};base={};live={};body={};retired.append(weakref(actor))
        studio.call("_display_role","infantry_engineer")
        await process_frame
        check(not Integral.mask_select(studio.model_root,true),"specialist mask excluded")
    await process_frame
    await process_frame
    var retained:int=0
    for w in retired:
        if w.get_ref()!=null:retained+=1
    check(retired.size()==8 and retained==0,"mask actor lifecycle")
    var retained_meshes:int=0
    for w in retired_meshes:
        if w.get_ref()!=null:retained_meshes+=1
    check(retired_meshes.size()==24 and retained_meshes==0,"all mask meshes retired after whole restore")
    var file:FileAccess=FileAccess.open(OUT+"/mask/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"mask receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"retired":retired.size(),"retained":retained,"retired_meshes":retired_meshes.size(),"retained_meshes":retained_meshes,"failures":failures},"  "))
        file.close()
    studio.free()
    if failures==0:print("PASS GUARD INTEGRAL MASK")
    quit(0 if failures==0 else 1)
