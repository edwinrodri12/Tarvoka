extends "res://tests/test_a08_forward_profile_prototype.gd"
const Optical=preload("res://scripts/ui/A08CanopyOpticalFinishPrototype.gd")
const OPTICAL_OUT:String="res://build/qa/a08-canopy-optical-finish"

func canopy_only(model:Node3D)->Dictionary:
    var result:=snapshot(model)
    result.erase("Airframe/OpaqueCanopy")
    return result

func optical_proof(p:Dictionary)->void:
    check(p.get("path")=="Airframe/OpaqueCanopy" and p.get("triangles")==224 and p.get("uv_count")==672,"exact existing canopy inventory")
    check(p.get("mesh_delta")==0 and p.get("triangle_delta")==0 and p.get("material_delta")==0 and p.get("texture_delta")==2,"bounded coating")
    check(p.get("opaque")==true and p.get("size",[])==[128,128] and p.get("decoded_texture_bytes")==174760,"opaque shared atlas budget")

func optical_variants()->Array[Dictionary]:
    var rows:Array[Dictionary]=[]
    for lod in [6,8,13]:
        for faction in range(-1,8):
            var model:=Art.build(faction,lod,true,true,true,true,true,true,true,true,true,true,true,true,true,true)
            var base:=snapshot(model)
            check(not Optical.apply(model) and snapshot(model)==base,"no satin predecessor rejects")
            if lod<13:
                rows.append({"lod":lod,"faction":faction,"active":false})
                model.free()
                continue
            check(ProfileStack.set_level(model,6),"actual satin predecessor")
            var before:=snapshot(model)
            var unaffected:=canopy_only(model)
            var part:=Optical._canopy(model)
            var original:Mesh=part.mesh
            var material:Material=part.material_override
            if not Optical.apply(model):
                check(false,"actual opaque canopy preflight "+str(faction))
                model.free()
                continue
            var proof:=Optical.evidence(model)
            optical_proof(proof)
            check(part.mesh!=original and part.material_override!=material and canopy_only(model)==unaffected,"only existing canopy resource replaced")
            var arrays:Array=original.surface_get_arrays(0)
            var revised:Array=part.mesh.surface_get_arrays(0)
            for slot in range(Mesh.ARRAY_MAX):
                if slot!=Mesh.ARRAY_TEX_UV:check(arrays[slot]==revised[slot],"bit-exact non-UV slot")
            check(part.mesh.get_faces()==original.get_faces() and part.mesh.get_aabb()==original.get_aabb(),"exact support under every frame")
            var active:=snapshot(model)
            check(not Optical.apply(model) and snapshot(model)==active,"duplicate no-op")
            for damage in range(5):
                check(Art.pose(model,"idle",0.0,damage) and Optical.evidence(model)==proof,"damage retains opaque coating")
            for action in ["move","attack","impact"]:
                check(Art.pose(model,action,0.35,0) and Optical.evidence(model)==proof,"action retains coating")
            check(Art.pose(model,"idle",0.0,0),"repair")
            if faction==-1:
                var good:Material=part.material_override
                part.material_override=material
                var bad:=snapshot(model)
                check(not Optical.restore(model) and snapshot(model)==bad,"stale material rejected without mutation")
                part.material_override=good
            check(Optical.restore(model) and snapshot(model)==before,"exact resource restoration")
            check(not Optical.restore(model),"duplicate restore rejected")
            rows.append({"lod":lod,"faction":faction,"active":true,"proof":proof})
            model.free()
    return rows

