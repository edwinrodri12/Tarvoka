extends "res://tests/test_a06_transport.gd"
## Supplemental native art inspection. Never substitutes for the original
## matrix or approval. Run separately; no production assets are modified.
const REVIEW_OUT:String="res://build/qa/a06-art-coverage"
const VIEW:Vector3=Vector3(5.3,4.2,-6.3)
var review_frames:Dictionary={}

func save_frame(studio:Control,folder:String,tag:String)->Dictionary:
    var viewport:=studio.get("preview") as SubViewport
    var camera:=studio.get("camera") as Camera3D
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=viewport.get_texture().get_image()
    check(image!=null and not image.is_empty(),"coverage framebuffer "+tag)
    if image==null or image.is_empty():return {}
    check(image.save_png(folder+"/"+tag+".png")==OK,"coverage save "+tag)
    return {"width":image.get_width(),"height":image.get_height(),"camera":str(camera.global_transform),"size":camera.size}

func fixed_view(studio:Control,points:PackedVector3Array,direction:Vector3,padding:float)->void:
    check(not points.is_empty(),"coverage focus points")
    if points.is_empty():return
    var viewport:=studio.get("preview") as SubViewport
    var camera:=studio.get("camera") as Camera3D
    var bounds:=AABB(points[0],Vector3.ZERO)
    for point in points:bounds=bounds.expand(point)
    var dir:Vector3=direction.normalized()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.keep_aspect=Camera3D.KEEP_HEIGHT
    camera.near=0.5
    camera.far=24.0
    camera.global_position=bounds.get_center()+dir*10.0
    camera.look_at(bounds.get_center(),Vector3.FORWARD if absf(dir.y)>0.99 else Vector3.UP)
    var aspect:float=float(viewport.size.x)/maxf(1.0,float(viewport.size.y))
    var extent:float=0.0
    for point in points:
        var local:Vector3=camera.to_local(point)
        extent=maxf(extent,maxf(absf(local.y),absf(local.x)/aspect))
        check(-local.z>camera.near and -local.z<camera.far,"coverage focus depth")
    camera.size=maxf(0.20,2.0*extent*padding)

func add_record(tag:String,meta:Dictionary,role:String,faction:int,lod:int,category:String)->void:
    check(not meta.is_empty() and not review_frames.has(tag),"unique coverage record "+tag)
    meta["role"]=role
    meta["faction"]=faction
    meta["lod"]=lod
    meta["category"]=category
    review_frames[tag]=meta

func focus_points(actor:Node3D,paths:Array)->PackedVector3Array:
    var points:=PackedVector3Array()
    for path in paths:
        var target:=actor.get_node_or_null("Airframe/"+str(path)) as Node3D
        check(target!=null,"actual focus geometry "+str(path))
        if target==null:continue
        var meshes:Array[MeshInstance3D]=[]
        if target is MeshInstance3D:meshes.append(target as MeshInstance3D)
        for child in target.find_children("*","MeshInstance3D",true,false):
            meshes.append(child as MeshInstance3D)
        for part in meshes:
            if part.mesh==null or not part.is_visible_in_tree():continue
            for i in range(8):points.append(part.to_global(part.get_aabb().get_endpoint(i)))
    return points

