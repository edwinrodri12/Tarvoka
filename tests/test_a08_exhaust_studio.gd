extends "res://tests/test_a08_optional_studio_review.gd"
const Exhaust=preload("res://scripts/ui/A08ExhaustInspectionReview.gd")
# Both prior options must remain independently reproducible; no implicit upgrade.
func mode_receipt(studio:Control,mode:String,lod:int,stage:int) -> Dictionary:
    var r:Dictionary=studio.call("_a08_entry_evidence")
    var active:bool=lod==13 and mode!="standard"
    check(r.get("role")=="bomber" and r.get("revision")==Art.REVISION and r.get("same_selector")==true,"same catalog")
    check(r.get("lod")==lod and r.get("stage")==stage and r.get("transparent")==0,"state and opacity")
    check(r.has("review")==(mode!="standard"),"standard receipt unchanged")
    if mode!="standard":
        check(r.get("review")==mode and r.get("review_active")==active,"exact mode identity")
        check(r.get("review_extra_triangles")==((1164 if mode=="exhaust" else (916 if mode=="cockpit" else 476)) if active else 0),"exact optional budget")
    if stage==0 and lod==13:
        var expected:Vector2i=Vector2i(83,3656) if mode=="standard" else (Vector2i(100,4132) if mode=="structural" else (Vector2i(106,4572) if mode=="cockpit" else Vector2i(110,4820)))
        check(r.get("visible_meshes")==expected.x and r.get("triangles")==expected.y,"exact inspection geometry")
    check(0.0<float(r.get("width_ratio",2.0)) and float(r.get("width_ratio",2.0))<=0.83 and 0.0<float(r.get("height_ratio",2.0)) and float(r.get("height_ratio",2.0))<=0.79,"bounds")
    return r

func _run() -> void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path("res://build/qa/a08-exhaust-studio")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"capture directory")
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    var studio:=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    check(studio.call("_a08_review_key","revision-estructural")==true and studio.call("_a08_review_key","revision-cabina")==true and studio.call("_a08_review_key","revision-motores")==true and studio.call("_a08_review_key","motores")==false and studio.call("_a08_review_key","")==false and studio.call("_a08_review_key","cabina")==false,"explicit recognized keys only")
    check(studio.call("_a08_set_review_mode","cockpit")==false,"no other role opt-in")
    select_role(studio,"bomber")
    await process_frame
    studio.call("_a08_look","general")
    var base:Dictionary=mode_receipt(studio,"standard",13,0)
    check(studio.call("_a08_set_review_mode","unknown")==false,"invalid mode rejected")
    mode_receipt(studio,"standard",13,0)
    var factions:=studio.get("faction_picker") as OptionButton
    for layout in [Vector2i(1280,720),Vector2i(844,390)]:
        root.size=layout
        await process_frame
        await process_frame
        var suffix:String="desktop" if layout.x==1280 else "mobile"
        studio.call("_a08_look","general")
        for mode in ["standard","structural","cockpit","exhaust"]:
            check(studio.call("_a08_set_review_mode",mode)==true,"select "+mode)
            var r:Dictionary=mode_receipt(studio,mode,13,0)
            check(r["actions"]==base["actions"],"same controls")
            await capture(studio,folder+"/"+mode+"_"+suffix+".png")
            if mode in ["cockpit","exhaust"]:
                studio.call("_a08_look","rear")
                await capture(studio,folder+"/"+mode+"_rear_"+suffix+".png")
                studio.call("_a08_look","general")
        var status:=studio.get("status_label") as Label
        check(status.text.contains("MOTORES NO FINAL"),"clearly labeled")
        for faction in range(8):
            factions.select(faction)
            factions.item_selected.emit(faction)
            var model:=studio.get("model_root") as Node3D
            check(model.has_meta(Finish.COCKPIT_FLAG) and model.has_meta(Exhaust.FLAG) and model.get_meta("a08_faction")==faction,"all faction cockpit palettes")
        factions.select(0)
        factions.item_selected.emit(0)
        for lod in [6,8,13]:
            studio.call("_studio_run_animation","a08_lod%d"%lod)
            studio.call("_studio_run_animation","damage_0")
            var camera:=studio.get("camera") as Camera3D
            var original:Transform3D=camera.global_transform
            var original_size:float=camera.size
            var before:Dictionary=mode_receipt(studio,"exhaust",lod,0)
            for stage in [1,2,3,4]:
                studio.call("_studio_run_animation","damage_%d"%stage)
                studio.call("_studio_run_animation","a08_lod%d"%lod)
                mode_receipt(studio,"exhaust",lod,stage)
                studio.call("_studio_run_animation","damage_0")
                var after:Dictionary=mode_receipt(studio,"exhaust",lod,0)
                check(after["triangles"]==before["triangles"] and after["visible_meshes"]==before["visible_meshes"],"restore exact geometry")
                check(camera.global_transform.is_equal_approx(original) and is_equal_approx(camera.size,original_size),"restore exact frame")
            if lod<13:
                check(studio.call("_a08_set_review_mode","standard")==true,"tactical opt-out")
                var tactical:Dictionary=mode_receipt(studio,"standard",lod,0)
                check(tactical["triangles"]==before["triangles"] and tactical["visible_meshes"]==before["visible_meshes"],"tactical mode unchanged")
                check(studio.call("_a08_set_review_mode","exhaust")==true,"tactical request re-enable")
                mode_receipt(studio,"exhaust",lod,0)
        check(studio.call("_a08_set_review",true)==true,"legacy setter restores structural only")
        mode_receipt(studio,"structural",13,0)
        check(studio.call("_a08_set_review",false)==true,"legacy setter restores standard")
        mode_receipt(studio,"standard",13,0)
    check(studio.call("_a08_set_review_mode","exhaust")==true,"enable before leaving")
    select_role(studio,"fighter")
    await process_frame
    check(not studio.get("_a08_review_requested") and not studio.get("_a08_cockpit_requested") and not studio.get("_a08_exhaust_requested"),"all requests reset")
    select_role(studio,"bomber")
    await process_frame
    mode_receipt(studio,"standard",13,0)
    studio.queue_free()
    await process_frame
    if failures==0: print("PASS A08 EXHAUST STUDIO: four modes, twelve native frames, eight factions, 24 restorations")
    quit(0 if failures==0 else 1)
