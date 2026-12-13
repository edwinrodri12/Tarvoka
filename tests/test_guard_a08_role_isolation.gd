extends SceneTree
# Exercise both optional art paths in the actual single Studio, not a mock.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const GuardGrip=preload("res://scripts/ui/InfantryGuardGripReview.gd")
const GuardPack=preload("res://scripts/ui/InfantryGuardPackFinish.gd")
const A08=preload("res://scripts/ui/A08BomberV1.gd")
const A08Finish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
const A08Production=preload("res://scripts/ui/A08ProductionArt.gd")
const OUT: String="res://build/qa/guard-a08-isolation"
const GUARD_FLAGS: Array[String]=["_guard_grip_requested","_guard_finish_requested","_guard_detail_requested","_guard_trim_requested","_guard_armor_requested","_guard_face_requested","_guard_inspection_frame"]
var failures: int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok: bool,label: String)->void:
    if not ok:
        failures+=1
        push_error("GUARD/A08 ISOLATION: "+label)

func _select(studio: Control,role: String)->void:
    var picker: OptionButton=studio.get("role_picker") as OptionButton
    var index: int=Models.ROLES.find(role)
    check(index>=0,"known native role")
    if index<0:
        return
    picker.select(index)
    picker.item_selected.emit(index)
    await process_frame
    await process_frame
    check(studio.get("_role")==role and picker.selected==index,"same selector "+role)

func _guard_reset(studio: Control)->bool:
    for flag in GUARD_FLAGS:
        if bool(studio.get(flag)):
            return false
    return true

func _capture(view: SubViewport,label: String)->void:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var image: Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty(),"real framebuffer "+label)
    if image!=null and not image.is_empty():
        check(image.save_png(OUT+"/"+label+".png")==OK,"save "+label)

func _guard_info(studio: Control,physical: bool,faction: int,face: bool=false)->Dictionary:
    var info: Dictionary=studio.call("_guard_entry_evidence")
    check(info.get("role")=="line" and info.get("lod")== (8 if physical else 13) and info.get("physical")==physical,"guard expected role and LOD")
    check(info.get("faction")==faction and info.get("damage_stage")==0 and info.get("transparent_surfaces")==0,"guard faction, D0 and opacity")
    check((not info.get("face_finish",{}).is_empty())==face,"exact face review ownership")
    if physical:
        check(info.get("visible_meshes")==68 and info.get("visible_triangles")==(5508 if face else 5700) and info.get("contacts",[]).size()==2,"full optional Guard geometry")
        check(info.get("pack_finish",{}).get("panel_triangles")==176,"real pack")
        for contact in info.get("contacts",[]):
            check(contact.get("inside_grip")==true and contact.get("wrist_error",1.0)<1e-5 and contact.get("elbow_error",1.0)<1e-5,"physical contact")
    else:
        check(info.get("contacts",[]).is_empty() and info.get("pack_finish",{}).is_empty(),"original Guard retained")
    return info

func _a08_info(studio: Control,active: bool,faction: int,cockpit: bool=false)->Dictionary:
    var info: Dictionary=studio.call("_a08_entry_evidence")
    var model: Node3D=studio.get("model_root") as Node3D
    check(info.get("role")=="bomber" and info.get("same_selector")==true and info.get("lod")==13 and info.get("stage")==0 and info.get("transparent")==0,"actual A08 default or review")
    check(info.get("visible_meshes")== (106 if cockpit else 100 if active else 128) and info.get("triangles")== (4572 if cockpit else 4132 if active else 6756),"A08 exact geometry")
    check(model.get_meta("a08_faction",-1)==faction and info.has("review")==active,"A08 faction and review ownership")
    if active:
        check(not model.has_meta(A08Production.FLAG) and not info.has("production"),"historical review is not production")
        check(model.has_meta(A08Finish.STRUCTURE_FLAG) and model.has_meta(A08Finish.COCKPIT_FLAG)==cockpit,"historical cockpit ownership")
        check(info.get("review")==("cockpit" if cockpit else "structural") and info.get("review_active")==true and info.get("review_extra_triangles")== (916 if cockpit else 476),"A08 actual mode receipt")
    else:
        check(A08Production.valid(model) and info.get("production",{}).get("version")==A08Production.RELEASE and info.get("production",{}).get("coating_active")==true,"official A08 selected by default")
    return info

