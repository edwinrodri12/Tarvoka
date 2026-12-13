extends "res://tests/test_a08_eleven_native_studio.gd"
const Satin=preload("res://scripts/ui/A08ControlSurfaceSatinReview.gd")
const TWELVE_OUT:String="res://build/qa/a08-twelve-native-studio"

func satin_receipt(studio:Control,lod:int,stage:int)->Dictionary:
    var r:Dictionary=studio.call("_a08_entry_evidence")
    var actor:=studio.get("model_root") as Node3D
    var active:bool=lod==13
    check(r.get("review")=="satin" and r.get("review_active")==active and r.get("lod")==lod and r.get("stage")==stage,"dorsal native state")
    check(Stack.level(actor)==(6 if active else 0) and r.get("transparent")==0,"actual complete stack")
    check(r.get("review_extra_triangles")== (2100 if active else 0),"optional geometry budget")
    var proof:Dictionary=r.get("ventral_stack",{})
    check(proof.get("requested")==6 and proof.get("active")== (6 if active else 0),"actual layer receipt")
    var skin:Dictionary=proof.get("skin",{})
    check(skin.get("active")==active and skin.get("materials")== (1 if active else 0) and skin.get("textures")== (2 if active else 0),"skin retained")
    var dorsal:Dictionary=proof.get("dorsal",{})
    var rows:Array=dorsal.get("parts",[])
    check(dorsal.get("active")==active and dorsal.get("triangles")== (192 if active else 0) and dorsal.get("new_materials")==0 and dorsal.get("new_textures")==0,"bounded fairing resources")
    check(rows.size()== (4 if active else 0),"exact inventory")
    var seen:Dictionary={}
    for row in rows:
        var path:String=str(row.get("path",""))
        var part:=actor.get_node_or_null(NodePath(path)) as MeshInstance3D
        check(part!=null and not seen.has(path),"unique fairing")
        seen[path]=true
        if part!=null:
            check(row.get("triangles")==48 and row.get("uv_count")==144 and row.get("visible")==part.is_visible_in_tree(),"live geometry and inherited visibility")
            if part.is_visible_in_tree():check(row.get("screen_rect",[]).size()==4,"projected geometry")
    var satin:Dictionary=proof.get("satin",{})
    var controls:Array=satin.get("parts",[])
    check(satin.get("active")==active and satin.get("mesh_delta")==0 and satin.get("triangle_delta")==0 and satin.get("materials")== (1 if active else 0) and satin.get("textures")== (2 if active else 0),"bounded satin resources")
    check(controls.size()==(2 if active else 0),"two actual control shells")
    var seen_controls:Dictionary={}
    for row in controls:
        var path:String=str(row.get("path",""))
        var shell:=actor.get_node_or_null(NodePath(path)) as MeshInstance3D
        check(shell!=null and shell.name=="ControlShell" and not seen_controls.has(path),"actual distinct control")
        seen_controls[path]=true
        if shell!=null:
            check(row.get("uv_count")==shell.mesh.get_faces().size() and row.get("triangles")==int(shell.mesh.get_faces().size()/3.0) and row.get("visible")==shell.is_visible_in_tree(),"exact mapped control")
            if shell.is_visible_in_tree():check(row.get("screen_rect",[]).size()==4,"projected control")
    if active and stage==0:
        check(r.get("visible_meshes")==128 and r.get("triangles")==5756,"exact intact inventory")
    return r

