extends RefCounted
## Isolated rear-nose transition; composes only on the certified rounded cap.
## All supports ahead of CUT retain the original raw render triangles.
const Profile=preload("res://scripts/ui/A08ForwardProfilePrototype.gd")
const BANK:String="a08_nose_seam_prototype_bank"
const CUT:float=-1.442
const MAX_EXTRA_TRIANGLES:int=256
# The final section passes from outside the fuselage into its solid volume.
# No broad coincident faces or added collar/material/texture.
const STATIONS:Array[Vector2]=[
    Vector2(-1.426,0.006),
    Vector2(-1.406,0.002),
    Vector2(-1.386,-0.005)]

static func _intersection(a:Dictionary,b:Dictionary)->Dictionary:
    var pa:Vector3=a["p"]
    var pb:Vector3=b["p"]
    var low:Dictionary=a if pa.z<pb.z else b
    var high:Dictionary=b if pa.z<pb.z else a
    var p0:Vector3=low["p"]
    var p1:Vector3=high["p"]
    var n0:Vector3=low["n"]
    var n1:Vector3=high["n"]
    var t:float=(CUT-p0.z)/(p1.z-p0.z)
    var point:Vector3=p0.lerp(p1,t)
    point.z=CUT
    return {"p":point,"n":n0.lerp(n1,t).normalized()}

# Preserve encoded normals/tangents rather than decode/re-encode them.
# Godot 4.3 exposes the surface buffers and their format-dependent offsets.
# Only the new mesh is updated; the certified predecessor stays untouched.
static func _preserve_normal_bytes(source:ArrayMesh,candidate:ArrayMesh,pairs:Array[Vector2i])->bool:
    var a:Dictionary=RenderingServer.mesh_get_surface(source.get_rid(),0)
    var b:Dictionary=RenderingServer.mesh_get_surface(candidate.get_rid(),0)
    if a.is_empty() or b.is_empty():return false
    var af:int=a.get("format",0)
    var bf:int=b.get("format",0)
    var ac:int=a.get("vertex_count",0)
    var bc:int=b.get("vertex_count",0)
    if af!=bf or ac<=0 or bc<=0 or (af&Mesh.ARRAY_FORMAT_NORMAL)==0:
        print("A08 SEAM: buffer format rejected ",af," ",bf)
        return false
    var av:PackedByteArray=a.get("vertex_data",PackedByteArray())
    var bv:PackedByteArray=b.get("vertex_data",PackedByteArray())
    var sa:int=RenderingServer.mesh_surface_get_format_normal_tangent_stride(af,ac)
    var sb:int=RenderingServer.mesh_surface_get_format_normal_tangent_stride(bf,bc)
    var oa:int=RenderingServer.mesh_surface_get_format_offset(af,ac,Mesh.ARRAY_NORMAL)
    var ob:int=RenderingServer.mesh_surface_get_format_offset(bf,bc,Mesh.ARRAY_NORMAL)
    if sa<=0 or sa!=sb or oa<0 or ob<0 or oa+ac*sa>av.size() or ob+bc*sb>bv.size():
        print("A08 SEAM: invalid normal buffer layout ",[oa,ob,sa,sb,ac,bc,av.size(),bv.size()])
        return false
    var original:PackedByteArray=bv.duplicate()
    var changed:int=0
    for pair in pairs:
        if pair.x<0 or pair.x>=ac or pair.y<0 or pair.y>=bc:return false
        for k in range(sa):
            var dst:int=ob+pair.y*sb+k
            var value:int=av[oa+pair.x*sa+k]
            if bv[dst]!=value:
                bv[dst]=value
                changed+=1
    # No writes to the vertex-position block or any unrelated buffer.
    if bv.slice(0,ob)!=original.slice(0,ob) or bv.slice(ob+bc*sb)!=original.slice(ob+bc*sb):return false
    candidate.surface_update_vertex_region(0,ob,bv.slice(ob,ob+bc*sb))
    var actual:Dictionary=RenderingServer.mesh_get_surface(candidate.get_rid(),0)
    if actual.get("vertex_data",PackedByteArray())!=bv:
        print("A08 SEAM: native buffer readback mismatch")
        return false
    if RenderingServer.mesh_get_surface(source.get_rid(),0).get("vertex_data",PackedByteArray())!=av:return false
    print("A08 SEAM: copied ",pairs.size()," encoded normal/tangent records, ",changed," changed bytes")
    return true

