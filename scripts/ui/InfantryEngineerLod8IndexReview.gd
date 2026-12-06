extends RefCounted
class_name TarvokaEngineerLod8IndexReview

# Lossless candidate only. No call from the production game or Studio.
# Restrict to single-surface, unindexed, procedural vertex/normal/tangent arrays.
# Reject every unsupported channel instead of silently dropping attributes.
const V17=preload("res://scripts/ui/InfantryEngineerOuterArmorV17.gd")

# Godot 4.3 stores positions and octahedrally encoded normals/tangents
# in separate contiguous blocks of the same buffer. Re-encoding decoded
# attributes changed every real Engineer mesh in the preceding experiment.
# The version-pinned serialized ArrayMesh surface property lets us preserve
# the EXACT already encoded bytes. This remains QA-only until verified.
static func _surface(mesh: ArrayMesh)->Dictionary:
    if mesh==null or mesh.get_surface_count()!=1:
        return {}
    var raw: Variant=mesh.get("_surfaces")
    if not raw is Array or (raw as Array).size()!=1 or not raw[0] is Dictionary:
        return {}
    return raw[0]

static func indexed(source: ArrayMesh, diagnostic: Dictionary={})->ArrayMesh:
    diagnostic["reason"]="engine_version"
    var version: Dictionary=Engine.get_version_info()
    if int(version.get("major",0))!=4 or int(version.get("minor",0))!=3:
        return null
    diagnostic["reason"]="surface_constraints"
    if source==null or not source.resource_path.is_empty() or source.get_surface_count()!=1 or source.get_blend_shape_count()!=0 or source.shadow_mesh!=null or source.custom_aabb!=AABB():
        return null
    if source.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES or source.surface_get_array_index_len(0)>0:
        return null
    var raw: Dictionary=_surface(source)
    diagnostic["reason"]="raw_layout"
    if raw.is_empty() or not raw.get("vertex_data") is PackedByteArray:
        return null
    for key in ["attribute_data","skin_data","lods","bone_aabbs","blend_shapes","index_data","index_count","2d"]:
        if raw.has(key):
            return null
    var count: int=int(raw.get("vertex_count",0))
    var format: int=int(raw.get("format",0))
    var channels: int=Mesh.ARRAY_FORMAT_VERTEX|Mesh.ARRAY_FORMAT_NORMAL|Mesh.ARRAY_FORMAT_TANGENT
    if count<6 or count>65536 or count%3!=0 or count!=source.surface_get_array_len(0) or (format&((1<<Mesh.ARRAY_MAX)-1))!=channels:
        return null
    # Check the actual public layout queries before interpreting the
    # serialized bytes. Reject compressed/2D/other layouts completely.
    var vs: int=RenderingServer.mesh_surface_get_format_vertex_stride(format,count)
    var ns: int=RenderingServer.mesh_surface_get_format_normal_tangent_stride(format,count)
    if vs!=12 or ns!=8 or RenderingServer.mesh_surface_get_format_attribute_stride(format,count)!=0 or RenderingServer.mesh_surface_get_format_skin_stride(format,count)!=0:
        return null
    if RenderingServer.mesh_surface_get_format_offset(format,count,Mesh.ARRAY_VERTEX)!=0 or RenderingServer.mesh_surface_get_format_offset(format,count,Mesh.ARRAY_NORMAL)!=count*vs or RenderingServer.mesh_surface_get_format_offset(format,count,Mesh.ARRAY_TANGENT)!=count*vs+4:
        return null
    var buffer: PackedByteArray=raw["vertex_data"]
    if buffer.size()!=count*(vs+ns):
        return null
    var positions:=PackedByteArray()
    var shading:=PackedByteArray()
    var indices:=PackedByteArray()
    indices.resize(count*2)
    var keys: Dictionary={}
    for i in range(count):
        var p: PackedByteArray=buffer.slice(i*vs,(i+1)*vs)
        var n: PackedByteArray=buffer.slice(count*vs+i*ns,count*vs+(i+1)*ns)
        var key_bytes: PackedByteArray=p.duplicate()
        key_bytes.append_array(n)
        var key: String=Marshalls.raw_to_base64(key_bytes)
        if not keys.has(key):
            keys[key]=keys.size()
            positions.append_array(p)
            shading.append_array(n)
        indices.encode_u16(i*2,int(keys[key]))
    diagnostic["reason"]="no_saving"
    if positions.size()+shading.size()+indices.size()>=buffer.size():
        return null
    var reduced_buffer: PackedByteArray=positions.duplicate()
    reduced_buffer.append_array(shading)
    var row: Dictionary=raw.duplicate()
    row["format"]=format|Mesh.ARRAY_FORMAT_INDEX
    row["vertex_count"]=keys.size()
    row["vertex_data"]=reduced_buffer
    row["index_count"]=count
    row["index_data"]=indices
    var result:=ArrayMesh.new()
    result.set("_surfaces",[row])
    diagnostic["reason"]="raw_roundtrip_changed"
    var actual: Dictionary=_surface(result)
    if actual.get("vertex_data")!=reduced_buffer or actual.get("index_data")!=indices or int(actual.get("vertex_count",0))!=keys.size() or int(actual.get("index_count",0))!=count or int(actual.get("format",0))!=int(row["format"]):
        return null
    # Re-expand actual GPU-format bytes to the original ordered stream.
    var actual_bytes: PackedByteArray=actual["vertex_data"]
    var actual_index: PackedByteArray=actual["index_data"]
    for i in range(count):
        var ix: int=actual_index.decode_u16(i*2)
        if ix>=keys.size():
            return null
        if actual_bytes.slice(ix*vs,(ix+1)*vs)!=buffer.slice(i*vs,(i+1)*vs):
            return null
        if actual_bytes.slice(keys.size()*vs+ix*ns,keys.size()*vs+(ix+1)*ns)!=buffer.slice(count*vs+i*ns,count*vs+(i+1)*ns):
            return null
    diagnostic["reason"]="face_or_bounds_changed"
    if result.get_faces()!=source.get_faces() or result.get_aabb()!=source.get_aabb() or result.surface_get_material(0)!=source.surface_get_material(0) or result.surface_get_name(0)!=source.surface_get_name(0):
        return null
    # Independently check Godot's decoded attributes, as well as raw bytes.
    var before: Array=source.surface_get_arrays(0)
    var after: Array=result.surface_get_arrays(0)
    var decoded_indices: PackedInt32Array=after[Mesh.ARRAY_INDEX]
    diagnostic["reason"]="decoded_attribute_changed"
    if decoded_indices.size()!=count:
        return null
    for i in range(count):
        var ix: int=decoded_indices[i]
        if ix!=actual_index.decode_u16(i*2) or before[Mesh.ARRAY_VERTEX][i]!=after[Mesh.ARRAY_VERTEX][ix] or before[Mesh.ARRAY_NORMAL][i]!=after[Mesh.ARRAY_NORMAL][ix]:
            return null
        for k in range(4):
            if before[Mesh.ARRAY_TANGENT][i*4+k]!=after[Mesh.ARRAY_TANGENT][ix*4+k]:
                return null
    diagnostic["reason"]="accepted"
    return result