func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path(TWELVE_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output")
    var scene:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    var studio:=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    var viewport:=studio.get("preview") as SubViewport
    var camera:=studio.get("camera") as Camera3D
    var original_clip:=Vector2(camera.near,camera.far)
    check(studio.call("_a08_review_key","revision-satinado") and not studio.call("_a08_review_key","satin"),"explicit focal candidate only")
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
        check(studio.call("_a08_set_review_mode","dorsal"),"eleventh predecessor")
        studio.call("_a08_look","bottom")
        await capture(studio,folder+"/dorsal_bottom_"+suffix+".png")
        studio.call("_a08_look","top")
        await process_frame
        var baseline:String=state_digest(studio)
        var transform:Transform3D=camera.global_transform
        var size:float=camera.size
        await capture(studio,folder+"/dorsal_top_"+suffix+".png")
        retired.append(weakref(studio.get("model_root")))
        check(studio.call("_a08_set_review_mode","satin"),"actual optional satin mode")
        var selected:=satin_receipt(studio,13,0)
        check(camera.global_transform.is_equal_approx(transform) and is_equal_approx(camera.size,size),"identical camera")
        check((studio.get("status_label") as Label).text.contains("MANDOS SATINADOS NO FINAL"),"candidate label")
        await capture(studio,folder+"/satin_top_"+suffix+".png")
        studio.call("_a08_look","bottom")
        await capture(studio,folder+"/satin_bottom_"+suffix+".png")
        await native_pointer_contract(studio)
        satin_receipt(studio,13,0)
        for faction in range(8):
            factions.select(faction)
            factions.item_selected.emit(faction)
            satin_receipt(studio,13,0)
        factions.select(0)
        factions.item_selected.emit(0)
        for lod in [6,8,13]:
            studio.call("_studio_run_animation","a08_lod%d"%lod)
            var initial:=satin_receipt(studio,lod,0)
            for damage in range(1,5):
                studio.call("_studio_run_animation","damage_%d"%damage)
                satin_receipt(studio,lod,damage)
                studio.call("_studio_run_animation","damage_0")
                var repaired:=satin_receipt(studio,lod,0)
                check(initial["triangles"]==repaired["triangles"] and initial["visible_meshes"]==repaired["visible_meshes"],"exact repair")
                restorations+=1
            if lod<13:
                check(studio.call("_a08_set_review_mode","standard"),"tactical baseline")
                var tactical:=mode_receipt(studio,"standard",lod,0)
                check(tactical["triangles"]==initial["triangles"] and tactical["visible_meshes"]==initial["visible_meshes"],"tactical geometry unchanged")
                check(studio.call("_a08_set_review_mode","satin"),"resume optional mode")
        reports.append({"layout":suffix,"selected":selected})
        retired.append(weakref(studio.get("model_root")))
        check(studio.call("_a08_set_review_mode","dorsal"),"return to eleventh")
        studio.call("_a08_look","top")
        dorsal_receipt(studio,13,0)
        check(state_digest(studio)==baseline,"exact predecessor")
        await capture(studio,folder+"/restored_top_"+suffix+".png")
        check(studio.call("_a08_set_review_mode","satin"),"reselect satin")
        retired.append(weakref(studio.get("model_root")))
        select_role(studio,"fighter")
        await process_frame
        check(studio.get("_a08_ventral_level_requested")==0 and not studio.get("_a08_ventral_requested"),"role clears layer request")
        check((studio.call("_a08_web_controls_snapshot") as Dictionary).is_empty(),"cleared receipt")
        check(Vector2(camera.near,camera.far)==original_clip and studio.get("preview")==viewport,"shared camera")
        select_role(studio,"bomber")
        await process_frame
        mode_receipt(studio,"standard",13,0)
        check(studio.call("_a08_set_review_mode","satin"),"reselect before category")
        retired.append(weakref(studio.get("model_root")))
        studio.call("_studio_jump_category",1)
        await process_frame
        check(studio.get("_a08_ventral_level_requested")==0 and not studio.get("_a08_ventral_requested"),"category clears layer")
        check((studio.call("_a08_entry_evidence") as Dictionary).is_empty(),"cleared evidence")
        studio.call("_studio_jump_category",0)
        await process_frame
        select_role(studio,"bomber")
        await process_frame
        mode_receipt(studio,"standard",13,0)
    await process_frame
    var retained:int=0
    for ref in retired:
        if ref.get_ref()!=null:retained+=1
    check(restorations==24 and retired.size()==8 and retained==0,"full lifecycle")
    var file:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"reports":reports,"restorations":restorations,"retired":retired.size(),"retained":retained,"failures":failures},"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 TWELVE NATIVE STUDIO")
    quit(0 if failures==0 else 1)
