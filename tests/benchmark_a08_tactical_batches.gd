extends SceneTree

# Actual BattleTerrain3D renderer on Godot 4.3 / Mesa GL Compatibility.
# This is a desktop Android rendering proxy, not a physical Android FPS test.
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const OUT="res://build/qa/a08-tactical-batches"
const DIMS=Vector2i(24,18)
const CASES=[
    {"id":"baseline","count":0,"damage":false,"fog":false},
    {"id":"healthy_1","count":1,"damage":false,"fog":false},
    {"id":"healthy_8","count":8,"damage":false,"fog":false},
    {"id":"healthy_16","count":16,"damage":false,"fog":false},
    {"id":"healthy_32","count":32,"damage":false,"fog":false},
    {"id":"damaged_16","count":16,"damage":true,"fog":false},
    {"id":"fog_8","count":8,"damage":false,"fog":true}
]
const SAMPLES=7
var viewport:SubViewport
var camera:Camera3D
var failures:int=0

func _initialize() -> void:
    preload("res://tests/reduced_models.gd").units()
    call_deferred("_run")

func check(ok:bool,label:String) -> void:
    if not ok:
        failures+=1
        push_error("A08 fleet: "+label)

func _setup() -> void:
    viewport=SubViewport.new()
    viewport.size=Vector2i(960,540)
    viewport.own_world_3d=true
    viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(),true)
    var world:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#263d4b")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#dbe8eb")
    env.ambient_light_energy=0.60
    world.environment=env
    viewport.add_child(world)
    var sun:=DirectionalLight3D.new()
    sun.rotation_degrees=Vector3(-52,-32,0)
    sun.light_energy=1.15
    sun.shadow_enabled=false
    viewport.add_child(sun)
    camera=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.near=0.1
    camera.far=260.0
    camera.size=62.0
    viewport.add_child(camera)
    var target:Vector3=Terrain.world_at(Vector2i(11,8))
    camera.position=target+Vector3(28,49,31)
    camera.look_at(target)
    camera.current=true

func _fixture(spec:Dictionary) -> Dictionary:
    var tiles:Array=[]
    for y in range(DIMS.y):
        var row:Array=[]
        for x in range(DIMS.x):
            row.append("plain")
        tiles.append(row)
    var units:Array=[
        Roles.make_unit("friend_line",0,Vector2i(0,0),"line"),
        Roles.make_unit("enemy_line",1,Vector2i(23,17),"line")
    ]
    for i in range(int(spec["count"])):
        var tile:=Vector2i(1+i%8,1+int(i/8))
        var unit:Dictionary=Roles.make_unit("fleet_%02d"%i,0,tile,"bomber")
        if bool(spec["damage"]):
            unit["hp"]=4
        units.append(unit)
    if bool(spec["fog"]):
        units.append(Roles.make_unit("hidden_bomber",1,Vector2i(22,17),"bomber"))
    return Session.start(units,tiles,0,bool(spec["fog"]),false,false,false,false)

