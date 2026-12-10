extends "res://tests/test_a08_six_finish_bastion_matrix.gd"
## Reuse exact fixed-lighting seven-angle native harness; no aesthetic score.
const FINAL_OUT:String="res://build/qa/a08-twelve-finish-matrix"
const FINAL_MODES:Array[String]=["standard","structural","cockpit","exhaust","neutral","wing","ventral","relief","aft","skin","dorsal","satin"]
const FINAL_BUDGETS:Array[Vector2i]=[Vector2i(83,3656),Vector2i(100,4132),Vector2i(106,4572),Vector2i(110,4820),Vector2i(110,4820),Vector2i(116,4988),Vector2i(120,5116),Vector2i(122,5372),Vector2i(124,5564),Vector2i(124,5564),Vector2i(128,5756),Vector2i(128,5756)]

func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path(FINAL_OUT)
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
    for index in range(FINAL_MODES.size()):
        var mode:String=FINAL_MODES[index]
        check(studio.call("_a08_set_review_mode",mode),"native selectable mode "+mode)
        model=studio.get("model_root") as Node3D
        model.rotation_degrees.y=0.0
        await process_frame
        if index==0:reference=_world_corners(model)
        var evidence:Dictionary=studio.call("_a08_entry_evidence")
        check(evidence.get("lod")==13 and evidence.get("stage")==0 and evidence.get("transparent")==0,"opaque intact native mode "+mode)
        check(evidence.get("visible_meshes")==FINAL_BUDGETS[index].x and evidence.get("triangles")==FINAL_BUDGETS[index].y,"exact native budget "+mode)
        result[mode]=await matrix_capture(studio,model,reference,mode,folder)
        if index>0:
            check(result[mode]["frames"]==result["standard"]["frames"],"exact standardized A08 camera "+mode)
    check(result.size()==13,"all thirteen actual models")
    var base:Dictionary=result["neutral"]["metrics"]
    var wing:Dictionary=result["wing"]["metrics"]
    check(wing["visible_meshes"]==base["visible_meshes"]+6 and wing["triangles"]==base["triangles"]+168,"exact wing geometry increment")
    check(wing["unique_texture_count"]==base["unique_texture_count"]+2 and wing["image_payload_bytes"]==base["image_payload_bytes"]+43688,"exact bounded texture increment")
    var dorsal:Dictionary=result["dorsal"]["metrics"]
    var satin:Dictionary=result["satin"]["metrics"]
    for key in ["visible_meshes","triangles","transparent_meshes","normal_mapped_meshes"]:
        check(satin[key]==dorsal[key],"zero satin geometry or opacity delta "+key)
    check(satin["unique_texture_count"]==dorsal["unique_texture_count"]+2 and satin["image_payload_bytes"]==dorsal["image_payload_bytes"]+174760,"exact bounded satin decoded texture increment")
    # Return the actual native selector to the unchanged standard role.
    studio.set_process(true)
    check(studio.call("_a08_set_review_mode","standard"),"standard mode restored")
    await process_frame
    studio.set_process(false)
    model=studio.get("model_root") as Node3D
    model.rotation_degrees.y=0.0
    await process_frame
    result["restored"]=await matrix_capture(studio,model,reference,"restored",folder)
    check(result["restored"]==result["standard"],"exact standard camera and resource metrics")
    var file:=FileAccess.open(folder+"/metrics.json",FileAccess.WRITE)
    check(file!=null,"matrix receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"angles":ANGLES,"modes":FINAL_MODES,"results":result,"failures":failures},"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 TWELVE FINISH BASTION MATRIX: 98 actual native frames, 14 model inventories including restoration, seven angles")
    quit(0 if failures==0 else 1)
