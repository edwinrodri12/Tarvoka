extends SceneTree

# QA against the EXACT Pages-native combined Godot Studio scene; the V1/V2
# buttons must swap real Godot meshes inside the existing SubViewport.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const MedicalArt=preload("res://scripts/ui/MedicStudioSculptReview.gd")
const NativeInfantry=preload("res://scripts/ui/InfantryFamilyV1.gd")
const LogisticArt=preload("res://scripts/ui/LogisticStudioPackReview.gd")
const LogisticRig=preload("res://scripts/ui/InfantryFamilyV1.gd")
const Roster=preload("res://scripts/ui/InfantryCampRosterV1.gd")
const Specialist=preload("res://scripts/ui/InfantryVariantsV4.gd")
const EngineerV6=preload("res://scripts/ui/InfantryEngineerFinishV6.gd")
const ClosureV7=preload("res://scripts/ui/InfantryEngineerCompletenessV7.gd")
const PremiumV8=preload("res://scripts/ui/InfantryEngineerPremiumV8.gd")
const FinishV9=preload("res://scripts/ui/InfantryEngineerFinishV9.gd")
const AnatomyV10=preload("res://scripts/ui/InfantryEngineerAnatomyV10.gd")
const MechanicsV11=preload("res://scripts/ui/InfantryEngineerMechanicsV11.gd")
const DorsalV12=preload("res://scripts/ui/InfantryEngineerDorsalV12.gd")
const SmoothV13=preload("res://scripts/ui/InfantryEngineerSmoothV13.gd")
const ContourV14=preload("res://scripts/ui/InfantryEngineerContourV14.gd")
const GearV15=preload("res://scripts/ui/InfantryEngineerGearV15.gd")
const SilhouetteV16=preload("res://scripts/ui/InfantryEngineerSilhouetteV16.gd")
const OuterV17=preload("res://scripts/ui/InfantryEngineerOuterArmorV17.gd")
const UNITS := ["line","infantry_commando","infantry_sniper",
    "infantry_engineer","infantry_logistic","infantry_medic"]
var errors: int=0

func must(ok: bool, description: String) -> void:
    if not ok:
        errors+=1
        push_error("INFANTRY SAME STUDIO V2: "+description)

func _initialize() -> void:
    call_deferred("_run")

func logistic_shell_z_v94(faces: PackedVector3Array,x: float,y: float)->float:
    var top: float=-INF
    for i in range(0,faces.size(),3):
        var a: Vector3=faces[i]
        var b: Vector3=faces[i+1]
        var c: Vector3=faces[i+2]
        var bx: float=b.x-a.x
        var by: float=b.y-a.y
        var cx: float=c.x-a.x
        var cy: float=c.y-a.y
        var det: float=bx*cy-by*cx
        if absf(det)<0.0000000001:
            continue
        var px: float=x-a.x
        var py: float=y-a.y
        var u: float=(px*cy-py*cx)/det
        var v: float=(bx*py-by*px)/det
        if u>=-0.00002 and v>=-0.00002 and u+v<=1.00002:
            top=maxf(top,a.z+u*(b.z-a.z)+v*(c.z-a.z))
    return top

# Independently read the actual rendering vertex buffer, not the snapped
# TriangleMesh returned by get_faces(). Both authored surfaces are unindexed.
func logistic_raw_vertices_v94(mesh: Mesh)->PackedVector3Array:
    if mesh==null or not mesh is ArrayMesh or mesh.get_surface_count()!=1:
        return PackedVector3Array()
    if mesh.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:
        return PackedVector3Array()
    var arrays: Array=mesh.surface_get_arrays(0)
    var indices: Variant=arrays[Mesh.ARRAY_INDEX]
    if indices!=null and not indices.is_empty():
        return PackedVector3Array()
    return arrays[Mesh.ARRAY_VERTEX]

# Count both physical layers, not merely proximity to either permitted offset.
func logistic_contact_layers_v94(part: MeshInstance3D,pack: MeshInstance3D,faces: PackedVector3Array)->Vector3i:
    var counts:=Vector3i.ZERO
    var into_pack: Transform3D=pack.transform.affine_inverse()*part.transform
    for vertex in logistic_raw_vertices_v94(part.mesh):
        var p: Vector3=into_pack*vertex
        var z: float=logistic_shell_z_v94(faces,p.x,p.y)
        if is_finite(z) and absf(p.z-z-0.012)<=0.00004:
            counts.x+=1
        elif is_finite(z) and absf(p.z-z+0.006)<=0.00004:
            counts.y+=1
        else:
            if counts.z==0:
                print("V94 contact diagnostic %s vertex=%s shell_z=%s offset=%s"%[part.name,p,z,p.z-z])
            counts.z+=1
    return counts

func check_studio_logistic_v94(model: Node3D,faction: int)->void:
    must(model!=null and bool(model.get_meta(Models.LOGISTIC_STUDIO_PREVIEW,false)) and LogisticArt.logistic_pack_visible_v94(model),"V94.5 actual Studio logistic kit")
    if model==null or not LogisticArt.logistic_pack_visible_v94(model):
        return
    var pack: MeshInstance3D=model.find_child("V4_BolsaSuministros",true,false) as MeshInstance3D
    var faces: PackedVector3Array=logistic_raw_vertices_v94(pack.mesh)
    must(not faces.is_empty(),"Studio V94.5 actual render buffer")
    for index in range(LogisticArt.LOGISTIC_PACK_NAMES_V94.size()):
        var part: MeshInstance3D=model.find_child(LogisticArt.LOGISTIC_PACK_NAMES_V94[index],true,false) as MeshInstance3D
        var expected: int=84 if index==0 else 138
        must(logistic_contact_layers_v94(part,pack,faces)==Vector3i(expected,expected,0),"Studio V94.5 exact physical layers F%d %s"%[faction,part.name])
        if index==0:
            var mat: StandardMaterial3D=part.material_override as StandardMaterial3D
            must(mat!=null and mat.albedo_color.is_equal_approx(Models.faction_paint_color(faction)),"Studio V94.5 exact faction paint")
    for lod in [8,13]:
        var tactical: Node3D=Models.build("infantry_logistic",faction,true,lod)
        must(tactical!=null and not tactical.has_meta(Models.LOGISTIC_STUDIO_PREVIEW) and not tactical.has_meta(LogisticArt.LOGISTIC_PACK_V94),"V94.5 never changes combat build LOD%d"%lod)
        if tactical!=null:
            tactical.free()
    var strap: MeshInstance3D=model.find_child("V9_CargaCincha_1",true,false) as MeshInstance3D
    var plate: MeshInstance3D=model.find_child("V4_EtiquetaLogistica",true,false) as MeshInstance3D
    if strap!=null and plate!=null:
        var clean: Material=strap.material_override
        var clean_badge: Material=plate.material_override
        var anchor: Transform3D=strap.transform
        must(LogisticRig.set_damage(model,3) and Models.pose_model("infantry_logistic",model,"move",0.25),"V94.5 persistent damage while walking")
        must(LogisticRig.damage_stage(model)==3 and strap.material_override!=clean and plate.material_override==clean_badge and strap.transform.is_equal_approx(anchor) and LogisticArt.logistic_pack_visible_v94(model),"V94.5 damaged strap retains anchor and exact faction badge")
        must(LogisticRig.set_damage(model,4) and Models.pose_model("infantry_logistic",model,"attack",0.5),"V94.5 destroyed preview handles later attack")
        var body: Node3D=model.find_child("Infanteria_3D",true,false) as Node3D
        must(body!=null and absf(body.rotation_degrees.z)>50.0 and LogisticRig.damage_stage(model)==4,"V94.5 destroyed body remains collapsed")
        Models.restore_model_pose("infantry_logistic",model)
        must(LogisticRig.damage_stage(model)==0 and strap.material_override==clean and plate.material_override==clean_badge and LogisticArt.logistic_pack_visible_v94(model),"V94.5 restores exact clean materials and physical pack")

