extends RefCounted
## Isolated inspection experiment, NOT a new Studio mode or a tactical model.
## Replace only the forward cap; clip the original mesh so the service-panel
## supports, aft triangles, material and all animation nodes are preserved.
const Stack=preload("res://scripts/ui/A08VentralDetailStack.gd")
const Finish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
const BANK:String="a08_forward_profile_prototype_bank"
const CUT:float=-1.60
const MAX_EXTRA_TRIANGLES:int=448
const PROFILE:Array[Vector3]=[
    Vector3(-1.846,0.024,0.020),
    Vector3(-1.832,0.049,0.039),
    Vector3(-1.807,0.076,0.058),
    Vector3(-1.780,0.096,0.076),
    Vector3(-1.754,0.107,0.087),
    Vector3(-1.670,0.158,0.116)]

static func _key(p:Vector3)->String:
    return "%d,%d,%d"%[roundi(p.x*1000000),roundi(p.y*1000000),roundi(p.z*1000000)]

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

static func _vertex(st:SurfaceTool,v:Dictionary)->void:
    st.set_normal(v["n"])
    st.add_vertex(v["p"])

static func _triangle(st:SurfaceTool,a:Dictionary,b:Dictionary,c:Dictionary,outward:Vector3=Vector3.ZERO)->void:
    var pa:Vector3=a["p"]
    var pb:Vector3=b["p"]
    var pc:Vector3=c["p"]
    _vertex(st,a)
    # Preserve the clipped source winding; generated surfaces use Godot's
    # clockwise exterior winding. Never reverse the original aft triangles.
    if outward!=Vector3.ZERO and (pb-pa).cross(pc-pa).dot(outward)>0:
        _vertex(st,c)
        _vertex(st,b)
    else:
        _vertex(st,b)
        _vertex(st,c)

static func _angle_less(a:Dictionary,b:Dictionary)->bool:
    var p:Vector3=a["p"]
    var q:Vector3=b["p"]
    return atan2(p.y,p.x)<atan2(q.y,q.x)

# Surface arrays are the render authority. TriangleMesh may both reorder
# and snap its collision-query vertices; check correspondence explicitly
# with a tight absolute bound, never use collision positions to sculpt.
static func _same_triangles(a:PackedVector3Array,b:PackedVector3Array)->bool:
    if a.size()!=b.size() or a.size()%3!=0:return false
    var exact:Dictionary={}
    var counts:Dictionary={}
    for p in a:
        if not p.is_finite():return false
        var key:String=_key(p)
        if exact.has(key) and exact[key]!=p:return false
        exact[key]=p
    var worst:float=0.0
    for pass_index in range(2):
        var stream:PackedVector3Array=a if pass_index==0 else b
        for i in range(0,stream.size(),3):
            var keys:Array[String]=[]
            for j in range(3):
                var p:Vector3=stream[i+j]
                if not p.is_finite():return false
                var key:String=_key(p)
                if pass_index==1:
                    var nearest:float=INF
                    var next_nearest:float=INF
                    var matched:String=""
                    for k in exact:
                        var v:Vector3=exact[k]
                        var d:float=p.distance_to(v)
                        if d<nearest:
                            next_nearest=nearest
                            nearest=d
                            matched=k
                        elif d<next_nearest:
                            next_nearest=d
                    if nearest>0.0002 or next_nearest<=0.0002:
                        print("A08 PROFILE collision correspondence rejection: ",nearest," second=",next_nearest)
                        return false
                    worst=maxf(worst,nearest)
                    key=matched
                keys.append(key)
            keys.sort()
            var signature:String="|".join(keys)
            var count:int=counts.get(signature,0)
            if pass_index==0:counts[signature]=count+1
            elif count<=0:
                print("A08 PROFILE collision triangle mismatch: ",signature)
                return false
            elif count==1:counts.erase(signature)
            else:counts[signature]=count-1
    print("A08 PROFILE collision/render correspondence max distance=",worst)
    return counts.is_empty()

