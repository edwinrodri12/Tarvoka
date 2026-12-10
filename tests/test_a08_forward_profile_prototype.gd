extends "res://tests/test_a08_twelve_finish_bastion_matrix.gd"
const Profile=preload("res://scripts/ui/A08ForwardProfilePrototype.gd")
const ProfileStack=preload("res://scripts/ui/A08VentralDetailStack.gd")
const PROFILE_OUT:String="res://build/qa/a08-forward-profile-prototype"

func snapshot(model:Node3D,without_nose:bool=false)->Dictionary:
    var result:Dictionary={}
    for node in model.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        var path:String=str(model.get_path_to(part))
        if without_nose and path=="Airframe/NoseCap":continue
        result[path]=[part.mesh,part.material_override,part.transform,part.visible]
    return result

func variants()->Array[Dictionary]:
    var rows:Array[Dictionary]=[]
    for lod in [6,8,13]:
        for faction in range(-1,8):
            var model:=Art.build(faction,lod,true,true,true,true,true,true,true,true,true,true,true,true,true,true)
            if lod==13:check(ProfileStack.set_level(model,6),"actual satin predecessor")
            var nose:=model.get_node("Airframe/NoseCap") as MeshInstance3D
            var original:Mesh=nose.mesh
            var material:Material=nose.material_override
            var before:=snapshot(model)
            if lod<13:
                check(not Profile.apply(model) and snapshot(model)==before and not model.has_meta(Profile.BANK),"tactical profile strictly unchanged")
                rows.append({"lod":lod,"faction":faction,"active":false})
                model.free()
                continue
            var other:=snapshot(model,true)
            var applied:bool=Profile.apply(model)
            check(applied,"closed forward cap preflight faction %d"%faction)
            if not applied:
                model.free()
                continue
            var candidate:Mesh=nose.mesh
            var proof:Dictionary=Profile.evidence(model)
            check(candidate!=original and nose.material_override==material and snapshot(model,true)==other,"only original nose resource replaced")
            check(not Profile.apply(model) and nose.mesh==candidate,"duplicate application rejected")
            check(proof.get("triangles_added",0)>0 and proof.get("triangles_added",9999)<=Profile.MAX_EXTRA_TRIANGLES and proof.get("support_error",INF)<=0.00001 and proof.get("minimum_sampled_clearance",-INF)>=0.001,"exact geometric preflight")
            check(proof.get("query_error",INF)<=0.0002 and proof.get("minimum_seat",-INF)>=0.003 and proof.get("minimum_raise",-INF)>=0.015 and proof.get("support_samples",0)==168,"all original panel vertices straddle the render surface")
            for damage in range(5):
                check(Art.pose(model,"idle",0.0,damage) and nose.mesh==candidate and nose.visible,"damage pose preserves nose")
            for action in ["move","attack","impact"]:
                check(Art.pose(model,action,0.35,0) and nose.mesh==candidate,"action preserves candidate "+action)
            check(Art.pose(model,"idle",0.0,0),"repair")
            if faction==-1:
                nose.mesh=original
                check(not Profile.restore(model) and model.has_meta(Profile.BANK),"corrupt live reference fails closed")
                nose.mesh=candidate
            check(Profile.restore(model) and nose.mesh==original and nose.material_override==material and not model.has_meta(Profile.BANK),"exact nose resource restored")
            check(snapshot(model)==before,"all mesh/material/transform identities and visibility restored")
            check(not Profile.restore(model),"duplicate restoration rejected")
            rows.append({"lod":lod,"faction":faction,"active":true,"proof":proof})
            model.free()
    return rows

func nose_corners(nose:MeshInstance3D)->PackedVector3Array:
    var result:=PackedVector3Array()
    for i in range(8):result.append(nose.to_global(nose.get_aabb().get_endpoint(i)))
    return result

func projection_rects(studio:Control,reference:PackedVector3Array,points:PackedVector3Array,frames:Dictionary)->Dictionary:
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
        var lo:=Vector2(INF,INF)
        var hi:=Vector2(-INF,-INF)
        for p in points:
            var px:Vector2=camera.unproject_position(p)
            lo=lo.min(px)
            hi=hi.max(px)
        result[ANGLES[i]]=[maxi(0,floori(lo.x)-2),maxi(0,floori(lo.y)-2),mini(viewport.size.x,ceili(hi.x)+2),mini(viewport.size.y,ceili(hi.y)+2)]
    return result

