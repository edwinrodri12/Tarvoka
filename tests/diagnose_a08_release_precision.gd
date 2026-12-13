extends "res://tests/test_a08_production.gd"
## Diagnostic only: compare independent real Studio actors under three
## depth ranges and an experimental symmetric 0.5% door-end clearance.
## Do not change the production model or release gate from this script.
const CLIPS:Array[String]=["legacy","studio","fitted"]
const CASES:Array[String]=["original","door_clearance"]

func prepare_door(actor:Node3D,variant:String)->void:
    for side in [-1,1]:
        var part:=actor.get_node("Airframe/Bay/Door_%d/DoorShell"%side) as MeshInstance3D
        check(part!=null and part.mesh!=null,"actual closed door")
        if variant=="door_clearance":
            part.scale.z*=0.995

func precision_capture(studio:Control,model:Node3D,reference:PackedVector3Array,tag:String,folder:String,clip:String)->Dictionary:
    var viewport:=studio.get("preview") as SubViewport
    var camera:=studio.get("camera") as Camera3D
    var corners:PackedVector3Array=_world_corners(model)
    check(corners.size()>8 and reference.size()>8 and viewport.size.x>0 and viewport.size.y>0,"real native geometry "+tag)
    if corners.is_empty() or reference.is_empty():return {}
    var bounds:=AABB(reference[0],Vector3.ZERO)
    for p in reference:bounds=bounds.expand(p)
    var center:Vector3=bounds.get_center()
    var distance:float=maxf(8.0,bounds.size.length()*3.0)
    var aspect:float=float(viewport.size.x)/float(viewport.size.y)
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.keep_aspect=Camera3D.KEEP_HEIGHT
    camera.current=true
    camera.near=0.05
    camera.far=maxf(100.0,distance*3.0)
    if clip=="studio":
        camera.near=0.5
        camera.far=24.0
    elif clip=="fitted":
        var radius:float=bounds.size.length()*0.5
        camera.near=maxf(0.05,distance-radius-0.25)
        camera.far=distance+radius+0.25
    var original_environment:Environment=camera.environment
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
    var frames:Dictionary={}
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
        for p in corners:
            var local:Vector3=camera.to_local(p)
            check(absf(local.x)<camera.size*aspect*0.5 and absf(local.y)<camera.size*0.5 and -local.z>camera.near and -local.z<camera.far,"no clipping "+tag+"/"+ANGLES[i])
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var image:Image=viewport.get_texture().get_image()
        check(image!=null and not image.is_empty(),"real framebuffer "+tag+"/"+ANGLES[i])
        if image!=null and not image.is_empty():
            check(image.save_png(folder+"/%s_%s.png"%[tag,ANGLES[i]])==OK,"saved frame")
        frames[ANGLES[i]]={"camera":str(camera.global_transform),"size":camera.size,"width":viewport.size.x,"height":viewport.size.y,"near":camera.near,"far":camera.far}
    key.free()
    fill.free()
    camera.environment=original_environment
    for lamp in lamps:
        if is_instance_valid(lamp):lamp.visible=lamps[lamp]
    return {"frames":frames,"metrics":_material_metrics(model)}


func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path("res://build/qa/a08-depth-precision")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output")
    var studio:=load("res://scenes/UnitArtStudioWeb.tscn").instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    var reference:PackedVector3Array
    var report:Dictionary={}
    for variant in CASES:
        await actual_role(studio,"apc")
        await actual_role(studio,"bomber")
        studio.set_process(false)
        var actor:=studio.get("model_root") as Node3D
        actor.rotation_degrees.y=0.0
        check(Production.valid(actor) and actor.has_meta(Production.FLAG),"official entry")
        if reference.is_empty():reference=_world_corners(actor)
        prepare_door(actor,variant)
        var digest:String=visual_digest(actor)
        var final:Dictionary={}
        for clip in CLIPS:
            final[clip]=await precision_capture(studio,actor,reference,variant+"_final_"+clip,folder,clip)
        check(studio.call("_a08_set_review_mode","satin") and studio.call("_a08_set_coated_review",true),"actual approved entry")
        var approved:=studio.get("model_root") as Node3D
        approved.rotation_degrees.y=0.0
        check(actor!=approved,"separate actors")
        prepare_door(approved,variant)
        check(visual_digest(approved)==digest,"exact geometry and material fingerprints")
        var previous:Dictionary={}
        for clip in CLIPS:
            previous[clip]=await precision_capture(studio,approved,reference,variant+"_approved_"+clip,folder,clip)
        check(final==previous,"same metrics and cameras")
        report[variant]={"final":final,"approved":previous,"digest":digest}
        studio.set_process(true)
    var f:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(f!=null,"receipt")
    if f!=null:
        f.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"cases":report,"failures":failures},"  "))
        f.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 DEPTH PRECISION EXPERIMENT: 84 actual captures")
    quit(0 if failures==0 else 1)
