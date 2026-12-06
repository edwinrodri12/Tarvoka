extends SceneTree
# Actual authored models under identical neutral lighting. Metrics are
# inspectable evidence, NOT a commercial art approval or a quality score.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Bastion=preload("res://scripts/ui/APCClosedTiresV25.gd")
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
var failures:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M03 BASTION REVIEW: "+label)

func corners(model:Node3D)->PackedVector3Array:
    var points:=PackedVector3Array()
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if not part.is_visible_in_tree() or part.mesh==null:
            continue
        var box:AABB=part.get_aabb()
        for i in range(8):
            points.append(part.to_global(box.get_endpoint(i)))
    return points

func metrics(model:Node3D)->Dictionary:
    var meshes:int=0
    var triangles:int=0
    var textured:int=0
    var rough:int=0
    var materials:Dictionary={}
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if not part.is_visible_in_tree() or part.mesh==null:
            continue
        meshes+=1
        triangles+=int(part.mesh.get_faces().size()/3.0)
        var material:=part.material_override as StandardMaterial3D
        if material!=null:
            materials[material.get_instance_id()]=true
            if material.albedo_texture!=null:
                textured+=1
            if material.roughness_texture!=null:
                rough+=1
    return {"visible_meshes":meshes,"triangles":triangles,"distinct_materials":materials.size(),"textured_meshes":textured,"roughness_mapped_meshes":rough}

func capture(view:SubViewport,cam:Camera3D,model:Node3D,tag:String,folder:String)->Dictionary:
    var points:=corners(model)
    check(points.size()>8,"actual visible geometry "+tag)
    if points.is_empty():
        return {}
    var bounds:=AABB(points[0],Vector3.ZERO)
    for point in points:
        bounds=bounds.expand(point)
    var center:Vector3=bounds.get_center()
    var distance:float=maxf(8.0,bounds.size.length()*3.0)
    var aspect:float=float(view.size.x)/float(view.size.y)
    var directions:Array[Vector3]=[Vector3(-5.3,4.2,-6.3),Vector3(5.3,3.8,6.3),Vector3(3.0,8.0,-2.0)]
    for i in range(directions.size()):
        cam.global_position=center+directions[i].normalized()*distance
        cam.look_at(center,Vector3.UP)
        var half_x:float=0.0
        var half_y:float=0.0
        for point in points:
            var local:Vector3=cam.to_local(point)
            half_x=maxf(half_x,absf(local.x))
            half_y=maxf(half_y,absf(local.y))
        cam.size=2.0*maxf(half_y,half_x/aspect)*1.18
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var image:Image=view.get_texture().get_image()
        check(image!=null and not image.is_empty() and image.get_size()==view.size,"actual framebuffer "+tag)
        if image==null or image.is_empty():
            continue
        var bg:Color=image.get_pixel(0,0)
        var foreground:int=0
        var clipped:bool=false
        for y in range(0,view.size.y,4):
            for x in range(0,view.size.x,4):
                var pixel:Color=image.get_pixel(x,y)
                if absf(pixel.r-bg.r)+absf(pixel.g-bg.g)+absf(pixel.b-bg.b)>0.06:
                    foreground+=1
                    if x<8 or y<8 or x>=view.size.x-8 or y>=view.size.y-8:
                        clipped=true
        check(foreground>300 and not clipped,"framed actual model "+tag)
        check(image.save_png(folder+"/%s_%d.png"%[tag,i])==OK,"saved "+tag)
    return metrics(model)

func _run()->void:
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-bastion")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"evidence folder")
    var view:=SubViewport.new()
    view.size=Vector2i(1000,750)
    view.own_world_3d=true
    view.transparent_bg=false
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var environment:=Environment.new()
    environment.background_mode=Environment.BG_COLOR
    environment.background_color=Color("#253743")
    environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color=Color("#d6e5ef")
    environment.ambient_light_energy=0.76
    var world:=WorldEnvironment.new()
    world.environment=environment
    view.add_child(world)
    var key:=DirectionalLight3D.new()
    key.light_energy=1.20
    key.rotation_degrees=Vector3(-52,-35,0)
    view.add_child(key)
    var fill:=DirectionalLight3D.new()
    fill.light_energy=0.38
    fill.rotation_degrees=Vector3(-22,145,0)
    view.add_child(fill)
    var cam:=Camera3D.new()
    cam.projection=Camera3D.PROJECTION_ORTHOGONAL
    cam.keep_aspect=Camera3D.KEEP_HEIGHT
    view.add_child(cam)
    cam.current=true
    var reference:Node3D=Models.build("apc",0,true,14)
    var candidate:Node3D=Art.build(0,13)
    check(reference!=null and reference.get_meta(Bastion.FLAG,false)==true,"actual Bastion V25")
    check(candidate!=null and candidate.get_meta("m03_art_revision")=="1.10" and candidate.has_node("Buque/AcabadoNavalV16"),"actual M03 V1.10")
    if failures>0:
        if reference!=null:
            reference.free()
        if candidate!=null:
            candidate.free()
        view.free()
        quit(1)
        return
    view.add_child(reference)
    var result:Dictionary={"Bastion_V25":await capture(view,cam,reference,"bastion",folder)}
    reference.free()
    view.add_child(candidate)
    result["M03_V1.10"]=await capture(view,cam,candidate,"corvette",folder)
    for role in result:
        check(int(result[role].get("triangles",0))>0 and int(result[role].get("textured_meshes",0))>0 and int(result[role].get("roughness_mapped_meshes",0))>0,"physical mesh and PBR metrics "+role)
    var file:=FileAccess.open(folder+"/metrics.json",FileAccess.WRITE)
    check(file!=null,"metrics output")
    if file!=null:
        file.store_string(JSON.stringify(result,"  "))
        file.close()
    view.free()
    if failures==0:
        print("PASS M03 BASTION COMPARISON: six actual model rasters, common lighting and PBR metrics; artistic approval pending")
    quit(0 if failures==0 else 1)