static func payload(mesh: ArrayMesh)->int:
    var row: Dictionary=_surface(mesh)
    var vertex_data: PackedByteArray=row.get("vertex_data",PackedByteArray())
    var index_data: PackedByteArray=row.get("index_data",PackedByteArray())
    return vertex_data.size()+index_data.size()

# The actual F5 A/B image had one changed pixel on the articulated
# rear shield despite exact encoded/decoded streams. Keep that entire
# layered assembly untouched, including its fixed mounting hinge and bracket.
# Physical ray evidence 15921189830 puts those two surfaces only 0.0001435
# world units apart at the exact residual pixel. Do not relax pixel equality.
static func excluded_scope(part: MeshInstance3D,model: Node3D)->bool:
    var cursor: Node=part
    while cursor!=null and cursor!=model:
        var label: String=str(cursor.name)
        if label=="V6_BarreraArticuladaRig" or label.begins_with("V6_EjeFijoBisagra_") or label.begins_with("V6_EscuadraFija_"):
            return true
        cursor=cursor.get_parent()
    return false

# Batch-local, opt-in exact sharing experiment. The cache owns snapshots
# only during preparation and must be discarded before lifetime sampling.
# Hashes narrow candidates; exact serialized equality (including material)
# is required, never hash equality alone. No global retained mesh cache.
const SESSION_MAX_ENTRIES: int=512
const SESSION_MAX_RAW_BYTES: int=8*1024*1024

