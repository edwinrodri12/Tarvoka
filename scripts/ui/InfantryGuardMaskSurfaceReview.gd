extends RefCounted
class_name TarvokaInfantryGuardMaskSurfaceReview

# Isolated normal-only finish of the existing three lower armor plates.
# No silhouette, triangles, material, attachment or face-cache changes.
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const Jaw=preload("res://scripts/ui/InfantryGuardJawReview.gd")
const Mask=preload("res://scripts/ui/InfantryGuardLowerMaskReview.gd")
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const FLAG: String="tarvoka_guard_mask_surface_review"
const LABELS: Array[String]=[Jaw.CHIN,Jaw.CHEEK%-1,Jaw.CHEEK%1]
const COS_LIMIT: float=0.68
const MIN_FACE_DOT: float=0.85

# Godot 4.3 stores a generated tangent even for untextured SurfaceTool meshes.
# Its fallback (n.z,-n.x,n.y) can be parallel to n, including the diagonal
# normals of a molded box. Do not inherit that derived data. Only these
# UV-free, non-normal-mapped plates may receive a new explicit tangent basis.
static func _basis_valid(arrays: Array)->bool:
    if not arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array or not arrays[Mesh.ARRAY_TANGENT] is PackedFloat32Array:
        return false
    var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var tangents: PackedFloat32Array=arrays[Mesh.ARRAY_TANGENT]
    if normals.is_empty() or tangents.size()!=4*normals.size():
        return false
    for i in range(normals.size()):
        var n: Vector3=normals[i]
        var q:=Vector3(tangents[4*i],tangents[4*i+1],tangents[4*i+2])
        if not n.is_finite() or not q.is_finite() or not is_finite(tangents[4*i+3]) or absf(n.length()-1.0)>0.0002 or absf(q.length()-1.0)>0.0002 or absf(n.dot(q))>0.001 or absf(absf(tangents[4*i+3])-1.0)>0.0001:
            return false
    return true

static func _untextured(source: ArrayMesh)->bool:
    return (source.surface_get_format(0)&(Mesh.ARRAY_FORMAT_TEX_UV|Mesh.ARRAY_FORMAT_TEX_UV2))==0

# Select the least aligned cardinal axis. The cross product has length
# >=sqrt(2/3) for any unit normal, avoiding the engine fallback singularity.
static func _safe_tangent(n: Vector3)->Vector3:
    var a: Vector3=n.abs()
    var axis: Vector3=Vector3.RIGHT if a.x<=a.y and a.x<=a.z else (Vector3.UP if a.y<=a.z else Vector3.BACK)
    return n.cross(axis).normalized()

static func _reject(reason: String)->ArrayMesh:
    print("Guard mask finish rejected: "+reason)
    return null

static func finish(source: ArrayMesh,chin: bool)->ArrayMesh:
    if source==null or source.get_surface_count()!=1 or source.get_blend_shape_count()!=0 or source.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:
        return null
    var arrays: Array=source.surface_get_arrays(0)
    if not _untextured(source):
        return _reject("authored UVs")
    # Source tangent is renderer-derived and can be degenerate. Source
    # normals are checked against every actual triangle below instead.
    if not arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array:
        return _reject("missing source normals")
    var surface_material: Material=source.surface_get_material(0)
    if surface_material!=null and (not surface_material is StandardMaterial3D or (surface_material as StandardMaterial3D).normal_enabled):
        return _reject("unsupported source surface material")
    # get_faces() uses TriangleMesh's 0.0001-snapped collision vertices.
    # Normals and tangents are indexed by the unsnapped rendering array.
    # The certified SurfaceTool plates are non-indexed triangle lists.
    if (source.surface_get_format(0)&Mesh.ARRAY_FORMAT_INDEX)!=0 or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
        return _reject("unsupported indexed or missing vertex array")
    var faces: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var old_normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    if faces.size()!=(132 if chin else 240) or old_normals.size()!=faces.size() or source.get_faces().size()!=faces.size():
        return _reject("source triangle array shape: render=%d normals=%d collision=%d"%[faces.size(),old_normals.size(),source.get_faces().size()])
    var normals: Array[Vector3]=[]
    var incidence: Dictionary={}
    for i in range(0,faces.size(),3):
        var a: Vector3=faces[i]
        var b: Vector3=faces[i+1]
        var c: Vector3=faces[i+2]
        if not a.is_finite() or not b.is_finite() or not c.is_finite():
            return null
        var n: Vector3=(c-a).cross(b-a)
        if n.length_squared()<1e-14:
            return null
        var area: float=n.length()
        n=n.normalized()
        normals.append(n)
        for j in range(3):
            var p: Vector3=faces[i+j]
            var angle: float=(faces[i+(j+1)%3]-p).angle_to(faces[i+(j+2)%3]-p)
            if not is_finite(angle) or angle<=0.0:
                return null
            var rows: Array=incidence.get(p,[])
            # Area weighting anchors the large chin panel and its chamfers.
            rows.append({"n":n,"weight":angle*(sqrt(area) if chin else 1.0)})
            incidence[p]=rows
    var output:=PackedVector3Array()
    output.resize(faces.size())
    var tangents:=PackedFloat32Array()
    tangents.resize(faces.size()*4)
    var changed: int=0
    for i in range(faces.size()):
        var n: Vector3=normals[int(i/3)]
        if not old_normals[i].is_finite() or absf(old_normals[i].length()-1.0)>0.0002 or old_normals[i].dot(n)<0.999:
            return _reject("source normal not flat at corner %d dot %.8f"%[i,old_normals[i].dot(n)])
        var sum:=Vector3.ZERO
        for row in incidence[faces[i]]:
            var other: Vector3=row["n"]
            if n.dot(other)>=COS_LIMIT:
                sum+=other*float(row["weight"])
        if sum.length_squared()<1e-12:
            return null
        # Keep structural facets readable; the softer cheek transitions
        # receive a stronger blend than the broad rigid chin plate.
        var next: Vector3=n.lerp(sum.normalized(),0.42 if chin else 0.72).normalized()
        if not next.is_finite() or next.dot(n)<MIN_FACE_DOT:
            return _reject("candidate normal below face threshold at corner %d"%i)
        output[i]=next
        var tangent: Vector3=_safe_tangent(next)
        if not tangent.is_finite() or absf(tangent.length()-1.0)>0.0001 or absf(tangent.dot(next))>0.0001:
            return _reject("invalid explicit tangent at corner %d"%i)
        tangents[4*i]=tangent.x
        tangents[4*i+1]=tangent.y
        tangents[4*i+2]=tangent.z
        tangents[4*i+3]=1.0
        if not next.is_equal_approx(old_normals[i]):
            changed+=1
    if changed==0:
        return null
    arrays[Mesh.ARRAY_NORMAL]=output
    # Pass an explicit stable orthogonal basis, not the engine fallback.
    arrays[Mesh.ARRAY_TANGENT]=tangents
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    mesh.surface_set_material(0,source.surface_get_material(0))
    mesh.surface_set_name(0,source.surface_get_name(0))
    if mesh.get_faces()!=source.get_faces() or not Face._same_bounds(mesh.get_aabb(),source.get_aabb()):
        return _reject("geometry or bounds roundtrip")
    var result: Array=mesh.surface_get_arrays(0)
    if not _basis_valid(result):
        return _reject("invalid regenerated tangent basis")
    var decoded: PackedVector3Array=result[Mesh.ARRAY_NORMAL]
    for i in range(decoded.size()):
        if decoded[i].dot(normals[int(i/3)])<MIN_FACE_DOT-0.0002:
            return _reject("decoded normal below face threshold at corner %d"%i)
    for channel in range(Mesh.ARRAY_MAX):
        if channel not in [Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT] and result[channel]!=arrays[channel]:
            return _reject("authored channel roundtrip %d"%channel)
    return mesh

