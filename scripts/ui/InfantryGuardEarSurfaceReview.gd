extends RefCounted
class_name TarvokaInfantryGuardEarSurfaceReview

# Candidate shading only: retain exact certified ear geometry and rigid edge
# silhouette. Smooth the curved sidewalls with corner-angle weighted normals,
# without averaging the cap into the outer surface across a hard seam.
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const FLAG: String="tarvoka_guard_ear_surface_review"
const COS_LIMIT: float=0.72

# The certified ear cups are unindexed and untextured. get_faces() is
# backed by a collision BVH that snaps vertices to 0.0001; it cannot prove
# exact rendering geometry. Compare every authored array channel instead.
static func _compatible(source: ArrayMesh)->bool:
    if source==null or source.get_surface_count()!=1 or source.get_blend_shape_count()!=0 or source.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:
        return false
    if (source.surface_get_format(0)&(Mesh.ARRAY_FORMAT_INDEX|Mesh.ARRAY_FORMAT_TEX_UV|Mesh.ARRAY_FORMAT_TEX_UV2))!=0:
        return false
    var mat: Material=source.surface_get_material(0)
    return mat==null or (mat is StandardMaterial3D and not (mat as StandardMaterial3D).normal_enabled)

static func same_render_geometry(source: ArrayMesh,candidate: ArrayMesh)->bool:
    if not _compatible(source) or not _compatible(candidate) or source.get_aabb()!=candidate.get_aabb() or source.get_faces()!=candidate.get_faces() or source.get_faces().size()!=480:
        return false
    if source.surface_get_material(0)!=candidate.surface_get_material(0) or source.surface_get_name(0)!=candidate.surface_get_name(0):
        return false
    var a: Array=source.surface_get_arrays(0)
    var b: Array=candidate.surface_get_arrays(0)
    for channel in range(Mesh.ARRAY_MAX):
        if channel not in [Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT] and a[channel]!=b[channel]:
            return false
    return true

static func _tangent(n: Vector3)->Vector3:
    var a: Vector3=n.abs()
    var axis: Vector3=Vector3.RIGHT if a.x<=a.y and a.x<=a.z else (Vector3.UP if a.y<=a.z else Vector3.BACK)
    return n.cross(axis).normalized()

static func finish(source: ArrayMesh)->ArrayMesh:
    if not _compatible(source):
        return null
    var arrays: Array=source.surface_get_arrays(0)
    if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or not arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array:
        return null
    var faces: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var original: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    if faces.size()!=480 or original.size()!=faces.size() or source.get_faces().size()!=480:
        return null
    var normal_rows: Array[Vector3]=[]
    var incidence: Dictionary={}
    for i in range(0,faces.size(),3):
        var a: Vector3=faces[i]
        var b: Vector3=faces[i+1]
        var c: Vector3=faces[i+2]
        if not a.is_finite() or not b.is_finite() or not c.is_finite():
            return null
        # Godot uses clockwise front faces.
        var n: Vector3=(c-a).cross(b-a)
        if n.length_squared()<1e-14:
            return null
        n=n.normalized()
        normal_rows.append(n)
        for corner in range(3):
            var point: Vector3=faces[i+corner]
            var u: Vector3=faces[i+(corner+1)%3]-point
            var v: Vector3=faces[i+(corner+2)%3]-point
            var angle: float=u.angle_to(v)
            if not is_finite(angle) or angle<=0.0:
                return null
            var rows: Array=incidence.get(point,[])
            rows.append({"normal":n,"angle":angle})
            incidence[point]=rows
    var normals:=PackedVector3Array()
    var tangents:=PackedFloat32Array()
    normals.resize(faces.size())
    tangents.resize(4*faces.size())
    for i in range(faces.size()):
        var n: Vector3=normal_rows[int(i/3)]
        if not original[i].is_finite() or absf(original[i].length()-1.0)>0.0002 or original[i].dot(n)<0.999:
            return null
        var weighted:=Vector3.ZERO
        for row in incidence[faces[i]]:
            var neighbor: Vector3=row["normal"]
            if n.dot(neighbor)>=COS_LIMIT:
                weighted+=neighbor*float(row["angle"])
        if weighted.length_squared()<1e-12:
            return null
        weighted=weighted.normalized()
        if not weighted.is_finite() or weighted.dot(n)<COS_LIMIT:
            return null
        normals[i]=weighted
        var tangent: Vector3=_tangent(weighted)
        if not tangent.is_finite() or absf(tangent.length()-1.0)>0.0001 or absf(weighted.dot(tangent))>0.0001:
            return null
        tangents[4*i]=tangent.x
        tangents[4*i+1]=tangent.y
        tangents[4*i+2]=tangent.z
        tangents[4*i+3]=1.0
    arrays[Mesh.ARRAY_NORMAL]=normals
    arrays[Mesh.ARRAY_TANGENT]=tangents
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    mesh.surface_set_material(0,source.surface_get_material(0))
    mesh.surface_set_name(0,source.surface_get_name(0))
    if not same_render_geometry(source,mesh):
        return null
    var output: Array=mesh.surface_get_arrays(0)
    var decoded: PackedVector3Array=output[Mesh.ARRAY_NORMAL]
    var basis: PackedFloat32Array=output[Mesh.ARRAY_TANGENT]
    if decoded.size()!=faces.size() or basis.size()!=4*faces.size():
        return null
    for i in range(decoded.size()):
        var n: Vector3=decoded[i]
        var tangent:=Vector3(basis[4*i],basis[4*i+1],basis[4*i+2])
        if not n.is_finite() or not tangent.is_finite() or not is_finite(basis[4*i+3]) or absf(n.length()-1.0)>0.0002 or absf(tangent.length()-1.0)>0.0002 or absf(n.dot(tangent))>0.001 or absf(absf(basis[4*i+3])-1.0)>0.0001 or n.dot(normal_rows[int(i/3)])<COS_LIMIT-0.0002:
            return null
    return mesh

static func apply(model: Node3D)->bool:
    if not is_instance_valid(model) or model.is_queued_for_deletion() or model.has_meta(FLAG) or not bool(model.get_meta(Face.FLAG,false)) or str(model.get_meta("tarvoka_infantry_role",""))!="line" or int(model.get_meta("tarvoka_infantry_lod",0))!=8:
        return false
    var head: Node3D=model.find_child("CabezaRig",true,false) as Node3D
    if head==null:
        return false
    var edits: Array[Dictionary]=[]
    for side in [-1,1]:
        var part: MeshInstance3D=head.get_node_or_null(NodePath(Face.EAR%side)) as MeshInstance3D
        if not Face._valid(part,head) or not part.mesh is ArrayMesh or (part.material_override as StandardMaterial3D).normal_enabled:
            return false
        var mesh: ArrayMesh=finish(part.mesh)
        if mesh==null:
            return false
        edits.append({"part":part,"mesh":mesh})
    for edit in edits:
        var part: MeshInstance3D=edit["part"] as MeshInstance3D
        part.mesh=edit["mesh"]
    model.set_meta(FLAG,true)
    return true