static func new_index_session()->Dictionary:
    return {"buckets":{},"hits":0,"misses":0,"entries":0,"scratch_bytes":0}

static func _session_indexed(source: ArrayMesh,diagnostic: Dictionary,session: Dictionary)->ArrayMesh:
    if session.is_empty():
        return indexed(source,diagnostic)
    var version: Dictionary=Engine.get_version_info()
    if int(version.get("major",0))!=4 or int(version.get("minor",0))!=3:
        return indexed(source,diagnostic)
    if source==null or not source.resource_path.is_empty() or source.get_surface_count()!=1 or source.get_blend_shape_count()!=0 or source.shadow_mesh!=null or source.custom_aabb!=AABB():
        return indexed(source,diagnostic)
    if source.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES or source.surface_get_array_index_len(0)>0:
        return indexed(source,diagnostic)
    var raw: Dictionary=_surface(source)
    if raw.is_empty() or not raw.get("vertex_data") is PackedByteArray:
        return indexed(source,diagnostic)
    var buckets: Dictionary=session["buckets"]
    var key: int=hash(raw)
    var rows: Array=buckets.get(key,[])
    for entry in rows:
        var result: ArrayMesh=entry["mesh"] as ArrayMesh
        if result!=null and raw==entry["raw"] and source.get_aabb()==result.get_aabb() and source.surface_get_material(0)==result.surface_get_material(0) and source.surface_get_name(0)==result.surface_get_name(0) and source.get_faces()==result.get_faces():
            session["hits"]=int(session["hits"])+1
            diagnostic["reason"]="accepted"
            return result
    session["misses"]=int(session["misses"])+1
    var reduced: ArrayMesh=indexed(source,diagnostic)
    if reduced==null:
        return null
    var raw_bytes: int=(raw["vertex_data"] as PackedByteArray).size()
    if int(session["entries"])<SESSION_MAX_ENTRIES and int(session["scratch_bytes"])+raw_bytes<=SESSION_MAX_RAW_BYTES:
        rows.append({"raw":raw,"mesh":reduced})
        buckets[key]=rows
        session["entries"]=int(session["entries"])+1
        session["scratch_bytes"]=int(session["scratch_bytes"])+raw_bytes
    return reduced


# Incremental, cancelable preparation for a live visual scene.
# A step is bounded by mesh slots and a soft host time budget. One mesh
# can exceed the time budget; this is not a guaranteed frame deadline.
# No geometry is changed until the existing atomic alias installer runs.
static func _eligible(model: Node3D)->bool:
    return is_instance_valid(model) and not model.is_queued_for_deletion() and V17.has_model(model) and not bool(model.get_meta("tarvoka_engineer_v17_hero",true)) and bool(model.get_meta("tarvoka_engineer_v17_visible",false))

static func _prepare_slots(model: Node3D)->Dictionary:
    var slots: Array[Dictionary]=[]
    var excluded: int=0
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        if not part.is_visible_in_tree() or not part.mesh is ArrayMesh:
            continue
        if excluded_scope(part,model):
            excluded+=1
            continue
        slots.append({"part":weakref(part),"part_id":part.get_instance_id(),"mesh_id":part.mesh.get_instance_id()})
    return {"slots":slots,"excluded":excluded}

