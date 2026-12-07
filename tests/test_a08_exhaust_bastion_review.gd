extends "res://tests/test_a08_accumulated_bastion_review.gd"
# Actual catalog comparison with all opt-in stages, never an art score.
const Exhaust=preload("res://scripts/ui/A08ExhaustInspectionReview.gd")

func candidate(studio:Control,parent:Node,placement:Transform3D,lod:int,mode:String,folder:String,tag:String) -> Dictionary:
    var structural:bool=mode!="standard"
    var cockpit:bool=mode in ["cockpit","exhaust"]
    var exhaust:bool=mode=="exhaust"
    var model:=Art.build(0,lod,true,true,true,true,structural,structural,structural,structural,structural,cockpit,exhaust)
    parent.add_child(model)
    model.transform=placement
    check(model.has_meta(Finish.STRUCTURE_FLAG)==(structural and lod==13),"structural identity "+tag)
    check(model.has_meta(Finish.COCKPIT_FLAG)==(cockpit and lod==13),"cockpit identity "+tag)
    check(model.has_meta(Exhaust.FLAG)==(exhaust and lod==13),"exhaust identity "+tag)
    await process_frame
    await _capture(studio,model,tag,folder)
    var metrics:Dictionary=_material_metrics(model)
    if lod<13: metrics["tactical_state_sha256"]=_tactical_signature(model)
    model.free()
    await process_frame
    return metrics

func _run() -> void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path("res://build/qa/a08-exhaust-bastion")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"directory")
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    var studio:=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    var roles:=studio.get("role_picker") as OptionButton
    var factions:=studio.get("faction_picker") as OptionButton
    var damage:=studio.get("damage_picker") as OptionButton
    var result:Dictionary={}
    for role in ["apc","bomber"]:
        var index:int=Models.ROLES.find(role)
        check(index>=0 and index<roles.item_count,"actual role "+role)
        if index<0 or index>=roles.item_count:continue
        roles.select(index)
        roles.item_selected.emit(index)
        await process_frame
        factions.select(0)
        factions.item_selected.emit(0)
        damage.select(0)
        damage.item_selected.emit(0)
        if role=="bomber":studio.call("_studio_run_animation","a08_lod13")
        await process_frame
        var model:=studio.get("model_root") as Node3D
        check(is_instance_valid(model),"actual model")
        if not is_instance_valid(model):continue
        studio.call("_studio_run_animation","stop")
        studio.set_process(false)
        model.rotation_degrees.y=0
        if role=="apc":
            check(bool(model.get_meta(Bastion.FLAG,false)) and roles.get_item_text(index).contains("V25"),"actual Bastion V25")
            await _capture(studio,model,"bastion",folder)
            result["bastion"]=_material_metrics(model)
        else:
            check(Art.has_model(model) and not model.has_meta(Finish.STRUCTURE_FLAG) and not model.has_meta(Exhaust.FLAG),"actual standard")
            await _capture(studio,model,"standard13",folder)
            result["standard13"]=_material_metrics(model)
            var parent:Node=model.get_parent()
            var placement:Transform3D=model.transform
            model.hide()
            for mode in ["structural","cockpit","exhaust"]:
                result[mode+"13"]=await candidate(studio,parent,placement,13,mode,folder,mode+"13")
            for lod in [6,8]:
                for mode in ["standard","control_a","structural","control_b","cockpit","control_c","exhaust","control_d","control_e","control_f"]:
                    var tag:String="lod%d_%s"%[lod,mode]
                    result[tag]=await candidate(studio,parent,placement,lod,"standard" if mode.begins_with("control") else mode,folder,tag)
            model.show()
        studio.set_process(true)
    check(result.size()==25,"complete 25-model inventory")
    if result.size()==25:
        var expected:Dictionary={"standard13":Vector2i(83,3656),"structural13":Vector2i(100,4132),"cockpit13":Vector2i(106,4572),"exhaust13":Vector2i(110,4820)}
        for tag in expected:
            var m:Dictionary=result[tag]
            check(Vector2i(m["visible_meshes"],m["triangles"])==expected[tag],"exact budget "+tag)
            check(m["transparent_meshes"]==0,"opaque "+tag)
            check(m["image_payload_bytes"]<=result["standard13"]["image_payload_bytes"]+4*1024*1024,"bounded image payload "+tag)
        check(result["exhaust13"]["image_payload_bytes"]==result["cockpit13"]["image_payload_bytes"],"no new textures for exhaust")
        for lod in [6,8]:
            for mode in ["control_a","control_b","control_c","control_d","control_e","control_f","structural","cockpit","exhaust"]:
                check(result["lod%d_standard"%lod]==result["lod%d_%s"%[lod,mode]],"exact tactical state "+mode)
    var file:=FileAccess.open(folder+"/metrics.json",FileAccess.WRITE)
    check(file!=null,"metrics")
    if file!=null:
        file.store_string(JSON.stringify(result,"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 EXHAUST BASTION: 75 native frames, 25 model inventories, exact tactical signatures")
    quit(0 if failures==0 else 1)