func _run() -> void:
    root.size=Vector2i(1280,720)
    var scene: PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    must(scene!=null,"actual published unit-building studio exists")
    if scene==null:
        quit(1)
        return
    var studio: Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    # The actual TARVOKA rendering parent is a SubViewport, not Node3D.
    # A Node3D cast silently returned null and caused 26 false QA failures.
    var original_preview: SubViewport=studio.get("preview") as SubViewport
    var role_picker: OptionButton=studio.get("role_picker") as OptionButton
    var faction_picker: OptionButton=studio.get("faction_picker") as OptionButton
    var camera_panel: VBoxContainer=studio.get("infantry_360_panel") as VBoxContainer
    var engineering_history: VBoxContainer=studio.get("_engineer_history_panel") as VBoxContainer
    var logistic_history: VBoxContainer=studio.get("_logistic_v95_panel") as VBoxContainer
    var camera_tools: VBoxContainer=studio.get("studio_camera_panel") as VBoxContainer
    must(engineering_history!=null and engineering_history.find_children("*","Button",true,false).size()==14,"all seven historical engineer comparison pairs retained")
    must(logistic_history!=null and camera_tools!=null and logistic_history.get_parent()==camera_tools and logistic_history.get_index()==0,"logistic comparison is first in camera tab")
    must(camera_panel!=null,"camera tab includes native V1/V2 controls")
    must(original_preview!=null,"same preview root exists")
    must(role_picker!=null and faction_picker!=null,
        "same role and faction selectors remain available")
    # Regression: the public review URL previously fell back to Bastion,
    # even though the same manual Engineer selector was working.
    for key in ["ingeniero","g05","infantry_engineer"," INGENIERO "]:
        must(str(studio.call("_studio_role_from_link_key",key))=="infantry_engineer",
            "public Engineer review URL selects G05: "+key)
    must(str(studio.call("_studio_role_from_link_key","logistico"))=="infantry_logistic" and str(studio.call("_studio_role_from_link_key","infantry_logistic"))=="infantry_logistic","logistic deep link is the foot specialist, not G16")
    must(str(studio.call("_studio_role_from_link_key","g16"))=="logistics_mobile" and
        str(studio.call("_studio_role_from_link_key","a01"))=="uav_recon" and
        str(studio.call("_studio_role_from_link_key","unknown"))=="apc",
        "existing safe public review routes and fallback preserved")
    var public_links: Dictionary={
        "line":["guardia","line","infanteria"," INFANTERÍA "],
        "infantry_commando":["comando","FS24","fs-24","infantry_commando"],
        "infantry_sniper":["francotirador","sniper","infantry_sniper"],
        "infantry_engineer":["ingeniero","g05","infantry_engineer"],
        "infantry_logistic":["logistico"," LOGÍSTICO ","infantry_logistic"],
        "infantry_medic":["medico"," MÉDICO ","infantry_medic"]}
    must(public_links.size()==6,"public links cover exactly the approved six infantry roles")
    for linked_role in public_links:
        for key in public_links[linked_role]:
            must(str(studio.call("_studio_role_from_link_key",key))==linked_role,
                "public infantry allowlist resolves "+key)
    for vehicle_key in ["logistica","logistica_6x6","g16","logistics_mobile"]:
        must(str(studio.call("_studio_role_from_link_key",vehicle_key))=="logistics_mobile",
            "existing G16 vehicle link stays distinct from infantry logistics")
    for invalid_key in ["../infantry_sniper","res://scripts/ui/InfantryFamilyV1.gd","infantry_sniper?extra=1",""]:
        must(str(studio.call("_studio_role_from_link_key",invalid_key))=="apc",
            "unrecognized input retains safe Bastion fallback")
    must(not bool(studio.call("_studio_apply_medical_entry_view","casco")),"helmet link cannot change a non-medical model")
    var entry_role: String=str(studio.call("_studio_role_from_link_key","ingeniero"))
    studio.call("_display_role",entry_role)
    await process_frame
    var entry_model: Node3D=studio.get("model_root") as Node3D
    must(entry_model!=null and OuterV17.has_model(entry_model) and
        str(studio.call("_infantry_review_edition"))=="V17",
        "public Engineer entry resolves to actual current V17 geometry")
    var short_labels: Dictionary={"line":"Guardia","infantry_commando":"Comando",
        "infantry_sniper":"Francotirador","infantry_engineer":"Ingeniero",
        "infantry_logistic":"Logístico","infantry_medic":"Médico"}
    var selector: VBoxContainer=studio.get("infantry_six_panel") as VBoxContainer
    for role in UNITS:
        # Exercise the actual compact selector, not only its target method.
        var target: Button=null
        if selector!=null:
            for item in selector.find_children("*","Button",true,false):
                var candidate: Button=item as Button
                if candidate.text==str(short_labels[role]):
                    target=candidate
        must(target!=null,role+" has a readable compact navigation button")
        if target!=null:
            must(target.is_visible_in_tree() and not target.tooltip_text.is_empty(),
                role+" selector preserves the full role description")
            target.pressed.emit()
        else:
            studio.call("_display_role",role)
        await process_frame
        must(str(studio.get("_role"))==role,role+" compact selector opens the correct model")
        if target!=null:
            var label_width: float=target.get_theme_font("font").get_string_size(
                target.text,HORIZONTAL_ALIGNMENT_LEFT,-1,target.get_theme_font_size("font_size")).x
            var padding_width: float=target.get_theme_stylebox("normal").get_minimum_size().x
            must(label_width+padding_width<=target.size.x+1.0,role+" compact button fits without clipping")
        var mesh: Node3D=studio.get("model_root") as Node3D
        must(mesh!=null and bool(mesh.get_meta(
            "tarvoka_infantry_sculpt_finish_v2",false)),
            role+" starts from genuine V2 closed sculpt")
        must(studio.get("preview")==original_preview,
            role+" remains in same viewport tree")
        must(mesh!=null and mesh.get_parent()==original_preview,
            role+" model belongs to native viewport")
        must(camera_panel!=null and camera_panel.is_visible_in_tree(),
            role+" comparison controls visible on CAMERA tab")
        if engineering_history!=null and logistic_history!=null:
            must(engineering_history.is_visible_in_tree()==(role=="infantry_engineer"),role+" only engineer sees engineer comparison history")
            must(logistic_history.is_visible_in_tree()==(role=="infantry_logistic"),role+" only foot logistic sees V95 comparison")
        var six_panel: VBoxContainer=studio.get("infantry_six_panel") as VBoxContainer
        must(six_panel!=null and six_panel.is_visible_in_tree() and
            six_panel.find_children("*","Button",true,false).size()==6,
            "six and only six agreed core navigation buttons remain visible")
        must(Roster.is_core(role),"published six-core catalog includes "+role)
        if Specialist.supports(role):
            must(str(mesh.get_meta(Specialist.FLAG,""))==role and
                mesh.find_child(str(Specialist.MARKER[role]),true,false)!=null,
                "specialist full native kit visible in original 3D viewport")
        studio.call("_infantry_review_look",180.0,"frente")
        must(is_equal_approx(
            (studio.get("model_root") as Node3D).rotation_degrees.y,180.0),
            role+" actual front camera transform")
        if role!="infantry_sniper":
            must((studio.call("_sniper_preview_report") as Dictionary).is_empty(),"no stale sniper proof when another infantry role is active")
        if role=="infantry_medic":
            # Real WebGL captures showed missing curved-arrow glyphs on both
            # devices. The compact text replacements must still call the
            # original camera actions, without replacing the active model.
            var common_camera: VBoxContainer=studio.get("studio_camera_panel") as VBoxContainer
            var left_button: Button=null
            var right_button: Button=null
            if common_camera!=null:
                for item in common_camera.find_children("*","Button",true,false):
                    var rotation_button: Button=item as Button
                    if rotation_button.text=="Izq. 45°":
                        left_button=rotation_button
                    elif rotation_button.text=="Der. 45°":
                        right_button=rotation_button
            must(left_button!=null and right_button!=null,"readable camera rotation labels")
            if left_button!=null and right_button!=null:
                must(left_button.is_visible_in_tree() and right_button.is_visible_in_tree(),"both real camera buttons visible")
                left_button.pressed.emit()
                must(is_equal_approx(float(studio.get("_yaw")),135.0) and is_equal_approx(mesh.rotation_degrees.y,135.0),"left button rotates native medic -45 degrees")
                right_button.pressed.emit()
                must(is_equal_approx(float(studio.get("_yaw")),180.0) and is_equal_approx(mesh.rotation_degrees.y,180.0),"right button restores native medic +45 degrees")
                must(studio.get("model_root")==mesh and mesh.get_parent()==original_preview,"camera labels never replace the selected model")
        studio.call("_infantry_review_version",false)
        var v1: Node3D=studio.get("model_root") as Node3D
        must(v1!=null and bool(v1.get_meta(
            "tarvoka_infantry_family_v1",false))
            and not bool(v1.get_meta("tarvoka_infantry_sculpt_finish_v2",false)),
            role+" uses genuine native V1 mesh rather than fake overlay")
        must(v1!=null and v1.get_parent()==original_preview,
            role+" V1 comparison remains in same 3D viewport")
        if role=="infantry_medic":
            var historic: Dictionary=studio.call("_medic_preview_report")
            must(historic.get("revision","")=="V1" and not bool(historic.get("review_only",true)), "medical report identifies actual V1 not stale V86")
        studio.call("_infantry_review_version",true)
        var v2: Node3D=studio.get("model_root") as Node3D
        must(v2!=null and bool(v2.get_meta(
            "tarvoka_infantry_sculpt_finish_v2",false)),
            role+" restores real improved V2 sculpt")
        must(v2!=null and v2.get_parent()==original_preview,
            role+" V2 comparison remains in same 3D viewport")
        if role=="infantry_logistic":
            check_studio_logistic_v94(v2,0)
            must(bool(studio.call("_logistic_entry_rear")),"logistic entry selects actual rear view")
            var logistic: Dictionary=studio.call("_logistic_preview_report")
            must(logistic.get("revision","")=="V94.5" and logistic.get("pack_parts",0)==3 and logistic.get("pack_triangles",0)==240 and bool(logistic.get("native_viewport",false)) and bool(logistic.get("physical_pack",false)) and float(logistic.get("rear_alignment",0.0))>0.65,"logistic native evidence for the real fitted pack")
            must((logistic.get("transparent_meshes",[]) as Array).is_empty() and bool(logistic.get("faction_paint_valid",false)),"logistic visible model opaque with exact faction paint")
            var logistic_window: Vector2i=root.size
            for logistic_size in [Vector2i(1280,720),Vector2i(844,390)]:
                root.size=logistic_size
                await process_frame
                await process_frame
                studio.call("_infantry_review_focus",false)
                must(bool(studio.call("_logistic_entry_rear")),"logistic rear view after resize")
                var fitted_frame: Dictionary=studio.call("_logistic_framing_evidence")
                must(float(fitted_frame.get("height_ratio",0.0))>=0.65 and float(fitted_frame.get("height_ratio",2.0))<=0.79 and absf(float(fitted_frame.get("center_y_ratio",1.0)))<0.02 and absf(float(fitted_frame.get("center_x_ratio",1.0)))<0.02,"logistic full body centered and enlarged "+str(logistic_size))
                studio.call("_logistic_camera_fit",true)
                var stable_logistic_camera: Camera3D=studio.get("camera") as Camera3D
                var stable_logistic_transform: Transform3D=stable_logistic_camera.global_transform
                for logistic_angle in range(0,360,15):
                    studio.call("_infantry_review_spin_tick",float(logistic_angle))
                    var sample_logistic: Dictionary=studio.call("_logistic_framing_evidence")
                    must(absf(float(sample_logistic.get("center_x_ratio",1.0)))+float(sample_logistic.get("width_ratio",2.0))*0.5<=0.43 and absf(float(sample_logistic.get("center_y_ratio",1.0)))+float(sample_logistic.get("height_ratio",2.0))*0.5<=0.41 and stable_logistic_camera.global_transform.is_equal_approx(stable_logistic_transform),"logistic 360 stable unclipped "+str([logistic_size,logistic_angle]))
            root.size=logistic_window
            await process_frame
            await process_frame
            studio.call("_logistic_entry_rear")
            studio.call("_infantry_review_spin")
            var paused_orbit: Tween=studio.get("infantry_360_tween") as Tween
            must(paused_orbit!=null and paused_orbit.is_running(),"logistic actual turntable starts")
            if paused_orbit!=null:
                paused_orbit.pause()
                studio.call("_logistic_entry_rear")
                # Godot 4.3 kill() marks a Tween dead immediately, but SceneTree clears valid on its next processing pass.
                must(studio.get("infantry_360_tween")==null and not paused_orbit.is_running() and not paused_orbit.custom_step(0.0),"logistic paused orbit stopped immediately by rear view")
                await process_frame
                await process_frame
                must(not paused_orbit.is_valid(),"logistic killed orbit removed by SceneTree")
            studio.call("_infantry_play","work")
            var paused_work: Tween=studio.get("_infantry_tween") as Tween
            must(paused_work!=null and paused_work.is_running(),"logistic actual service starts")
            if paused_work!=null:
                paused_work.pause()
                paused_work.custom_step(0.575)
                studio.call("_on_faction",5)
                must(studio.get("_infantry_tween")==null and not paused_work.is_running() and not paused_work.custom_step(0.0),"logistic paused service stopped immediately by faction rebuild")
                var recolored_logistic: Node3D=studio.get("model_root") as Node3D
                var recolored_report: Dictionary=studio.call("_logistic_preview_report")
                must(recolored_logistic!=v2 and recolored_report.get("faction",-1)==5 and bool(recolored_report.get("faction_paint_valid",false)),"logistic faction rebuild uses correct new physical model")
                # Compare the replaced node before the queued free is processed.
                await process_frame
                await process_frame
                must(not paused_work.is_valid(),"logistic killed service removed by SceneTree")
                studio.call("_on_faction",0)
                v2=studio.get("model_root") as Node3D
                studio.call("_infantry_play","work")
                var completed_work: Tween=studio.get("_infantry_tween") as Tween
                if completed_work!=null:
                    completed_work.pause()
                    completed_work.custom_step(1.16)
                    must(studio.get("_infantry_tween")==null and bool((studio.call("_logistic_preview_report") as Dictionary).get("physical_pack",false)),"logistic completed service restores idle model")
            must(studio.call("_infantry_review_edition")=="V94.5","same Studio identifies actual logistics version")
            var plate: MeshInstance3D=v2.find_child("V4_EtiquetaLogistica",true,false) as MeshInstance3D
            if plate!=null:
                plate.visible=false
                must(studio.call("_infantry_review_edition")=="unverified","hidden logistics badge cannot certify version")
                plate.visible=true
                must(studio.call("_infantry_review_edition")=="V94.5","restored logistics badge recovers version")
                var original_transform: Transform3D=plate.transform
                plate.position.z+=0.05
                must(studio.call("_infantry_review_edition")=="unverified","detached logistics badge cannot certify version")
                plate.transform=original_transform
                var original_mesh: Mesh=plate.mesh
                plate.mesh=original_mesh.duplicate() as Mesh
                must(studio.call("_infantry_review_edition")=="unverified","substituted mesh cannot reuse verified receipt")
                plate.mesh=original_mesh
                must(studio.call("_infantry_review_edition")=="V94.5","restored exact mesh and anchor recover version")
        if role=="infantry_sniper":
            must(bool(v2.get_meta(Models.SNIPER_STUDIO_PREVIEW,false)) and bool(v2.get_meta("tarvoka_sniper_rounded_crown_v97",false)) and str(studio.call("_infantry_review_edition"))=="V97 · revisión","V97 real isolated sniper edition")
            var sniper_report: Dictionary=studio.call("_sniper_preview_report")
            must(str(sniper_report.get("revision",""))=="V97-review" and int(sniper_report.get("crown_vertices",0))==2112 and bool(sniper_report.get("optics",false)) and bool(sniper_report.get("native_viewport",false)) and int(sniper_report.get("lod",0))==13,"browser evidence derives from actual V97 geometry")
            must((sniper_report.get("transparent_meshes",[]) as Array).is_empty(),"browser evidence finds no unintended transparent sniper pieces")
            var sniper_crown: MeshInstance3D=v2.find_child("V2_CascoEsferoideCerrado",true,false) as MeshInstance3D
            var sniper_lens: MeshInstance3D=v2.find_child("V2_VisorOpacoPBR",true,false) as MeshInstance3D
            var sniper_frame: MeshInstance3D=v2.find_child("V95_SniperOpticsFrame",true,false) as MeshInstance3D
            must(sniper_crown!=null and sniper_crown.mesh.get_faces().size()==2112 and sniper_frame!=null and sniper_lens!=null,"V97 native crown and optical hardware")
            if sniper_lens!=null:
                var stages: Array=sniper_lens.get_meta("tarvoka_infantry_v7_stage_materials",[])
                must(stages.size()==5,"V97 reversible optical material palette")
                if stages.size()==5:
                    must(NativeInfantry.set_damage(v2,3) and Models.pose_model(role,v2,"idle",0.0) and sniper_lens.material_override==stages[3],"V97 damage routes to actual isolated sculpt")
                    Models.restore_model_pose(role,v2)
                    must(sniper_lens.material_override==stages[0],"V97 restore routes to isolated sculpt")
            must(Models.pose_model(role,v2,"run",0.5),"V97 native run uses isolated sculpt")
            Models.restore_model_pose(role,v2)
            var battle_sniper: Node3D=Models.build(role,0,true,13)
            must(battle_sniper!=null and not battle_sniper.has_meta(Models.SNIPER_STUDIO_PREVIEW) and battle_sniper.find_child("V95_SniperOpticsFrame",true,false)==null,"V97 never selected by gameplay constructor")
            if battle_sniper!=null:
                battle_sniper.free()
            # Godot 4.3 clears killed Tween validity on SceneTree processing, not kill().
            studio.call("_infantry_review_spin")
            var sniper_orbit: Tween=studio.get("infantry_360_tween") as Tween
            must(sniper_orbit!=null and sniper_orbit.is_running(),"sniper native orbit starts")
            if sniper_orbit!=null:
                sniper_orbit.pause()
                studio.call("_infantry_review_look",90.0,"perfil")
                must(studio.get("infantry_360_tween")==null and not sniper_orbit.is_running() and not sniper_orbit.custom_step(0.0),"sniper paused orbit killed by manual angle")
                await process_frame
                await process_frame
                must(not sniper_orbit.is_valid() and is_equal_approx(v2.rotation_degrees.y,90.0),"sniper retired orbit cannot overwrite manual angle")
            studio.call("_infantry_play","run")
            var sniper_run: Tween=studio.get("_infantry_tween") as Tween
            must(sniper_run!=null and sniper_run.is_running(),"sniper native run starts")
            if sniper_run!=null:
                sniper_run.pause()
                sniper_run.custom_step(0.4)
                studio.call("_on_faction",5)
                must(studio.get("_infantry_tween")==null and not sniper_run.is_running() and not sniper_run.custom_step(0.0),"sniper paused run killed by faction rebuild")
                var replacement_sniper: Node3D=studio.get("model_root") as Node3D
                must(replacement_sniper!=v2 and bool(replacement_sniper.get_meta(Models.SNIPER_STUDIO_PREVIEW,false)),"sniper faction rebuild retains V97 mesh")
                await process_frame
                await process_frame
                must(not sniper_run.is_valid(),"sniper killed run cleared by SceneTree")
                studio.call("_on_faction",0)
                v2=studio.get("model_root") as Node3D
            studio.call("_infantry_play","run")
            var sniper_lod_run: Tween=studio.get("_infantry_tween") as Tween
            if sniper_lod_run!=null:
                sniper_lod_run.pause()
                studio.call("_infantry_review_lod",8)
                must(studio.get("_infantry_tween")==null and not sniper_lod_run.custom_step(0.0),"sniper paused run killed by LOD change")
                await process_frame
                await process_frame
                must(not sniper_lod_run.is_valid(),"sniper LOD change removes old run")
                studio.call("_infantry_review_lod",13)
                v2=studio.get("model_root") as Node3D
            must(bool(v2.get_meta(Models.SNIPER_STUDIO_PREVIEW,false)),"sniper motion checks preserve V97")
            var sniper_window: Vector2i=root.size
            for sniper_size in [Vector2i(1280,720),Vector2i(844,390)]:
                root.size=sniper_size
                await process_frame
                await process_frame
                studio.call("_infantry_review_focus",false)
                for sniper_angle in [0.0,90.0,180.0,270.0]:
                    studio.call("_infantry_review_look",sniper_angle,"general")
                    var sniper_frame_receipt: Dictionary=studio.call("_sniper_framing_evidence")
                    var sniper_right: float=absf(float(sniper_frame_receipt.get("center_x_ratio",1.0)))+float(sniper_frame_receipt.get("width_ratio",2.0))*0.5
                    var sniper_top: float=absf(float(sniper_frame_receipt.get("center_y_ratio",1.0)))+float(sniper_frame_receipt.get("height_ratio",2.0))*0.5
                    must(sniper_right<=0.43 and sniper_top<=0.41,"sniper actual full-body frame unclipped "+str([sniper_size,sniper_angle]))
                studio.call("_sniper_camera_fit",true)
                var sniper_camera: Camera3D=studio.get("camera") as Camera3D
                var sniper_stable: Transform3D=sniper_camera.global_transform
                for sniper_angle in range(0,360,15):
                    studio.call("_infantry_review_spin_tick",float(sniper_angle))
                    var sniper_sample: Dictionary=studio.call("_sniper_framing_evidence")
                    must(absf(float(sniper_sample.get("center_x_ratio",1.0)))+float(sniper_sample.get("width_ratio",2.0))*0.5<=0.43 and absf(float(sniper_sample.get("center_y_ratio",1.0)))+float(sniper_sample.get("height_ratio",2.0))*0.5<=0.41 and sniper_camera.global_transform.is_equal_approx(sniper_stable),"sniper stable 360 envelope "+str([sniper_size,sniper_angle]))
            root.size=sniper_window
            await process_frame
            await process_frame
            studio.call("_infantry_review_look",-32.0,"general")
        if role=="infantry_medic":
            var medical: Dictionary=studio.call("_medic_preview_report")
            must(str(medical.get("revision",""))=="V93" and int(medical.get("pieces",0))==10 and int(medical.get("curved_helmet_parts",0))==2 and bool(medical.get("native_viewport",false)),
                "actual V86 medical review in same native Studio viewport")
            must(str(studio.call("_infantry_review_edition"))=="V93","medical active edition readout identifies V86")
            must(int(medical.get("forearm_parts",0))==2 and int(medical.get("case_hardware",0))==2 and bool(medical.get("protected_collar",false)) and bool(medical.get("panoramic_lens",false)) and bool(medical.get("fitted_optics",false)) and int(medical.get("sculpted_armor",0))==3 and int(medical.get("lower_armor",0))==6 and int(medical.get("knee_caps",0))==2 and int(medical.get("load_harness",0))==4 and int(medical.get("case_protection",0))==4 and int(medical.get("shoulder_plates",0))==4 and int(medical.get("shoulder_rims",0))==4 and int(medical.get("sleeve_clearance",0))==4 and int(medical.get("tucked_sleeves",0))==2 and int(medical.get("continuous_seams",0))==2 and int(medical.get("dorsal_badge",0))==1 and int(medical.get("pack_closure",0))==1 and int(medical.get("waist_bevel",0))==2 and int(medical.get("strap_identifiers",0))==2 and int(medical.get("front_plates",0))==3 and bool(medical.get("service_stance",false)) and not bool(medical.get("service_lowered",true)) and bool(medical.get("service_attention",false)) and not bool(medical.get("service_focused",true)),
                "V86 actual harness, protective case and four conformal shoulder rims alongside earlier medical geometry")
            must(int(medical.get("face_parts",0))==8 and int(medical.get("face_triangles",0))==720 and int(medical.get("face_optics",0))==4,"V91 actual closed face detail receipt")
            var v91_eye: MeshInstance3D=v2.find_child("V91_MedicEye_1",true,false) as MeshInstance3D
            must(v91_eye!=null and v91_eye.mesh!=null,"V91 physical optic")
            if v91_eye!=null:
                var old_eye: Vector3=v91_eye.position
                v91_eye.position.z-=0.12
                var invalid_face: Dictionary=studio.call("_medic_preview_report")
                must(invalid_face.get("revision","")=="V88" and int(invalid_face.get("face_parts",0))==7,"V91 rejects detached real eye despite marker")
                v91_eye.position=old_eye
                must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V93","V91 physical optic restoration")
            must(int(medical.get("ear_rings",0))==2 and bool(medical.get("jaw_integrated",false)) and bool(medical.get("smooth_helmet",false)),"V92 real improved helmet and lateral rings")
            # Compare optimized receipt rays with the original art fitter
            # for every unique projected sample on each physical support.
            for part_name in MedicalArt.MEDIC_FACE_PARTS_V91+MedicalArt.MEDIC_EAR_RINGS_V92:
                var detail: MeshInstance3D=v2.find_child(part_name,true,false) as MeshInstance3D
                if detail==null or detail.mesh==null:
                    must(false,"medical ray comparison missing "+part_name)
                    continue
                var lateral: bool=part_name.begins_with("V92_MedicEarRing_")
                var support_name: String=str(detail.get_meta("tarvoka_v92_ear_support" if lateral else "tarvoka_v91_support",""))
                var support: MeshInstance3D=v2.find_child(support_name,true,false) as MeshInstance3D
                if support==null or support.mesh==null:
                    must(false,"medical ray comparison missing support")
                    continue
                var faces: PackedVector3Array=support.mesh.get_faces()
                var bounds: AABB=support.mesh.get_aabb()
                var relative: Transform3D=support.transform.affine_inverse()*detail.transform
                var samples: Dictionary={}
                var side: int=int(detail.get_meta("tarvoka_v92_side",0))
                for vertex in detail.mesh.get_faces():
                    var p: Vector3=relative*vertex
                    var key:=Vector2(p.y,p.z) if lateral else Vector2(p.x,p.y)
                    if samples.has(key):
                        continue
                    samples[key]=true
                    var original: float=MedicalArt.side_surface_v34(support.mesh,side,p.y,p.z) if lateral else MedicalArt.boot_front_surface_v32(support.mesh,p.x,p.y)
                    var outside: float=bounds.end.x+1.0 if side>0 else bounds.position.x-1.0
                    var origin:=Vector3(outside,p.y,p.z) if lateral else Vector3(p.x,p.y,bounds.position.z-1.0)
                    var direction:=Vector3(-side,0,0) if lateral else Vector3(0,0,1)
                    var actual: float=float(studio.call("_medic_probe_surface",faces,origin,direction,0 if lateral else 2,float(side) if lateral else -1.0))
                    must(is_finite(original) and is_equal_approx(actual,original),"medical optimized ray preserves exact support "+part_name)
            var v92_ring: MeshInstance3D=v2.find_child("V92_MedicEarRing_1",true,false) as MeshInstance3D
            must(v92_ring!=null and v92_ring.mesh!=null,"V92 actual ear ring")
            if v92_ring!=null:
                var original_ring: Vector3=v92_ring.position
                v92_ring.position.x+=0.12
                var invalid_ear: Dictionary=studio.call("_medic_preview_report")
                must(invalid_ear.get("revision","")=="V91" and int(invalid_ear.get("ear_rings",0))==1,"V92 rejects detached ring")
                v92_ring.position=original_ring
                must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V93","V92 ring restored")
            must(int(medical.get("legacy_clearance",0))==3,"V93 three legacy renderers actually hidden")
            for label in MedicalArt.MEDIC_LEGACY_HEAD_V93:
                var old_part: MeshInstance3D=v2.find_child(label,true,false) as MeshInstance3D
                must(old_part!=null and old_part.mesh!=null and not old_part.visible,"V93 keeps historical node hidden "+label)
                if old_part==null:
                    continue
                old_part.show()
                var occluded: Dictionary=studio.call("_medic_preview_report")
                must(occluded.get("revision","")=="V92" and int(occluded.get("legacy_clearance",0))==2,"V93 rejects actual reappearing legacy geometry "+label)
                old_part.hide()
                must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V93","V93 restored legacy clearance")
            # Exercise the isolated snapshot rather than the tactical art.
            var rim_names: Array[String]=[]
            for side in [-1,1]:
                var shoulder: MeshInstance3D=v2.find_child("Hombrera_%d"%side,true,false) as MeshInstance3D
                var sleeve: MeshInstance3D=v2.find_child("V2_MangaCerrada_%d"%side,true,false) as MeshInstance3D
                must(shoulder!=null and sleeve!=null and sleeve.mesh is ArrayMesh and sleeve.mesh.get_faces().size()==960 and sleeve.get_parent()==shoulder.get_parent() and bool(sleeve.get_meta("tarvoka_v80_tucked_sleeve",false)),"V86 two actual original sleeves remain on the articulated arm")
                for face in [-1,1]:
                    var name_rim: String="V77_ArmorShoulder_%d_%d"%[side,face]
                    rim_names.append(name_rim)
                    var rim: MeshInstance3D=v2.find_child(name_rim,true,false) as MeshInstance3D
                    must(shoulder!=null and rim!=null and rim.get_parent()==shoulder and rim.mesh is ArrayMesh and rim.mesh.get_faces().size()==576 and bool(rim.get_meta("tarvoka_v78_rim",false)) and bool(rim.get_meta("tarvoka_v79_envelope",false)) and (int(rim.get_meta("tarvoka_v79_sleeve_samples",0))>0)==(face>0),"V86 real plate attached to the animated shoulder in native Studio")
            # A missing physical rim must lower the reported revision.
            var receipt_rim: MeshInstance3D=v2.find_child(rim_names[0],true,false) as MeshInstance3D
            if receipt_rim!=null:
                receipt_rim.remove_meta("tarvoka_v78_rim")
                must(str((studio.call("_medic_preview_report") as Dictionary).get("revision",""))=="V77","missing V86 rim evidence cannot retain V86 label")
                receipt_rim.set_meta("tarvoka_v78_rim",true)
                receipt_rim.remove_meta("tarvoka_v79_envelope")
                must(str((studio.call("_medic_preview_report") as Dictionary).get("revision",""))=="V78","missing actual sleeve envelope cannot retain V86 label")
                receipt_rim.set_meta("tarvoka_v79_envelope",true)
            var receipt_sleeve: MeshInstance3D=v2.find_child("V2_MangaCerrada_1",true,false) as MeshInstance3D
            if receipt_sleeve!=null:
                receipt_sleeve.remove_meta("tarvoka_v80_tucked_sleeve")
                must(str((studio.call("_medic_preview_report") as Dictionary).get("revision",""))=="V79","missing tucked sleeve cannot retain V86 label")
                receipt_sleeve.set_meta("tarvoka_v80_tucked_sleeve",true)
            var medical_case: MeshInstance3D=v2.find_child("V4_KitMedicoVerde",true,false) as MeshInstance3D
            for side in [-1,1]:
                var case_seam: MeshInstance3D=v2.find_child("V64_MedicalCaseSeam_%d"%side,true,false) as MeshInstance3D
                must(medical_case!=null and case_seam!=null and case_seam.get_parent()==medical_case and case_seam.mesh is ArrayMesh and case_seam.mesh.get_faces().size()==288 and int(case_seam.get_meta("tarvoka_v64_surface_samples",0))==34 and bool(case_seam.get_meta("tarvoka_v81_continuous_seam",false)),"V86 actual two continuous medical case seams")
                if case_seam!=null:
                    case_seam.remove_meta("tarvoka_v81_continuous_seam")
                    var missing_seam: Dictionary=studio.call("_medic_preview_report")
                    must(missing_seam.get("revision","")=="V80" and int(missing_seam.get("continuous_seams",0))==1,"missing one physical seam cannot retain V86 label")
                    case_seam.set_meta("tarvoka_v81_continuous_seam",true)
                    var seam_visible: bool=case_seam.visible
                    case_seam.hide()
                    var hidden_seam: Dictionary=studio.call("_medic_preview_report")
                    must(hidden_seam.get("revision","")=="V80" and int(hidden_seam.get("continuous_seams",0))==1,"hidden medical seam cannot retain V86 label")
                    case_seam.visible=seam_visible
                    var seam_mesh: Mesh=case_seam.mesh
                    case_seam.mesh=null
                    var absent_geometry: Dictionary=studio.call("_medic_preview_report")
                    must(absent_geometry.get("revision","")!="V86" and int(absent_geometry.get("continuous_seams",0))==1,"empty medical seam mesh cannot retain V86 label")
                    case_seam.mesh=seam_mesh
                    must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V93","restored visible seam geometry recovers V86")
            var dorsal_badge: MeshInstance3D=v2.find_child("V2_FaccionMochilaDorsal",true,false) as MeshInstance3D
            var dorsal_pack: MeshInstance3D=v2.find_child("V2_MochilaOrganica",true,false) as MeshInstance3D
            must(dorsal_badge!=null and dorsal_pack!=null and dorsal_badge.get_parent()==dorsal_pack.get_parent() and dorsal_badge.mesh is ArrayMesh and dorsal_badge.mesh.get_faces().size()==144 and int(dorsal_badge.get_meta("tarvoka_v82_dorsal_samples",0))==25,"V86 actual closed conformal badge remains in original viewport")
            if dorsal_badge!=null:
                var dorsal_visible: bool=dorsal_badge.visible
                dorsal_badge.hide()
                var hidden_dorsal: Dictionary=studio.call("_medic_preview_report")
                must(hidden_dorsal.get("revision","")=="V81" and int(hidden_dorsal.get("dorsal_badge",-1))==0,"hidden badge cannot certify V86")
                dorsal_badge.visible=dorsal_visible
                dorsal_badge.remove_meta("tarvoka_medic_dorsal_badge_v82")
                must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V81","missing badge marker cannot certify V86")
                dorsal_badge.set_meta("tarvoka_medic_dorsal_badge_v82",true)
                var dorsal_mesh: Mesh=dorsal_badge.mesh
                dorsal_badge.mesh=null
                must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V81","missing badge geometry cannot certify V86")
                dorsal_badge.mesh=dorsal_mesh
                must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V93","restored physical badge recovers V86 proof")
            var pack_closure: MeshInstance3D=v2.find_child("V2_CierreMochila",true,false) as MeshInstance3D
            must(pack_closure!=null and dorsal_pack!=null and pack_closure.get_parent()==dorsal_pack.get_parent() and pack_closure.mesh is ArrayMesh and pack_closure.mesh.get_faces().size()==576,"V86 actual original fitted backpack closure")
            if pack_closure!=null:
                var closure_visible: bool=pack_closure.visible
                pack_closure.hide()
                var hidden_closure: Dictionary=studio.call("_medic_preview_report")
                must(hidden_closure.get("revision","")=="V82" and int(hidden_closure.get("pack_closure",-1))==0,"hidden closure cannot certify V83 or V86")
                pack_closure.visible=closure_visible
                var closure_mesh: Mesh=pack_closure.mesh
                pack_closure.mesh=null
                must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V82","missing closure geometry cannot certify V86")
                pack_closure.mesh=closure_mesh
                pack_closure.remove_meta("tarvoka_medic_pack_closure_v83")
                must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V82","missing closure marker cannot certify V86")
                pack_closure.set_meta("tarvoka_medic_pack_closure_v83",true)
                must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V93","restored backpack closure recovers V86")
            var waist_pouch: MeshInstance3D=v2.find_child("V4_BotiquinCintura",true,false) as MeshInstance3D
            for relief_name in ["V66_MedicHipFlap","V66_MedicHipLatch"]:
                var waist_relief: MeshInstance3D=v2.find_child(relief_name,true,false) as MeshInstance3D
                must(waist_pouch!=null and waist_relief!=null and waist_relief.get_parent()==waist_pouch and waist_relief.mesh is ArrayMesh and waist_relief.mesh.get_faces().size()==288,"V86 actual two fitted waist reliefs")
                if waist_relief!=null:
                    var relief_visible: bool=waist_relief.visible
                    waist_relief.hide()
                    var hidden_relief: Dictionary=studio.call("_medic_preview_report")
                    must(hidden_relief.get("revision","")=="V83" and int(hidden_relief.get("waist_bevel",-1))==1,"hidden waist relief cannot certify V86")
                    waist_relief.visible=relief_visible
                    var relief_mesh: Mesh=waist_relief.mesh
                    waist_relief.mesh=null
                    var empty_relief: Dictionary=studio.call("_medic_preview_report")
                    must(empty_relief.get("revision","")=="unverified" and int(empty_relief.get("pieces",-1))==9,"missing waist geometry invalidates original piece contract")
                    waist_relief.mesh=relief_mesh
                    waist_relief.remove_meta("tarvoka_v84_waist_bevel")
                    must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V83","missing waist marker cannot certify V86")
                    waist_relief.set_meta("tarvoka_v84_waist_bevel",true)
                    must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V93","restored waist relief recovers V86")
            for side in [-1,1]:
                var strap_tag: MeshInstance3D=v2.find_child("V2_FaccionCincha_%d"%side,true,false) as MeshInstance3D
                var tag_strap: MeshInstance3D=v2.find_child("V2_CinchaPortaequipo_%d"%side,true,false) as MeshInstance3D
                must(strap_tag!=null and tag_strap!=null and strap_tag.get_parent()==tag_strap.get_parent() and strap_tag.mesh is ArrayMesh and strap_tag.mesh.get_faces().size()==36 and str(strap_tag.get_meta("tarvoka_v85_strap_surface",""))==str(tag_strap.name),"V86 two real closed faction identifiers on original straps")
                if strap_tag!=null:
                    var tag_visible: bool=strap_tag.visible
                    strap_tag.hide()
                    var hidden_tag: Dictionary=studio.call("_medic_preview_report")
                    must(hidden_tag.get("revision","")=="V84" and int(hidden_tag.get("strap_identifiers",-1))==1,"hidden strap tag cannot certify V86")
                    strap_tag.visible=tag_visible
                    var tag_mesh: Mesh=strap_tag.mesh
                    strap_tag.mesh=null
                    must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V84","absent strap tag mesh cannot certify V86")
                    strap_tag.mesh=tag_mesh
                    strap_tag.remove_meta("tarvoka_medic_strap_identifiers_v85")
                    must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V84","absent strap tag marker cannot certify V86")
                    strap_tag.set_meta("tarvoka_medic_strap_identifiers_v85",true)
                    must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V93","restored physical tag recovers V86")
            for front_name in ["V2_FaccionPechoArticulada","V4_InsigniaMedicaFaccion","V44_MedicalBacking"]:
                var front_part: MeshInstance3D=v2.find_child(front_name,true,false) as MeshInstance3D
                must(front_part!=null and front_part.mesh is ArrayMesh and bool(front_part.get_meta("tarvoka_medic_front_plates_v86",false)),"V86 actual fitted frontal component")
                if front_part!=null:
                    var front_visible: bool=front_part.visible
                    front_part.hide()
                    var hidden_front: Dictionary=studio.call("_medic_preview_report")
                    must(hidden_front.get("revision","")=="V85" and int(hidden_front.get("front_plates",-1))==2,"hidden frontal component cannot certify V86")
                    front_part.visible=front_visible
                    var front_mesh: Mesh=front_part.mesh
                    front_part.mesh=null
                    must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V85","missing frontal mesh cannot certify V86")
                    front_part.mesh=front_mesh
                    front_part.remove_meta("tarvoka_medic_front_plates_v86")
                    must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V85","missing frontal marker cannot certify V86")
                    front_part.set_meta("tarvoka_medic_front_plates_v86",true)
                    must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V93","restored frontal component recovers V86")
            must(not bool(studio.call("_studio_apply_medical_entry_view","../../scene")),"medical view rejects arbitrary key")
            var original_window: Vector2i=root.size
            for window_size in [Vector2i(1280,720),Vector2i(844,390)]:
                root.size=window_size
                await process_frame
                await process_frame
                studio.call("_infantry_review_focus",false)
                var frame: Dictionary=studio.call("_medic_framing_evidence")
                var holder: Array=frame.get("holder_normalized",[])
                must(holder.size()==4 and float(holder[2])>float(holder[0]) and float(holder[3])>float(holder[1]),"medical receipt includes actual visible native canvas rectangle")
                must(float(frame.get("width_ratio",2.0))<=0.83 and float(frame.get("height_ratio",2.0))<=0.79 and absf(float(frame.get("center_x_ratio",1.0)))<0.02 and absf(float(frame.get("center_y_ratio",1.0)))<0.02,"medical full body centered without clipping at "+str(window_size))
                var orbit_camera: Camera3D=studio.get("camera") as Camera3D
                var start_yaw: float=float(studio.get("_yaw"))
                var body_size: float=orbit_camera.size
                var medical_identity: Node3D=studio.get("model_root") as Node3D
                must(bool(studio.call("_studio_apply_medical_entry_view"," CASCO ")),"medical head link uses fixed safe view")
                var link_frame: Dictionary=studio.call("_medic_framing_evidence")
                must(studio.get("model_root")==medical_identity and studio.get("preview")==original_preview and link_frame.get("focus","")=="helmet" and is_equal_approx(float(studio.get("_yaw")),180.0) and orbit_camera.size<body_size*0.65 and int(studio.get("studio_active_tab"))==1 and float(link_frame.get("front_alignment",-1.0))>=0.995,"medical head link magnifies and faces real same-model head at "+str(window_size))
                for inspection_yaw in [0.0,90.0,270.0]:
                    studio.call("_infantry_review_look",inspection_yaw,"perfil")
                    var angle_frame: Dictionary=studio.call("_medic_framing_evidence")
                    var alignment: float=float(angle_frame.get("front_alignment",2.0))
                    must((alignment<=-0.995 if inspection_yaw==0.0 else absf(alignment)<=0.02) and studio.get("model_root")==medical_identity,"medical true physical head angle "+str(inspection_yaw))
                studio.call("_infantry_review_focus",false)
                studio.call("_infantry_review_look",start_yaw,"general")
                for helmet in [false,true]:
                    studio.call("_infantry_review_focus",helmet)
                    var focused: Dictionary=studio.call("_medic_framing_evidence")
                    must(str(focused.get("focus",""))==("helmet" if helmet else "general") and float(focused.get("width_ratio",2.0))<=0.83 and float(focused.get("height_ratio",2.0))<=0.79,"medical actual selected mesh scope fits")
                    if helmet:
                        must(orbit_camera.size<body_size,"medical actual helmet closeup magnifies")
                    studio.call("_medic_camera_fit",true)
                    var stable: Transform3D=orbit_camera.global_transform
                    var stable_size: float=orbit_camera.size
                    for angle in range(0,360,15):
                        studio.call("_infantry_review_spin_tick",start_yaw+float(angle))
                        var sample: Dictionary=studio.call("_medic_framing_evidence")
                        var right: float=absf(float(sample.get("center_x_ratio",1.0)))+float(sample.get("width_ratio",2.0))*0.5
                        var top: float=absf(float(sample.get("center_y_ratio",1.0)))+float(sample.get("height_ratio",2.0))*0.5
                        must(right<=0.42 and top<=0.40 and orbit_camera.global_transform.is_equal_approx(stable) and is_equal_approx(orbit_camera.size,stable_size),"medical 360 envelope stable and unclipped "+str([window_size,helmet,angle]))
                    studio.call("_infantry_review_look",start_yaw,"general")
                studio.call("_infantry_review_focus",false)
            root.size=original_window
            await process_frame
            await process_frame
            studio.call("_infantry_review_focus",false)
            # Exercise the real controls, not only the analytic orbit envelope.
            studio.call("_infantry_review_focus",true)
            studio.call("_infantry_review_spin")
            var reset_spin: Tween=studio.get("infantry_360_tween") as Tween
            must(reset_spin!=null and reset_spin.is_running(),"medical helmet turntable started")
            studio.call("_studio_review_reset_camera")
            var reset_frame: Dictionary=studio.call("_medic_framing_evidence")
            must(studio.get("infantry_360_tween")==null and reset_spin!=null and not reset_spin.is_running() and reset_frame.get("focus","")=="general" and is_equal_approx(float(reset_frame.get("zoom",0.0)),1.0),"medical reset cancels real orbit and restores full-body framing")
            var reset_yaw: float=float(studio.get("_yaw"))
            await process_frame
            await process_frame
            must(reset_spin!=null and not reset_spin.is_valid() and is_equal_approx(float(studio.get("_yaw")),reset_yaw),"cancelled orbit removed from SceneTree and cannot override reset on later frames")
            studio.call("_infantry_review_spin")
            var stop_spin: Tween=studio.get("infantry_360_tween") as Tween
            studio.call("_studio_quick_stop")
            must(studio.get("infantry_360_tween")==null and stop_spin!=null and not stop_spin.is_running(),"medical Stop cancels turntable and returns to current-angle fit")
            await process_frame
            await process_frame
            must(stop_spin!=null and not stop_spin.is_valid(),"medical Stop orbit removed from SceneTree")
            studio.call("_infantry_review_spin")
            var paused_spin: Tween=studio.get("infantry_360_tween") as Tween
            if paused_spin!=null:
                paused_spin.pause()
            studio.call("_infantry_review_spin")
            var replacement_spin: Tween=studio.get("infantry_360_tween") as Tween
            must(paused_spin!=null and not paused_spin.is_running() and replacement_spin!=null and replacement_spin.is_running(),"medical restart invalidates even a paused turntable")
            await process_frame
            await process_frame
            must(paused_spin!=null and not paused_spin.is_valid() and replacement_spin!=null and replacement_spin.is_running(),"paused orbit retired while replacement remains active")
            studio.call("_infantry_review_look",90.0,"perfil")
            must(studio.get("infantry_360_tween")==null and replacement_spin!=null and not replacement_spin.is_running() and is_equal_approx(float(studio.get("_yaw")),90.0),"medical manual angle cancels replacement orbit")
            await process_frame
            await process_frame
            must(replacement_spin!=null and not replacement_spin.is_valid() and is_equal_approx(float(studio.get("_yaw")),90.0),"manual angle remains stable after SceneTree retires orbit")
            var tactical: Node3D=Models.build(role,0,true,8)
            must(tactical!=null and not bool(tactical.get_meta(Models.MEDIC_STUDIO_PREVIEW,false)),
                "medical Studio review never leaks into tactical build")
            if tactical!=null:
                for name_rim in rim_names:
                    must(tactical.find_child(name_rim,true,false)==null,"medical tactical LOD8 does not acquire hero rim "+name_rim)
                tactical.free()
            v2.remove_meta("tarvoka_medic_service_stance_v87")
            must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V86","missing service capability cannot certify V87")
            v2.set_meta("tarvoka_medic_service_stance_v87",true)
            v2.remove_meta("tarvoka_medic_service_attention_v88")
            must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V87","missing attention marker cannot certify V88")
            v2.set_meta("tarvoka_medic_service_attention_v88",true)
            var service_pouch: MeshInstance3D=v2.find_child("V6_MedicalPouch",true,false) as MeshInstance3D
            must(service_pouch!=null and service_pouch.mesh!=null,"V88 actual pouch mesh")
            if service_pouch!=null:
                var saved_pouch_mesh: Mesh=service_pouch.mesh
                service_pouch.mesh=null
                must((studio.call("_medic_preview_report") as Dictionary).get("revision","")=="V87","V88 rejects missing physical pouch mesh")
                service_pouch.mesh=saved_pouch_mesh
            var service_torso: Node3D=v2.find_child("TorsoRig",true,false) as Node3D
            var service_head: Node3D=v2.find_child("CabezaRig",true,false) as Node3D
            var torso_rest: Transform3D=service_torso.transform
            var head_rest: Transform3D=service_head.transform
            var service_weapon: Node3D=v2.find_child("ArmamentoRig",true,false) as Node3D
            var service_prop: Node3D=v2.find_child("V6_EquipoServicioRig",true,false) as Node3D
            var service_hand: Node3D=v2.find_child("V2_PalmaGuante_1",true,false) as Node3D
            var weapon_rest: Transform3D=service_weapon.transform
            for service_action in ["work","repair"]:
                must(Models.pose_model(role,v2,service_action,0.5),"V87 actual medical assistance pose")
                var active_service: Dictionary=studio.call("_medic_preview_report")
                must(active_service.get("revision","")=="V93" and bool(active_service.get("service_lowered",false)) and service_weapon.basis.x.normalized().y< -0.63 and service_prop.visible and service_hand.get_parent()==service_prop,"V87 actual lowered weapon and original active medical tool")
                must(bool(active_service.get("service_attention",false)) and bool(active_service.get("service_focused",false)) and absf(service_torso.rotation_degrees.x+8.0)<0.002 and absf(service_head.rotation_degrees.x+14.0)<0.002 and absf(service_head.rotation_degrees.y+9.0)<0.002,"V88 actual focused service posture")
                var saved_head_rotation: Vector3=service_head.rotation_degrees
                service_head.rotation_degrees=Vector3(8.0,0,0)
                must(not bool((studio.call("_medic_preview_report") as Dictionary).get("service_focused",true)),"V88 rejects a head looking away from the tool")
                service_head.rotation_degrees=saved_head_rotation
                Models.restore_model_pose(role,v2)
                var restored_service: Dictionary=studio.call("_medic_preview_report")
                must(not bool(restored_service.get("service_lowered",true)) and service_weapon.transform.is_equal_approx(weapon_rest) and not service_prop.visible and service_hand.get_parent()==service_weapon and torso_rest.is_equal_approx(service_torso.transform) and head_rest.is_equal_approx(service_head.transform) and not bool(restored_service.get("service_focused",true)),"V88 exact repeatable restoration")
            # Exercise connected animation buttons and a deterministic midpoint.
            studio.call("_studio_select_tab",0)
            var medical_inventory: VBoxContainer=studio.get("studio_animation_inventory") as VBoxContainer
            var medical_work: Button=null
            var medical_stop: Button=null
            if medical_inventory!=null:
                for item in medical_inventory.get_children():
                    if item is Button and item.text=="Asistencia médica (animación)":
                        medical_work=item as Button
                    elif item is Button and item.text=="Detener y restablecer pose":
                        medical_stop=item as Button
            must(medical_work!=null and medical_stop!=null and medical_work.is_visible_in_tree() and medical_stop.is_visible_in_tree(),"medical actual service/stop buttons")
            if medical_work!=null and medical_stop!=null:
                medical_work.pressed.emit()
                var medical_motion: Tween=studio.get("_infantry_tween") as Tween
                must(medical_motion!=null and medical_motion.is_running(),"actual service button starts tween")
                if medical_motion!=null:
                    medical_motion.pause()
                    medical_motion.custom_step(0.575)
                    var midway: Dictionary=studio.call("_medic_preview_report")
                    must(bool(midway.get("service_active",false)) and bool(midway.get("service_lowered",false)) and bool(midway.get("service_focused",false)),"actual button reaches physical V88 service plateau")
                    medical_stop.pressed.emit()
                    var stopped: Dictionary=studio.call("_medic_preview_report")
                    must(studio.get("_infantry_tween")==null and not medical_motion.is_running() and not bool(stopped.get("service_active",true)) and not bool(stopped.get("service_focused",true)) and service_weapon.transform.is_equal_approx(weapon_rest),"actual Stop retires paused tween and restores model")
                    await process_frame
                    await process_frame
                    must(not medical_motion.is_valid() and service_weapon.transform.is_equal_approx(weapon_rest),"retired service tween cannot change restored model")
                medical_work.pressed.emit()
                var complete_motion: Tween=studio.get("_infantry_tween") as Tween
                must(complete_motion!=null,"repeat starts new medical tween")
                if complete_motion!=null:
                    complete_motion.pause()
                    complete_motion.custom_step(0.575)
                    complete_motion.custom_step(0.60)
                    var completed: Dictionary=studio.call("_medic_preview_report")
                    must(studio.get("_infantry_tween")==null and not bool(completed.get("service_active",true)) and not bool(completed.get("service_focused",true)),"medical animation naturally returns to idle receipt")
                studio.call("_studio_select_tab",1)
        # Switch between genuine dense 3D hero and smaller tactical LOD8
        # without changing the original Godot SubViewport or controls.
        studio.call("_infantry_review_lod",8)
        var low: Node3D=studio.get("model_root") as Node3D
        var view_camera: Camera3D=studio.get("camera") as Camera3D
        must(low!=null and int(low.get_meta(
            "tarvoka_infantry_lod",0))==8 and bool(low.get_meta(
            "tarvoka_infantry_v3_tactical_identity",false)),
            role+" uses physical tactical LOD8 colors")
        must(low!=null and low.get_parent()==original_preview and
            studio.get("preview")==original_preview,
            role+" LOD8 shares SAME live unit/building 3D viewport")
        must(view_camera!=null and view_camera.size>7.0,
            role+" tactical distance preview actually moves camera out")
        if role=="infantry_logistic":
            must(low!=null and not low.has_meta(Models.LOGISTIC_STUDIO_PREVIEW) and not low.has_meta(LogisticArt.LOGISTIC_PACK_V94) and studio.call("_infantry_review_edition")=="V2","logistic LOD8 remains tactical and is labeled accurately")
            var low_logistic: Dictionary=studio.call("_logistic_preview_report")
            must(not bool(low_logistic.get("physical_pack",true)) and low_logistic.get("pack_parts",-1)==0 and low_logistic.get("lod",0)==8,"logistic receipt cannot falsely certify LOD8")
        if role=="infantry_sniper":
            must(not low.has_meta(Models.SNIPER_STUDIO_PREVIEW) and low.find_child("V95_SniperOpticsFrame",true,false)==null,"V97 LOD8 does not inherit premium geometry")
            var low_report: Dictionary=studio.call("_sniper_preview_report")
            must(str(low_report.get("revision",""))!="V97-review" and not bool(low_report.get("review_only",true)),"browser evidence cannot certify tactical LOD8 as V97")
        if role=="infantry_medic":
            var low_receipt: Dictionary=studio.call("_medic_preview_report")
            must(low_receipt.get("revision","")=="V2-LOD8" and int(low_receipt.get("lod",0))==8 and int(low_receipt.get("pieces",-1))==0 and int(low_receipt.get("load_harness",-1))==0 and int(low_receipt.get("case_protection",-1))==0 and int(low_receipt.get("shoulder_plates",-1))==0 and int(low_receipt.get("shoulder_rims",-1))==0 and int(low_receipt.get("sleeve_clearance",-1))==0 and int(low_receipt.get("tucked_sleeves",-1))==0 and int(low_receipt.get("continuous_seams",-1))==0 and int(low_receipt.get("dorsal_badge",-1))==0 and int(low_receipt.get("pack_closure",-1))==0 and int(low_receipt.get("waist_bevel",-1))==0 and int(low_receipt.get("strap_identifiers",-1))==0 and int(low_receipt.get("front_plates",-1))==0 and not bool(low_receipt.get("service_stance",true)) and not bool(low_receipt.get("service_lowered",true)) and not bool(low_receipt.get("service_attention",true)) and not bool(low_receipt.get("service_focused",true)) and int(low_receipt.get("face_parts",-1))==0 and int(low_receipt.get("ear_rings",-1))==0 and int(low_receipt.get("legacy_clearance",-1))==0 and not bool(low_receipt.get("jaw_integrated",true)) and not bool(low_receipt.get("smooth_helmet",true)),"medical tactical comparison does not falsely claim V86 detail")
        studio.call("_on_faction",5)
        var recolored: Node3D=studio.get("model_root") as Node3D
        var badge: MeshInstance3D=recolored.find_child(
            "V3_IdentidadPechoMapa",true,false) as MeshInstance3D
        var mat: StandardMaterial3D=badge.material_override as StandardMaterial3D if badge!=null else null
        must(mat!=null and mat.albedo_color.is_equal_approx(
            Models.faction_paint_color(5)) and
            int(recolored.get_meta("tarvoka_infantry_lod",0))==8,
            role+" faction picker repaints actual LOD8 3D mesh, not only label")
        studio.call("_infantry_review_version",false)
        var lite_v1: Node3D=studio.get("model_root") as Node3D
        must(lite_v1!=null and int(lite_v1.get_meta(
            "tarvoka_infantry_lod",0))==8 and
            not bool(lite_v1.get_meta("tarvoka_infantry_sculpt_finish_v2",false)),
            role+" genuine V1 comparison also respects tactical LOD8")
        studio.call("_infantry_review_version",true)
        var lite_v2: Node3D=studio.get("model_root") as Node3D
        must(lite_v2!=null and bool(lite_v2.get_meta(
            "tarvoka_infantry_v3_tactical_identity",false)),
            role+" can restore V2 LOD8 after comparing V1")
        studio.call("_infantry_review_lod",13)
        var detailed: Node3D=studio.get("model_root") as Node3D
        must(detailed!=null and int(detailed.get_meta(
            "tarvoka_infantry_lod",0))==13 and not bool(
            detailed.get_meta("tarvoka_infantry_v3_tactical_identity",false)),
            role+" returns to original LOD13 detailed soldier")
        must(view_camera!=null and view_camera.size<5.5,
            role+" detail mode restores near camera")
        if role=="infantry_logistic":
            check_studio_logistic_v94(detailed,5)
        studio.call("_on_faction",0)
        var final_soldier: Node3D=studio.get("model_root") as Node3D
        var original_badge: MeshInstance3D=final_soldier.find_child(
            "V2_FaccionPechoArticulada",true,false) as MeshInstance3D
        var original_mat: StandardMaterial3D=(
            original_badge.material_override as StandardMaterial3D
            if original_badge!=null else null)
        must(original_mat!=null and original_mat.albedo_color.is_equal_approx(
            Models.faction_paint_color(0)),
            role+" hero colors restore exactly after switching factions")
        if role=="infantry_sniper":
            must(bool(final_soldier.get_meta(Models.SNIPER_STUDIO_PREVIEW,false)) and final_soldier.find_child("V95_SniperOpticsFrame",true,false)!=null,"V97 restoration after LOD/faction switching")
        if role=="infantry_medic":
            var active: Dictionary=studio.call("_medic_preview_report")
            must(active.get("revision","")=="V93" and int(active.get("faction",-1))==0 and int(active.get("lod",0))==13,"medical active evidence tracks faction and LOD restoration")
            var saved_camera: Transform3D=studio.get("_medic_camera_saved")
            studio.call("_infantry_review_spin")
            var leaving_spin: Tween=studio.get("infantry_360_tween") as Tween
            studio.call("_display_role","infantry_engineer")
            must(studio.get("infantry_360_tween")==null and leaving_spin!=null and not leaving_spin.is_running(),"medical turntable is cancelled before switching to engineer")
            var next_camera: Camera3D=studio.get("camera") as Camera3D
            must(not bool(studio.get("_medic_camera_owned")) and next_camera.global_position.is_equal_approx(saved_camera.origin),"medical camera ownership and position restored before engineer")
            must((studio.call("_medic_preview_report") as Dictionary).is_empty(),"switching units clears medical receipt")
            var engineer_yaw: float=float(studio.get("_yaw"))
            await process_frame
            await process_frame
            must(leaving_spin!=null and not leaving_spin.is_valid() and is_equal_approx(float(studio.get("_yaw")),engineer_yaw),"retired medical orbit cannot rotate engineer on later frames")
            studio.call("_display_role",role)
            final_soldier=studio.get("model_root") as Node3D
        if role=="infantry_engineer":
            must(ClosureV7.has_model(final_soldier),
                "published engineer uses the FULL opaque rear helmet and neck")
            must(PremiumV8.has_model(final_soldier),
                "same online Godot Studio loads V8 sculpted shoulder and closed shield")
            must(FinishV9.has_model(final_soldier),
                "the SAME Studio viewport loads V9 sealed helmet and physical rifle grips")
            must(AnatomyV10.has_model(final_soldier),
                "same Studio loads V10 anatomic sleeves and 3D wrench fingers")
            must(MechanicsV11.has_model(final_soldier),
                "same Studio really includes V11 closed curved torso and shield pivots")
            must(DorsalV12.has_model(final_soldier) and
                DorsalV12.is_visible(final_soldier) and
                DorsalV12.has_seals(final_soldier),
                "V12.3 opaque helmet, face, torso and animated joint closures visible")
            must(SmoothV13.has_model(final_soldier) and
                ContourV14.has_model(final_soldier) and
                GearV15.has_model(final_soldier) and
                SilhouetteV16.has_model(final_soldier) and
                OuterV17.has_model(final_soldier),
                "V17 shell retains V16 closed core, V15 gear and factions")
            must(str(studio.call("_infantry_review_edition"))=="V17",
                "unified Studio identifies real current engineer V17")
            var exterior: MeshInstance3D=final_soldier.find_child(
                OuterV17.FRONT,true,false) as MeshInstance3D
            var sculpted_shell: Mesh=(
                exterior.mesh if exterior!=null else null)
            studio.call("_engineer_v17_compare",false)
            must(exterior!=null and exterior.mesh!=sculpted_shell
                and str(studio.call("_infantry_review_edition"))=="V16",
                "V16 original closed exterior restored on the SAME rig")
            studio.call("_engineer_v17_compare",true)
            must(exterior.mesh==sculpted_shell and
                str(studio.call("_infantry_review_edition"))=="V17",
                "real new V17 armor comes back on identical viewport")
            studio.call("_engineer_v17_compare",false)
            must(str(studio.call("_infantry_review_edition"))=="V16",
                "previous revision comparison starts from real V16")
            var native_torso: MeshInstance3D=final_soldier.find_child(
                SilhouetteV16.CORE,true,false) as MeshInstance3D
            var sculpted_torso: Mesh=(
                native_torso.mesh if native_torso!=null else null)
            studio.call("_engineer_v16_compare",false)
            must(native_torso!=null and
                native_torso.mesh!=sculpted_torso and
                native_torso.mesh is SphereMesh and
                str(studio.call("_infantry_review_edition"))=="V15",
                "V15 real rounded torso restores in same Studio viewport")
            studio.call("_engineer_v16_compare",true)
            must(native_torso.mesh==sculpted_torso and
                str(studio.call("_infantry_review_edition"))=="V16",
                "V16 real closed anatomical torso restored without a new model")
            studio.call("_engineer_v16_compare",false)
            must(str(studio.call("_infantry_review_edition"))=="V15",
                "older V15 comparison starts from its original native mesh")
            var rifle: MeshInstance3D=final_soldier.find_child(
                "V8_CarcasaFusilIngeniero",true,false) as MeshInstance3D
            var sculpted: Mesh=rifle.mesh if rifle!=null else null
            studio.call("_engineer_v15_compare",false)
            must(rifle!=null and rifle.mesh!=sculpted and
                not bool(final_soldier.get_meta(
                "tarvoka_engineer_gear_v15_visible",true)) and
                str(studio.call("_infantry_review_edition"))=="V14",
                "V15 comparison restores actual V14 rifle on same 3D model")
            studio.call("_engineer_v15_compare",true)
            must(rifle.mesh==sculpted and
                bool(final_soldier.get_meta(
                "tarvoka_engineer_gear_v15_visible",false)) and
                str(studio.call("_infantry_review_edition"))=="V15",
                "V15 comparison restores rounded firearm on same camera")
            studio.call("_engineer_v14_compare",false)
            must(not bool(final_soldier.get_meta(
                "tarvoka_engineer_v14_contours_visible",true)) and
                str(studio.call("_infantry_review_edition"))=="V13",
                "Studio V13 real anatomy comparison moves same meshes")
            studio.call("_engineer_v14_compare",true)
            must(bool(final_soldier.get_meta(
                "tarvoka_engineer_v14_contours_visible",false)) and
                str(studio.call("_infantry_review_edition"))=="V14",
                "Studio restores V14 helmet and shoulders in same camera")
            var current_helmet: MeshInstance3D=final_soldier.find_child(
                "V9_CascoContinuoBiselado",true,false) as MeshInstance3D
            studio.call("_engineer_v13_compare",false)
            must(not bool(final_soldier.get_meta(
                "tarvoka_engineer_v13_smoothed_visible",true)) and
                current_helmet!=null and
                current_helmet.mesh==current_helmet.get_meta(SmoothV13.OLD_MESH),
                "V12.3 old polygonal helmet REALLY restored in Studio")
            studio.call("_engineer_v13_compare",true)
            must(bool(final_soldier.get_meta(
                "tarvoka_engineer_v13_smoothed_visible",false)) and
                current_helmet.mesh==current_helmet.get_meta(SmoothV13.NEW_MESH),
                "V13 actual smooth helmet restored on identical viewer and rig")
            studio.call("_engineer_v123_compare",false)
            must(not bool(final_soldier.get_meta(
                "tarvoka_engineer_v123_seals_visible",true)) and
                DorsalV12.has_model(final_soldier),
                "shared Studio can genuinely compare previous V12.2 solid mesh")
            studio.call("_engineer_v123_compare",true)
            must(bool(final_soldier.get_meta(
                "tarvoka_engineer_v123_seals_visible",false)) and
                DorsalV12.has_seals(final_soldier),
                "Studio restores V12.3 physical closures without model reload")
            must(str(studio.call("_infantry_review_edition"))=="V13",
                "Studio currently shows the true V13 mesh after V13 compare")
            studio.call("_engineer_v12_compare",false)
            must(not DorsalV12.is_visible(final_soldier) and
                str(studio.call("_infantry_review_edition"))=="V11",
                "V11 comparison hides only V12 physical details")
            studio.call("_engineer_v12_compare",true)
            must(DorsalV12.is_visible(final_soldier) and
                str(studio.call("_infantry_review_edition"))=="V13",
                "V12 comparison restores V13 geometry on SAME model")
            studio.call("_engineer_v14_compare",true)
            must(str(studio.call("_infantry_review_edition"))=="V14",
                "V14 restored after all legacy finish comparisons")
            studio.call("_engineer_v16_compare",true)
            must(str(studio.call("_infantry_review_edition"))=="V16"
                and SilhouetteV16.has_model(final_soldier),
                "restore complete V16 after all previous comparisons")
            studio.call("_engineer_v17_compare",true)
            must(str(studio.call("_infantry_review_edition"))=="V17"
                and OuterV17.has_model(final_soldier),
                "reapply actual V17 exterior after all legacy previews")
            var v11_belly: MeshInstance3D=final_soldier.find_child(
                MechanicsV11.LOWER,true,false) as MeshInstance3D
            var v11_hinge_axle: Node3D=final_soldier.find_child(
                MechanicsV11.HINGE_MOVING+"_1",true,false) as Node3D
            var v11_hinge_fixed: Node3D=final_soldier.find_child(
                MechanicsV11.HINGE_FIXED+"_1",true,false) as Node3D
            must(v11_belly!=null and v11_belly.mesh is ArrayMesh and
                v11_hinge_axle!=null and v11_hinge_fixed!=null,
                "V11 curved physical torso and two coaxial hinge segments render in original viewport")
            var helmet_v9: Node3D=final_soldier.find_child(
                FinishV9.HELMET,true,false) as Node3D
            var glove_v9: Node3D=final_soldier.find_child(
                FinishV9.GRIP+"_1",true,false) as Node3D
            var pack_v9: Node3D=final_soldier.find_child(
                FinishV9.BACK+"_1",true,false) as Node3D
            must(helmet_v9!=null and glove_v9!=null and pack_v9!=null,
                "V9 helmet, anchored backpack and right rifle hand are real native geometry")
            studio.call("_infantry_pose_tick",0.33,"aim")
            must(str(final_soldier.get_meta(
                "tarvoka_v9_hand_contact_pose",""))=="aim",
                "Studio native aim animation updates actual V9 physical hand contact")
            studio.call("_infantry_pose_tick",0.33,"work")
            var hand_tool_v9: Node3D=final_soldier.find_child(
                FinishV9.TOOL_GLOVE,true,false) as Node3D
            must(hand_tool_v9!=null and hand_tool_v9.visible and
                glove_v9!=null and not glove_v9.visible,
                "Studio switches the actual right glove from weapon to animated wrench")
            for finger in range(3):
                var gun_finger: Node3D=final_soldier.find_child(
                    "V9_DedosCerrados_1_%d"%finger,true,false) as Node3D
                var tool_finger: Node3D=final_soldier.find_child(
                    AnatomyV10.TOOL_FINGER+str(finger),true,false) as Node3D
                must(gun_finger!=null and not gun_finger.visible and
                    tool_finger!=null and tool_finger.visible,
                    "Studio hides rifle fingers and shows only real wrench fingers")
            var work_wrist: Node3D=final_soldier.find_child(
                "V10_MunecaContactoHerramienta",true,false) as Node3D
            var rifle_wrist: Node3D=final_soldier.find_child(
                "V10_MunecaContactoFusil_1",true,false) as Node3D
            must(work_wrist!=null and work_wrist.visible and
                rifle_wrist!=null and not rifle_wrist.visible,
                "Studio transfers real V10 wrist cuff with hand to construction tool")
            studio.call("_infantry_pose_tick",0.0,"idle")
            must(glove_v9!=null and glove_v9.visible and
                hand_tool_v9!=null and not hand_tool_v9.visible,
                "Studio reattaches right glove to rifle after work")
            for finger in range(3):
                var gun_finger_rest: Node3D=final_soldier.find_child(
                    "V9_DedosCerrados_1_%d"%finger,true,false) as Node3D
                var tool_finger_rest: Node3D=final_soldier.find_child(
                    AnatomyV10.TOOL_FINGER+str(finger),true,false) as Node3D
                must(gun_finger_rest!=null and gun_finger_rest.visible and
                    tool_finger_rest!=null and not tool_finger_rest.visible,
                    "Studio restores rifle fingers without duplicated work digits")
            must(work_wrist!=null and not work_wrist.visible and
                rifle_wrist!=null and rifle_wrist.visible,
                "Studio restores genuine full-size wrist cuff to original gun")
            var shield_v8: Node3D=final_soldier.find_child(
                PremiumV8.SHIELD,true,false) as Node3D
            var rifle_v8: Node3D=final_soldier.find_child(
                PremiumV8.RIFLE,true,false) as Node3D
            must(shield_v8!=null and rifle_v8!=null,
                "V8 full physical armor and detailed weapon remain in one viewport")

            # Verify real CAMERA buttons do not crop body on mobile-like UI.
            studio.call("_infantry_review_focus",false)
            var framed_camera: Camera3D=studio.get("camera") as Camera3D
            must(framed_camera!=null and framed_camera.size>=3.5 and
                framed_camera.size<=4.4,
                "full-body camera frame shows boots and complete helmet")
            studio.call("_infantry_review_focus",true)
            must(framed_camera!=null and is_equal_approx(
                framed_camera.size,2.15),
                "helmet detail button zooms the SAME native camera")
            studio.call("_infantry_review_focus",false)
            must(framed_camera!=null and framed_camera.size>=3.5,
                "return to complete character restores body framing")
            # Actual central 360 scene: not a fake or second renderer.
            must(EngineerV6.has_model(final_soldier),
                "engineer V6 real articulated mesh loaded in shared SubViewport")
            studio.call("_studio_select_tab",0)
            studio.call("_studio_run_animation","engineer_v6_inspect")
            var v6_tween: Tween=studio.get("_engineer_v6_tween") as Tween
            must(v6_tween!=null and v6_tween.is_running(),
                "engineer opens hinged backplate with native timed Tween")
            await create_timer(1.4).timeout
            var shield: Node3D=final_soldier.find_child(
                EngineerV6.RIG,true,false) as Node3D
            must(shield!=null and shield.rotation_degrees.x < -50.0,
                "inspected barrier actually opens in 3D")
            must(v11_hinge_fixed!=null and v11_hinge_axle!=null and
                v11_hinge_fixed.position.distance_to(
                    shield.transform*v11_hinge_axle.position)<0.00001,
                "V11 two-piece mechanical hinge stays coaxial at fully open position")
            studio.call("_studio_run_animation","engineer_v6_pack")
            await create_timer(1.4).timeout
            must(shield!=null and is_zero_approx(shield.rotation_degrees.x),
                "barrier folds flat and does not detach from backpack")
            # Reversing a live animation must preserve the current hinge angle;
            # V6 originally snapped 0->1 before interpolating in reverse.
            studio.call("_studio_run_animation","engineer_v6_inspect")
            await create_timer(0.42).timeout
            var interrupted: float=shield.rotation_degrees.x
            must(interrupted < -6.0 and interrupted > -53.0,
                "engineer hinge occupies an intermediate angle while opening")
            studio.call("_studio_run_animation","engineer_v6_pack")
            must(absf(shield.rotation_degrees.x-interrupted)<1.0,
                "reverse action does not teleport the shield to fully open")
            await create_timer(1.30).timeout
            must(is_zero_approx(shield.rotation_degrees.x),
                "interrupted hinge smoothly returns to folded position")
            studio.call("_studio_run_animation","work")
            await process_frame
            var driver: Node3D=final_soldier.find_child(
                EngineerV6.TOOL,true,false) as Node3D
            must(driver!=null and studio.get("_infantry_tween")!=null,
                "construction tool work animation uses same 3D infantry rig")
            studio.call("_studio_run_animation","stop")
            must(driver!=null and is_zero_approx(driver.rotation_degrees.z),
                "stop cancels work and restores physical tool")
            studio.call("_studio_select_tab",1)
        studio.call("_infantry_review_spin")
        await process_frame
        var tween: Tween=studio.get("infantry_360_tween") as Tween
        must(tween!=null and tween.is_running(),
            role+" native Godot mesh spins at 360°")
        studio.call("_infantry_review_look",0.0,"espalda")
        must(is_equal_approx(
            (studio.get("model_root") as Node3D).rotation_degrees.y,0.0),
            role+" rear view")
    # Explicit review opt-in, never silently replaces the approved V94.5.
    studio.call("_display_role","infantry_logistic")
    must(studio.call("_infantry_review_edition")=="V94.5","default logistic review remains V94.5")
    var compare_panel: VBoxContainer=studio.get("_logistic_v95_panel") as VBoxContainer
    var v95_button: Button=null
    var v94_button: Button=null
    if compare_panel!=null:
        for item in compare_panel.find_children("*","Button",true,false):
            var button: Button=item as Button
            if button.text=="V95 · revisión":
                v95_button=button
            elif button.text=="V94.5 · actual":
                v94_button=button
    must(compare_panel!=null and compare_panel.visible and v95_button!=null and v94_button!=null,"real logistic-only comparison buttons")
    studio.call("_studio_select_tab",0)
    must(compare_panel!=null and not compare_panel.is_visible_in_tree(),"logistic review controls do not crowd animation tab")
    await process_frame
    var hidden_controls: Dictionary=studio.call("_logistic_review_controls")
    must((hidden_controls.get("camera",[]) as Array).size()==4 and (hidden_controls.get("baseline",[]) as Array).is_empty() and (hidden_controls.get("candidate",[]) as Array).is_empty(),"read-only input geometry does not expose hidden revision buttons")
    studio.call("_studio_select_tab",1)
    must(compare_panel!=null and compare_panel.is_visible_in_tree(),"logistic review controls return on camera tab")
    await process_frame
    var active_controls: Dictionary=studio.call("_logistic_review_controls")
    must((active_controls.get("camera",[]) as Array).is_empty() and (active_controls.get("baseline",[]) as Array).size()==4 and (active_controls.get("candidate",[]) as Array).size()==4,"actual clickable revision rectangles exposed and active tab disabled")
    if v95_button!=null and v94_button!=null:
        var initial: Node3D=studio.get("model_root") as Node3D
        v95_button.pressed.emit()
        var variant: Node3D=studio.get("model_root") as Node3D
        must(variant!=null and variant==initial and variant.get_parent()==original_preview and studio.get("preview")==original_preview,"V95 actual canteen replacement on the same model and viewport")
        var report: Dictionary=studio.call("_logistic_preview_report")
        var bottles: Array=report.get("canteens",[])
        must(report.get("revision","")=="V95-review" and bool(report.get("physical_canteens",false)) and bottles.size()==2,"V95 live geometry receipt")
        for bottle in bottles:
            must(int(bottle.get("triangles",0))==576 and (bottle.get("rect",[]) as Array).size()==4,"V95 actual projected 576-triangle bottle")
        must(LogisticRig.set_damage(variant,3) and Models.pose_model("infantry_logistic",variant,"move",0.25),"V95 actual damage and motion")
        v94_button.pressed.emit()
        must(studio.get("model_root")==variant and LogisticRig.damage_stage(variant)==3 and studio.call("_infantry_review_edition")=="V94.5","live baseline preserves model identity and D3")
        v95_button.pressed.emit()
        must(studio.get("model_root")==variant and LogisticRig.damage_stage(variant)==3 and studio.call("_infantry_review_edition")=="V95-review","live candidate preserves model identity and D3")
        studio.call("_on_faction",5)
        var recolored_v95: Dictionary=studio.call("_logistic_preview_report")
        must(recolored_v95.get("revision","")=="V95-review" and int(recolored_v95.get("faction",-1))==5 and int(recolored_v95.get("damage_stage",-1))==3,"V95 preserves selection and damage through faction change")
        studio.call("_infantry_review_lod",8)
        var low_v95: Dictionary=studio.call("_logistic_preview_report")
        must(int(low_v95.get("lod",0))==8 and not low_v95.has("canteens") and low_v95.get("revision","")!="V95-review","V95 does not certify LOD8")
        # The revision button itself returns from LOD8 to hero detail.
        var low_camera: Camera3D=studio.get("camera") as Camera3D
        var tactical_size: float=low_camera.size
        var saved_yaw: float=float(studio.get("_yaw"))
        v95_button.pressed.emit()
        must(studio.call("_infantry_review_edition")=="V95-review","opt-in survives LOD comparison")
        must(is_equal_approx(float(studio.get("_zoom")),1.0) and low_camera.size<tactical_size and is_equal_approx(float(studio.get("_yaw")),saved_yaw),"explicit V95 button restores hero framing from LOD8 and retains heading")
        studio.call("_infantry_review_version",false)
        must(studio.call("_infantry_review_edition")=="V1" and not (studio.call("_logistic_preview_report") as Dictionary).has("canteens"),"V1 remains historical")
        studio.call("_infantry_review_version",true)
        must(studio.call("_infantry_review_edition")=="V95-review","opt-in survives V1 comparison")
        v94_button.pressed.emit()
        var original: Dictionary=studio.call("_logistic_preview_report")
        must(original.get("revision","")=="V94.5" and not original.has("canteens"),"real compare button restores V94.5")
        v95_button.pressed.emit()
        studio.call("_display_role","infantry_medic")
        must(not compare_panel.visible and (studio.call("_logistic_preview_report") as Dictionary).is_empty(),"leaving logistic clears candidate receipt and controls")
        studio.call("_display_role","infantry_logistic")
        must(studio.call("_infantry_review_edition")=="V94.5","new logistic selection starts at published version")
    studio.call("_infantry_review_spin")
    var category_logistic: Tween=studio.get("infantry_360_tween") as Tween
    if category_logistic!=null:
        category_logistic.pause()
        studio.call("_studio_jump_category",1)
        await process_frame
        must(not category_logistic.is_valid() and studio.get("infantry_360_tween")==null and (studio.call("_logistic_preview_report") as Dictionary).is_empty() and not bool(studio.get("_logistic_camera_owned")),"logistic paused orbit and camera cannot survive category change")
    studio.call("_studio_jump_category",0)
    must((studio.call("_logistic_preview_report") as Dictionary).is_empty(),"other role clears logistic receipt")
    studio.call("_display_role","infantry_sniper")
    studio.call("_infantry_review_spin")
    studio.call("_infantry_play","run")
    var sniper_category_orbit: Tween=studio.get("infantry_360_tween") as Tween
    var sniper_category_run: Tween=studio.get("_infantry_tween") as Tween
    must(sniper_category_orbit!=null and sniper_category_run!=null,"sniper orbit and run before category change")
    if sniper_category_orbit!=null and sniper_category_run!=null:
        sniper_category_orbit.pause()
        sniper_category_run.pause()
        studio.call("_studio_jump_category",1)
        must(studio.get("infantry_360_tween")==null and studio.get("_infantry_tween")==null and not sniper_category_orbit.custom_step(0.0) and not sniper_category_run.custom_step(0.0),"sniper category change immediately kills both motions")
        await process_frame
        await process_frame
        must(not sniper_category_orbit.is_valid() and not sniper_category_run.is_valid() and (studio.call("_sniper_preview_report") as Dictionary).is_empty() and not bool(studio.get("_sniper_camera_owned")),"sniper category exit clears retired motions, camera and receipt")
        studio.call("_studio_jump_category",0)
    studio.call("_display_role","infantry_medic")
    studio.call("_infantry_review_spin")
    var category_spin: Tween=studio.get("infantry_360_tween") as Tween
    studio.call("_studio_jump_category",1)
    await process_frame
    must(studio.get("infantry_360_tween")==null and category_spin!=null and not category_spin.is_valid() and not bool(studio.get("_medic_camera_owned")),"medical turntable and camera ownership released when entering buildings")
    must(camera_panel!=null and not camera_panel.is_visible_in_tree(),
        "infantry comparison correctly hides in the buildings gallery")
    studio.call("_studio_jump_category",0)
    studio.call("_display_role","infantry_medic")
    studio.call("_studio_run_animation","work")
    var category_service: Tween=studio.get("_infantry_tween") as Tween
    must(category_service!=null and category_service.is_running(),"medical work tween before leaving category")
    if category_service!=null:
        category_service.pause()
        category_service.custom_step(0.575)
        studio.call("_studio_jump_category",1)
        await process_frame
        await process_frame
        must(studio.get("_infantry_tween")==null and not category_service.is_valid() and (studio.call("_medic_preview_report") as Dictionary).is_empty(),"medical paused service cannot survive category switch or stale receipt")
    must(studio.get("preview")==original_preview,
        "studio viewport is never replaced by another viewer")
    studio.queue_free()
    await process_frame
    if errors>0:
        push_error("FAIL INFANTRY V2 SAME STUDIO: %d errors"%errors)
        quit(1)
    else:
        print("PASS INFANTRY V2 SAME STUDIO: exactly 6 agreed core roles, 4 camp specialists, V1/V2, 8 factions, LOD8/13, 360, same Studio")
        quit(0)
