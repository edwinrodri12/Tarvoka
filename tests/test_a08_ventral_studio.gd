extends "res://tests/test_a08_wing_studio.gd"
const Ventral=preload("res://scripts/ui/A08VentralServiceReview.gd")
const VENTRAL_STUDIO_OUT:String="res://build/qa/a08-ventral-studio"

func ventral_receipt(studio:Control,lod:int,stage:int)->Dictionary:
    check_clip_geometry(studio)
    var r:Dictionary=studio.call("_a08_entry_evidence")
    var art:=studio.get("model_root") as Node3D
    var active:bool=lod==13
    check(r.get("role")=="bomber" and r.get("same_selector")==true and r.get("revision")==Art.REVISION,"same native model")
    check(r.get("review")=="ventral" and r.get("review_active")==active and r.get("lod")==lod and r.get("stage")==stage,"requested versus actual mode")
    check(art.has_meta(Ventral.FLAG)==active and art.has_meta(Wing.FLAG)==active and art.has_meta(Seated.FLAG)==active,"exact predecessor and LOD gates")
    check(r.get("transparent")==0 and r.get("review_extra_triangles")== (1460 if active else 0),"exact geometry budget and opacity")
    var live:=Ventral.parts(art)
    check(live.size()==(4 if active else 0) and r.has("ventral_fittings")==active,"four actual plates only")
    if active:
        var proof:Dictionary=r.get("ventral_fittings",{})
        var rows:Array=proof.get("parts",[])
        check(rows.size()==4 and proof.get("triangles")==128 and proof.get("materials")==1 and proof.get("new_textures")==0 and proof.get("new_materials")==0,"actual material and mesh receipt")
        var seen:Dictionary={}
        for row in rows:
            var path:String=str(row.get("path",""))
            var part:=art.get_node_or_null(NodePath(path)) as MeshInstance3D
            check(part!=null and not seen.has(path),"unique actual plate")
            seen[path]=true
            if part==null:continue
            check(row.get("visible")==part.is_visible_in_tree() and row.get("triangles")==32 and row.get("uv_count")==96,"actual mapped geometry")
            if part.is_visible_in_tree():
                var rect:Array=row.get("screen_rect",[])
                check(rect.size()==4,"live projection")
        check(r.has("wing_fittings"),"sixth mode retained")
        if stage==0:check(r.get("visible_meshes")==120 and r.get("triangles")==5116,"exact intact geometry delta")
    return r

func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path(VENTRAL_STUDIO_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"capture directory")
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    var studio:=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    var camera:=studio.get("camera") as Camera3D
    var viewport:=studio.get("preview") as SubViewport
    var original_clip:=Vector2(camera.near,camera.far)
    check(studio.call("_a08_review_key","revision-ventral")==true and studio.call("_a08_review_key","ventral")==false,"explicit URL only")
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
        check(studio.call("_a08_set_review_mode","wing"),"certified predecessor")
        studio.call("_a08_look","bottom")
        await process_frame
        var baseline:String=state_digest(studio)
        var camera_transform:Transform3D=camera.global_transform
        var camera_size:float=camera.size
        var prior:=wing_receipt(studio,13,0)
        await capture(studio,folder+"/wing_"+suffix+".png")
        retired.append(weakref(studio.get("model_root")))
        check(studio.call("_a08_set_review_mode","ventral"),"seventh candidate")
        var selected:=ventral_receipt(studio,13,0)
        check(selected["actions"]==prior["actions"] and camera.global_transform.is_equal_approx(camera_transform) and is_equal_approx(camera.size,camera_size),"unchanged controls and framing")
        check((studio.get("status_label") as Label).text.contains("VENTRAL NO FINAL"),"candidate label")
        await capture(studio,folder+"/ventral_"+suffix+".png")
        await native_pointer_contract(studio)
        for faction in range(8):
            factions.select(faction)
            factions.item_selected.emit(faction)
            ventral_receipt(studio,13,0)
        factions.select(0)
        factions.item_selected.emit(0)
        for lod in [6,8,13]:
            studio.call("_studio_run_animation","a08_lod%d"%lod)
            var initial:=ventral_receipt(studio,lod,0)
            for damage in range(1,5):
                studio.call("_studio_run_animation","damage_%d"%damage)
                ventral_receipt(studio,lod,damage)
                studio.call("_studio_run_animation","damage_0")
                var repaired:=ventral_receipt(studio,lod,0)
                check(initial["triangles"]==repaired["triangles"] and initial["visible_meshes"]==repaired["visible_meshes"],"exact damage restoration")
                restorations+=1
            if lod<13:
                check(studio.call("_a08_set_review_mode","standard"),"tactical baseline")
                var tactical:=mode_receipt(studio,"standard",lod,0)
                check(tactical["triangles"]==initial["triangles"] and tactical["visible_meshes"]==initial["visible_meshes"],"unchanged tactical model")
                check(studio.call("_a08_set_review_mode","ventral"),"resume requested inspection")
        retired.append(weakref(studio.get("model_root")))
        check(studio.call("_a08_set_review_mode","wing"),"return to sixth mode")
        studio.call("_a08_look","bottom")
        wing_receipt(studio,13,0)
        check(state_digest(studio)==baseline,"exact predecessor bytes")
        check(camera.global_transform.is_equal_approx(camera_transform) and is_equal_approx(camera.size,camera_size),"restored camera")
        await capture(studio,folder+"/restored_"+suffix+".png")
        check(studio.call("_a08_set_review_mode","ventral"),"reselect ventral")
        retired.append(weakref(studio.get("model_root")))
        select_role(studio,"fighter")
        await process_frame
        check(not studio.get("_a08_ventral_requested") and not studio.get("_a08_wing_requested"),"role clears ventral flag")
        check((studio.call("_a08_web_controls_snapshot") as Dictionary).is_empty(),"role clears receipt")
        check(Vector2(camera.near,camera.far)==original_clip and studio.get("preview")==viewport,"same shared camera and viewport")
        select_role(studio,"bomber")
        await process_frame
        mode_receipt(studio,"standard",13,0)
        check(studio.call("_a08_set_review_mode","ventral"),"reselect before category exit")
        retired.append(weakref(studio.get("model_root")))
        studio.call("_studio_jump_category",1)
        await process_frame
        for flag in ["_a08_review_requested","_a08_cockpit_requested","_a08_exhaust_requested","_a08_neutral_requested","_a08_wing_requested","_a08_ventral_requested"]:
            check(not studio.get(flag),"category clears "+flag)
        check((studio.call("_a08_web_controls_snapshot") as Dictionary).is_empty() and (studio.call("_a08_entry_evidence") as Dictionary).is_empty(),"category clears native evidence")
        check(str(studio.get("_a08_last_action")).is_empty() and float(studio.get("_a08_action_peak"))==0.0,"category clears action receipt")
        studio.call("_studio_jump_category",0)
        await process_frame
        select_role(studio,"bomber")
        await process_frame
        mode_receipt(studio,"standard",13,0)
        reports.append({"layout":suffix,"selected":selected,"predecessor_digest":baseline})
    await process_frame
    var retained:int=0
    for ref in retired:
        if ref.get_ref()!=null:retained+=1
    check(restorations==24 and retired.size()==8 and retained==0,"complete lifecycle")
    var file:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"reports":reports,"restorations":restorations,"retired":retired.size(),"retained":retained,"failures":failures},"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 VENTRAL STUDIO: seven modes, two layouts, 24 restorations, 8 retired roots")
    quit(0 if failures==0 else 1)
