extends RefCounted
class_name TarvokaEngineerLod8IndexReview

# Lossless candidate only. No call from the production game or Studio.
# Restrict to single-surface, unindexed, procedural vertex/normal/tangent arrays.
# Reject every unsupported channel instead of silently dropping attributes.
const V17=preload("res://scripts/ui/InfantryEngineerOuterArmorV17.gd")

static func indexed(source: ArrayMesh, diagnostic: Dictionary={})->ArrayMesh:
    diagnostic["reason"]="surface_constraints"
    if source==null or not source.resource_path.is_empty() or source.get_surface_count()!=1 or source.get_blend_shape_count()!=0 or source.shadow_mesh!=null or source.custom_aabb!=AABB():
        return null
    if source.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES or source.surface_get_array_index_len(0)>0:
        return null
    diagnostic["reason"]="array_constraints"
    var arrays: Array=source.surface_get_arrays(0)
    if arrays.size()!=Mesh.ARRAY_MAX:
        return null
    for slot in range(Mesh.ARRAY_MAX):
        if slot not in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT] and arrays[slot]!=null:
            if arrays[slot].size()!=0:
                diagnostic["reason"]="unsupported_channel_%d"%slot
                return null
    if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or not arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array:
        return null
    var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    if vertices.size()<6 or vertices.size()%3!=0 or vertices.size()!=normals.size():
        return null
    # Godot 4.3 automatically adds tangents when normals are present.
    if not arrays[Mesh.ARRAY_TANGENT] is PackedFloat32Array:
        return null
    var tangents: PackedFloat32Array=arrays[Mesh.ARRAY_TANGENT]
    if tangents.size()!=vertices.size()*4:
        return null
    var unique_tangents:=PackedFloat32Array()
    var unique_vertices:=PackedVector3Array()
    var unique_normals:=PackedVector3Array()
    var indices:=PackedInt32Array()
    var keys: Dictionary={}
    for i in range(vertices.size()):
        # Exact position AND normal: never weld a hard edge or smooth seam.
        var key: String=Marshalls.raw_to_base64(var_to_bytes([vertices[i],normals[i],tangents[i*4],tangents[i*4+1],tangents[i*4+2],tangents[i*4+3]]))
        if not keys.has(key):
            keys[key]=unique_vertices.size()
            unique_vertices.append(vertices[i])
            unique_normals.append(normals[i])
            for k in range(4):
                unique_tangents.append(tangents[i*4+k])
        indices.append(int(keys[key]))
    # Compare decoded CPU array payload, not GPU buffer allocation or FPS.
    diagnostic["reason"]="no_saving"
    if unique_vertices.size()*40+indices.size()*4>=vertices.size()*40:
        return null
    var result_arrays: Array=[]
    result_arrays.resize(Mesh.ARRAY_MAX)
    result_arrays[Mesh.ARRAY_VERTEX]=unique_vertices
    result_arrays[Mesh.ARRAY_NORMAL]=unique_normals
    result_arrays[Mesh.ARRAY_TANGENT]=unique_tangents
    result_arrays[Mesh.ARRAY_INDEX]=indices
    var result:=ArrayMesh.new()
    result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,result_arrays)
    diagnostic["reason"]="face_or_bounds_changed"
    if result.get_surface_count()!=1 or result.get_faces()!=source.get_faces() or result.get_aabb()!=source.get_aabb():
        return null
    # Verify what Godot actually stores after re-encoding, not just inputs.
    var actual: Array=result.surface_get_arrays(0)
    var positions: PackedVector3Array=actual[Mesh.ARRAY_VERTEX]
    var actual_normals: PackedVector3Array=actual[Mesh.ARRAY_NORMAL]
    var actual_indices: PackedInt32Array=actual[Mesh.ARRAY_INDEX]
    var actual_tangents: PackedFloat32Array=actual[Mesh.ARRAY_TANGENT]
    diagnostic["reason"]="decoded_attribute_changed"
    if actual_tangents.size()!=positions.size()*4:
        return null
    if actual_indices.size()!=vertices.size() or actual_normals.size()!=positions.size():
        return null
    for i in range(vertices.size()):
        var index: int=actual_indices[i]
        if index<0 or index>=positions.size() or positions[index]!=vertices[i] or actual_normals[index]!=normals[i]:
            return null
        for k in range(4):
            if actual_tangents[index*4+k]!=tangents[i*4+k]:
                return null
    result.surface_set_material(0,source.surface_get_material(0))
    result.surface_set_name(0,source.surface_get_name(0))
    diagnostic["reason"]="accepted"
    return result

static func payload(mesh: ArrayMesh)->int:
    return mesh.surface_get_array_len(0)*40+maxi(0,mesh.surface_get_array_index_len(0))*4

static func prepare(model: Node3D)->Dictionary:
    if not V17.has_model(model) or bool(model.get_meta("tarvoka_engineer_v17_hero",true)) or not bool(model.get_meta("tarvoka_engineer_v17_visible",false)):
        return {}
    var entries: Array[Dictionary]=[]
    var cache: Dictionary={}
    var before_bytes: int=0
    var after_bytes: int=0
    var before_vertices: int=0
    var after_vertices: int=0
    var accepted: int=0
    var reasons: Dictionary={}
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        if not part.is_visible_in_tree() or not part.mesh is ArrayMesh:
            continue
        var source: ArrayMesh=part.mesh as ArrayMesh
        var id: int=source.get_instance_id()
        if not cache.has(id):
            var diagnostic: Dictionary={}
            var reduced: ArrayMesh=indexed(source,diagnostic)
            var reason: String=diagnostic.get("reason","unknown")
            reasons[reason]=int(reasons.get(reason,0))+1
            cache[id]=reduced
            if reduced!=null:
                accepted+=1
                before_bytes+=payload(source)
                after_bytes+=payload(reduced)
                before_vertices+=source.surface_get_array_len(0)
                after_vertices+=reduced.surface_get_array_len(0)
        var replacement: ArrayMesh=cache[id] as ArrayMesh
        if replacement!=null:
            entries.append({"part":part,"before":source,"after":replacement})
    return {"entries":entries,"unique_resources":accepted,"before_bytes":before_bytes,
        "after_bytes":after_bytes,"before_vertices":before_vertices,"after_vertices":after_vertices,"reasons":reasons}

static func switch(plan: Dictionary,candidate: bool)->bool:
    var entries: Array=plan.get("entries",[])
    if entries.is_empty():
        return false
    var source_key: String="before" if candidate else "after"
    var target_key: String="after" if candidate else "before"
    for entry in entries:
        var part: MeshInstance3D=entry.get("part") as MeshInstance3D
        if not is_instance_valid(part) or part.mesh!=entry.get(source_key) or not entry.get(target_key) is ArrayMesh:
            return false
    for entry in entries:
        (entry["part"] as MeshInstance3D).mesh=entry[target_key] as Mesh
    return true