func _run()->void:
    var source:String=OS.get_environment("TARVOKA_QA_SOURCE")
    check(source.length()==40,"exact source identity required")
    var folder:String=ProjectSettings.globalize_path(REVIEW_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"coverage output")
    root.size=Vector2i(1280,720)
    var studio:=load("res://scenes/UnitArtStudioWeb.tscn").instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    await choose(studio,"transport_heli")
    var actor:=studio.get("model_root") as Node3D
    if not is_instance_valid(actor) or not actor.has_meta(Art.FLAG):
        check(false,"actual shared A06")
        quit(1)
        return
    var picker:=studio.get("faction_picker") as OptionButton
    check(picker.item_count==8 and actor.get_meta("a06_lod")==13,"eight faction hero selector")
    studio.set_process(false)
    actor.rotation_degrees.y=0.0
    Art.pose(actor,"idle",0.0,0)
    fixed_view(studio,view_corners(actor),Vector3(8,2,-4),1.18)
    var camera:=studio.get("camera") as Camera3D
    var fixed_transform:Transform3D=camera.global_transform
    var fixed_size:float=camera.size
    for faction in range(8):
        picker.select(faction)
        picker.item_selected.emit(faction)
        check(studio.get("model_root")==actor and actor.get_meta("a06_faction")==faction,"native repaint "+str(faction))
        camera.global_transform=fixed_transform
        camera.size=fixed_size
        var tag:String="faction_%d"%faction
        add_record(tag,await save_frame(studio,folder,tag),"transport_heli",faction,13,"faction")
    picker.select(0)
    picker.item_selected.emit(0)
    camera.global_transform=fixed_transform
    camera.size=fixed_size
    add_record("faction_restored",await save_frame(studio,folder,"faction_restored"),"transport_heli",0,13,"restore")
    for yaw in range(0,360,45):
        var angle:float=deg_to_rad(float(yaw))
        var tag:String="orbit_%03d"%yaw
        var dir:=Vector3(sin(angle),0.38,-cos(angle))
        add_record(tag,await capture(studio,actor,tag,folder,dir),"transport_heli",0,13,"orbit")
    var details:Array=[
        ["macro_rotor",["RotorMast","MainRotor/Hub","MainRotor/Blade_0/Grip","TransmissionFairing"],Vector3(3,5,-4)],
        ["macro_gear",["MainWheel_1","MainHub_1","MainGearStrut_1","WheelSponson_1"],Vector3(5,1,-2)],
        ["macro_nose",["NoseRadome","CockpitVisor","CockpitDivider","ForwardServiceHatch_1"],Vector3(3,2,-6)],
        ["macro_ramp",["CargoRamp","CargoInterior"],Vector3(1,2,6)]
    ]
    for detail in details:
        var tag:String=detail[0]
        if tag=="macro_ramp":Art.pose(actor,"load",0.5,0)
        fixed_view(studio,focus_points(actor,detail[1]),detail[2],1.25)
        add_record(tag,await save_frame(studio,folder,tag),"transport_heli",0,13,"macro")
        Art.pose(actor,"idle",0.0,0)
    for i in range(ANGLES.size()):
        var tag:String="a06_"+ANGLES[i]
        add_record(tag,await capture(studio,actor,tag,folder,DIRS[i]),"transport_heli",0,13,"canonical")
    # Use the same deliberately distant camera for the three art tiers.
    fixed_view(studio,view_corners(actor),VIEW,2.50)
    fixed_transform=camera.global_transform
    fixed_size=camera.size
    var budgets:Dictionary={}
    for lod in [6,8,13]:
        studio.call("_studio_run_animation","a06_lod%d"%lod)
        actor=studio.get("model_root") as Node3D
        check(is_instance_valid(actor) and actor.has_meta(Art.FLAG) and actor.get_meta("a06_lod")==lod and actor.get_meta("a06_faction")==0,"actual coverage LOD")
        camera.global_transform=fixed_transform
        camera.size=fixed_size
        var tag:String="lod_%d"%lod
        budgets[str(lod)]=inventory(actor,{})
        add_record(tag,await save_frame(studio,folder,tag),"transport_heli",0,lod,"lod")
    # Same renderer, scene, camera-fit algorithm and canonical directions as A06.
    # Bastion is a benchmark, not a pixel-identical target.
    await choose(studio,"apc")
    var bastion:=studio.get("model_root") as Node3D
    check(is_instance_valid(bastion) and not bastion.has_meta(Art.FLAG) and studio.get("_role")=="apc","actual shared Bastion reference")
    bastion.rotation_degrees.y=0.0
    for i in range(ANGLES.size()):
        var tag:String="bastion_"+ANGLES[i]
        add_record(tag,await capture(studio,bastion,tag,folder,DIRS[i]),"apc",0,13,"reference")
    check(review_frames.size()==38,"complete coverage set")
    var file:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"coverage receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":source,"review_only":true,"failures":failures,"frames":review_frames,"budgets":budgets},"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A06 ART COVERAGE: 38 native frames, eight factions, orbit, macro, LOD and Bastion reference")
    quit(0 if failures==0 else 1)
