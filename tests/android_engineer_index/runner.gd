extends Control

# CI-only Android acceptance scene, copied outside tests/ in runner.
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Context=preload("res://scripts/ui/G11BattleContextV25.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Identity=preload("res://scripts/ui/FactionIdentity.gd")
const Biomes=preload("res://scripts/ui/WinterBattleBiome.gd")
const Controller=preload("res://scripts/ui/InfantryEngineerBattleIndexController.gd")
const Review=preload("res://scripts/ui/InfantryEngineerLod8IndexReview.gd")
var view: Control
var failures: Array[String]=[]
var stage: String="boot"
var rows: Array[Dictionary]=[]

func _ready()->void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    call_deferred("_run")

func check(ok: bool,message: String)->void:
    if not ok:
        failures.append(stage+": "+message)
        push_error("ENGINEER_ANDROID_QA_CHECK: "+stage+" "+message)

func _state(count: int)->Dictionary:
    var state: Dictionary=Context.make_state(0,Biomes.TEMPERATE)
    var units: Array[Dictionary]=[]
    for i in range(count):
        var p:=Vector2i(3+i%4,3+i/4)
        state["terrain"][p.y][p.x]="plain"
        units.append(Roles.make_unit("G05-Q%d"%i,0,p,"engineer"))
    state["units"]=units
    state[Identity.STATE_FIELD]={"0":"alianza_norte","1":"pacto_escarlata"}
    return state

func _capture(label: String)->PackedByteArray:
    for i in range(3):
        await RenderingServer.frame_post_draw
    var image: Image=view.preview.get_texture().get_image()
    if image==null or image.is_empty():
        check(false,"empty actual Android viewport")
        return PackedByteArray()
    check(image.get_width()>=320 and image.get_height()>=180,"actual Android screenshot dimensions")
    image.convert(Image.FORMAT_RGBA8)
    check(image.save_png("user://"+label+".png")==OK,"save "+label)
    # A clear-color-only viewport can look perfectly equal across frames
    # when the driver's scene shaders failed. Do not certify such pixels.
    var samples: Dictionary={}
    for y in range(16):
        for x in range(16):
            var px: int=int(float(x+0.5)*image.get_width()/16.0)
            var py: int=int(float(y+0.5)*image.get_height()/16.0)
            samples[image.get_pixel(px,py).to_rgba32()]=true
    check(samples.size()>=8,"nonblank actual rendered viewport "+label)
    return image.get_data()

func _camera_close()->void:
    var actor: Node3D=view._scene.get_node_or_null("Unidad3D_G05-Q0") as Node3D
    if actor==null:
        check(false,"actual engineer missing")
        return
    view._look_at=actor.position+Vector3(0,0.8,0)
    view._camera_size=5.0
    view._yaw=PI*0.25
    view._refresh_camera()

func _measure()->Dictionary:
    var intervals: Array[int]=[]
    var last: int=Time.get_ticks_usec()
    var limit: int=600
    while bool(view.engineer_index_receipt().get("pending",false)) and intervals.size()<limit:
        await RenderingServer.frame_post_draw
        var now: int=Time.get_ticks_usec()
        intervals.append(now-last)
        last=now
        if intervals.size()%30==0:
            print("ENGINEER_ANDROID_QA_HEARTBEAT "+stage+" "+str(intervals.size()))
    check(not bool(view.engineer_index_receipt().get("pending",true)),"controller completes")
    check(not intervals.is_empty(),"real frame intervals recorded")
    intervals.sort()
    var result: Dictionary=view.engineer_index_receipt()
    if not intervals.is_empty():
        result["frames"]=intervals.size()
        result["frame_median_us"]=intervals[intervals.size()/2]
        result["frame_p95_us"]=intervals[clampi(ceili(intervals.size()*0.95)-1,0,intervals.size()-1)]
        result["frame_peak_us"]=intervals[-1]
    return result

func _cache_refs()->Dictionary:
    var refs: Dictionary={}
    for bucket in view._engineer_index._session["buckets"].values():
        for entry in bucket:
            var mesh: ArrayMesh=entry["mesh"] as ArrayMesh
            refs[mesh.get_instance_id()]=weakref(mesh)
    return refs

func _finish()->void:
    var report: Dictionary={"schema":1,"status":"PASS" if failures.is_empty() else "FAIL",
        "runtime_os":OS.get_name(),"android_feature":OS.has_feature("android"),
        "engine":Engine.get_version_info().get("string","unknown"),"physical_phone":false,
        "gpu_name":RenderingServer.get_video_adapter_name(),"gpu_vendor":RenderingServer.get_video_adapter_vendor(),
        "gpu_api":RenderingServer.get_video_adapter_api_version(),
        "rows":rows,"failures":failures,
        "scope":"actual x86_64 Android emulator with software GPU, not physical phone FPS"}
    var file: FileAccess=FileAccess.open("user://engineer_android_receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify(report,"  "))
        file.close()
    else:
        failures.append("receipt write failed")
    print("ENGINEER_ANDROID_QA_REPORT "+JSON.stringify(report))
    print("ENGINEER_ANDROID_QA_PASS" if failures.is_empty() else "ENGINEER_ANDROID_QA_FAIL")
    get_tree().quit(0 if failures.is_empty() else 1)

func _run()->void:
    check(OS.get_name()=="Android" and OS.has_feature("android"),"must run inside Android")
    if not failures.is_empty():
        _finish()
        return
    view=View.new()
    add_child(view)
    await get_tree().process_frame
    check(view._engineer_index_enabled,"Android defaults to enabled")
    stage="sparse"
    var sparse: Dictionary=_state(1)
    check(view.open_from_state(sparse,"G05-Q0",0,false),"open actual sparse map")
    if view._scene==null:
        _finish()
        return
    check(view.engineer_index_receipt().get("policy","")=="skip" and view._engineer_index._session.is_empty(),"sparse no retained cache")
    rows.append({"kind":"sparse","receipt":view.engineer_index_receipt()})
    stage="cold"
    # Capture real same-scene baseline, then enable the default Android path.
    view.set_engineer_index_enabled(false)
    var dense: Dictionary=_state(4)
    var saved: Dictionary=dense.duplicate(true)
    check(view.open_from_state(dense,"G05-Q0",0,false),"open actual dense map")
    if view._scene==null:
        _finish()
        return
    view.holder.stretch=false
    view.preview.size=Vector2i(640,400)
    _camera_close()
    var baseline: PackedByteArray=await _capture("engineer_android_baseline")
    var repeat: PackedByteArray=await _capture("engineer_android_baseline_repeat")
    check(not baseline.is_empty() and baseline==repeat,"stable Android baseline")
    if not failures.is_empty():
        _finish()
        return
    view.set_engineer_index_enabled(true)
    var cold: Dictionary=await _measure()
    check(cold.get("eligible",0)==4 and cold.get("installed",0)==4 and cold.get("rejected",-1)==0,"four actual Android actors installed")
    var indexed: PackedByteArray=await _capture("engineer_android_indexed")
    check(indexed==baseline,"exact Android viewport pixels")
    check(dense==saved,"state read-only")
    rows.append({"kind":"cold","receipt":cold,"exact_pixels":indexed==baseline})
    var refs: Dictionary=_cache_refs()
    stage="warm"
    # Hold only the view's process hook while building the new scene.
    # The retained cache must remain intact and the actual viewport must
    # keep drawing. Capture an unindexed control of THIS generation.
    view.set_process(false)
    check(view.open_from_state(dense,"G05-Q0",0,false),"actual warm map rebuild")
    _camera_close()
    var warm_baseline: PackedByteArray=await _capture("engineer_android_warm_baseline")
    var warm_repeat: PackedByteArray=await _capture("engineer_android_warm_baseline_repeat")
    var held: Dictionary=view.engineer_index_receipt()
    check(held.get("pending",false) and held.get("processed_slots",-1)==0 and held.get("installed",-1)==0,"unindexed warm control captured with retained cache")
    check(not warm_baseline.is_empty() and warm_baseline==warm_repeat,"stable warm generation baseline")
    view.set_process(true)
    var warm: Dictionary=await _measure()
    check(warm.get("installed",0)==4 and warm.get("misses",-1)==0 and warm.get("hits",0)>0,"warm actual Android cache")
    var warm_image: PackedByteArray=await _capture("engineer_android_warm")
    check(warm_image==warm_baseline,"exact warm Android pixels against same-generation unindexed control")
    rows.append({"kind":"warm","receipt":warm,"exact_pixels":warm_image==warm_baseline,
        "cross_generation_baseline_equal":warm_baseline==baseline,"unindexed_control_slots":held.get("processed_slots",-1)})
    stage="close"
    view.close_view(false)
    await get_tree().process_frame
    await get_tree().process_frame
    check(view._engineer_index._session.is_empty() and not view.engineer_index_receipt().get("pending",true),"close clears Android controller")
    var retained: int=0
    for ref in refs.values():
        if ref.get_ref()!=null:
            retained+=1
    check(retained==0,"indexed cache resources released")
    check(dense==saved,"close preserves state")
    rows.append({"kind":"close","retained_indexed":retained,"state_unchanged":dense==saved})
    _finish()
