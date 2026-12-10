extends "res://tests/test_a08_twelve_native_studio.gd"
## Real shared Studio: highest opt-in finishes must not leak across roles.
const JointGuard=preload("res://scripts/ui/InfantryGuardMaskStudioModes.gd")
const CROSS_OUT:String="res://build/qa/a08-twelve-guard-cross-role"

func press_guard(studio:Control,label:String)->void:
    var matches:Array[Button]=[]
    for node in studio.find_children("*","Button",true,false):
        var button:=node as Button
        if button.text==label:matches.append(button)
    check(matches.size()==1,"unique Guard button "+label)
    if matches.size()==1:
        check(matches[0].is_visible_in_tree() and not matches[0].disabled,"usable Guard button")
        matches[0].pressed.emit()

func stable_guard_receipt(value:Variant)->Variant:
    # Instance IDs establish live identity during a mode cycle but cannot
    # remain equal after the actor has deliberately been retired.
    if value is Dictionary:
        var result:Dictionary={}
        for key in value:
            if key not in ["actor","mesh_id","material_id"]:
                result[key]=stable_guard_receipt(value[key])
        return result
    if value is Array:
        var result:Array=[]
        for item in value:result.append(stable_guard_receipt(item))
        return result
    return value

func guard_mode(studio:Control)->Node3D:
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"Guard mask entry")
    await process_frame
    press_guard(studio,"Casco curvo · comparar")
    press_guard(studio,"Biselado inferior · comparar")
    press_guard(studio,"Carcasa y cuello · comparar")
    for i in range(3):press_guard(studio,"Máscara 3D · comparar")
    var actor:=studio.get("model_root") as Node3D
    var proof:Dictionary=studio.call("_guard_mask_studio_evidence")
    check(JointGuard.mode(actor)==3 and proof.get("mode")=="pbr" and proof.get("parts",[]).size()==3,"actual Guard PBR")
    return actor

# Preserve the original raster gate. Collect repeated frames and a second,
# depth-isolated projection to distinguish unstable rendering from geometry.
func guard_camera_digest(studio:Control)->String:
    var cam:=studio.get("camera") as Camera3D
    var view:=studio.get("preview") as SubViewport
    var lights:Array=[]
    for node in view.find_children("*","Light3D",true,false):
        var light:=node as Light3D
        if light.is_visible_in_tree():
            lights.append([str(view.get_path_to(light)),light.global_transform,light.light_color,light.light_energy,light.shadow_enabled])
    return var_to_bytes([cam.global_transform,cam.projection,cam.keep_aspect,cam.size,cam.fov,cam.near,cam.far,cam.h_offset,cam.v_offset,view.size,lights]).hex_encode().sha256_text()

func guard_diagnostic_frames(studio:Control,folder:String,stem:String)->Dictionary:
    var cam:=studio.get("camera") as Camera3D
    var actor:=studio.get("model_root") as Node3D
    var initial:=guard_camera_digest(studio)
    await capture(studio,folder+"/"+stem+".png")
    await capture(studio,folder+"/"+stem+"_repeat.png")
    check(guard_camera_digest(studio)==initial,"camera/light state stable across frames")
    var clip:=Vector2(cam.near,cam.far)
    var minimum:float=INF
    var maximum:float=-INF
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var mesh:=node as MeshInstance3D
        if mesh.mesh==null or not mesh.is_visible_in_tree():continue
        for corner in range(8):
            var depth:float=-(cam.global_transform.affine_inverse()*mesh.to_global(mesh.get_aabb().get_endpoint(corner))).z
            minimum=minf(minimum,depth)
            maximum=maxf(maximum,depth)
    # Only use the tighter comparison if every visible geometry bound fits.
    check(minimum>0.5 and maximum<24.0,"all Guard bounds inside diagnostic clip range")
    cam.near=0.5
    cam.far=24.0
    var narrow:=guard_camera_digest(studio)
    await capture(studio,folder+"/"+stem+"_depth.png")
    check(guard_camera_digest(studio)==narrow,"diagnostic projection stable")
    cam.near=clip.x
    cam.far=clip.y
    check(guard_camera_digest(studio)==initial,"original camera restored after diagnostic")
    return {"camera":initial,"depth_camera":narrow,"near":clip.x,"far":clip.y,"min_depth":minimum,"max_depth":maximum}

