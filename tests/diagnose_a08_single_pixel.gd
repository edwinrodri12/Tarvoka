extends "res://tests/test_a08_production.gd"
## Diagnostic only; never substitutes for the zero-difference release gate.
## Reproduce the actual residual pixel from native artifact 16662855835.
const PIXEL_OUT:String="res://build/qa/a08-single-pixel"
const PIXEL:Vector2i=Vector2i(506,362)

func intersections(actor:Node3D,camera:Camera3D,pixel:Vector2)->Array[Dictionary]:
    var origin:Vector3=camera.project_ray_origin(pixel)
    var direction:Vector3=camera.project_ray_normal(pixel)
    var hits:Array[Dictionary]=[]
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if not part.is_visible_in_tree() or part.mesh==null:continue
        var faces:PackedVector3Array=part.mesh.get_faces()
        var transform:Transform3D=part.global_transform
        for i in range(0,faces.size(),3):
            var a:Vector3=transform*faces[i]
            var b:Vector3=transform*faces[i+1]
            var c:Vector3=transform*faces[i+2]
            var hit:Variant=Geometry3D.ray_intersects_triangle(origin,direction,a,b,c)
            if not hit is Vector3:continue
            var depth:float=(hit-origin).dot(direction)
            if depth<0.0:continue
            # Godot triangle winding is clockwise. Report both sides; actual
            # GPU culling, clipping and material rules can differ from this ray.
            var normal:Vector3=(c-a).cross(b-a).normalized()
            var mat:=part.material_override as StandardMaterial3D
            hits.append({"path":str(actor.get_path_to(part)),"triangle":i/3,
                "depth":depth,"world":str(hit),"normal_dot_ray":normal.dot(direction),
                "material":str(mat.albedo_color) if mat!=null else "surface",
                "cull":int(mat.cull_mode) if mat!=null else -1})
    hits.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return float(a["depth"])<float(b["depth"]))
    return hits.slice(0,20)

func right_camera(studio:Control,reference:PackedVector3Array)->void:
    var camera:=studio.get("camera") as Camera3D
    var viewport:=studio.get("preview") as SubViewport
    var bounds:=AABB(reference[0],Vector3.ZERO)
    for p in reference:bounds=bounds.expand(p)
    var center:Vector3=bounds.get_center()
    var distance:float=maxf(8.0,bounds.size.length()*3.0)
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.keep_aspect=Camera3D.KEEP_HEIGHT
    camera.current=true
    camera.near=0.5
    camera.far=24.0
    camera.global_position=center+Vector3.RIGHT*distance
    camera.look_at(center,Vector3.UP)
    var half_x:float=0.0
    var half_y:float=0.0
    for p in reference:
        var local:Vector3=camera.to_local(p)
        half_x=maxf(half_x,absf(local.x))
        half_y=maxf(half_y,absf(local.y))
    camera.size=2.0*maxf(half_y,half_x/(float(viewport.size.x)/viewport.size.y))*1.18

func capture_repeat(studio:Control,actor:Node3D,reference:PackedVector3Array,tag:String,folder:String)->Dictionary:
    var camera:=studio.get("camera") as Camera3D
    var viewport:=studio.get("preview") as SubViewport
    right_camera(studio,reference)
    check(viewport.size==Vector2i(966,720) and absf(camera.size-2.9428186416626)<0.00001,"exact recorded raster projection")
    var previous:Environment=camera.environment
    var neutral:=Environment.new()
    neutral.background_mode=Environment.BG_COLOR
    neutral.background_color=Color("#253743")
    neutral.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    neutral.ambient_light_color=Color("#d6e5ef")
    neutral.ambient_light_energy=0.76
    camera.environment=neutral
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
    var samples:Dictionary={}
    for dy in [-0.25,0.0,0.25]:
        for dx in [-0.25,0.0,0.25]:
            var p:=Vector2(PIXEL)+Vector2(0.5+dx,0.5+dy)
            samples[str(p)]=intersections(actor,camera,p)
    var frames:Array[Dictionary]=[]
    for i in range(4):
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var image:Image=viewport.get_texture().get_image()
        if image==null or image.is_empty():
            check(false,"actual repeated framebuffer")
            continue
        var label:String=tag+"_%d"%i
        check(image.save_png(folder+"/"+label+".png")==OK,"saved diagnostic")
        var pixel:Color=image.get_pixelv(PIXEL)
        var digest:=HashingContext.new()
        check(digest.start(HashingContext.HASH_SHA256)==OK and digest.update(image.get_data())==OK,"actual raster digest")
        frames.append({"tag":label,"rgba":[pixel.r8,pixel.g8,pixel.b8,pixel.a8],"sha256":digest.finish().hex_encode()})
    key.free()
    fill.free()
    camera.environment=previous
    for lamp in lamps:
        if is_instance_valid(lamp):lamp.visible=lamps[lamp]
    return {"camera":str(camera.global_transform),"size":camera.size,"frames":frames,"rays":samples,"geometry":visual_digest(actor)}

func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path(PIXEL_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"diagnostic folder")
    var studio:=load("res://scenes/UnitArtStudioWeb.tscn").instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    await actual_role(studio,"apc")
    await actual_role(studio,"bomber")
    studio.set_process(false)
    var actor:=studio.get("model_root") as Node3D
    actor.rotation_degrees.y=0.0
    check(Production.valid(actor) and actor.has_meta(Production.FLAG),"actual production actor")
    var reference:=_world_corners(actor)
    var digest:String=visual_digest(actor)
    var records:Dictionary={}
    records["official_a"]=await capture_repeat(studio,actor,reference,"official_a",folder)
    check(studio.call("_a08_set_review_mode","satin") and studio.call("_a08_set_coated_review",true),"actual accepted comparison")
    actor=studio.get("model_root") as Node3D
    actor.rotation_degrees.y=0.0
    check(visual_digest(actor)==digest,"same exact resources")
    records["approved"]=await capture_repeat(studio,actor,reference,"approved",folder)
    check(studio.call("_a08_set_production"),"rebuild production")
    actor=studio.get("model_root") as Node3D
    actor.rotation_degrees.y=0.0
    check(visual_digest(actor)==digest,"rebuilt exact resources")
    records["official_b"]=await capture_repeat(studio,actor,reference,"official_b",folder)
    var receipt:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    if receipt!=null:
        receipt.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"artifact":16662855835,
            "pixel":[PIXEL.x,PIXEL.y],"records":records,"failures":failures},"  "))
        receipt.close()
    else:check(false,"diagnostic receipt")
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 SINGLE PIXEL DIAGNOSTIC: twelve repeated native frames and actual ray intersections; NOT release approval")
    quit(0 if failures==0 else 1)
