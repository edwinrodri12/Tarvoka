extends "res://tests/test_a08_integral_latches_studio.gd"
const Coated=preload("res://scripts/ui/A08CoatedAirframeReview.gd")
const COATED_STUDIO_OUT:String="res://build/qa/a08-integral-coated-studio"

func check_coated(proof:Dictionary)->void:
    check(proof.get("triangles_added")==1000 and proof.get("mesh_delta")==0 and proof.get("material_delta")==2 and proof.get("texture_delta")==6 and proof.get("decoded_texture_bytes_added")==524296 and proof.get("additional_shared_cache_bytes")==699048,"exact eight-layer active budget and cache")
    check(proof.get("bay_end_clearance")=={"scale_z":Coated.DOOR_END_SCALE,"paths":Coated.DOOR_PATHS},"exact bay clearance proof")
    check_assembly(proof.get("assembly",{}))
    var coat:Dictionary=proof.get("coating",{})
    check(coat.get("paths")==Coated.Coating.PATHS and coat.get("triangles_added")==0 and coat.get("mesh_delta")==0 and coat.get("material_delta")==0 and coat.get("active_texture_delta")==0 and coat.get("active_decoded_bytes_delta")==0 and coat.get("additional_shared_cache_bytes")==699048 and coat.get("normal_unchanged")==true and coat.get("faction_repaint_preserved")==true,"exact coating proof")

func coated_matrix()->Array[Dictionary]:
    var variants:Array[Dictionary]=[]
    for lod in [6,8,13]:
        for faction in range(-1,8):
            var actor:=Art.build(faction,lod,true,true,true,true,true,true,true,true,true,true,true,true,true,true)
            if lod==13:check(Stack.set_level(actor,6),"satin predecessor")
            var original:=resources(actor)
            var doors:Dictionary={}
            for path in Coated.DOOR_PATHS:
                var door:=actor.get_node(path) as MeshInstance3D
                doors[path]={"transform":door.transform,"mesh":door.mesh,"scale":door.scale}
            if lod<13:
                check(not Coated.apply(actor) and Coated.clean(actor) and resources(actor)==original,"tactical rejection")
                variants.append({"lod":lod,"faction":faction,"active":false})
                actor.free()
                continue
            var mat:=actor.get_meta("a08_surface_enamel") as StandardMaterial3D
            var old_a:Texture2D=mat.albedo_texture
            var old_r:Texture2D=mat.roughness_texture
            var last:=actor.get_node(Coated.Coating.PATHS[3]) as MeshInstance3D
            if faction==-1:
                last.material_override=null
                var invalid:=resources(actor)
                check(not Coated.apply(actor) and Coated.clean(actor) and resources(actor)==invalid and mat.albedo_texture==old_a,"late coating rejection rolls back all seven layers")
                last.material_override=mat
            if not Coated.apply(actor):
                check(false,"eight-layer composition rejected")
                actor.free()
                continue
            var proof:=Coated.evidence(actor)
            check_coated(proof)
            for path in Coated.DOOR_PATHS:
                var door:=actor.get_node(path) as MeshInstance3D
                var before:Vector3=doors[path]["scale"]
                check(door.mesh==doors[path]["mesh"] and door.scale.is_equal_approx(Vector3(before.x,before.y,before.z*Coated.DOOR_END_SCALE)),"only door end clearance, shared mesh preserved")
            var changed:=resources(actor)
            check(not Coated.apply(actor) and not Coated.Coating.restore(actor) and not Assembly.restore(actor) and resources(actor)==changed,"ordered restoration")
            if faction==-1:
                var door:=actor.get_node(Coated.DOOR_PATHS[0]) as MeshInstance3D
                var cleared:Transform3D=door.transform
                door.scale.z*=0.99
                check(Coated.evidence(actor).is_empty() and not Coated.restore(actor) and actor.has_meta(Coated.BANK),"tampered clearance rejects partial restore")
                door.transform=cleared
                mat.albedo_texture=old_a
                check(not Coated.restore(actor) and resources(actor)==changed and mat.roughness_texture==Coated.Coating.texture(true),"stale top layer rejects partial restore")
                mat.albedo_texture=Coated.Coating.texture(false)
                for f in range(-1,8):
                    check(Art.repaint(actor,f) and Coated.evidence(actor)==proof,"repaint all actual faction colors")
                check(Art.repaint(actor,faction),"original color")
            for stage in range(5):
                check(Art.pose(actor,"idle",0.0,stage) and Coated.evidence(actor)==proof,"damage retains eight layers")
            for action in ["move","attack","impact"]:
                check(Art.pose(actor,action,0.35,0) and Coated.evidence(actor)==proof,"actions retain eight layers")
            check(Art.pose(actor,"idle",0.0,0),"repair")
            check(Coated.restore(actor) and Coated.clean(actor) and resources(actor)==original and mat.albedo_texture==old_a and mat.roughness_texture==old_r,"exact transaction restoration")
            for path in Coated.DOOR_PATHS:
                var door:=actor.get_node(path) as MeshInstance3D
                check(door.transform==doors[path]["transform"] and door.mesh==doors[path]["mesh"],"exact door clearance rollback")
            check(not Coated.restore(actor),"duplicate restore rejected")
            variants.append({"lod":lod,"faction":faction,"active":true,"proof":proof})
            actor.free()
    return variants

