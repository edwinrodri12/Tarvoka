extends "res://tests/test_a08_ventral_studio.gd"
const GPHelmet=preload("res://scripts/ui/InfantryGuardHelmetPanelReview.gd")
const GPEar=preload("res://scripts/ui/InfantryGuardEarPanelReview.gd")
const GPModes=preload("res://scripts/ui/InfantryGuardMaskStudioModes.gd")
const GPFace=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const GPJaw=preload("res://scripts/ui/InfantryGuardJawReview.gd")
const GPBoot=preload("res://scripts/ui/InfantryGuardBootFinish.gd")
const JOINT_PANEL_OUT:String="res://build/qa/guard-three-pbr-a08-seven"
const RECEIPTS:Array[String]=["_guard_face_click_receipt","_guard_lower_body_click_receipt","_guard_head_click_receipt","_guard_shell_click_receipt","_guard_mask_surface_click_receipt","_guard_mask_mode_click_receipt","_guard_helmet_panel_click_receipt","_guard_ear_panel_click_receipt"]

func _gp_press(studio:Control,label:String)->void:
    var matches:Array[Button]=[]
    for n in studio.find_children("*","Button",true,false):
        var b:=n as Button
        if b.text==label:matches.append(b)
    check(matches.size()==1,"one actual Guard button "+label)
    if matches.size()==1:
        check(matches[0].is_visible_in_tree() and not matches[0].disabled,"usable "+label)
        matches[0].pressed.emit()

func _gp_resources(actor:Node3D)->Dictionary:
    var result:Dictionary={}
    for label in [GPBoot.HELMET,GPJaw.CHIN,GPFace.EAR%-1,GPFace.EAR%1]:
        var p:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
        if not is_instance_valid(p) or not p.mesh is ArrayMesh or not p.material_override is StandardMaterial3D:return {}
        var mat:StandardMaterial3D=p.material_override as StandardMaterial3D
        if not mat.normal_enabled or mat.albedo_texture==null or mat.normal_texture==null or mat.roughness_texture==null:return {}
        for res in [p.mesh,mat,mat.albedo_texture,mat.normal_texture,mat.roughness_texture]:
            result[str(res.get_instance_id())]=weakref(res)
    return result

func _gp_alive(resources:Dictionary)->int:
    var n:int=0
    for id in resources:
        var w:WeakRef=resources[id]
        if w.get_ref()!=null:n+=1
    return n

func _gp_seed(studio:Control)->Dictionary:
    var serials:Dictionary={}
    for i in range(RECEIPTS.size()):
        var field:String=RECEIPTS[i]
        var serial_field:String=field.trim_suffix("_receipt")+"_serial"
        var number:int=1200+i
        studio.set(field,{"serial":number,"accepted":true})
        studio.set(serial_field,number)
        serials[serial_field]=number
    studio.set("_guard_control_last","old actor")
    studio.set("_guard_control_clock",.15)
    return serials

func _gp_cleared(studio:Control,serials:Dictionary)->bool:
    if studio.get("_guard_control_last")!="" or not is_zero_approx(float(studio.get("_guard_control_clock"))):return false
    for field in RECEIPTS:
        if studio.get(field)!={}:return false
    for field in serials:
        if studio.get(field)!=serials[field]:return false
    return true

