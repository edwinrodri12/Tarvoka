extends "res://tests/test_a08_neutral_panel_studio.gd"
const Wing=preload("res://scripts/ui/A08WingJoinFinishReview.gd")
const Seated=preload("res://scripts/ui/A08SeatedWingJoinReview.gd")
const WING_OUT:String="res://build/qa/a08-wing-studio"

func wing_receipt(studio:Control,lod:int,stage:int)->Dictionary:
    check_clip_geometry(studio)
    var r:Dictionary=studio.call("_a08_entry_evidence")
    var art:=studio.get("model_root") as Node3D
    var active:bool=lod==13
    check(r.get("role")=="bomber" and r.get("same_selector")==true and r.get("revision")==Art.REVISION,"same native catalog")
    check(r.get("review")=="wing" and r.get("review_active")==active,"explicit wing mode")
    check(r.get("lod")==lod and r.get("stage")==stage and r.get("transparent")==0,"exact state and opacity")
    check(r.get("review_extra_triangles")==(1332 if active else 0),"exact optional budget")
    check(art.has_meta(Wing.FLAG)==active and art.has_meta(Seated.FLAG)==active,"hero-only fitting resources")
    var count:int=0
    for node in art.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if not part.has_meta("a08_wing_join_support"):continue
        count+=1
        var mat:=part.material_override as StandardMaterial3D
        check(mat!=null and mat.albedo_texture==Wing._plate_atlas(false) and mat.roughness_texture==Wing._plate_atlas(true),"exact certified shared materials")
        check(part.mesh.get_faces().size()==84,"closed fitting geometry")
    check(count==(6 if active else 0),"six fittings only")
    check(r.has("wing_fittings")==active,"wing receipt exists only on actual inspection mesh")
    if active:
        var proof:Dictionary=r.get("wing_fittings",{})
        var rows:Array=proof.get("parts",[])
        check(rows.size()==6 and proof.get("triangles")==168 and proof.get("materials")==2 and proof.get("atlases")==2,"actual six fitting budget and shared material resources")
        var seen:Dictionary={}
        var actual_visible:int=0
        var holder:Array=proof.get("holder",[])
        check(holder.size()==4 and holder==r.get("model_holder"),"actual shared viewport rectangle")
        for row in rows:
            var path:String=str(row.get("path",""))
            var fitting:=art.get_node_or_null(NodePath(path)) as MeshInstance3D
            check(not seen.has(path) and fitting!=null,"unique actual fitting "+path)
            seen[path]=true
            if fitting!=null:
                check(row.get("visible")==fitting.is_visible_in_tree() and row.get("support_visible")==row.get("visible"),"exact inherited damage visibility "+path)
            var screen:Array=row.get("screen_rect",[])
            if row.get("visible",false):
                actual_visible+=1
                check(screen.size()==4,"actual fitting projected into viewport "+path)
                if stage==0 and screen.size()==4 and holder.size()==4:
                    check(float(screen[0])>=float(holder[0])-0.001 and float(screen[1])>=float(holder[1])-0.001 and float(screen[2])<=float(holder[2])+0.001 and float(screen[3])<=float(holder[3])+0.001 and float(screen[2])>float(screen[0]) and float(screen[3])>float(screen[1]),"intact fitting inside actual viewport "+path)
            else:check(screen.is_empty(),"hidden fitting has no screen rectangle "+path)
            check(row.get("triangles")==28 and int(row.get("vertices",0))>0 and row.get("uv_count")==row.get("vertices") and row.get("opaque")==true,"closed mapped opaque fitting "+path)
            check(row.get("albedo_size")==[64,64] and row.get("roughness_size")==[64,64],"bounded exact texture sizes "+path)
        check(proof.get("visible_count")==actual_visible,"exact visible count")
        if stage==0:check(actual_visible==6,"all six fittings visible in intact aircraft")
        if stage==4:
            for row in rows:
                if str(row.get("path","")).ends_with("Wing_1/OuterWing/ReviewOuterService"):
                    check(not row.get("visible",true),"destroyed wing fitting hidden")
    if active and stage==0:
        check(r.get("visible_meshes")==116 and r.get("triangles")==4988,"exact wing inspection geometry")
    check(float(r.get("width_ratio",2.0))>0.0 and float(r.get("width_ratio",2.0))<=0.84 and float(r.get("height_ratio",2.0))>0.0 and float(r.get("height_ratio",2.0))<=0.80,"adaptive frame")
    return r

