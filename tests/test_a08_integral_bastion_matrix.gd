extends "res://tests/test_a08_six_finish_bastion_matrix.gd"
const Integral=preload("res://scripts/ui/A08IntegralAirframeReview.gd")
const INTEGRAL_OUT:String="res://build/qa/a08-integral-bastion-matrix"
const PARTS:Array[String]=["Airframe/NoseCap","Airframe/OpaqueCanopy","Airframe/Fin_-1/FinStripe","Airframe/Fin_1/FinStripe"]
const MACROS:Array[String]=["nose","canopy","left_fin","right_fin"]

func resource_snapshot(model:Node3D)->Dictionary:
    var result:Dictionary={}
    for node in model.find_children("*","MeshInstance3D",true,false):
        var p:=node as MeshInstance3D
        result[str(model.get_path_to(p))]=[p.mesh,p.material_override,p.transform,p.visible]
    return result

func points_for_parts(model:Node3D)->Dictionary:
    var result:Dictionary={}
    for path in PARTS:
        var p:=model.get_node(path) as MeshInstance3D
        var points:=PackedVector3Array()
        for i in range(8):points.append(p.to_global(p.get_aabb().get_endpoint(i)))
        result[path]=points
    return result

func regions(studio:Control,reference:PackedVector3Array,points:Dictionary,frames:Dictionary)->Dictionary:
    var camera:=studio.get("camera") as Camera3D
    var viewport:=studio.get("preview") as SubViewport
    var bounds:=AABB(reference[0],Vector3.ZERO)
    for p in reference:bounds=bounds.expand(p)
    var center:Vector3=bounds.get_center()
    var distance:float=maxf(8.0,bounds.size.length()*3.0)
    var aspect:float=float(viewport.size.x)/float(viewport.size.y)
    var result:Dictionary={}
    for i in range(ANGLES.size()):
        var direction:Vector3=DIRS[i].normalized()
        camera.global_position=center+direction*distance
        camera.look_at(center,Vector3.FORWARD if absf(direction.y)>0.99 else Vector3.UP)
        var half_x:float=0.0
        var half_y:float=0.0
        for p in reference:
            var local:Vector3=camera.to_local(p)
            half_x=maxf(half_x,absf(local.x))
            half_y=maxf(half_y,absf(local.y))
        camera.size=2.0*maxf(half_y,half_x/aspect)*1.18
        check(frames[ANGLES[i]]["camera"]==str(camera.global_transform) and frames[ANGLES[i]]["size"]==camera.size,"actual fixed projection")
        var rects:Array=[]
        for path in PARTS:
            var lo:=Vector2(INF,INF)
            var hi:=Vector2(-INF,-INF)
            for p in points[path]:
                var px:Vector2=camera.unproject_position(p)
                lo=lo.min(px)
                hi=hi.max(px)
            rects.append([maxi(0,floori(lo.x)-2),maxi(0,floori(lo.y)-2),mini(viewport.size.x,ceili(hi.x)+2),mini(viewport.size.y,ceili(hi.y)+2)])
        result[ANGLES[i]]=rects
    return result

func macros(studio:Control,model:Node3D,tag:String,folder:String)->Dictionary:
    var camera:=studio.get("camera") as Camera3D
    var viewport:=studio.get("preview") as SubViewport
    var original:Environment=camera.environment
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#253743")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#d6e5ef")
    env.ambient_light_energy=0.76
    camera.environment=env
    var lamps:Dictionary={}
    for node in viewport.find_children("*","Light3D",true,false):
        var lamp:=node as Light3D
        lamps[lamp]=lamp.visible
        lamp.hide()
    var key:=DirectionalLight3D.new()
    key.light_energy=1.2
    key.rotation_degrees=Vector3(-52,-35,0)
    viewport.add_child(key)
    var fill:=DirectionalLight3D.new()
    fill.light_energy=0.38
    fill.rotation_degrees=Vector3(-22,145,0)
    viewport.add_child(fill)
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.keep_aspect=Camera3D.KEEP_HEIGHT
    camera.near=0.5
    camera.far=24.0
    var left:=model.get_node("Airframe/Fin_-1") as Node3D
    var right:=model.get_node("Airframe/Fin_1") as Node3D
    var centers:Array[Vector3]=[model.to_global(Vector3(0,0.045,-1.57)),model.to_global(Vector3(0,0.245,-0.95)),left.to_global(Vector3(0,0.25,0.21)),right.to_global(Vector3(0,0.25,0.21))]
    var directions:Array[Vector3]=[Vector3(0.8,0.42,-1),Vector3(0.7,0.8,-0.8),Vector3(-1,0.22,0.18),Vector3(1,0.22,0.18)]
    var sizes:Array[float]=[0.80,1.20,0.78,0.78]
    var records:Dictionary={}
    for i in range(MACROS.size()):
        camera.size=sizes[i]
        camera.global_position=centers[i]+directions[i].normalized()*8.0
        camera.look_at(centers[i],Vector3.UP)
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var image:Image=viewport.get_texture().get_image()
        check(image!=null and not image.is_empty(),"actual macro "+MACROS[i])
        if image!=null and not image.is_empty():check(image.save_png(folder+"/%s_macro_%s.png"%[tag,MACROS[i]])==OK,"macro saved")
        records[MACROS[i]]={"camera":str(camera.global_transform),"size":camera.size}
    key.free()
    fill.free()
    camera.environment=original
    for lamp in lamps:
        if is_instance_valid(lamp):lamp.visible=lamps[lamp]
    return records

