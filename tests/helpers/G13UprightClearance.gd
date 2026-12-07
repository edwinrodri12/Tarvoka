extends RefCounted
# Extracted from #1384 real-profile diagnostic (blob 22766a6f60746610ac3cd1d3dc4fca8e8abfe0f3).
# The maximum of radial norm + linear radius on a clipped triangle is
# attained at a clipped polygon vertex. This conservative horizontal
# clearance bound covers continuous yaw of rigid direct turret parts
# and the upright mast, NOT animated guns or full hull collision.
const Deck=preload("res://scripts/ui/G13RadarDeckMountV28.gd")
static func _clip(points:Array[Vector3],limit:float,above:bool)->Array[Vector3]:
    var out:Array[Vector3]=[]
    if points.is_empty():
        return out
    var prev:Vector3=points[-1]
    var was_inside:bool=prev.y>=limit if above else prev.y<=limit
    for point in points:
        var inside:bool=point.y>=limit if above else point.y<=limit
        if inside!=was_inside:
            var t:float=(limit-prev.y)/(point.y-prev.y)
            out.append(prev.lerp(point,t))
        if inside:
            out.append(point)
        prev=point
        was_inside=inside
    return out


static func _profile_witness(mesh:Mesh,pose:Transform3D,rings:Array[Vector2])->Dictionary:
    var best:float=-1.0
    var result:Dictionary={}
    if mesh==null:
        return result
    var faces:PackedVector3Array=mesh.get_faces()
    for i in range(0,faces.size(),3):
        if i+2>=faces.size():
            return {}
        var triangle:Array[Vector3]=[pose*faces[i],pose*faces[i+1],pose*faces[i+2]]
        var ymin:float=minf(triangle[0].y,minf(triangle[1].y,triangle[2].y))
        var ymax:float=maxf(triangle[0].y,maxf(triangle[1].y,triangle[2].y))
        for ring in range(rings.size()-1):
            var lower:Vector2=rings[ring]
            var upper:Vector2=rings[ring+1]
            if ymin>upper.x or ymax<lower.x:
                continue
            var clipped:Array[Vector3]=_clip(_clip(triangle,lower.x,true),upper.x,false)
            for point in clipped:
                var radius:float=lerpf(lower.y,upper.y,clampf((point.y-lower.x)/(upper.x-lower.x),0.0,1.0))
                var radial:float=Vector2(point.x,point.z).length()
                var extent:float=radial+radius
                if extent>best:
                    best=extent
                    result={"sum":extent,"radial":radial,"mast_radius":radius,
                        "vertex":[point.x,point.y,point.z],"ring_interval":ring}
    return result

static func _profile_bound(turret:Node3D,radar:Node3D,mast:MeshInstance3D)->Dictionary:
    # Read the radii from the actual rendered ArrayMesh, never from a
    # presumed profile. No mutation of any resource or transform.
    if not mast.mesh is ArrayMesh or not mast.scale.is_equal_approx(Vector3.ONE) or not mast.rotation.is_zero_approx():
        return {}
    var rings_by_y:Dictionary={}
    for point in mast.mesh.get_faces():
        var y:float=point.y
        var radius:float=Vector2(point.x,point.z).length()
        rings_by_y[y]=maxf(float(rings_by_y.get(y,0.0)),radius)
    var keys:Array=rings_by_y.keys()
    keys.sort()
    var rings:Array[Vector2]=[]
    var y_offset:float=radar.position.y+mast.position.y-turret.position.y
    for y in keys:
        rings.append(Vector2(float(y)+y_offset,float(rings_by_y[y])))
    if rings.size()!=4:
        return {}
    var best:Dictionary={}
    var parts:=0
    for child in turret.get_children():
        if not child is GeometryInstance3D or not child.visible:
            continue
        var witnesses:Array[Dictionary]=[]
        if child is MeshInstance3D:
            witnesses.append(_profile_witness(child.mesh,child.transform,rings))
        elif child is MultiMeshInstance3D:
            var mm:MultiMesh=child.multimesh
            if mm==null:
                continue
            for index in range(mm.instance_count):
                var w:Dictionary=_profile_witness(mm.mesh,child.transform*mm.get_instance_transform(index),rings)
                if not w.is_empty():
                    w["instance"]=index
                witnesses.append(w)
        var found:bool=false
        for w in witnesses:
            if w.is_empty():
                continue
            found=true
            if best.is_empty() or float(w["sum"])>float(best["sum"]):
                best=w
                best["part"]=str(child.name)
        if found:
            parts+=1
    if best.is_empty():
        return {}
    var axis:Vector3=radar.position-turret.position
    var distance:float=Vector2(axis.x,axis.z).length()
    best["clearance_lower_bound"]=distance-float(best["sum"])
    best["axis_distance"]=distance
    best["parts"]=parts
    best["required_clearance"]=Deck.MIN_TURRET_CLEARANCE
    best["additional_axis_distance_needed"]=maxf(0.0,Deck.MIN_TURRET_CLEARANCE-float(best["clearance_lower_bound"]))
    return best


static func measure(turret:Node3D,radar:Node3D,mast:MeshInstance3D)->Dictionary:
    if turret==null or radar==null or mast==null or mast.mesh==null or radar.get_parent()!=turret.get_parent() or mast.get_parent()!=radar:
        return {}
    if not turret.scale.is_equal_approx(Vector3.ONE) or not radar.scale.is_equal_approx(Vector3.ONE) or not mast.scale.is_equal_approx(Vector3.ONE):
        return {}
    if not is_zero_approx(radar.rotation.x) or not is_zero_approx(radar.rotation.z) or not is_zero_approx(turret.rotation.x) or not is_zero_approx(turret.rotation.z):
        return {}
    if not is_zero_approx(mast.position.x) or not is_zero_approx(mast.position.z):
        return {}
    return _profile_bound(turret,radar,mast)
