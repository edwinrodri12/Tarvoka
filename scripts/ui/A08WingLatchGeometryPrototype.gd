extends RefCounted
## Four mechanically recessed service latches on the original AccessCover.
## Replace only their meshes, preserve faction materials and animated parents.
const Integral=preload("res://scripts/ui/A08IntegralAirframeReview.gd")
const BANK:String="a08_wing_latch_geometry_bank"
const TRIANGLES:int=76
const DELTA:int=256
const OFFSET:Array[float]=[-0.003,0.004,0.018,0.018,0.006]
const SCALE:Array[float]=[1.0,1.0,0.83,0.46,0.39]
const OUTLINE:Array[Vector2]=[Vector2(-0.72,-1),Vector2(0.72,-1),Vector2(1,-0.72),Vector2(1,0.72),Vector2(0.72,1),Vector2(-0.72,1),Vector2(-1,0.72),Vector2(-1,-0.72)]
const WEIGHTS:Array[Vector3]=[Vector3(1,0,0),Vector3(0,1,0),Vector3(0,0,1),Vector3(0.5,0.5,0),Vector3(0.5,0,0.5),Vector3(0,0.5,0.5),Vector3(1.0/3.0,1.0/3.0,1.0/3.0)]

static var last_rejection:Dictionary={}

static func _rejected(reason:String,details:Dictionary={})->Dictionary:
    last_rejection={"reason":reason,"details":details}
    return {}

static func _height(support:MeshInstance3D,x:float,z:float)->float:
    var faces:PackedVector3Array=support.mesh.get_faces()
    var best:float=-INF
    for i in range(0,faces.size(),3):
        var a:Vector3=support.transform*faces[i]
        var b:Vector3=support.transform*faces[i+1]
        var c:Vector3=support.transform*faces[i+2]
        var u:=Vector2(b.x-a.x,b.z-a.z)
        var v:=Vector2(c.x-a.x,c.z-a.z)
        var q:=Vector2(x-a.x,z-a.z)
        var determinant:float=u.cross(v)
        if absf(determinant)<0.000000001:continue
        var alpha:float=q.cross(v)/determinant
        var beta:float=u.cross(q)/determinant
        if alpha>= -0.000001 and beta>= -0.000001 and alpha+beta<=1.000001:
            best=maxf(best,a.y+alpha*(b.y-a.y)+beta*(c.y-a.y))
    return best

static func _tri(vertices:PackedVector3Array,triangles:Array[Vector3i],a:int,b:int,c:int,outward:Vector3)->void:
    var normal:Vector3=(vertices[b]-vertices[a]).cross(vertices[c]-vertices[a])
    triangles.append(Vector3i(a,c,b) if normal.dot(outward)>0.0 else Vector3i(a,b,c))

# TriangleMesh readback may reorder faces or rotate their starting vertex.
# Match the exact oriented triangle multiset, not its serialization order.
# No epsilon, reverse winding, missing face or duplicate face is accepted.
static func _face_key(a:int,b:int,c:int)->Vector3i:
    if b<a and b<c:return Vector3i(b,c,a)
    if c<a and c<b:return Vector3i(c,a,b)
    return Vector3i(a,b,c)

static func _readback_matches(expected:PackedVector3Array,actual:PackedVector3Array)->bool:
    if expected.size()!=actual.size() or expected.size()%3!=0:return false
    var ids:Dictionary={}
    for p in expected:
        if not ids.has(p):ids[p]=ids.size()
    var counts:Dictionary={}
    for i in range(0,expected.size(),3):
        var key:=_face_key(ids[expected[i]],ids[expected[i+1]],ids[expected[i+2]])
        counts[key]=int(counts.get(key,0))+1
    for i in range(0,actual.size(),3):
        if not ids.has(actual[i]) or not ids.has(actual[i+1]) or not ids.has(actual[i+2]):return false
        var key:=_face_key(ids[actual[i]],ids[actual[i+1]],ids[actual[i+2]])
        var count:int=int(counts.get(key,0))
        if count<=0:return false
        if count==1:counts.erase(key)
        else:counts[key]=count-1
    return counts.is_empty()