func coated_receipt(studio:Control,lod:int,stage:int,requested:bool)->Dictionary:
    var r:Dictionary=studio.call("_a08_entry_evidence")
    var actor:=studio.get("model_root") as Node3D
    var active:bool=requested and lod==13
    check(r.get("review")=="satin" and r.get("lod")==lod and r.get("stage")==stage and r.get("transparent")==0,"native satin state")
    check(Stack.level(actor)==(6 if lod==13 else 0) and actor.has_meta(Coated.BANK)==active,"actual coated layer")
    check(r.has("integral_coated")==requested and not r.has("integral_latches") and not r.has("integral_dorsal") and not r.has("integral_airframe") and not r.has("combined_sculpt") and not r.has("machined_airframe") and not r.has("rounded_profile"),"independent receipts")
    if requested:
        var entry:Dictionary=r.get("integral_coated",{})
        check(entry.get("requested")==true and entry.get("active")==active,"requested versus active")
        var proof:Dictionary=entry.get("proof",{})
        if active:
            check(proof==Coated.evidence(actor),"actual eight-layer proof")
            check_coated(proof)
            if stage==0:check(r.get("triangles")==6756 and r.get("visible_meshes")==128,"same geometry inventory")
        else:check(proof.is_empty() and Coated.clean(actor),"no tactical coating")
    else:
        satin_receipt(studio,lod,stage)
        check(Coated.clean(actor),"ordinary satin clean")
    var controls:Dictionary=studio.call("_a08_web_controls_snapshot")
    var state:Dictionary=controls.get("state",{})
    check(state.has("integral_coated_requested")==requested and not state.has("integral_latches_requested") and not state.has("integral_dorsal_requested"),"isolated control state")
    if requested:check(state.get("integral_coated_active")==active,"actual control state")
    check_clip_geometry(studio)
    return r