static func begin_prepare(model: Node3D,session: Dictionary={})->Dictionary:
    if not _eligible(model) or not model.is_visible_in_tree():
        return {}
    var selection: Dictionary=_prepare_slots(model)
    var parent: Node=model.get_parent()
    return {"model":weakref(model),"parent_id":parent.get_instance_id() if parent!=null else 0,
        "slots":selection["slots"],"excluded":selection["excluded"],"cursor":0,
        "session":session,"cache":{},"fingerprints":{},"entries":[],"before_bytes":0,"after_bytes":0,
        "before_vertices":0,"after_vertices":0,"accepted":0,"reasons":{},"done":false}

static func _active_prepare_model(work: Dictionary)->Node3D:
    if work.is_empty():
        return null
    var handle: WeakRef=work["model"] as WeakRef
    var model: Node3D=handle.get_ref() as Node3D
    if not _eligible(model) or not model.is_visible_in_tree():
        return null
    var parent: Node=model.get_parent()
    if (parent.get_instance_id() if parent!=null else 0)!=int(work["parent_id"]):
        return null
    return model

static func cancel_prepare(work: Dictionary)->void:
    # Release private plans and mesh references, not the caller-owned
    # batch cache. Its owner decides when to clear that shared session.
    work.clear()

static func advance_prepare(work: Dictionary,max_slots: int=8,budget_us: int=2000)->Dictionary:
    var model: Node3D=_active_prepare_model(work)
    if model==null or max_slots<=0 or budget_us<=0:
        cancel_prepare(work)
        return {"status":"cancelled","processed":0}
    if bool(work["done"]):
        return {"status":"ready","processed":0}
    var slots: Array=work["slots"]
    var local_cache: Dictionary=work["cache"]
    var reasons: Dictionary=work["reasons"]
    var entries: Array=work["entries"]
    var started: int=Time.get_ticks_usec()
    var processed: int=0
    while int(work["cursor"])<slots.size() and processed<max_slots:
        var slot: Dictionary=slots[int(work["cursor"])]
        var handle: WeakRef=slot["part"] as WeakRef
        var part: MeshInstance3D=handle.get_ref() as MeshInstance3D
        if not is_instance_valid(part) or part.is_queued_for_deletion() or not model.is_ancestor_of(part) or not part.is_visible_in_tree() or not part.mesh is ArrayMesh or part.mesh.get_instance_id()!=int(slot["mesh_id"]) or excluded_scope(part,model):
            cancel_prepare(work)
            return {"status":"cancelled","processed":processed}
        var source: ArrayMesh=part.mesh as ArrayMesh
        var id: int=source.get_instance_id()
        if not local_cache.has(id):
            var diagnostic: Dictionary={}
            var reduced: ArrayMesh=_session_indexed(source,diagnostic,work["session"])
            var reason: String=diagnostic.get("reason","unknown")
            reasons[reason]=int(reasons.get(reason,0))+1
            local_cache[id]=reduced
            if reduced!=null:
                work["fingerprints"][id]={"source":_surface(source).duplicate(true),
                    "replacement":_surface(reduced).duplicate(true),
                    "source_name":source.surface_get_name(0),"replacement_name":reduced.surface_get_name(0),
                    "source_material":source.surface_get_material(0),"replacement_material":reduced.surface_get_material(0),
                    "source_bounds":source.get_aabb(),"replacement_bounds":reduced.get_aabb()}
                work["accepted"]=int(work["accepted"])+1
                work["before_bytes"]=int(work["before_bytes"])+payload(source)
                work["after_bytes"]=int(work["after_bytes"])+payload(reduced)
                work["before_vertices"]=int(work["before_vertices"])+source.surface_get_array_len(0)
                work["after_vertices"]=int(work["after_vertices"])+reduced.surface_get_array_len(0)
        var replacement: ArrayMesh=local_cache[id] as ArrayMesh
        if replacement!=null:
            entries.append({"part":part,"before":source,"after":replacement})
        work["cursor"]=int(work["cursor"])+1
        processed+=1
        if Time.get_ticks_usec()-started>=budget_us:
            break
    work["done"]=int(work["cursor"])==slots.size()
    return {"status":"ready" if bool(work["done"]) else "pending","processed":processed}

