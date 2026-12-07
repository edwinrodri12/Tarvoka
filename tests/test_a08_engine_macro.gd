extends "res://tests/test_a08_exhaust_studio.gd"
# Explicit macro inspection only; no change to default camera or action controls.
func _run() -> void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path("res://build/qa/a08-engine-macro")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"capture directory")
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    var studio:=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    select_role(studio,"bomber")
    await process_frame
    studio.call("_a08_look","engines")
    check(studio.get("_a08_focus")!="engines","standard rejects macro")
    var base:Dictionary=mode_receipt(studio,"standard",13,0)
    check(studio.call("_a08_set_review_mode","exhaust")==true,"explicit exhaust mode")
    var camera:=studio.get("camera") as Camera3D
    var reports:Dictionary={}
    for layout in [Vector2i(1280,720),Vector2i(844,390)]:
        root.size=layout
        await process_frame
        await process_frame
        var suffix:String="desktop" if layout.x==1280 else "mobile"
        studio.call("_a08_look","rear")
        var rear_size:float=camera.size
        var rear_transform:Transform3D=camera.global_transform
        await capture(studio,folder+"/rear_"+suffix+".png")
        studio.call("_a08_look","engines")
        var macro:Dictionary=mode_receipt(studio,"exhaust",13,0)
        check(macro.get("focus")=="engines" and absf(float(macro.get("center_x_ratio",2.0)))<0.01 and absf(float(macro.get("center_y_ratio",2.0)))<0.01,"centered engine assemblies")
        check(camera.size<rear_size*0.8,"real magnification")
        check(macro["actions"]==base["actions"],"unchanged action controls")
        reports[suffix]={"full_size":rear_size,"macro_size":camera.size,"receipt":macro}
        await capture(studio,folder+"/macro_"+suffix+".png")
        studio.call("_a08_look","rear")
        check(camera.global_transform.is_equal_approx(rear_transform) and is_equal_approx(camera.size,rear_size),"exact full rear return")
        await capture(studio,folder+"/restored_"+suffix+".png")
        studio.call("_a08_look","engines")
        studio.call("_studio_run_animation","a08_lod8")
        check(studio.get("_a08_focus")=="rear","tactical fallback")
        mode_receipt(studio,"exhaust",8,0)
        studio.call("_studio_run_animation","a08_lod13")
        check(studio.get("_a08_focus")=="rear","no implicit macro restore")
        studio.call("_a08_look","engines")
        studio.call("_set_damage",1)
        check(studio.get("_a08_focus")=="rear","damage fallback")
        studio.call("_set_damage",0)
        studio.call("_a08_look","engines")
        studio.call("_a08_play","attack")
        check(studio.get("_a08_focus")=="rear","action fallback")
        studio.call("_a08_stop")
        studio.call("_a08_look","engines")
        studio.call("_a08_set_review_mode","cockpit")
        check(studio.get("_a08_focus")=="rear","prior mode fallback")
        studio.call("_a08_set_review_mode","exhaust")
    studio.call("_a08_look","engines")
    select_role(studio,"fighter")
    await process_frame
    check(studio.get("_a08_focus")=="general","role exit clears macro")
    select_role(studio,"bomber")
    await process_frame
    mode_receipt(studio,"standard",13,0)
    check(studio.get("_a08_focus")=="general","default reentry")
    var file:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify(reports,"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 ENGINE MACRO: six native frames, two adaptive layouts, exact rear restoration and safe fallbacks")
    quit(0 if failures==0 else 1)
