extends "res://tests/test_guard_footwear_integrated.gd"
const Preset=preload("res://scripts/ui/InfantryGuardBodyPreset.gd")
const PRESET_OUT:String="res://build/qa/guard-body-preset"

func _meta(actor:Node3D)->Dictionary:
    var d:Dictionary={}
    for key in Preset.FLAGS+Preset.BANKS+[Preset.FLAG]:
        if actor.has_meta(key):d[key]=actor.get_meta(key)
    return d

func _preset_frame(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(PRESET_OUT+"/"+label+".png")==OK,"preset capture")
    return im.get_data()

# Count only the actual PBR resources, not geometric-only bevel/badge/toe edits.
func _preset_pbr_labels()->Array[String]:
    var labels:Array[String]=[]
    for group in [Panels.PIECES,Soles.PIECES,Exterior.PIECES,[Exterior.CONTACT],[Chest.PLATE],[Textile.BODY],LegsPBR.PIECES,ClothPBR.PIECES,Upper.PIECES,Preset.Arm.PIECES]:
        for label in group:labels.append(label)
    return labels

func _preset_body_state(actor:Node3D,labels:Array[String])->Dictionary:
    var names:Array[String]=labels.duplicate()
    for group in [Lower.PIECES.keys(),Knee.PIECES,Toe.PIECES]:
        for label in group:
            if not names.has(label):names.append(label)
    var all_parts:Dictionary=_state(actor)
    var result:Dictionary={}
    for label in names:
        var p:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
        if not is_instance_valid(p):return {}
        var path:String=str(actor.get_path_to(p))
        if not all_parts.has(path):return {}
        result[path]=all_parts[path]
    return result

func _preset_lifecycle(studio:Control,labels:Array[String])->Dictionary:
    var actor:Node3D=studio.model_root
    var id:int=actor.get_instance_id()
    check(_press_equipment(studio,"Cuerpo completo · acabado") and Preset.mask(actor)==Preset.FULL,"lifecycle preset on")
    var body:Dictionary=_preset_body_state(actor,labels)
    var metadata:Dictionary=_meta(actor)
    var head_steps:int=0
    for variant in [0,1,2]:
        var changed:bool=studio.call("_guard_grip_compare",true,true,true,true,true,true,variant)
        var exact:bool=changed and studio.model_root==actor and Preset.mask(actor)==Preset.FULL and not body.is_empty() and _preset_body_state(actor,labels)==body and _meta(actor)==metadata
        check(exact,"facial variant preserves body bank "+str(variant))
        if exact:head_steps+=1
    var active_receipt:Dictionary=studio.call("_guard_web_controls_snapshot").get("last_body_preset_selection",{})
    check(active_receipt.get("actor")==str(id) and active_receipt.get("accepted")==true,"active receipt owner")
    # A real faction selection rebuilds the inspection model. Old banks must
    # not migrate to a different palette or imply the preset is still active.
    var faction:int=(int(studio.get("_faction"))+1)%8
    studio.call("_on_faction",faction)
    var replacement:Node3D=studio.model_root
    var snap:Dictionary=studio.call("_guard_web_controls_snapshot")
    var faction_ok:bool=replacement.get_instance_id()!=id and Preset.mask(replacement)==0 and _meta(replacement).is_empty() and snap.get("last_body_preset_selection",{}).is_empty() and snap.get("last_arm_textile_selection",{}).is_empty() and snap.get("body_preset",{}).get("actor")==str(replacement.get_instance_id())
    check(faction_ok,"new faction has no stale preset bank or receipt")
    var new_base:Dictionary=_state(replacement)
    check(_press_equipment(studio,"Cuerpo completo · acabado") and Preset.mask(replacement)==Preset.FULL,"new faction preset")
    var fresh:Dictionary=studio.call("_guard_web_controls_snapshot").get("last_body_preset_selection",{})
    check(fresh.get("actor")==str(replacement.get_instance_id()) and int(fresh.get("serial",-1))>int(active_receipt.get("serial",-1)),"new owner, monotonic receipt")
    check(_press_equipment(studio,"Cuerpo completo · acabado") and _state(replacement)==new_base,"new faction exact restore")
    check(_press_equipment(studio,"Cuerpo completo · acabado"),"activate before LOD change")
    studio.call("_infantry_review_lod",13)
    var detail:Node3D=studio.model_root
    snap=studio.call("_guard_web_controls_snapshot")
    var lod_ok:bool=detail!=replacement and Preset.mask(detail)==0 and _meta(detail).is_empty() and not Preset.toggle(detail) and snap.get("last_body_preset_selection",{}).is_empty() and snap.get("body_preset",{}).get("available")==false
    check(lod_ok,"LOD13 excludes inspection preset and clears receipt")
    studio.call("_display_role","infantry_engineer")
    var role_ok:bool=studio.call("_guard_web_controls_snapshot").is_empty() and not Preset.toggle(studio.model_root)
    check(role_ok,"specialist isolated after Guard selection")
    return {"head_steps":head_steps,"faction_reset":faction_ok,"lod_reset":lod_ok,"role_isolation":role_ok}