# ArrayMesh surface arrays are the render source. Mesh.get_faces() instead
# passes through TriangleMesh::create, which snaps positions to 0.0001 in Godot 4.3.
static func _render_faces(mesh:ArrayMesh)->PackedVector3Array:
    var faces:=PackedVector3Array()
    for surface in range(mesh.get_surface_count()):
        if mesh.surface_get_primitive_type(surface)!=Mesh.PRIMITIVE_TRIANGLES:return PackedVector3Array()
        var arrays:Array=mesh.surface_get_arrays(surface)
        var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
        if arrays[Mesh.ARRAY_INDEX]==null:
            if vertices.size()%3!=0:return PackedVector3Array()
            faces.append_array(vertices)
        else:
            var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
            if indices.size()%3!=0:return PackedVector3Array()
            for index in indices:
                if index<0 or index>=vertices.size():return PackedVector3Array()
                faces.append(vertices[index])
    return faces

static func _proxy_faces(source:PackedVector3Array)->PackedVector3Array:
    var faces:=PackedVector3Array()
    for p in source:
        faces.append(p.snapped(Vector3(0.0001,0.0001,0.0001)))
    return faces

static func _build(part:MeshInstance3D,support:MeshInstance3D)->Dictionary:
    if part==null or support==null:return _rejected("missing node")
    if not part.mesh is ArrayMesh or not support.mesh is ArrayMesh:return _rejected("source mesh type",{"part":str(part.mesh),"support":str(support.mesh)})
    if part.transform!=Transform3D.IDENTITY or part.mesh.get_faces().size()!=36:return _rejected("source shape",{"transform":str(part.transform),"faces":part.mesh.get_faces().size()})
    if part.get_meta("a08_v110_support","")!=support.name:return _rejected("support tag",{"actual":str(part.get_meta("a08_v110_support","")),"expected":str(support.name)})
    var bounds:AABB=part.mesh.get_aabb()
    if absf(bounds.size.x-0.045)>0.00001 or absf(bounds.size.z-0.027)>0.00001:return _rejected("source bounds",{"bounds":str(bounds)})
    var center:=Vector2(bounds.get_center().x,bounds.get_center().z)
    # Slightly expand the existing footprint, still wholly on the original cover.
    var half:=Vector2(bounds.size.x,bounds.size.z)*0.60
    var points:=PackedVector3Array()
    for ring in range(OFFSET.size()):
        for outline in OUTLINE:
            var p:Vector2=center+outline*half*SCALE[ring]
            var h:float=_height(support,p.x,p.y)
            if not is_finite(h):return _rejected("uncovered ring",{"point":str(p),"ring":ring})
            points.append(Vector3(p.x,h+OFFSET[ring],p.y))
    var triangles:Array[Vector3i]=[]
    for ring in range(4):
        for i in range(8):
            var j:int=(i+1)%8
            var edge:Vector2=(OUTLINE[i]+OUTLINE[j])*0.5
            var radial:=Vector3(edge.x,0,edge.y).normalized()
            var outward:Vector3=radial if ring==0 else (radial+Vector3.UP if ring==1 else (Vector3.UP if ring==2 else -radial+Vector3.UP))
            _tri(points,triangles,ring*8+i,ring*8+j,(ring+1)*8+j,outward)
            _tri(points,triangles,ring*8+i,(ring+1)*8+j,(ring+1)*8+i,outward)
    for i in range(1,7):
        _tri(points,triangles,0,i,i+1,Vector3.DOWN)
        _tri(points,triangles,32,32+i,33+i,Vector3.UP)
    if triangles.size()!=TRIANGLES:return _rejected("triangle count",{"count":triangles.size()})
    var edges:Dictionary={}
    var volume:float=0.0
    var max_error:float=0.0
    var min_seat:float=INF
    var min_floor:float=INF
    var samples:int=0
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(-1)
    var expected:=PackedVector3Array()
    for tri in triangles:
        var a:Vector3=points[tri.x]
        var b:Vector3=points[tri.y]
        var c:Vector3=points[tri.z]
        if (b-a).cross(c-a).length_squared()<0.000000000001:return _rejected("degenerate",{"triangle":str(tri)})
        volume+=a.dot(b.cross(c))/6.0
        var ids:Array[int]=[tri.x,tri.y,tri.z]
        for i in range(3):
            var x:int=ids[i]
            var y:int=ids[(i+1)%3]
            var key:=Vector2i(mini(x,y),maxi(x,y))
            var edge:Vector2i=edges.get(key,Vector2i.ZERO)
            edges[key]=edge+Vector2i(1,1 if x<y else -1)
        var ra:int=floori(float(tri.x)/8.0)
        var rb:int=floori(float(tri.y)/8.0)
        var rc:int=floori(float(tri.z)/8.0)
        for w in WEIGHTS:
            var p:Vector3=a*w.x+b*w.y+c*w.z
            var height:float=_height(support,p.x,p.z)
            if not is_finite(height):return _rejected("uncovered sample",{"point":str(p)})
            var expected_offset:float=OFFSET[ra]*w.x+OFFSET[rb]*w.y+OFFSET[rc]*w.z
            var actual:float=p.y-height
            max_error=maxf(max_error,absf(actual-expected_offset))
            if ra==0 and rb==0 and rc==0:min_seat=minf(min_seat,-actual)
            if ra==4 and rb==4 and rc==4:min_floor=minf(min_floor,actual)
            samples+=1
        for p in [a,b,c]:
            st.add_vertex(p)
            expected.append(p)
    for edge in edges.values():
        if edge!=Vector2i(2,0):return _rejected("oriented edge",{"edge":str(edge)})
    if volume>= -0.000001 or max_error>0.001 or min_seat<0.002 or min_floor<0.005:return _rejected("support/volume proof",{"volume":volume,"error":max_error,"seat":min_seat,"floor":min_floor})
    st.generate_normals()
    var mesh:=st.commit()
    if mesh==null:return _rejected("mesh commit")
    var actual_faces:=_render_faces(mesh)
    if not _readback_matches(expected,actual_faces):return _rejected("exact surface face readback",{"actual":actual_faces.size(),"expected":expected.size()})
    var proxy:=mesh.get_faces()
    if not _readback_matches(_proxy_faces(expected),proxy):return _rejected("quantized TriangleMesh face readback",{"actual":proxy.size(),"expected":expected.size()})
    return {"mesh":mesh,"proof":{"triangles":TRIANGLES,"vertices":points.size(),"edges":edges.size(),"closed":true,"signed_volume":volume,"support_samples":samples,"render_faces_exact":true,"triangle_proxy_exact":true,"support_error":max_error,"minimum_seat":min_seat,"minimum_floor":min_floor,"recess_depth":OFFSET[2]-OFFSET[4],"width":half.x*2.0,"length":half.y*2.0}}

