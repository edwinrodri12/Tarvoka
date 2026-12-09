extends "res://tests/test_a08_six_finish_bastion_matrix.gd"
## Compare nine actual finishes on the same native catalog actor. The last
## three are applied explicitly to the certified wing mode, not published modes.
const Ventral=preload("res://scripts/ui/A08VentralServiceReview.gd")
const Relief=preload("res://scripts/ui/A08VentralReliefReview.gd")
const Aft=preload("res://scripts/ui/A08AftVentralRailsReview.gd")
const NINE_OUT:String="res://build/qa/a08-nine-finish-matrix"
const NINE_MODES:Array[String]=["standard","structural","cockpit","exhaust","neutral","wing","ventral","relief","aft"]
const NINE_BUDGETS:Array[Vector2i]=[Vector2i(83,3656),Vector2i(100,4132),Vector2i(106,4572),Vector2i(110,4820),Vector2i(110,4820),Vector2i(116,4988),Vector2i(120,5116),Vector2i(122,5372),Vector2i(124,5564)]

func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path(NINE_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"comparison directory")
    var scene:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    var studio:=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    var result:Dictionary={}
    await select_catalog(studio,"apc")
    studio.set_process(false)
    var model:=studio.get("model_root") as Node3D
    check(model.has_meta(Bastion.FLAG),"actual Bastion V25")
    model.rotation_degrees.y=0.0
    result["bastion"]=await matrix_capture(studio,model,_world_corners(model),"bastion",folder)
    studio.set_process(true)
    await select_catalog(studio,"bomber")
    studio.set_process(false)
    var reference:=PackedVector3Array()
    for index in range(NINE_MODES.size()):
        var mode:String=NINE_MODES[index]
        var predecessor:String=mode if index<6 else "wing"
        check(studio.call("_a08_set_review_mode",predecessor),"native catalog predecessor "+mode)
        model=studio.get("model_root") as Node3D
        if index>=6:check(Ventral.apply(model),"actual ventral service plates")
        if index>=7:check(Relief.apply(model),"actual forward grilles")
        if index>=8:check(Aft.apply(model),"actual aft rails")
        model.rotation_degrees.y=0.0
        await process_frame
        if index==0:reference=_world_corners(model)
        var evidence:Dictionary=studio.call("_a08_entry_evidence")
        check(evidence.get("lod")==13 and evidence.get("stage")==0 and evidence.get("transparent")==0,"opaque intact native mode "+mode)
        check(evidence.get("visible_meshes")==NINE_BUDGETS[index].x and evidence.get("triangles")==NINE_BUDGETS[index].y,"exact native budget "+mode)
        result[mode]=await matrix_capture(studio,model,reference,mode,folder)
        if index>0:
            check(result[mode]["frames"]==result["standard"]["frames"],"exact standardized A08 camera "+mode)
    check(result.size()==10,"all ten actual models")
    var base:Dictionary=result["neutral"]["metrics"]
    var wing:Dictionary=result["wing"]["metrics"]
    check(wing["visible_meshes"]==base["visible_meshes"]+6 and wing["triangles"]==base["triangles"]+168,"exact wing geometry increment")
    check(wing["unique_texture_count"]==base["unique_texture_count"]+2 and wing["image_payload_bytes"]==base["image_payload_bytes"]+43688,"exact bounded texture increment")
    for index in range(6,NINE_MODES.size()):
        var previous:Dictionary=result[NINE_MODES[index-1]]["metrics"]
        var current:Dictionary=result[NINE_MODES[index]]["metrics"]
        check(current["visible_meshes"]==NINE_BUDGETS[index].x and current["triangles"]==NINE_BUDGETS[index].y,"exact visible geometry")
        check(current["unique_texture_count"]==previous["unique_texture_count"] and current["image_payload_bytes"]==previous["image_payload_bytes"],"no new textures in ventral geometry layers")
    # Return the actual native selector to the unchanged standard role.
    studio.set_process(true)
    check(studio.call("_a08_set_review_mode","standard"),"standard mode restored")
    await process_frame
    var file:=FileAccess.open(folder+"/metrics.json",FileAccess.WRITE)
    check(file!=null,"matrix receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"angles":ANGLES,"modes":NINE_MODES,"results":result,"failures":failures},"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 NINE FINISH BASTION MATRIX: 70 actual native frames, ten model inventories, seven angles, identical A08 camera")
    quit(0 if failures==0 else 1)
