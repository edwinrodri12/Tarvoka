extends "res://tests/test_a08_integral_dorsal_studio.gd"
const Assembly=preload("res://scripts/ui/A08IntegralLatchesReview.gd")
const LATCH_STUDIO_OUT:String="res://build/qa/a08-integral-latches-studio"
const CATCHES:Array[String]=["Airframe/Wing_-1/V110_AccessCatchFront","Airframe/Wing_-1/V110_AccessCatchRear","Airframe/Wing_1/V110_AccessCatchFront","Airframe/Wing_1/V110_AccessCatchRear"]

func check_assembly(proof:Dictionary)->void:
    check(proof.get("triangles_added")==1000 and proof.get("mesh_delta")==0 and proof.get("material_delta")==2 and proof.get("texture_delta")==6 and proof.get("decoded_texture_bytes_added")==524296,"exact seven-layer budget")
    check_dorsal(proof.get("dorsal",{}))
    var catches:Dictionary=proof.get("latches",{})
    check(catches.get("triangles_added")==256 and catches.get("mesh_delta")==0 and catches.get("material_delta")==0 and catches.get("texture_delta")==0,"physical catches add geometry only")
    var rows:Array=catches.get("latches",[])
    check(rows.size()==4,"four physical catches")
    for i in range(rows.size()):
        var row:Dictionary=rows[i]
        check(row.get("path")==CATCHES[i] and row.get("triangles")==76 and row.get("vertices")==40 and row.get("edges")==114 and row.get("closed")==true,"closed catches")
        check(row.get("render_faces_exact")==true and row.get("triangle_proxy_exact")==true and row.get("support_samples")==532 and row.get("support_error",INF)<=0.001,"exact render, proxy and support")
        check(row.get("signed_volume",0.0)< -0.000001 and row.get("minimum_seat",-INF)>=0.002 and row.get("minimum_floor",-INF)>=0.005 and is_equal_approx(row.get("recess_depth",0.0),0.012),"real recess geometry")

func assembly_matrix()->Array[Dictionary]:
    var variants:Array[Dictionary]=[]
    for lod in [6,8,13]:
        for faction in range(-1,8):
            var actor:=Art.build(faction,lod,true,true,true,true,true,true,true,true,true,true,true,true,true,true)
            if lod==13:check(Stack.set_level(actor,6),"satin predecessor")
            var original:=resources(actor)
            if lod<13:
                check(not Assembly.apply(actor) and Assembly.clean(actor) and resources(actor)==original,"tactical rejection")
                variants.append({"lod":lod,"faction":faction,"active":false})
                actor.free()
                continue
            var last:=actor.get_node(CATCHES[3]) as MeshInstance3D
            var fin:=actor.get_node("Airframe/Fin_1/FinStripe") as MeshInstance3D
            if faction==-1:
                var material:Material=last.material_override
                last.material_override=null
                var invalid:=resources(actor)
                check(not Assembly.apply(actor) and Assembly.clean(actor) and resources(actor)==invalid,"fourth latch rejection restores all six predecessors")
                last.material_override=material
                check(resources(actor)==original,"original repaired")
            if not Assembly.apply(actor):
                check(false,"combined geometry rejected "+str(faction))
                actor.free()
                continue
            var proof:=Assembly.evidence(actor)
            check_assembly(proof)
            var changed:=resources(actor)
            var meshes:Array[String]=["Airframe/NoseCap","Airframe/Fin_-1/FinStripe","Airframe/Fin_1/FinStripe","Airframe/OpaqueCanopy","Airframe/DorsalSpine"]
            meshes.append_array(CATCHES)
            var materials:Array[String]=["Airframe/Fin_-1/FinStripe","Airframe/Fin_1/FinStripe","Airframe/OpaqueCanopy","Airframe/DorsalSpine"]
            check(changed.size()==original.size(),"no new nodes")
            for path in original:
                var a:Array=original[path]
                var b:Array=changed[path]
                check((a[0]!=b[0])==meshes.has(path) and (a[1]!=b[1])==materials.has(path) and a.slice(2)==b.slice(2),"only intended resources "+str(path))
            check(not Assembly.apply(actor) and resources(actor)==changed,"duplicate no-op")
            if faction==-1:
                check(not Assembly.Latch.restore(actor) and not IntegralDorsal.restore(actor) and not Integral.restore(actor) and not IntegralDorsal.Spine.restore(actor,true) and resources(actor)==changed,"ordered restoration required")
                var active_mesh:Mesh=last.mesh
                last.mesh=original[CATCHES[3]][0]
                var invalid:=resources(actor)
                check(not Assembly.restore(actor) and resources(actor)==invalid,"stale latch prevents any restoration")
                last.mesh=active_mesh
                var active_fin:Mesh=fin.mesh
                fin.mesh=original["Airframe/Fin_1/FinStripe"][0]
                var invalid_fin:=resources(actor)
                check(not Assembly.restore(actor) and resources(actor)==invalid_fin,"stale predecessor prevents any restoration")
                fin.mesh=active_fin
                check(resources(actor)==changed,"exact candidate recovered")
            for stage in range(5):
                check(Art.pose(actor,"idle",0.0,stage) and Assembly.evidence(actor)==proof,"damage preserves all layers")
            for action in ["move","attack","impact"]:
                check(Art.pose(actor,action,0.35,0) and Assembly.evidence(actor)==proof,"action preserves all layers")
            check(Art.pose(actor,"idle",0.0,0),"repair")
            check(Assembly.restore(actor) and Assembly.clean(actor) and resources(actor)==original,"exact transaction restore")
            check(not Assembly.restore(actor),"duplicate restore rejected")
            variants.append({"lod":lod,"faction":faction,"active":true,"proof":proof})
            actor.free()
    return variants

