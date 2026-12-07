extends "res://tests/test_guard_grip_review.gd"
const STUDIO_OUT="res://build/qa/guard-grip-studio"

func _studio_capture(view: SubViewport,label: String)->bool:
    await process_frame
    await RenderingServer.frame_post_draw
    await process_frame
    await RenderingServer.frame_post_draw
    var image: Image=view.get_texture().get_image()
    return image!=null and not image.is_empty() and image.save_png(STUDIO_OUT+"/"+label+".png")==OK

func _check_direct_frame(studio: Control,view: SubViewport,label: String)->void:
    var info: Dictionary=studio.call("_guard_entry_evidence")
    var frame: Dictionary=info.get("framing",{})
    check(studio.preview==view and studio.infantry_review_lod==8 and info.get("physical",false),"direct entry actual model "+label)
    check(frame.get("inspection",false) and is_equal_approx(float(frame.get("zoom",0.0)),1.0),"direct inspection uses review zoom "+label)
    var w: float=float(frame.get("width_ratio",0.0))
    var h: float=float(frame.get("height_ratio",0.0))
    var x: float=absf(float(frame.get("center_x_ratio",1.0)))
    var y: float=absf(float(frame.get("center_y_ratio",1.0)))
    check(h>=0.45 and h<=0.86 and w>0.12 and w<=0.90,"readable actual projected model "+label)
    check(x+w*0.5<=0.47 and y+h*0.5<=0.47,"actual visible bounds fit "+label)
    print("GUARD DIRECT FRAME ",label," ",JSON.stringify(frame))

