extends RefCounted
class_name TarvokaInfantryGuardFaceFinish

# Isolated protective equipment sculpture. Retain all existing rig nodes,
# color/material resources, exact local envelopes, contacts and damage owners.
const Boot=preload("res://scripts/ui/InfantryGuardBootFinish.gd")
const Trim=preload("res://scripts/ui/InfantryGuardHelmetTrim.gd")
const Armor=preload("res://scripts/ui/InfantryGuardArmorFinish.gd")
const Pack=preload("res://scripts/ui/InfantryGuardPackFinish.gd")
const FLAG: String="tarvoka_guard_face_finish_review"
const BROW: String="V2_BordeFrontalCasco"
const VISOR: String="V2_VisorOpacoPBR"
const EAR: String="V2_OrejeraMoldeada_%d"
const SEGMENTS: int=16
# Axial stepped protective cup, mirrored for the two original ear protectors.
const PROFILE: Array[Vector2]=[
    Vector2(-1.0,0.60),Vector2(-0.62,1.0),Vector2(0.44,1.0),
    Vector2(0.84,0.86),Vector2(1.0,0.60)]

static func _same_bounds(a: AABB,b: AABB)->bool:
    return a.position.is_equal_approx(b.position) and a.size.is_equal_approx(b.size)

static func _point(bounds: AABB,side: int,row: int,segment: int)->Vector3:
    var profile: Vector2=PROFILE[row]
    var half: Vector3=bounds.size*0.5
    var angle: float=TAU*float(segment%SEGMENTS)/float(SEGMENTS)
    return bounds.get_center()+Vector3(half.x*profile.x*float(side),
        half.y*profile.y*cos(angle),half.z*profile.y*sin(angle))

static func _triangle(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,outward: Vector3)->void:
    st.add_vertex(a)
    if (b-a).cross(c-a).dot(outward)>0.0:
        st.add_vertex(c)
        st.add_vertex(b)
    else:
        st.add_vertex(b)
        st.add_vertex(c)

static func ear_cup(bounds: AABB,side: int)->ArrayMesh:
    if side not in [-1,1] or not bounds.position.is_finite() or not bounds.size.is_finite() or minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<=0.0:
        return null
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(-1)
    for row in range(PROFILE.size()-1):
        for i in range(SEGMENTS):
            var a: Vector3=_point(bounds,side,row,i)
            var b: Vector3=_point(bounds,side,row,i+1)
            var c: Vector3=_point(bounds,side,row+1,i+1)
            var d: Vector3=_point(bounds,side,row+1,i)
            var angle: float=TAU*(float(i)+0.5)/float(SEGMENTS)
            var radial:=Vector3(0,cos(angle),sin(angle))
            _triangle(st,a,b,c,radial)
            _triangle(st,a,c,d,radial)
    var start: Vector3=bounds.get_center()-Vector3(bounds.size.x*0.5*float(side),0,0)
    var end: Vector3=bounds.get_center()+Vector3(bounds.size.x*0.5*float(side),0,0)
    for i in range(SEGMENTS):
        _triangle(st,start,_point(bounds,side,0,i),_point(bounds,side,0,i+1),Vector3(-side,0,0))
        _triangle(st,end,_point(bounds,side,PROFILE.size()-1,i),_point(bounds,side,PROFILE.size()-1,i+1),Vector3(side,0,0))
    st.generate_normals()
    return st.commit()

static func _valid(part: MeshInstance3D,head: Node3D)->bool:
    if part==null or part.get_parent()!=head or not part.visible or part.mesh==null or not part.material_override is StandardMaterial3D:
        return false
    var mat: StandardMaterial3D=part.material_override as StandardMaterial3D
    return mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_color.a>=0.999

static func apply(model: Node3D)->bool:
    if not is_instance_valid(model) or model.is_queued_for_deletion() or model.has_meta(FLAG) or str(model.get_meta("tarvoka_infantry_role",""))!="line" or int(model.get_meta("tarvoka_infantry_lod",0))!=8:
        return false
    for flag in [Boot.FLAG,Trim.FLAG,Armor.FLAG,Pack.FLAG]:
        if not bool(model.get_meta(flag,false)):
            return false
    var head: Node3D=model.find_child("CabezaRig",true,false) as Node3D
    if head==null:
        return false
    var edits: Array[Dictionary]=[]
    for label in [BROW,VISOR]:
        var part: MeshInstance3D=head.get_node_or_null(NodePath(label)) as MeshInstance3D
        if not _valid(part,head) or not part.mesh is BoxMesh:
            return false
        var size: Vector3=(part.mesh as BoxMesh).size
        var mesh: ArrayMesh=Armor.molded_box(size,minf(size.x,minf(size.y,size.z))*0.20)
        if mesh==null or mesh.get_faces().size()!=132 or not _same_bounds(mesh.get_aabb(),part.mesh.get_aabb()):
            return false
        edits.append({"part":part,"mesh":mesh})
    for side in [-1,1]:
        var part: MeshInstance3D=head.get_node_or_null(NodePath(EAR%side)) as MeshInstance3D
        if not _valid(part,head) or not part.mesh is SphereMesh:
            return false
        var mesh: ArrayMesh=ear_cup(part.mesh.get_aabb(),side)
        if mesh==null or mesh.get_faces().size()!=480 or not _same_bounds(mesh.get_aabb(),part.mesh.get_aabb()):
            return false
        edits.append({"part":part,"mesh":mesh})
    # No intermediate edits: failure in any of the four pieces preserves the rig.
    for edit in edits:
        var part: MeshInstance3D=edit["part"] as MeshInstance3D
        part.mesh=edit["mesh"]
    model.set_meta(FLAG,true)
    return true
