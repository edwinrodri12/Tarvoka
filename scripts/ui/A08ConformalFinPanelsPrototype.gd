extends RefCounted
## Reversible LOD13 inspection prototype. Replaces two original FinStripe
## resources with closed, conformal two-sided panels; no new nodes/materials.
const Stack=preload("res://scripts/ui/A08VentralDetailStack.gd")
const BANK:String="a08_conformal_fin_panel_bank"
const INSET:float=0.004
const RAISE:float=0.008
const EPS:float=0.000001
const OUTLINE:Array[Vector2]=[
    Vector2(0.10,0.27),Vector2(0.28,0.27),Vector2(0.35,0.31),
    Vector2(0.33,0.365),Vector2(0.18,0.39),Vector2(0.11,0.34)]
const MAX_EXTRA_TRIANGLES:int=256

static func _uv(p:Vector3)->Vector2:
    return Vector2(p.z,p.y)

static func _key(p:Vector3)->String:
    return "%d,%d,%d"%[roundi(p.x*1000000),roundi(p.y*1000000),roundi(p.z*1000000)]

static func _area(poly:PackedVector3Array)->float:
    var area:float=0.0
    for i in range(poly.size()):
        area+=_uv(poly[i]).cross(_uv(poly[(i+1)%poly.size()]))
    return area*0.5

static func _outline_area()->float:
    var total:float=0.0
    for i in range(OUTLINE.size()):
        total+=OUTLINE[i].cross(OUTLINE[(i+1)%OUTLINE.size()])
    return absf(total)*0.5

static func _clip(poly:PackedVector3Array,a:Vector2,b:Vector2)->PackedVector3Array:
    var out:=PackedVector3Array()
    if poly.is_empty():return out
    var edge:Vector2=b-a
    var previous:Vector3=poly[-1]
    var before:float=edge.cross(_uv(previous)-a)
    for current in poly:
        var after:float=edge.cross(_uv(current)-a)
        if (before>=0.0)!=(after>=0.0):
            var t:float=before/(before-after)
            out.append(previous.lerp(current,t))
        if after>=0.0:out.append(current)
        previous=current
        before=after
    var clean:=PackedVector3Array()
    for p in out:
        if clean.is_empty() or not p.is_equal_approx(clean[-1]):clean.append(p)
    if clean.size()>1 and clean[0].is_equal_approx(clean[-1]):clean.remove_at(clean.size()-1)
    return clean

static func _surface_x(faces:PackedVector3Array,y:float,z:float,side:float)->float:
    var value:float=-INF
    for i in range(0,faces.size(),3):
        var hit:Variant=Geometry3D.ray_intersects_triangle(Vector3(side,y,z),Vector3(-side,0,0),faces[i],faces[i+1],faces[i+2])
        if hit is Vector3 and hit.is_finite():value=maxf(value,hit.x*side)
    return value*side if is_finite(value) else -INF

static func _triangle(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,outward:Vector3)->void:
    st.add_vertex(a)
    if (b-a).cross(c-a).dot(outward)>0.0:
        st.add_vertex(c)
        st.add_vertex(b)
    else:
        st.add_vertex(b)
        st.add_vertex(c)

static func _edge(edges:Dictionary,a:Vector3,b:Vector3)->void:
    var ka:String=_key(a)
    var kb:String=_key(b)
    var key:String=ka+"|"+kb if ka<kb else kb+"|"+ka
    if edges.has(key):
        var entry:Dictionary=edges[key]
        entry["count"]=int(entry["count"])+1
    else:edges[key]={"a":a,"b":b,"count":1}

static func _build_side(st:SurfaceTool,faces:PackedVector3Array,side:float,offset:Vector3)->Dictionary:
    var vertices:PackedVector3Array=PackedVector3Array()
    var edges:Dictionary={}
    var triangles:Array[PackedVector3Array]=[]
    var coverage:float=0.0
    for i in range(0,faces.size(),3):
        var a:Vector3=faces[i]
        var b:Vector3=faces[i+1]
        var c:Vector3=faces[i+2]
        var normal:Vector3=-(b-a).cross(c-a)
        if normal.x*side<=EPS:continue
        var poly:=PackedVector3Array([a,b,c])
        for j in range(OUTLINE.size()):
            poly=_clip(poly,OUTLINE[j],OUTLINE[(j+1)%OUTLINE.size()])
            if poly.size()<3:break
        if poly.size()<3 or absf(_area(poly))<EPS*EPS:continue
        # Adjacent clipped triangles can round to opposite quantization bins
        # even when they describe the same point. Weld only within one
        # microunit in actual 3D, then use those exact coordinates for edges.
        for j in range(poly.size()):
            var p:Vector3=poly[j]
            var match_index:int=-1
            for k in range(vertices.size()):
                if p.distance_squared_to(vertices[k])<=EPS*EPS:
                    match_index=k
                    break
            if match_index>=0:poly[j]=vertices[match_index]
            else:vertices.append(p)
        for j in range(1,poly.size()-1):
            var face:=PackedVector3Array([poly[0],poly[j],poly[j+1]])
            if absf(_area(face))<EPS*EPS:continue
            coverage+=absf(_area(face))
            triangles.append(face)
            _edge(edges,face[0],face[1])
            _edge(edges,face[1],face[2])
            _edge(edges,face[2],face[0])
    if triangles.is_empty() or absf(coverage-_outline_area())>0.000002:return {}
    var outer:=Vector3(side*RAISE,0,0)
    var inner:=Vector3(-side*INSET,0,0)
    var max_error:float=0.0
    var samples:int=0
    # The top and bottom reproduce the exact triangulated support, so
    # corners AND triangle interiors are checked against the real surface.
    for face in triangles:
        for bary in [Vector3(1,0,0),Vector3(0,1,0),Vector3(0,0,1),Vector3(0.5,0.5,0),Vector3(0,0.5,0.5),Vector3(0.5,0,0.5),Vector3(1.0/3,1.0/3,1.0/3)]:
            var p:Vector3=face[0]*bary.x+face[1]*bary.y+face[2]*bary.z
            var x:float=_surface_x(faces,p.y,p.z,side)
            if not is_finite(x):return {}
            max_error=maxf(max_error,absf(p.x-x))
            samples+=1
        _triangle(st,face[0]+outer-offset,face[1]+outer-offset,face[2]+outer-offset,Vector3(side,0,0))
        _triangle(st,face[0]+inner-offset,face[1]+inner-offset,face[2]+inner-offset,Vector3(-side,0,0))
    if max_error>0.00001:return {}
    var boundary:int=0
    var center:=Vector2.ZERO
    for p in OUTLINE:center+=p
    center/=float(OUTLINE.size())
    for item in edges.values():
        var count:int=item["count"]
        if count==2:continue
        if count!=1:return {}
        var a:Vector3=item["a"]
        var b:Vector3=item["b"]
        var middle:Vector2=(_uv(a)+_uv(b))*0.5-center
        var outward:=Vector3(0,middle.y,middle.x)
        _triangle(st,a+inner-offset,b+inner-offset,b+outer-offset,outward)
        _triangle(st,a+inner-offset,b+outer-offset,a+outer-offset,outward)
        boundary+=1
    return {"coverage":coverage,"samples":samples,"support_error":max_error,"boundary":boundary,"triangles":2*(triangles.size()+boundary)}

