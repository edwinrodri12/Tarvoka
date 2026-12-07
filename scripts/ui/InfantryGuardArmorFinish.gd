extends RefCounted
class_name TarvokaInfantryGuardArmorFinish

# Isolated molded armor review. Exact original outer bounds and node identity,
# with all twelve edges chamfered and corners sealed. No new scene nodes.
const Trim=preload("res://scripts/ui/InfantryGuardHelmetTrim.gd")
const FLAG: String="tarvoka_guard_molded_armor_review"

static func _point(half: Vector3,bevel: float,signs: Vector3,axis: int)->Vector3:
    var p: Vector3=(half-Vector3.ONE*bevel)*signs
    p[axis]=half[axis]*signs[axis]
    return p

static func _triangle(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,outward: Vector3)->void:
    st.add_vertex(a)
    if (b-a).cross(c-a).dot(outward)>0.0:
        st.add_vertex(c)
        st.add_vertex(b)
    else:
        st.add_vertex(b)
        st.add_vertex(c)

static func _quad(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,normal: Vector3)->void:
    _triangle(st,a,b,c,normal)
    _triangle(st,a,c,d,normal)

static func molded_box(size: Vector3,bevel: float)->ArrayMesh:
    if not size.is_finite() or not is_finite(bevel) or bevel<=0.0 or bevel>=minf(size.x,minf(size.y,size.z))*0.45:
        return null
    var half: Vector3=size*0.5
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(-1)
    # Six main faces.
    for axis in range(3):
        var u: int=(axis+1)%3
        var v: int=(axis+2)%3
        for side in [-1.0,1.0]:
            var signs:=Vector3.ONE
            signs[axis]=side
            var face:=PackedVector3Array()
            for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
                signs[u]=corner.x
                signs[v]=corner.y
                face.append(_point(half,bevel,signs,axis))
            var normal:=Vector3.ZERO
            normal[axis]=side
            _quad(st,face[0],face[1],face[2],face[3],normal)
    # Twelve edge strips, each joining two main faces.
    for axis in range(3):
        for other in range(axis+1,3):
            var third: int=3-axis-other
            for side in [-1.0,1.0]:
                for opposite in [-1.0,1.0]:
                    var signs:=Vector3.ONE
                    signs[axis]=side
                    signs[other]=opposite
                    signs[third]=-1.0
                    var a: Vector3=_point(half,bevel,signs,axis)
                    var b: Vector3=_point(half,bevel,signs,other)
                    signs[third]=1.0
                    var c: Vector3=_point(half,bevel,signs,other)
                    var d: Vector3=_point(half,bevel,signs,axis)
                    var normal:=Vector3.ZERO
                    normal[axis]=side
                    normal[other]=opposite
                    _quad(st,a,b,c,d,normal)
    # Eight corner triangles seal the clipped corners.
    for x in [-1.0,1.0]:
        for y in [-1.0,1.0]:
            for z in [-1.0,1.0]:
                var signs:=Vector3(x,y,z)
                _triangle(st,_point(half,bevel,signs,0),_point(half,bevel,signs,1),_point(half,bevel,signs,2),signs)
    st.generate_normals()
    return st.commit()

static func apply(model: Node3D)->bool:
    if not is_instance_valid(model) or model.is_queued_for_deletion() or model.has_meta(FLAG) or not bool(model.get_meta(Trim.FLAG,false)) or str(model.get_meta("tarvoka_infantry_role",""))!="line" or int(model.get_meta("tarvoka_infantry_lod",0))!=8:
        return false
    var edits: Array[Dictionary]=[]
    for side in [-1,1]:
        for key in ["Hombrera","V3_IdentidadRodillaMapa"]:
            var part: MeshInstance3D=model.find_child("%s_%d"%[key,side],true,false) as MeshInstance3D
            if part==null or not part.visible or not part.mesh is BoxMesh or not part.material_override is StandardMaterial3D:
                return false
            var mat: StandardMaterial3D=part.material_override as StandardMaterial3D
            if mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_color.a<0.999:
                return false
            var old: AABB=part.mesh.get_aabb()
            var mesh: ArrayMesh=molded_box((part.mesh as BoxMesh).size,0.042 if key=="Hombrera" else 0.006)
            if mesh==null or mesh.get_faces().size()!=132 or not mesh.get_aabb().position.is_equal_approx(old.position) or not mesh.get_aabb().size.is_equal_approx(old.size):
                return false
            edits.append({"part":part,"mesh":mesh})
    # Transactional commit after all four pieces pass preflight.
    for edit in edits:
        var part: MeshInstance3D=edit["part"] as MeshInstance3D
        part.mesh=edit["mesh"]
    model.set_meta(FLAG,true)
    return true