func assembly_receipt(studio:Control,lod:int,stage:int,requested:bool)->Dictionary:
    var r:Dictionary=studio.call("_a08_entry_evidence")
    var actor:=studio.get("model_root") as Node3D
    var active:bool=requested and lod==13
    check(r.get("review")=="satin" and r.get("lod")==lod and r.get("stage")==stage and r.get("transparent")==0,"native satin state")
    check(Stack.level(actor)==(6 if lod==13 else 0) and actor.has_meta(Assembly.BANK)==active,"actual combined layer")
    check(r.has("integral_latches")==requested and not r.has("integral_dorsal") and not r.has("integral_airframe") and not r.has("combined_sculpt") and not r.has("machined_airframe") and not r.has("rounded_profile"),"independent receipts")
    if requested:
        var entry:Dictionary=r.get("integral_latches",{})
        check(entry.get("requested")==true and entry.get("active")==active,"requested versus active")
        var proof:Dictionary=entry.get("proof",{})
        if active:
            check(proof==Assembly.evidence(actor),"live exact seven-layer proof")
            check_assembly(proof)
            if stage==0:check(r.get("triangles")==6756 and r.get("visible_meshes")==128,"exact combined inventory")
        else:check(proof.is_empty() and Assembly.clean(actor),"no tactical sculpture")
    else:
        satin_receipt(studio,lod,stage)
        check(Assembly.clean(actor),"ordinary actor clean")
    var controls:Dictionary=studio.call("_a08_web_controls_snapshot")
    var state:Dictionary=controls.get("state",{})
    check(state.has("integral_latches_requested")==requested and not state.has("integral_dorsal_requested") and not state.has("integral_airframe_requested"),"isolated controls")
    if requested:check(state.get("integral_latches_active")==active,"actual control state")
    check_clip_geometry(studio)
    return r