func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path(JOINT_PANEL_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"capture directory")
    var packed:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if packed==null:
        quit(1)
        return
    var studio:Control=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    var camera:Camera3D=studio.get("camera") as Camera3D
    var viewport:SubViewport=studio.get("preview") as SubViewport
    var factions:OptionButton=studio.get("faction_picker") as OptionButton
    var rows:Array[Dictionary]=[]
    var retired:Array[WeakRef]=[]
    var resources_all:Array[Dictionary]=[]
    for faction in range(8):
        root.size=Vector2i(1280,720) if faction<4 else Vector2i(844,390)
        await process_frame
        await process_frame
        var suffix:String="desktop" if faction<4 else "mobile"
        select_role(studio,"line")
        await process_frame
        factions.select(faction)
        factions.item_selected.emit(faction)
        check(not studio.call("_a08_set_review_mode","ventral"),"Guard cannot select A08 ventral")
        check(studio.call("_studio_apply_guard_entry","proteccion"),"real Guard entry")
        await process_frame
        _gp_press(studio,"Máscara · prueba")
        _gp_press(studio,"Biselado inferior · comparar")
        _gp_press(studio,"Casco curvo · comparar")
        _gp_press(studio,"Carcasa y cuello · comparar")
        studio.call("_infantry_review_focus",true)
        studio.call("_infantry_review_look",225.0,"oblique")
        await process_frame
        var actor:Node3D=studio.get("model_root") as Node3D
        var baseline:Dictionary=studio.call("_guard_entry_evidence")
        check(baseline.get("visible_triangles")==5496 and baseline.get("visible_meshes")==67,"certified initial budget")
        if faction in [0,4]:await capture(studio,folder+"/guard_base_"+suffix+".png")
        var transform:Transform3D=camera.global_transform
        var zoom:float=camera.size
        _gp_press(studio,"Casco PBR · comparar")
        _gp_press(studio,"Orejeras PBR · comparar")
        for k in range(3):_gp_press(studio,"Máscara 3D · comparar")
        var active:Dictionary=studio.call("_guard_entry_evidence")
        check(active.get("visible_triangles")==5804 and active.get("visible_meshes")==67 and active.get("transparent_surfaces")==0,"exact three-layer budget")
        check(active.get("helmet_panel",{}).get("active")==true and active.get("ear_panel",{}).get("active")==true and active.get("mask_studio_mode",{}).get("mode")=="pbr","all three live")
        check(actor.has_meta(GPHelmet.FLAG) and actor.has_meta(GPEar.FLAG) and GPModes.mode(actor)==3,"actual flags")
        check(studio.get("model_root")==actor and studio.get("preview")==viewport and camera.global_transform==transform and camera.size==zoom,"same actor, viewport and camera")
        if faction in [0,4]:await capture(studio,folder+"/guard_three_"+suffix+".png")
        var resources:Dictionary=_gp_resources(actor)
        check(resources.size()>=16 and _gp_alive(resources)==resources.size(),"private PBR resources present")
        resources_all.append(resources)
        var serials:Dictionary=_gp_seed(studio)
        retired.append(weakref(actor))
        select_role(studio,"bomber")
        check(_gp_cleared(studio,serials),"all eight Guard receipts cleared synchronously")
        await process_frame
        await process_frame
        check(studio.call("_guard_entry_evidence").is_empty() and studio.call("_guard_web_controls_snapshot").is_empty(),"no Guard reports on A08")
        check(_gp_alive(resources)==0,"all retired Guard private resources released")
        studio.call("_a08_look","general")
        mode_receipt(studio,"standard",13,0)
        check(studio.call("_a08_set_review_mode","wing"),"sixth A08 mode")
        studio.call("_a08_look","bottom")
        await process_frame
        var wing_state:String=state_digest(studio)
        var wing:Dictionary=wing_receipt(studio,13,0)
        if faction in [0,4]:await capture(studio,folder+"/wing_"+suffix+".png")
        retired.append(weakref(studio.get("model_root")))
        check(studio.call("_a08_set_review_mode","ventral"),"seventh A08 mode")
        var ventral:Dictionary=ventral_receipt(studio,13,0)
        var ventral_actor:Node3D=studio.get("model_root") as Node3D
        var ventral_state:String=state_digest(studio)
        for callback in ["_guard_lower_body_button","_guard_head_comparison_button","_guard_shell_comparison_button","_guard_mask_surface_comparison_button","_guard_mask_studio_mode_button","_guard_helmet_panel_button","_guard_ear_panel_button"]:
            studio.call(callback)
        check(studio.get("model_root")==ventral_actor and state_digest(studio)==ventral_state and studio.call("_a08_entry_evidence")==ventral,"all Guard callbacks leave actual A08 unchanged")
        check(studio.call("_guard_helmet_panel_evidence").is_empty() and studio.call("_guard_ear_panel_evidence").is_empty() and studio.call("_guard_mask_studio_evidence").is_empty(),"no three-layer leakage")
        if faction in [0,4]:await capture(studio,folder+"/ventral_"+suffix+".png")
        retired.append(weakref(ventral_actor))
        check(studio.call("_a08_set_review_mode","wing"),"restore sixth A08 mode")
        studio.call("_a08_look","bottom")
        wing_receipt(studio,13,0)
        check(state_digest(studio)==wing_state,"exact wing predecessor restored")
        if faction in [0,4]:await capture(studio,folder+"/wing_restored_"+suffix+".png")
        check(studio.call("_a08_set_review_mode","ventral"),"ventral before actual role exit")
        retired.append(weakref(studio.get("model_root")))
        studio.call("_a08_play","move")
        select_role(studio,"line")
        await process_frame
        await process_frame
        check(not studio.get("_a08_ventral_requested") and not studio.get("_a08_wing_requested") and studio.get("_a08_tween")==null,"A08 review and animation released")
        check(studio.call("_a08_entry_evidence").is_empty(),"no stale A08 report")
        var fresh:Dictionary=studio.call("_guard_entry_evidence")
        check(fresh.get("role")=="line" and fresh.get("lod")==13 and fresh.get("physical")==false,"ordinary Guard restored")
        check(studio.call("_guard_helmet_panel_evidence").is_empty() and studio.call("_guard_ear_panel_evidence").is_empty() and studio.call("_guard_mask_studio_evidence").is_empty(),"new Guard has no stale PBR")
        check(studio.get("camera")==camera and studio.get("preview")==viewport,"same shared scene")
        rows.append({"faction":faction,"guard_triangles":active.get("visible_triangles"),"a08_wing":wing.get("triangles"),"a08_ventral":ventral.get("triangles"),"resources":resources.size(),"released":true,"receipt_fields":RECEIPTS.size()})
    await process_frame
    await process_frame
    var retained:int=0
    for ref in retired:
        if ref.get_ref()!=null:retained+=1
    var private_retained:int=0
    for resources in resources_all:private_retained+=_gp_alive(resources)
    check(retired.size()==32 and retained==0 and private_retained==0,"all 32 roots and all private resources released")
    var file:FileAccess=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"retired":retired.size(),"retained":retained,"private_retained":private_retained,"failures":failures},"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS GUARD THREE PBR A08 SEVEN JOINT")
    quit(0 if failures==0 else 1)
