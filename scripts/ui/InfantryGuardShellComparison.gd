extends RefCounted
class_name TarvokaInfantryGuardShellComparison

# Optional full crown and neck comparison, independent of visor/ear and
# lower-body controls. The bank owns mesh resources, never actor references.
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const Boot=preload("res://scripts/ui/InfantryGuardBootFinish.gd")
const Trim=preload("res://scripts/ui/InfantryGuardHelmetTrim.gd")
const Shell=preload("res://scripts/ui/InfantryGuardHelmetShellReview.gd")
const Collar=preload("res://scripts/ui/InfantryGuardNeckCollarReview.gd")
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const BANK: String="tarvoka_guard_shell_comparison_bank"
const LABELS: Array[String]=[Boot.HELMET,Shell.BAND,Collar.NECK]

static func eligible(model: Node3D)->bool:
    return Head.eligible(model) and bool(model.get_meta(Trim.FLAG,false))

static func active(model: Node3D)->bool:
    return eligible(model) and model.has_meta(Shell.FLAG) and model.has_meta(Collar.FLAG)

static func _valid_pair(index: int,original: Mesh,candidate: Mesh)->bool:
    if original==null or candidate==null or original==candidate or not candidate is ArrayMesh:
        return false
    var a: AABB=original.get_aabb()
    var b: AABB=candidate.get_aabb()
    if index==0:
        return original is ArrayMesh and original.get_faces().size()==300 and candidate.get_faces().size()==Shell.CORNERS and Face._same_bounds(a,b)
    if index==1:
        return original is ArrayMesh and original.get_faces().size()==528 and candidate.get_faces().size()==528 and is_equal_approx(a.position.x,b.position.x) and is_equal_approx(a.position.y,b.position.y) and is_equal_approx(a.size.x,b.size.x) and is_equal_approx(a.size.y,b.size.y)
    return original is CylinderMesh and candidate.get_faces().size()==792 and Face._same_bounds(a,b)

static func select(model: Node3D,enabled: bool)->bool:
    if not eligible(model):
        return false
    var current: bool=model.has_meta(Shell.FLAG)
    if current!=model.has_meta(Collar.FLAG):
        return false
    var head: Node3D=model.find_child("CabezaRig",true,false) as Node3D
    if not is_instance_valid(head) or head.is_queued_for_deletion():
        return false
    var band: MeshInstance3D=head.get_node_or_null(NodePath(Shell.BAND)) as MeshInstance3D
    var legacy: MeshInstance3D=head.get_node_or_null(NodePath(Shell.LEGACY)) as MeshInstance3D
    if not Head._opaque(band,head) or not band.visible or not is_instance_valid(legacy) or legacy.is_queued_for_deletion() or legacy.visible or legacy.material_override!=band.material_override:
        return false
    var rows: Array=[]
    if not model.has_meta(BANK):
        if current:
            return false
        if not enabled:
            var helmet: MeshInstance3D=head.get_node_or_null(NodePath(Boot.HELMET)) as MeshInstance3D
            var neck: MeshInstance3D=head.get_node_or_null(NodePath(Collar.NECK)) as MeshInstance3D
            return Head._opaque(helmet,head) and helmet.visible and Head._opaque(neck,head) and neck.visible and band.visible and helmet.mesh is ArrayMesh and helmet.mesh.get_faces().size()==300 and band.mesh.get_faces().size()==528 and neck.mesh is CylinderMesh
        # Reject invalid inexpensive collar before the conformal band ray work.
        var collar: Dictionary=Collar.prepare(model)
        if collar.is_empty():
            return false
        var shell: Dictionary=Shell.prepare(model)
        if shell.is_empty():
            return false
        var nodes: Array[MeshInstance3D]=[shell["helmet"],shell["band"],collar["neck"]]
        var targets: Array[Mesh]=[shell["helmet_mesh"],shell["band_mesh"],collar["mesh"]]
        for index in range(LABELS.size()):
            var part: MeshInstance3D=nodes[index]
            if not Head._opaque(part,head) or not part.visible or not _valid_pair(index,part.mesh,targets[index]):
                return false
            rows.append({"id":part.get_instance_id(),"original":part.mesh,"candidate":targets[index],
                "material":part.material_override,"transform":part.transform})
    else:
        var stored: Variant=model.get_meta(BANK)
        if not stored is Array or stored.size()!=LABELS.size():
            return false
        rows=stored
    var live: Array[MeshInstance3D]=[]
    var meshes: Array[Mesh]=[]
    for index in range(LABELS.size()):
        if not rows[index] is Dictionary:
            return false
        var row: Dictionary=rows[index]
        var part: MeshInstance3D=head.get_node_or_null(NodePath(LABELS[index])) as MeshInstance3D
        if not Head._opaque(part,head) or not part.visible or part.get_instance_id()!=row.get("id",-1):
            return false
        var original: Mesh=row.get("original") as Mesh
        var candidate: Mesh=row.get("candidate") as Mesh
        if not _valid_pair(index,original,candidate) or part.mesh!=(candidate if current else original) or part.material_override!=row.get("material") or part.transform!=row.get("transform"):
            return false
        live.append(part)
        meshes.append(candidate if enabled else original)
    if current==enabled:
        return true
    for index in range(LABELS.size()):
        live[index].mesh=meshes[index]
    if enabled:
        model.set_meta(BANK,rows)
        model.set_meta(Shell.FLAG,true)
        model.set_meta(Collar.FLAG,true)
    else:
        model.remove_meta(Shell.FLAG)
        model.remove_meta(Collar.FLAG)
    return true