func canopy_macro(studio:Control,model:Node3D,tag:String,folder:String)->Dictionary:
    var camera:=studio.get("camera") as Camera3D
    var viewport:=studio.get("preview") as SubViewport
    var original_environment:Environment=camera.environment
    var environment:=Environment.new()
    environment.background_mode=Environment.BG_COLOR
    environment.background_color=Color("#253743")
    environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color=Color("#d6e5ef")
    environment.ambient_light_energy=0.76
    camera.environment=environment
    var lamps:Dictionary={}
    for node in viewport.find_children("*","Light3D",true,false):
        var lamp:=node as Light3D
        lamps[lamp]=lamp.visible
        lamp.hide()
    var key:=DirectionalLight3D.new()
    key.light_energy=1.20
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
    camera.size=1.20
    var center:Vector3=model.to_global(Vector3(0,0.245,-0.95))
    var result:Dictionary={}
    var directions:Array[Vector3]=[Vector3(0.7,0.8,-0.8),Vector3(1,0.22,0),Vector3(0,1,0)]
    var labels:Array[String]=["oblique","side","top"]
    for i in range(labels.size()):
        var direction:Vector3=directions[i].normalized()
        camera.global_position=center+direction*8.0
        camera.look_at(center,Vector3.FORWARD if absf(direction.y)>0.99 else Vector3.UP)
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var image:Image=viewport.get_texture().get_image()
        check(image!=null and not image.is_empty(),"actual canopy macro")
        if image!=null and not image.is_empty():check(image.save_png(folder+"/%s_macro_%s.png"%[tag,labels[i]])==OK,"macro saved")
        result[labels[i]]={"camera":str(camera.global_transform),"size":camera.size}
    key.free()
    fill.free()
    camera.environment=original_environment
    for lamp in lamps:
        if is_instance_valid(lamp):lamp.visible=lamps[lamp]
    return result

func _run()->void:
    var folder:String=ProjectSettings.globalize_path(OPTICAL_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output")
    var rows:=optical_variants()
    check(rows.size()==27,"all variants")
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
    var reference:=_world_corners(model)
    var canopy:=Optical._canopy(model)
    var points:=nose_corners(canopy)
    var original:=snapshot(model)
    var unaffected:=canopy_only(model)
    var before:=await matrix_capture(studio,model,reference,"before",folder)
    var macro_before:=await canopy_macro(studio,model,"before",folder)
    var candidate:Dictionary={}
    var proof:Dictionary={}
    var rects:Dictionary={}
    if Optical.apply(model):
        proof=Optical.evidence(model)
        optical_proof(proof)
        check(canopy_only(model)==unaffected,"actual Studio unrelated resources unchanged")
        candidate=await matrix_capture(studio,model,reference,"candidate",folder)
        rects=projection_rects(studio,reference,points,candidate["frames"])
        var macro_candidate:=await canopy_macro(studio,model,"candidate",folder)
        check(before["frames"]==candidate["frames"] and macro_before==macro_candidate,"fixed camera")
        var bm:Dictionary=before["metrics"]
        var cm:Dictionary=candidate["metrics"]
        check(bm["triangles"]==5756 and cm["triangles"]==5756,"no geometry growth")
        for k in ["visible_meshes","distinct_override_materials","normal_mapped_meshes","transparent_meshes"]:check(bm[k]==cm[k],"unchanged "+k)
        check(cm["textured_meshes"]==bm["textured_meshes"]+1 and cm["unique_texture_count"]==bm["unique_texture_count"]+2 and cm["image_payload_bytes"]==bm["image_payload_bytes"]+174760,"exact image budget")
        check(Optical.restore(model) and snapshot(model)==original,"exact Studio restore")
    else:check(false,"Studio coating rejected")
    var restored:=await matrix_capture(studio,model,reference,"restored",folder)
    var macro_restored:=await canopy_macro(studio,model,"restored",folder)
    check(restored==before and macro_before==macro_restored,"exact restored metrics and cameras")
    var receipt:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(receipt!=null,"receipt")
    if receipt!=null:
        receipt.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"variants":rows,"proof":proof,"before":before,"candidate":candidate,"restored":restored,"rects":rects,"macros":macro_before,"failures":failures},"  "))
        receipt.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 CANOPY OPTICAL FINISH")
    quit(0 if failures==0 else 1)
