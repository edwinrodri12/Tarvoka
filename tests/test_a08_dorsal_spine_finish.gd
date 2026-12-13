extends "res://tests/test_a08_integral_bastion_matrix.gd"
const Spine=preload("res://scripts/ui/A08DorsalSpineFinishPrototype.gd")
const SPINE_OUT:String="res://build/qa/a08-dorsal-spine-finish"

func spine_proof(p:Dictionary)->void:
    check(p.get("path")=="Airframe/DorsalSpine" and p.get("triangles")==128 and p.get("uv_count")==384,"exact existing geometry")
    check(p.get("mesh_delta")==0 and p.get("triangle_delta")==0 and p.get("material_delta")==1 and p.get("texture_delta")==2,"bounded surface-only budget")
    check(p.get("opaque")==true and p.get("size",[])==[64,256] and p.get("decoded_texture_bytes")==174776 and p.get("shared_original",0)>0,"aspect-matched shared textures")

func spine_variants()->Array[Dictionary]:
    var result:Array[Dictionary]=[]
    for lod in [6,8,13]:
        for faction in range(-1,8):
            var model:=Art.build(faction,lod,true,true,true,true,true,true,true,true,true,true,true,true,true,true)
            var base:=resource_snapshot(model)
            check(not Spine.apply(model) and resource_snapshot(model)==base,"reject absent integral predecessor")
            if lod<13:
                result.append({"lod":lod,"faction":faction,"active":false})
                model.free()
                continue
            check(Integral.Machined.Sculpt.Stack.set_level(model,6) and Integral.apply(model),"actual integral predecessor")
            var before:=resource_snapshot(model)
            var part:=Spine._spine(model)
            var original:Mesh=part.mesh
            var material:Material=part.material_override
            if not Spine.apply(model):
                check(false,"spine preflight rejected "+str(faction))
                model.free()
                continue
            var proof:=Spine.evidence(model)
            spine_proof(proof)
            var active:=resource_snapshot(model)
            for path in before:
                var a:Array=before[path]
                var b:Array=active[path]
                check((a[0]!=b[0])==(path=="Airframe/DorsalSpine") and (a[1]!=b[1])==(path=="Airframe/DorsalSpine") and a.slice(2)==b.slice(2),"only spine resource "+str(path))
            var arrays:Array=original.surface_get_arrays(0)
            var revised:Array=part.mesh.surface_get_arrays(0)
            for slot in range(Mesh.ARRAY_MAX):
                if slot!=Mesh.ARRAY_TEX_UV:check(arrays[slot]==revised[slot],"exact non-UV render geometry")
            check(part.mesh.get_faces()==original.get_faces() and part.mesh.get_aabb()==original.get_aabb(),"exact support")
            check(not Spine.apply(model) and resource_snapshot(model)==active,"duplicate rejected")
            for damage in range(5):
                check(Art.pose(model,"idle",0.0,damage) and Spine.evidence(model)==proof,"damage preserves coating")
            for action in ["move","attack","impact"]:
                check(Art.pose(model,action,0.35,0) and Spine.evidence(model)==proof,"action preserves coating")
            check(Art.pose(model,"idle",0.0,0),"repair")
            if faction==-1:
                var candidate:Material=part.material_override
                part.material_override=material
                var invalid:=resource_snapshot(model)
                check(not Spine.restore(model) and resource_snapshot(model)==invalid,"stale material fails closed")
                part.material_override=candidate
            check(Spine.restore(model) and resource_snapshot(model)==before,"exact integral predecessor")
            check(Integral.restore(model) and Integral.clean(model),"exact lower chain restoration")
            result.append({"lod":lod,"faction":faction,"active":true,"proof":proof})
            model.free()
    return result

func spine_points(model:Node3D)->Dictionary:
    # Reuse the fixed-camera region helper with four identical entries;
    # the independent audit requires all four rectangles to be identical.
    var part:=Spine._spine(model)
    var points:=PackedVector3Array()
    for i in range(8):points.append(part.to_global(part.get_aabb().get_endpoint(i)))
    var result:Dictionary={}
    for path in PARTS:result[path]=points
    return result

