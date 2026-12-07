extends "res://tests/test_guard_lod8_review.gd"
const Grip=preload("res://scripts/ui/InfantryGuardGripReview.gd")
const Shoulder=preload("res://scripts/ui/InfantryGuardShoulderReview.gd")
const FINISH_OUT="res://build/qa/guard-finish-integration"

func _finished(actor: Node3D)->bool:
    if not is_instance_valid(actor) or not actor.has_meta(Grip.FLAG) or not actor.has_meta(Shoulder.FLAG):
        return false
    for side in [-1,1]:
        var patch: MeshInstance3D=actor.find_child("V3_IdentidadMangaMapa_%d"%side,true,false) as MeshInstance3D
        var legacy: MeshInstance3D=actor.find_child("V2_FaccionParcheManga_%d"%side,true,false) as MeshInstance3D
        if patch==null or legacy==null or not patch.visible or legacy.visible or not patch.mesh is ArrayMesh or patch.mesh.get_faces().size()!=144 or patch.material_override!=legacy.material_override:
            return false
    return true

func _contact(actor: Node3D)->bool:
    var parts: Dictionary=Grip._parts(actor)
    if parts.is_empty():
        return false
    var gun: Node3D=parts["gun"] as Node3D
    for row in parts["rows"]:
        var arm: Node3D=row["arm"] as Node3D
        var palm: MeshInstance3D=row["palm"] as MeshInstance3D
        var forearm: MeshInstance3D=row["forearm"] as MeshInstance3D
        var bounds: AABB=row["bounds"]
        var center: Vector3=bounds.get_center()
        var wrist: Vector3=gun.to_global(Grip._target(row))
        if palm.global_position.distance_to(wrist)>1e-5 or forearm.to_global(Vector3(center.x,bounds.position.y,center.z)).distance_to(wrist)>1e-5 or forearm.to_global(Vector3(center.x,bounds.end.y,center.z)).distance_to(arm.to_global(Grip.ELBOW))>1e-5:
            return false
    return true