func macro_frames(studio:Control,model:Node3D,tag:String,folder:String)->Dictionary:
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
    camera.size=0.80
    var center:Vector3=model.to_global(Vector3(0,0.045,-1.57))
    var result:Dictionary={}
    var directions:Array[Vector3]=[Vector3(0.8,0.42,-1.0),Vector3(1,0,0),Vector3(0,0,-1)]
    var labels:Array[String]=["oblique","side","front"]
    for i in range(labels.size()):
        camera.global_position=center+directions[i].normalized()*8.0
        camera.look_at(center,Vector3.UP)
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var image:Image=viewport.get_texture().get_image()
        check(image!=null and not image.is_empty(),"native macro")
        if image!=null and not image.is_empty():
            check(image.save_png(folder+"/%s_macro_%s.png"%[tag,labels[i]])==OK,"macro saved")
        result[labels[i]]={"camera":str(camera.global_transform),"size":camera.size}
    key.free()
    fill.free()
    camera.environment=original_environment
    for lamp in lamps:
        if is_instance_valid(lamp):lamp.visible=lamps[lamp]
    return result

func _run()->void:
    var folder:String=ProjectSettings.globalize_path(PROFILE_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"prototype output")
    var rows:=variants()
    check(rows.size()==27,"all variants")
    root.size=Vector2i(1280,720)
    var studio:=load("res://scenes/UnitArtStudioWeb.tscn").instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    await select_catalog(studio,"apc")
    studio.set_process(false)
    var model:=studio.get("model_root") as Node3D
    check(model.has_meta(Bastion.FLAG),"actual Bastion reference")
    model.rotation_degrees.y=0.0
    var bastion:=await matrix_capture(studio,model,_world_corners(model),"bastion",folder)
    studio.set_process(true)
    await select_catalog(studio,"bomber")
    check(studio.call("_a08_set_review_mode","satin"),"actual twelve-mode predecessor")
    model=studio.get("model_root") as Node3D
    studio.set_process(false)
    model.rotation_degrees.y=0.0
    await process_frame
    var reference:=_world_corners(model)
    var nose:=model.get_node("Airframe/NoseCap") as MeshInstance3D
    var original:Mesh=nose.mesh
    var points:=nose_corners(nose)
    var other:=snapshot(model,true)
    var before:=await matrix_capture(studio,model,reference,"before",folder)
    var macro_before:=await macro_frames(studio,model,"before",folder)
    var candidate:Dictionary={}
    var macro_candidate:Dictionary={}
    var rects:Dictionary={}
    var proof:Dictionary={}
    if Profile.apply(model):
        proof=Profile.evidence(model)
        points.append_array(nose_corners(nose))
        check(snapshot(model,true)==other,"actual studio unrelated resources unchanged")
        candidate=await matrix_capture(studio,model,reference,"candidate",folder)
        rects=projection_rects(studio,reference,points,candidate["frames"])
        macro_candidate=await macro_frames(studio,model,"candidate",folder)
        check(before["frames"]==candidate["frames"] and macro_before==macro_candidate,"same native camera")
        var bm:Dictionary=before["metrics"]
        var cm:Dictionary=candidate["metrics"]
        check(bm["triangles"]==5756 and cm["triangles"]-bm["triangles"]==proof["triangles_added"],"exact detail budget")
        for k in ["visible_meshes","distinct_override_materials","textured_meshes","normal_mapped_meshes","transparent_meshes","unique_texture_count","image_payload_bytes"]:
            check(bm[k]==cm[k],"no unrelated resource cost "+k)
        check(Profile.restore(model) and nose.mesh==original,"exact Studio resource restored")
    else:check(false,"actual Studio candidate rejected")
    var restored:=await matrix_capture(studio,model,reference,"restored",folder)
    var macro_restored:=await macro_frames(studio,model,"restored",folder)
    check(restored==before and macro_before==macro_restored,"exact restored metrics and cameras")
    var receipt:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(receipt!=null,"receipt")
    if receipt!=null:
        receipt.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"variants":rows,"proof":proof,"before":before,"candidate":candidate,"restored":restored,"bastion":bastion,"rects":rects,"macros":macro_before,"failures":failures},"  "))
        receipt.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 FORWARD PROFILE PROTOTYPE")
    quit(0 if failures==0 else 1)