func _run()->void:
    var folder:String=ProjectSettings.globalize_path(CROSS_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output")
    root.size=Vector2i(1280,720)
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    var studio:=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    var camera:=studio.get("camera") as Camera3D
    var viewport:=studio.get("preview") as SubViewport
    var common_clip:=Vector2(camera.near,camera.far)
    check(common_clip.y>24.0 and not studio.get("_guard_depth_owned"),"original shared camera")
    var factions:=studio.get("faction_picker") as OptionButton
    var retired:Array[WeakRef]=[]
    var rows:Array[Dictionary]=[]
    for layout in range(2):
        root.size=Vector2i(1280,720) if layout==0 else Vector2i(844,390)
        await process_frame
        await process_frame
        var suffix:String="desktop" if layout==0 else "mobile"
        for faction in range(8):
            var evidence_key:String="%s_f%d"%[suffix,faction]
            select_role(studio,"line")
            factions.select(faction)
            factions.item_selected.emit(faction)
            await process_frame
            var guard:=await guard_mode(studio)
            check(studio.get("_guard_depth_owned") and studio.get("_guard_depth_saved")==common_clip and Vector2(camera.near,camera.far)==Vector2(0.5,24.0),"live Guard inspection owns scoped clip")
            var guard_proof:Dictionary=studio.call("_guard_entry_evidence")
            var guard_digest:String=state_digest(studio)
            var guard_camera:=await guard_diagnostic_frames(studio,folder,"guard_"+evidence_key)
            check(not studio.call("_a08_set_review_mode","satin") and studio.get("model_root")==guard and state_digest(studio)==guard_digest,"A08 request cannot change active Guard")
            var serial:int=100+layout*8+faction
            studio.set("_guard_mask_mode_click_serial",serial)
            studio.set("_guard_mask_mode_click_receipt",{"serial":serial,"accepted":true})
            retired.append(weakref(guard))
            select_role(studio,"bomber")
            check(studio.get("_guard_mask_mode_click_receipt")=={} and studio.get("_guard_mask_mode_click_serial")==serial,"synchronous Guard receipt cleared, serial retained")
            await process_frame
            check(studio.call("_guard_entry_evidence").is_empty() and studio.call("_guard_mask_studio_evidence").is_empty() and studio.call("_guard_web_controls_snapshot").is_empty(),"no Guard report on A08")
            mode_receipt(studio,"standard",13,0)
            check(not studio.get("_guard_depth_owned") and studio.get("_a08_saved_clip")==common_clip and Vector2(camera.near,camera.far)==Vector2(0.5,24.0),"A08 owns its independent clip with original shared baseline")
            check(studio.call("_a08_set_review_mode","satin"),"highest A08 finish")
            studio.call("_a08_look","top")
            await process_frame
            var a08:=studio.get("model_root") as Node3D
            var satin_proof:=satin_receipt(studio,13,0)
            var digest:String=state_digest(studio)
            var transform:Transform3D=camera.global_transform
            var zoom:float=camera.size
            studio.call("_guard_mask_studio_mode_button")
            studio.call("_guard_mask_surface_comparison_button")
            studio.call("_guard_head_comparison_button")
            check(studio.get("model_root")==a08 and state_digest(studio)==digest and studio.call("_a08_entry_evidence")==satin_proof,"Guard actions leave A08 exact")
            check(camera.global_transform==transform and camera.size==zoom,"camera unchanged by wrong-role commands")
            await capture(studio,folder+"/satin_"+evidence_key+".png")
            studio.call("_studio_run_animation","damage_4")
            satin_receipt(studio,13,4)
            studio.call("_studio_run_animation","damage_0")
            satin_receipt(studio,13,0)
            check(state_digest(studio)==digest,"exact A08 damage restoration")
            studio.call("_a08_play","move")
            retired.append(weakref(a08))
            select_role(studio,"line")
            await process_frame
            await process_frame
            check(studio.get("_a08_ventral_level_requested")==0 and not studio.get("_a08_ventral_requested") and not studio.get("_a08_camera_owned") and studio.get("_a08_tween")==null,"A08 mode, animation and camera cleared")
            check(studio.call("_a08_entry_evidence").is_empty() and studio.call("_a08_web_controls_snapshot").is_empty(),"no A08 report on Guard")
            check(not studio.get("_guard_depth_owned") and Vector2(camera.near,camera.far)==common_clip,"ordinary Guard restores shared clip")
            var ordinary:Dictionary=studio.call("_guard_entry_evidence")
            check(ordinary.get("role")=="line" and ordinary.get("lod")==13 and ordinary.get("physical")==false and studio.call("_guard_mask_studio_evidence").is_empty(),"ordinary Guard restored")
            var guard_again:=await guard_mode(studio)
            var again:Dictionary=studio.call("_guard_entry_evidence")
            check(again.get("mask_studio_mode",{}).get("actor")!=guard_proof.get("mask_studio_mode",{}).get("actor"),"new Guard actor identity")
            for key in ["visible_triangles","visible_meshes","mask_studio_mode","head_review","lower_body_review","shell_review"]:
                check(stable_guard_receipt(again.get(key))==stable_guard_receipt(guard_proof.get(key)),"exact Guard resource re-entry "+key)
            check(state_digest(studio)==guard_digest,"exact Guard mesh arrays, material properties, textures, pose and visibility after rebuild")
            var restored_camera:=await guard_diagnostic_frames(studio,folder,"guard_restored_"+evidence_key)
            check(guard_camera==restored_camera,"exact cross-role Guard camera, lights and depth bounds")
            retired.append(weakref(guard_again))
            select_role(studio,"bomber")
            await process_frame
            mode_receipt(studio,"standard",13,0)
            check(studio.call("_a08_set_review_mode","satin"),"A08 re-entry")
            studio.call("_a08_look","top")
            await process_frame
            satin_receipt(studio,13,0)
            check(state_digest(studio)==digest,"exact A08 re-entry")
            check(studio.get("camera")==camera and studio.get("preview")==viewport,"same shared camera and viewport")
            await capture(studio,folder+"/restored_"+evidence_key+".png")
            retired.append(weakref(studio.get("model_root")))
            rows.append({"faction":faction,"layout":suffix,"guard_mode":"pbr","a08_mode":"satin","roundtrip":true,"guard_digest":guard_digest,"a08_digest":digest,"guard_camera":guard_camera,"restored_camera":restored_camera})
    select_role(studio,"line")
    await process_frame
    await process_frame
    check(Vector2(camera.near,camera.far)==common_clip and not studio.get("_guard_depth_owned"),"after complete matrix ordinary shared camera")
    var guard:=await guard_mode(studio)
    var lifecycle:Array[Dictionary]=[]
    for layout in [Vector2i(1280,720),Vector2i(844,390)]:
        root.size=layout
        await process_frame
        await process_frame
        for focus in [false,true]:
            studio.call("_infantry_review_focus",focus)
            for angle in [0.0,90.0,180.0,270.0]:
                studio.call("_infantry_review_look",angle,"QA")
                for zoom in [0.5,1.0,2.0]:
                    studio.set("_zoom",zoom)
                    studio.call("_update_camera")
                    check(studio.get("_guard_depth_owned") and Vector2(camera.near,camera.far)==Vector2(0.5,24.0),"valid range for focus/yaw/zoom/resize")
                    lifecycle.append({"layout":str(layout),"focus":focus,"yaw":angle,"zoom":zoom})
        studio.call("_infantry_review_focus",false)
    # Force a visible mesh outside the conservative envelope, then repair it.
    var chosen:MeshInstance3D
    for node in guard.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if part.mesh!=null and part.is_visible_in_tree():
            chosen=part
            break
    check(chosen!=null,"visible Guard support")
    if chosen!=null:
        var saved:Transform3D=chosen.global_transform
        chosen.global_position=camera.global_position-camera.global_transform.basis.z*30.0
        studio.call("_guard_depth_sync")
        check(not studio.get("_guard_depth_owned") and Vector2(camera.near,camera.far)==common_clip,"fail safe if a visible mesh exceeds envelope")
        chosen.global_transform=saved
        studio.call("_guard_depth_sync")
        check(studio.get("_guard_depth_owned") and Vector2(camera.near,camera.far)==Vector2(0.5,24.0),"reacquire after geometry restored")
    studio.call("_infantry_review_lod",13)
    await process_frame
    check(not studio.get("_guard_depth_owned") and Vector2(camera.near,camera.far)==common_clip,"LOD exit restores exact original clip")
    guard=await guard_mode(studio)
    check(studio.get("_guard_depth_owned"),"inspection re-entry after LOD")
    studio.call("_studio_jump_category",1)
    await process_frame
    check(not studio.get("_guard_depth_owned") and Vector2(camera.near,camera.far)==common_clip,"building category restores exact original clip")
    studio.call("_studio_jump_category",0)
    await process_frame
    check(not studio.get("_guard_depth_owned") and Vector2(camera.near,camera.far)==common_clip,"return to shared unit camera")
    var retained:int=0
    for ref in retired:
        if ref.get_ref()!=null:retained+=1
    check(rows.size()==16 and retired.size()==64 and retained==0,"all replaced high-mode actors released")
    var file:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"clip_lifecycle":lifecycle,"common_clip":[common_clip.x,common_clip.y],"retired":retired.size(),"retained":retained,"failures":failures},"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 TWELVE GUARD CROSS ROLE: 16 faction-layout pairs, 64 retired actors, zero retained")
    quit(0 if failures==0 else 1)
