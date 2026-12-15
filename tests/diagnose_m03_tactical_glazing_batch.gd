extends SceneTree
# Isolated experiment: call the existing static batch helper on only five
# tactical glazing meshes. No changes to factory, gameplay, inspection or FX.
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const OUT:="res://build/qa/m03-tactical-glazing-batch/"
const SIZE:=Vector2i(1200,800)
const TARGETS:=["Ventana_-1","Ventana_0","Ventana_1","CristalLateral_-1","CristalLateral_1"]
var failures:int=0
var models:Array[Node3D]=[]
var hashes:Dictionary={}
var observations:Array[Dictionary]=[]

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M03 tactical glazing batch: "+label)

func capture(view:SubViewport,label:String)->Image:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    if image==null or image.is_empty() or image.get_size()!=SIZE:
        check(false,"actual fleet raster "+label)
        return Image.new()
    image.convert(Image.FORMAT_RGB8)
    check(image.save_png(OUT+label+".png")==OK,"save actual raster "+label)
    hashes[label+".png"]=FileAccess.get_sha256(OUT+label+".png")
    return image

func same(a:Image,b:Image)->bool:
    return not a.is_empty() and not b.is_empty() and a.get_size()==b.get_size() and a.get_data()==b.get_data()

func pose_all(phase:int)->void:
    for i in range(models.size()):
        var m:Node3D=models[i]
        check(Art.set_damage(m,i%4),"actual mixed damage")
        if phase==1:
            check(Art.pose(m,"move" if i%2==0 else "attack",0.23),"actual action pose")
            if i%3==0:
                check(Art.pose_impact(m,"explosive",0.32),"actual impact pose")
        elif phase==2:
            check(Art.set_damage(m,4,0.45) if i%5==0 else Art.set_damage(m,i%4),"actual mixed sinking")

func aim(camera:Camera3D,angle:int)->void:
    camera.position=Vector3(24,30,26) if angle==0 else Vector3(-16,28,26)
    camera.look_at(Vector3(8,0,8))

func draw_calls(view:SubViewport)->int:
    return view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)

func inventory(model:Node3D)->Dictionary:
    var triangles:int=0
    var meshes:int=0
    var retained:Dictionary={}
    for node in model.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        var path:String=str(model.get_path_to(part))
        if part.mesh==null:
            check(false,"missing mesh "+path)
            continue
        triangles+=int(part.mesh.get_faces().size()/3)
        meshes+=1
        if path=="Buque/LoteEstatico_0" or (path.begins_with("Buque/") and path.count("/")==1 and str(part.name) in TARGETS):
            continue
        retained[path]=[part.get_instance_id(),part.mesh.get_instance_id(),part.material_override.get_instance_id() if part.material_override!=null else 0,part.transform,part.visible]
    return {"triangles":triangles,"meshes":meshes,"retained":retained}

func batch(model:Node3D)->bool:
    var ship:Node3D=model.get_node("Buque")
    var before:Dictionary=inventory(model)
    var material:Material=null
    var source_triangles:int=0
    for name in TARGETS:
        var part:=ship.get_node_or_null(name) as MeshInstance3D
        if part==null or part.mesh==null:
            check(false,"missing authored glazing "+name)
            return false
        if material==null:
            material=part.material_override
        check(material==part.material_override and Art._batch_material(part)!=null,"exact eligible model-local glass")
        source_triangles+=int(part.mesh.get_faces().size()/3)
    check(Art.compact_tactical_glazing(model),"production candidate helper applies five source meshes")
    check(Art.compact_tactical_glazing(model),"idempotent repeat without additional batching")
    check(model.get_meta("m03_tactical_glazing_batched",false)==true,"candidate receipt")
    var merged:=ship.get_node_or_null("LoteEstatico_0") as MeshInstance3D
    if merged==null or merged.mesh==null:
        check(false,"actual combined glazing")
        return false
    var labels:Array=merged.get_meta("m03_static_batch_sources",[])
    check(labels.size()==TARGETS.size() and TARGETS.all(func(n):return n in labels),"exact source labels")
    check(merged.material_override==material and merged.transform==Transform3D.IDENTITY,"material and local transform")
    check(int(merged.mesh.get_faces().size()/3)==source_triangles,"glazing triangle count")
    for name in TARGETS:
        check(ship.get_node_or_null(name)==null,"source removed "+name)
    var after:Dictionary=inventory(model)
    check(after["triangles"]==before["triangles"] and after["meshes"]==int(before["meshes"])-4,"whole model triangle parity and mesh savings")
    check(after["retained"]==before["retained"],"all non-glazing identities, transforms and visibility unchanged")
    return true

