extends "res://tests/test_engineer_index_live_view.gd"

# Actual Battle3DMapView, drawing enabled during every optimization step.
# Compare exact raster bytes before and after from two fixed cameras.
const RASTER_OUT: String="res://build/qa/engineer-index-live-raster"
const SIZE: Vector2i=Vector2i(640,400)

func _camera_pose(view: Control,mode: String)->void:
    if mode=="map":
        view._look_at=Vector3(4.5*Battle.CELL,0,3.5*Battle.CELL)
        view._camera_size=22.0
        view._yaw=PI*0.25
    else:
        var actor: Node3D=view._scene.get_node("Unidad3D_G05-L0") as Node3D
        view._look_at=actor.position+Vector3(0,0.8,0)
        view._camera_size=5.0
        view._yaw=PI*0.25
    view._refresh_camera()

func _capture(view: Control,label: String)->PackedByteArray:
    await process_frame
    await RenderingServer.frame_post_draw
    await process_frame
    await RenderingServer.frame_post_draw
    var image: Image=view.preview.get_texture().get_image()
    if image==null or image.is_empty():
        check(false,"actual rendered frame "+label)
        return PackedByteArray()
    check(image.get_size()==SIZE,"actual viewport resolution "+label)
    image.convert(Image.FORMAT_RGBA8)
    check(image.save_png(RASTER_OUT+"/"+label+".png")==OK,"archive "+label)
    return image.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(RASTER_OUT))==OK,"raster directory")
    var view: Control=View.new()
    root.add_child(view)
    await process_frame
    view.set_engineer_index_enabled(false)
    var state: Dictionary=_live_state(4)
    # Keep four real positions on a dry staging area and clear weather.
    # Rest of the authentic map, terrain and production render are unchanged.
    for unit in state["units"]:
        var p: Vector2i=unit["pos"]
        state["terrain"][p.y][p.x]="plain"
    var saved: Dictionary=state.duplicate(true)
    check(view.open_from_state(state,"G05-L0",0,false),"open real render fixture")
    if view._scene==null:
        quit(1)
        return
    view.holder.stretch=false
    view.preview.size=SIZE
    view.preview.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    var before: Dictionary=_engineer_snapshots(view._scene)
    check(before.size()==4,"four actual detailed engineers")
    var baselines: Dictionary={}
    for mode in ["map","close"]:
        _camera_pose(view,mode)
        var a: PackedByteArray=await _capture(view,mode+"_baseline")
        var b: PackedByteArray=await _capture(view,mode+"_repeat")
        check(not a.is_empty() and a==b,"stable baseline "+mode)
        baselines[mode]=a
    # Keep the viewport drawing, with the same real scene and camera.
    view.set_engineer_index_enabled(true)
    check(view.engineer_index_receipt().get("pending",false),"actual controller scheduled")
    var frames: int=0
    var peak_frame_us: int=0
    var last: int=Time.get_ticks_usec()
    while bool(view.engineer_index_receipt().get("pending",false)) and frames<600:
        await process_frame
        var now: int=Time.get_ticks_usec()
        peak_frame_us=maxi(peak_frame_us,now-last)
        last=now
        frames+=1
        check(view.preview.render_target_update_mode==SubViewport.UPDATE_ALWAYS,"drawing remains active")
    var receipt: Dictionary=view.engineer_index_receipt()
    check(not bool(receipt.get("pending",true)) and int(receipt.get("installed",0))==4 and int(receipt.get("rejected",-1))==0,"all four actual drawn models installed")
    check(_engineer_snapshots(view._scene)==before,"real scene faces and materials unchanged")
    var rows: Array[Dictionary]=[]
    for mode in ["map","close"]:
        _camera_pose(view,mode)
        var a: PackedByteArray=await _capture(view,mode+"_indexed")
        var b: PackedByteArray=await _capture(view,mode+"_indexed_repeat")
        var exact: bool=not a.is_empty() and a==b and a==baselines[mode]
        check(exact,"actual tactical raster unchanged "+mode)
        rows.append({"mode":mode,"rgba_bytes":a.size(),"exact":exact})
    check(state==saved,"state remains read-only")
    view.close_view(false)
    await process_frame
    await process_frame
    check(view._engineer_index._session.is_empty(),"cache cleared after real rendered view")
    view.free()
    var file: FileAccess=FileAccess.open(RASTER_OUT+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"write live raster receipt")
    if file!=null:
        file.store_string(JSON.stringify({"schema":1,"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"views":rows,"controller":receipt,"frames":frames,"peak_host_frame_us":peak_frame_us,"rendering_active":true,"scope":"native software-rendered live tactical viewport; not Android FPS"},"  "))
        file.close()
    print("ENGINEER LIVE RASTER ",JSON.stringify({"views":rows,"controller":receipt,"frames":frames,"peak_host_frame_us":peak_frame_us}))
    if failures>0:
        quit(1)
    else:
        print("PASS ENGINEER INDEX LIVE RASTER: actual tactical map and close camera exact")
        quit(0)