static func _build(source:Mesh)->ArrayMesh:
    if not source is ArrayMesh or source.get_surface_count()!=1:return null
    var arrays:Array=source.surface_get_arrays(0)
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    if vertices.size()!=288 or normals.size()!=vertices.size() or not _same_triangles(vertices,source.get_faces()):
        print("A08 PROFILE source rejection: vertices=",vertices.size()," normals=",normals.size()," faces=",source.get_faces().size()," bounded_triangle_correspondence=",_same_triangles(vertices,source.get_faces()))
        return null
    var indices=arrays[Mesh.ARRAY_INDEX]
    if indices!=null and not indices.is_empty():
        print("A08 PROFILE unexpected indexed source")
        return null
    if not _closed(source):
        print("A08 PROFILE source topology rejection")
        return null
    if absf(source.get_aabb().position.z+1.754)>0.0001 or absf(source.get_aabb().end.z+1.40)>0.0001:
        print("A08 PROFILE source bounds rejection: ",source.get_aabb())
        return null
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var seam_map:Dictionary={}
    for offset in range(0,vertices.size(),3):
        var tri:Array[Dictionary]=[]
        for j in range(3):
            tri.append({"p":vertices[offset+j],"n":normals[offset+j]})
        var polygon:Array[Dictionary]=[]
        var previous:Dictionary=tri[2]
        for current in tri:
            var p:Vector3=previous["p"]
            var q:Vector3=current["p"]
            var inside:bool=q.z>=CUT
            if (p.z>=CUT)!=inside:
                var hit:=_intersection(previous,current)
                var key:String=_key(hit["p"])
                if seam_map.has(key):
                    hit=seam_map[key]
                else:
                    seam_map[key]=hit
                polygon.append(hit)
            if inside:polygon.append(current)
            previous=current
        for j in range(1,polygon.size()-1):
            _triangle(st,polygon[0],polygon[j],polygon[j+1])
    if seam_map.size()!=32:
        print("A08 PROFILE seam rejection: ",seam_map.size())
        return null
    var seam:Array[Dictionary]=[]
    for item in seam_map.values():seam.append(item)
    seam.sort_custom(_angle_less)
    var extent:=Vector2.ZERO
    for item in seam:
        var p:Vector3=item["p"]
        extent.x=maxf(extent.x,absf(p.x))
        extent.y=maxf(extent.y,absf(p.y))
    if extent.x<=0.0 or extent.y<=0.0:return null
    var rings:Array[PackedVector3Array]=[]
    for profile in PROFILE:
        var ring:=PackedVector3Array()
        for item in seam:
            var p:Vector3=item["p"]
            ring.append(Vector3(p.x/extent.x*profile.y,p.y/extent.y*profile.z,profile.x))
        rings.append(ring)
    var exact:=PackedVector3Array()
    for item in seam:exact.append(item["p"])
    rings.append(exact)
    var ring_vertices:Array=[]
    for i in range(rings.size()):
        var ring:PackedVector3Array=rings[i]
        var row:Array[Dictionary]=[]
        for j in range(ring.size()):
            if i==rings.size()-1:
                row.append(seam[j])
                continue
            var p:Vector3=ring[j]
            var angular:Vector3=ring[(j+1)%ring.size()]-ring[(j+ring.size()-1)%ring.size()]
            var previous_ring:PackedVector3Array=rings[maxi(0,i-1)]
            var next_ring:PackedVector3Array=rings[i+1]
            var axial:Vector3=next_ring[j]-previous_ring[j]
            var normal:Vector3=angular.cross(axial).normalized()
            if normal.dot(Vector3(p.x,p.y,0))<0:normal=-normal
            if not normal.is_finite() or normal.length_squared()<0.9:return null
            row.append({"p":p,"n":normal})
        ring_vertices.append(row)
    for i in range(ring_vertices.size()-1):
        var first:Array=ring_vertices[i]
        var second:Array=ring_vertices[i+1]
        for j in range(seam.size()):
            var k:int=(j+1)%seam.size()
            var p:Vector3=first[j]["p"]
            var q:Vector3=second[k]["p"]
            var outward:=Vector3(p.x+q.x,p.y+q.y,0)
            _triangle(st,first[j],first[k],second[k],outward)
            _triangle(st,first[j],second[k],second[j],outward)
    var tip:PackedVector3Array=rings[0]
    var center:Dictionary={"p":Vector3(0,0,PROFILE[0].x),"n":Vector3.FORWARD}
    for j in range(tip.size()):
        _triangle(st,center,{"p":tip[j],"n":Vector3.FORWARD},{"p":tip[(j+1)%tip.size()],"n":Vector3.FORWARD},Vector3.FORWARD)
    var result: ArrayMesh=st.commit()
    if result==null or not _closed(result):
        print("A08 PROFILE topology rejection")
        return null
    var delta:int=int((result.get_faces().size()-source.get_faces().size())/3.0)
    if delta<=0 or delta>MAX_EXTRA_TRIANGLES:
        print("A08 PROFILE budget rejection: ",delta)
        return null
    return result

