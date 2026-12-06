extends RefCounted
class_name TarvokaInfantryGroundContact

# Candidate visual-only rest placement. No change to rigs, geometry,
# gameplay occupancy, movement, physics or terrain. Sample actual sole
# vertices against the same public triangulated surface as the map.
const MAX_CORRECTION: float=0.65
const CONTACT_GAP: float=0.012
const MAX_FACE_VERTICES: int=12000

static func _sole_prefix(model: Node3D)->String:
    if not is_instance_valid(model) or model.is_queued_for_deletion() or not bool(model.get_meta("tarvoka_infantry_family_v1",false)) or int(model.get_meta("tarvoka_infantry_lod",0))!=8:
        return ""
    var role: String=str(model.get_meta("tarvoka_infantry_role",""))
    if role=="line":
        if bool(model.get_meta("tarvoka_infantry_sculpt_finish_v2",false)):
            return "V2_Suela" if not bool(model.get_meta("tarvoka_infantry_v2_hero",true)) else ""
        return "Bota"
    if role=="infantry_engineer" and bool(model.get_meta("tarvoka_engineer_outer_armor_v17",false)) and bool(model.get_meta("tarvoka_engineer_v17_visible",false)) and not bool(model.get_meta("tarvoka_engineer_v17_hero",true)):
        return "V2_Suela"
    return ""

static func _part_transform(model: Node3D,part: MeshInstance3D)->Dictionary:
    var transform: Transform3D=part.transform
    var cursor: Node=part.get_parent()
    while cursor!=model:
        if not cursor is Node3D or not (cursor as Node3D).visible:
            return {}
        transform=(cursor as Node3D).transform*transform
        cursor=cursor.get_parent()
    return {"transform":model.transform*transform}

# Exact extrema of a sole triangle against the public four-triangle fan
# can also occur where its projected edges cross the radial boundaries,
# or at the terrain center inside the projected sole triangle.
static func _fan_points(a: Vector3,b: Vector3,c: Vector3,origin: Vector3,half_cell: float)->PackedVector3Array:
    var vertices: Array[Vector3]=[a,b,c]
    var projected: Array[Vector2]=[]
    for v in vertices:
        projected.append(Vector2(v.x-origin.x,v.z-origin.z))
    var corners: Array[Vector2]=[Vector2(-half_cell,-half_cell),Vector2(half_cell,-half_cell),Vector2(half_cell,half_cell),Vector2(-half_cell,half_cell)]
    var points:=PackedVector3Array()
    for i in range(3):
        var j: int=(i+1)%3
        var edge: Vector2=projected[j]-projected[i]
        var length: float=edge.length_squared()
        if length<=0.0000000001:
            continue
        for corner in corners:
            var hit: Variant=Geometry2D.segment_intersects_segment(projected[i],projected[j],Vector2.ZERO,corner)
            if hit is Vector2:
                var t: float=clampf(((hit as Vector2)-projected[i]).dot(edge)/length,0.0,1.0)
                points.append(vertices[i].lerp(vertices[j],t))
    var ab: Vector2=projected[1]-projected[0]
    var ac: Vector2=projected[2]-projected[0]
    var determinant: float=ab.cross(ac)
    if absf(determinant)>0.0000000001:
        var v: float=(-projected[0]).cross(ac)/determinant
        var w: float=ab.cross(-projected[0])/determinant
        if v>=-0.000001 and w>=-0.000001 and v+w<=1.000001:
            points.append(Vector3(origin.x,a.y+(b.y-a.y)*v+(c.y-a.y)*w,origin.z))
    return points

# The model's parent coordinates are the battle scene's local world
# coordinates. The supplied sampler receives offsets within this cell.
# Fail closed if either sole is missing, hidden, or out of its tile.
static func measure(model: Node3D,cell_origin: Vector3,half_cell: float,sample_height: Callable)->Dictionary:
    var prefix: String=_sole_prefix(model)
    if prefix.is_empty() or half_cell<=0.0 or not is_finite(half_cell) or not cell_origin.is_finite() or not sample_height.is_valid():
        return {}
    var minimum: float=INF
    var feet: Array[Dictionary]=[]
    var samples: Dictionary={}
    var center: Variant=sample_height.call(0.0,0.0)
    if not (center is float or center is int) or not is_finite(float(center)):
        return {}
    samples[Vector2.ZERO]=float(center)
    var sloped: bool=false
    for corner in [Vector2(-half_cell,-half_cell),Vector2(half_cell,-half_cell),Vector2(half_cell,half_cell),Vector2(-half_cell,half_cell)]:
        var h: Variant=sample_height.call(corner.x,corner.y)
        if not (h is float or h is int) or not is_finite(float(h)):
            return {}
        samples[corner]=float(h)
        sloped=sloped or not is_equal_approx(float(h),float(center))
    for side in [-1,1]:
        var part: MeshInstance3D=model.find_child(prefix+"_%d"%side,true,false) as MeshInstance3D
        if not is_instance_valid(part) or not part.visible or part.mesh==null or part.mesh.get_surface_count()!=1:
            return {}
        var row: Dictionary=_part_transform(model,part)
        if row.is_empty():
            return {}
        var transform: Transform3D=row["transform"]
        var faces: PackedVector3Array=part.mesh.get_faces()
        if faces.is_empty() or faces.size()>MAX_FACE_VERTICES or faces.size()%3!=0:
            return {}
        var foot_min: float=INF
        var count: int=0
        var unique: Dictionary={}
        for vertex in faces:
            unique[transform*vertex]=true
        var mesh_vertices: int=unique.size()
        if sloped:
            for i in range(0,faces.size(),3):
                for point in _fan_points(transform*faces[i],transform*faces[i+1],transform*faces[i+2],cell_origin,half_cell):
                    unique[point]=true
        for point in unique:
            var p: Vector3=point
            var offset:=Vector2(p.x-cell_origin.x,p.z-cell_origin.z)
            if not p.is_finite() or absf(offset.x)>half_cell or absf(offset.y)>half_cell:
                return {}
            if not samples.has(offset):
                var height: Variant=sample_height.call(offset.x,offset.y)
                if not (height is float or height is int) or not is_finite(float(height)):
                    return {}
                samples[offset]=float(height)
            foot_min=minf(foot_min,p.y-float(samples[offset]))
            count+=1
        if count<=0 or not is_finite(foot_min):
            return {}
        feet.append({"side":side,"minimum_clearance":foot_min,"vertices":mesh_vertices,"fan_samples":count-mesh_vertices})
        minimum=minf(minimum,foot_min)
    if not is_finite(minimum):
        return {}
    return {"minimum_clearance":minimum,"feet":feet,"terrain_samples":samples.size()}

static func align_rest(model: Node3D,cell_origin: Vector3,half_cell: float,sample_height: Callable)->Dictionary:
    var before: Dictionary=measure(model,cell_origin,half_cell,sample_height)
    if before.is_empty():
        return {}
    var correction: float=CONTACT_GAP-float(before["minimum_clearance"])
    if not is_finite(correction) or absf(correction)>MAX_CORRECTION:
        return {}
    var old_position: Vector3=model.position
    model.position.y+=correction
    # Recheck actual transformed vertices before accepting. Restore the
    # exact original position if the terrain or model is not stable.
    var after: Dictionary=measure(model,cell_origin,half_cell,sample_height)
    if after.is_empty() or absf(float(after["minimum_clearance"])-CONTACT_GAP)>0.001:
        model.position=old_position
        return {}
    return {"correction":correction,"before":before,"after":after}