static func _closed(mesh:ArrayMesh)->bool:
    var faces:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    var edges:Dictionary={}
    var volume:float=0.0
    for i in range(0,faces.size(),3):
        var a:Vector3=faces[i]
        var b:Vector3=faces[i+1]
        var c:Vector3=faces[i+2]
        if (b-a).cross(c-a).length_squared()<0.0000000000000001:return false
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

static func _build(shell:MeshInstance3D,stripe:MeshInstance3D)->Dictionary:
    if shell.mesh==null or shell.mesh.get_surface_count()!=1 or shell.transform!=Transform3D.IDENTITY or stripe.mesh==null:return {}
    if stripe.transform.basis!=Basis.IDENTITY or not stripe.mesh is BoxMesh:return {}
    var arrays:Array=shell.mesh.surface_get_arrays(0)
    var faces:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    if faces.size()!=144:return {}
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(-1)
    var sides:Array[Dictionary]=[]
    for side in [-1.0,1.0]:
        var proof:Dictionary=_build_side(st,faces,side,stripe.position)
        if proof.is_empty():return {}
        sides.append(proof)
    st.generate_normals()
    var candidate:ArrayMesh=st.commit()
    if candidate==null or not _closed(candidate):return {}
    var total:int=int(candidate.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()/3.0)
    if total!=int(sides[0]["triangles"])+int(sides[1]["triangles"]):return {}
    return {"candidate":candidate,"sides":sides,"triangles":total,"delta":total-int(stripe.mesh.get_faces().size()/3.0)}

static func apply(root:Node3D)->bool:
    if not is_instance_valid(root) or root.has_meta(BANK) or root.get_meta("a08_lod",0)!=13 or root.get_meta("a08_damage",-1)!=0 or Stack.level(root)!=6:return false
    var entries:Array[Dictionary]=[]
    var delta:int=0
    for side in [-1,1]:
        var shell:=root.get_node_or_null("Airframe/Fin_%d/FinShell"%side) as MeshInstance3D
        var stripe:=root.get_node_or_null("Airframe/Fin_%d/FinStripe"%side) as MeshInstance3D
        if shell==null or stripe==null or not stripe.material_override is StandardMaterial3D:return false
        var material:=stripe.material_override as StandardMaterial3D
        if material.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:return false
        var entry:=_build(shell,stripe)
        if entry.is_empty():
            print("A08 FIN: geometry preflight rejected side ",side)
            return false
        entry.merge({"path":root.get_path_to(stripe),"original":stripe.mesh,"material":material})
        delta+=int(entry["delta"])
        entries.append(entry)
    if delta<=0 or delta>MAX_EXTRA_TRIANGLES:return false
    for entry in entries:
        var stripe:=root.get_node(entry["path"]) as MeshInstance3D
        stripe.mesh=entry["candidate"]
    root.set_meta(BANK,entries)
    return true

static func restore(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta(BANK):return false
    var entries:Array=root.get_meta(BANK)
    if entries.size()!=2:return false
    for entry in entries:
        var stripe:=root.get_node_or_null(entry["path"]) as MeshInstance3D
        if stripe==null or stripe.mesh!=entry["candidate"] or stripe.material_override!=entry["material"]:return false
    for entry in entries:
        var stripe:=root.get_node(entry["path"]) as MeshInstance3D
        stripe.mesh=entry["original"]
    root.remove_meta(BANK)
    return true

static func evidence(root:Node3D)->Dictionary:
    if not is_instance_valid(root) or not root.has_meta(BANK):return {}
    var entries:Array=root.get_meta(BANK)
    var delta:int=0
    var panels:Array[Dictionary]=[]
    for entry in entries:
        var stripe:=root.get_node_or_null(entry["path"]) as MeshInstance3D
        if stripe==null or stripe.mesh!=entry["candidate"]:return {}
        delta+=int(entry["delta"])
        panels.append({"path":str(entry["path"]),"sides":entry["sides"],"triangles":entry["triangles"]})
    return {"triangles_added":delta,"mesh_delta":0,"material_delta":0,"panels":panels,"inset":INSET,"raise":RAISE}
