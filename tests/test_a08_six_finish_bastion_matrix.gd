extends "res://tests/test_a08_accumulated_bastion_review.gd"
## Review all six actual A08 inspection modes against the catalog Bastion.
## Same orthographic framing, seven angles, fixed test lighting; no art score.
const OUT:String="res://build/qa/a08-six-finish-matrix"
const MODES:Array[String]=["standard","structural","cockpit","exhaust","neutral","wing"]
const ANGLES:Array[String]=["front","rear","left","right","top","bottom","three_quarter"]
const DIRS:Array[Vector3]=[Vector3(0,0,-1),Vector3(0,0,1),Vector3(-1,0,0),Vector3(1,0,0),Vector3(0,1,0),Vector3(0,-1,0),Vector3(5.3,4.2,-6.3)]
var _matrix_clip_override:Vector2=Vector2.ZERO
const BUDGETS:Array[Vector2i]=[Vector2i(83,3656),Vector2i(100,4132),Vector2i(106,4572),Vector2i(110,4820),Vector2i(110,4820),Vector2i(116,4988)]

func select_catalog(studio:Control,role:String)->void:
    var roles:=studio.get("role_picker") as OptionButton
    var index:int=Models.ROLES.find(role)
    check(index>=0 and index<roles.item_count,"real catalog role "+role)
    if index<0 or index>=roles.item_count:return
    roles.select(index)
    roles.item_selected.emit(index)
    await process_frame
    var factions:=studio.get("faction_picker") as OptionButton
    factions.select(0)
    factions.item_selected.emit(0)
    var damage:=studio.get("damage_picker") as OptionButton
    damage.select(0)
    damage.item_selected.emit(0)
    if role=="bomber":studio.call("_studio_run_animation","a08_lod13")
    await process_frame
    studio.call("_studio_run_animation","stop")

func matrix_capture(studio:Control,model:Node3D,reference:PackedVector3Array,tag:String,folder:String)->Dictionary:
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
    if _matrix_clip_override!=Vector2.ZERO:
        check(_matrix_clip_override.x>0.0 and _matrix_clip_override.y>_matrix_clip_override.x,"valid explicit capture depth range")
        camera.near=_matrix_clip_override.x
        camera.far=_matrix_clip_override.y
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
        if _matrix_clip_override!=Vector2.ZERO:await process_frame
        await RenderingServer.frame_post_draw
        var image:Image=viewport.get_texture().get_image()
        check(image!=null and not image.is_empty(),"real framebuffer "+tag+"/"+ANGLES[i])
        if image!=null and not image.is_empty():
            check(image.save_png(folder+"/%s_%s.png"%[tag,ANGLES[i]])==OK,"saved frame")
        frames[ANGLES[i]]={"camera":str(camera.global_transform),"size":camera.size,"width":viewport.size.x,"height":viewport.size.y}
        if _matrix_clip_override!=Vector2.ZERO:
            frames[ANGLES[i]]["near"]=camera.near
            frames[ANGLES[i]]["far"]=camera.far
    key.free()
    fill.free()
    camera.environment=original_environment
    for lamp in lamps:
        if is_instance_valid(lamp):lamp.visible=lamps[lamp]
    return {"frames":frames,"metrics":_material_metrics(model)}

func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path(OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"comparison directory")
    var scene:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    var studio:=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    var result:Dictionary={}
    await select_catalog(studio,"apc")
    studio.set_process(false)
    var model:=studio.get("model_root") as Node3D
    check(model.has_meta(Bastion.FLAG),"actual Bastion V25")
    model.rotation_degrees.y=0.0
    result["bastion"]=await matrix_capture(studio,model,_world_corners(model),"bastion",folder)
    studio.set_process(true)
    await select_catalog(studio,"bomber")
    studio.set_process(false)
    var reference:=PackedVector3Array()
    for index in range(MODES.size()):
        var mode:String=MODES[index]
        check(studio.call("_a08_set_review_mode",mode),"native selectable mode "+mode)
        model=studio.get("model_root") as Node3D
        model.rotation_degrees.y=0.0
        await process_frame
        if index==0:reference=_world_corners(model)
        var evidence:Dictionary=studio.call("_a08_entry_evidence")
        check(evidence.get("lod")==13 and evidence.get("stage")==0 and evidence.get("transparent")==0,"opaque intact native mode "+mode)
        check(evidence.get("visible_meshes")==BUDGETS[index].x and evidence.get("triangles")==BUDGETS[index].y,"exact native budget "+mode)
        result[mode]=await matrix_capture(studio,model,reference,mode,folder)
        if index>0:
            check(result[mode]["frames"]==result["standard"]["frames"],"exact standardized A08 camera "+mode)
    check(result.size()==7,"all seven actual models")
    var base:Dictionary=result["neutral"]["metrics"]
    var wing:Dictionary=result["wing"]["metrics"]
    check(wing["visible_meshes"]==base["visible_meshes"]+6 and wing["triangles"]==base["triangles"]+168,"exact wing geometry increment")
    check(wing["unique_texture_count"]==base["unique_texture_count"]+2 and wing["image_payload_bytes"]==base["image_payload_bytes"]+43688,"exact bounded texture increment")
    # Return the actual native selector to the unchanged standard role.
    studio.set_process(true)
    check(studio.call("_a08_set_review_mode","standard"),"standard mode restored")
    await process_frame
    var file:=FileAccess.open(folder+"/metrics.json",FileAccess.WRITE)
    check(file!=null,"matrix receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"angles":ANGLES,"modes":MODES,"results":result,"failures":failures},"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 SIX FINISH BASTION MATRIX: 49 actual native frames, seven model inventories, seven angles, identical A08 camera")
    quit(0 if failures==0 else 1)