func native_action_button(studio:Control,key:String)->Button:
    var inventory:=studio.get("studio_animation_inventory") as Control
    for node in inventory.find_children("*","Button",true,false):
        var button:=node as Button
        if str(button.get_meta("a08_native_action",""))==key:return button
    return null

func native_pointer_contract(studio:Control)->void:
    studio.call("_studio_select_tab",0)
    await process_frame
    await process_frame
    var before:Dictionary=studio.call("_a08_web_controls_snapshot")
    var buttons:Dictionary=before.get("buttons",{})
    check(before.get("tab")==0 and buttons.size()==12 and before.get("scroll",[]).size()==4,"actual clipped animation catalog")
    for key in ["a08_move","a08_attack","a08_impact","a08_lod6","a08_lod8","a08_lod13","damage_0","damage_1","damage_2","damage_3","damage_4","stop"]:
        var button:=native_action_button(studio,key)
        check(button!=null and buttons.get(key,{}).get("full",[]).size()==4 and buttons.get(key,{}).get("label_fits")==true,"actual native action and label "+key)
    var previous:Dictionary=before.get("state",{})
    var serial:int=int(before.get("last",{}).get("serial",0))
    for key in ["a08_attack","damage_4","damage_0","a08_lod6","a08_lod8","a08_lod13"]:
        var button:=native_action_button(studio,key)
        if button==null:continue
        button.pressed.emit()
        await process_frame
        var snap:Dictionary=studio.call("_a08_web_controls_snapshot")
        var state:Dictionary=snap.get("state",{})
        check(snap.get("last",{}).get("serial")==serial+1 and snap.get("last",{}).get("action")==key,"actual bound button signal "+key)
        serial+=1
        if key=="a08_attack":
            await create_timer(1.15).timeout
            snap=studio.call("_a08_web_controls_snapshot")
            state=snap.get("state",{})
            check(float(snap.get("last",{}).get("peak_bay_angle",0.0))>0.5 and state.get("playing")==false and float(state.get("bay_angle",-1.0))<0.001,"actual bomb bay opens and closes")
        elif key=="damage_4":
            check(state.get("actor")==previous.get("actor") and state.get("stage")==4 and state.get("wing_visible")==5,"same actor loses right wing fitting")
        elif key=="damage_0":
            check(state.get("actor")==previous.get("actor") and state.get("stage")==0 and state.get("wing_visible")==6,"same actor repairs wing fitting")
        else:
            var lod:int=int(key.trim_prefix("a08_lod"))
            check(state.get("actor")!=previous.get("actor") and state.get("lod")==lod and state.get("wing_requested")==true and state.get("wing_active")== (lod==13) and state.get("wing_visible")== (6 if lod==13 else 0),"actual LOD control restores requested finish")
        previous=state
    check(previous.get("lod")==13 and previous.get("stage")==0 and previous.get("wing_visible")==6,"native action sequence restores full inspection")