static func _build(source:Mesh,hull:Mesh)->Dictionary:
    if not source is ArrayMesh or not hull is ArrayMesh or source.get_surface_count()!=1 or hull.get_surface_count()!=1:return {}
    var arrays:Array=source.surface_get_arrays(0)
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var hull_faces:PackedVector3Array=hull.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    if vertices.size()!=1536 or normals.size()!=vertices.size() or hull_faces.is_empty():return {}
    if not Profile._closed(source):return {}
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var seam:Array[Dictionary]=[]
    var preserved:int=0
    var preserved_indices:Array[Vector2i]=[]
    var emitted:int=0
    for i in range(0,vertices.size(),3):
        var tri:Array[Dictionary]=[]
        for j in range(3):tri.append({"p":vertices[i+j],"n":normals[i+j]})
        if maxf(vertices[i].z,maxf(vertices[i+1].z,vertices[i+2].z))<CUT:
            preserved+=1
            for j in range(3):preserved_indices.append(Vector2i(i+j,emitted+j))
        var polygon:Array[Dictionary]=[]
        var previous:Dictionary=tri[2]
        for current in tri:
            var p:Vector3=previous["p"]
            var q:Vector3=current["p"]
            var inside:bool=q.z<=CUT
            if (p.z<=CUT)!=inside:
                var hit:=_intersection(previous,current)
                var hp:Vector3=hit["p"]
                var matched:bool=false
                for item in seam:
                    var mp:Vector3=item["p"]
                    if hp.distance_squared_to(mp)<=0.000000000001:
                        hit=item
                        matched=true
                        break
                if not matched:seam.append(hit)
                polygon.append(hit)
            if inside:polygon.append(current)
            previous=current
        for j in range(1,polygon.size()-1):
            Profile._triangle(st,polygon[0],polygon[j],polygon[j+1])
            emitted+=3
    if seam.size()!=32 or preserved<400:
        print("A08 SEAM: unexpected boundary ",seam.size()," preserved ",preserved)
        return {}
    seam.sort_custom(Profile._angle_less)
    var rings:Array[PackedVector3Array]=[]
    var exact:=PackedVector3Array()
    for v in seam:exact.append(v["p"])
    rings.append(exact)
    for station in STATIONS:
        var ring:=PackedVector3Array()
        for p in exact:
            var angle:float=atan2(p.y,p.x)
            var radius:float=Profile._radius(hull_faces,station.x,angle)
            if not is_finite(radius) or radius+station.y<=0.0:return {}
            ring.append(Vector3(cos(angle)*(radius+station.y),sin(angle)*(radius+station.y),station.x))
        rings.append(ring)
    var rows:Array=[]
    rows.append(seam)
    for i in range(1,rings.size()):
        var ring:PackedVector3Array=rings[i]
        var previous:PackedVector3Array=rings[i-1]
        var next:PackedVector3Array=rings[mini(i+1,rings.size()-1)]
        var row:Array[Dictionary]=[]
        for j in range(ring.size()):
            var p:Vector3=ring[j]
            var angular:Vector3=ring[(j+1)%ring.size()]-ring[(j+ring.size()-1)%ring.size()]
            var axial:Vector3=next[j]-previous[j]
            var normal:Vector3=angular.cross(axial).normalized()
            if normal.dot(Vector3(p.x,p.y,0))<0:normal=-normal
            if not normal.is_finite() or normal.length_squared()<0.9:return {}
            row.append({"p":p,"n":normal})
        rows.append(row)
    for i in range(rows.size()-1):
        var first:Array=rows[i]
        var second:Array=rows[i+1]
        for j in range(seam.size()):
            var k:int=(j+1)%seam.size()
            var p:Vector3=first[j]["p"]
            var q:Vector3=second[k]["p"]
            var outward:=Vector3(p.x+q.x,p.y+q.y,0)
            Profile._triangle(st,first[j],first[k],second[k],outward)
            Profile._triangle(st,first[j],second[k],second[j],outward)
    var last:PackedVector3Array=rings[-1]
    var center:Dictionary={"p":Vector3(0,0,STATIONS[-1].x),"n":Vector3.BACK}
    for j in range(last.size()):
        Profile._triangle(st,center,{"p":last[j],"n":Vector3.BACK},{"p":last[(j+1)%last.size()],"n":Vector3.BACK},Vector3.BACK)
    var candidate:ArrayMesh=st.commit()
    if candidate==null or not Profile._closed(candidate):
        print("A08 SEAM: open candidate")
        return {}
    var delta:int=int((candidate.get_faces().size()-source.get_faces().size())/3.0)
    if delta<=0 or delta>MAX_EXTRA_TRIANGLES:return {}
    # Compare the actual GPU-facing decoded arrays, not the snapped query mesh.
    # The unchanged front may not move even by one float32 position.
    if not _preserve_normal_bytes(source as ArrayMesh,candidate,preserved_indices):return {}
    var result_arrays:Array=candidate.surface_get_arrays(0)
    var result_vertices:PackedVector3Array=result_arrays[Mesh.ARRAY_VERTEX]
    var result_normals:PackedVector3Array=result_arrays[Mesh.ARRAY_NORMAL]
    var normal_error:float=0.0
    var normals_changed:int=0
    for pair in preserved_indices:
        if pair.y>=result_vertices.size() or vertices[pair.x]!=result_vertices[pair.y]:
            print("A08 SEAM: preserved position changed ",pair)
            return {}
        var before:Vector3=normals[pair.x]
        var after:Vector3=result_normals[pair.y]
        if before!=after:normals_changed+=1
        normal_error=maxf(normal_error,before.distance_to(after))
    if preserved_indices.size()!=3*preserved or normal_error!=0.0 or normals_changed!=0:
        print("A08 SEAM: preserved normal error ",normal_error)
        return {}
    return {"mesh":candidate,"preserved":preserved,"delta":delta,"preserved_vertices":preserved_indices.size(),"preserved_normal_error":normal_error,"preserved_normals_changed":normals_changed}

