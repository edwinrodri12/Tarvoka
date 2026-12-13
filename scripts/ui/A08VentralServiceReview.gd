extends RefCounted
## Experimental, reversible LOD13-only ventral hardware. It deliberately
## does not change the constructor, existing six modes or the tactical model.
const Finish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
const Wing=preload("res://scripts/ui/A08WingJoinFinishReview.gd")
const FLAG:String="a08_ventral_service_review"
const TRIANGLES:int=128
const MAX_CACHE:int=8
const GAP:float=0.05
const LOW:float=0.004
const HIGH:float=0.016
const NAMES:Array[String]=["ReviewVentralForwardL","ReviewVentralForwardR","ReviewVentralAftL","ReviewVentralAftR"]
const CENTERS:Array[Vector2]=[Vector2(-0.095,-1.00),Vector2(0.095,-1.00),Vector2(-0.08,0.89),Vector2(0.08,0.89)]
const SIZES:Array[Vector2]=[Vector2(0.13,0.34),Vector2(0.13,0.34),Vector2(0.12,0.29),Vector2(0.12,0.29)]
static var _cache:Dictionary={}

static func bay_span(body:Node3D)->Vector2:
    var bay:=body.get_node_or_null("Bay") as Node3D
    if bay==null:return Vector2(INF,-INF)
    var span:=Vector2(INF,-INF)
    for node in bay.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if part.mesh==null:return Vector2(INF,-INF)
        var xf:=Transform3D.IDENTITY
        var cursor:Node3D=part
        while cursor!=body:
            if cursor==null:return Vector2(INF,-INF)
            xf=cursor.transform*xf
            cursor=cursor.get_parent() as Node3D
        var box:AABB=part.mesh.get_aabb()
        for i in range(8):
            var z:float=(xf*box.get_endpoint(i)).z
            span.x=minf(span.x,z)
            span.y=maxf(span.y,z)
    return span

static func _point(support:MeshInstance3D,p:Vector2,offset:float)->Vector3:
    var y:float=Finish.structural_surface_y(support,p.x,p.y,-1.0)
    return Vector3(p.x,y+offset,p.y)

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

static func _panel(support:MeshInstance3D,center:Vector2,size:Vector2)->ArrayMesh:
    # Exact support resource and local transform key; bounded immutable mesh
    # reuse, not a retained actor or material reference.
    var key:Array=[support.mesh,support.transform,center,size]
    var cached:=_cache.get(key) as ArrayMesh
    if cached!=null:return cached
    var low:=PackedVector3Array()
    var high:=PackedVector3Array()
    var outline:=PackedVector2Array([Vector2(-0.72,-1),Vector2(0.72,-1),Vector2(1,-0.72),Vector2(1,0.72),Vector2(0.72,1),Vector2(-0.72,1),Vector2(-1,0.72),Vector2(-1,-0.72)])
    for p in outline:
        var a:Vector3=_point(support,center+p*size*0.5,LOW)
        var b:Vector3=_point(support,center+p*size*0.41,-HIGH)
        if not a.is_finite() or not b.is_finite():return null
        low.append(a)
        high.append(b)
    var lc:Vector3=_point(support,center,LOW)
    var hc:Vector3=_point(support,center,-HIGH)
    if not lc.is_finite() or not hc.is_finite():return null
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(-1)
    # Center samples make the exposed cap follow the curved hull, instead
    # of spanning it with a flat, partly buried plate.
    for i in range(8):
        var j:int=(i+1)%8
        _face(st,hc,high[i],high[j],Vector3.DOWN,center,size)
        _face(st,lc,low[i],low[j],Vector3.UP,center,size)
        var side:Vector3=(low[i]+low[j])*0.5-Vector3(center.x,0,center.y)
        side.y=0.0
        _face(st,low[i],low[j],high[j],side,center,size)
        _face(st,low[i],high[j],high[i],side,center,size)
    st.generate_normals()
    var mesh:=st.commit()
    if mesh==null or mesh.get_faces().size()!=96:return null
    if _cache.size()<MAX_CACHE:_cache[key]=mesh
    return mesh

static func parts(root:Node3D)->Array[MeshInstance3D]:
    var result:Array[MeshInstance3D]=[]
    if not is_instance_valid(root):return result
    var hull:=root.get_node_or_null("Airframe/Fuselage") as MeshInstance3D
    if hull==null:return result
    for label in NAMES:
        var part:=hull.get_node_or_null(NodePath(label)) as MeshInstance3D
        if part!=null and part.get_meta("a08_ventral_support","")=="Fuselage":result.append(part)
    return result

static func apply(root:Node3D)->bool:
    if not is_instance_valid(root) or root.get_meta("a08_lod",0)!=13 or not root.has_meta(Wing.FLAG) or root.has_meta(FLAG):
        return false
    var body:=root.get_node_or_null("Airframe") as Node3D
    if body==null:return false
    var hull:=body.get_node_or_null("Fuselage") as MeshInstance3D
    var existing:=body.get_node_or_null("Wing_-1/DorsalShoulder/ReviewShoulderService") as MeshInstance3D
    if hull==null or hull.mesh==null or not hull.transform.is_equal_approx(Transform3D.IDENTITY) or existing==null:return false
    var material:=existing.material_override as StandardMaterial3D
    if material==null or material.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or material.albedo_texture!=Wing._plate_atlas(false) or material.roughness_texture!=Wing._plate_atlas(true) or material.texture_repeat:return false
    var span:Vector2=bay_span(body)
    if not span.is_finite() or span.x>=span.y:return false
    var meshes:Array[ArrayMesh]=[]
    for i in range(NAMES.size()):
        if hull.has_node(NodePath(NAMES[i])):return false
        var z0:float=CENTERS[i].y-SIZES[i].y*0.5
        var z1:float=CENTERS[i].y+SIZES[i].y*0.5
        if not (z1<=span.x-GAP or z0>=span.y+GAP):return false
        var mesh:=_panel(hull,CENTERS[i],SIZES[i])
        if mesh==null:return false
        meshes.append(mesh)
    # All preflight completed; reuse the actual existing satin material
    # and texture objects. No new decoded texture or material resource.
    for i in range(NAMES.size()):
        var plate:=MeshInstance3D.new()
        plate.name=NAMES[i]
        plate.mesh=meshes[i]
        plate.material_override=material
        plate.set_meta("a08_ventral_support","Fuselage")
        hull.add_child(plate)
    root.set_meta(FLAG,true)
    root.set_meta("a08_ventral_triangles",TRIANGLES)
    return true

static func remove(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta(FLAG):return false
    # The optional relief layer depends on the certified service plates.
    # Reject out-of-order removal without changing either layer.
    if root.has_meta("a08_ventral_relief_review"):return false
    var live:Array[MeshInstance3D]=parts(root)
    if live.size()!=NAMES.size():return false
    for part in live:part.free()
    root.remove_meta(FLAG)
    root.remove_meta("a08_ventral_triangles")
    return true
