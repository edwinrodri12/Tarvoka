extends RefCounted
class_name TarvokaInfantryGuardPackFinish

# Optional studio-only cloth pack hardware. Both the faction panel and its
# lower clasp are closed meshes seated against the actual existing pack.
const Trim=preload("res://scripts/ui/InfantryGuardHelmetTrim.gd")
const FLAG: String="tarvoka_guard_pack_finish_review"
const PANEL: String="V3_IdentidadMochilaMapa"
const LEGACY: String="V2_FaccionMochilaDorsal"
const CLASP: String="V2_CierreMochila"
const BODY: String="V2_MochilaOrganica"
const PANEL_ROWS: Array[float]=[0.065,0.105,0.145,0.185,0.225]
const CLASP_ROWS: Array[float]=[-0.18,-0.135,-0.09]
const INSET: float=0.006
const PANEL_OUTSET: float=0.014
const CLASP_OUTSET: float=0.016

static func surface_faces(pack: MeshInstance3D)->PackedVector3Array:
    var faces: PackedVector3Array=pack.mesh.get_faces()
    for i in range(faces.size()):
        faces[i]=pack.transform*faces[i]
    return faces

static func surface_z(faces: PackedVector3Array,xy: Vector2)->float:
    var origin:=Vector3(xy.x,xy.y,2.0)
    var nearest: float=-INF
    for i in range(0,faces.size(),3):
        var hit: Variant=Geometry3D.ray_intersects_triangle(origin,Vector3.FORWARD,faces[i],faces[i+1],faces[i+2])
        if hit is Vector3:
            nearest=maxf(nearest,(hit as Vector3).z)
    return nearest

static func _triangle(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,outward: Vector3)->void:
    st.add_vertex(a)
    if (b-a).cross(c-a).dot(outward)>0.0:
        st.add_vertex(c)
        st.add_vertex(b)
    else:
        st.add_vertex(b)
        st.add_vertex(c)

static func _cap_valid(faces: PackedVector3Array,a: Vector3,b: Vector3,c: Vector3,front: bool)->bool:
    for i in range(5):
        for j in range(5-i):
            var p: Vector3=(a*float(i)+b*float(j)+c*float(4-i-j))/4.0
            var z: float=surface_z(faces,Vector2(p.x,p.y))
            var delta: float=p.z-z if front else z-p.z
            if not is_finite(z) or delta<0.003 or delta>0.022:
                return false
    return true

static func _shell(faces: PackedVector3Array,rows: Array[float],cols: int,half_width: float,end_width: float,outset: float)->ArrayMesh:
    var front:=PackedVector3Array()
    var back:=PackedVector3Array()
    var stride: int=cols+1
    for r in range(rows.size()):
        var half: float=end_width if r==0 or r==rows.size()-1 else half_width
        for c in range(stride):
            var xy:=Vector2(lerpf(-half,half,float(c)/float(cols)),rows[r])
            var z: float=surface_z(faces,xy)
            if not is_finite(z):
                return null
            front.append(Vector3(xy.x,xy.y,z+outset))
            back.append(Vector3(xy.x,xy.y,z-INSET))
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for r in range(rows.size()-1):
        for c in range(cols):
            var a: int=r*stride+c
            var b: int=a+1
            var d: int=a+stride
            var e: int=d+1
            if not _cap_valid(faces,front[a],front[b],front[d],true) or not _cap_valid(faces,front[b],front[e],front[d],true) or not _cap_valid(faces,back[a],back[b],back[d],false) or not _cap_valid(faces,back[b],back[e],back[d],false):
                return null
            _triangle(st,front[a],front[b],front[d],Vector3.BACK)
            _triangle(st,front[b],front[e],front[d],Vector3.BACK)
            _triangle(st,back[a],back[b],back[d],Vector3.FORWARD)
            _triangle(st,back[b],back[e],back[d],Vector3.FORWARD)
    var boundary: Array[int]=[]
    for c in range(stride):
        boundary.append(c)
    for r in range(1,rows.size()):
        boundary.append(r*stride+cols)
    for c in range(cols-1,-1,-1):
        boundary.append((rows.size()-1)*stride+c)
    for r in range(rows.size()-2,0,-1):
        boundary.append(r*stride)
    for i in range(boundary.size()):
        var a: int=boundary[i]
        var b: int=boundary[(i+1)%boundary.size()]
        var edge: Vector3=front[b]-front[a]
        var outward:=Vector3(edge.y,-edge.x,0).normalized()
        _triangle(st,front[a],back[a],back[b],outward)
        _triangle(st,front[a],back[b],front[b],outward)
    st.generate_normals()
    return st.commit()

static func _opaque(part: MeshInstance3D)->bool:
    if not part.material_override is StandardMaterial3D:
        return false
    var mat: StandardMaterial3D=part.material_override as StandardMaterial3D
    return mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_color.a>=0.999

static func apply(model: Node3D)->bool:
    if not is_instance_valid(model) or model.is_queued_for_deletion() or model.has_meta(FLAG) or not bool(model.get_meta(Trim.FLAG,false)) or str(model.get_meta("tarvoka_infantry_role",""))!="line" or int(model.get_meta("tarvoka_infantry_lod",0))!=8:
        return false
    var pack: MeshInstance3D=model.find_child(BODY,true,false) as MeshInstance3D
    var panel: MeshInstance3D=model.find_child(PANEL,true,false) as MeshInstance3D
    var legacy: MeshInstance3D=model.find_child(LEGACY,true,false) as MeshInstance3D
    var clasp: MeshInstance3D=model.find_child(CLASP,true,false) as MeshInstance3D
    if pack==null or panel==null or legacy==null or clasp==null or not pack.mesh is ArrayMesh or not panel.mesh is ArrayMesh or not legacy.mesh is ArrayMesh or not clasp.mesh is BoxMesh:
        return false
    if not pack.visible or not panel.visible or not legacy.visible or not clasp.visible or panel.material_override!=legacy.material_override or not _opaque(panel) or not _opaque(clasp):
        return false
    if panel.get_parent()!=pack.get_parent() or legacy.get_parent()!=pack.get_parent() or clasp.get_parent()!=pack.get_parent():
        return false
    var faces: PackedVector3Array=surface_faces(pack)
    var panel_mesh: ArrayMesh=_shell(faces,PANEL_ROWS,8,0.205,0.17,PANEL_OUTSET)
    var clasp_mesh: ArrayMesh=_shell(faces,CLASP_ROWS,4,0.09,0.074,CLASP_OUTSET)
    if panel_mesh==null or clasp_mesh==null or panel_mesh.get_faces().size()!=528 or clasp_mesh.get_faces().size()!=168:
        return false
    # Both candidates must pass before any existing resource is replaced.
    panel.mesh=panel_mesh
    panel.transform=Transform3D.IDENTITY
    clasp.mesh=clasp_mesh
    clasp.transform=Transform3D.IDENTITY
    legacy.hide()
    model.set_meta(FLAG,true)
    return true
