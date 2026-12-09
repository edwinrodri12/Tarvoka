extends RefCounted
class_name TarvokaInfantryGuardHeadComparison

# Explicit Studio-only comparison. Preflight every live part and all candidate
# resources before changing anything. No nodes, rig or materials allocated.
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const Curved=preload("res://scripts/ui/InfantryGuardCurvedVisorReview.gd")
const Ear=preload("res://scripts/ui/InfantryGuardEarSurfaceReview.gd")
const BANK: String="tarvoka_guard_head_comparison_bank"
const LABELS: Array[String]=[Face.BROW,Face.VISOR,Face.EAR%-1,Face.EAR%1,Curved.REFLECTION]

static func eligible(model: Node3D)->bool:
    return is_instance_valid(model) and not model.is_queued_for_deletion() and model.has_meta(Face.FLAG) and str(model.get_meta("tarvoka_infantry_role",""))=="line" and int(model.get_meta("tarvoka_infantry_lod",0))==8

static func active(model: Node3D)->bool:
    return eligible(model) and model.has_meta(Curved.FLAG) and model.has_meta(Ear.FLAG)

static func _opaque(part: MeshInstance3D,head: Node3D)->bool:
    if not is_instance_valid(part) or part.is_queued_for_deletion() or part.get_parent()!=head or part.mesh==null or not part.material_override is StandardMaterial3D:
        return false
    var mat: StandardMaterial3D=part.material_override as StandardMaterial3D
    return mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_color.a>=0.999

static func _valid_pair(index: int,original: Mesh,candidate: Mesh)->bool:
    if original==null or candidate==null or not Face._same_bounds(original.get_aabb(),candidate.get_aabb()):
        return false
    if index==4:
        return original is BoxMesh and original==candidate and original.get_faces().size()==36
    if not original is ArrayMesh or not candidate is ArrayMesh or original==candidate:
        return false
    if index<2:
        return original.get_faces().size()==132 and candidate.get_faces().size()==336
    return Ear.same_render_geometry(original as ArrayMesh,candidate as ArrayMesh)

static func select(model: Node3D,enabled: bool)->bool:
    if not eligible(model):
        return false
    var current: bool=model.has_meta(Curved.FLAG)
    if current!=model.has_meta(Ear.FLAG):
        return false
    var head: Node3D=model.find_child("CabezaRig",true,false) as Node3D
    if not is_instance_valid(head) or head.is_queued_for_deletion():
        return false
    var rows: Array=[]
    if not model.has_meta(BANK):
        if current:
            return false
        for index in range(LABELS.size()):
            var part: MeshInstance3D=head.get_node_or_null(NodePath(LABELS[index])) as MeshInstance3D
            if not _opaque(part,head) or not part.visible or (index in [2,3] and (part.material_override as StandardMaterial3D).normal_enabled):
                return false
            var original: Mesh=part.mesh
            if index<4 and not original is ArrayMesh:
                return false
            if index==4 and not original is BoxMesh:
                return false
            if not enabled:
                if original.get_faces().size()!=(132 if index<2 else (480 if index<4 else 36)):
                    return false
                continue
            var candidate: Mesh=original
            if index<2:
                candidate=Curved.curved(original.get_aabb())
            elif index<4:
                candidate=Ear.finish(original as ArrayMesh)
            if not _valid_pair(index,original,candidate):
                return false
            rows.append({"id":part.get_instance_id(),"original":original,"candidate":candidate,
                "material":part.material_override,"transform":part.transform})
        if not enabled:
            return true
    else:
        var stored: Variant=model.get_meta(BANK)
        if not stored is Array or stored.size()!=LABELS.size():
            return false
        rows=stored
    var live: Array[MeshInstance3D]=[]
    var targets: Array[Mesh]=[]
    for index in range(LABELS.size()):
        if not rows[index] is Dictionary:
            return false
        var row: Dictionary=rows[index]
        var part: MeshInstance3D=head.get_node_or_null(NodePath(LABELS[index])) as MeshInstance3D
        if not _opaque(part,head) or part.get_instance_id()!=row.get("id",-1) or (index in [2,3] and (part.material_override as StandardMaterial3D).normal_enabled):
            return false
        var original: Mesh=row.get("original") as Mesh
        var candidate: Mesh=row.get("candidate") as Mesh
        if not _valid_pair(index,original,candidate):
            return false
        if part.mesh!=(candidate if current else original) or part.material_override!=row.get("material") or part.transform!=row.get("transform") or part.visible!=(not current or index!=4):
            return false
        live.append(part)
        targets.append(candidate if enabled else original)
    if current==enabled:
        return true
    for index in range(4):
        live[index].mesh=targets[index]
    live[4].visible=not enabled
    if enabled:
        model.set_meta(BANK,rows)
        model.set_meta(Curved.FLAG,true)
        model.set_meta(Ear.FLAG,true)
    else:
        model.remove_meta(Curved.FLAG)
        model.remove_meta(Ear.FLAG)
    return true
