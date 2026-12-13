extends "res://tests/test_a08_wing_studio.gd"

const JOINT_OUT:String="res://build/qa/guard-a08-isolation/wing-joint"
const GUARD_LABELS:Array[String]=["Biselado inferior · comparar","Casco curvo · comparar","Carcasa y cuello · comparar","Acabado de máscara · comparar"]
const GUARD_KEYS:Array[String]=["lower_body_review","head_review","shell_review","mask_surface_review"]
const GUARD_RECEIPTS:Array[String]=["_guard_face_click_receipt","_guard_lower_body_click_receipt","_guard_head_click_receipt","_guard_shell_click_receipt","_guard_mask_surface_click_receipt"]
const GUARD_SERIALS:Array[String]=["_guard_face_click_serial","_guard_lower_body_click_serial","_guard_head_click_serial","_guard_shell_click_serial","_guard_mask_surface_click_serial"]

func _seed_guard_receipts(studio:Control)->Array[int]:
    var serials:Array[int]=[]
    for i in range(GUARD_RECEIPTS.size()):
        studio.set(GUARD_RECEIPTS[i],{"serial":100+i,"active":true})
        studio.set(GUARD_SERIALS[i],100+i)
        serials.append(100+i)
    studio.set("_guard_control_last","stale actor")
    studio.set("_guard_control_clock",0.15)
    return serials

func _guard_receipts_cleared(studio:Control,serials:Array[int])->bool:
    if studio.get("_guard_control_last")!="" or not is_zero_approx(float(studio.get("_guard_control_clock"))):
        return false
    for i in range(GUARD_RECEIPTS.size()):
        if studio.get(GUARD_RECEIPTS[i])!={} or studio.get(GUARD_SERIALS[i])!=serials[i]:
            return false
    return true

func _press_guard_joint(studio:Control,label:String)->void:
    var matches:Array[Button]=[]
    for item in studio.find_children("*","Button",true,false):
        var button:=item as Button
        if button.text==label:
            matches.append(button)
    check(matches.size()==1,"one actual Guard comparison control "+label)
    if matches.size()==1:
        check(matches[0].is_visible_in_tree() and not matches[0].disabled,"usable Guard comparison "+label)
        matches[0].pressed.emit()

func _guard_joint_state(studio:Control)->Dictionary:
    var receipt:Dictionary=studio.call("_guard_entry_evidence")
    var result:Dictionary={}
    for key in GUARD_KEYS:
        var entry:Dictionary=receipt.get(key,{})
        check(not entry.is_empty() and not entry.get("parts",[]).is_empty(),"real Guard meshes "+key)
        result[key]=entry
    return result