func scope_controls()->void:
    var inspect:Node3D=Art.build(0,13)
    check(not Art.compact_tactical_glazing(inspect) and inspect.has_node("Buque/Ventana_0"),"inspection never batched")
    inspect.free()
    var ordinary:Node3D=Art.build(0,8)
    var ship:Node3D=ordinary.get_node("Buque")
    var unexpected:=Node3D.new()
    unexpected.name="Ventana_extra"
    ship.add_child(unexpected)
    check(not Art.compact_tactical_glazing(ordinary) and ordinary.has_node("Buque/Ventana_0"),"unexpected prefix fails closed before mutation")
    unexpected.free()
    var glass:MeshInstance3D=ordinary.get_node("Buque/Ventana_0")
    var original:Material=glass.material_override
    glass.material_override=original.duplicate() as Material
    check(not Art.compact_tactical_glazing(ordinary) and ordinary.has_node("Buque/Ventana_0"),"different material identity fails closed")
    glass.material_override=original
    check(Art.compact_tactical_glazing(ordinary),"valid ordinary model can be optimized")
    ordinary.free()
    var factory:Node3D=Art.build_tactical(0,6)
    check(factory.get_meta("m03_tactical_glazing_batched",false)==true and factory.has_node("Buque/LoteEstatico_0"),"actual dedicated tactical factory")
    factory.free()
    var inspect_fallback:Node3D=Art.build_tactical(0,13)
    check(not inspect_fallback.has_meta("m03_tactical_glazing_batched") and inspect_fallback.has_node("Buque/Ventana_0"),"factory cannot batch inspection")
    inspect_fallback.free()

func _run()->void:
    scope_controls()
    var path:String=ProjectSettings.globalize_path(OUT)
    check(DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)==OK,"output directory")
    var view:=SubViewport.new()
    view.size=SIZE
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var world:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#263a48")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#d6e5ef")
    env.ambient_light_energy=0.75
    world.environment=env
    view.add_child(world)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-52,-35,0)
    light.light_energy=1.2
    view.add_child(light)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=23
    view.add_child(camera)
    aim(camera,0)
    camera.current=true
    for i in range(36):
        var m:Node3D=Art.build(i%9-1,8 if i<8 else 6)
        check(m.get_meta("m03_art_revision")=="1.39","exact authored revision")
        m.position=Vector3((i%6)*3.0,0,int(i/6)*3.5)
        m.scale=Vector3.ONE*0.60
        view.add_child(m)
        models.append(m)
    var baseline:Array[Image]=[]
    for angle in range(2):
        aim(camera,angle)
        for phase in range(3):
            pose_all(phase)
            baseline.append(await capture(view,"baseline-%d-%d"%[angle,phase]))
            var calls:int=draw_calls(view)
            check(calls>0,"actual visible draw calls")
            observations.append({"angle":angle,"phase":phase,"before_draw_calls":calls})
    var stable:bool=true
    for angle in range(2):
        aim(camera,angle)
        for phase in range(3):
            pose_all(phase)
            var index:int=angle*3+phase
            var repeat:Image=await capture(view,"repeat-%d-%d"%[angle,phase])
            var exact:bool=same(baseline[index],repeat)
            observations[index]["repeat_exact"]=exact
            observations[index]["repeat_draw_calls"]=draw_calls(view)
            stable=stable and exact and int(observations[index]["before_draw_calls"])==draw_calls(view)
    pose_all(0)
    var start:int=Time.get_ticks_usec()
    var processed:int=0
    for m in models:
        if batch(m):
            processed+=1
    var batch_us:int=Time.get_ticks_usec()-start
    check(processed==36,"all tactical models processed")
    var parity:bool=true
    var reduction:bool=true
    for angle in range(2):
        aim(camera,angle)
        for phase in range(3):
            pose_all(phase)
            var index:int=angle*3+phase
            var now:Image=await capture(view,"batched-%d-%d"%[angle,phase])
            var exact:bool=same(baseline[index],now)
            var calls:int=draw_calls(view)
            observations[index]["batched_exact"]=exact
            observations[index]["batched_draw_calls"]=calls
            parity=parity and exact
            reduction=reduction and calls>0 and calls<int(observations[index]["before_draw_calls"])
    var result:Dictionary={"scope":"isolated existing static batch helper; actual software renderer draw calls, not physical Android FPS","revision":"1.39","models":36,"lod8":8,"lod6":28,
        "glazing_source_meshes":processed*5,"glazing_batches":processed,"mesh_instances_removed":processed*4,"batch_us_including_inventory_checks":batch_us,
        "control_stable":stable,"exact_raster_parity":parity,"draw_calls_reduced_all_cases":reduction,"candidate_pass":failures==0 and stable and parity and reduction,
        "cases":observations,"frames":hashes}
    var f:=FileAccess.open(OUT+"receipt.json",FileAccess.WRITE)
    check(f!=null,"report")
    if f!=null:
        f.store_string(JSON.stringify(result,"  "))
        f.close()
    print("M03_TACTICAL_GLAZING_BATCH ",JSON.stringify(result))
    if failures==0:
        print("PASS M03 tactical glazing diagnostic: 36 models, 18 frames, candidate verdict recorded separately")
    quit(0 if failures==0 else 1)
