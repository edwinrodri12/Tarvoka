extends SceneTree
# Compare the actual published-catalog roles, not substitute concept art.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Finish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
const Bastion=preload("res://scripts/ui/APCClosedTiresV25.gd")
var failures:int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok:bool,label:String) -> void:
    if not ok:
        failures+=1
        push_error("A08 Bastion comparison: "+label)

func _world_corners(model:Node3D) -> PackedVector3Array:
    var points:=PackedVector3Array()
    for node in model.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if not part.is_visible_in_tree() or part.mesh==null:
            continue
        var box:AABB=part.get_aabb()
        for i in range(8):
            points.append(part.to_global(box.get_endpoint(i)))
    return points

func _metrics(model:Node3D) -> Dictionary:
    var count:int=0
    var textured:int=0
    var faces:int=0
    var materials:Dictionary={}
    for node in model.find_children("*","MeshInstance3D",true,false):
        var mesh:=node as MeshInstance3D
        if not mesh.is_visible_in_tree() or mesh.mesh==null:
            continue
        count+=1
        faces+=int(mesh.mesh.get_faces().size()/3.0)
        var material:=mesh.material_override as StandardMaterial3D
        if material!=null:
            materials[material.get_instance_id()]=true
            if material.albedo_texture!=null:
                textured+=1
    return {"visible_meshes":count,"triangles":faces,"distinct_override_materials":materials.size(),"textured_meshes":textured}

func _capture(studio:Control,model:Node3D,tag:String,folder:String) -> Dictionary:
    var preview:=studio.get("preview") as SubViewport
    var camera:=studio.get("camera") as Camera3D
    var corners:PackedVector3Array=_world_corners(model)
    check(corners.size()>8 and preview.size.x>0 and preview.size.y>0,"valid native scene "+tag)
    if corners.is_empty():
        return {}
    var bounds:=AABB(corners[0],Vector3.ZERO)
    for p in corners:
        bounds=bounds.expand(p)
    var center:Vector3=bounds.get_center()
    var distance:float=maxf(8.0,bounds.size.length()*3.0)
    var aspect:float=float(preview.size.x)/float(preview.size.y)
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.keep_aspect=Camera3D.KEEP_HEIGHT
    camera.current=true
    # Catalog units have different presentation lighting. Freeze that
    # presentation, then use a common test-only environment and lights.
    var previous_environment:Environment=camera.environment
    var neutral:=Environment.new()
    neutral.background_mode=Environment.BG_COLOR
    neutral.background_color=Color("#253743")
    neutral.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    neutral.ambient_light_color=Color("#d6e5ef")
    neutral.ambient_light_energy=0.76
    camera.environment=neutral
    var old_lights:Dictionary={}
    for node in preview.find_children("*","Light3D",true,false):
        var lamp:=node as Light3D
        old_lights[lamp]=lamp.visible
        lamp.hide()
    var key:=DirectionalLight3D.new()
    key.light_energy=1.20
    key.rotation_degrees=Vector3(-52,-35,0)
    preview.add_child(key)
    var fill:=DirectionalLight3D.new()
    fill.light_energy=0.38
    fill.rotation_degrees=Vector3(-22,145,0)
    preview.add_child(fill)
    var directions:Array[Vector3]=[Vector3(5.3,4.2,-6.3),Vector3(-5.3,3.8,6.3),Vector3(3.0,8.0,-2.0)]
    for i in range(directions.size()):
        camera.global_position=center+directions[i].normalized()*distance
        camera.look_at(center,Vector3.UP)
        var half_x:float=0.0
        var half_y:float=0.0
        for p in corners:
            var local:Vector3=camera.to_local(p)
            half_x=maxf(half_x,absf(local.x))
            half_y=maxf(half_y,absf(local.y))
        camera.size=2.0*maxf(half_y,half_x/aspect)*1.18
        await process_frame
        await RenderingServer.frame_post_draw
        var image:Image=preview.get_texture().get_image()
        check(image!=null and not image.is_empty(),"actual framebuffer "+tag)
        if image!=null and not image.is_empty():
            check(image.save_png(folder+"/%s_%d.png"%[tag,i])==OK,"saved "+tag)
    var metrics:Dictionary=_metrics(model)
    key.free()
    fill.free()
    camera.environment=previous_environment
    for lamp in old_lights:
        if is_instance_valid(lamp):
            lamp.visible=old_lights[lamp]
    return metrics

func _run() -> void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path("res://build/qa/a08-bastion")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"evidence directory")
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    var studio:=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    var roles:=studio.get("role_picker") as OptionButton
    var factions:=studio.get("faction_picker") as OptionButton
    var damage:=studio.get("damage_picker") as OptionButton
    var result:Dictionary={}
    for role in ["apc","bomber"]:
        var index:int=Models.ROLES.find(role)
        check(index>=0 and index<roles.item_count,"real catalog role "+role)
        if index<0 or index>=roles.item_count:
            continue
        roles.select(index)
        roles.item_selected.emit(index)
        await process_frame
        factions.select(0)
        factions.item_selected.emit(0)
        damage.select(0)
        damage.item_selected.emit(0)
        if role=="bomber":
            studio.call("_studio_run_animation","a08_lod13")
        await process_frame
        var model:=studio.get("model_root") as Node3D
        check(is_instance_valid(model),"actual selected model "+role)
        if not is_instance_valid(model):
            continue
        if role=="apc":
            check(bool(model.get_meta(Bastion.FLAG,false)) and roles.get_item_text(index).contains("V25"),"Bastion V25 production finish")
        else:
            check(Art.has_model(model) and model.get_meta("a08_lod",0)==13 and model.has_meta(Finish.FLAG) and model.has_meta(Finish.REAR_FLAG),"A08 V1.10.1 inspection finish")
        # Test-only camera control; no production Studio changes.
        studio.call("_studio_run_animation","stop")
        studio.set_process(false)
        model.rotation_degrees.y=0.0
        result[role]=await _capture(studio,model,role,folder)
        studio.set_process(true)
    check(result.size()==2,"both actual models")
    for role in result:
        check(int(result[role].get("triangles",0))>0 and int(result[role].get("textured_meshes",0))>0,"physical model and textured finish "+role)
    var file:=FileAccess.open(folder+"/metrics.json",FileAccess.WRITE)
    check(file!=null,"metrics file")
    if file!=null:
        file.store_string(JSON.stringify(result,"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:
        print("PASS A08 BASTION COMPARISON: six actual catalog frames; metrics are not art scores")
    quit(0 if failures==0 else 1)