static func _closed(mesh:Mesh)->bool:
    var faces:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    var edges:Dictionary={}
    var volume:float=0.0
    for i in range(0,faces.size(),3):
        var a:Vector3=faces[i]
        var b:Vector3=faces[i+1]
        var c:Vector3=faces[i+2]
        if (b-a).cross(c-a).length_squared()<0.000000000001:return false
        volume+=a.dot(b.cross(c))/6.0
        for pair in [[a,b],[b,c],[c,a]]:
            var u:String=_key(pair[0])
            var v:String=_key(pair[1])
            var key:String=u+"|"+v if u<v else v+"|"+u
            var count:Vector2i=edges.get(key,Vector2i.ZERO)
            edges[key]=count+Vector2i(1,1 if u<v else -1)
    for count in edges.values():
        if count!=Vector2i(2,0):return false
    return volume< -0.000001

static func _radius(faces:PackedVector3Array,z:float,angle:float)->float:
    var direction:=Vector3(cos(angle),sin(angle),0)
    var result:float=-INF
    for i in range(0,faces.size(),3):
        var center:=Vector3(0,0,z)
        var hit:Variant=Geometry3D.ray_intersects_triangle(center+direction,-direction,faces[i],faces[i+1],faces[i+2])
        if hit is Vector3 and hit.is_finite():result=maxf(result,(hit-center).dot(direction))
    return result

static func _clearance(candidate:Mesh,hull:Mesh)->float:
    var nose:PackedVector3Array=candidate.get_faces()
    var skin:PackedVector3Array=hull.get_faces()
    var clearance:float=INF
    for z in [-1.747,-1.73,-1.70,-1.66,-1.62,-1.601]:
        for i in range(16):
            var angle:float=TAU*(float(i)+0.5)/16.0
            var a:float=_radius(nose,z,angle)
            var b:float=_radius(skin,z,angle)
            if not is_finite(a) or not is_finite(b):return -INF
            clearance=minf(clearance,a-b)
    return clearance

# Check the actual rendered surface at every service-panel vertex. Godot's
# TriangleMesh query cache snaps positions; separately bound that deviation
# and verify the panel still physically straddles the actual surface.
static func _render_surface_y(mesh:Mesh,x:float,z:float)->float:
    var faces:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    var y:float=-INF
    for i in range(0,faces.size(),3):
        var hit:Variant=Geometry3D.ray_intersects_triangle(Vector3(x,2,z),Vector3.DOWN,faces[i],faces[i+1],faces[i+2])
        if hit is Vector3 and hit.is_finite():y=maxf(y,hit.y)
    return y

