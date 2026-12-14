extends "res://tests/test_guard_integral_finish.gd"

const FRAME_OUT="res://build/qa/guard-entry-framing"

func _frame(view:SubViewport,label:String)->PackedByteArray:
    for i in range(3):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(FRAME_OUT+"/"+label+".png")==OK,"actual entry frame "+label)
    return im.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FRAME_OUT))==OK,"output")
    root.size=Vector2i(1280,720)
    var scene:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:quit(1);return
    var studio:Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    var rows:Array[Dictionary]=[]
    for size in [Vector2i(1280,720),Vector2i(844,390)]:
        root.size=size
        studio.call("_display_role","line")
        await process_frame
        await process_frame
        var actor:Node3D=studio.model_root
        var view:SubViewport=studio.preview
        var camera:Camera3D=studio.camera
        var label:String="%dx%d"%[size.x,size.y]
        check(studio.call("_studio_apply_guard_entry","acabado-integral"),"manual integral")
        var initial:Dictionary=state(actor)
        var initial_yaw:float=actor.rotation_degrees.y
        var before:PackedByteArray=await _frame(view,label+"_before")
        check(studio.call("_studio_apply_guard_launch_entry","acabado-integral"),"explicit integral launch")
        var entry:Dictionary=studio.call("_guard_entry_evidence")
        var dot:float=entry.get("front_facing_dot",-2.0)
        check(dot>=.78 and dot<=.98,"front three-quarter projection")
        check(studio.model_root==actor and studio.preview==view and studio.camera==camera and state(actor)==initial,"only pose changes")
        var yaw:float=actor.rotation_degrees.y
        var pose:Transform3D=camera.global_transform
        var frame_size:float=camera.size
        var after:PackedByteArray=await _frame(view,label+"_front")
        check(not before.is_empty() and not after.is_empty() and before!=after and not is_equal_approx(yaw,initial_yaw),"visible angle change")
        check(studio.call("_studio_apply_guard_entry","acabado-integral") and state(actor)==initial and is_equal_approx(yaw,actor.rotation_degrees.y) and pose.is_equal_approx(camera.global_transform) and is_equal_approx(frame_size,camera.size),"manual reentry never rotates")
        var framing:Dictionary=entry.get("framing",{})
        check(framing.get("width_ratio",2.0)<1.0 and framing.get("height_ratio",2.0)<1.0,"framed within viewport")
        rows.append({"layout":label,"front_facing_dot":dot,"yaw":yaw,"width_ratio":framing.get("width_ratio"),"height_ratio":framing.get("height_ratio")})
        initial={}
    var file:FileAccess=FileAccess.open(FRAME_OUT+"/receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"failures":failures},"  "))
        file.close()
    else:check(false,"receipt")
    studio.free()
    if failures==0:print("PASS GUARD INTEGRAL ENTRY FRAMING")
    quit(0 if failures==0 else 1)