func _sample() -> Dictionary:
    var draws:Array[int]=[]
    var objects:Array[int]=[]
    var primitives:Array[int]=[]
    var cpu:Array[float]=[]
    var gpu:Array[float]=[]
    for warm in range(3):
        await RenderingServer.frame_post_draw
    var rid:RID=viewport.get_viewport_rid()
    for i in range(SAMPLES):
        await RenderingServer.frame_post_draw
        draws.append(RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
        objects.append(RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME))
        primitives.append(RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
        cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
        gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
    draws.sort()
    objects.sort()
    primitives.sort()
    cpu.sort()
    gpu.sort()
    var mid:int=int(SAMPLES/2)
    return {"draw_calls_median":draws[mid],"objects_median":objects[mid],
        "render_primitives_median":primitives[mid],
        "render_cpu_median_ms":snappedf(cpu[mid],0.001),
        "render_gpu_median_ms":snappedf(gpu[mid],0.001),
        "render_counters_available":draws.back()>0,
        "cpu_measurement_available":cpu.back()>0.0,
        "gpu_measurement_available":gpu.back()>0.0,
        "draw_samples":draws,"cpu_samples_ms":cpu,"gpu_samples_ms":gpu}

func _mesh_stats(scene:Node3D,spec:Dictionary) -> Dictionary:
    var total:int=0
    var lod8:int=0
    var lod6:int=0
    var instances:int=0
    var visible_instances:int=0
    var visible_surfaces:int=0
    var triangles:int=0
    var resources:Dictionary={}
    var visible_resources:Dictionary={}
    var damaged:int=0
    var colors:Dictionary={}
    for child in scene.get_children():
        if not child is Node3D or not Art.has_model(child):
            continue
        var model:Node3D=child as Node3D
        total+=1
        var lod:int=int(model.get_meta("a08_lod",0))
        lod8+=1 if lod==8 else 0
        lod6+=1 if lod==6 else 0
        damaged+=1 if Art.stage(model)==2 else 0
        var paint:=model.get_meta("a08_enamel") as StandardMaterial3D
        check(paint!=null,"model owns faction material")
        if paint!=null:
            colors[paint.get_instance_id()]=true
        for item in model.find_children("*","MeshInstance3D",true,false):
            var mesh:=item as MeshInstance3D
            if mesh.mesh==null:
                check(false,"mesh is present")
                continue
            instances+=1
            var mesh_id:int=mesh.mesh.get_instance_id()
            resources[mesh_id]=true
            if mesh.is_visible_in_tree():
                visible_instances+=1
                visible_surfaces+=mesh.mesh.get_surface_count()
                triangles+=int(mesh.mesh.get_faces().size()/3.0)
                visible_resources[mesh_id]=true
    var expected:int=int(spec["count"])
    check(total==expected,"public bomber count "+str(spec["id"]))
    check(lod8==mini(expected,Terrain.MAX_DETAILED_UNITS),"eight detailed slots")
    check(lod6==maxi(0,expected-Terrain.MAX_DETAILED_UNITS),"fallback still native bomber")
    check(colors.size()==total,"independent faction materials")
    check(damaged==(expected if bool(spec["damage"]) else 0),"HP to D2")
    var stats:Dictionary=scene.get_meta("render_stats",{})
    var units:Dictionary=stats.get("units",{})
    check(int(units.get("bomber_visible",-1))==total and int(units.get("bomber_lod8",-1))==lod8,"renderer telemetry")
    check(Art.cached_lofts()<=Art.MAX_SHARED_LOFTS,"bounded geometry cache")
    return {"native_bombers":total,"lod8":lod8,"lod6":lod6,"mesh_instances":instances,
        "visible_mesh_instances":visible_instances,"visible_surfaces":visible_surfaces,
        "visible_triangles":triangles,"unique_mesh_resources":resources.size(),
        "unique_visible_mesh_resources":visible_resources.size(),"cached_lofts":Art.cached_lofts(),
        "independent_paints":colors.size(),"damaged":damaged}

func _case(spec:Dictionary) -> Dictionary:
    var state:Dictionary=_fixture(spec)
    var before:Dictionary=state.duplicate(true)
    var begin:int=Time.get_ticks_usec()
    var scene:Node3D=Terrain.build(state,"",0)
    var elapsed:float=float(Time.get_ticks_usec()-begin)/1000.0
    check(scene!=null,"actual battle scene")
    if scene==null:
        return {"id":spec["id"],"error":"missing_scene"}
    viewport.add_child(scene)
    await process_frame
    var driver:Node=scene.get_node_or_null("A08_AccionesBatalla")
    var count:int=int(spec["count"])
    check((driver!=null)==(count>0),"controller only when public bomber exists")
    if driver!=null:
        check(driver.is_processing()==bool(spec["damage"]),"healthy idle driver sleeps / damaged driver active")
    if bool(spec["fog"]):
        check(scene.get_node_or_null("Unidad3D_hidden_bomber")==null,"fog hides enemy bomber")
        var counters:Dictionary=scene.get_meta("render_stats",{})
        var public_units:Dictionary=counters.get("units",{})
        check(int(public_units.get("hidden_enemies",0))>=1,"fog hidden enemy telemetry")
    # Freeze ambient phase only after testing actual driver activation.
    # Compare the same scene and camera before/after batching.
    if driver!=null:
        driver.set_process(false)
    # Actual production Terrain.build already batches; restore original
    # visibility in this test ONLY to obtain a paired baseline.
    var saved:int=0
    for child in scene.get_children():
        if child is Node3D and Art.has_model(child):
            check(child.has_meta("a08_static_batches"),"renderer activates tactical batching")
            saved+=int(child.get_meta("a08_static_batches",0))
            check(Art.batch_tactical(child)==0,"idempotent tactical batching")
            _show_batches(child,false)
    var metrics:Dictionary=_mesh_stats(scene,spec)
    metrics.merge(await _sample(),true)
    metrics["id"]=str(spec["id"])
    metrics["build_cpu_ms"]=snappedf(elapsed,0.001)
    metrics["fog"]=bool(spec["fog"])
    metrics["game_state_unchanged"]=state==before
    check(state==before,"rendering never edits gameplay state")
    var image:Image=viewport.get_texture().get_image()
    check(image!=null and not image.is_empty(),"native framebuffer")
    if image!=null and not image.is_empty():
        check(image.get_size()==viewport.size,"framebuffer dimensions")
        check(image.save_png(OUT+"/"+str(spec["id"])+".png")==OK,"capture")
    for child in scene.get_children():
        if child is Node3D and Art.has_model(child):
            _show_batches(child,true)
    var optimized:Dictionary=_mesh_stats(scene,spec)
    optimized.merge(await _sample(),true)
    var after:Image=viewport.get_texture().get_image()
    check(after!=null and not after.is_empty(),"optimized framebuffer")
    if after!=null and not after.is_empty():
        check(after.save_png(OUT+"/"+str(spec["id"])+"_batched.png")==OK,"optimized capture")
    check(optimized["visible_triangles"]==metrics["visible_triangles"],"preserve visible source triangles")
    check(optimized["visible_surfaces"]==metrics["visible_surfaces"]-saved,"actual surface reduction")
    if count>0:
        check(saved>=count*12,"at least twelve draws saved per aircraft")
        check(int(optimized["draw_calls_median"])<int(metrics["draw_calls_median"]),"renderer draw count declines")
        if count>=8:
            check(float(optimized["draw_calls_median"])/float(metrics["draw_calls_median"])<0.70,"at least 30 percent total draw reduction at density")
    var difference:float=_image_difference(image,after)
    check(difference>=0.0 and difference<=0.002,"fleet image equivalence "+str(spec["id"]))
    metrics["batched"]=optimized
    metrics["saved_surfaces"]=saved
    metrics["changed_pixel_fraction"]=difference
    viewport.remove_child(scene)
    scene.free()
    await process_frame
    print("A08 BATCH CASE: "+JSON.stringify(metrics))
    return metrics


func _show_batches(model:Node3D,enabled:bool) -> void:
    for item in model.find_children("*","MeshInstance3D",true,false):
        var mesh:=item as MeshInstance3D
        if mesh.has_meta("a08_static_batch"):
            mesh.visible=enabled
        elif mesh.has_meta("a08_static_batch_source"):
            mesh.visible=not enabled

func _image_difference(a:Image,b:Image) -> float:
    if a==null or b==null or a.is_empty() or b.is_empty() or a.get_size()!=b.get_size():
        return -1.0
    a.convert(Image.FORMAT_RGBA8)
    b.convert(Image.FORMAT_RGBA8)
    var x:PackedByteArray=a.get_data()
    var y:PackedByteArray=b.get_data()
    var changed:int=0
    for i in range(0,x.size(),4):
        if absi(int(x[i])-int(y[i]))>12 or absi(int(x[i+1])-int(y[i+1]))>12 or absi(int(x[i+2])-int(y[i+2]))>12:
            changed+=1
    return float(changed)/float(x.size()/4)

func _capture_pose(model:Node3D,action:String,phase:float,damage:int,path:String) -> Image:
    viewport.add_child(model)
    check(Art.pose(model,action,phase,damage),"pose "+action)
    await process_frame
    await RenderingServer.frame_post_draw
    await RenderingServer.frame_post_draw
    var img:Image=viewport.get_texture().get_image()
    check(img!=null and not img.is_empty() and img.save_png(path)==OK,"close render "+path)
    viewport.remove_child(model)
    return img

func _pose_equivalence() -> Array:
    var old_transform:Transform3D=camera.transform
    var old_size:float=camera.size
    var a:Node3D=Art.build(0,8)
    var b:Node3D=Art.build(0,8)
    viewport.add_child(b)
    check(Art.batch_tactical(b)>0,"LOD8 batch")
    var studio:Node3D=Art.build(2,13)
    check(Art.batch_tactical(studio)==0 and not studio.has_meta("a08_static_batches"),"LOD13 studio intact")
    studio.free()
    viewport.remove_child(b)
    check(Art.repaint(a,5) and Art.repaint(b,5),"faction repaint after batching")
    var poses:Array=[
        ["idle",0.0,0],["idle",0.35,1],["idle",0.35,2],["idle",0.35,3],
        ["idle",0.35,4],["move",0.25,0],["attack",0.5,0],["impact",0.3,1],["destroy",0.65,4]]
    var evidence:Array=[]
    camera.size=4.7
    for i in range(poses.size()):
        var p:Array=poses[i]
        camera.position=Vector3(3.4,-3.0,-4.5) if p[0]=="attack" else Vector3(4.4,4.6,5.0)
        camera.look_at(Vector3.ZERO)
        var before:Image=await _capture_pose(a,p[0],p[1],p[2],OUT+"/pose_%d.png"%i)
        var after:Image=await _capture_pose(b,p[0],p[1],p[2],OUT+"/pose_%d_batched.png"%i)
        var difference:float=_image_difference(before,after)
        check(difference>=0.0 and difference<=0.004,"close pose equivalence %d"%i)
        evidence.append({"action":p[0],"phase":p[1],"damage":p[2],"changed_pixel_fraction":difference})
    a.free()
    b.free()
    camera.transform=old_transform
    camera.size=old_size
    check(Art.cached_batches()<=Art.MAX_BATCHES,"bounded batch geometry cache")
    return evidence

func _run() -> void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output directory")
    _setup()
    var rows:Array=[]
    for spec in CASES:
        rows.append(await _case(spec))
    var baseline:Dictionary=rows[0]
    for row in rows:
        if not bool(row.get("fog",false)) and bool(row.get("render_counters_available",false)) and bool(baseline.get("render_counters_available",false)):
            row["draw_calls_delta_vs_baseline"]=int(row["draw_calls_median"])-int(baseline["draw_calls_median"])
    var poses:Array=await _pose_equivalence()
    var receipt:Dictionary={"model_revision":Art.REVISION,"experiment":"production tactical path; paired visibility baseline","pose_comparisons":poses,"cached_batches":Art.cached_batches(),"engine":Engine.get_version_info(),"hardware":"Linux Mesa GL Compatibility proxy","android_device_tested":false,"actual_device_fps":null,"resolution":"960x540","samples_per_case":SAMPLES,"same_battle_map":"24x18 plain","cases":rows,"failures":failures}
    var file:=FileAccess.open(OUT+"/manifest.json",FileAccess.WRITE)
    check(file!=null,"manifest output")
    if file!=null:
        file.store_string(JSON.stringify(receipt,"  "))
        file.close()
    viewport.queue_free()
    if failures==0:
        print("PASS A08 TACTICAL BATCH PROXY: fleet draw reduction and nine pose comparisons")
    quit(0 if failures==0 else 1)
