extends RefCounted
class_name TarvokaInfantryGuardShoulderReview

# Opt-in art refinement of the existing tactical Guard. Shape both faction
# patches against the real closed sleeve, preserving rig and materials.
const Grip=preload("res://scripts/ui/InfantryGuardGripReview.gd")
const FLAG: String="tarvoka_guard_curved_shoulder_review"
const CENTER:=Vector2(-0.17,-0.025)
const PROFILE_WIDTH:float=.94
const FACE_OFFSET:float=.022
const OUTLINE: Array[Vector2]=[
    Vector2(0.125,-0.065),Vector2(0.125,0.065),Vector2(0.085,0.105),
    Vector2(-0.085,0.105),Vector2(-0.125,0.065),Vector2(-0.125,-0.065),
    Vector2(-0.085,-0.105),Vector2(0.085,-0.105)]

static func _sleeve_x(sleeve: MeshInstance3D,yz: Vector2,side: int)->float:
    var faces: PackedVector3Array=sleeve.mesh.get_faces()
    var origin:=Vector3(float(side)*2.0,yz.x,yz.y)
    var direction:=Vector3(-float(side),0,0)
    var best: float=INF
    for i in range(0,faces.size(),3):
        var hit: Variant=Geometry3D.ray_intersects_triangle(origin,direction,sleeve.transform*faces[i],sleeve.transform*faces[i+1],sleeve.transform*faces[i+2])
        if hit is Vector3:
            best=minf(best,origin.distance_to(hit))
    return float(side)*(2.0-best)

static func _point(sleeve: MeshInstance3D,yz: Vector2,side: int,offset: float)->Vector3:
    return Vector3(_sleeve_x(sleeve,yz,side)+float(side)*offset,yz.x,yz.y)

static func _triangle(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,outward: Vector3)->void:
    # Godot clockwise front faces. Ensure face direction from shell interior.
    if (b-a).cross(c-a).dot(outward)>0.0:
        st.add_vertex(a)
        st.add_vertex(c)
        st.add_vertex(b)
    else:
        st.add_vertex(a)
        st.add_vertex(b)
        st.add_vertex(c)

# Keep the shell closed and embedded, not a decal or floating badge.
# The reduced width follows the sleeve more closely, allowing a lower face
# without letting the underlying curved fabric penetrate its front.
# Explicit legacy parameters are used only for the comparison fixture.
static func _shell(sleeve: MeshInstance3D,side: int,width_scale:float=PROFILE_WIDTH,face_offset:float=FACE_OFFSET)->ArrayMesh:
    if not is_instance_valid(sleeve) or sleeve.mesh==null or side not in [-1,1] or not is_finite(width_scale) or not is_finite(face_offset) or width_scale<.90 or width_scale>1.0 or face_offset<=.014 or face_offset>.031:return null
    var back:=PackedVector3Array()
    var front:=PackedVector3Array()
    var bevel:=PackedVector3Array()
    var contour:Array[Vector2]=[]
    for point in OUTLINE:
        var q:=Vector2(point.x,point.y*width_scale)
        contour.append(q)
        back.append(_point(sleeve,CENTER+q,side,-0.007))
        bevel.append(_point(sleeve,CENTER+q,side,0.014))
        front.append(_point(sleeve,CENTER+q*0.83,side,face_offset))
    var front_center: Vector3=_point(sleeve,CENTER,side,face_offset)
    var back_center: Vector3=_point(sleeve,CENTER,side,-0.007)
    for point in back+bevel+front+PackedVector3Array([front_center,back_center]):
        if not point.is_finite():
            return null
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    # Deliberate bevel strip, smooth curved front follows the actual sleeve.
    for i in range(OUTLINE.size()):
        var j: int=(i+1)%OUTLINE.size()
        var radial:=Vector3(0,contour[i].x+contour[j].x,contour[i].y+contour[j].y).normalized()
        _triangle(st,back_center,back[i],back[j],Vector3(-side,0,0))
        _triangle(st,back[i],bevel[i],bevel[j],radial)
        _triangle(st,back[i],bevel[j],back[j],radial)
        var upper: Vector3=(radial+Vector3(side,0,0)).normalized()
        _triangle(st,bevel[i],front[i],front[j],upper)
        _triangle(st,bevel[i],front[j],bevel[j],upper)
        _triangle(st,front_center,front[i],front[j],Vector3(side,0,0))
    st.generate_normals()
    return st.commit()

static func apply(model: Node3D)->bool:
    if not is_instance_valid(model) or not bool(model.get_meta(Grip.FLAG,false)) or model.has_meta(FLAG) or str(model.get_meta("tarvoka_infantry_role",""))!="line":
        return false
    var edits: Array[Dictionary]=[]
    for side in [-1,1]:
        var sleeve: MeshInstance3D=model.find_child("V2_MangaCerrada_%d"%side,true,false) as MeshInstance3D
        var patch: MeshInstance3D=model.find_child("V3_IdentidadMangaMapa_%d"%side,true,false) as MeshInstance3D
        var legacy: MeshInstance3D=model.find_child("V2_FaccionParcheManga_%d"%side,true,false) as MeshInstance3D
        if sleeve==null or patch==null or legacy==null or not sleeve.mesh is ArrayMesh or not patch.mesh is BoxMesh or not legacy.mesh is BoxMesh or sleeve.get_parent()!=patch.get_parent() or sleeve.get_parent()!=legacy.get_parent() or patch.material_override==null or patch.material_override!=legacy.material_override:
            return false
        var mesh: ArrayMesh=_shell(sleeve,side)
        if mesh==null or mesh.get_faces().size()!=144:
            return false
        edits.append({"patch":patch,"legacy":legacy,"mesh":mesh})
    for edit in edits:
        var patch: MeshInstance3D=edit["patch"] as MeshInstance3D
        patch.mesh=edit["mesh"]
        patch.transform=Transform3D.IDENTITY
        var legacy: MeshInstance3D=edit["legacy"] as MeshInstance3D
        legacy.hide()
    model.set_meta(FLAG,true)
    return true