static func _support_proof(root:Node3D,original:MeshInstance3D,candidate:Mesh)->Dictionary:
    var probe:=MeshInstance3D.new()
    probe.mesh=candidate
    probe.transform=original.transform
    var error:float=0.0
    var query_error:float=0.0
    var minimum_seat:float=INF
    var minimum_raise:float=INF
    var valid:bool=true
    var samples:int=0
    for side in [-1,1]:
        var panel:=root.get_node_or_null("Airframe/ReviewNoseService_%d"%side) as MeshInstance3D
        if panel==null or panel.mesh==null or panel.get_meta("a08_cockpit_support","")!="NoseCap" or panel.mesh.get_surface_count()!=1:
            valid=false
            break
        var vertices:PackedVector3Array=panel.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        var seated:int=0
        var raised:int=0
        for vertex in vertices:
            var p:Vector3=panel.transform*vertex
            var before:float=_render_surface_y(original.mesh,p.x,p.z)
            var after:float=_render_surface_y(candidate,p.x,p.z)
            var old_query:float=Finish.structural_surface_y(original,p.x,p.z,1.0)
            var new_query:float=Finish.structural_surface_y(probe,p.x,p.z,1.0)
            if p.z<CUT or not is_finite(before) or not is_finite(after) or not is_finite(old_query) or not is_finite(new_query):
                valid=false
                break
            error=maxf(error,absf(before-after))
            query_error=maxf(query_error,absf(old_query-new_query))
            query_error=maxf(query_error,absf(old_query-before))
            query_error=maxf(query_error,absf(new_query-after))
            var offset:float=p.y-after
            if offset<0:
                seated+=1
                minimum_seat=minf(minimum_seat,-offset)
            else:
                raised+=1
                minimum_raise=minf(minimum_raise,offset)
            samples+=1
        if seated==0 or raised==0:valid=false
    probe.free()
    if not valid or samples==0:return {}
    return {"support_error":error,"query_error":query_error,"minimum_seat":minimum_seat,"minimum_raise":minimum_raise,"support_samples":samples}

static func apply(root:Node3D)->bool:
    if not is_instance_valid(root) or root.has_meta(BANK) or root.get_meta("a08_lod",0)!=13 or root.get_meta("a08_damage",-1)!=0 or Stack.level(root)!=6:return false
    var nose:=root.get_node_or_null("Airframe/NoseCap") as MeshInstance3D
    var hull:=root.get_node_or_null("Airframe/Fuselage") as MeshInstance3D
    if nose==null or hull==null or nose.mesh==null or hull.mesh==null or nose.transform!=Transform3D.IDENTITY or hull.transform!=Transform3D.IDENTITY:
        print("A08 PROFILE support identity rejection")
        return false
    var mat:=nose.material_override as StandardMaterial3D
    if mat==null or not mat.uv1_triplanar or mat.normal_enabled or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
        if mat!=null:print("A08 PROFILE material rejection: triplanar=",mat.uv1_triplanar," normal=",mat.normal_enabled," opacity=",mat.transparency)
        return false
    var candidate:=_build(nose.mesh)
    if candidate==null:return false
    var support:Dictionary=_support_proof(root,nose,candidate)
    var clearance:float=_clearance(candidate,hull.mesh)
    if support.is_empty() or support["support_error"]>0.00001 or support["query_error"]>0.0002 or support["minimum_seat"]<0.003 or support["minimum_raise"]<0.015 or not is_finite(clearance) or clearance<0.001:
        print("A08 PROFILE support rejection: ",support," clearance=",clearance)
        return false
    var old:Mesh=nose.mesh
    root.set_meta(BANK,{"original":old,"candidate":candidate,"material":mat,"support":support,"clearance":clearance,"delta":int((candidate.get_faces().size()-old.get_faces().size())/3.0)})
    nose.mesh=candidate
    return true

static func restore(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta(BANK):return false
    var bank:Dictionary=root.get_meta(BANK)
    var nose:=root.get_node_or_null("Airframe/NoseCap") as MeshInstance3D
    var original:=bank.get("original") as Mesh
    if nose==null or original==null or nose.mesh!=bank.get("candidate") or nose.material_override!=bank.get("material"):return false
    nose.mesh=original
    root.remove_meta(BANK)
    return true

static func evidence(root:Node3D)->Dictionary:
    if not is_instance_valid(root) or not root.has_meta(BANK):return {}
    var bank:Dictionary=root.get_meta(BANK)
    var nose:=root.get_node_or_null("Airframe/NoseCap") as MeshInstance3D
    if nose==null or nose.mesh!=bank.get("candidate"):return {}
    var proof:Dictionary=bank["support"].duplicate()
    proof.merge({"triangles_added":bank["delta"],"minimum_sampled_clearance":bank["clearance"],"opaque":true,"mesh_delta":0,"material_delta":0})
    return proof