func _run()->void:
    root.size=Vector2i(1280,720)
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output")
    var scene: PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:
        quit(1)
        return
    var studio: Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    var view: SubViewport=studio.get("preview") as SubViewport
    var camera: Camera3D=studio.get("camera") as Camera3D
    var rows: Array[Dictionary]=[]
    var retired: Array[WeakRef]=[]
    for layout in range(2):
        root.size=Vector2i(1280,720) if layout==0 else Vector2i(844,390)
        await process_frame
        await process_frame
        for i in range(4):
            var faction: int=layout*4+i
            await _select(studio,"line")
            studio.call("_on_faction",faction)
            await process_frame
            var baseline: Dictionary=_guard_info(studio,false,faction)
            check(not bool(studio.get("_a08_review_requested")) and not bool(studio.get("_a08_cockpit_requested")) and not bool(studio.get("_a08_camera_owned")),"bomber flags reset in Guard")
            check(not studio.call("_a08_set_review",true) and not studio.call("_a08_set_review_mode","cockpit"),"Guard cannot enable either bomber review")
            if i==0:
                await _capture(view,"guard_default_%d"%layout)
            retired.append(weakref(studio.get("model_root")))
            check(studio.call("_studio_apply_guard_entry","armadura"),"Guard opt-in")
            var physical: Dictionary=_guard_info(studio,true,faction)
            if i==0:
                await _capture(view,"guard_review_%d"%layout)
            retired.append(weakref(studio.get("model_root")))
            check(studio.call("_studio_apply_guard_entry","proteccion"),"Guard face opt-in")
            var face: Dictionary=_guard_info(studio,true,faction,true)
            if i==0:
                await _capture(view,"guard_face_%d"%layout)
            retired.append(weakref(studio.get("model_root")))
            await _select(studio,"bomber")
            studio.call("_a08_look","general")
            check(_guard_reset(studio) and studio.call("_guard_entry_evidence").is_empty(),"no Guard flags on bomber")
            check(not studio.call("_studio_apply_guard_entry","armadura") and not studio.call("_studio_apply_guard_entry","proteccion"),"bomber cannot enable either Guard review")
            var bomber_default: Dictionary=_a08_info(studio,false,faction)
            if i==0:
                await _capture(view,"a08_default_%d"%layout)
            retired.append(weakref(studio.get("model_root")))
            check(studio.call("_a08_set_review",true),"A08 opt-in")
            var bomber_review: Dictionary=_a08_info(studio,true,faction)
            if i==0:
                await _capture(view,"a08_review_%d"%layout)
            retired.append(weakref(studio.get("model_root")))
            check(studio.call("_a08_set_review_mode","cockpit"),"A08 cockpit opt-in")
            var cockpit: Dictionary=_a08_info(studio,true,faction,true)
            if i==0:
                await _capture(view,"a08_cockpit_%d"%layout)
            retired.append(weakref(studio.get("model_root")))
            studio.call("_a08_play","move")
            await _select(studio,"line")
            check(not bool(studio.get("_a08_review_requested")) and not bool(studio.get("_a08_cockpit_requested")) and not bool(studio.get("_a08_camera_owned")) and studio.get("_a08_tween")==null,"A08 animation and camera released")
            check(studio.call("_a08_entry_evidence").is_empty() and _guard_reset(studio),"no stale review reports")
            var restored: Dictionary=_guard_info(studio,false,faction)
            check(restored.get("visible_meshes")==baseline.get("visible_meshes") and restored.get("visible_triangles")==baseline.get("visible_triangles"),"same original Guard after role roundtrip")
            check(studio.get("preview")==view and studio.get("camera")==camera,"same native viewport and camera")
            rows.append({"faction":faction,"layout":layout,"guard_triangles":physical.get("visible_triangles"),"guard_face":face.get("visible_triangles"),"a08_default":bomber_default.get("triangles"),"a08_review":bomber_review.get("triangles"),"a08_cockpit":cockpit.get("triangles"),"roundtrip":true})
    await _select(studio,"bomber")
    studio.call("_a08_look","general")
    _a08_info(studio,false,7)
    check(_guard_reset(studio),"final ordinary bomber")
    await process_frame
    await process_frame
    var retained: int=0
    for ref in retired:
        if ref.get_ref()!=null:
            retained+=1
    check(retired.size()==48 and retained==0,"all 48 replaced model roots released")
    studio.free()
    var file: FileAccess=FileAccess.open(OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:
        check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"retired":retired.size(),"retained":retained,"failures":failures},"  "))
        file.close()
    if failures==0:
        print("PASS GUARD A08 ROLE ISOLATION")
    quit(0 if failures==0 else 1)
