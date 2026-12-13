extends RefCounted
class_name TarvokaInfantryGuardCurvedVisorReview

# Optional visual candidate: convex brow and visor, same native head nodes.
# The baked-in white reflection strip is disabled only on this candidate.
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const FLAG: String="tarvoka_guard_curved_visor_review"
const REFLECTION: String="V2_ReflejoCristalFisico"
const OUTLINE: Array[Vector2]=[
    Vector2(-1,-0.62),Vector2(-0.62,-1),Vector2(0.62,-1),Vector2(1,-0.62),
    Vector2(1,0.62),Vector2(0.62,1),Vector2(-0.62,1),Vector2(-1,0.62)]
# x, vertical envelope, depth envelope, rearward offset.
const STATIONS: Array[Vector4]=[
    Vector4(-1,0.72,0.63,0.23),Vector4(-0.75,0.96,0.83,0.12),
    Vector4(-0.40,1,0.96,0.04),Vector4(0,1,1,0),
    Vector4(0.40,1,0.96,0.04),Vector4(0.75,0.96,0.83,0.12),
    Vector4(1,0.72,0.63,0.23)]

static func curved(bounds: AABB)->ArrayMesh:
    if not bounds.position.is_finite() or not bounds.size.is_finite() or minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<=0.0:
        return null
    var center: Vector3=bounds.get_center()
    var half: Vector3=bounds.size*0.5
    var points:=PackedVector3Array()
    for row in STATIONS:
        for p in OUTLINE:
            points.append(center+half*Vector3(row.x,p.x*row.y,p.y*row.z+row.w))
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(0)
    var count: int=OUTLINE.size()
    for row in range(STATIONS.size()-1):
        for i in range(count):
            var j: int=(i+1)%count
            var a: Vector3=points[row*count+i]
            var b: Vector3=points[row*count+j]
            var c: Vector3=points[(row+1)*count+j]
            var d: Vector3=points[(row+1)*count+i]
            Face._triangle(st,a,b,c,(a+b+c)/3.0-center)
            Face._triangle(st,a,c,d,(a+c+d)/3.0-center)
    for row in [0,STATIONS.size()-1]:
        var profile: Vector4=STATIONS[row]
        var cap: Vector3=center+half*Vector3(profile.x,0,profile.w)
        var normal:=Vector3(signf(profile.x),0,0)
        for i in range(count):
            Face._triangle(st,cap,points[row*count+i],points[row*count+(i+1)%count],normal)
    st.generate_normals()
    return st.commit()

static func apply(model: Node3D)->bool:
    if not is_instance_valid(model) or model.is_queued_for_deletion() or model.has_meta(FLAG) or not bool(model.get_meta(Face.FLAG,false)) or str(model.get_meta("tarvoka_infantry_role",""))!="line" or int(model.get_meta("tarvoka_infantry_lod",0))!=8:
        return false
    var head: Node3D=model.find_child("CabezaRig",true,false) as Node3D
    if head==null:
        return false
    var edits: Array[Dictionary]=[]
    for label in [Face.BROW,Face.VISOR]:
        var part: MeshInstance3D=head.get_node_or_null(NodePath(label)) as MeshInstance3D
        if not Face._valid(part,head) or not part.mesh is ArrayMesh or part.mesh.get_faces().size()!=132:
            return false
        var next: ArrayMesh=curved(part.mesh.get_aabb())
        if next==null or next.get_faces().size()!=336 or not Face._same_bounds(next.get_aabb(),part.mesh.get_aabb()):
            return false
        edits.append({"part":part,"mesh":next})
    var reflection: MeshInstance3D=head.get_node_or_null(NodePath(REFLECTION)) as MeshInstance3D
    if not Face._valid(reflection,head) or not reflection.mesh is BoxMesh or reflection.mesh.get_faces().size()!=36:
        return false
    # No mutation until both meshes and the old painted highlight pass preflight.
    for edit in edits:
        var part: MeshInstance3D=edit["part"] as MeshInstance3D
        part.mesh=edit["mesh"]
    reflection.hide()
    model.set_meta(FLAG,true)
    return true