func _run()->void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path(JOINT_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"joint evidence directory")
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if packed==null:
        quit(1)
        return
    var studio:=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    var camera:=studio.get("camera") as Camera3D
    var viewport:=studio.get("preview") as SubViewport
    var factions:=studio.get("faction_picker") as OptionButton
    var retired:Array[WeakRef]=[]
    var rebuilt:Array[WeakRef]=[]
    var rows:Array[Dictionary]=[]
    for layout in range(2):
        root.size=Vector2i(1280,720) if layout==0 else Vector2i(844,390)
        await process_frame
        await process_frame
        var suffix:String="desktop" if layout==0 else "mobile"
        for i in range(4):
            var faction:int=layout*4+i
            select_role(studio,"line")
            await process_frame
            factions.select(faction)
            factions.item_selected.emit(faction)
            await process_frame
            check(not studio.get("_a08_wing_requested") and not studio.call("_a08_set_review_mode","wing"),"Guard cannot enable wing")
            check(studio.call("_studio_apply_guard_entry","proteccion"),"certified Guard face entry")
            await process_frame
            _press_guard_joint(studio,"Máscara · prueba")
            await process_frame
            var actor:=studio.get("model_root") as Node3D
            var face:Dictionary=studio.call("_guard_entry_evidence")
            check(face.get("lower_face_review",{}).get("variant","")=="mask" and face.get("visible_triangles",0)==4848,"real base mask")
            var baseline:Dictionary=_guard_joint_state(studio)
            for key in GUARD_KEYS:check(not baseline[key].get("active",true),"initial Guard comparison off "+key)
            var transform:Transform3D=camera.global_transform
            var size:float=camera.size
            if i==0:await capture(studio,folder+"/guard_base_"+suffix+".png")
            for j in range(GUARD_KEYS.size()):
                var before:Dictionary=_guard_joint_state(studio)
                var triangles_before:int=int(studio.call("_guard_entry_evidence").get("visible_triangles",0))
                _press_guard_joint(studio,GUARD_LABELS[j])
                var active:Dictionary=_guard_joint_state(studio)
                for k in range(GUARD_KEYS.size()):
                    check(active[GUARD_KEYS[k]].get("active",false)==(k<=j),"independent Guard comparison "+GUARD_KEYS[k])
                    if k!=j:
                        check(active[GUARD_KEYS[k]]==before[GUARD_KEYS[k]],"other Guard resources unchanged "+GUARD_KEYS[k])
                if j==3:
                    check(studio.call("_guard_entry_evidence").get("visible_triangles",-1)==triangles_before,"mask shading adds zero triangles")
                check(studio.get("model_root")==actor and camera.global_transform.is_equal_approx(transform) and is_equal_approx(camera.size,size),"same live Guard actor and camera")
            if i==0:await capture(studio,folder+"/guard_all_"+suffix+".png")
            for j in [3,2,1,0]:_press_guard_joint(studio,GUARD_LABELS[j])
            check(_guard_joint_state(studio)==baseline,"all four exact Guard resources restored")
            check(studio.call("_guard_entry_evidence")==face,"exact baseline mask receipt restored")
            if i==0:await capture(studio,folder+"/guard_restored_"+suffix+".png")
            for label in GUARD_LABELS:_press_guard_joint(studio,label)
            var all_active:Dictionary=_guard_joint_state(studio)
            check(all_active["mask_surface_review"].get("active",false),"active fourth overlay before role exit")
            retired.append(weakref(actor))
            var serials:Array[int]=_seed_guard_receipts(studio)
            select_role(studio,"bomber")
            var role_receipts_clear:bool=_guard_receipts_cleared(studio,serials)
            check(role_receipts_clear,"synchronous Guard receipt clearance on role exit")
            await process_frame
            studio.call("_a08_look","general")
            check(studio.call("_guard_entry_evidence").is_empty(),"Guard receipt cannot leak to bomber")
            check(not studio.call("_studio_apply_guard_entry","proteccion"),"Guard entry cannot mutate bomber")
            mode_receipt(studio,"standard",13,0)
            check(studio.call("_a08_set_review_mode","neutral"),"fifth A08 finish")
            var neutral:Dictionary=neutral_receipt(studio,13,0)
            var digest:String=state_digest(studio)
            if i==0:await capture(studio,folder+"/neutral_"+suffix+".png")
            check(studio.call("_a08_set_review_mode","wing"),"sixth A08 finish")
            var wing:Dictionary=wing_receipt(studio,13,0)
            var wing_actor:=studio.get("model_root") as Node3D
            studio.call("_guard_lower_body_button")
            studio.call("_guard_head_comparison_button")
            studio.call("_guard_shell_comparison_button")
            studio.call("_guard_mask_surface_comparison_button")
            check(studio.get("model_root")==wing_actor and studio.call("_a08_entry_evidence")==wing,"all four Guard callbacks leave bomber unchanged")
            check(studio.call("_guard_mask_surface_evidence").is_empty() and studio.call("_guard_web_controls_snapshot").is_empty(),"no mask or control receipt on bomber")
            if i==0:await capture(studio,folder+"/wing_"+suffix+".png")
            studio.call("_studio_run_animation","damage_4")
            wing_receipt(studio,13,4)
            studio.call("_studio_run_animation","damage_0")
            wing_receipt(studio,13,0)
            check(studio.call("_a08_set_review_mode","neutral"),"wing restores prior mode")
            neutral_receipt(studio,13,0)
            check(state_digest(studio)==digest,"exact prior A08 material and geometry restoration")
            if i==0:await capture(studio,folder+"/neutral_restored_"+suffix+".png")
            check(studio.call("_a08_set_review_mode","wing"),"wing active before role exit")
            retired.append(weakref(studio.get("model_root")))
            studio.call("_a08_play","move")
            select_role(studio,"line")
            await process_frame
            await process_frame
            check(not studio.get("_a08_wing_requested") and not studio.get("_a08_neutral_requested") and not studio.get("_a08_camera_owned") and studio.get("_a08_tween")==null,"A08 option, camera and animation released")
            check(studio.call("_a08_entry_evidence").is_empty(),"no stale bomber receipt")
            var guard:Dictionary=studio.call("_guard_entry_evidence")
            check(guard.get("role")=="line" and guard.get("lod")==13 and guard.get("physical")==false,"ordinary Guard restored")
            check(studio.call("_guard_mask_surface_evidence").is_empty(),"no stale fourth overlay on new ordinary Guard")
            check(studio.get("camera")==camera and studio.get("preview")==viewport,"same shared native scene")
            # Test all three actual reconstruction paths on the ordinary Guard.
            var rejected_actor:Node3D=studio.get("model_root") as Node3D
            var rejected_serials:Array[int]=_seed_guard_receipts(studio)
            var old_receipts:Dictionary=studio.call("_guard_web_controls_snapshot")
            var rejected:bool=not studio.call("_infantry_review_rebuild",true,9) and studio.get("model_root")==rejected_actor and studio.call("_guard_web_controls_snapshot")==old_receipts
            check(rejected,"invalid rebuild preserves existing receipt and actor")
            var faction_serials:Array[int]=_seed_guard_receipts(studio)
            rebuilt.append(weakref(studio.get("model_root")))
            var next_faction:int=(faction+1)%8
            factions.select(next_faction)
            factions.item_selected.emit(next_faction)
            var faction_clear:bool=_guard_receipts_cleared(studio,faction_serials) and studio.get("model_root")!=rejected_actor and factions.selected==next_faction
            check(faction_clear,"actual faction rebuild clears receipts")
            var lod_serials:Array[int]=_seed_guard_receipts(studio)
            var prior_lod_actor:Node3D=studio.get("model_root") as Node3D
            rebuilt.append(weakref(prior_lod_actor))
            studio.call("_infantry_review_lod",8)
            var lod_clear:bool=_guard_receipts_cleared(studio,lod_serials) and studio.get("model_root")!=prior_lod_actor and studio.get("infantry_review_lod")==8
            check(lod_clear,"actual LOD rebuild clears receipts")
            var version_serials:Array[int]=_seed_guard_receipts(studio)
            var prior_version_actor:Node3D=studio.get("model_root") as Node3D
            rebuilt.append(weakref(prior_version_actor))
            studio.call("_infantry_review_version",false)
            var version_clear:bool=_guard_receipts_cleared(studio,version_serials) and studio.get("model_root")!=prior_version_actor and not studio.get("infantry_review_v2")
            check(version_clear,"actual revision rebuild clears receipts")
            await process_frame
            rows.append({"faction":faction,"layout":suffix,"wing_triangles":wing.get("triangles"),"neutral_triangles":neutral.get("triangles"),"guard_comparisons":4,"mask_zero_triangle_cost":true,"role_receipts_clear":role_receipts_clear,"rebuild_receipts_clear":faction_clear and lod_clear and version_clear,"rejected_rebuild_preserved":rejected,"roundtrip":true})
    var category_serials:Array[int]=_seed_guard_receipts(studio)
    studio.call("_studio_jump_category",1)
    var category_clear:bool=_guard_receipts_cleared(studio,category_serials) and studio.call("_guard_entry_evidence").is_empty() and studio.call("_guard_web_controls_snapshot").is_empty()
    check(category_clear,"synchronous Guard receipt clearance on category exit")
    await process_frame
    var retained:int=0
    for item in retired:
        if item.get_ref()!=null:retained+=1
    check(retired.size()==16 and retained==0,"all joint role roots released")
    var retained_rebuilds:int=0
    for item in rebuilt:
        if item.get_ref()!=null:retained_rebuilds+=1
    check(rebuilt.size()==24 and retained_rebuilds==0,"all replaced faction/LOD/revision roots released")
    var file:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"joint receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"retired":retired.size(),"retained":retained,"category_receipts_clear":category_clear,"rebuilt":rebuilt.size(),"retained_rebuilds":retained_rebuilds,"failures":failures},"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 WING GUARD JOINT: eight factions, two new A08 modes and four Guard comparisons isolated")
    quit(0 if failures==0 else 1)