# Preserve the complete finish during the actual animation dispatcher and
# damage stages. Parent rig motion may change local transforms; resource
# identity must not. Do not require a destroyed actor to keep every mesh visible.
func _preset_animated_resources(actor:Node3D,inventory:Dictionary)->bool:
    if Preset.mask(actor)!=Preset.FULL:return false
    for item in inventory.get("parts",[]):
        var part:MeshInstance3D=actor.find_child(item["name"],true,false) as MeshInstance3D
        if not is_instance_valid(part) or part.mesh==null or not part.material_override is StandardMaterial3D:return false
        var mat:StandardMaterial3D=part.material_override as StandardMaterial3D
        if str(part.get_instance_id())!=item["id"] or str(part.mesh.get_instance_id())!=item["mesh"] or str(mat.get_instance_id())!=item["material"]:return false
        var maps:Array[String]=[]
        for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
            maps.append(str(tex.get_instance_id()) if is_instance_valid(tex) else "")
        if maps!=item["maps"] or mat.normal_enabled!=item["normal_enabled"]:return false
        if mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_color.a<.999:return false
    return inventory.get("parts",[]).size()==29

func _preset_animation_matrix(actor:Node3D,inventory:Dictionary)->Dictionary:
    var poses:int=0
    var damage_states:int=0
    var max_wrist:float=0.0
    var max_elbow:float=0.0
    var start:int=failures
    for stage in range(5):
        check(Family.set_damage(actor,stage),"full preset damage "+str(stage))
        check(_preset_animated_resources(actor,inventory),"full preset resources survive damage "+str(stage))
        damage_states+=1
        # At maximum damage inspect identity only: the destroyed pose does
        # not promise live hand contact. Keep normal animation at D0 and D2.
        if stage not in [0,2]:continue
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    # "damage" may itself advance the visual damage stage.
                    # Establish the intended D0/D2 before every sample;
                    # do not accidentally test later motions as a corpse.
                    check(Family.set_damage(actor,stage) and Family.damage_stage(actor)==stage,"pose fixture damage")
                    check(Models.pose_model("line",actor,kind,phase,heading),"full preset pose "+kind)
                    var expected_stage:int=maxi(stage,clampi(ceili(phase*4.0),0,4)) if kind=="damage" else stage
                    check(Family.damage_stage(actor)==expected_stage,"visual damage transition")
                    var contact:Dictionary=_error(actor)
                    var wrist:float=float(contact.get("wrist",1.0))
                    var elbow:float=float(contact.get("elbow",1.0))
                    max_wrist=maxf(max_wrist,wrist)
                    max_elbow=maxf(max_elbow,elbow)
                    check(wrist<1e-5 and elbow<1e-5,"full preset grip "+kind)
                    check(_preset_animated_resources(actor,inventory),"full preset resource identity "+kind)
                    poses+=1
    # The complete PBR actor must also stay fallen when late visual
    # notifications arrive. Exercise the inherited real rig contract,
    # then verify that all twelve layers and all their resources survive.
    var terminal:Dictionary=_terminal_damage_contract(actor)
    check(terminal.get("passed")==true and terminal.get("late_actions")==33 and terminal.get("casing_absent")==true,"full preset terminal contract")
    check(Preset.mask(actor)==Preset.FULL and _preset_animated_resources(actor,inventory),"terminal keeps full resource identity")
    return {"poses":poses,"damage_states":damage_states,"terminal":terminal,"max_wrist":max_wrist,"max_elbow":max_elbow,"passed":failures==start}

func _preset_budget_valid(receipt:Dictionary)->bool:
    return not receipt.is_empty() and receipt.get("atlases",[]).size()==13 and receipt.get("textures",[]).size()==39 and receipt.get("bytes")==1987895