func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path(INTEGRAL_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output")
    var studio:=load("res://scenes/UnitArtStudioWeb.tscn").instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    await select_catalog(studio,"apc")
    studio.set_process(false)
    var model:=studio.get("model_root") as Node3D
    check(model.has_meta(Bastion.FLAG),"actual catalog Bastion")
    model.rotation_degrees.y=0.0
    var bastion:=await matrix_capture(studio,model,_world_corners(model),"bastion",folder)
    studio.set_process(true)
    await select_catalog(studio,"bomber")
    check(studio.call("_a08_set_review_mode","satin"),"actual satin predecessor")
    model=studio.get("model_root") as Node3D
    studio.set_process(false)
    model.rotation_degrees.y=0.0
    await process_frame
    var reference:=_world_corners(model)
    var before_state:=resource_snapshot(model)
    var points:=points_for_parts(model)
    var records:Dictionary={}
    var macro_records:Dictionary={}
    records["before"]=await matrix_capture(studio,model,reference,"before",folder)
    macro_records["before"]=await macros(studio,model,"before",folder)
    Integral.Machined.Sculpt.Seam.reset_geometry_cache()
    var proof:Dictionary={}
    var rects:Dictionary={}
    var cold:Dictionary={}
    var warm:Dictionary={}
    var cached_mesh:Mesh
    for tag in ["cold","warm"]:
        if not Integral.apply(model):
            check(false,"integral rejected "+tag)
            break
        var live:=Integral.evidence(model)
        check(not live.is_empty() and live.get("triangles_added")==744 and live.get("decoded_texture_bytes_added")==349520,"actual integral proof")
        if tag=="cold":
            proof=live
            cold=Integral.Machined.Sculpt.Seam.geometry_cache_stats()
            cached_mesh=(model.get_node("Airframe/NoseCap") as MeshInstance3D).mesh
            var candidate_points:=points_for_parts(model)
            for path in PARTS:
                var combined:PackedVector3Array=points[path]
                combined.append_array(candidate_points[path])
                points[path]=combined
        else:
            warm=Integral.Machined.Sculpt.Seam.geometry_cache_stats()
            check(live==proof and (model.get_node("Airframe/NoseCap") as MeshInstance3D).mesh==cached_mesh,"actual exact cached geometry and proof")
        var after_state:=resource_snapshot(model)
        check(after_state.size()==before_state.size(),"same node inventory")
        for path in before_state:
            var a:Array=before_state[path]
            var b:Array=after_state[path]
            check((a[0]!=b[0])==PARTS.has(path) and (a[1]!=b[1])==(PARTS.has(path) and path!="Airframe/NoseCap") and a.slice(2)==b.slice(2),"only intended mesh/material changes "+str(path))
        records[tag]=await matrix_capture(studio,model,reference,tag,folder)
        rects=regions(studio,reference,points,records[tag]["frames"])
        macro_records[tag]=await macros(studio,model,tag,folder)
        check(records[tag]["frames"]==records["before"]["frames"] and macro_records[tag]==macro_records["before"],"same cameras")
        check(Integral.restore(model) and resource_snapshot(model)==before_state and Integral.clean(model),"exact transactional restore "+tag)
    records["restored"]=await matrix_capture(studio,model,reference,"restored",folder)
    macro_records["restored"]=await macros(studio,model,"restored",folder)
    check(records.size()==4 and macro_records.size()==4,"complete four-phase matrix")
    check(records["before"]==records["restored"] and macro_records["before"]==macro_records["restored"],"exact restored metrics and cameras")
    if records.has("cold") and records.has("warm"):
        check(records["cold"]==records["warm"],"identical cold/warm metrics")
        var a:Dictionary=records["before"]["metrics"]
        var b:Dictionary=records["cold"]["metrics"]
        check(a["triangles"]==5756 and b["triangles"]==6500 and b["visible_meshes"]==a["visible_meshes"] and b["transparent_meshes"]==0,"exact geometry budget")
        check(b["distinct_override_materials"]==a["distinct_override_materials"]+1 and b["unique_texture_count"]==a["unique_texture_count"]+4 and b["image_payload_bytes"]==a["image_payload_bytes"]+349520 and b["textured_meshes"]==a["textured_meshes"]+3 and b["normal_mapped_meshes"]==a["normal_mapped_meshes"],"exact visible resource budget")
    check(cold.get("radial_builds")==1 and cold.get("hits")==0 and warm.get("radial_builds")==1 and warm.get("hits")==1,"actual warm geometry reused")
    var f:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(f!=null,"receipt")
    if f!=null:
        f.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"bastion":bastion,"records":records,"macros":macro_records,"rects":rects,"proof":proof,"cold":cold,"warm":warm,"failures":failures},"  "))
        f.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 INTEGRAL BASTION MATRIX")
    quit(0 if failures==0 else 1)