static func finish_prepare(work: Dictionary)->Dictionary:
    var model: Node3D=_active_prepare_model(work)
    if model==null or not bool(work.get("done",false)):
        cancel_prepare(work)
        return {}
    # Detect changed selection since preparation began, including a
    # newly visible mesh or a replaced already-processed slot.
    var current: Dictionary=_prepare_slots(model)
    var before: Array=work["slots"]
    var after: Array=current["slots"]
    if before.size()!=after.size() or int(current["excluded"])!=int(work["excluded"]):
        cancel_prepare(work)
        return {}
    for i in range(before.size()):
        if before[i]["part_id"]!=after[i]["part_id"] or before[i]["mesh_id"]!=after[i]["mesh_id"]:
            cancel_prepare(work)
            return {}
    var checked: Dictionary={}
    for entry in work["entries"]:
        var source: ArrayMesh=entry["before"] as ArrayMesh
        var replacement: ArrayMesh=entry["after"] as ArrayMesh
        var identity: int=source.get_instance_id()
        if checked.has(identity):
            continue
        checked[identity]=true
        var proof: Dictionary=work["fingerprints"][identity]
        if not source.resource_path.is_empty() or source.get_blend_shape_count()!=0 or source.shadow_mesh!=null or source.custom_aabb!=AABB() or replacement.custom_aabb!=AABB() or _surface(source)!=proof["source"] or _surface(replacement)!=proof["replacement"] or source.surface_get_name(0)!=proof["source_name"] or replacement.surface_get_name(0)!=proof["replacement_name"] or source.surface_get_material(0)!=proof["source_material"] or replacement.surface_get_material(0)!=proof["replacement_material"] or source.get_aabb()!=proof["source_bounds"] or replacement.get_aabb()!=proof["replacement_bounds"]:
            cancel_prepare(work)
            return {}
    var result: Dictionary={"entries":work["entries"],"unique_resources":work["accepted"],
        "before_bytes":work["before_bytes"],"after_bytes":work["after_bytes"],
        "before_vertices":work["before_vertices"],"after_vertices":work["after_vertices"],
        "reasons":work["reasons"],"excluded_shield_instances":work["excluded"]}
    work.clear()
    return result

static func prepare(model: Node3D,session: Dictionary={})->Dictionary:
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
    var excluded_instances: int=0
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        if not part.is_visible_in_tree() or not part.mesh is ArrayMesh:
            continue
        if excluded_scope(part,model):
            excluded_instances+=1
            continue
        var source: ArrayMesh=part.mesh as ArrayMesh
        var id: int=source.get_instance_id()
        if not cache.has(id):
            var diagnostic: Dictionary={}
            var reduced: ArrayMesh=_session_indexed(source,diagnostic,session)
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
        "after_bytes":after_bytes,"before_vertices":before_vertices,"after_vertices":after_vertices,"reasons":reasons,"excluded_shield_instances":excluded_instances}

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

# QA-only alias-preserving installation. Native lifetime evidence showed
# switching just active meshes increased the live selected buffer total.
# Repoint ONLY exact resource aliases in known historical mesh slots.
# Preserve all metadata keys, transforms, and other revision resources.
const ALIAS_META: Array[String]=[
    "tarvoka_engineer_outer_armor_v17_sculpt",
    "tarvoka_engineer_outer_armor_v17_original",
    "tarvoka_v14_anatomic_geometry",
    "tarvoka_v17_link_anatomic",
    "tarvoka_engineer_gear_v15_sculpt"]

static func _replacement(value: Variant,by_id: Dictionary)->ArrayMesh:
    if value is ArrayMesh:
        return by_id.get(value.get_instance_id()) as ArrayMesh
    return null