func spine_macros(studio:Control,model:Node3D,tag:String,folder:String)->Dictionary:
    var camera:=studio.get("camera") as Camera3D
    var viewport:=studio.get("preview") as SubViewport
    var old:Environment=camera.environment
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
    camera.size=1.85
    var center:Vector3=model.to_global(Vector3(0,0.27,0.32))
    var directions:Array[Vector3]=[Vector3(0,1,0),Vector3(0.65,0.8,-0.45),Vector3(-0.65,0.8,0.45)]
    var labels:Array[String]=["top","front_oblique","rear_oblique"]
    var records:Dictionary={}
    for i in range(labels.size()):
        var direction:Vector3=directions[i].normalized()
        camera.global_position=center+direction*8.0
        camera.look_at(center,Vector3.FORWARD if absf(direction.y)>0.99 else Vector3.UP)
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var image:Image=viewport.get_texture().get_image()
        check(image!=null and not image.is_empty(),"spine macro")
        if image!=null and not image.is_empty():check(image.save_png(folder+"/%s_macro_%s.png"%[tag,labels[i]])==OK,"spine macro saved")
        records[labels[i]]={"camera":str(camera.global_transform),"size":camera.size}
    key.free()
    fill.free()
    camera.environment=old
    for lamp in lamps:
        if is_instance_valid(lamp):lamp.visible=lamps[lamp]
    return records

func _run()->void:
    var folder:String=ProjectSettings.globalize_path(SPINE_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output")
    var variants:=spine_variants()
    check(variants.size()==27,"all variants")
    root.size=Vector2i(1280,720)
    var studio:=load("res://scenes/UnitArtStudioWeb.tscn").instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    await select_catalog(studio,"bomber")
    check(studio.call("_a08_set_review_mode","satin"),"actual satin predecessor")
    var model:=studio.get("model_root") as Node3D
    studio.set_process(false)
    model.rotation_degrees.y=0.0
    await process_frame
    check(Integral.apply(model),"actual integral predecessor")
    var reference:=_world_corners(model)
    var points:=spine_points(model)
    var original:=resource_snapshot(model)
    var before:=await matrix_capture(studio,model,reference,"before",folder)
    var macro_before:=await spine_macros(studio,model,"before",folder)
    var candidate:Dictionary={}
    var proof:Dictionary={}
    var rects:Dictionary={}
    if Spine.apply(model):
        proof=Spine.evidence(model)
        spine_proof(proof)
        candidate=await matrix_capture(studio,model,reference,"candidate",folder)
        rects=regions(studio,reference,points,candidate["frames"])
        var macro_candidate:=await spine_macros(studio,model,"candidate",folder)
        check(before["frames"]==candidate["frames"] and macro_before==macro_candidate,"fixed camera")
        var bm:Dictionary=before["metrics"]
        var cm:Dictionary=candidate["metrics"]
        check(bm["triangles"]==6500 and cm["triangles"]==6500,"zero geometry growth")
        for k in ["visible_meshes","textured_meshes","normal_mapped_meshes","transparent_meshes"]:check(bm[k]==cm[k],"unchanged "+k)
        check(cm["distinct_override_materials"]==bm["distinct_override_materials"]+1 and cm["unique_texture_count"]==bm["unique_texture_count"]+2 and cm["image_payload_bytes"]==bm["image_payload_bytes"]+174776,"exact image budget")
        check(Spine.restore(model) and resource_snapshot(model)==original,"exact Studio restore")
    else:check(false,"actual Studio spine rejected")
    var restored:=await matrix_capture(studio,model,reference,"restored",folder)
    var macro_restored:=await spine_macros(studio,model,"restored",folder)
    check(restored==before and macro_before==macro_restored,"exact restored cameras and metrics")
    var f:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(f!=null,"receipt")
    if f!=null:
        f.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"variants":variants,"proof":proof,"before":before,"candidate":candidate,"restored":restored,"rects":rects,"macros":macro_before,"failures":failures},"  "))
        f.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 DORSAL SPINE FINISH")
    quit(0 if failures==0 else 1)
