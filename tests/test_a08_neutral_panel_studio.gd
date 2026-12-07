extends "res://tests/test_a08_exhaust_studio.gd"
const Neutral=preload("res://scripts/ui/A08NeutralPanelFinishReview.gd")

func neutral_receipt(studio:Control,lod:int,stage:int)->Dictionary:
    var r:Dictionary=studio.call("_a08_entry_evidence")
    check(r.get("role")=="bomber" and r.get("revision")==Art.REVISION and r.get("same_selector")==true,"native catalog and revision")
    check(r.get("review")=="neutral" and r.get("review_active")==(lod==13),"exact panel mode")
    check(r.get("lod")==lod and r.get("stage")==stage and r.get("transparent")==0,"native state")
    check(r.get("review_extra_triangles")==(1164 if lod==13 else 0),"no extra panel geometry")
    if lod==13 and stage==0:
        check(r.get("visible_meshes")==110 and r.get("triangles")==4820,"exact exhaust geometry retained")
    check(float(r.get("width_ratio",2.0))>0.0 and float(r.get("width_ratio",2.0))<=0.84 and float(r.get("height_ratio",2.0))>0.0 and float(r.get("height_ratio",2.0))<=0.80,"valid frame")
    return r

func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path("res://build/qa/a08-neutral-panel-studio")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"capture directory")
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    var studio:=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    check(studio.call("_a08_review_key","revision-paneles")==true and studio.call("_a08_review_key","paneles")==false,"explicit URL only")
    select_role(studio,"bomber")
    await process_frame
    var baseline:Dictionary=mode_receipt(studio,"standard",13,0)
    var initial_factions:=studio.get("faction_picker") as OptionButton
    initial_factions.select(0)
    initial_factions.item_selected.emit(0)
    var reports:Dictionary={}
    for layout in [Vector2i(1280,720),Vector2i(844,390)]:
        root.size=layout
        await process_frame
        await process_frame
        var suffix:String="desktop" if layout.x==1280 else "mobile"
        studio.call("_a08_look","general")
        check(studio.call("_a08_set_review_mode","exhaust")==true,"prior mode")
        var previous:Dictionary=mode_receipt(studio,"exhaust",13,0)
        await capture(studio,folder+"/exhaust_"+suffix+".png")
        check(studio.call("_a08_set_review_mode","neutral")==true,"new mode")
        var selected:Dictionary=neutral_receipt(studio,13,0)
        check(selected["actions"]==baseline["actions"] and selected["triangles"]==previous["triangles"],"unchanged native actions and geometry")
        check((studio.get("status_label") as Label).text.contains("PANELES NO FINAL"),"candidate label")
        await capture(studio,folder+"/neutral_"+suffix+".png")
        studio.call("_a08_look","engines")
        check(studio.get("_a08_focus")!="engines","macro remains exhaust-only")
        var factions:=studio.get("faction_picker") as OptionButton
        for faction in range(8):
            factions.select(faction)
            factions.item_selected.emit(faction)
            var model:=studio.get("model_root") as Node3D
            check(model.has_meta(Neutral.FLAG) and model.get_meta("a08_faction")==faction,"eight faction palettes")
            var wing:=model.get_node("Airframe/Wing_-1/WingShell") as MeshInstance3D
            var enamel:=model.get_meta("a08_enamel") as StandardMaterial3D
            check((wing.material_override as StandardMaterial3D).albedo_color==enamel.albedo_color,"repaint reaches new panel material")
        factions.select(0)
        factions.item_selected.emit(0)
        for lod in [6,8,13]:
            studio.call("_studio_run_animation","a08_lod%d"%lod)
            var before:Dictionary=neutral_receipt(studio,lod,0)
            for stage in [1,2,3,4]:
                studio.call("_studio_run_animation","damage_%d"%stage)
                neutral_receipt(studio,lod,stage)
                studio.call("_studio_run_animation","damage_0")
                var restored:Dictionary=neutral_receipt(studio,lod,0)
                check(restored["visible_meshes"]==before["visible_meshes"] and restored["triangles"]==before["triangles"],"exact geometry restoration")
            if lod<13:
                check(studio.call("_a08_set_review_mode","standard")==true,"tactical opt-out")
                var tactical:Dictionary=mode_receipt(studio,"standard",lod,0)
                check(tactical["triangles"]==before["triangles"] and tactical["visible_meshes"]==before["visible_meshes"],"unchanged tactical geometry")
                check(studio.call("_a08_set_review_mode","neutral")==true,"requested mode retained")
        check(studio.call("_a08_set_review_mode","exhaust")==true,"prior finish restored")
        mode_receipt(studio,"exhaust",13,0)
        await capture(studio,folder+"/restored_"+suffix+".png")
        reports[suffix]=selected
        check(studio.call("_a08_set_review_mode","standard")==true,"standard reset")
        mode_receipt(studio,"standard",13,0)
    check(studio.call("_a08_set_review_mode","neutral")==true,"activate before role exit")
    select_role(studio,"fighter")
    await process_frame
    check(not studio.get("_a08_neutral_requested") and not studio.get("_a08_review_requested") and not studio.get("_a08_cockpit_requested") and not studio.get("_a08_exhaust_requested"),"all mode flags reset")
    select_role(studio,"bomber")
    await process_frame
    mode_receipt(studio,"standard",13,0)
    var file:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"layouts":reports,"failures":failures},"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 NEUTRAL STUDIO: five modes, eight factions, two layouts, 24 damage restorations, six native frames")
    quit(0 if failures==0 else 1)
