extends SceneTree
const Integral=preload("res://scripts/ui/InfantryGuardIntegralReview.gd")
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("FAIL GUARD CAMERA: "+label)
func shot(view:SubViewport,name:String)->void:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    check(im!=null and not im.is_empty(),"valid framebuffer "+name)
    if im!=null and not im.is_empty():
        check(im.save_png("res://build/qa/guard-integral-camera/"+name+".png")==OK,"save "+name)
func _run()->void:
    root.size=Vector2i(1280,720)
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/qa/guard-integral-camera"))
    var host:Control=load("res://scenes/UnitArtStudioWeb.tscn").instantiate()
    root.add_child(host)
    await process_frame
    host.call("_studio_jump_category",0)
    host.call("_studio_select_tab",1)
    host.call("_display_role","line")
    var view:SubViewport=host.get("preview")
    var camera:Camera3D=host.get("camera")
    var button:Button=host.get("_guard_integral_recovery_button")
    for faction in range(8):
        host.call("_on_faction",faction)
        check(host.call("_guard_grip_compare",true,true,true,true,true,true),"base")
        await process_frame
        button.pressed.emit()
        var actor:Node3D=host.get("model_root")
        var evidence:Dictionary=Integral.evidence(actor)
        check(not evidence.is_empty(),"integral resources")
        var old_pose:Transform3D=camera.global_transform
        var old_size:float=camera.size
        var old_zoom:float=host.get("_zoom")
        host.call("_guard_integral_view_set","body")
        check(host.get("_guard_integral_view_owned") and host.get("model_root")==actor,"body camera owned")
        var body_size:float=camera.size
        var body:Dictionary=host.call("_guard_framing_evidence")
        check(body.get("height_ratio",0.0)>0.48 and absf(body.get("center_y_ratio",1.0))+body.get("height_ratio",1.0)*0.5<0.5,"centered readable body")
        await shot(view,"f%d-body"%faction)
        host.call("_infantry_review_focus",true)
        check(host.get("model_root")==actor and host.get("infantry_review_lod")==8 and Integral.evidence(actor)==evidence,"real helmet same actor and resources")
        check(camera.size<body_size*0.75,"head magnified")
        var close:Dictionary=host.call("_guard_framing_evidence")
        check(close.get("height_ratio",0.0)>0.30 and absf(close.get("center_y_ratio",1.0))+close.get("height_ratio",1.0)*0.5<0.5,"head visible and centered")
        await shot(view,"f%d-head"%faction)
        host.call("_infantry_review_focus",false)
        check(host.get("model_root")==actor and Integral.evidence(actor)==evidence,"body restored without rebuild")
        host.call("_guard_integral_view_release")
        check(camera.global_transform.is_equal_approx(old_pose) and is_equal_approx(camera.size,old_size) and is_equal_approx(float(host.get("_zoom")),old_zoom),"original camera restored")
        button.pressed.emit()
        check(not actor.has_meta(Integral.FLAG),"integral restore")
    host.free()
    await process_frame
    if failures==0:print("PASS GUARD CAMERA: 8 body and 8 head frames, same LOD8 resources, reversible camera")
    quit(int(failures>0))
