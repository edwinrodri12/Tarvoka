extends RefCounted
class_name TarvokaInfantryGuardJawReview

# Optional second facial review: replace the two spherical skin cheeks with
# tapered, softly squared anatomical volumes, and the round chin protector
# with a sealed beveled plate. No added nodes, no material or rig changes.
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const Armor=preload("res://scripts/ui/InfantryGuardArmorFinish.gd")
const FLAG: String="tarvoka_guard_jaw_review"
const CHIN: String="V2_ProteccionBarbilla"
const CHEEK: String="V2_Mejilla_%d"
const SEGMENTS: int=12
const PROFILE: Array[Vector2]=[
    Vector2(-0.82,0.48),Vector2(-0.48,0.80),Vector2(0.0,1.0),
    Vector2(0.45,0.88),Vector2(0.80,0.57)]

static func _ring(bounds: AABB,row: int,index: int)->Vector3:
    var p: Vector2=PROFILE[row]
    var angle: float=TAU*float(index%SEGMENTS)/float(SEGMENTS)
    var x: float=cos(angle)
    var z: float=sin(angle)
    # Flatten the cheek plane subtly while retaining exact cardinal extrema.
    x=signf(x)*pow(absf(x),0.85)
    z=signf(z)*pow(absf(z),0.85)
    return bounds.get_center()+bounds.size*0.5*Vector3(p.y*x,p.x,p.y*z)

static func _emit(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,center: Vector3)->void:
    var outward: Vector3=(a+b+c)/3.0-center
    st.add_vertex(a)
    if (b-a).cross(c-a).dot(outward)>0.0:
        st.add_vertex(c)
        st.add_vertex(b)
    else:
        st.add_vertex(b)
        st.add_vertex(c)

static func cheek_mesh(bounds: AABB)->ArrayMesh:
    if not bounds.position.is_finite() or not bounds.size.is_finite() or minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<=0.0:
        return null
    var center: Vector3=bounds.get_center()
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(0)
    for row in range(PROFILE.size()-1):
        for i in range(SEGMENTS):
            var a: Vector3=_ring(bounds,row,i)
            var b: Vector3=_ring(bounds,row,i+1)
            var c: Vector3=_ring(bounds,row+1,i+1)
            var d: Vector3=_ring(bounds,row+1,i)
            _emit(st,a,b,c,center)
            _emit(st,a,c,d,center)
    var bottom: Vector3=center-Vector3(0,bounds.size.y*0.5,0)
    var top: Vector3=center+Vector3(0,bounds.size.y*0.5,0)
    for i in range(SEGMENTS):
        _emit(st,bottom,_ring(bounds,0,i),_ring(bounds,0,i+1),center)
        _emit(st,top,_ring(bounds,PROFILE.size()-1,i),_ring(bounds,PROFILE.size()-1,i+1),center)
    st.generate_normals()
    return st.commit()

static func apply(model: Node3D)->bool:
    if not is_instance_valid(model) or model.is_queued_for_deletion() or model.has_meta(FLAG) or not bool(model.get_meta(Face.FLAG,false)) or str(model.get_meta("tarvoka_infantry_role",""))!="line" or int(model.get_meta("tarvoka_infantry_lod",0))!=8:
        return false
    var head: Node3D=model.find_child("CabezaRig",true,false) as Node3D
    if head==null:
        return false
    var edits: Array[Dictionary]=[]
    for label in [CHEEK%-1,CHEEK%1,CHIN]:
        var part: MeshInstance3D=head.get_node_or_null(NodePath(label)) as MeshInstance3D
        if not Face._valid(part,head) or not part.mesh is SphereMesh:
            return false
        var bounds: AABB=part.mesh.get_aabb()
        var mesh: ArrayMesh
        if label==CHIN:
            if not bounds.get_center().is_zero_approx():
                return false
            mesh=Armor.molded_box(bounds.size,minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))*0.29)
        else:
            mesh=cheek_mesh(bounds)
        if mesh==null or mesh.get_faces().size()!=(132 if label==CHIN else 360) or not Face._same_bounds(bounds,mesh.get_aabb()):
            return false
        edits.append({"part":part,"mesh":mesh})
    for edit in edits:
        var part: MeshInstance3D=edit["part"] as MeshInstance3D
        part.mesh=edit["mesh"]
    model.set_meta(FLAG,true)
    return true