func _studio_image(view: SubViewport,label: String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var image: Image=view.get_texture().get_image()
    if image==null or image.is_empty():
        check(false,"missing Studio image")
        return PackedByteArray()
    image.convert(Image.FORMAT_RGBA8)
    check(image.save_png(FINISH_OUT+"/"+label+".png")==OK,"archive Studio image")
    return image.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FINISH_OUT))==OK,"output")
    var fixture: Dictionary=_fixture()
    var saved: Dictionary=fixture.duplicate(true)
    var state: Dictionary=fixture["state"]
    var cells: Dictionary=fixture["cells"]
    var baseline:=Node3D.new()
    var candidate:=Node3D.new()
    root.add_child(baseline)
    root.add_child(candidate)
    var original: Dictionary=Battle._make_units(baseline,state,cells,"guard_0",0,false,true,true,true)
    var optimized: Dictionary=Battle._make_units(candidate,state,cells,"guard_0",0,true,true,true,true)
    check(original["guard_finish_count"]==8 and optimized["guard_finish_count"]==8 and optimized["visible"]==9 and optimized["hidden_enemies"]==1,"actual detailed cap and fog")
    check(not candidate.has_node("Unidad3D_hidden") and not candidate.has_node("Unidad3D_dead"),"hidden and dead excluded")
    check(_snapshot(baseline)==_snapshot(candidate),"exact mesh arrays/material values/transforms")
    var old: Dictionary=_mesh_counts(baseline)
    var new: Dictionary=_mesh_counts(candidate)
    check(new["unique_geometry"]<old["unique_geometry"] and new["unique_materials"]==old["unique_materials"],"geometry sharing only")
    check(optimized["guard_primitive_unique"]+optimized["guard_array_unique"]==new["unique_geometry"],"sharing receipt reconciles mesh identities")
    var poses: int=0
    for i in range(8):
        var a: Node3D=baseline.get_node("Unidad3D_guard_%d"%i) as Node3D
        var b: Node3D=candidate.get_node("Unidad3D_guard_%d"%i) as Node3D
        check(_finished(a) and _finished(b),"curved shell in real factory")
        var cell: Vector2i=b.get_meta("cell")
        var sampler: Callable=func(x: float,z: float)->float: return Battle.height_at(cells,cell,x,z)
        var contact: Dictionary=Ground.measure(b,Battle.world_at(cell),Battle.CELL*0.5,sampler)
        check(not contact.is_empty() and absf(float(contact.get("minimum_clearance",0.0))-Ground.CONTACT_GAP)<.001,"sole contact retained")
        for stage in range(5):
            check(Family.set_damage(a,stage) and Family.set_damage(b,stage),"actual damage")
            check(Models.pose_model("line",a,"attack",0.375) and Models.pose_model("line",b,"attack",0.375),"actual pose")
            check(_contact(b) and _finished(b),"physical finish and contact retained")
            check(_snapshot(baseline)==_snapshot(candidate),"shared exact posed geometry")
            poses+=1
    var refs: Array=new["weak_refs"]
    baseline.free()
    candidate.free()
    await process_frame
    await process_frame
    var retained: int=0
    for ref in refs:
        if ref.get_ref()!=null:
            retained+=1
    check(retained==0 and fixture==saved,"no shared resource leak or gameplay change")
    old.erase("weak_refs")
    new.erase("weak_refs")
    for options in [[false,false,true],[true,false,true],[true,true,false]]:
        var parent:=Node3D.new()
        root.add_child(parent)
        var report: Dictionary=Battle._make_units(parent,state,cells,"guard_0",0,true,options[0],options[1],options[2])
        check(report["guard_finish_count"]==0,"finish requires all explicit options")
        parent.free()
    root.size=Vector2i(1280,720)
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
    check(studio.infantry_review_lod==13 and not studio.model_root.has_meta(Shoulder.FLAG),"original hero unchanged")
    check(studio.call("_studio_apply_guard_entry","agarre"),"physical review")
    var view: SubViewport=studio.preview
    studio.call("_infantry_review_look",90.0,"perfil")
    await create_timer(0.6).timeout
    var yaw: float=studio._yaw
    var zoom: float=studio._zoom
    var before: PackedByteArray=await _studio_image(view,"grip")
    check(studio.call("_studio_apply_guard_entry"," ACABADO "),"explicit finished review")
    check(studio.preview==view and studio._yaw==yaw and studio._zoom==zoom,"same preview and camera")
    var after: PackedByteArray=await _studio_image(view,"finish")
    check(not before.is_empty() and before!=after,"real finish visible")
    var rows: Array[Dictionary]=[]
    for faction in range(8):
        studio.call("_on_faction",faction)
        var actor: Node3D=studio.model_root
        check(_finished(actor) and _contact(actor) and studio.preview==view,"eight faction rebuilds retain finish")
        var info: Dictionary=studio.call("_guard_entry_evidence")
        check(info.get("curved_shoulders",false) and info.get("physical",false) and info.get("faction",-1)==faction and info.get("transparent_surfaces",-1)==0,"runtime evidence from actual finished mesh")
        Family.set_damage(actor,3)
        studio.call("_infantry_pose_tick",0.375,"attack")
        check(_finished(actor) and _contact(actor) and Family.damage_stage(actor)==3,"actual Studio attack and damage retained")
        rows.append(info)
    check(studio.call("_studio_apply_guard_entry","agarre") and not studio.model_root.has_meta(Shoulder.FLAG) and Family.damage_stage(studio.model_root)==3,"physical comparison restores original shoulders")
    check(studio.call("_studio_apply_guard_entry","acabado"),"reapply finish")
    studio.call("_infantry_review_lod",13)
    check(not studio.model_root.has_meta(Shoulder.FLAG) and not studio.model_root.has_meta(Grip.FLAG),"hero excluded")
    studio.call("_infantry_review_lod",8)
    check(_finished(studio.model_root),"tactical finish retained")
    studio.call("_display_role","infantry_engineer")
    check(not studio.model_root.has_meta(Shoulder.FLAG) and not studio._guard_finish_requested,"specialist isolated")
    studio.free()
    var receipt: Dictionary={"schema":1,"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"original":old,"optimized":new,"poses":poses,"retained":retained,"rows":rows,"failures":failures}
    var file: FileAccess=FileAccess.open(FINISH_OUT+"/receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify(receipt,"  "))
        file.close()
    else:
        check(false,"receipt")
    print("GUARD FINISH INTEGRATION ",JSON.stringify(receipt))
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD FINISH INTEGRATION")
        quit(0)
