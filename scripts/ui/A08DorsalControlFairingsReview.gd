extends RefCounted
## Low-profile closed dorsal actuator fairings seated on the real wing loft.
## Inspection-only, reversible; no new material or texture, no animated
## control geometry changes, no new tactical collision or gameplay state.
const Finish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
const VentralSkin=preload("res://scripts/ui/A08VentralSkinDetailReview.gd")
const Wing=preload("res://scripts/ui/A08WingJoinFinishReview.gd")
const FLAG:String="a08_dorsal_control_fairings_review"
const META:String="a08_dorsal_control_support"
const TRIANGLES:int=192
const MAX_CACHE:int=8
const LABELS:Array[String]=["ReviewControlActuatorInner","ReviewControlActuatorOuter"]
const SUPPORTS:Array[String]=["WingShell","OuterWing"]
const SIZES:Array[Vector2]=[Vector2(0.115,0.19),Vector2(0.105,0.17)]
const OFFSETS:Array[float]=[-0.004,0.010,0.028]
const SCALES:Array[Vector2]=[Vector2.ONE,Vector2(0.92,0.84),Vector2(0.54,0.63)]
static var _cache:Dictionary={}

static func center_for(side:int,index:int)->Vector2:
    return Vector2(float(side)*(0.76 if index==0 else 1.28),0.775)

static func _point(support:MeshInstance3D,p:Vector2,offset:float)->Vector3:
    return Vector3(p.x,Finish.structural_surface_y(support,p.x,p.y,1.0)+offset,p.y)

static func _vertex(st:SurfaceTool,p:Vector3,center:Vector2,size:Vector2)->void:
    st.set_uv(Vector2(clampf((p.x-center.x)/size.x+0.5,0.0,1.0),clampf((p.z-center.y)/size.y+0.5,0.0,1.0)))
    st.add_vertex(p)

static func _face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,outside:Vector3,center:Vector2,size:Vector2)->void:
    _vertex(st,a,center,size)
    if (b-a).cross(c-a).dot(outside)>0.0:
        _vertex(st,c,center,size)
        _vertex(st,b,center,size)
    else:
        _vertex(st,b,center,size)
        _vertex(st,c,center,size)

static func _mesh(support:MeshInstance3D,center:Vector2,size:Vector2)->ArrayMesh:
    var key:Array=[support.mesh,support.transform,center,size]
    var cached:=_cache.get(key) as ArrayMesh
    if cached!=null:return cached
    var outline:=PackedVector2Array([Vector2(-0.55,-1),Vector2(0.55,-1),Vector2(1,-0.5),Vector2(1,0.62),Vector2(0.62,1),Vector2(-0.62,1),Vector2(-1,0.62),Vector2(-1,-0.5)])
    var rings:Array[PackedVector3Array]=[]
    for ring in range(3):
        var vertices:=PackedVector3Array()
        for q in outline:
            var p:=_point(support,center+q*size*0.5*SCALES[ring],OFFSETS[ring])
            if not p.is_finite():return null
            vertices.append(p)
        rings.append(vertices)
    var base:=_point(support,center,OFFSETS[0])
    var crown:=_point(support,center,OFFSETS[2])
    if not base.is_finite() or not crown.is_finite():return null
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(-1)
    for i in range(8):
        var j:int=(i+1)%8
        _face(st,base,rings[0][i],rings[0][j],Vector3.DOWN,center,size)
        _face(st,crown,rings[2][i],rings[2][j],Vector3.UP,center,size)
        for level in range(2):
            var a:Vector3=rings[level][i]
            var b:Vector3=rings[level][j]
            var c:Vector3=rings[level+1][j]
            var d:Vector3=rings[level+1][i]
            var outside:Vector3=(a+b)*0.5-Vector3(center.x,0,center.y)
            outside.y=0.0
            _face(st,a,b,c,outside,center,size)
            _face(st,a,c,d,outside,center,size)
    st.generate_normals()
    var mesh:=st.commit()
    if mesh==null or mesh.get_faces().size()!=144 or mesh.get_surface_count()!=1:return null
    if _cache.size()<MAX_CACHE:_cache[key]=mesh
    return mesh

static func parts(root:Node3D)->Array[MeshInstance3D]:
    var result:Array[MeshInstance3D]=[]
    if not is_instance_valid(root):return result
    for side in [-1,1]:
        for i in range(2):
            var part:=root.get_node_or_null("Airframe/Wing_%d/%s/%s"%[side,SUPPORTS[i],LABELS[i]]) as MeshInstance3D
            if part!=null and part.get_meta(META,"")==SUPPORTS[i]:result.append(part)
    return result

static func apply(root:Node3D)->bool:
    if not is_instance_valid(root) or root.get_meta("a08_lod",0)!=13 or not root.has_meta(VentralSkin.FLAG) or root.has_meta(FLAG):return false
    var shared:=root.get_node_or_null("Airframe/Wing_-1/DorsalShoulder/ReviewShoulderService") as MeshInstance3D
    if shared==null:return false
    var mat:=shared.material_override as StandardMaterial3D
    if mat==null or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_texture!=Wing._plate_atlas(false) or mat.roughness_texture!=Wing._plate_atlas(true):return false
    var plan:Array[Dictionary]=[]
    for side in [-1,1]:
        for i in range(2):
            var support:=root.get_node_or_null("Airframe/Wing_%d/%s"%[side,SUPPORTS[i]]) as MeshInstance3D
            if support==null or support.mesh==null or not support.transform.is_equal_approx(Transform3D.IDENTITY) or support.has_node(NodePath(LABELS[i])):return false
            var mesh:=_mesh(support,center_for(side,i),SIZES[i])
            if mesh==null:return false
            var bounds:AABB=mesh.get_aabb()
            # Existing fixed trailing edge/control pivot starts at z=0.92;
            # leave a conservative static clearance and audit the actual sweep.
            if bounds.end.z>0.885:return false
            for child in support.get_children():
                if not child is MeshInstance3D:continue
                var other:AABB=child.transform*child.get_aabb()
                if bounds.position.x<other.end.x+0.012 and bounds.end.x>other.position.x-0.012 and bounds.position.z<other.end.z+0.012 and bounds.end.z>other.position.z-0.012:return false
            plan.append({"support":support,"label":LABELS[i],"mesh":mesh})
    if plan.size()!=4:return false
    for entry in plan:
        var part:=MeshInstance3D.new()
        var support:MeshInstance3D=entry["support"]
        part.name=entry["label"]
        part.mesh=entry["mesh"]
        part.material_override=mat
        part.set_meta(META,str(support.name))
        support.add_child(part)
    root.set_meta(FLAG,true)
    root.set_meta("a08_dorsal_control_triangles",TRIANGLES)
    return true

static func remove(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta(FLAG) or root.has_meta("a08_control_surface_satin_review"):return false
    var live:=parts(root)
    if live.size()!=4:return false
    for part in live:part.free()
    root.remove_meta(FLAG)
    root.remove_meta("a08_dorsal_control_triangles")
    return true