# Metadata can retain the selected original resource even outside a
# MeshInstance3D or below an unexpected dictionary/array field. Refuse
# unknown aliases (or an unbounded container graph) before any mutation.
const ALIAS_SCAN_DEPTH: int=12
const ALIAS_SCAN_LIMIT: int=32768

static func _contains_original(value: Variant,by_id: Dictionary,budget: Dictionary,depth: int=0)->bool:
    budget["visited"]=int(budget["visited"])+1
    if int(budget["visited"])>ALIAS_SCAN_LIMIT:
        return true
    if value is ArrayMesh:
        return by_id.has(value.get_instance_id())
    if value is Dictionary:
        if depth>=ALIAS_SCAN_DEPTH:
            return true
        for key in value:
            if _contains_original(key,by_id,budget,depth+1) or _contains_original(value[key],by_id,budget,depth+1):
                return true
    elif value is Array:
        if depth>=ALIAS_SCAN_DEPTH:
            return true
        for item in value:
            if _contains_original(item,by_id,budget,depth+1):
                return true
    return false


static func install_aliases(model: Node3D,plan: Dictionary)->Dictionary:
    if not is_instance_valid(model) or not V17.has_model(model):
        return {}
    var entries: Array=plan.get("entries",[])
    if entries.is_empty():
        return {}
    var by_id: Dictionary={}
    for row in entries:
        var part: MeshInstance3D=row.get("part") as MeshInstance3D
        var old: ArrayMesh=row.get("before") as ArrayMesh
        var new: ArrayMesh=row.get("after") as ArrayMesh
        if not is_instance_valid(part) or old==null or new==null or part.mesh!=old or not model.is_ancestor_of(part):
            return {}
        if by_id.has(old.get_instance_id()) and by_id[old.get_instance_id()]!=new:
            return {}
        by_id[old.get_instance_id()]=new
    var budget: Dictionary={"visited":0}
    var all_nodes: Array[Node]=[model]
    all_nodes.append_array(model.find_children("*","",true,false))
    for node in all_nodes:
        if node is MeshInstance3D:
            continue
        for key in node.get_meta_list():
            if _contains_original(node.get_meta(key),by_id,budget):
                return {}
    var edits: Array[Dictionary]=[]
    var mesh_slots: int=0
    var meta_slots: int=0
    # Inspect hidden tool/hand meshes too; the exact original resource may
    # also be used by a different pose. Reject excluded assemblies.
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        var replacement: ArrayMesh=_replacement(part.mesh,by_id)
        if replacement!=null:
            if excluded_scope(part,model):
                return {}
            edits.append({"part":part,"key":"","value":replacement})
            mesh_slots+=1
        for key in part.get_meta_list():
            var value: Variant=part.get_meta(key)
            var direct: ArrayMesh=_replacement(value,by_id)
            var nested: ArrayMesh=null
            if value is Dictionary:
                nested=_replacement(value.get("mesh"),by_id)
            if direct==null and nested==null:
                if _contains_original(value,by_id,budget):
                    return {}
                continue
            if str(key) not in ALIAS_META or excluded_scope(part,model):
                return {}
            var updated: Variant=direct
            if nested!=null:
                for field in value:
                    if _contains_original(field,by_id,budget) or (field!="mesh" and _contains_original(value[field],by_id,budget)):
                        return {}
                updated=value.duplicate()
                updated["mesh"]=nested
            edits.append({"part":part,"key":str(key),"value":updated})
            meta_slots+=1
    if mesh_slots<entries.size() or meta_slots==0:
        return {}
    # All validation precedes mutation; no awaits or external callbacks.
    for edit in edits:
        var part: MeshInstance3D=edit["part"] as MeshInstance3D
        if str(edit["key"]).is_empty():
            part.mesh=edit["value"] as Mesh
        else:
            part.set_meta(edit["key"],edit["value"])
    return {"mesh_slots":mesh_slots,"metadata_slots":meta_slots,"unique_resources":by_id.size()}
