extends "res://tests/diagnose_support_exact_instancing.gd"

# Measure the renderer, not a proxy based on node counts. Keep training
# outside the timed interval; retain original nodes and one group allocation.
# Desktop Mesa diagnostics only, not Android FPS or production integration.
const BENCH_OUT="res://build/qa/support-render-benchmark"
const STEPS: int=12
const WARMUP: int=4
var benchmark_records: Array[Dictionary]=[]

func renderer_sample() -> Dictionary:
    return {
        "visible_draw_calls":viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
        "visible_objects":viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_OBJECTS_IN_FRAME),
        "visible_primitives":viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
        "shadow_draw_calls":viewport.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
        "shadow_primitives":viewport.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)}

func frame_step(actors: Array[Dictionary],step: int) -> Dictionary:
    var begin: int=Time.get_ticks_usec()
    for item: Dictionary in actors:
        var model: Node3D=item["model"]
        var role: String=item["role"]
        var phase: float=float(step%4)/3.0
        var kind: String="move" if step%3==0 else str(item["action"]) if step%3==1 else "idle"
        check(Models.pose_model(role,model,kind,phase,Vector2i(0,-1)),"benchmark authored pose")
    var pose_us: int=Time.get_ticks_usec()-begin
    await process_frame
    await RenderingServer.frame_post_draw
    var result: Dictionary=renderer_sample()
    result["pose_us"]=pose_us
    result["elapsed_us"]=Time.get_ticks_usec()-begin
    return result

func measure_pass(label: String,actors: Array[Dictionary],mode: String,saved: int,setup_us: int) -> void:
    for item: Dictionary in actors:
        Models.restore_model_pose(item["role"],item["model"])
    for step in range(WARMUP):
        await frame_step(actors,step)
    var samples: Array[Dictionary]=[]
    for step in range(STEPS):
        var sample: Dictionary=await frame_step(actors,step)
        samples.append(sample)
    var image: Image=viewport.get_texture().get_image()
    check(image!=null and image.get_size()==Vector2i(960,720),"benchmark actual capture")
    var filename: String=label+"-"+mode+".png"
    if image!=null:
        check(image.save_png(BENCH_OUT.path_join(filename))==OK,"benchmark image saved")
    benchmark_records.append({"workload":label,"mode":mode,"actor_count":actors.size(),
        "saved_render_nodes":saved,"batch_setup_us":setup_us,"samples":samples,"image":filename})

func workload(label: String,roles: Array) -> void:
    var actors: Array[Dictionary]=[]
    var expected_saved: int=0
    var columns: int=mini(roles.size(),4)
    for i in range(roles.size()):
        var code: String=roles[i]
        var role: String="ew_mobile" if code=="G15" else "logistics_mobile"
        var action: String="jam" if code=="G15" else "resupply"
        var damage: String="damage" if code=="G15" else "hit"
        var model: Node3D=Models.build(role,i%8,true,8)
        check(model!=null,"benchmark actual factory "+code)
        if model==null:
            continue
        viewport.add_child(model)
        model.position=Vector3((float(i%columns)-float(columns-1)*0.5)*5.0,0.0,float(i/columns)*5.0)
        var initial: Dictionary=snapshot(model)
        var stable: Dictionary=persistent_candidate(model,code,i%8,role,action,damage,initial)
        check(not stable.is_empty(),"nonempty persistent candidate")
        var savings: int=persistent_records.back()["render_nodes_saved"]
        expected_saved+=savings
        actors.append({"model":model,"role":role,"action":action,"stable":stable,"initial":initial,"savings":savings})
    check(actors.size()==roles.size(),"all actors allocated")
    if actors.is_empty():
        return
    var center:=Vector3(0,1.0,2.5 if roles.size()>4 else 0.0)
    camera.size=6.5 if roles.size()==1 else 20.0 if roles.size()<=4 else 25.0
    camera.position=center+Vector3(-12,13,-16)
    camera.look_at(center)
    await measure_pass(label,actors,"baseline-a",0,0)
    var setup_start: int=Time.get_ticks_usec()
    var actual_saved: int=0
    for item: Dictionary in actors:
        var model: Node3D=item["model"]
        Models.restore_model_pose(item["role"],model)
        check(snapshot(model)==item["initial"],"same rig before batching")
        var result: Dictionary=experiment(model,item["stable"],true)
        check(result["source_triangles"]==result["instance_triangles"],"exact triangles")
        actual_saved+=result["hidden"].size()-result["instances"].size()
        item["batch"]=result
    var setup_us: int=Time.get_ticks_usec()-setup_start
    check(actual_saved==expected_saved and actual_saved>0,"batch accounting")
    await measure_pass(label,actors,"batched",actual_saved,setup_us)
    for item: Dictionary in actors:
        clear_experiment(item["batch"])
        Models.restore_model_pose(item["role"],item["model"])
        check(snapshot(item["model"])==item["initial"],"same rig restored")
    await measure_pass(label,actors,"baseline-b",0,0)
    for item: Dictionary in actors:
        item["model"].free()
    await process_frame

func _run() -> void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BENCH_OUT))==OK,"output")
    Engine.max_fps=0
    viewport=SubViewport.new()
    viewport.size=Vector2i(960,720)
    viewport.own_world_3d=true
    viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    var world:=WorldEnvironment.new()
    var environment:=Environment.new()
    environment.background_mode=Environment.BG_COLOR
    environment.background_color=Color("#25333e")
    environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color=Color("#c9d8e0")
    environment.ambient_light_energy=0.9
    world.environment=environment
    viewport.add_child(world)
    var sun:=DirectionalLight3D.new()
    sun.rotation_degrees=Vector3(-42,-28,0)
    sun.light_energy=2.1
    viewport.add_child(sun)
    camera=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.near=0.5
    camera.far=80.0
    viewport.add_child(camera)
    camera.current=true
    await workload("single-g15",["G15"])
    await workload("single-g16",["G16"])
    await workload("mixed-four",["G15","G16","G15","G16"])
    await workload("mixed-eight",["G15","G16","G15","G16","G15","G16","G15","G16"])
    check(benchmark_records.size()==12,"complete A-B-A benchmark")
    var file:=FileAccess.open(BENCH_OUT.path_join("benchmark.json"),FileAccess.WRITE)
    if file==null:
        quit(1)
        return
    file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"diagnosis_only":true,"failures":failures,"records":benchmark_records,
        "renderer_requested":"gl_compatibility","command_line":OS.get_cmdline_args(),"adapter":RenderingServer.get_video_adapter_name(),"api_version":RenderingServer.get_video_adapter_api_version(),
        "limits":["Desktop Mesa offscreen render; not device FPS or thermal/RAM performance.",
        "Pose training not timed; setup time reports only creation of batches, not a production implementation.",
        "Visible-pass counters may be unavailable on a renderer; zero counters never establish a reduction.",
        "Same scene, camera, original rig and fixed action sequence in A-B-A; frame wall time includes waiting."]},"  ")+"\n")
    file.close()
    viewport.free()
    if failures>0:
        quit(1)
        return
    print("PASS SUPPORT RENDER BENCHMARK: four workloads, 144 measured frames, 12 captures")
    quit(0)