static func _radial_proof(candidate:Mesh,hull:Mesh)->Dictionary:
    var nose:PackedVector3Array=candidate.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    var skin:PackedVector3Array=hull.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    var outside:float=INF
    var inside:float=INF
    var crossing_min:float=INF
    var crossing_max:float=-INF
    var samples:int=0
    for i in range(64):
        var angle:float=TAU*(float(i)+0.5)/64.0
        var previous:float=INF
        var previous_z:float=CUT
        var crossings:int=0
        for j in range(27):
            var z:float=lerpf(-1.440,-1.388,float(j)/26.0)
            var a:float=Profile._radius(nose,z,angle)
            var b:float=Profile._radius(skin,z,angle)
            if not is_finite(a) or not is_finite(b):return {}
            var d:float=a-b
            if j==0:
                outside=minf(outside,d)
            elif j==26:
                inside=minf(inside,-d)
            if j>0:
                if previous<0.0 and d>=0.0:return {}
                if previous>=0.0 and d<0.0:
                    crossings+=1
                    var crossing:float=lerpf(previous_z,z,previous/(previous-d))
                    crossing_min=minf(crossing_min,crossing)
                    crossing_max=maxf(crossing_max,crossing)
                # Reject broad coplanar bands, not the intended crossing line.
                if absf(previous)<0.00005 and absf(d)<0.00005:return {}
            previous=d
            previous_z=z
            samples+=1
        if crossings!=1:return {}
    if outside<0.002 or inside<0.002 or crossing_max-crossing_min>0.006:return {}
    return {"samples":samples,"min_outer":outside,"min_inner":inside,"crossing_min":crossing_min,"crossing_max":crossing_max,"crossing_spread":crossing_max-crossing_min}

# Bounded immutable geometry cache. The expensive radial proof depends
# only on the exact source/hull bytes; live service supports are still
# checked for every actor below, including on a warm cache hit.
const MAX_GEOMETRY_CACHE:int=2
static var _geometry_cache:Dictionary={}
static var _geometry_hits:int=0
static var _geometry_misses:int=0
static var _geometry_invalid:int=0
static var _radial_builds:int=0

static func _mesh_payload(mesh:Mesh)->PackedByteArray:
    if not mesh is ArrayMesh or mesh.get_surface_count()!=1:return PackedByteArray()
    var raw:Dictionary=RenderingServer.mesh_get_surface(mesh.get_rid(),0)
    if raw.is_empty():return PackedByteArray()
    var vertex_data:PackedByteArray=raw.get("vertex_data",PackedByteArray())
    if vertex_data.is_empty():return PackedByteArray()
    # Include raw normal/tangent bytes, attributes, index layout and decoded
    # arrays. Exact payload equality (not only a hash or resource identity).
    return var_to_bytes([raw.get("format",0),raw.get("primitive",0),raw.get("vertex_count",0),raw.get("index_count",0),vertex_data,raw.get("attribute_data",PackedByteArray()),raw.get("skin_data",PackedByteArray()),raw.get("index_data",PackedByteArray()),mesh.get_aabb(),mesh.surface_get_arrays(0)])