static func apply(root:Node3D)->bool:
    last_rejection={}
    if not is_instance_valid(root) or root.has_meta(BANK) or root.get_meta("a08_lod",0)!=13 or root.get_meta("a08_damage",-1)!=0 or Integral.evidence(root).is_empty():return false
    var entries:Array[Dictionary]=[]
    for side in [-1,1]:
        var wing:=root.get_node_or_null("Airframe/Wing_%d"%side) as Node3D
        if wing==null:return false
        var cover:=wing.get_node_or_null("AccessCover") as MeshInstance3D
        for label in ["V110_AccessCatchFront","V110_AccessCatchRear"]:
            var part:=wing.get_node_or_null(label) as MeshInstance3D
            if part==null or not part.material_override is StandardMaterial3D:return false
            if (part.material_override as StandardMaterial3D).transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:return false
            var built:=_build(part,cover)
            if built.is_empty():
                print("A08 latch preflight ",root.get_path_to(part)," ",JSON.stringify(last_rejection))
                return false
            entries.append({"path":root.get_path_to(part),"mesh":part.mesh,"material":part.material_override,"candidate":built["mesh"],"proof":built["proof"]})
    if entries.size()!=4:return false
    for entry in entries:
        var part:=root.get_node(entry["path"]) as MeshInstance3D
        part.mesh=entry["candidate"]
    root.set_meta(BANK,entries)
    return true

static func _valid(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta(BANK):return false
    var entries:Array=root.get_meta(BANK)
    if entries.size()!=4:return false
    for entry in entries:
        var part:=root.get_node_or_null(entry["path"]) as MeshInstance3D
        if part==null or entry.get("mesh")==null or entry.get("material")==null or part.mesh!=entry.get("candidate") or part.material_override!=entry.get("material"):return false
    return true

static func restore(root:Node3D,owned:bool=false)->bool:
    if not _valid(root) or root.has_meta("a08_integral_latches_bank")!=owned:return false
    for entry in root.get_meta(BANK):
        var part:=root.get_node(entry["path"]) as MeshInstance3D
        part.mesh=entry["mesh"]
    root.remove_meta(BANK)
    return true

static func evidence(root:Node3D)->Dictionary:
    if not _valid(root):return {}
    var rows:Array[Dictionary]=[]
    for entry in root.get_meta(BANK):
        var p:Dictionary=entry["proof"].duplicate(true)
        p["path"]=str(entry["path"])
        rows.append(p)
    return {"latches":rows,"triangles_added":DELTA,"mesh_delta":0,"material_delta":0,"texture_delta":0}
