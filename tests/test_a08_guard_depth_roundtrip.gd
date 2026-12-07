extends "res://tests/test_a08_neutral_panel_studio.gd"
const JointHead=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const JointLower=preload("res://scripts/ui/InfantryGuardLowerBodyReview.gd")
const JointShell=preload("res://scripts/ui/InfantryGuardShellComparison.gd")
const JOINT_OUT:String="res://build/qa/a08-guard-depth-roundtrip"

func _run()->void:
    root.size=Vector2i(1280,720)
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(JOINT_OUT))==OK,"joint output")
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    var studio:=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    var camera:=studio.get("camera") as Camera3D
    var view:=studio.get("preview") as SubViewport
    var reports:Array=[]
    var retired:Array[WeakRef]=[]
    for faction in range(8):
        root.size=Vector2i(1280,720) if faction<4 else Vector2i(844,390)
        await process_frame
        await process_frame
        select_role(studio,"line")
        await process_frame
        studio.call("_on_faction",faction)
        check(studio.call("_studio_apply_guard_entry","proteccion"),"actual Guard protected entry")
        var guard:=studio.get("model_root") as Node3D
        var clip:=Vector2(camera.near,camera.far)
        check(clip!=Vector2(0.5,24.0),"shared Guard retains ordinary depth")
        studio.call("_guard_head_comparison_button")
        check(JointHead.active(guard),"curved Guard head active")
        studio.call("_guard_lower_body_button")
        check(guard.has_meta(JointLower.FLAG),"Guard lower body active")
        studio.call("_guard_face_focus_select",true)
        check(studio.get("_guard_face_focus")==true and studio.get("model_root")==guard,"Guard facial camera active on live rig")
        check(Vector2(camera.near,camera.far)==clip,"Guard focus leaves depth unchanged")
        var face_transform:Transform3D=camera.global_transform
        var face_size:float=camera.size
        for enabled in [true,false,true]:
            studio.call("_guard_shell_comparison_button")
            check(JointShell.active(guard)==enabled,"independent shell/neck comparison")
            check(JointHead.active(guard) and guard.has_meta(JointLower.FLAG),"older comparisons retained")
            check(studio.get("model_root")==guard and camera.global_transform==face_transform and camera.size==face_size and Vector2(camera.near,camera.far)==clip,"shell keeps live camera and actor")
        retired.append(weakref(guard))
        select_role(studio,"bomber")
        await process_frame
        check(studio.get("_guard_face_focus")==false and studio.call("_guard_entry_evidence").is_empty(),"Guard focus and receipt isolated")
        check(Vector2(camera.near,camera.far)==Vector2(0.5,24.0),"A08 owns precise depth")
        check(studio.call("_a08_set_review_mode","neutral"),"fifth finish active")
        var neutral:=neutral_receipt(studio,13,0)
        var bomber:=studio.get("model_root") as Node3D
        check(not JointHead.active(bomber) and not bomber.has_meta(JointLower.FLAG) and not JointShell.active(bomber),"no Guard options on A08")
        check(int(bomber.get_meta("a08_faction",-99))==faction,"A08 exact faction")
        check(neutral.get("triangles")==4820,"native neutral geometry")
        for focus in ["front","rear","left","right","top","bottom","general"]:
            studio.call("_a08_look",focus)
            check_clip_geometry(studio)
        for stage in [1,2,3,4,0]:
            studio.call("_studio_run_animation","damage_%d"%stage)
            neutral_receipt(studio,13,stage)
        check(studio.call("_a08_set_review_mode","exhaust"),"return to exhaust")
        studio.call("_a08_look","engines")
        check(studio.get("_a08_focus")=="engines","engine camera active")
        check_clip_geometry(studio)
        retired.append(weakref(studio.get("model_root")))
        select_role(studio,"line")
        await process_frame
        await process_frame
        check(Vector2(camera.near,camera.far)==clip,"exact original Guard clipping restored after A08")
        check(studio.get("camera")==camera and studio.get("preview")==view,"one shared camera and viewport")
        check(not studio.get("_a08_camera_owned") and not studio.get("_a08_neutral_requested") and studio.call("_a08_entry_evidence").is_empty(),"A08 state released")
        var ordinary:=studio.get("model_root") as Node3D
        check(not JointHead.active(ordinary) and not ordinary.has_meta(JointLower.FLAG) and not JointShell.active(ordinary) and not studio.get("_guard_face_focus"),"ordinary Guard restored")
        check(studio.call("_studio_apply_guard_entry","proteccion"),"Guard protected mode still selectable")
        studio.call("_guard_face_focus_select",true)
        check(studio.get("_guard_face_focus")==true,"Guard focus still works")
        studio.call("_guard_face_focus_select",false)
        check(studio.get("_guard_face_focus")==false and Vector2(camera.near,camera.far)==clip,"Guard body restoration")
        reports.append({"faction":faction,"layout":str(root.size),"clip":[clip.x,clip.y],"roundtrip":true,"shell_toggles":3})
    await process_frame
    await process_frame
    var retained:int=0
    for ref in retired:
        if ref.get_ref()!=null:retained+=1
    check(retired.size()==16 and retained==0,"all retired Guard and A08 roots released")
    var file:=FileAccess.open(JOINT_OUT+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"joint receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"reports":reports,"retired":retired.size(),"retained":retained,"failures":failures},"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 GUARD DEPTH ROUNDTRIP: eight factions, two layouts, three Guard comparisons, five damage states and 16 released roots")
    quit(0 if failures==0 else 1)
