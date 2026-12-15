extends RefCounted
class_name TarvokaInfantryGuardHelmetTrim

# Isolated candidate on the actual matte helmet. Reuse the faction material
# and physical rig. Both caps and all perimeter faces form one closed shell.
const Boot=preload("res://scripts/ui/InfantryGuardBootFinish.gd")
const FLAG: String="tarvoka_guard_helmet_trim_review"
const ROWS: Array[float]=[0.425,0.445,0.466,0.487,0.507]
const COLS: int=8
const OUTSET: float=0.014
const INSET: float=0.006

static func surface_z(shell: MeshInstance3D,xy: Vector2)->float:
    var faces: PackedVector3Array=shell.mesh.get_faces()
    var origin:=Vector3(xy.x,xy.y,-2.0)
    var nearest: float=INF
    for i in range(0,faces.size(),3):
        var hit: Variant=Geometry3D.ray_intersects_triangle(origin,Vector3.BACK,shell.transform*faces[i],shell.transform*faces[i+1],shell.transform*faces[i+2])
        if hit is Vector3:
            nearest=minf(nearest,(hit as Vector3).z)
    return nearest

static func _triangle(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,outward: Vector3)->void:
    st.add_vertex(a)
    if (b-a).cross(c-a).dot(outward)>0.0:
        st.add_vertex(c)
        st.add_vertex(b)
    else:
        st.add_vertex(b)
        st.add_vertex(c)

static func _index(row: int,col: int)->int:
    return row*(COLS+1)+col

# Optional sampler is scoped to the current construction only. The original
# call path remains the reference and default for existing tactical variants.
static func _sample_z(shell: MeshInstance3D,xy: Vector2,sampler: Callable)->float:
    return float(sampler.call(xy)) if sampler.is_valid() else surface_z(shell,xy)

static func _cap_valid(shell: MeshInstance3D,a: Vector3,b: Vector3,c: Vector3,front: bool,sampler: Callable=Callable())->bool:
    # Validate sampled interior as well as the original ray-projected vertices.
    for i in range(5):
        for j in range(5-i):
            var p: Vector3=(a*float(i)+b*float(j)+c*float(4-i-j))/4.0
            var z: float=_sample_z(shell,Vector2(p.x,p.y),sampler)
            var delta: float=z-p.z if front else p.z-z
            if not is_finite(z) or delta<0.003 or delta>0.022:
                return false
    return true

static func _shell(helmet: MeshInstance3D,sampler: Callable=Callable())->ArrayMesh:
    var front:=PackedVector3Array()
    var back:=PackedVector3Array()
    for r in range(ROWS.size()):
        var half: float=0.15 if r==0 or r==ROWS.size()-1 else 0.175
        for c in range(COLS+1):
            var xy:=Vector2(lerpf(-half,half,float(c)/float(COLS)),ROWS[r])
            var z: float=_sample_z(helmet,xy,sampler)
            if not is_finite(z):
                return null
            front.append(Vector3(xy.x,xy.y,z-OUTSET))
            back.append(Vector3(xy.x,xy.y,z+INSET))
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for r in range(ROWS.size()-1):
        for c in range(COLS):
            var a: int=_index(r,c)
            var b: int=_index(r,c+1)
            var d: int=_index(r+1,c)
            var e: int=_index(r+1,c+1)
            if not _cap_valid(helmet,front[a],front[b],front[d],true,sampler) or not _cap_valid(helmet,front[b],front[e],front[d],true,sampler) or not _cap_valid(helmet,back[a],back[b],back[d],false,sampler) or not _cap_valid(helmet,back[b],back[e],back[d],false,sampler):
                return null
            _triangle(st,front[a],front[b],front[d],Vector3.FORWARD)
            _triangle(st,front[b],front[e],front[d],Vector3.FORWARD)
            _triangle(st,back[a],back[b],back[d],Vector3.BACK)
            _triangle(st,back[b],back[e],back[d],Vector3.BACK)
    var boundary: Array[int]=[]
    for c in range(COLS+1):
        boundary.append(_index(0,c))
    for r in range(1,ROWS.size()):
        boundary.append(_index(r,COLS))
    for c in range(COLS-1,-1,-1):
        boundary.append(_index(ROWS.size()-1,c))
    for r in range(ROWS.size()-2,0,-1):
        boundary.append(_index(r,0))
    for i in range(boundary.size()):
        var a: int=boundary[i]
        var b: int=boundary[(i+1)%boundary.size()]
        var edge: Vector3=front[b]-front[a]
        var outward:=Vector3(edge.y,-edge.x,0).normalized()
        _triangle(st,front[a],back[a],back[b],outward)
        _triangle(st,front[a],back[b],front[b],outward)
    st.generate_normals()
    return st.commit()

static func apply(model: Node3D)->bool:
    if not is_instance_valid(model) or model.is_queued_for_deletion() or model.has_meta(FLAG) or not bool(model.get_meta(Boot.FLAG,false)) or str(model.get_meta("tarvoka_infantry_role",""))!="line" or int(model.get_meta("tarvoka_infantry_lod",0))!=8:
        return false
    var helmet: MeshInstance3D=model.find_child(Boot.HELMET,true,false) as MeshInstance3D
    var strip: MeshInstance3D=model.find_child("V3_IdentidadFrenteCascoMapa",true,false) as MeshInstance3D
    var legacy: MeshInstance3D=model.find_child("V2_FaccionCasco",true,false) as MeshInstance3D
    if helmet==null or strip==null or legacy==null or not helmet.mesh is ArrayMesh or not strip.mesh is BoxMesh or not legacy.mesh is ArrayMesh:
        return false
    if strip.get_parent()!=helmet.get_parent() or legacy.get_parent()!=helmet.get_parent() or strip.material_override==null or strip.material_override!=legacy.material_override:
        return false
    var mesh: ArrayMesh=_shell(helmet)
    if mesh==null or mesh.get_faces().size()!=528:
        return false
    strip.mesh=mesh
    strip.transform=Transform3D.IDENTITY
    legacy.hide()
    model.set_meta(FLAG,true)
    return true
