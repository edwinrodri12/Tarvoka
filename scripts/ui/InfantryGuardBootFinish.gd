extends RefCounted
class_name TarvokaInfantryGuardBootFinish

# Candidate only: refine the existing LOD8 curved-shoulder Guard. Do not
# introduce extra nodes, modify contact transforms, or mutate shared resources.
const Shoulder=preload("res://scripts/ui/InfantryGuardShoulderReview.gd")
const FLAG: String="tarvoka_guard_boot_finish_review"
const HELMET: String="V2_CascoEsferoideCerrado"

static func _triangle(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,normal: Vector3)->void:
    st.add_vertex(a)
    if (b-a).cross(c-a).dot(normal)>0.0:
        st.add_vertex(c)
        st.add_vertex(b)
    else:
        st.add_vertex(b)
        st.add_vertex(c)

static func sole_mesh(size: Vector3)->ArrayMesh:
    if not size.is_finite() or minf(size.x,minf(size.y,size.z))<=0.02:
        return null
    var half: Vector3=size*0.5
    var cut: float=minf(0.026,minf(half.x,half.z)*0.28)
    var bevel: float=minf(0.012,half.y*0.4)
    var outline: Array[Vector2]=[
        Vector2(-half.x+cut,-half.z),Vector2(half.x-cut,-half.z),
        Vector2(half.x,-half.z+cut),Vector2(half.x,half.z-cut),
        Vector2(half.x-cut,half.z),Vector2(-half.x+cut,half.z),
        Vector2(-half.x,half.z-cut),Vector2(-half.x,-half.z+cut)]
    var heights: Array[float]=[-half.y,-half.y+bevel,half.y-bevel,half.y]
    var rings: Array[PackedVector3Array]=[]
    for row in range(4):
        var ring:=PackedVector3Array()
        var scale: float=0.94 if row==0 or row==3 else 1.0
        for p in outline:
            ring.append(Vector3(p.x*scale,heights[row],p.y*scale))
        rings.append(ring)
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    # Hard bevel boundaries in molded rubber, not an open rounded plane.
    st.set_smooth_group(-1)
    for row in range(3):
        for i in range(8):
            var j: int=(i+1)%8
            var radial:=Vector3(outline[i].x+outline[j].x,0,outline[i].y+outline[j].y).normalized()
            _triangle(st,rings[row][i],rings[row+1][i],rings[row+1][j],radial)
            _triangle(st,rings[row][i],rings[row+1][j],rings[row][j],radial)
    # The bottom retains its original exact height and a planar contact patch.
    for i in range(8):
        var j: int=(i+1)%8
        _triangle(st,Vector3(0,heights[0],0),rings[0][i],rings[0][j],Vector3.DOWN)
        _triangle(st,Vector3(0,heights[3],0),rings[3][i],rings[3][j],Vector3.UP)
    st.generate_normals()
    return st.commit()

static func apply(model: Node3D)->bool:
    if not is_instance_valid(model) or model.is_queued_for_deletion() or model.has_meta(FLAG):
        return false
    if str(model.get_meta("tarvoka_infantry_role",""))!="line" or int(model.get_meta("tarvoka_infantry_lod",0))!=8 or not bool(model.get_meta(Shoulder.FLAG,false)):
        return false
    var helmet: MeshInstance3D=model.find_child(HELMET,true,false) as MeshInstance3D
    if helmet==null or not helmet.visible or helmet.mesh==null or not helmet.material_override is StandardMaterial3D:
        return false
    var original: StandardMaterial3D=helmet.material_override as StandardMaterial3D
    if original.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or original.albedo_color.a<0.999:
        return false
    var parts: Array[MeshInstance3D]=[]
    var meshes: Array[ArrayMesh]=[]
    for side in [-1,1]:
        var part: MeshInstance3D=model.find_child("V2_Suela_%d"%side,true,false) as MeshInstance3D
        if part==null or not part.visible or not part.mesh is BoxMesh or part.material_override==null:
            return false
        var mesh: ArrayMesh=sole_mesh((part.mesh as BoxMesh).size)
        if mesh==null or mesh.get_faces().size()!=192 or not mesh.get_aabb().position.is_equal_approx(part.mesh.get_aabb().position) or not mesh.get_aabb().size.is_equal_approx(part.mesh.get_aabb().size):
            return false
        parts.append(part)
        meshes.append(mesh)
    var ceramic: StandardMaterial3D=original.duplicate() as StandardMaterial3D
    if ceramic==null:
        return false
    ceramic.metallic=0.06
    ceramic.roughness=0.70
    ceramic.metallic_specular=0.30
    # Commit only after both soles and the independent material pass preflight.
    for i in range(parts.size()):
        parts[i].mesh=meshes[i]
    helmet.material_override=ceramic
    model.set_meta(FLAG,true)
    return true
