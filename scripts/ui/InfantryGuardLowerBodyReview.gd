extends RefCounted
class_name TarvokaInfantryGuardLowerBodyReview

# Optional G01 tactical finish. No added nodes, texture allocation, rig change
# or changes to the certified face, faction palette and physical hand contact.
const Armor=preload("res://scripts/ui/InfantryGuardArmorFinish.gd")
const Pack=preload("res://scripts/ui/InfantryGuardPackFinish.gd")
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const FLAG: String="tarvoka_guard_lower_body_review"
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