static func geometry_cache_stats()->Dictionary:
    return {"entries":_geometry_cache.size(),"limit":MAX_GEOMETRY_CACHE,"hits":_geometry_hits,"misses":_geometry_misses,"invalid":_geometry_invalid,"radial_builds":_radial_builds}

static func reset_geometry_cache()->void:
    _geometry_cache.clear()
    _geometry_hits=0
    _geometry_misses=0
    _geometry_invalid=0
    _radial_builds=0

static func _geometry(source:Mesh,hull:Mesh)->Dictionary:
    var a:PackedByteArray=_mesh_payload(source)
    var b:PackedByteArray=_mesh_payload(hull)
    if a.is_empty() or b.is_empty():return {}
    var payload:PackedByteArray=var_to_bytes([a,b])
    var key:String=payload.hex_encode().sha256_text()
    if _geometry_cache.has(key):
        var stored:Dictionary=_geometry_cache[key]
        var saved:Dictionary=stored.get("result",{})
        var candidate:=saved.get("mesh") as ArrayMesh
        if stored.get("payload")==payload and candidate!=null and stored.get("candidate_payload")==_mesh_payload(candidate):
            _geometry_hits+=1
            return saved.duplicate(true)
        _geometry_invalid+=1
        _geometry_cache.erase(key)
    _geometry_misses+=1
    var result:Dictionary=_build(source,hull)
    if result.is_empty():return {}
    var candidate:=result.get("mesh") as ArrayMesh
    if candidate==null:return {}
    _radial_builds+=1
    var radial:Dictionary=_radial_proof(candidate,hull)
    if radial.is_empty():return {}
    result["radial"]=radial
    var candidate_payload:PackedByteArray=_mesh_payload(candidate)
    if candidate_payload.is_empty():return {}
    if _geometry_cache.size()<MAX_GEOMETRY_CACHE:
        _geometry_cache[key]={"payload":payload,"candidate_payload":candidate_payload,"result":result.duplicate(true)}
    return result

static func apply(root:Node3D)->bool:
    if not is_instance_valid(root) or root.has_meta(BANK) or root.get_meta("a08_lod",0)!=13 or root.get_meta("a08_damage",-1)!=0 or Profile.evidence(root).is_empty():return false
    var nose:=root.get_node_or_null("Airframe/NoseCap") as MeshInstance3D
    var hull:=root.get_node_or_null("Airframe/Fuselage") as MeshInstance3D
    if nose==null or hull==null or nose.mesh==null or hull.mesh==null or nose.transform!=Transform3D.IDENTITY or hull.transform!=Transform3D.IDENTITY:return false
    var mat:=nose.material_override as StandardMaterial3D
    if mat==null or not mat.uv1_triplanar or mat.normal_enabled or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:return false
    var result:=_geometry(nose.mesh,hull.mesh)
    if result.is_empty():return false
    var candidate:Mesh=result["mesh"]
    var support:=Profile._support_proof(root,nose,candidate)
    var radial:Dictionary=result["radial"]
    if support.is_empty() or radial.is_empty() or support["support_error"]>0.00001 or support["query_error"]>0.0002 or support["minimum_seat"]<0.003 or support["minimum_raise"]<0.015:
        print("A08 SEAM: preflight support ",support," radial ",radial)
        return false
    var proof:Dictionary={"triangles_added":result["delta"],"preserved_triangles":result["preserved"],"preserved_vertices":result["preserved_vertices"],"preserved_normal_error":result["preserved_normal_error"],"preserved_normals_changed":result["preserved_normals_changed"],"radial":radial,"support":support,"mesh_delta":0,"material_delta":0}
    root.set_meta(BANK,{"original":nose.mesh,"candidate":candidate,"material":mat,"proof":proof})
    nose.mesh=candidate
    return true

static func restore(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta(BANK):return false
    var bank:Dictionary=root.get_meta(BANK)
    var nose:=root.get_node_or_null("Airframe/NoseCap") as MeshInstance3D
    if nose==null or nose.mesh!=bank.get("candidate") or nose.material_override!=bank.get("material") or not root.has_meta(Profile.BANK):return false
    nose.mesh=bank["original"]
    root.remove_meta(BANK)
    return not Profile.evidence(root).is_empty()

static func evidence(root:Node3D)->Dictionary:
    if not is_instance_valid(root) or not root.has_meta(BANK):return {}
    var bank:Dictionary=root.get_meta(BANK)
    var nose:=root.get_node_or_null("Airframe/NoseCap") as MeshInstance3D
    if nose==null or nose.mesh!=bank.get("candidate"):return {}
    return bank["proof"].duplicate(true)
