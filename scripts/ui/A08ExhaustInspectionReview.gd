extends RefCounted
# Seventh optional inspection candidate. Original fictional engine detail;
# no gameplay change, open hole, transparent material, or default activation.
const Finish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
const FLAG:String="a08_exhaust_conformal_review"
const TRIANGLE_BUDGET:int=248
const RADIUS:=Vector2(0.078,0.057)

static func back_surface(support:MeshInstance3D,p:Vector2) -> float:
    if not is_instance_valid(support) or support.mesh==null:
        return -INF
    var faces:PackedVector3Array=support.mesh.get_faces()
    var farthest:float=-INF
    for i in range(0,faces.size(),3):
        var hit:Variant=Geometry3D.ray_intersects_triangle(Vector3(p.x,p.y,2),Vector3.FORWARD,
            support.transform*faces[i],support.transform*faces[i+1],support.transform*faces[i+2])
        if hit is Vector3 and hit.is_finite():
            farthest=maxf(farthest,hit.z)
    return farthest

static func _closed_detail(st:SurfaceTool,support:MeshInstance3D,outline:PackedVector2Array,depth:float) -> bool:
    var bottom:=PackedVector3Array()
    var top:=PackedVector3Array()
    var center:=Vector2.ZERO
    for p in outline:
        var z:float=back_surface(support,p)
        if not is_finite(z): return false
        center+=p
        bottom.append(Vector3(p.x,p.y,z-0.002))
        top.append(Vector3(p.x,p.y,z+depth))
    center/=float(outline.size())
    for i in range(1,outline.size()-1):
        Finish._face(st,top[0],top[i],top[i+1],Vector3.BACK)
        Finish._face(st,bottom[0],bottom[i],bottom[i+1],Vector3.FORWARD)
    for i in range(outline.size()):
        var j:int=(i+1)%outline.size()
        var n:Vector2=(outline[i]+outline[j])*0.5-center
        var outside:=Vector3(n.x,n.y,0)
        Finish._face(st,bottom[i],bottom[j],top[j],outside)
        Finish._face(st,bottom[i],top[j],top[i],outside)
    return true

static func _mesh(support:MeshInstance3D,hub:bool) -> ArrayMesh:
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(-1)
    if hub:
        var outline:=PackedVector2Array()
        for i in range(8):
            var angle:float=TAU*float(i)/8.0
            outline.append(Vector2(cos(angle),sin(angle))*RADIUS*0.28)
        if not _closed_detail(st,support,outline,0.008): return null
    else:
        # Eight separate swept, closed segments inside the existing liner.
        # The center remains opaque; every segment is seated in the rear cap.
        for i in range(8):
            var angle:float=TAU*float(i)/8.0
            var outline:=PackedVector2Array()
            for sample in [Vector2(0.40,-0.15),Vector2(0.92,0.04),Vector2(0.92,0.25),Vector2(0.40,0.12)]:
                var q:float=angle+sample.y
                outline.append(Vector2(cos(q),sin(q))*RADIUS*sample.x)
            if not _closed_detail(st,support,outline,0.006): return null
    st.generate_normals()
    return st.commit()

static func apply(root:Node3D) -> bool:
    if not is_instance_valid(root) or root.get_meta("a08_lod",0)!=13 or not root.has_meta(Finish.COCKPIT_FLAG) or root.has_meta(FLAG):
        return false
    var plan:Array[Dictionary]=[]
    var total:int=0
    for side in [-1,1]:
        var engine:=root.get_node_or_null("Airframe/Nacelle_%d"%side) as Node3D
        if engine==null: return false
        var support:=engine.get_node_or_null("RecessedExhaust") as MeshInstance3D
        var liner:=engine.get_node_or_null("V1101_ExhaustLiner") as MeshInstance3D
        if support==null or liner==null or liner.mesh==null: return false
        for hub in [false,true]:
            var label:String="ReviewExhaustHub" if hub else "ReviewExhaustSegments"
            if engine.has_node(label): return false
            var mesh:=_mesh(support,hub)
            if mesh==null: return false
            var count:int=int(mesh.get_faces().size()/3.0)
            if count!=(28 if hub else 96): return false
            # Do not extend the existing axial silhouette.
            if mesh.get_aabb().end.z>liner.get_aabb().end.z+0.00001: return false
            total+=count
            plan.append({"parent":engine,"support":support,"label":label,"mesh":mesh,"hub":hub})
    if total!=TRIANGLE_BUDGET:return false
    var metal:=StandardMaterial3D.new()
    metal.albedo_color=Color("#62686b")
    metal.roughness=0.57
    metal.metallic=0.62
    var center:StandardMaterial3D=metal.duplicate() as StandardMaterial3D
    center.albedo_color=Color("#444f55")
    center.roughness=0.70
    center.metallic=0.43
    for item in plan:
        var part:=MeshInstance3D.new()
        part.name=str(item["label"])
        part.mesh=item["mesh"]
        part.material_override=center if bool(item["hub"]) else metal
        part.set_meta("a08_exhaust_support","RecessedExhaust")
        part.set_meta("a08_exhaust_depth",0.008 if bool(item["hub"]) else 0.006)
        var parent:Node3D=item["parent"]
        parent.add_child(part)
    root.set_meta(FLAG,true)
    root.set_meta("a08_exhaust_triangles",total)
    return true
