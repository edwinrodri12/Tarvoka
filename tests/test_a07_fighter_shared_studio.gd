extends SceneTree

const Models=preload("res://scripts/ui/UnitModels3D.gd")
const OUT="res://build/qa/a07-v3/a07-shared-studio.png"
var failures: int=0

func check(ok: bool,message: String) -> void:
    if not ok:
        failures+=1
        push_error("A07 shared Studio: "+message)

func _initialize() -> void:
    call_deferred("_run")

func _action_button(studio: Control,label: String) -> Button:
    var inventory := studio.get("studio_animation_inventory") as Control
    if inventory==null:
        return null
    for node in inventory.find_children("*","Button",true,false):
        var button := node as Button
        if button.text==label:
            return button
    return null

func _check_full_framing(studio: Control,camera: Camera3D,viewport: SubViewport,label: String) -> void:
    var bounds: Rect2=studio.call("_fighter_projected_bounds")
    var aspect: float=float(viewport.size.x)/maxf(1.0,float(viewport.size.y))
    var height: float=camera.size/aspect if camera.keep_aspect==Camera3D.KEEP_WIDTH else camera.size
    var width: float=height*aspect
    var occupancy:=Vector2(bounds.size.x/width,bounds.size.y/height)
    check(bounds.has_area() and bounds.get_center().length()<0.01,label+" centered actual mesh bounds")
    check(occupancy.x<=0.83 and occupancy.y<=0.79 and maxf(occupancy.x,occupancy.y)>=0.75,
        label+" fills safe viewing area without clipping")
    print("A07 actual frame ",label," viewport=",viewport.size," occupancy=",occupancy)

