extends "res://tests/test_a08_ventral_studio.gd"
const Stack=preload("res://scripts/ui/A08VentralDetailStack.gd")
const NINE_OUT:String="res://build/qa/a08-nine-native-studio"

func stack_receipt(studio:Control,mode:String,lod:int,stage:int)->Dictionary:
    var requested:int=["ventral","relief","aft"].find(mode)+1
    var active:int=requested if lod==13 else 0
    var r:Dictionary=studio.call("_a08_entry_evidence")
    var actor:=studio.get("model_root") as Node3D
    check(r.get("review")==mode and r.get("review_active")== (active>0) and r.get("lod")==lod and r.get("stage")==stage,"requested and actual native state")
    check(Stack.level(actor)==active and r.get("transparent")==0,"actual certified layer stack")
    check(r.get("review_extra_triangles")==([0,1460,1716,1908][active]),"exact geometry budget")
    if active>0:
        check(r.has("wing_fittings") and r.has("ventral_fittings"),"certified predecessors")
        if stage==0:
            check(r.get("visible_meshes")==[0,120,122,124][active] and r.get("triangles")==[0,5116,5372,5564][active],"intact budget")
    if requested>=2:
        var proof:Dictionary=r.get("ventral_stack",{})
        check(proof.get("requested")==requested and proof.get("active")==active,"actual stack receipt")
        for pair in [["relief",2,128],["aft",3,96]]:
            var rows:Array=proof.get(pair[0],[])
            check(rows.size()==(2 if active>=pair[1] else 0),"exact layer inventory")
            var seen:Dictionary={}
            for row in rows:
                var path:String=str(row.get("path",""))
                var part:=actor.get_node_or_null(NodePath(path)) as MeshInstance3D
                check(part!=null and not seen.has(path),"unique actual fitting")
                seen[path]=true
                if part!=null:
                    check(row.get("triangles")==pair[2] and row.get("uv_count")==pair[2]*3 and row.get("visible")==part.is_visible_in_tree(),"real UV geometry and visibility")
    else:check(not r.has("ventral_stack"),"seventh receipt unchanged")
    return r

func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path(NINE_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output")
    var scene:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    var studio:=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    var viewport:=studio.get("preview") as SubViewport
    var camera:=studio.get("camera") as Camera3D
    var original_clip:=Vector2(camera.near,camera.far)
    # This focal candidate explicitly opts in, never selects by bare mode.
    check(studio.call("_a08_review_key","revision-rejillas") and studio.call("_a08_review_key","revision-refuerzos") and not studio.call("_a08_review_key","relief") and not studio.call("_a08_review_key","aft"),"explicit candidate URLs only")
    select_role(studio,"bomber")
    await process_frame
    mode_receipt(studio,"standard",13,0)
    var reports:Array=[]
    var retired:Array[WeakRef]=[]
    var restorations:int=0
    for layout in [Vector2i(1280,720),Vector2i(844,390)]:
        root.size=layout
        await process_frame
        await process_frame
        var suffix:String="desktop" if layout.x==1280 else "mobile"
        var factions:=studio.get("faction_picker") as OptionButton
        factions.select(0)
        factions.item_selected.emit(0)
        check(studio.call("_a08_set_review_mode","ventral"),"seventh predecessor")
        studio.call("_a08_look","bottom")
        await process_frame
        var baseline:String=state_digest(studio)
        var transform:Transform3D=camera.global_transform
        var size:float=camera.size
        await capture(studio,folder+"/ventral_"+suffix+".png")
        for mode in ["relief","aft"]:
            retired.append(weakref(studio.get("model_root")))
            check(studio.call("_a08_set_review_mode",mode),"actual optional mode "+mode)
            var selected:=stack_receipt(studio,mode,13,0)
            check(camera.global_transform.is_equal_approx(transform) and is_equal_approx(camera.size,size),"identical camera")
            var label:String="REJILLAS NO FINAL" if mode=="relief" else "REFUERZOS NO FINAL"
            check((studio.get("status_label") as Label).text.contains(label),"candidate label")
            await capture(studio,folder+"/"+mode+"_"+suffix+".png")
            await native_pointer_contract(studio)
            stack_receipt(studio,mode,13,0)
            for faction in range(8):
                factions.select(faction)
                factions.item_selected.emit(faction)
                stack_receipt(studio,mode,13,0)
            factions.select(0)
            factions.item_selected.emit(0)
            for lod in [6,8,13]:
                studio.call("_studio_run_animation","a08_lod%d"%lod)
                var initial:=stack_receipt(studio,mode,lod,0)
                for damage in range(1,5):
                    studio.call("_studio_run_animation","damage_%d"%damage)
                    stack_receipt(studio,mode,lod,damage)
                    studio.call("_studio_run_animation","damage_0")
                    var repaired:=stack_receipt(studio,mode,lod,0)
                    check(initial["triangles"]==repaired["triangles"] and initial["visible_meshes"]==repaired["visible_meshes"],"exact repair")
                    restorations+=1
                if lod<13:
                    check(studio.call("_a08_set_review_mode","standard"),"tactical baseline")
                    var tactical:=mode_receipt(studio,"standard",lod,0)
                    check(tactical["triangles"]==initial["triangles"] and tactical["visible_meshes"]==initial["visible_meshes"],"unchanged tactical budget")
                    check(studio.call("_a08_set_review_mode",mode),"resume requested mode")
            reports.append({"layout":suffix,"mode":mode,"selected":selected})
        retired.append(weakref(studio.get("model_root")))
        check(studio.call("_a08_set_review_mode","ventral"),"return to seventh")
        studio.call("_a08_look","bottom")
        ventral_receipt(studio,13,0)
        check(state_digest(studio)==baseline,"exact predecessor")
        await capture(studio,folder+"/restored_"+suffix+".png")
        check(studio.call("_a08_set_review_mode","aft"),"reselect aft")
        retired.append(weakref(studio.get("model_root")))
        select_role(studio,"fighter")
        await process_frame
        check(studio.get("_a08_ventral_level_requested")==0 and not studio.get("_a08_ventral_requested"),"role clears layer request")
        check((studio.call("_a08_web_controls_snapshot") as Dictionary).is_empty(),"cleared receipt")
        check(Vector2(camera.near,camera.far)==original_clip and studio.get("preview")==viewport,"shared camera")
        select_role(studio,"bomber")
        await process_frame
        mode_receipt(studio,"standard",13,0)
        check(studio.call("_a08_set_review_mode","relief"),"reselect relief")
        retired.append(weakref(studio.get("model_root")))
        studio.call("_studio_jump_category",1)
        await process_frame
        check(studio.get("_a08_ventral_level_requested")==0 and not studio.get("_a08_ventral_requested"),"category clears layer request")
        check((studio.call("_a08_entry_evidence") as Dictionary).is_empty(),"cleared native evidence")
        studio.call("_studio_jump_category",0)
        await process_frame
        select_role(studio,"bomber")
        await process_frame
        mode_receipt(studio,"standard",13,0)
    await process_frame
    var retained:int=0
    for ref in retired:
        if ref.get_ref()!=null:retained+=1
    check(restorations==48 and retired.size()==10 and retained==0,"full lifecycle")
    var file:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"reports":reports,"restorations":restorations,"retired":retired.size(),"retained":retained,"failures":failures},"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 NINE NATIVE STUDIO: nine modes, two layouts, 48 restorations, ten retired roots")
    quit(0 if failures==0 else 1)
