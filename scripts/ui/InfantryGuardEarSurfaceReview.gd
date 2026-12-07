extends RefCounted
class_name TarvokaInfantryGuardEarSurfaceReview

# Candidate shading only: retain exact certified ear geometry and rigid edge
# silhouette. Smooth the curved sidewalls with corner-angle weighted normals,
# without averaging the cap into the outer surface across a hard seam.
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const FLAG: String="tarvoka_guard_ear_surface_review"
const COS_LIMIT: float=0.72

static func finish(source: ArrayMesh)->ArrayMesh:
    if source==null or source.get_surface_count()!=1:
        return null
    var faces: PackedVector3Array=source.get_faces()
    if faces.size()!=480:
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
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(faces.size()):
        var n: Vector3=normal_rows[int(i/3)]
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
        st.set_normal(weighted)
        st.add_vertex(faces[i])
    var mesh: ArrayMesh=st.commit()
    if mesh==null or mesh.get_faces()!=faces or not Face._same_bounds(mesh.get_aabb(),source.get_aabb()):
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
        if not Face._valid(part,head) or not part.mesh is ArrayMesh:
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