# A simultaneous second faction must own a separate set of review resources.
# Check real resource identities and retirement, not estimates of device VRAM.
func _preset_paired_resources(labels:Array[String])->Dictionary:
    var a:Node3D=Models.build("line",0,true,8)
    var b:Node3D=Models.build("line",7,true,8)
    root.add_child(a)
    root.add_child(b)
    for actor in [a,b]:
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor):
            check(false,"paired certified base");a.free();b.free();return {}
    var base_a:Dictionary=_state(a)
    var base_b:Dictionary=_state(b)
    if not Preset.toggle(a) or not Preset.toggle(b):
        check(false,"paired full activation");a.free();b.free();return {}
    var active_b:Dictionary=_state(b)
    var ra:Dictionary=_budget(a,labels,base_a)
    var rb:Dictionary=_budget(b,labels,base_b)
    if not _preset_budget_valid(ra) or not _preset_budget_valid(rb):
        check(false,"paired PBR budget");a.free();b.free();return {}
    var shared:int=0
    for id in ra["textures"]:
        if id in rb["textures"]:shared+=1
    check(shared==0,"separate faction textures")
    check(Preset.toggle(a) and _state(a)==base_a and _state(b)==active_b,"peer state unchanged after restore")
    var refs_a:Array=ra["weak"]
    var refs_b:Array=rb["weak"]
    a.free()
    await process_frame
    await process_frame
    var retired:int=0
    var live:int=0
    for item in refs_a:
        if item.get_ref()!=null:retired+=1
    for item in refs_b:
        if item.get_ref()!=null:live+=1
    check(retired==0 and live==refs_b.size() and _state(b)==active_b,"retired bank released, peer preserved")
    check(Preset.toggle(b) and _state(b)==base_b,"peer exact restore")
    b.free()
    await process_frame
    await process_frame
    var remaining:int=0
    for item in refs_b:
        if item.get_ref()!=null:remaining+=1
    check(remaining==0,"peer bank released")
    return {"shared_textures":shared,"first_retained":retired,"peer_live":live,"peer_tracked":refs_b.size(),"peer_retained":remaining,"combined_payload_bytes":ra["bytes"]+rb["bytes"]}

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PRESET_OUT))==OK,"output")
    var rows:Array[Dictionary]=[]
    var labels:Array[String]=_preset_pbr_labels()
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not Preset.toggle(actor),"tactical default excluded")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor):
            check(false,"certified base");actor.free();continue
        var row_start:int=failures
        var base:Dictionary=_state(actor)
        var tris:int=_visible_triangles(actor)
        actor.set_meta(Toe.BANK,{"rows":[]})
        var cold_bad:Dictionary=_meta(actor)
        check(not Preset.toggle(actor) and _state(actor)==base and _meta(actor)==cold_bad and Preset.mask(actor)==0,"cold failure removes all new banks")
        actor.remove_meta(Toe.BANK)
        check(Preset.status_text(actor)=="Acabados: 0/12 · selección libre","initial readout")
        check(Preset.mask(actor)==0 and Preset.toggle(actor) and Preset.mask(actor)==Preset.FULL,"cold full body")
        check(Preset.status_text(actor)=="Acabados: 12/12 · restaurar 0","full readout")
        var full:Dictionary=_state(actor)
        var inventory:Dictionary=Preset.part_evidence(actor)
        check(inventory.get("mask")==Preset.FULL and inventory.get("parts",[]).size()==29 and inventory.get("unique_textures")==39,"real full preset resource inventory")
        var budget:Dictionary=_budget(actor,labels,base)
        check(_preset_budget_valid(budget),"exact full preset PBR payload")
        check(_visible_triangles(actor)==tris+212-256+Exterior.EXTRA_TRIANGLES+32*Lower.PIECES.size(),"full budget including lower bevel")
        check(Preset.toggle(actor) and Preset.mask(actor)==0 and _state(actor)==base,"cold exact restore")
        check(Preset.toggle(actor) and _state(actor)==full and Preset.toggle(actor) and _state(actor)==base,"warm exact restore")
        check(Lower.select(actor,true) and LegsPBR.select(actor,true) and ClothPBR.select(actor,true) and Knee.select(actor,true),"mixed state")
        var mixed:Dictionary=_state(actor)
        var mixed_mask:int=Preset.mask(actor)
        check(Preset.toggle(actor) and _state(actor)==full and Preset.toggle(actor) and _state(actor)==mixed and Preset.mask(actor)==mixed_mask,"exact prior mix")
        check(Preset.toggle(actor) and Toe.select(actor,false) and Preset.toggle(actor) and _state(actor)==mixed,"manual edit while preset active restores saved mix")
        check(Knee.select(actor,false) and ClothPBR.select(actor,false) and LegsPBR.select(actor,false) and Lower.select(actor,false) and _state(actor)==base,"base again")
        check(Preset.Arm.select(actor,true),"arm textile alone")
        check(Preset.status_text(actor)=="Acabados: 1/12 · selección libre","independent arm readout")
        var arm_only:Dictionary=_state(actor)
        check(Preset.toggle(actor) and _state(actor)==full and Preset.toggle(actor) and _state(actor)==arm_only,"arm-first preset compatibility")
        check(Preset.Arm.select(actor,false) and _state(actor)==base,"restore arm-only")
        check(ClothPBR.select(actor,true),"uniform without lower bevel")
        var cloth_only:Dictionary=_state(actor)
        check(Preset.toggle(actor) and _state(actor)==full and Preset.toggle(actor) and _state(actor)==cloth_only,"uniform-first preset compatibility")
        check(ClothPBR.select(actor,false) and _state(actor)==base,"restore uniform-only")
        # Every warm bank must reject corruption and roll back all prior edits.
        var rollback_count:int=0
        for key in Preset.BANKS:
            var bank:Variant=actor.get_meta(key)
            actor.set_meta(key,{"rows":[]})
            var bad:Dictionary=_meta(actor)
            var rolled_back:bool=not Preset.toggle(actor) and _meta(actor)==bad and _state(actor)==base and Preset.mask(actor)==0
            check(rolled_back,"atomic failed activation "+key)
            if rolled_back:rollback_count+=1
            actor.set_meta(key,bank)
        actor.set_meta(Preset.FLAGS[0],1)
        var invalid_flag:Dictionary=_meta(actor)
        check(Preset.mask(actor)==-1 and not Preset.toggle(actor) and _meta(actor)==invalid_flag and _state(actor)==base,"nonboolean layer flag rejected")
        actor.remove_meta(Preset.FLAGS[0])
        check(Preset.toggle(actor) and _state(actor)==full,"recover")
        var warm_budget:Dictionary=_budget(actor,labels,base)
        var reuse:bool=_preset_budget_valid(budget) and _preset_budget_valid(warm_budget) and warm_budget.get("textures")==budget.get("textures") and warm_budget.get("atlases")==budget.get("atlases")
        check(reuse and Preset.part_evidence(actor)==inventory,"exact PBR resource reuse after failed transactions")
        # A failure late in reverse order must restore all already removed layers.
        var lower_bank:Variant=actor.get_meta(Lower.BANK)
        actor.set_meta(Lower.BANK,{"rows":[]})
        var reverse_bad:Dictionary=_meta(actor)
        var reverse_ok:bool=not Preset.toggle(actor) and _meta(actor)==reverse_bad and _state(actor)==full and Preset.mask(actor)==Preset.FULL
        check(reverse_ok,"atomic failed restoration")
        actor.set_meta(Lower.BANK,lower_bank)
        var saved:Variant=actor.get_meta(Preset.FLAG)
        actor.set_meta(Preset.FLAG,{"actor":actor.get_instance_id(),"mask":-1})
        var invalid:Dictionary=_meta(actor)
        check(not Preset.toggle(actor) and _state(actor)==full and _meta(actor)==invalid,"malformed restore rejected")
        check(Preset.status_text(actor).ends_with("restauración no válida"),"corrupt restore not advertised")
        actor.set_meta(Preset.FLAG,saved)
        check(Preset.toggle(actor) and _state(actor)==base,"recovery restore")
        check(Preset.toggle(actor) and _state(actor)==full,"activate for animation matrix")
        var animated:Dictionary=_preset_animation_matrix(actor,inventory)
        rows.append({"faction":faction,"animation":animated,"mixed_mask":mixed_mask,"atomic_rollback":rollback_count==Preset.BANKS.size() and reverse_ok,"warm_exact":failures==row_start,"manual_edit_restored":failures==row_start,"rollback_banks":rollback_count,"reverse_rollback":reverse_ok,"texture_sets":budget.get("atlases",[]).size(),"texture_count":budget.get("textures",[]).size(),"texture_bytes":budget.get("bytes",-1),"warm_texture_reuse":reuse})
        actor.free()
    var paired:Dictionary=await _preset_paired_resources(labels)
    root.size=Vector2i(1280,720)
    var scene:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:quit(1);return
    var studio:Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    studio.call("_display_role","line")
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"native studio")
    await process_frame
    await process_frame
    studio.set_process(false)
    var actor:Node3D=studio.model_root
    var view:SubViewport=studio.preview
    var camera:Camera3D=studio.camera
    var original:Dictionary=_state(actor)
    var pose:Transform3D=camera.global_transform
    var zoom:float=camera.size
    var readout:Label=studio.get("_guard_body_readout") as Label
    check(is_instance_valid(readout) and readout.is_visible_in_tree() and readout.text=="Acabados: 0/12 · selección libre","visible initial native readout")
    # This fixture explicitly chose experimental lower mask variant 2.
    # Its facial edition remains visible; the separate readout describes body layers.
    var face_edition:String=studio.call("_infantry_review_edition")
    check(face_edition=="V2 LOD8 · máscara inferior (experimental)","actual experimental facial edition")
    var before:PackedByteArray=await _preset_frame(view,"body_original")
    check(_press_equipment(studio,"Cuerpo completo · acabado") and Preset.mask(actor)==Preset.FULL,"native full preset")
    check(readout.text=="Acabados: 12/12 · restaurar 0","visible active native readout")
    check(studio.call("_infantry_review_edition")==face_edition,"experimental face edition preserved with full body")
    var activation:Dictionary=studio.call("_guard_web_controls_snapshot").get("last_body_preset_selection",{})
    check(activation.get("accepted")==true and activation.get("requested")==true and activation.get("active")==true and activation.get("before_mask")==0 and activation.get("after_mask")==Preset.FULL and activation.get("same_actor")==true and activation.get("same_camera")==true and activation.get("same_viewport")==true,"actual preset activation receipt")
    var after:PackedByteArray=await _preset_frame(view,"body_candidate")
    check(before!=after and not after.is_empty(),"real changed frame")
    check(_press_equipment(studio,"Cuerpo completo · acabado") and _state(actor)==original,"native exact restore")
    check(readout.text=="Acabados: 0/12 · selección libre","visible restored native readout")
    check(studio.call("_infantry_review_edition")==face_edition,"experimental face edition preserved after restore")
    var restoration:Dictionary=studio.call("_guard_web_controls_snapshot").get("last_body_preset_selection",{})
    check(restoration.get("serial",-1)==int(activation.get("serial",-2))+1 and restoration.get("accepted")==true and restoration.get("requested")==false and restoration.get("active")==false and restoration.get("before_mask")==Preset.FULL and restoration.get("after_mask")==0 and restoration.get("same_actor")==true and restoration.get("same_camera")==true and restoration.get("same_viewport")==true,"actual preset restoration receipt")
    var restored:PackedByteArray=await _preset_frame(view,"body_restored")
    check(before==restored and camera.global_transform==pose and camera.size==zoom and studio.model_root==actor and studio.preview==view,"exact raster and camera")
    studio.set_process(true)
    root.size=Vector2i(844,390)
    await process_frame
    await process_frame
    check(studio.call("_guard_web_controls_snapshot").get("buttons",{}).get("body_preset",{}).get("label_fits")==true,"mobile label")
    check(_press_equipment(studio,"Cuerpo completo · acabado") and Preset.mask(actor)==Preset.FULL,"mobile full preset")
    check(readout.text=="Acabados: 12/12 · restaurar 0" and readout.size.x<=readout.get_parent().size.x,"mobile readout width")
    check(_press_equipment(studio,"Cuerpo completo · acabado") and Preset.mask(actor)==0,"mobile restore")
    root.size=Vector2i(1280,720)
    await process_frame
    await process_frame
    studio.set_process(false)
    var lifecycle:Dictionary=_preset_lifecycle(studio,labels)
    check(not studio.call("_studio_apply_guard_entry","cuerpo-completo"),"direct entry cannot affect specialist")
    studio.call("_display_role","line")
    check(studio.call("_studio_apply_guard_entry","cuerpo-completo"),"explicit full entry")
    var direct_actor:Node3D=studio.model_root
    var direct_inventory:Dictionary=Preset.part_evidence(direct_actor)
    var direct_meta:Dictionary=_meta(direct_actor)
    check(Preset.mask(direct_actor)==Preset.FULL and direct_actor.has_meta(Preset.FLAG),"direct full preset installed")
    check(studio.call("_infantry_review_edition")=="V2 LOD8 · cuerpo 12/12","full edition from live base-face actor")
    check(studio.call("_guard_web_controls_snapshot").get("last_body_preset_selection",{}).is_empty(),"direct entry is not a native click")
    check(studio.call("_studio_apply_guard_entry"," CUERPO-COMPLETO ") and studio.model_root==direct_actor and Preset.part_evidence(direct_actor)==direct_inventory and _meta(direct_actor)==direct_meta,"idempotent full entry")
    check(Preset.Arm.select(direct_actor,false),"manual partial edit")
    check(studio.call("_infantry_review_edition")=="V2 LOD8 · cuerpo 11/12","partial edition does not advertise full body")
    var partial:Dictionary=_state(direct_actor)
    var partial_meta:Dictionary=_meta(direct_actor)
    check(not studio.call("_studio_apply_guard_entry","cuerpo-completo") and not studio.call("_studio_apply_guard_entry","unknown") and _state(direct_actor)==partial and _meta(direct_actor)==partial_meta,"direct entry preserves partial saved state")
    check(_press_equipment(studio,"Cuerpo completo · acabado") and Preset.mask(direct_actor)==0,"native restore after direct entry")
    check(studio.call("_infantry_review_edition")=="V2 LOD8 · protección facial (revisión)","restored edition from live base-face actor")
    # Exercise the real Studio actions on the same opt-in actor. A late
    # animation must not create a tween or announce a successful attack.
    check(_press_equipment(studio,"Cuerpo completo · acabado") and Preset.mask(direct_actor)==Preset.FULL,"studio terminal full preset")
    # Stopping is not repairing. Exercise both real stop entry points at
    # every persistent damage stage before the existing terminal checks.
    var guard_flash:Node3D=direct_actor.find_child("V2_DestelloDisparo3D",true,false) as Node3D
    var guard_rig:Node3D=direct_actor.find_child("Infanteria_3D",true,false) as Node3D
    var damage_inventory:Dictionary=Preset.part_evidence(direct_actor)
    for damage in range(5):
        for stop_route in ["catalog","inherited"]:
            studio.call("_studio_run_animation","damage_%d"%damage)
            if damage<4:
                studio.call("_studio_run_animation","attack")
                studio.call("_guard_pose_tick",.35,"attack",weakref(direct_actor),studio._guard_motion_serial)
            if stop_route=="catalog":studio.call("_studio_run_animation","stop")
            else:studio.call("_stop_animation")
            check(Family.damage_stage(direct_actor)==damage and studio._infantry_tween==null,"stop preserves D%d %s"%[damage,stop_route])
            check(_preset_animated_resources(direct_actor,damage_inventory) and is_instance_valid(guard_flash) and not guard_flash.visible,"stop preserves finish and clears flash D%d %s"%[damage,stop_route])
            if damage==4:
                check(is_instance_valid(guard_rig) and is_equal_approx(guard_rig.rotation_degrees.z,-74.0),"stop leaves terminal pose "+stop_route)
    studio.call("_studio_run_animation","damage_4")
    var terminal_inventory:Dictionary=Preset.part_evidence(direct_actor)
    var terminal_state:Dictionary=Grip._pose_snapshot(direct_actor)
    var terminal_parts:Dictionary=_state(direct_actor)
    var terminal_rig:Node3D=direct_actor.find_child("Infanteria_3D",true,false) as Node3D
    var terminal_flash:Node3D=direct_actor.find_child("V2_DestelloDisparo3D",true,false) as Node3D
    check(Family.damage_stage(direct_actor)==4 and is_instance_valid(terminal_rig) and is_equal_approx(terminal_rig.rotation_degrees.z,-74.0) and is_instance_valid(terminal_flash) and not terminal_flash.visible,"real Studio D4 selection")
    for action in ["move","aim","attack","capture","hit_bullet"]:
        studio.call("_studio_run_animation",action)
        check(studio._infantry_tween==null and studio.status_label.text=="Guardia · D4 destruido · restaurar D0","blocked Studio action "+action)
        check(Grip._pose_snapshot(direct_actor)==terminal_state and _state(direct_actor)==terminal_parts and Preset.part_evidence(direct_actor)==terminal_inventory,"blocked action nonmutating "+action)
    studio.call("_studio_run_animation","damage_0")
    check(Family.damage_stage(direct_actor)==0 and is_zero_approx(terminal_rig.rotation_degrees.z) and Preset.mask(direct_actor)==Preset.FULL,"explicit Studio D0 reset")
    studio.call("_studio_run_animation","attack")
    check(studio._infantry_tween!=null and studio._infantry_tween.is_valid() and studio.status_label.text.contains("cuerpo 12/12"),"living animation available after explicit reset")
    # A paused command cannot be resumed over a newer request, even on
    # the same actor. Invoke the old callback directly as a negative control.
    # Godot 4.3 Tween.kill() sets running=false/dead=true; SceneTree clears
    # valid on the following tween-processing pass. Keep references to every
    # deliberately paused tween and require actual removal, not just a stop.
    var retired_motions:Array[Tween]=[]
    var old_motion:Tween=studio._infantry_tween
    var old_serial:int=studio._guard_motion_serial
    var old_actor:WeakRef=weakref(direct_actor)
    if old_motion!=null:old_motion.pause()
    studio.call("_studio_run_animation","move")
    check(old_motion!=null and not old_motion.is_running() and studio._infantry_tween!=old_motion and studio._guard_motion_serial>old_serial,"paused Guard command replaced")
    if old_motion!=null:retired_motions.append(old_motion)
    var live_pose:Dictionary=Grip._pose_snapshot(direct_actor)
    var live_parts:Dictionary=_state(direct_actor)
    studio.call("_guard_pose_tick",.375,"attack",old_actor,old_serial)
    check(Grip._pose_snapshot(direct_actor)==live_pose and _state(direct_actor)==live_parts,"stale same-actor callback ignored")
    var active_motion:Tween=studio._infantry_tween
    var active_serial:int=studio._guard_motion_serial
    if active_motion!=null:active_motion.pause()
    studio.call("_studio_run_animation","stop")
    check(active_motion!=null and not active_motion.is_running() and studio._infantry_tween==null and studio._guard_motion_serial>active_serial,"stop cancels paused Guard command")
    if active_motion!=null:retired_motions.append(active_motion)
    studio.call("_studio_run_animation","attack")
    var replaced_motion:Tween=studio._infantry_tween
    var replaced_serial:int=studio._guard_motion_serial
    if replaced_motion!=null:replaced_motion.pause()
    check(studio.call("_infantry_review_rebuild",true,8),"replace Guard while animation paused")
    var replacement:Node3D=studio.model_root
    check(replaced_motion!=null and not replaced_motion.is_running() and studio._infantry_tween==null and replacement!=direct_actor,"rebuild cancels paused Guard command")
    if replaced_motion!=null:retired_motions.append(replaced_motion)
    var replacement_pose:Dictionary=Grip._pose_snapshot(replacement)
    var replacement_parts:Dictionary=_state(replacement)
    studio.call("_guard_pose_tick",.375,"attack",old_actor,replaced_serial)
    check(Grip._pose_snapshot(replacement)==replacement_pose and _state(replacement)==replacement_parts,"old actor callback cannot animate replacement")
    studio.call("_studio_run_animation","attack")
    var role_motion:Tween=studio._infantry_tween
    var role_serial:int=studio._guard_motion_serial
    if role_motion!=null:role_motion.pause()
    var prior_role:WeakRef=weakref(replacement)
    studio.call("_display_role","infantry_medic")
    var specialist:Node3D=studio.model_root
    var specialist_state:Dictionary=_state(specialist)
    studio.call("_guard_pose_tick",.375,"attack",prior_role,role_serial)
    check(role_motion!=null and not role_motion.is_running() and studio._infantry_tween==null and _state(specialist)==specialist_state,"Guard callback cannot animate specialist")
    if role_motion!=null:retired_motions.append(role_motion)
    # Both the inherited stop action and category navigation use a
    # different entry point from the Studio animation catalog.
    studio.call("_display_role","line")
    check(studio.call("_studio_apply_guard_entry","cuerpo-completo"),"Guard before inherited stop")
    var stop_actor:Node3D=studio.model_root
    studio.call("_studio_run_animation","attack")
    var legacy_motion:Tween=studio._infantry_tween
    var legacy_serial:int=studio._guard_motion_serial
    if legacy_motion!=null:legacy_motion.pause()
    studio.call("_stop_animation")
    check(legacy_motion!=null and not legacy_motion.is_running() and studio._infantry_tween==null and studio._guard_motion_serial>legacy_serial,"inherited stop cancels paused Guard")
    if legacy_motion!=null:retired_motions.append(legacy_motion)
    var stopped_pose:Dictionary=Grip._pose_snapshot(stop_actor)
    var stopped_parts:Dictionary=_state(stop_actor)
    studio.call("_guard_pose_tick",.375,"attack",weakref(stop_actor),legacy_serial)
    check(Grip._pose_snapshot(stop_actor)==stopped_pose and _state(stop_actor)==stopped_parts and Preset.mask(stop_actor)==Preset.FULL,"inherited stop rejects stale callback and preserves finish")
    for target in [0,1]:
        studio.call("_studio_jump_category",0)
        studio.call("_display_role","line")
        check(studio.call("_studio_apply_guard_entry","cuerpo-completo"),"Guard before category "+str(target))
        var category_actor:Node3D=studio.model_root
        check(_press_equipment(studio,"Cuerpo completo · acabado"),"receipt before category "+str(target))
        check(not studio.get("_guard_body_preset_click_receipt").is_empty(),"live receipt before category")
        studio.call("_studio_run_animation","attack")
        var category_motion:Tween=studio._infantry_tween
        var category_serial:int=studio._guard_motion_serial
        var category_owner:WeakRef=weakref(category_actor)
        if category_motion!=null:category_motion.pause()
        studio.call("_studio_jump_category",target)
        var category_replacement:Node3D=studio.model_root
        check(category_motion!=null and not category_motion.is_running() and studio._infantry_tween==null and studio._guard_motion_serial>category_serial,"category cancels paused Guard "+str(target))
        if category_motion!=null:retired_motions.append(category_motion)
        check(category_replacement!=category_actor and studio.category_picker.selected==target and studio.get("_guard_body_preset_click_receipt").is_empty(),"category clears old actor and receipt "+str(target))
        var replacement_before:Dictionary=_state(category_replacement)
        studio.call("_guard_pose_tick",.375,"attack",category_owner,category_serial)
        check(_state(category_replacement)==replacement_before,"stale Guard callback cannot animate category "+str(target))
        await process_frame
    # Negative control: an ordinary paused tween survives processing, so
    # a retired animation cannot pass merely because all tweens disappear.
    var paused_control:Tween=studio.create_tween()
    paused_control.tween_interval(5.0)
    paused_control.pause()
    await process_frame
    await process_frame
    var processed:Array[Tween]=get_processed_tweens()
    check(paused_control.is_valid() and not paused_control.is_running() and processed.has(paused_control),"paused negative control remains registered")
    var retired_count:int=0
    for motion in retired_motions:
        var removed:bool=not motion.is_valid() and not processed.has(motion)
        check(removed,"killed paused Guard tween removed by SceneTree")
        if removed:retired_count+=1
    check(retired_motions.size()==7 and retired_count==7,"all seven replaced or stopped Guard tweens retired")
    paused_control.kill()
    await process_frame
    await process_frame
    check(not paused_control.is_valid() and not get_processed_tweens().has(paused_control),"negative control cleanup")
    # The legacy comparison has no physical grip flag but must also retain
    # damage when the user stops instead of selecting explicit repair.
    studio.call("_studio_jump_category",0)
    studio.call("_display_role","line")
    check(studio.call("_infantry_review_rebuild",false,8),"legacy Guard comparison")
    var legacy_actor:Node3D=studio.model_root
    studio.call("_studio_run_animation","damage_4")
    studio.call("_studio_run_animation","stop")
    check(Family.damage_stage(legacy_actor)==4,"legacy stop does not repair")
    studio.call("_stop_animation")
    check(Family.damage_stage(legacy_actor)==4,"legacy inherited stop does not repair")
    # Switching revisions at D4 must preserve the fallen posture, not just
    # the metadata. Neither the legacy V1 nor the non-contact V2 may fire.
    for latest in [false,true,false]:
        check(studio.call("_infantry_review_rebuild",latest,13 if latest else 8),"rebuild destroyed Guard comparison")
        var comparison_actor:Node3D=studio.model_root
        var comparison_rig:Node3D=comparison_actor.find_child("Infanteria_3D",true,false) as Node3D
        check(Family.damage_stage(comparison_actor)==4 and is_instance_valid(comparison_rig) and is_equal_approx(comparison_rig.rotation_degrees.z,-74.0),"comparison retains fallen D4")
        var dead_parts:Dictionary=_state(comparison_actor)
        var dead_pose:Transform3D=comparison_rig.transform
        for action in ["move","aim","attack","capture","hit_bullet"]:
            studio.call("_studio_run_animation",action)
            check(studio._infantry_tween==null and studio.status_label.text=="Guardia · D4 destruido · restaurar D0","comparison blocks "+action)
        studio.call("_guard_pose_tick",.375,"attack",weakref(comparison_actor),studio._guard_motion_serial)
        check(_state(comparison_actor)==dead_parts and comparison_rig.transform==dead_pose,"comparison D4 callback cannot move or fire")
        await process_frame
    legacy_actor=studio.model_root
    studio.call("_studio_run_animation","damage_0")
    var repaired_rig:Node3D=legacy_actor.find_child("Infanteria_3D",true,false) as Node3D
    check(Family.damage_stage(legacy_actor)==0 and is_instance_valid(repaired_rig) and is_zero_approx(repaired_rig.rotation_degrees.z),"legacy explicit repair stands up")
    studio.call("_studio_run_animation","attack")
    check(studio._infantry_tween!=null and studio._infantry_tween.is_valid(),"comparison attack available after repair")
    studio.call("_studio_run_animation","stop")
    check(studio.status_label.text=="Guardia · animación detenida · D0","stop label reflects actual state")
    studio.free()
    var file:FileAccess=FileAccess.open(PRESET_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"paired":paired,"lifecycle":lifecycle,"failures":failures,"native_button":true,"retired_paused_tweens":retired_count},"  "))
        file.close()
    if failures==0:print("PASS GUARD BODY PRESET")
    quit(0 if failures==0 else 1)