func _run()->void:
    root.size=Vector2i(1280,720)
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(STUDIO_OUT))==OK,"output")
    var scene: PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:
        quit(1)
        return
    var studio: Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    studio.call("_display_role","line")
    await process_frame
    var preview: SubViewport=studio.preview
    # Direct inspection must not inherit the explicit reduced tactical zoom.
    for size in [Vector2i(1280,720),Vector2i(844,390)]:
        root.size=size
        await process_frame
        await process_frame
        studio.call("_display_role","line")
        await process_frame
        for variant in ["agarre","acabado","detalle","insignia","armadura","proteccion"]:
            check(studio.call("_studio_apply_guard_entry",variant),"direct link "+variant)
            await process_frame
            var label: String="%dx%d_%s"%[size.x,size.y,variant]
            _check_direct_frame(studio,preview,label)
            check(await _studio_capture(preview,"frame_"+label),"real inspection capture "+label)
        studio.call("_infantry_review_lod",8)
        check(is_equal_approx(studio._zoom,0.38) and not studio._guard_inspection_frame,"explicit tactical distance still available")
        check(studio.call("_studio_apply_guard_entry","insignia"),"explicit inspection from tactical preset")
        _check_direct_frame(studio,preview,"tactical_to_insignia")
    root.size=Vector2i(1280,720)
    await process_frame
    await process_frame
    studio.call("_display_role","infantry_engineer")
    studio.call("_display_role","line")
    await process_frame
    var hero: Node3D=studio.model_root
    check(studio.infantry_review_lod==13 and not hero.has_meta(Grip.FLAG),"default hero unchanged")
    check(studio.call("_studio_role_from_link_key","G01")=="line","safe G01 link")
    check(not studio.call("_studio_apply_guard_entry","unknown") and studio.model_root==hero,"unknown link cannot change model")
    var panel: Control=studio.get("_guard_grip_panel") as Control
    check(panel!=null and panel.visible,"Guard controls visible")
    studio.call("_infantry_review_lod",8)
    var base: Node3D=studio.model_root
    check(not base.has_meta(Grip.FLAG),"ordinary LOD8 unchanged")
    studio._zoom=0.9
    studio.call("_update_camera")
    var baseline_error: Dictionary=_error(base)
    check(baseline_error.get("wrist",0.0)>0.05,"actual original gap")
    check(await _studio_capture(preview,"guard_original"),"original captured")
    var base_yaw: float=studio._yaw
    var base_zoom: float=studio._zoom
    check(studio.call("_studio_apply_guard_entry"," AGARRE "),"explicit Guard art link")
    check(studio.preview==preview and studio._yaw==base_yaw and studio._zoom==base_zoom,"same viewport/camera controls")
    var candidate: Node3D=studio.model_root
    check(candidate!=base and candidate.has_meta(Grip.FLAG) and studio.infantry_review_lod==8,"physical variant selected")
    check(str(studio.call("_infantry_review_edition")).contains("agarre físico"),"true variant label")
    check(_error(candidate).get("wrist",1.0)<1e-5,"actual contact")
    var evidence: Dictionary=studio.call("_guard_entry_evidence")
    check(evidence.get("role","")=="line" and evidence.get("lod",0)==8 and evidence.get("physical",false) and evidence.get("seated_damage",false),"runtime Guard evidence uses actual model")
    check(evidence.get("visible_meshes",0)==72 and evidence.get("visible_triangles",0)==5180 and evidence.get("transparent_surfaces",-1)==0,"runtime geometry evidence")
    check(evidence.get("contacts",[]).size()==2,"runtime two contacts")
    for contact in evidence.get("contacts",[]):
        check(contact["inside_grip"] and contact["visible"] and contact["palm_error"]<1e-5 and contact["wrist_error"]<1e-5 and contact["elbow_error"]<1e-5,"runtime actual grip proof")
    check(await _studio_capture(preview,"guard_physical"),"candidate captured")
    var rows: Array[Dictionary]=[]
    for faction in range(8):
        studio.call("_on_faction",faction)
        candidate=studio.model_root
        check(candidate.has_meta(Grip.FLAG) and studio.preview==preview and studio._faction==faction,"faction rebuild retains opt-in")
        Family.set_damage(candidate,3)
        studio.call("_infantry_pose_tick",0.375,"attack")
        var contact: Dictionary=_error(candidate)
        check(contact.get("wrist",1.0)<1e-5 and contact.get("elbow",1.0)<1e-5 and Family.damage_stage(candidate)==3,"actual Studio attack and damage preserved")
        rows.append({"faction":faction,"wrist_error":contact.get("wrist",1.0),"elbow_error":contact.get("elbow",1.0)})
    check(studio.call("_guard_grip_compare",false),"revert explicit art")
    check(not studio.model_root.has_meta(Grip.FLAG) and studio.preview==preview and Family.damage_stage(studio.model_root)==3,"revert preserves damage and viewport")
    check(studio.call("_guard_grip_compare",true),"reapply")
    studio.call("_infantry_review_lod",13)
    check(studio.infantry_review_lod==13 and not studio.model_root.has_meta(Grip.FLAG),"hero not altered")
    evidence=studio.call("_guard_entry_evidence")
    check(evidence.get("lod",0)==13 and not evidence.get("physical",true) and evidence.get("contacts",[1]).is_empty(),"runtime hero evidence stays original")
    studio.call("_infantry_review_lod",8)
    check(studio.model_root.has_meta(Grip.FLAG),"tactical option retained")
    check(studio.call("_studio_apply_guard_entry","detalle"),"optional detail variant")
    check(str(studio.call("_infantry_review_edition")).contains("casco y botas"),"truthful detail label")
    for faction in range(8):
        studio.call("_on_faction",faction)
        evidence=studio.call("_guard_entry_evidence")
        var detail: Dictionary=evidence.get("boot_finish",{})
        check(detail.get("soles",[]).size()==2 and absf(float(detail.get("helmet_roughness",0.0))-0.7)<1e-5,"detail preserved across factions")
        check(studio.preview==preview and Family.damage_stage(studio.model_root)==3,"detail preserves damage and viewport")
    # Family.set_damage alone owns the persistent chips; Finish.pose owns
    # the helmet scar and transient FX. Exercise the actual Studio D0 action.
    studio.call("_studio_run_animation","damage_3")
    var scar: Node3D=studio.model_root.find_child("V2_CicatrizCasco",true,false) as Node3D
    check(scar!=null and scar.visible and Family.damage_stage(studio.model_root)==3,"actual D3 scar")
    studio.call("_studio_run_animation","damage_0")
    evidence=studio.call("_guard_entry_evidence")
    print("GUARD DETAIL D0 ",JSON.stringify(evidence))
    check(scar!=null and not scar.visible and Family.damage_stage(studio.model_root)==0,"actual D0 restores physical scar")
    check(evidence.get("visible_triangles",0)==5332 and evidence.get("visible_meshes",0)==70,"detail exact D0 geometry")
    studio.call("_infantry_review_lod",13)
    check(studio.call("_guard_entry_evidence").get("boot_finish",{}).is_empty(),"hero remains unchanged")
    studio.call("_infantry_review_lod",8)
    check(not studio.call("_guard_entry_evidence").get("boot_finish",{}).is_empty(),"detail retained on explicit LOD")
    check(studio.call("_studio_apply_guard_entry","insignia"),"explicit conformal insignia variant")
    for faction in range(8):
        studio.call("_on_faction",faction)
        evidence=studio.call("_guard_entry_evidence")
        var trim: Dictionary=evidence.get("helmet_trim",{})
        check(trim.get("triangles",0)==176 and trim.get("visible",false) and trim.get("legacy_hidden",false) and trim.get("same_material",false) and trim.get("opaque",false),"actual conformal insignia and palette")
        check(evidence.get("visible_triangles",0)==5448 and evidence.get("visible_meshes",0)==69,"actual trim D0 geometry")
    studio.call("_studio_run_animation","damage_3")
    studio.call("_studio_run_animation","damage_0")
    check(studio.call("_guard_entry_evidence").get("visible_triangles",0)==5448,"trim damage roundtrip")
    check(studio.call("_studio_apply_guard_entry","armadura"),"explicit molded armor")
    for faction in range(8):
        studio.call("_on_faction",faction)
        evidence=studio.call("_guard_entry_evidence")
        var armor: Dictionary=evidence.get("armor_finish",{})
        check(armor.get("parts",[]).size()==4,"actual four armor parts")
        for part in armor.get("parts",[]):
            check(part.get("triangles",0)==44 and part.get("visible",false) and part.get("opaque",false),"actual closed opaque armor")
        var pack: Dictionary=evidence.get("pack_finish",{})
        check(pack.get("panel_triangles",0)==176 and pack.get("clasp_triangles",0)==56 and pack.get("panel_visible",false) and pack.get("clasp_visible",false) and pack.get("legacy_hidden",false) and pack.get("same_material",false) and pack.get("opaque",false),"actual seated pack and original palette")
        check(evidence.get("visible_meshes",0)==68 and evidence.get("visible_triangles",0)==5700,"actual armor and pack D0 geometry")
    studio.call("_studio_run_animation","damage_3")
    studio.call("_studio_run_animation","damage_0")
    check(studio.call("_guard_entry_evidence").get("visible_triangles",0)==5700,"armor and pack damage roundtrip")
    check(studio.call("_studio_apply_guard_entry","proteccion"),"explicit face protection variant")
    for faction in range(8):
        studio.call("_on_faction",faction)
        evidence=studio.call("_guard_entry_evidence")
        var face: Dictionary=evidence.get("face_finish",{})
        check(face.get("parts",[]).size()==4 and evidence.get("visible_triangles",0)==5508 and evidence.get("visible_meshes",0)==68,"actual reduced face geometry")
        for part in face.get("parts",[]):
            check(part.get("triangles",0)==(160 if str(part.get("name","")).begins_with("V2_OrejeraMoldeada_") else 44) and part.get("visible",false) and part.get("opaque",false),"actual closed face piece")
        check(_error(studio.model_root).get("wrist",1.0)<1e-5,"face does not disturb grip")
    studio.call("_studio_run_animation","damage_3")
    studio.call("_studio_run_animation","damage_0")
    check(studio.call("_guard_entry_evidence").get("visible_triangles",0)==5508,"face D0 roundtrip")
    studio.call("_infantry_review_lod",13)
    check(studio.call("_guard_entry_evidence").get("face_finish",{}).is_empty(),"face excluded on original hero")
    studio.call("_infantry_review_lod",8)
    check(not studio.call("_guard_entry_evidence").get("face_finish",{}).is_empty(),"face restored on LOD8")
    check(studio.call("_studio_apply_guard_entry","armadura") and studio.call("_guard_entry_evidence").get("face_finish",{}).is_empty() and studio.call("_guard_entry_evidence").get("visible_triangles",0)==5700,"original armor comparison retained")
    check(studio.call("_studio_apply_guard_entry","insignia") and studio.call("_guard_entry_evidence").get("armor_finish",{}).is_empty() and studio.call("_guard_entry_evidence").get("pack_finish",{}).is_empty(),"previous insignia available")
    check(studio.call("_studio_apply_guard_entry","detalle") and studio.call("_guard_entry_evidence").get("helmet_trim",{}).is_empty(),"previous detail available")
    check(studio.call("_studio_apply_guard_entry","acabado") and studio.call("_guard_entry_evidence").get("boot_finish",{}).is_empty(),"previous finish still available")
    studio.call("_display_role","infantry_engineer")
    check(not panel.visible and not studio.model_root.has_meta(Grip.FLAG),"specialist isolated")
    check(not studio.call("_studio_apply_guard_entry","agarre"),"wrong role refuses link")
    studio.call("_display_role","line")
    check(studio.infantry_review_lod==13 and not studio.model_root.has_meta(Grip.FLAG) and not studio._guard_grip_requested,"return role resets option")
    studio.free()
    var file: FileAccess=FileAccess.open(STUDIO_OUT+"/receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify({"schema":1,"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"failures":failures,"scope":"actual native shared Studio control and animation lifecycle; not public Web deployment"},"  "))
        file.close()
    else:
        check(false,"receipt")
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD GRIP SHARED STUDIO")
        quit(0)