func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path(LATCH_STUDIO_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output")
    var variants:=assembly_matrix()
    check(variants.size()==27,"27 direct variants")
    var studio:=load("res://scenes/UnitArtStudioWeb.tscn").instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    var camera:=studio.get("camera") as Camera3D
    var common:=Vector2(camera.near,camera.far)
    check(studio.call("_a08_integral_latches_key","integral-latches") and not studio.call("_a08_integral_latches_key","integral-dorsal") and not studio.call("_a08_integral_latches_key",""),"explicit opt-in key")
    select_role(studio,"bomber")
    await process_frame
    mode_receipt(studio,"standard",13,0)
    check(not studio.call("_a08_set_integral_latches_review",true),"standard rejects experimental assembly")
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
            assembly_receipt(studio,13,0,false)
            var original_digest:String=state_digest(studio)
            var original_transform:Transform3D=camera.global_transform
            var original_size:float=camera.size
            var key:String="%s_f%d"%[suffix,faction]
            await capture(studio,folder+"/satin_"+key+".png")
            retired.append(weakref(studio.get("model_root")))
            check(studio.call("_a08_set_integral_latches_review",true),"actual opt-in")
            var selected:=assembly_receipt(studio,13,0,true)
            var actor:=studio.get("model_root") as Node3D
            var candidate_digest:String=state_digest(studio)
            check(candidate_digest!=original_digest and actor.get_meta("a08_faction")==faction,"actual changed model")
            check((studio.get("status_label") as Label).text.contains("INTEGRAL CIERRES"),"explicit candidate label")
            await capture(studio,folder+"/latches_"+key+".png")
            check(studio.call("_a08_set_integral_latches_review",true) and studio.get("model_root")==actor and state_digest(studio)==candidate_digest,"idempotent")
            check(not studio.call("_a08_set_profile_review",true) and not studio.call("_a08_set_sculpt_review",true) and not studio.call("_a08_set_machined_review",true) and not studio.call("_a08_set_integral_review",true) and not studio.call("_a08_set_integral_dorsal_review",true) and studio.get("model_root")==actor,"mutually exclusive modes")
            for damage in range(1,5):
                studio.call("_studio_run_animation","damage_%d"%damage)
                assembly_receipt(studio,13,damage,true)
                studio.call("_studio_run_animation","damage_0")
                assembly_receipt(studio,13,0,true)
                check(studio.get("model_root")==actor and state_digest(studio)==candidate_digest,"same actor exact repair")
            retired.append(weakref(actor))
            check(studio.call("_a08_set_integral_latches_review",false),"opt-out")
            assembly_receipt(studio,13,0,false)
            check(state_digest(studio)==original_digest and camera.global_transform.is_equal_approx(original_transform) and is_equal_approx(camera.size,original_size),"exact ordinary satin")
            await capture(studio,folder+"/restored_"+key+".png")
            rows.append({"layout":suffix,"faction":faction,"proof":selected.get("integral_latches",{}).get("proof",{}),"baseline":original_digest,"candidate":candidate_digest,"restored":state_digest(studio)})
        factions.select(0)
        factions.item_selected.emit(0)
        check(studio.call("_a08_set_integral_latches_review",true),"prepare lifecycle")
        await native_pointer_contract(studio)
        assembly_receipt(studio,13,0,true)
        for lod in [6,8]:
            studio.call("_studio_run_animation","a08_lod%d"%lod)
            assembly_receipt(studio,lod,0,true)
            var requested_digest:String=state_digest(studio)
            check(studio.call("_a08_set_integral_latches_review",false),"tactical opt-out")
            assembly_receipt(studio,lod,0,false)
            check(state_digest(studio)==requested_digest,"tactical geometry and materials exact")
            check(studio.call("_a08_set_integral_latches_review",true),"tactical opt-in request only")
            assembly_receipt(studio,lod,0,true)
            check(state_digest(studio)==requested_digest,"no tactical mutation")
            lifecycle.append({"layout":suffix,"lod":lod,"digest":requested_digest})
        studio.call("_studio_run_animation","a08_lod13")
        assembly_receipt(studio,13,0,true)
        check(studio.call("_a08_set_review_mode","dorsal") and not studio.get("_a08_integral_latches_requested"),"different finish clears opt-in")
        check(studio.call("_a08_set_review_mode","satin") and studio.call("_a08_set_integral_latches_review",true),"re-enter")
        select_role(studio,"line")
        await process_frame
        check(not studio.get("_a08_integral_latches_requested") and not studio.call("_a08_set_integral_latches_review",true),"wrong role clears")
        check((studio.call("_a08_entry_evidence") as Dictionary).is_empty() and Vector2(camera.near,camera.far)==common,"shared Guard camera and state")
        select_role(studio,"bomber")
        await process_frame
        mode_receipt(studio,"standard",13,0)
        check(studio.call("_a08_set_review_mode","satin") and studio.call("_a08_set_integral_latches_review",true),"re-enter for category")
        studio.call("_studio_jump_category",1)
        await process_frame
        check(not studio.get("_a08_integral_latches_requested") and (studio.call("_a08_entry_evidence") as Dictionary).is_empty(),"category clears profile")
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
    if failures==0:print("PASS A08 INTEGRAL LATCHES STUDIO")
    quit(0 if failures==0 else 1)
