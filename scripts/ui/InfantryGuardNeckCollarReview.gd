extends RefCounted
class_name TarvokaInfantryGuardNeckCollarReview

# Optional molded flexible collar in place of the original plain cylinder.
# Retain both full contact rings, the exact local envelope and existing
# uniform material. No extra nodes, shader, texture or skeleton dependency.
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const Shell=preload("res://scripts/ui/InfantryGuardHelmetShellReview.gd")
const FLAG: String="tarvoka_guard_neck_collar_review"
const NECK: String="CuelloProtegido"
const SEGMENTS: int=12
# Normalized height and radius; two inset flexible grooves, raised middle,
# broad upper/lower bands to retain contact with head and torso.
const PROFILE: Array[Vector2]=[
    Vector2(0,1),Vector2(0.10,1),Vector2(0.19,0.85),
    Vector2(0.29,0.85),Vector2(0.38,0.95),Vector2(0.46,0.95),
    Vector2(0.55,0.85),Vector2(0.66,0.85),Vector2(0.76,0.97),
    Vector2(0.88,1),Vector2(1,1)]

static func build(bounds: AABB)->ArrayMesh:
    if not bounds.position.is_finite() or not bounds.size.is_finite() or minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<=0.01:
        return null
    var center: Vector3=bounds.get_center()
    var half: Vector3=bounds.size*0.5
    var points: Array[PackedVector3Array]=[]
    var normals: Array[PackedVector3Array]=[]
    for k in range(PROFILE.size()):
        var p: Vector2=PROFILE[k]
        var prior: Vector2=PROFILE[maxi(0,k-1)]
        var next: Vector2=PROFILE[mini(PROFILE.size()-1,k+1)]
        var left_dy: float=(p.x-prior.x)*bounds.size.y
        var right_dy: float=(next.x-p.x)*bounds.size.y
        if left_dy<0.0 or right_dy<0.0 or left_dy+right_dy<=0.0:
            return null
        # Equal angular weighting of the adjoining side normals instead of
        # a height-weighted central derivative. The real 10-sided CylinderMesh
        # envelope is elliptical in X/Z; the old derivative could fall below
        # 0.8 alignment at a steep groove shoulder on that envelope.
        var left_slope: float=(p.y-prior.y)/left_dy if left_dy>0.0 else (next.y-p.y)/right_dy
        var right_slope: float=(next.y-p.y)/right_dy if right_dy>0.0 else left_slope
        if not is_finite(left_slope) or not is_finite(right_slope):
            return null
        var ring:=PackedVector3Array()
        var ns:=PackedVector3Array()
        for i in range(SEGMENTS):
            var angle: float=TAU*float(i)/float(SEGMENTS)
            var x: float=cos(angle)
            var z: float=sin(angle)
            ring.append(Vector3(center.x+half.x*p.y*x,bounds.position.y+p.x*bounds.size.y,center.z+half.z*p.y*z))
            var left:=Vector3(x/half.x,-left_slope,z/half.z).normalized()
            var right:=Vector3(x/half.x,-right_slope,z/half.z).normalized()
            var n: Vector3=(left+right).normalized()
            if not n.is_finite() or n.length_squared()<0.999:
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
            Shell._emit(st,points[k][i],points[k][j],points[k+1][i],normals[k][i],normals[k][j],normals[k+1][i],radial)
            Shell._emit(st,points[k][j],points[k+1][j],points[k+1][i],normals[k][j],normals[k+1][j],normals[k+1][i],radial)
    var bottom:=Vector3(center.x,bounds.position.y,center.z)
    var top:=Vector3(center.x,bounds.end.y,center.z)
    var last: int=points.size()-1
    for i in range(SEGMENTS):
        var j: int=(i+1)%SEGMENTS
        Shell._emit(st,bottom,points[0][i],points[0][j],Vector3.DOWN,Vector3.DOWN,Vector3.DOWN,Vector3.DOWN)
        Shell._emit(st,top,points[last][i],points[last][j],Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP)
    var mesh: ArrayMesh=st.commit()
    if mesh==null or mesh.get_faces().size()!=792 or not Face._same_bounds(bounds,mesh.get_aabb()):
        return null
    return mesh

static func prepare(model: Node3D)->Dictionary:
    if not is_instance_valid(model) or model.is_queued_for_deletion() or model.has_meta(FLAG) or not bool(model.get_meta(Face.FLAG,false)) or str(model.get_meta("tarvoka_infantry_role",""))!="line" or int(model.get_meta("tarvoka_infantry_lod",0))!=8:
        return {}
    var head: Node3D=model.find_child("CabezaRig",true,false) as Node3D
    if not is_instance_valid(head):
        return {}
    var neck: MeshInstance3D=head.get_node_or_null(NodePath(NECK)) as MeshInstance3D
    if not Face._valid(neck,head) or not neck.mesh is CylinderMesh:
        return {}
    var original: CylinderMesh=neck.mesh as CylinderMesh
    if not is_equal_approx(original.top_radius,0.145) or not is_equal_approx(original.bottom_radius,0.145) or not is_equal_approx(original.height,0.17):
        return {}
    var mesh: ArrayMesh=build(original.get_aabb())
    if mesh==null:
        return {}
    return {"neck":neck,"mesh":mesh}

static func apply(model: Node3D)->bool:
    var edit: Dictionary=prepare(model)
    if edit.is_empty():
        return false
    var neck: MeshInstance3D=edit["neck"]
    neck.mesh=edit["mesh"]
    model.set_meta(FLAG,true)
    return true