func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path(COATED_STUDIO_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output")
    var variants:=coated_matrix()
    check(variants.size()==27,"27 direct variants")
    var studio:=load("res://scenes/UnitArtStudioWeb.tscn").instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    var camera:=studio.get("camera") as Camera3D
    var common:=Vector2(camera.near,camera.far)
    check(studio.call("_a08_coated_key","integral-coated") and not studio.call("_a08_coated_key","integral-dorsal") and not studio.call("_a08_coated_key",""),"explicit opt-in key")
    select_role(studio,"bomber")
    await process_frame
    mode_receipt(studio,"standard",13,0)
    check(not studio.call("_a08_set_coated_review",true),"standard rejects experimental assembly")
    var rows:Array[Dictionary]=[]
    var retired:Array[WeakRef]=[]
    var lifecycle:Array[Dictionary]=[]
    for layout in [Vector2i(1280,720),Vector2i(844,390)]:
        root.size=layout
        await process_frame
        await process_frame
        var suffix:String="desktop" if layout.x==1280 else "mobile"
        check(studio.call("_a08_set_review_mode","satin"),"normal satin")
        studio.call("_a08_look","general")
        studio.call("_studio_select_tab",1)
        var factions:=studio.get("faction_picker") as OptionButton
        for faction in range(8):
            factions.select(faction)
            factions.item_selected.emit(faction)
            await process_frame
            coated_receipt(studio,13,0,false)
            var original_digest:String=state_digest(studio)
            var original_transform:Transform3D=camera.global_transform
            var original_size:float=camera.size
            var key:String="%s_f%d"%[suffix,faction]
            await capture(studio,folder+"/satin_"+key+".png")
            retired.append(weakref(studio.get("model_root")))
            check(studio.call("_a08_set_coated_review",true),"actual opt-in")
            var selected:=coated_receipt(studio,13,0,true)
            var actor:=studio.get("model_root") as Node3D
            var candidate_digest:String=state_digest(studio)
            check(candidate_digest!=original_digest and actor.get_meta("a08_faction")==faction,"actual changed model")
            check((studio.get("status_label") as Label).text.contains("INTEGRAL REVESTIDO"),"explicit candidate label")
            await capture(studio,folder+"/coated_"+key+".png")
            check(studio.call("_a08_set_coated_review",true) and studio.get("model_root")==actor and state_digest(studio)==candidate_digest,"idempotent")
            check(not studio.call("_a08_set_profile_review",true) and not studio.call("_a08_set_sculpt_review",true) and not studio.call("_a08_set_machined_review",true) and not studio.call("_a08_set_integral_review",true) and not studio.call("_a08_set_integral_dorsal_review",true) and not studio.call("_a08_set_integral_latches_review",true) and studio.get("model_root")==actor,"mutually exclusive modes")
            for damage in range(1,5):
                studio.call("_studio_run_animation","damage_%d"%damage)
                coated_receipt(studio,13,damage,true)
                studio.call("_studio_run_animation","damage_0")
                coated_receipt(studio,13,0,true)
                check(studio.get("model_root")==actor and state_digest(studio)==candidate_digest,"same actor exact repair")
            retired.append(weakref(actor))
            check(studio.call("_a08_set_coated_review",false),"opt-out")
            coated_receipt(studio,13,0,false)
            check(state_digest(studio)==original_digest and camera.global_transform.is_equal_approx(original_transform) and is_equal_approx(camera.size,original_size),"exact ordinary satin")
            await capture(studio,folder+"/restored_"+key+".png")
            rows.append({"layout":suffix,"faction":faction,"proof":selected.get("integral_coated",{}).get("proof",{}),"baseline":original_digest,"candidate":candidate_digest,"restored":state_digest(studio)})
        factions.select(0)
        factions.item_selected.emit(0)
        check(studio.call("_a08_set_coated_review",true),"prepare lifecycle")
        await native_pointer_contract(studio)
        coated_receipt(studio,13,0,true)
        for lod in [6,8]:
            studio.call("_studio_run_animation","a08_lod%d"%lod)
            coated_receipt(studio,lod,0,true)
            var requested_digest:String=state_digest(studio)
            check(studio.call("_a08_set_coated_review",false),"tactical opt-out")
            coated_receipt(studio,lod,0,false)
            check(state_digest(studio)==requested_digest,"tactical geometry and materials exact")
            check(studio.call("_a08_set_coated_review",true),"tactical opt-in request only")
            coated_receipt(studio,lod,0,true)
            check(state_digest(studio)==requested_digest,"no tactical mutation")
            lifecycle.append({"layout":suffix,"lod":lod,"digest":requested_digest})
        studio.call("_studio_run_animation","a08_lod13")
        coated_receipt(studio,13,0,true)
        check(studio.call("_a08_set_review_mode","dorsal") and not studio.get("_a08_coated_requested"),"different finish clears opt-in")
        check(studio.call("_a08_set_review_mode","satin") and studio.call("_a08_set_coated_review",true),"re-enter")
        select_role(studio,"line")
        await process_frame
        check(not studio.get("_a08_coated_requested") and not studio.call("_a08_set_coated_review",true),"wrong role clears")
        check((studio.call("_a08_entry_evidence") as Dictionary).is_empty() and Vector2(camera.near,camera.far)==common,"shared Guard camera and state")
        select_role(studio,"bomber")
        await process_frame
        mode_receipt(studio,"standard",13,0)
        check(studio.call("_a08_set_review_mode","satin") and studio.call("_a08_set_coated_review",true),"re-enter for category")
        studio.call("_studio_jump_category",1)
        await process_frame
        check(not studio.get("_a08_coated_requested") and (studio.call("_a08_entry_evidence") as Dictionary).is_empty(),"category clears profile")
        studio.call("_studio_jump_category",0)
        await process_frame
        select_role(studio,"bomber")
        await process_frame
        mode_receipt(studio,"standard",13,0)
    await process_frame
    var retained:int=0
    for ref in retired:
        if ref.get_ref()!=null:retained+=1
    check(rows.size()==16 and lifecycle.size()==4 and retired.size()==32 and retained==0,"full matrix and released actors")
    var file:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"variants":variants,"lifecycle":lifecycle,"retired":retired.size(),"retained":retained,"failures":failures},"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 INTEGRAL COATED STUDIO")
    quit(0 if failures==0 else 1)
