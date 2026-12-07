extends RefCounted
class_name TarvokaInfantryGuardHelmetShellReview

# Isolated optional LOD8 helmet shell. Smooth the polygonal crown without
# expanding its envelope; refit the actual faction band to the new surface.
# No permanent extra nodes, materials, rig or gameplay changes.
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const Boot=preload("res://scripts/ui/InfantryGuardBootFinish.gd")
const Trim=preload("res://scripts/ui/InfantryGuardHelmetTrim.gd")
const FLAG: String="tarvoka_guard_helmet_shell_review"
const BAND: String="V3_IdentidadFrenteCascoMapa"
const LEGACY: String="V2_FaccionCasco"
const SEGMENTS: int=20
const PROFILE: Array[Vector3]=[
    Vector3(0.22,0.16,0.21),Vector3(0.272,0.22,0.262),
    Vector3(0.29,0.30,0.287),Vector3(0.29,0.42,0.30),
    Vector3(0.263,0.505,0.277),Vector3(0.23,0.56,0.24),
    Vector3(0.165,0.606,0.175),Vector3(0.08,0.626,0.09)]

static func _emit(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,na: Vector3,nb: Vector3,nc: Vector3,outward: Vector3)->void:
    st.set_normal(na)
    st.add_vertex(a)
    if (b-a).cross(c-a).dot(outward)>0.0:
        st.set_normal(nc)
        st.add_vertex(c)
        st.set_normal(nb)
        st.add_vertex(b)
    else:
        st.set_normal(nb)
        st.add_vertex(b)
        st.set_normal(nc)
        st.add_vertex(c)

static func build(bounds: AABB)->ArrayMesh:
    if not bounds.position.is_finite() or not bounds.size.is_finite() or minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<=0.01:
        return null
    var center: Vector3=bounds.get_center()
    var half: Vector3=bounds.size*0.5
    var profiles: Array[Vector3]=[]
    for p in PROFILE:
        profiles.append(Vector3(half.x*p.x/0.29,bounds.position.y+(p.y-0.16)*bounds.size.y/0.475,half.z*p.z/0.30))
    var bottom:=Vector3(center.x,bounds.position.y,center.z)
    var top:=Vector3(center.x,bounds.end.y,center.z)
    var points: Array[PackedVector3Array]=[]
    var normals: Array[PackedVector3Array]=[]
    for k in range(profiles.size()):
        var p: Vector3=profiles[k]
        var previous: Vector3=profiles[maxi(0,k-1)]
        var next: Vector3=profiles[k+1] if k+1<profiles.size() else Vector3(0,top.y,0)
        var dy: float=next.y-previous.y
        if dy<=0.0:
            return null
        var dx: float=(next.x-previous.x)/dy
        var dz: float=(next.z-previous.z)/dy
        var ring:=PackedVector3Array()
        var ns:=PackedVector3Array()
        for i in range(SEGMENTS):
            var theta: float=TAU*float(i)/float(SEGMENTS)
            var x: float=cos(theta)
            var z: float=sin(theta)
            ring.append(Vector3(center.x+p.x*x,p.y,center.z+p.z*z))
            var n:=Vector3(x/p.x,-(dx*x*x/p.x+dz*z*z/p.z),z/p.z).normalized()
            if not n.is_finite():
                return null
            ns.append(n)
        points.append(ring)
        normals.append(ns)
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for k in range(points.size()-1):
        for i in range(SEGMENTS):
            var j: int=(i+1)%SEGMENTS
            var theta: float=TAU*(float(i)+0.5)/float(SEGMENTS)
            var radial:=Vector3(cos(theta),0,sin(theta))
            var a: Vector3=points[k][i]
            var b: Vector3=points[k][j]
            var c: Vector3=points[k+1][i]
            var d: Vector3=points[k+1][j]
            _emit(st,a,b,c,normals[k][i],normals[k][j],normals[k+1][i],radial)
            _emit(st,b,d,c,normals[k][j],normals[k+1][j],normals[k+1][i],radial)
    var last: int=points.size()-1
    for i in range(SEGMENTS):
        var j: int=(i+1)%SEGMENTS
        _emit(st,bottom,points[0][i],points[0][j],Vector3.DOWN,Vector3.DOWN,Vector3.DOWN,Vector3.DOWN)
        _emit(st,top,points[last][i],points[last][j],Vector3.UP,normals[last][i],normals[last][j],Vector3.UP)
    var mesh: ArrayMesh=st.commit()
    if mesh==null or mesh.get_faces().size()!=960 or not Face._same_bounds(bounds,mesh.get_aabb()):
        return null
    return mesh

static func prepare(model: Node3D)->Dictionary:
    if not is_instance_valid(model) or model.is_queued_for_deletion() or model.has_meta(FLAG) or not bool(model.get_meta(Face.FLAG,false)) or not bool(model.get_meta(Trim.FLAG,false)) or str(model.get_meta("tarvoka_infantry_role",""))!="line" or int(model.get_meta("tarvoka_infantry_lod",0))!=8:
        return {}
    var head: Node3D=model.find_child("CabezaRig",true,false) as Node3D
    if head==null:
        return {}
    var helmet: MeshInstance3D=head.get_node_or_null(NodePath(Boot.HELMET)) as MeshInstance3D
    var band: MeshInstance3D=head.get_node_or_null(NodePath(BAND)) as MeshInstance3D
    var legacy: MeshInstance3D=head.get_node_or_null(NodePath(LEGACY)) as MeshInstance3D
    if not Face._valid(helmet,head) or not Face._valid(band,head) or legacy==null or legacy.visible or legacy.material_override!=band.material_override:
        return {}
    if not helmet.mesh is ArrayMesh or helmet.mesh.get_faces().size()!=300 or not band.mesh is ArrayMesh or band.mesh.get_faces().size()!=528 or band.transform!=Transform3D.IDENTITY:
        return {}
    var bounds: AABB=helmet.mesh.get_aabb()
    var radius_z: float=0.30*sin(TAU*2.0/10.0)
    if not Face._same_bounds(bounds,AABB(Vector3(-0.29,0.16,-radius_z),Vector3(0.58,0.475,radius_z*2.0))):
        return {}
    var next: ArrayMesh=build(bounds)
    if next==null:
        return {}
    # The conformal band builder samples the real candidate triangle surface.
    # This detached probe is freed before any change to the actor.
    var probe:=MeshInstance3D.new()
    probe.mesh=next
    probe.transform=helmet.transform
    var refit: ArrayMesh=Trim._shell(probe)
    probe.free()
    if refit==null or refit.get_faces().size()!=528:
        return {}
    var old_band: AABB=band.mesh.get_aabb()
    var new_band: AABB=refit.get_aabb()
    if not is_equal_approx(old_band.position.x,new_band.position.x) or not is_equal_approx(old_band.position.y,new_band.position.y) or not is_equal_approx(old_band.size.x,new_band.size.x) or not is_equal_approx(old_band.size.y,new_band.size.y):
        return {}
    return {"helmet":helmet,"band":band,"helmet_mesh":next,"band_mesh":refit}

static func apply(model: Node3D)->bool:
    var edit: Dictionary=prepare(model)
    if edit.is_empty():
        return false
    # Commit both surfaces atomically; never leave an old badge on new geometry.
    var helmet: MeshInstance3D=edit["helmet"]
    var band: MeshInstance3D=edit["band"]
    helmet.mesh=edit["helmet_mesh"]
    band.mesh=edit["band_mesh"]
    model.set_meta(FLAG,true)
    return true