func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path(WING_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"capture directory")
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    var studio:=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    var camera:=studio.get("camera") as Camera3D
    var viewport:=studio.get("preview") as SubViewport
    var original_clip:=Vector2(camera.near,camera.far)
    check(studio.call("_a08_review_key","revision-alas")==true and studio.call("_a08_review_key","alas")==false,"explicit URL capability only")
    select_role(studio,"bomber")
    await process_frame
    var ordinary:Dictionary=mode_receipt(studio,"standard",13,0)
    var reports:Array=[]
    var retired:Array[WeakRef]=[]
    var damage_pairs:int=0
    for layout in [Vector2i(1280,720),Vector2i(844,390)]:
        root.size=layout
        await process_frame
        await process_frame
        var suffix:String="desktop" if layout.x==1280 else "mobile"
        var factions:=studio.get("faction_picker") as OptionButton
        factions.select(0)
        factions.item_selected.emit(0)
        studio.call("_a08_look","general")
        check(studio.call("_a08_set_review_mode","neutral"),"previous fifth finish")
        neutral_receipt(studio,13,0)
        var baseline:String=state_digest(studio)
        var transform:Transform3D=camera.global_transform
        var size:float=camera.size
        await capture(studio,folder+"/neutral_"+suffix+".png")
        retired.append(weakref(studio.get("model_root")))
        check(studio.call("_a08_set_review_mode","wing"),"sixth finish selected")
        var selected:Dictionary=wing_receipt(studio,13,0)
        check(selected["actions"]==ordinary["actions"],"all existing native controls")
        check((studio.get("status_label") as Label).text.contains("ALAS NO FINAL"),"candidate label")
        await capture(studio,folder+"/wing_"+suffix+".png")
        await native_pointer_contract(studio)
        studio.call("_a08_look","engines")
        check(studio.get("_a08_focus")!="engines","macro remains exhaust-only")
        for focus in ["front","rear","left","right","top","bottom","general"]:
            studio.call("_a08_look",focus)
            check_clip_geometry(studio)
        for faction in range(8):
            factions.select(faction)
            factions.item_selected.emit(faction)
            var art:=studio.get("model_root") as Node3D
            check(int(art.get_meta("a08_faction",-99))==faction,"exact faction repaint")
            wing_receipt(studio,13,0)
        factions.select(0)
        factions.item_selected.emit(0)
        for lod in [6,8,13]:
            studio.call("_studio_run_animation","a08_lod%d"%lod)
            var before:Dictionary=wing_receipt(studio,lod,0)
            for stage in [1,2,3,4]:
                studio.call("_studio_run_animation","damage_%d"%stage)
                wing_receipt(studio,lod,stage)
                studio.call("_studio_run_animation","damage_0")
                var restored:Dictionary=wing_receipt(studio,lod,0)
                check(restored["triangles"]==before["triangles"] and restored["visible_meshes"]==before["visible_meshes"],"exact damage restoration")
                damage_pairs+=1
            if lod<13:
                check(studio.call("_a08_set_review_mode","standard"),"tactical reference")
                var tactical:Dictionary=mode_receipt(studio,"standard",lod,0)
                check(tactical["triangles"]==before["triangles"] and tactical["visible_meshes"]==before["visible_meshes"],"unchanged tactical budget")
                check(studio.call("_a08_set_review_mode","wing"),"tactical request retained")
        retired.append(weakref(studio.get("model_root")))
        check(studio.call("_a08_set_review_mode","neutral"),"exact predecessor restored")
        neutral_receipt(studio,13,0)
        check(state_digest(studio)==baseline,"exact neutral geometry and material bytes")
        check(camera.global_transform.is_equal_approx(transform) and is_equal_approx(camera.size,size),"exact predecessor camera")
        check(Vector2(camera.near,camera.far)==Vector2(0.5,24.0),"precise clip planes retained")
        await capture(studio,folder+"/restored_"+suffix+".png")
        for mode in ["standard","structural","cockpit","exhaust"]:
            check(studio.call("_a08_set_review_mode",mode),"previous mode available")
            mode_receipt(studio,mode,13,0)
        check(studio.call("_a08_set_review_mode","wing"),"reselect before role exit")
        retired.append(weakref(studio.get("model_root")))
        select_role(studio,"fighter")
        await process_frame
        check(not studio.get("_a08_wing_requested") and not studio.get("_a08_neutral_requested"),"role clears wing state")
        check((studio.call("_a08_web_controls_snapshot") as Dictionary).is_empty(),"role clears native control snapshot")
        check(str(studio.get("_a08_last_action")).is_empty() and float(studio.get("_a08_action_peak"))==0.0,"immediate role receipt clearance")
        check(Vector2(camera.near,camera.far)==original_clip,"original shared clipping restored")
        check(studio.get("camera")==camera and studio.get("preview")==viewport,"one shared camera and viewport")
        select_role(studio,"bomber")
        await process_frame
        mode_receipt(studio,"standard",13,0)
        var attack_button:=native_action_button(studio,"a08_attack")
        check(attack_button!=null,"native action after role return")
        if attack_button!=null:attack_button.pressed.emit()
        check(str(studio.get("_a08_last_action"))=="a08_attack","live receipt before category exit")
        studio.call("_studio_jump_category",1)
        check((studio.call("_a08_web_controls_snapshot") as Dictionary).is_empty() and str(studio.get("_a08_last_action")).is_empty() and float(studio.get("_a08_action_peak"))==0.0,"immediate category receipt clearance")
        studio.call("_studio_jump_category",0)
        await process_frame
        select_role(studio,"bomber")
        await process_frame
        mode_receipt(studio,"standard",13,0)
        reports.append({"layout":suffix,"wing":selected,"neutral_digest":baseline})
    await process_frame
    var retained:int=0
    for ref in retired:
        if ref.get_ref()!=null:retained+=1
    check(retired.size()==6 and retained==0,"retired roots released")
    check(damage_pairs==24,"24 damage restorations")
    var file:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"reports":reports,"damage_pairs":damage_pairs,"retired":retired.size(),"retained":retained,"failures":failures},"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 WING STUDIO: six modes, eight factions, two layouts, 24 damage restorations, six retired roots")
    quit(0 if failures==0 else 1)
