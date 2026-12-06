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
    if role=="line" and not bool(model.get_meta("tarvoka_infantry_sculpt_finish_v2",false)):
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
    for side in [-1,1]:
        var part: MeshInstance3D=model.find_child(prefix+"_%d"%side,true,false) as MeshInstance3D
        if not is_instance_valid(part) or not part.visible or part.mesh==null or part.mesh.get_surface_count()!=1:
            return {}
        var row: Dictionary=_part_transform(model,part)
        if row.is_empty():
            return {}
        var transform: Transform3D=row["transform"]
        var faces: PackedVector3Array=part.mesh.get_faces()
        if faces.is_empty() or faces.size()>MAX_FACE_VERTICES:
            return {}
        var foot_min: float=INF
        var count: int=0
        var unique: Dictionary={}
        for vertex in faces:
            if unique.has(vertex):
                continue
            unique[vertex]=true
            var p: Vector3=transform*vertex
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
        feet.append({"side":side,"minimum_clearance":foot_min,"vertices":count})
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