# Return only the original base mask resources while the overlay is active.
# select(true) is a validated no-op here, so malformed banks fail closed.
static func original_meshes(model: Node3D)->Dictionary:
    if not is_instance_valid(model) or not model.has_meta(FLAG) or not select(model,true):
        return {}
    var rows: Array=model.get_meta(FLAG+"_bank")
    var result: Dictionary={}
    for i in range(LABELS.size()):
        result[LABELS[i]]=rows[i]["original"]
    return result

static func select(model: Node3D,enabled: bool)->bool:
    if not Head.eligible(model) or not bool(model.get_meta(Jaw.FLAG,false)) or not bool(model.get_meta(Mask.FLAG,false)):
        return false
    var head: Node3D=model.find_child("CabezaRig",true,false) as Node3D
    if not is_instance_valid(head) or head.is_queued_for_deletion():
        return false
    var bank_key: String=FLAG+"_bank"
    var current: bool=model.has_meta(FLAG)
    var rows: Array=[]
    if model.has_meta(bank_key):
        var stored: Variant=model.get_meta(bank_key)
        if not stored is Array or stored.size()!=LABELS.size():
            return false
        rows=stored
    elif current:
        return false
    else:
        var coat: Material=null
        for i in range(LABELS.size()):
            var p: MeshInstance3D=head.get_node_or_null(NodePath(LABELS[i])) as MeshInstance3D
            if not Head._opaque(p,head) or not p.visible or not p.mesh is ArrayMesh or p.mesh.get_faces().size()!=(132 if i==0 else 240):
                return false
            if (p.material_override as StandardMaterial3D).normal_enabled:
                return false
            if i==0:
                coat=p.material_override
            elif p.material_override!=coat:
                return false
            if enabled:
                var candidate: ArrayMesh=finish(p.mesh as ArrayMesh,i==0)
                if candidate==null:
                    return false
                rows.append({"id":p.get_instance_id(),"original":p.mesh,"candidate":candidate,"material":p.material_override,"transform":p.transform})
        if not enabled:
            return true
    var parts: Array[MeshInstance3D]=[]
    var targets: Array[Mesh]=[]
    for i in range(LABELS.size()):
        if not rows[i] is Dictionary:
            return false
        var row: Dictionary=rows[i]
        var p: MeshInstance3D=head.get_node_or_null(NodePath(LABELS[i])) as MeshInstance3D
        if not Head._opaque(p,head) or not p.visible or p.get_instance_id()!=row.get("id",-1):
            return false
        var original: ArrayMesh=row.get("original") as ArrayMesh
        var candidate: ArrayMesh=row.get("candidate") as ArrayMesh
        if original==null or candidate==null or original==candidate or original.get_faces().size()!=(132 if i==0 else 240) or original.get_faces()!=candidate.get_faces() or not Face._same_bounds(original.get_aabb(),candidate.get_aabb()):
            return false
        if p.mesh!=(candidate if current else original) or p.material_override!=row.get("material") or p.transform!=row.get("transform") or (p.material_override as StandardMaterial3D).normal_enabled:
            return false
        parts.append(p)
        targets.append(candidate if enabled else original)
    if enabled==current:
        return true
    for i in range(parts.size()):
        parts[i].mesh=targets[i]
    if enabled:
        model.set_meta(bank_key,rows)
        model.set_meta(FLAG,true)
    else:
        model.remove_meta(FLAG)
    return true
