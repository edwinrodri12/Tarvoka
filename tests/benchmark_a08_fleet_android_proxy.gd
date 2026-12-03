extends SceneTree

# Actual BattleTerrain3D renderer on Godot 4.3 / Mesa GL Compatibility.
# This is a desktop Android rendering proxy, not a physical Android FPS test.
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const OUT="res://build/qa/a08-fleet"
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
    viewport.remove_child(scene)
    scene.free()
    await process_frame
    print("A08 FLEET CASE: "+JSON.stringify(metrics))
    return metrics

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
    var receipt:Dictionary={"model_revision":Art.REVISION,"engine":Engine.get_version_info(),"hardware":"Linux Mesa GL Compatibility proxy","android_device_tested":false,"actual_device_fps":null,"resolution":"960x540","samples_per_case":SAMPLES,"same_battle_map":"24x18 plain","cases":rows,"failures":failures}
    var file:=FileAccess.open(OUT+"/manifest.json",FileAccess.WRITE)
    check(file!=null,"manifest output")
    if file!=null:
        file.store_string(JSON.stringify(receipt,"  "))
        file.close()
    viewport.queue_free()
    if failures==0:
        print("PASS A08 FLEET ANDROID PROXY: native 0/1/8/16/32 fleet, damaged/fog cases, bounded LOD, no gameplay mutations")
    quit(0 if failures==0 else 1)
