extends RefCounted
class_name TarvokaInfantryGuardLowerBodyReview

# Optional G01 tactical finish. No added nodes, texture allocation, rig change
# or changes to the certified face, faction palette and physical hand contact.
const Armor=preload("res://scripts/ui/InfantryGuardArmorFinish.gd")
const Pack=preload("res://scripts/ui/InfantryGuardPackFinish.gd")
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const FLAG: String="tarvoka_guard_lower_body_review"
const BANK: String="tarvoka_guard_lower_body_bank"
const PIECES: Dictionary={"FaccionCinturon":0.006,"BolsilloPierna_-1":0.014,
    "BolsilloPierna_1":0.014,"Rodillera_-1":0.012,"Rodillera_1":0.012}

static func apply(model: Node3D)->bool:
    if not is_instance_valid(model) or model.is_queued_for_deletion() or model.has_meta(FLAG) or not bool(model.get_meta(Armor.FLAG,false)) or not bool(model.get_meta(Pack.FLAG,false)) or not bool(model.get_meta(Face.FLAG,false)) or str(model.get_meta("tarvoka_infantry_role",""))!="line" or int(model.get_meta("tarvoka_infantry_lod",0))!=8:
        return false
    var edits: Array[Dictionary]=[]
    var shared: Dictionary={}
    for label in PIECES:
        var part: MeshInstance3D=model.find_child(label,true,false) as MeshInstance3D
        if part==null or not part.visible or not part.mesh is BoxMesh or not part.material_override is StandardMaterial3D:
            return false
        var mat: StandardMaterial3D=part.material_override as StandardMaterial3D
        if mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_color.a<0.999:
            return false
        var box: BoxMesh=part.mesh as BoxMesh
        var bevel: float=PIECES[label]
        var key: String=str(box.size)+"|"+str(bevel)
        var mesh: ArrayMesh=shared.get(key) as ArrayMesh
        if mesh==null:
            mesh=Armor.molded_box(box.size,bevel)
            if mesh==null:
                return false
            shared[key]=mesh
        var old: AABB=box.get_aabb()
        var next: AABB=mesh.get_aabb()
        if mesh.get_faces().size()!=132 or not old.position.is_equal_approx(next.position) or not old.size.is_equal_approx(next.size):
            return false
        edits.append({"part":part,"mesh":mesh})
    # Commit only after all five existing pieces have passed preflight.
    for row in edits:
        var part: MeshInstance3D=row["part"] as MeshInstance3D
        part.mesh=row["mesh"]
    model.set_meta(FLAG,true)
    return true

# The bank is owned by this actor and contains only resource references and
# scalar identities, never nodes or a global cache. Rebuilding frees it.
static func _eligible(model: Node3D)->bool:
    return is_instance_valid(model) and not model.is_queued_for_deletion() and bool(model.get_meta(Armor.FLAG,false)) and bool(model.get_meta(Pack.FLAG,false)) and bool(model.get_meta(Face.FLAG,false)) and str(model.get_meta("tarvoka_infantry_role",""))=="line" and int(model.get_meta("tarvoka_infantry_lod",0))==8

# Belt geometry is a reversible dependency of the independent uniform layer.
# Check only the belt bank row: leg PBR may legitimately own the other four
# beveled meshes. The live renderer continues to report the actual belt.
static func canonical_belt(model:Node3D,part:MeshInstance3D)->Dictionary:
    if not _eligible(model) or not is_instance_valid(part) or str(part.name)!="FaccionCinturon":return {}
    var actual:Dictionary={"id":part.get_instance_id(),"mesh":part.mesh,"material":part.material_override,"transform":part.transform,"visible":part.visible}
    var active:bool=model.has_meta(FLAG)
    if active and model.get_meta(FLAG)!=true:return {}
    if not model.has_meta(BANK):
        return actual if not active and part.mesh is BoxMesh else {}
    var stored:Variant=model.get_meta(BANK)
    if not stored is Array or stored.size()!=PIECES.size():return {}
    var row:Dictionary={}
    for item in stored:
        if not item is Dictionary:return {}
        if item.get("label")=="FaccionCinturon":
            if not row.is_empty():return {}
            row=item
    if row.is_empty():return {}
    var original:Mesh=row.get("original") as Mesh
    var candidate:Mesh=row.get("candidate") as Mesh
    if not original is BoxMesh or not candidate is ArrayMesh or candidate.get_faces().size()!=132 or not Face._same_bounds(original.get_aabb(),candidate.get_aabb()):return {}
    if part.get_instance_id()!=row.get("id") or part.mesh!=(candidate if active else original) or part.material_override!=row.get("material") or part.transform!=row.get("transform") or part.visible!=row.get("visible"):return {}
    actual["mesh"]=original
    return actual

static func select(model: Node3D,enabled: bool)->bool:
    if not _eligible(model):
        return false
    var active: bool=model.has_meta(FLAG)
    if active and model.get_meta(FLAG)!=true:return false
    if not model.has_meta(BANK):
        if active:
            return false
        if not enabled:
            return true
        var fresh: Array[Dictionary]=[]
        for label in PIECES:
            var part: MeshInstance3D=model.find_child(label,true,false) as MeshInstance3D
            if part==null or not part.mesh is BoxMesh:
                return false
            fresh.append({"label":label,"id":part.get_instance_id(),"original":part.mesh,
                "material":part.material_override,"transform":part.transform,"visible":part.visible})
        if not apply(model):
            return false
        for row in fresh:
            var part: MeshInstance3D=model.find_child(row["label"],true,false) as MeshInstance3D
            row["candidate"]=part.mesh
        model.set_meta(BANK,fresh)
        return true
    var stored: Variant=model.get_meta(BANK)
    if not stored is Array or stored.size()!=PIECES.size():
        return false
    var live: Array[MeshInstance3D]=[]
    var targets: Array[Mesh]=[]
    var seen: Dictionary={}
    for entry in stored:
        if not entry is Dictionary:
            return false
        var row: Dictionary=entry
        var label: String=str(row.get("label",""))
        if not PIECES.has(label) or seen.has(label):
            return false
        seen[label]=true
        var part: MeshInstance3D=model.find_child(label,true,false) as MeshInstance3D
        var original: Mesh=row.get("original") as Mesh
        var candidate: Mesh=row.get("candidate") as Mesh
        if part==null or part.get_instance_id()!=row.get("id",-1) or not original is BoxMesh or not candidate is ArrayMesh:
            return false
        if candidate.get_faces().size()!=132 or not Face._same_bounds(original.get_aabb(),candidate.get_aabb()):
            return false
        if part.mesh!=(candidate if active else original) or part.material_override!=row.get("material") or part.transform!=row.get("transform") or part.visible!=row.get("visible"):
            return false
        live.append(part)
        targets.append(candidate if enabled else original)
    if active==enabled:
        return true
    for i in range(live.size()):
        live[i].mesh=targets[i]
    if enabled:
        model.set_meta(FLAG,true)
    else:
        model.remove_meta(FLAG)
    return true
