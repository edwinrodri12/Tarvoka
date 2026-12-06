extends "res://tests/test_guard_finish_integration.gd"
const Equipment=preload("res://scripts/ui/InfantryGuardEquipmentReview.gd")
const EQUIPMENT_OUT="res://build/qa/guard-equipment-battle"

func _identity(actor: Node3D)->Dictionary:
    var result: Dictionary={}
    for item in actor.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        result[str(actor.get_path_to(part))]={"mesh":part.mesh.get_instance_id() if part.mesh!=null else 0,
            "material":part.material_override.get_instance_id() if part.material_override!=null else 0,
            "transform":part.transform,"visible":part.visible}
    return result

func _geometry(actor: Node3D)->Vector2i:
    var meshes: int=0
    var triangles: int=0
    for item in actor.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        if part.mesh==null or not part.is_visible_in_tree():
            continue
        meshes+=1
        triangles+=int(part.mesh.get_faces().size()/3)
        var material: StandardMaterial3D=part.get_active_material(0) as StandardMaterial3D
        check(material!=null and material.albedo_color.a>=0.999 and material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque actual tactical mesh")
    return Vector2i(meshes,triangles)

func _ground(actor: Node3D,cells: Dictionary)->bool:
    var cell: Vector2i=actor.get_meta("cell")
    var sampler: Callable=func(x: float,z: float)->float: return Battle.height_at(cells,cell,x,z)
    var contact: Dictionary=Ground.measure(actor,Battle.world_at(cell),Battle.CELL*0.5,sampler)
    return not contact.is_empty() and absf(float(contact.get("minimum_clearance",0.0))-Ground.CONTACT_GAP)<0.001

func _rollback_probe()->void:
    var actor: Node3D=Models.build("line",0,true,8)
    root.add_child(actor)
    check(not Equipment.apply(actor),"ordinary art excluded")
    check(Grip.apply(actor) and Shoulder.apply(actor),"review baseline")
    # Deliberately fail the last helper after the first three have edited.
    var clasp: MeshInstance3D=actor.find_child("V2_CierreMochila",true,false) as MeshInstance3D
    var original: Mesh=clasp.mesh
    clasp.mesh=SphereMesh.new()
    var before: Dictionary=_identity(actor)
    check(not Equipment.apply(actor) and _identity(actor)==before,"late failure restores exact resource identities and transforms")
    for flag in Equipment.FLAGS:
        check(not actor.has_meta(flag),"no partial equipment flag")
    clasp.mesh=original
    check(Equipment.apply(actor),"valid retry after rollback")
    var installed: Dictionary=_identity(actor)
    check(not Equipment.apply(actor) and _identity(actor)==installed,"reject repeated application without edits")
    actor.free()

func _eight_factions()->int:
    var checked: int=0
    for pair in range(4):
        var fixture: Dictionary=_fixture()
        var state: Dictionary=fixture["state"]
        var cells: Dictionary=fixture["cells"]
        state["units"]=state["units"].slice(0,2)
        state["visual_factions"]={"0":Style.FACTIONS[pair*2]["key"],"1":Style.FACTIONS[pair*2+1]["key"]}
        var saved: Dictionary=fixture.duplicate(true)
        var parent:=Node3D.new()
        root.add_child(parent)
        var report: Dictionary=Battle._make_units(parent,state,cells,"guard_0",0,true,true,true,true,true)
        check(report["guard_equipment_count"]==2,"actual faction equipment")
        for side in range(2):
            var actor: Node3D=parent.get_node("Unidad3D_guard_%d"%side) as Node3D
            var panel: MeshInstance3D=actor.find_child("V3_IdentidadMochilaMapa",true,false) as MeshInstance3D
            var material: StandardMaterial3D=panel.material_override as StandardMaterial3D
            var faction: int=pair*2+side
            check(actor.has_meta(Equipment.FLAG) and actor.get_meta("tarvoka_guard_visual_faction",-1)==faction and material.albedo_color.is_equal_approx(Models.faction_paint_color(faction)),"actual faction palette")
            check(_geometry(actor)==Vector2i(68,5700) and _ground(actor,cells),"exact D0 budget and real sole contact")
            checked+=1
        check(saved==fixture,"faction gameplay read-only")
        parent.free()
    return checked

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EQUIPMENT_OUT))==OK,"output")
    _rollback_probe()
    var fixture: Dictionary=_fixture()
    var saved: Dictionary=fixture.duplicate(true)
    var state: Dictionary=fixture["state"]
    var cells: Dictionary=fixture["cells"]
    var baseline:=Node3D.new()
    var candidate:=Node3D.new()
    root.add_child(baseline)
    root.add_child(candidate)
    var started: int=Time.get_ticks_usec()
    var original: Dictionary=Battle._make_units(baseline,state,cells,"guard_0",0,false,true,true,true,true)
    var original_us: int=Time.get_ticks_usec()-started
    started=Time.get_ticks_usec()
    var optimized: Dictionary=Battle._make_units(candidate,state,cells,"guard_0",0,true,true,true,true,true)
    var optimized_us: int=Time.get_ticks_usec()-started
    check(original["guard_equipment_count"]==8 and optimized["guard_equipment_count"]==8 and optimized["detailed"]==8 and optimized["visible"]==9 and optimized["hidden_enemies"]==1,"actual detailed cap, fallback and fog")
    check(not candidate.has_node("Unidad3D_hidden") and not candidate.has_node("Unidad3D_dead") and not candidate.get_node("Unidad3D_guard_8").has_meta(Equipment.FLAG),"hidden dead and fallback excluded")
    check(_snapshot(baseline)==_snapshot(candidate),"exact same geometry with sharing")
    var old: Dictionary=_mesh_counts(baseline)
    var new: Dictionary=_mesh_counts(candidate)
    check(old["instances"]==new["instances"] and new["unique_geometry"]<old["unique_geometry"] and new["unique_materials"]==old["unique_materials"],"only exact geometry shared")
    check(optimized["guard_primitive_unique"]+optimized["guard_array_unique"]==new["unique_geometry"],"resource counter reconciles")
    var poses: int=0
    for i in range(8):
        var a: Node3D=baseline.get_node("Unidad3D_guard_%d"%i) as Node3D
        var b: Node3D=candidate.get_node("Unidad3D_guard_%d"%i) as Node3D
        check(b.has_meta(Equipment.FLAG) and _finished(b) and _contact(b) and _ground(b,cells) and _geometry(b)==Vector2i(68,5700),"actual equipment, rest pose and ground")
        for stage in range(5):
            check(Family.set_damage(a,stage) and Family.set_damage(b,stage),"persistent damage")
            check(Models.pose_model("line",a,"attack",0.375) and Models.pose_model("line",b,"attack",0.375),"actual attack animation")
            check(_contact(b) and _finished(b) and b.has_meta(Equipment.FLAG) and _snapshot(a)==_snapshot(b),"exact shared posed actor")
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
    check(retained==0 and fixture==saved,"no retained mesh / no simulation edit")
    for options in [[false,true,true,true],[true,false,true,true],[true,true,false,true],[true,true,true,false]]:
        var parent:=Node3D.new()
        root.add_child(parent)
        var report: Dictionary=Battle._make_units(parent,state,cells,"guard_0",0,true,options[0],options[1],options[2],options[3])
        check(report["guard_equipment_count"]==0,"all explicit opt-in flags required")
        parent.free()
    var faction_checks: int=_eight_factions()
    check(faction_checks==8,"all eight actual factions")
    old.erase("weak_refs")
    new.erase("weak_refs")
    var receipt: Dictionary={"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"original":old,"optimized":new,"original_factory_us":original_us,"optimized_factory_us":optimized_us,"poses":poses,"retained":retained,"faction_checks":faction_checks,"report":optimized,"failures":failures,"scope":"actual battle factory optional art, exact geometry identities; not physical Android FPS"}
    var file: FileAccess=FileAccess.open(EQUIPMENT_OUT+"/receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify(receipt,"  "))
        file.close()
    else:
        check(false,"receipt")
    print("GUARD EQUIPMENT BATTLE ",JSON.stringify(receipt))
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD EQUIPMENT BATTLE")
        quit(0)