func _run() -> void:
    var packed := load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    check(packed!=null,"original scene")
    if packed==null:
        quit(1)
        return
    var studio := packed.instantiate() as Control
    check(studio!=null,"original Studio instantiated")
    if studio==null:
        quit(1)
        return
    root.add_child(studio)
    await process_frame
    await process_frame
    var roles := studio.get("role_picker") as OptionButton
    var factions := studio.get("faction_picker") as OptionButton
    var damage := studio.get("damage_picker") as OptionButton
    var index: int=Models.ROLES.find("fighter")
    check(roles!=null and index>=0 and index<roles.item_count,"existing unit picker")
    if roles==null or index<0 or index>=roles.item_count:
        studio.queue_free()
        await process_frame
        quit(1)
        return
    check(roles.get_item_text(index).contains("A07") and
        roles.get_item_text(index).contains("V"+Models.FIGHTER_CANDIDATE_REVISION+" EN REVISIÓN"),
        "candidate not labeled final")
    check(studio.call("_studio_role_from_link_key","a07")=="fighter","safe existing Studio deep link")
    check(studio.call("_studio_role_from_link_key","a01")=="uav_recon","A01 deep link preserved")
    # Exercise the real UI signal, not a direct private model replacement.
    roles.select(index)
    roles.item_selected.emit(index)
    studio.call("_studio_select_tab",0)
    await process_frame
    var model := studio.get("model_root") as Node3D
    var preview := studio.get("preview") as SubViewport
    var camera := studio.get("camera") as Camera3D
    check(model!=null and model.get_meta("fighter_art_revision","")=="V3 candidate","real native model")
    check(factions!=null and factions.visible and factions.item_count==8,"eight faction picker")
    check(damage!=null and damage.visible,"damage picker")
    if model==null or factions==null or damage==null:
        studio.queue_free()
        await process_frame
        quit(1)
        return
    var evidence: Dictionary=studio.call("_fighter_entry_evidence")
    check(evidence.get("role")=="fighter" and evidence.get("edition")==Models.FIGHTER_CANDIDATE_REVISION and
        bool(evidence.get("native_model")) and bool(evidence.get("same_selector")) and
        bool(evidence.get("intakes")) and bool(evidence.get("wing_panels")),
        "native WebGL evidence reports actual current candidate geometry and shared selector")
    check(int(evidence.get("ventral_panels",-1))==2 and int(evidence.get("dorsal_covers",-1))==2,
        "actual hero model exposes both pairs of closed surface details")
    var initial_enamel: Dictionary=evidence.get("wing_enamel_areas",{})
    check(initial_enamel.size()==4,"actual four visible wing livery surfaces")
    for area in initial_enamel.values():
        check(float(area)>0.085,"runtime proof of enlarged enamel geometry")
    var exhaust: Dictionary=evidence.get("exhaust_finish",{})
    check(exhaust.size()==2,"actual twin recessed exhaust liners in shared Studio")
    for side in [-1,1]:
        var liner: Dictionary=exhaust.get(str(side),{})
        check(int(liner.get("triangles",0))==128 and float(liner.get("area",0.0))>0.013 and
            liner.get("color","")=="717b80" and float(liner.get("front",0.0))>1.906 and
            float(liner.get("rear",0.0))<1.926 and not bool(liner.get("emission_enabled",true)),
            "actual metallic annulus and neutral throttle state")
    var smoke_finish: Dictionary=evidence.get("smoke_profile",{})
    check(smoke_finish.size()==3,"actual detailed smoke layers allocated in Studio")
    for label in ["FighterDamageSmoke","FighterSmokeLobe","FighterSmokeCrown"]:
        var puff: Dictionary=smoke_finish.get(label,{})
        check(int(puff.get("triangles",0))==140 and int(puff.get("pigment_vertices",0))==72 and
            float(puff.get("pigment_range",0.0))>0.25 and bool(puff.get("graded",false)) and not bool(puff.get("visible",true)),
            "actual graded smoke mesh hidden in D0")
    for spec in [["FighterDamageSmoke",Vector3(0.71,1.10,0.74),"596066"],
            ["FighterSmokeLobe",Vector3(0.77,1.29,0.84),"596066"],
            ["FighterSmokeCrown",Vector3(0.86,1.50,0.98),"5c6369"]]:
        var puff: Dictionary=smoke_finish.get(str(spec[0]),{})
        var center: Array=puff.get("center",[])
        check(center.size()==3,"actual plume center exported")
        if center.size()==3:
            var expected: Vector3=spec[1]
            check(Vector3(float(center[0]),float(center[1]),float(center[2])).is_equal_approx(expected) and
                puff.get("color","")==spec[2],"V3.28 cohesive plume geometry and color in actual Studio")
    var fire: Dictionary=evidence.get("fire_profile",{})
    check(fire.size()==2,"actual two graded flame layers in shared Studio")
    for label in ["FighterDamageFlame","FighterFlameTongue"]:
        var layer: Dictionary=fire.get(label,{})
        check(int(layer.get("pigment_vertices",0))>0 and float(layer.get("pigment_range",0.0))>0.65 and
            bool(layer.get("graded",false)) and not bool(layer.get("visible",true)),"graded fire hidden at D0")
    var fracture: Dictionary=evidence.get("fracture_profile",{})
    check(int(fracture.get("triangles",0))==36 and not bool(fracture.get("visible",true)),
        "actual torn wing geometry hidden at D0")
    var profile: Dictionary=evidence.get("wing_profile",{})
    check(profile.size()==2,"two actual profiled wings in shared Studio")
    for side in [-1,1]:
        var edge: Dictionary=profile.get(str(side),{})
        check(int(edge.get("triangles",0))==20 and absf(float(edge.get("front",0.0))+0.79)<0.001 and
            absf(float(edge.get("root_lip_y",0.0))-0.725)<0.001 and
            absf(float(edge.get("outer",0.0))-1.92)<0.001 and absf(float(edge.get("tip_lip_y",0.0))-0.66)<0.001,
            "actual wing profile middle lip retains silhouette")
    var bodywork: Dictionary=evidence.get("bodywork",{})
    check(bodywork.size()==27,"actual fitted bodywork including two-tone canopy")
    for spec in [["FighterWindshield",0.060,"42677b",0.36,68],["FighterCanopyFairing",0.12,"78858e",0.71,92]]:
        var pane: Dictionary=bodywork.get(str(spec[0]),{})
        check(int(pane.get("triangles",0))==int(spec[4]) and float(pane.get("area",0.0))>float(spec[1]) and
            pane.get("color","")==str(spec[2]) and is_equal_approx(float(pane.get("roughness",0.0)),float(spec[3])),
            "actual separate fitted canopy surface finish")
    for side in [-1,1]:
        for spec in [["FighterFlapInner",0.09,"75828a"],["FighterFlapOuter",0.045,"68777f"]]:
            var flap_detail: Dictionary=bodywork.get("%s%s"%[spec[0],side],{})
            check(int(flap_detail.get("triangles",0))==12 and float(flap_detail.get("area",0.0))>float(spec[1]) and
                flap_detail.get("color","")==str(spec[2]),"actual segmented flap surface material and geometry")
    for spec in [["FighterAftSpineSeal",0.06,"303940"],["FighterAftSpineLid",0.04,"859097"]]:
        var aft: Dictionary=bodywork.get(str(spec[0]),{})
        check(int(aft.get("triangles",0))==20 and float(aft.get("area",0.0))>float(spec[1]) and aft.get("color","")==str(spec[2]),
            "actual separate fitted aft mechanical layers")
    var nose: Dictionary=bodywork.get("FighterRadome",{})
    check(int(nose.get("triangles",0))==60 and float(nose.get("area",0.0))>0.06 and
        nose.get("color","")=="35434b" and float(nose.get("roughness",0.0))>0.85,"actual matte radome in shared Studio")
    for side in [-1,1]:
        for prefix in ["FighterFinLeading","FighterFinTrailing"]:
            var strip: Dictionary=bodywork.get("%s%s"%[prefix,side],{})
            check(int(strip.get("triangles",0))==12 and float(strip.get("area",0.0))>0.009,
                "actual metal fin edge in shared Studio")
    for label in ["FaccionFighterProa","FaccionFighterLomo"]:
        var panel: Dictionary=bodywork.get(label,{})
        check(float(panel.get("area",0.0))>(0.17 if label=="FaccionFighterLomo" else 0.07),
            "actual broad fuselage color area")
    for side in [-1,1]:
        check(int(bodywork.get("FighterCanopySill%s"%side,{}).get("triangles",0))==20 and
            int(bodywork.get("FighterNozzlePetals%s"%side,{}).get("triangles",0))==96,
            "actual framed glazing and segmented exhaust")
        for spec in [["FighterV35_WingAccess",28,0.04],["FighterWingAccessLid",28,0.025],
                ["FighterWingAccessLatch",12,0.0006],["FighterWingSeam",12,0.009]]:
            var part: Dictionary=bodywork.get("%s%s"%[spec[0],side],{})
            check(int(part.get("triangles",0))==int(spec[1]) and float(part.get("area",0.0))>float(spec[2]),
                "actual layered wing service in shared Studio")
    var initial_secondary: Dictionary=evidence.get("secondary_livery",{})
    var initial_access: Dictionary=evidence.get("engine_access",{})
    var initial_shoulder: Dictionary=evidence.get("shoulder_access",{})
    check(initial_secondary.size()==4 and initial_access.size()==4 and initial_shoulder.size()==4,"all twelve new physical surface details in hero preview")
    for label in initial_shoulder:
        var part: Dictionary=initial_shoulder[label]
        var seal: bool=str(label).begins_with("FighterShoulderSeal")
        check(int(part.get("triangles",0))==12 and bool(part.get("textured",false)) and part.get("color","")==("303d46" if seal else "65717a"),"actual cockpit side access layers")
    for label in initial_secondary:
        var part: Dictionary=initial_secondary[label]
        check(int(part.get("triangles",0))==(8 if str(label).begins_with("FaccionFighterDerivaInterior") else 12) and
            is_equal_approx(float(part.get("roughness",0.0)),0.79) and bool(part.get("textured",false)),
            "actual secondary satin mesh and texture")
    for label in initial_access:
        var part: Dictionary=initial_access[label]
        var seal: bool=str(label).begins_with("FighterNacelleSeal")
        check(int(part.get("triangles",0))==12 and bool(part.get("textured",false)) and
            part.get("color","")==("2f3940" if seal else "68747a"),"actual fitted engine layers")
    check(int(evidence.get("lod",0))==13 and int(evidence.get("stage",-1))==0 and
        int(evidence.get("factions",0))==8 and int(evidence.get("damage_states",0))==5 and
        int(evidence.get("triangles",0))>=2000 and
        evidence.get("transparent_meshes",["missing"]).is_empty(),
        "real initial preview detail, faction states and opaque geometry")
    if camera!=null and preview!=null:
        studio.call("_fighter_review_look","general")
        _check_full_framing(studio,camera,preview,"general desktop")
        var framing: Dictionary=studio.call("_fighter_framing_evidence")
        check(float(framing.get("nose_facing",0.0))>0.7,"default review exposes nose and cockpit")
        var default_size: float=camera.size
        studio.call("_change_zoom",1)
        check(is_equal_approx(camera.size,default_size/1.2),"manual zoom still multiplies fitted frame")
        studio.call("_fighter_review_look","front")
        _check_full_framing(studio,camera,preview,"front")
        studio.call("_fighter_review_look","top")
        _check_full_framing(studio,camera,preview,"top")
        studio.call("_fighter_review_look","general")
        var original_window: Vector2i=root.size
        var original_preview: Vector2i=preview.size
        if DisplayServer.get_name()!="headless":
            root.size=Vector2i(844,390)
            for frame in range(5):
                await process_frame
            check(preview.size!=original_preview,"actual shared viewport resized")
            _check_full_framing(studio,camera,preview,"resized landscape")
            DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/qa/a07-v3"))
            var mobile: Image=root.get_texture().get_image()
            if mobile!=null and not mobile.is_empty():
                check(mobile.save_png("res://build/qa/a07-v3/a07-studio-adaptive-mobile.png")==OK,"save fitted landscape frame")
            root.size=original_window
            for frame in range(5):
                await process_frame
            _check_full_framing(studio,camera,preview,"restored desktop")
    var hit := _action_button(studio,"Reacción a impacto")
    var explosive := _action_button(studio,"Impacto explosivo")
    var attack := _action_button(studio,"Maniobra de ataque y destello")
    var lod8 := _action_button(studio,"LOD8 · Android")
    var lod13 := _action_button(studio,"LOD13 · detalle")
    var stop := _action_button(studio,"Detener / conservar daño")
    var d4 := _action_button(studio,"D4 · caída y ala rota")
    var d0 := _action_button(studio,"D0 · reparar")
    check(hit!=null and explosive!=null and attack!=null and lod8!=null and lod13!=null and stop!=null and d4!=null and d0!=null,
        "real action buttons on original Studio")
    studio.call("_on_faction",5)
    var mark := model.find_child("FaccionFighterFranja1",true,false) as MeshInstance3D
    check(mark!=null and mark.material_override is StandardMaterial3D and
        (mark.material_override as StandardMaterial3D).albedo_color.is_equal_approx(
            Models.faction_paint_color(5)),"actual faction repaint")
    var repainted: Dictionary=studio.call("_fighter_entry_evidence")
    var colors: Dictionary=repainted.get("wing_enamel_colors",{})
    check(int(repainted.get("faction",-1))==5 and colors.size()==4,"runtime faction receipt")
    for label in colors:
        var pigment: Color=Models.faction_paint_color(5)
        if str(label).begins_with("FaccionFighterVentral"):
            pigment=pigment.darkened(0.31)
        check(colors[label]==pigment.to_html(false),"runtime receipt reads actual material hierarchy")
    var structural: Dictionary=repainted.get("structural_livery_colors",{})
    check(structural.size()==6,"both painted wings, nose stripes and tail insignia reported")
    var main_pigment: Color=Models.faction_paint_color(5)
    for label in structural:
        var expected: Color=Color("#56636d").lerp(main_pigment,0.58) if str(label).begins_with("FighterV1_Ala") else main_pigment
        check(structural[label]==expected.to_html(false),"actual structural and accent pigments")
    var repaint_body: Dictionary=repainted.get("bodywork",{})
    for label in ["FaccionFighterProa","FaccionFighterLomo"]:
        check(repaint_body.get(label,{}).get("color","")==main_pigment.to_html(false),
            "broad fuselage paint follows faction")
    var secondary: Dictionary=repainted.get("secondary_livery",{})
    check(secondary.size()==4,"repaint retains both new pairs")
    for label in secondary:
        check(secondary[label].get("color","")==main_pigment.darkened(0.31).to_html(false) and
            is_equal_approx(float(secondary[label].get("metallic",0.0)),0.16),
            "secondary finish follows faction without losing satin material")
    studio.call("_set_damage",3)
    check(Models.fighter_damage_stage(model)==3,"D3 through shared damage picker path")
    var damaged_smoke: Dictionary=studio.call("_fighter_entry_evidence").get("smoke_profile",{})
    check(damaged_smoke.size()==3,"actual D3 smoke layers")
    for label in damaged_smoke:
        check(bool(damaged_smoke[label].get("visible",false)),"D3 displays organic smoke")
    var damaged_fire: Dictionary=studio.call("_fighter_entry_evidence").get("fire_profile",{})
    check(damaged_fire.size()==2,"D3 retains two fire layers")
    for label in damaged_fire:
        check(bool(damaged_fire[label].get("visible",false)),"D3 displays graded flame")
    if lod8!=null:
        lod8.pressed.emit()
        await process_frame
        model=studio.get("model_root") as Node3D
        check(model!=null and int(studio.get("_fighter_review_lod"))==8 and
            Models.fighter_damage_stage(model)==3,"LOD8 preserves D3")
        check(studio.get("preview")==preview and studio.get("camera")==camera,"same viewport and camera")
        if model!=null:
            mark=model.find_child("FaccionFighterFranja1",true,false) as MeshInstance3D
            check(mark!=null and (mark.material_override as StandardMaterial3D).albedo_color.is_equal_approx(
                Models.faction_paint_color(5)),"LOD8 preserves actual palette")
    if lod13!=null:
        lod13.pressed.emit()
        await process_frame
        model=studio.get("model_root") as Node3D
        check(model!=null and int(studio.get("_fighter_review_lod"))==13 and
            Models.fighter_damage_stage(model)==3,"LOD13 restores full detail without resetting damage")
    if d4!=null and stop!=null and model!=null:
        d4.pressed.emit()
        await process_frame
        check(Models.fighter_damage_stage(model)==4,"D4 action")
        stop.pressed.emit()
        var rig := model.get_node_or_null("FighterAirframe") as Node3D
        check(rig!=null and rig.rotation_degrees.z>20.0 and Models.fighter_damage_stage(model)==4,
            "Stop settles D4 without repair")
        var broken: Dictionary=studio.call("_fighter_entry_evidence")
        var wreck_smoke: Dictionary=broken.get("smoke_profile",{})
        check(wreck_smoke.size()==3,"D4 retains smoke geometry")
        for label in wreck_smoke:
            check(bool(wreck_smoke[label].get("visible",false)),"D4 retains visible smoke")
        var torn: Dictionary=broken.get("fracture_profile",{})
        check(int(torn.get("triangles",0))==36 and bool(torn.get("visible",false)),"D4 displays the torn wing")
        var surviving: Dictionary=broken.get("wing_enamel_areas",{})
        check(int(broken.get("stage",-1))==4 and surviving.size()==2 and
            surviving.has("FaccionFighterFranja-1") and surviving.has("FaccionFighterVentral-1"),
            "runtime receipt excludes destroyed right wing")
    if d0!=null and hit!=null and stop!=null and model!=null:
        d0.pressed.emit()
        hit.pressed.emit()
        await process_frame
        stop.pressed.emit()
        var rig := model.get_node_or_null("FighterAirframe") as Node3D
        check(Models.fighter_damage_stage(model)==0 and rig!=null and rig.rotation_degrees.is_zero_approx(),
            "D0 and Stop restore undamaged flight")
        var repaired_smoke: Dictionary=studio.call("_fighter_entry_evidence").get("smoke_profile",{})
        check(repaired_smoke.size()==3,"repair retains reusable smoke geometry")
        for label in repaired_smoke:
            check(not bool(repaired_smoke[label].get("visible",true)),"repair hides all organic smoke")
    studio.call("_studio_select_tab",1)
    var panel:=studio.get("fighter_360_panel") as Control
    check(panel!=null and panel.is_visible_in_tree(),"same Camera tab shows actual A07 controls")
    var available: Dictionary={}
    if panel!=null:
        for child in panel.find_children("*","Button",true,false):
            var b:=child as Button
            available[b.text]=b
    for label in ["LOD13 · detalle","LOD8 · Android","LOD6 · flota móvil","Frente","Trasera",
            "Lateral izquierdo","Lateral derecho","Superior","Inferior","Cabina","Motores","Tomas de aire","Paneles alares","Giro 360°","Vista completa"]:
        check(available.has(label),"physical Camera control "+label)
    var saved_camera: Transform3D=studio.get("_fighter_camera_saved")
    if available.has("Inferior") and available.has("LOD6 · flota móvil"):
        (available["Inferior"] as Button).pressed.emit()
        var fill:=studio.get("_fighter_inspection_fill") as DirectionalLight3D
        check(fill!=null and fill.visible and camera.global_position.y<model.global_position.y,
            "actual underside camera and isolated fill")
        studio.call("_set_damage",3)
        (available["LOD6 · flota móvil"] as Button).pressed.emit()
        await process_frame
        model=studio.get("model_root") as Node3D
        check(model!=null and int(model.get_meta("fighter_art_lod",0))==6 and
            Models.fighter_damage_stage(model)==3,"LOD6 keeps visual D3")
        var fleet_proof: Dictionary=studio.call("_fighter_entry_evidence")
        var fleet_enamel: Dictionary=fleet_proof.get("wing_enamel_areas",{})
        check(int(fleet_proof.get("lod",0))==6 and int(fleet_proof.get("stage",-1))==3 and
            fleet_enamel.size()==2 and int(fleet_proof.get("ventral_panels",-1))==0,
            "runtime receipt reports actual fleet LOD and damage")
        check(fleet_proof.get("secondary_livery",{}).is_empty() and fleet_proof.get("engine_access",{}).is_empty() and fleet_proof.get("shoulder_access",{}).is_empty(),
            "fleet preview omits all detailed secondary and engine layers")
        check(studio.get("_fighter_review_focus")=="bottom" and fill.visible and
            camera.global_position.y<model.global_position.y,"quality rebuild keeps underside camera")
        studio.call("_on_faction",2)
        check(studio.get("_fighter_review_focus")=="bottom" and
            Models.fighter_damage_stage(model)==3,"repaint preserves focus and damage")
        studio.call("_set_damage",0)
    if available.has("Superior"):
        (available["Superior"] as Button).pressed.emit()
        check(camera.global_position.y>model.global_position.y and
            studio.get("_fighter_review_focus")=="top","real overhead view")
    if available.has("Cabina") and available.has("Motores"):
        (available["Cabina"] as Button).pressed.emit()
        check(camera.size<3.6 and studio.get("_fighter_review_focus")=="cockpit","cockpit closeup")
        (available["Motores"] as Button).pressed.emit()
        check(camera.size<3.6 and studio.get("_fighter_review_focus")=="engines","engine closeup")
    if available.has("Tomas de aire") and available.has("Paneles alares"):
        (available["Tomas de aire"] as Button).pressed.emit()
        check(studio.get("_fighter_review_focus")=="intakes" and camera.size<3.5,
            "native intake closeup")
        var previous: Transform3D=camera.transform
        studio.call("_rotate",30.0)
        check(not camera.transform.is_equal_approx(previous),"manual rotation tracks intake target")
        (available["Paneles alares"] as Button).pressed.emit()
        check(studio.get("_fighter_review_focus")=="wings" and camera.position.y>model.position.y,
            "native wing panel closeup")
    if available.has("Giro 360°"):
        (available["Giro 360°"] as Button).pressed.emit()
        var tween:=studio.get("_fighter_spin_tween") as Tween
        check(tween!=null and tween.is_running(),"actual 360 timed rotation")
        studio.call("_studio_review_reset_camera")
        check(studio.get("_fighter_spin_tween")==null and studio.get("_fighter_review_focus")=="general",
            "camera reset stops spin")
        (available["Giro 360°"] as Button).pressed.emit()
        var full_spin:=studio.get("_fighter_spin_tween") as Tween
        if full_spin!=null:
            full_spin.custom_step(7.1)
            check(studio.get("_fighter_spin_tween")==null,"completed spin clears ownership of tween")
            _check_full_framing(studio,camera,preview,"settled full rotation")
            check(absf(float(studio.get("_yaw")))<=180.0,"completed rotation normalizes angle")
        else:
            check(false,"full rotation starts")
    if available.has("LOD13 · detalle"):
        (available["LOD13 · detalle"] as Button).pressed.emit()
        await process_frame
        model=studio.get("model_root") as Node3D
    if DisplayServer.get_name()!="headless":
        DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/qa/a07-v3"))
        await process_frame
        await process_frame
        await process_frame
        var shot: Image=root.get_texture().get_image()
        check(shot!=null and not shot.is_empty(),"original Studio actual screenshot")
        if shot!=null and not shot.is_empty():
            check(shot.save_png(OUT)==OK,"saved actual Studio frame")
    studio.call("_fighter_review_look","bottom")
    var recon_index: int=Models.ROLES.find("uav_recon")
    check(recon_index>=0,"A01 remains in shared selector")
    roles.select(recon_index)
    roles.item_selected.emit(recon_index)
    await process_frame
    var recon := studio.get("model_root") as Node3D
    check(recon!=null and not recon.has_meta("fighter_art_revision"),"switch away safely to A01")
    check(not bool(studio.get("_fighter_camera_owned")) and camera.transform.is_equal_approx(saved_camera),
        "switch away restores original shared camera")
    var lower_fill:=studio.get("_fighter_inspection_fill") as DirectionalLight3D
    check(lower_fill==null or not lower_fill.visible,"inspection fill never leaks to A01")
    check(panel==null or not panel.visible,"A07 inspection panel hides for A01")
    var other_evidence: Dictionary=studio.call("_fighter_entry_evidence")
    check(other_evidence.is_empty(),"no A07 identity on another unit")
    var recon_instance_id: int=recon.get_instance_id() if is_instance_valid(recon) else 0
    roles.select(index)
    roles.item_selected.emit(index)
    await process_frame
    var selected_again:=studio.get("model_root") as Node3D
    var reentry: Dictionary=studio.call("_fighter_entry_evidence")
    check(selected_again!=null and selected_again.get_instance_id()!=recon_instance_id and reentry.get("edition")==Models.FIGHTER_CANDIDATE_REVISION and
        bool(reentry.get("same_selector")) and int(reentry.get("stage",-1))==0,
        "return through the same picker selects current model, never stale A01 or old A07")
    check(studio.get("preview")==preview and studio.get("camera")==camera,"single viewport throughout catalog navigation")
    studio.queue_free()
    await process_frame
    if failures==0:
        print("PASS A07 shared Studio V3")
    quit(0 if failures==0 else 1)
