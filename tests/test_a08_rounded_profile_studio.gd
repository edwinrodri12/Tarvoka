extends "res://tests/test_a08_twelve_native_studio.gd"
const Profile=preload("res://scripts/ui/A08ForwardProfilePrototype.gd")
const PROFILE_STUDIO_OUT:String="res://build/qa/a08-rounded-profile-studio"

func profile_receipt(studio:Control,lod:int,stage:int,requested:bool)->Dictionary:
    var r:Dictionary=studio.call("_a08_entry_evidence")
    var actor:=studio.get("model_root") as Node3D
    var active:bool=requested and lod==13
    check(r.get("review")=="satin" and r.get("lod")==lod and r.get("stage")==stage and r.get("transparent")==0,"native profile state")
    check(Stack.level(actor)==(6 if lod==13 else 0) and actor.has_meta(Profile.BANK)==active,"actual profile layer")
    check(r.has("rounded_profile")==requested,"no new receipt on ordinary finish")
    if requested:
        var entry:Dictionary=r.get("rounded_profile",{})
        check(entry.get("requested")==true and entry.get("active")==active,"requested versus active")
        var proof:Dictionary=entry.get("proof",{})
        if active:
            check(proof==Profile.evidence(actor) and proof.get("triangles_added")==416 and proof.get("support_samples")==168,"certified nose receipt")
            check(proof.get("support_error",INF)<=0.00001 and proof.get("query_error",INF)<=0.0002,"unchanged service supports")
            if stage==0:check(r.get("triangles")==6172 and r.get("visible_meshes")==128,"exact active inventory")
        else:check(proof.is_empty(),"no tactical nose geometry")
    else:satin_receipt(studio,lod,stage)
    var controls:Dictionary=studio.call("_a08_web_controls_snapshot")
    var state:Dictionary=controls.get("state",{})
    check(state.has("rounded_profile_requested")==requested,"control receipt isolation")
    if requested:check(state.get("rounded_profile_active")==active,"live control receipt")
    check_clip_geometry(studio)
    return r

func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path(PROFILE_STUDIO_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output")
    var studio:=load("res://scenes/UnitArtStudioWeb.tscn").instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    var camera:=studio.get("camera") as Camera3D
    var common:=Vector2(camera.near,camera.far)
    check(studio.call("_a08_profile_key","refinado") and not studio.call("_a08_profile_key","satin") and not studio.call("_a08_profile_key",""),"explicit profile key")
    select_role(studio,"bomber")
    await process_frame
    mode_receipt(studio,"standard",13,0)
    check(not studio.call("_a08_set_profile_review",true),"standard rejects optional profile")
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
            profile_receipt(studio,13,0,false)
            var original_digest:String=state_digest(studio)
            var original_transform:Transform3D=camera.global_transform
            var original_size:float=camera.size
            var key:String="%s_f%d"%[suffix,faction]
            await capture(studio,folder+"/satin_"+key+".png")
            retired.append(weakref(studio.get("model_root")))
            check(studio.call("_a08_set_profile_review",true),"actual profile opt-in")
            var selected:=profile_receipt(studio,13,0,true)
            var candidate_digest:String=state_digest(studio)
            var actor:=studio.get("model_root") as Node3D
            check(candidate_digest!=original_digest and actor.get_meta("a08_faction")==faction,"actual changed native model")
            check((studio.get("status_label") as Label).text.contains("MORRO REFINADO"),"explicit candidate label")
            await capture(studio,folder+"/profile_"+key+".png")
            check(studio.call("_a08_set_profile_review",true) and studio.get("model_root")==actor and state_digest(studio)==candidate_digest,"idempotent opt-in")
            for damage in range(1,5):
                studio.call("_studio_run_animation","damage_%d"%damage)
                profile_receipt(studio,13,damage,true)
                studio.call("_studio_run_animation","damage_0")
                profile_receipt(studio,13,0,true)
                check(studio.get("model_root")==actor and state_digest(studio)==candidate_digest,"same actor exact damage recovery")
            retired.append(weakref(actor))
            check(studio.call("_a08_set_profile_review",false),"opt-out")
            profile_receipt(studio,13,0,false)
            check(state_digest(studio)==original_digest and camera.global_transform.is_equal_approx(original_transform) and is_equal_approx(camera.size,original_size),"exact ordinary satin restored")
            await capture(studio,folder+"/restored_"+key+".png")
            rows.append({"layout":suffix,"faction":faction,"proof":selected["rounded_profile"]["proof"],"baseline":original_digest,"candidate":candidate_digest,"restored":state_digest(studio)})
        factions.select(0)
        factions.item_selected.emit(0)
        check(studio.call("_a08_set_profile_review",true),"prepare lifecycle")
        await native_pointer_contract(studio)
        profile_receipt(studio,13,0,true)
        for lod in [6,8]:
            studio.call("_studio_run_animation","a08_lod%d"%lod)
            profile_receipt(studio,lod,0,true)
            var requested_digest:String=state_digest(studio)
            check(studio.call("_a08_set_profile_review",false),"tactical opt-out")
            profile_receipt(studio,lod,0,false)
            check(state_digest(studio)==requested_digest,"tactical arrays and material state exact")
            check(studio.call("_a08_set_profile_review",true),"tactical opt-in only request")
            profile_receipt(studio,lod,0,true)
            check(state_digest(studio)==requested_digest,"no tactical mutation")
            lifecycle.append({"layout":suffix,"lod":lod,"digest":requested_digest})
        studio.call("_studio_run_animation","a08_lod13")
        profile_receipt(studio,13,0,true)
        check(studio.call("_a08_set_review_mode","dorsal") and not studio.get("_a08_profile_requested"),"different finish clears opt-in")
        check(studio.call("_a08_set_review_mode","satin") and studio.call("_a08_set_profile_review",true),"re-enter")
        select_role(studio,"line")
        await process_frame
        check(not studio.get("_a08_profile_requested") and not studio.call("_a08_set_profile_review",true),"wrong role rejects and clears")
        check((studio.call("_a08_entry_evidence") as Dictionary).is_empty(),"no A08 receipt on Guard")
        check(Vector2(camera.near,camera.far)==common,"shared camera restored")
        select_role(studio,"bomber")
        await process_frame
        mode_receipt(studio,"standard",13,0)
        check(studio.call("_a08_set_review_mode","satin") and studio.call("_a08_set_profile_review",true),"re-enter for category")
        studio.call("_studio_jump_category",1)
        await process_frame
        check(not studio.get("_a08_profile_requested") and (studio.call("_a08_entry_evidence") as Dictionary).is_empty(),"category clears profile")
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
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"lifecycle":lifecycle,"retired":retired.size(),"retained":retained,"failures":failures},"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 ROUNDED PROFILE STUDIO: 16 faction-layout pairs and exact tactical isolation")
    quit(0 if failures==0 else 1)
