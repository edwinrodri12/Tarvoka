extends RefCounted
class_name TarvokaInfantryGuardLowerMaskReview

# Alternative review only: join the visual language of the exposed cheeks
# to the existing chin armor. Preserve exact rig envelopes and reuse nodes.
const Jaw=preload("res://scripts/ui/InfantryGuardJawReview.gd")
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const FLAG: String="tarvoka_guard_lower_mask_review"
const OUTLINE: Array[Vector2]=[
    Vector2(-1,-0.58),Vector2(-0.58,-1),Vector2(0.58,-1),Vector2(1,-0.58),
    Vector2(1,0.58),Vector2(0.58,1),Vector2(-0.58,1),Vector2(-1,0.58)]
# y, width/depth envelope, inward/outward shift, fore/aft shift.
const PROFILE: Array[Vector4]=[
    Vector4(-1.0,0.42,-0.17,-0.18),Vector4(-0.65,0.78,-0.12,-0.10),
    Vector4(0.10,1.0,0.0,0.0),Vector4(0.72,0.81,0.08,0.06),
    Vector4(1.0,0.50,0.08,0.12)]

static func _point(bounds: AABB,side: int,row: int,index: int)->Vector3:
    var p: Vector4=PROFILE[row]
    var o: Vector2=OUTLINE[index%OUTLINE.size()]
    return bounds.get_center()+bounds.size*0.5*Vector3(o.x*p.y+p.z*side,p.x,o.y*p.y+p.w)

static func _cap(bounds: AABB,side: int,row: int)->Vector3:
    var p: Vector4=PROFILE[row]
    return bounds.get_center()+bounds.size*0.5*Vector3(p.z*side,p.x,p.w)

static func plate(bounds: AABB,side: int)->ArrayMesh:
    if side not in [-1,1] or not bounds.position.is_finite() or not bounds.size.is_finite() or minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<=0.0:
        return null
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(-1)
    var center: Vector3=bounds.get_center()
    for row in range(PROFILE.size()-1):
        for i in range(OUTLINE.size()):
            var a: Vector3=_point(bounds,side,row,i)
            var b: Vector3=_point(bounds,side,row,i+1)
            var c: Vector3=_point(bounds,side,row+1,i+1)
            var d: Vector3=_point(bounds,side,row+1,i)
            Jaw._emit(st,a,b,c,center)
            Jaw._emit(st,a,c,d,center)
    for i in range(OUTLINE.size()):
        Jaw._emit(st,_cap(bounds,side,0),_point(bounds,side,0,i),_point(bounds,side,0,i+1),center)
        Jaw._emit(st,_cap(bounds,side,PROFILE.size()-1),_point(bounds,side,PROFILE.size()-1,i),_point(bounds,side,PROFILE.size()-1,i+1),center)
    st.generate_normals()
    return st.commit()

static func apply(model: Node3D)->bool:
    if not is_instance_valid(model) or model.is_queued_for_deletion() or model.has_meta(FLAG) or not bool(model.get_meta(Jaw.FLAG,false)) or str(model.get_meta("tarvoka_infantry_role",""))!="line" or int(model.get_meta("tarvoka_infantry_lod",0))!=8:
        return false
    var head: Node3D=model.find_child("CabezaRig",true,false) as Node3D
    if head==null:
        return false
    var chin: MeshInstance3D=head.get_node_or_null(NodePath(Jaw.CHIN)) as MeshInstance3D
    if not Face._valid(chin,head) or not chin.mesh is ArrayMesh:
        return false
    var coat: StandardMaterial3D=chin.material_override as StandardMaterial3D
    var edits: Array[Dictionary]=[]
    for side in [-1,1]:
        var cheek: MeshInstance3D=head.get_node_or_null(NodePath(Jaw.CHEEK%side)) as MeshInstance3D
        if not Face._valid(cheek,head) or not cheek.mesh is ArrayMesh or cheek.mesh.get_faces().size()!=360:
            return false
        var mesh: ArrayMesh=plate(cheek.mesh.get_aabb(),side)
        if mesh==null or mesh.get_faces().size()!=240 or not Face._same_bounds(mesh.get_aabb(),cheek.mesh.get_aabb()):
            return false
        edits.append({"part":cheek,"mesh":mesh})
    for edit in edits:
        var cheek: MeshInstance3D=edit["part"] as MeshInstance3D
        cheek.mesh=edit["mesh"]
        cheek.material_override=coat
    model.set_meta(FLAG,true)
    return true
