extends "res://tests/test_engineer_v17_outer_armor.gd"

const Review=preload("res://scripts/ui/InfantryEngineerLod8IndexReview.gd")
const INDEX_OUT: String="res://build/qa/engineer-lod8-index"

func _synthetic()->void:
    var arrays: Array=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=PackedVector3Array([
        Vector3.ZERO,Vector3.UP,Vector3.RIGHT,
        Vector3.RIGHT,Vector3.UP,Vector3(1,1,0)])
    var normals:=PackedVector3Array()
    for i in range(6):
        normals.append(Vector3.FORWARD)
    arrays[Mesh.ARRAY_NORMAL]=normals
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    var diagnostic: Dictionary={}
    var indexed_mesh: ArrayMesh=Review.indexed(mesh,diagnostic)
    print("INDEX synthetic: ",diagnostic)
    check(indexed_mesh!=null,"two-triangle fixture can be indexed")
    if indexed_mesh!=null:
        check(indexed_mesh.get_faces()==mesh.get_faces() and Review.payload(indexed_mesh)==92 and Review.payload(mesh)==120,"exact fixture faces and smaller payload")
        check(Review.indexed(indexed_mesh)==null,"already indexed resource is excluded")
    arrays[Mesh.ARRAY_COLOR]=PackedColorArray([Color.RED,Color.RED,Color.RED,Color.BLUE,Color.BLUE,Color.BLUE])
    var colored:=ArrayMesh.new()
    colored.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    check(Review.indexed(colored)==null,"unsupported color channel never discarded")
    arrays[Mesh.ARRAY_COLOR]=null
    normals[3]=Vector3.UP
    arrays[Mesh.ARRAY_NORMAL]=normals
    var hard_edge:=ArrayMesh.new()
    hard_edge.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    var hard_indexed: ArrayMesh=Review.indexed(hard_edge)
    if hard_indexed!=null:
        check(hard_indexed.surface_get_array_len(0)>=5,"hard edge not welded for false savings")

func _state(model: Node3D)->Dictionary:
    var rows: Dictionary={}
    for node in model.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=node as MeshInstance3D
        if part.mesh!=null and part.is_visible_in_tree():
            rows[str(model.get_path_to(part))]={"node":part,"mesh":part.mesh,
                "material":part.get_active_material(0),"transform":part.transform,
                "faces":part.mesh.get_faces()}
    return rows

func _capture(view: SubViewport,label: String)->Image:
    await process_frame
    await process_frame
    var photo: Image=view.get_texture().get_image()
    check(photo!=null and not photo.is_empty(),"native image "+label)
    if photo!=null and not photo.is_empty():
        check(photo.save_png(INDEX_OUT+"/"+label+".png")==OK,"archive "+label)
        photos+=1
    return photo

# Diagnose the reproducible residual at (545,325) without changing the
# approved artwork or tolerances. Report closest *physical* triangles on
# the pixel ray; this does not assume they are the GPU winner.
func _depth_candidates(model: Node3D,camera: Camera3D)->Array[Dictionary]:
    var pixel:=Vector2(545.5,325.5)
    var origin: Vector3=camera.project_ray_origin(pixel)
    var direction: Vector3=camera.project_ray_normal(pixel)
    var hits: Array[Dictionary]=[]
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        if part.mesh==null or not part.is_visible_in_tree():
            continue
        var faces: PackedVector3Array=part.mesh.get_faces()
        var transform: Transform3D=part.global_transform
        for i in range(0,faces.size(),3):
            var hit: Variant=Geometry3D.ray_intersects_triangle(origin,direction,
                transform*faces[i],transform*faces[i+1],transform*faces[i+2])
            if hit is Vector3:
                var point: Vector3=hit
                hits.append({"part":str(model.get_path_to(part)),"face":i/3,
                    "depth":origin.distance_to(point),"point":[point.x,point.y,point.z]})
    hits.sort_custom(func(a: Dictionary,b: Dictionary)->bool: return float(a["depth"])<float(b["depth"]))
    if hits.size()>12:
        hits.resize(12)
    return hits

# Resource lifetime probe, separate from the disposable reversible A/B plan.
# WeakRef avoids the measurement itself keeping the old mesh alive.
func _transient_mesh_ref()->WeakRef:
    var mesh:=ArrayMesh.new()
    return weakref(mesh)

func _mesh_weak_receipts(entries: Array,key: String)->Dictionary:
    var result: Dictionary={}
    for entry in entries:
        var mesh: ArrayMesh=entry[key] as ArrayMesh
        var identity: int=mesh.get_instance_id()
        if not result.has(identity):
            result[identity]={"weak":weakref(mesh),"bytes":Review.payload(mesh)}
    return result

func _alive_mesh_payload(receipts: Dictionary)->Dictionary:
    var count: int=0
    var bytes: int=0
    for row in receipts.values():
        var handle: WeakRef=row["weak"] as WeakRef
        if handle.get_ref()!=null:
            count+=1
            bytes+=int(row["bytes"])
    return {"count":count,"encoded_bytes":bytes}

func _scan_mesh_meta(value: Variant,path: String,receipts: Dictionary,hits: Dictionary,depth: int)->void:
    if value is ArrayMesh:
        var identity: int=value.get_instance_id()
        if receipts.has(identity):
            if not hits.has(identity):
                hits[identity]=[]
            hits[identity].append(path)
    elif depth<12 and value is Dictionary:
        for key in value:
            _scan_mesh_meta(key,path+"/<key>",receipts,hits,depth+1)
            _scan_mesh_meta(value[key],path+"/"+str(key),receipts,hits,depth+1)
    elif depth<12 and value is Array:
        for i in range(value.size()):
            _scan_mesh_meta(value[i],path+"/"+str(i),receipts,hits,depth+1)

func _model_retained_refs(model: Node3D,receipts: Dictionary)->Dictionary:
    var hits: Dictionary={}
    var nodes: Array[Node]=[model]
    nodes.append_array(model.find_children("*","",true,false))
    for node in nodes:
        var prefix: String=str(model.get_path_to(node))
        if node is MeshInstance3D:
            _scan_mesh_meta((node as MeshInstance3D).mesh,prefix+"/mesh",receipts,hits,0)
        for key in node.get_meta_list():
            _scan_mesh_meta(node.get_meta(key),prefix+"/meta/"+str(key),receipts,hits,0)
    var bytes: int=0
    var locations: Array[Dictionary]=[]
    for identity in hits:
        bytes+=int(receipts[identity]["bytes"])
        locations.append({"encoded_bytes":receipts[identity]["bytes"],"references":hits[identity]})
    return {"count":hits.size(),"encoded_bytes":bytes,"locations":locations}

func _begin_retention_probe(view: SubViewport,aliases: bool=false)->Dictionary:
    var model: Node3D=Models.build("infantry_engineer",0,true,8)
    if model==null:
        return {}
    view.add_child(model)
    Models.restore_model_pose("infantry_engineer",model)
    var plan: Dictionary=Review.prepare(model)
    var entries: Array=plan.get("entries",[])
    if entries.is_empty():
        model.free()
        return {}
    var originals: Dictionary=_mesh_weak_receipts(entries,"before")
    var indexed: Dictionary=_mesh_weak_receipts(entries,"after")
    var alias_report: Dictionary={}
    if aliases:
        alias_report=Review.install_aliases(model,plan)
        if alias_report.is_empty():
            model.free()
            return {}
    elif not Review.switch(plan,true):
        model.free()
        return {}
    var model_refs: Dictionary=_model_retained_refs(model,originals)
    # Return weak handles and scalars only; no A/B entries or strong mesh refs.
    return {"model":model,"originals":originals,"indexed":indexed,
        "model_refs":model_refs,"baseline_bytes":plan["before_bytes"],
        "indexed_bytes":plan["after_bytes"],"aliases":alias_report}

func _retention_probe(view: SubViewport,aliases: bool=false)->Dictionary:
    check(_transient_mesh_ref().get_ref()==null,"weak control does not retain mesh")
    var probe: Dictionary=_begin_retention_probe(view,aliases)
    check(not probe.is_empty(),"build actual retention probe")
    if probe.is_empty():
        return {}
    await process_frame
    await process_frame
    var live_originals: Dictionary=_alive_mesh_payload(probe["originals"])
    var live_indexed: Dictionary=_alive_mesh_payload(probe["indexed"])
    var refs: Dictionary=probe["model_refs"]
    check(int(live_indexed["encoded_bytes"])==int(probe["indexed_bytes"]),"indexed payload present after A/B plan released")
    check(int(live_originals["count"])>=int(refs["count"]),"metadata references remain live")
    check(int(live_originals["encoded_bytes"])<=int(probe["baseline_bytes"]),"original subset bounded")
    var model: Node3D=probe["model"] as Node3D
    model.free()
    probe.erase("model")
    await process_frame
    await process_frame
    var freed_originals: Dictionary=_alive_mesh_payload(probe["originals"])
    var freed_indexed: Dictionary=_alive_mesh_payload(probe["indexed"])
    check(int(freed_indexed["count"])==0,"disposable indexed resources released with model")
    check(int(freed_originals["count"])<=int(live_originals["count"]),"original reference count cannot grow after model free")
    var baseline: int=int(probe["baseline_bytes"])
    var total: int=int(live_originals["encoded_bytes"])+int(live_indexed["encoded_bytes"])
    if aliases:
        check(int(refs["count"])==0,"no selected original reference in model after exact alias replacement")
        check(total<baseline,"net live selected encoded bytes must decrease")
        check(live_originals==freed_originals,"only externally retained originals remain after alias replacement")
    return {"baseline_selected_encoded_bytes":baseline,
        "indexed_resources_live":live_indexed,"original_resources_still_live":live_originals,
        "original_refs_in_model":refs,"original_resources_after_model_free":freed_originals,
        "indexed_resources_after_model_free":freed_indexed,"selected_live_encoded_bytes":total,
        "selected_encoded_byte_delta":total-baseline,"alias_edits":probe["aliases"],
        "scope":"WeakRef lifetime of selected ArrayMesh objects; not measured GPU allocation or device RAM"}

# Same native model and camera, before/after alias-preserving install.
# Include hidden/tool meshes so repairing does not reintroduce a duplicate.
func _all_face_states(model: Node3D)->Dictionary:
    var rows: Dictionary={}
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        if part.mesh==null:
            continue
        var mat: Material=part.get_active_material(0)
        rows[str(model.get_path_to(part))]={"faces":part.mesh.get_faces(),
            "transform":part.transform,"visible":part.visible,
            "material":mat.get_instance_id() if mat!=null else 0}
    return rows

func _history_frame(view: SubViewport,model: Node3D,mode: String,archive_name: String="")->Dictionary:
    Models.restore_model_pose("infantry_engineer",model)
    check(V17.show_finish(model,mode!="historical"),"apply actual V17 state "+mode)
    match mode:
        "repair":
            check(Models.pose_model("infantry_engineer",model,"repair",0.5),"repair pose")
        "damaged_move":
            check(DamageFamily.set_damage(model,3),"D3 state")
            check(Models.pose_model("infantry_engineer",model,"move",0.375),"D3 move")
        "destroyed":
            check(DamageFamily.set_damage(model,4),"D4 state")
            check(Models.pose_model("infantry_engineer",model,"idle",0.0),"D4 pose")
    await process_frame
    await process_frame
    var image: Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty(),"native history frame "+mode)
    if image!=null and not image.is_empty() and not archive_name.is_empty():
        check(image.save_png(INDEX_OUT+"/history/"+archive_name+".png")==OK,"archive real history "+archive_name)
    return {"faces":_all_face_states(model),"rgba":image.get_data() if image!=null else PackedByteArray()}

func _history_diff(old: Dictionary,new: Dictionary)->Dictionary:
    var a: Dictionary=old["faces"]
    var b: Dictionary=new["faces"]
    var added: Array[String]=[]
    var removed: Array[String]=[]
    var changed: Array[Dictionary]=[]
    for path in a:
        if not b.has(path):
            removed.append(str(path))
            continue
        for field in a[path]:
            if a[path][field]!=b[path][field]:
                changed.append({"path":str(path),"field":str(field)})
    for path in b:
        if not a.has(path):
            added.append(str(path))
    return {"rgba_equal":old["rgba"]==new["rgba"],"added":added,"removed":removed,"changed":changed}

func _alias_history_probe(view: SubViewport,faction: int)->Dictionary:
    var model: Node3D=Models.build("infantry_engineer",faction,true,8)
    check(model!=null,"build alias history model")
    if model==null:
        return {}
    view.add_child(model)
    var states: Array[String]=["rest","historical","repair","damaged_move","destroyed","rest"]
    # Complete one unchanged cycle first: damage effects can be lazy.
    # Keep cold-to-warm differences as evidence and require stable A/A
    # on every actual state; never hide an unstable baseline.
    var cold: Dictionary={}
    for i in range(states.size()):
        var frame: Dictionary=await _history_frame(view,model,states[i])
        if i==0:
            cold=frame
    var baseline: Array[Dictionary]=[]
    for i in range(states.size()):
        baseline.append(await _history_frame(view,model,states[i],"f%d_%d_baseline"%[faction,i]))
    var cold_diff: Dictionary=_history_diff(cold,baseline[0])
    var repeat_matches: int=0
    var repeat_diffs: Array[Dictionary]=[]
    for i in range(states.size()):
        var repeat: Dictionary=await _history_frame(view,model,states[i],"f%d_%d_repeat"%[faction,i])
        var same: bool=repeat==baseline[i]
        check(same,"exact warmed A/A state F%d %d %s"%[faction,i,states[i]])
        if same:
            repeat_matches+=1
        repeat_diffs.append(_history_diff(baseline[i],repeat))
    var plan: Dictionary=Review.prepare(model)
    var entries: Array=plan.get("entries",[])
    if entries.is_empty():
        model.free()
        return {}
    # Prove that an unexpected resource alias is rejected without mutation.
    var first: MeshInstance3D=entries[0]["part"] as MeshInstance3D
    first.set_meta("qa_unknown_resource_alias",entries[0]["before"])
    var before: Dictionary=_all_face_states(model)
    check(Review.install_aliases(model,plan).is_empty(),"reject unknown alias")
    check(_all_face_states(model)==before and first.mesh==entries[0]["before"],"rejected alias leaves all meshes intact")
    first.remove_meta("qa_unknown_resource_alias")
    var installed: Dictionary=Review.install_aliases(model,plan)
    check(not installed.is_empty(),"install actual alias graph")
    var matches: int=0
    var candidate_diffs: Array[Dictionary]=[]
    for i in range(states.size()):
        var current: Dictionary=await _history_frame(view,model,states[i],"f%d_%d_candidate"%[faction,i])
        var same: bool=current==baseline[i]
        check(same,"exact history/pose/damage all-mesh and raster equality F%d %d %s"%[faction,i,states[i]])
        if same:
            matches+=1
        candidate_diffs.append(_history_diff(baseline[i],current))
    var originals: Dictionary=_mesh_weak_receipts(entries,"before")
    check(_model_retained_refs(model,originals)["count"]==0,"history transitions do not restore original aliases")
    var result: Dictionary={"faction":faction,"states":states,"exact_matches":matches,"repeat_matches":repeat_matches,"installed":installed,"cold_to_warm":cold_diff,"repeat_diffs":repeat_diffs,"candidate_diffs":candidate_diffs}
    model.free()
    return result

# Measure the actual eight-unit detailed battle budget simultaneously.
# Count each selected original or indexed resource once across the group.
# No strong plan/mesh references survive this function.
func _begin_multi_index_probe(view: SubViewport,share: bool=false)->Dictionary:
    var parent:=Node3D.new()
    view.add_child(parent)
    var models: Array[Node3D]=[]
    var plans: Array[Dictionary]=[]
    var original_refs: Dictionary={}
    var indexed_refs: Dictionary={}
    var total_individual_before: int=0
    var total_individual_after: int=0
    var factions: Array[int]=[0,5,1,6,2,7,3,4]
    for faction in factions:
        var model: Node3D=Models.build("infantry_engineer",faction,true,8)
        if model==null:
            parent.free()
            check(false,"build eight simultaneous detailed engineers")
            return {}
        parent.add_child(model)
        Models.restore_model_pose("infantry_engineer",model)
        models.append(model)
    var session: Dictionary=Review.new_index_session() if share else {}
    var started: int=Time.get_ticks_usec()
    for model in models:
        var plan: Dictionary=Review.prepare(model,session)
        var entries: Array=plan.get("entries",[])
        if entries.is_empty():
            parent.free()
            check(false,"prepare each simultaneous LOD8 index plan")
            return {}
        plans.append(plan)
        original_refs.merge(_mesh_weak_receipts(entries,"before"))
        indexed_refs.merge(_mesh_weak_receipts(entries,"after"))
        total_individual_before+=int(plan["before_bytes"])
        total_individual_after+=int(plan["after_bytes"])
    var prepare_us: int=Time.get_ticks_usec()-started
    var original_payload: Dictionary=_alive_mesh_payload(original_refs)
    var indexed_payload: Dictionary=_alive_mesh_payload(indexed_refs)
    check(int(original_payload["encoded_bytes"])<=total_individual_before,"deduplicate original resource identities")
    check(int(indexed_payload["encoded_bytes"])<=total_individual_after,"deduplicate indexed resource identities")
    var untouched: Dictionary=_all_face_states(models[1])
    var install_us: int=0
    for i in range(models.size()):
        var before: Dictionary=_all_face_states(models[i])
        started=Time.get_ticks_usec()
        var installed: Dictionary=Review.install_aliases(models[i],plans[i])
        install_us+=Time.get_ticks_usec()-started
        if installed.is_empty():
            parent.free()
            check(false,"install aliases independently in unit %d"%i)
            return {}
        check(_all_face_states(models[i])==before,"same faces, materials and transforms after install %d"%i)
        if i==0:
            check(_all_face_states(models[1])==untouched,"unoptimized second faction unchanged by first installation")
        check(int(_model_retained_refs(models[i],original_refs)["count"])==0,"no selected original aliases in unit %d"%i)
    var cache_stats: Dictionary={}
    if share:
        for key in ["hits","misses","entries","scratch_bytes"]:
            cache_stats[key]=session[key]
        session.clear()
    return {"parent":parent,"models":models,"factions":factions,"session":cache_stats,
        "original_refs":original_refs,"indexed_refs":indexed_refs,
        "original_payload":original_payload,"indexed_payload":indexed_payload,
        "individual_before":total_individual_before,"individual_after":total_individual_after,
        "prepare_us":prepare_us,"install_us":install_us}

func _multi_index_probe(view: SubViewport,share: bool=false)->Dictionary:
    var probe: Dictionary=_begin_multi_index_probe(view,share)
    if probe.is_empty():
        return {}
    await process_frame
    await process_frame
    var original_live: Dictionary=_alive_mesh_payload(probe["original_refs"])
    var indexed_live: Dictionary=_alive_mesh_payload(probe["indexed_refs"])
    var baseline: int=int(probe["original_payload"]["encoded_bytes"])
    var total: int=int(original_live["encoded_bytes"])+int(indexed_live["encoded_bytes"])
    check(indexed_live==probe["indexed_payload"],"all eight selected indexed payloads survive release of plans")
    var models: Array=probe["models"]
    var first: Node3D=models[0] as Node3D
    var second: Node3D=models[1] as Node3D
    var survivor: Dictionary=_all_face_states(second)
    var isolation: int=0
    for stage in range(1,5):
        check(DamageFamily.set_damage(first,stage),"simultaneous first unit damage D%d"%stage)
        check(Models.pose_model("infantry_engineer",first,"move",0.375),"simultaneous damaged move")
        var unchanged: bool=_all_face_states(second)==survivor and DamageFamily.damage_stage(second)==0
        check(unchanged,"second faction unchanged during first damage D%d"%stage)
        if unchanged:
            isolation+=1
    Models.restore_model_pose("infantry_engineer",first)
    check(V17.show_finish(first,false) and V17.show_finish(first,true),"simultaneous historical finish round trip")
    check(_all_face_states(second)==survivor,"second faction unchanged during historical round trip")
    first.free()
    await process_frame
    await process_frame
    var after_one: Dictionary=_alive_mesh_payload(probe["indexed_refs"])
    if share:
        check(int(after_one["count"])<=int(indexed_live["count"]),"shared indexed resources remain bounded after first free")
    else:
        check(int(after_one["count"])<int(indexed_live["count"]),"first indexed model releases its private resources")
    check(_all_face_states(second)==survivor,"remaining faction unchanged after freeing first")
    var parent: Node3D=probe["parent"] as Node3D
    parent.free()
    await process_frame
    await process_frame
    var after_all: Dictionary=_alive_mesh_payload(probe["indexed_refs"])
    var original_after_all: Dictionary=_alive_mesh_payload(probe["original_refs"])
    check(int(after_all["count"])==0,"all eight indexed models release selected resources")
    var delta: int=total-baseline
    print("INDEX eight-live selected byte delta: ",delta,"; original unique ",baseline,"; live ",total,"; share ",share,"; prepare_us ",probe["prepare_us"],"; session ",probe["session"])
    check(delta<0,"eight simultaneous detailed units must reduce unique live selected bytes before production")
    return {"factions":probe["factions"],"units":8,"session":probe["session"],"baseline_unique":probe["original_payload"],
        "original_live":original_live,"indexed_live":indexed_live,"selected_live_encoded_bytes":total,
        "selected_encoded_byte_delta":delta,"individual_before":probe["individual_before"],
        "individual_after":probe["individual_after"],"damage_isolation_checks":isolation,
        "indexed_after_one_free":after_one,"indexed_after_all_free":after_all,
        "original_after_all_free":original_after_all,"prepare_us":probe["prepare_us"],
        "install_us":probe["install_us"],"scope":"unique selected encoded mesh buffers only; host timings diagnostic, not Android FPS or RAM"}

# Compare actual same-camera frames with a shared replacement held by
# both factions. Only one model is visible for each baseline/candidate
# render, while the other stays alive with its own faction materials.
func _shared_pixel_probe(view: SubViewport)->Dictionary:
    var parent:=Node3D.new()
    view.add_child(parent)
    var models: Array[Node3D]=[]
    for faction in [0,5]:
        var model: Node3D=Models.build("infantry_engineer",faction,true,8)
        if model==null:
            parent.free()
            check(false,"build two shared-pixel factions")
            return {}
        parent.add_child(model)
        models.append(model)
    var states: Array[String]=["rest","repair","damaged_move","destroyed","rest"]
    var baseline: Array[Dictionary]=[]
    for i in range(models.size()):
        var model: Node3D=models[i]
        var faction: int=[0,5][i]
        for other in models:
            other.visible=other==model
        for mode in states:
            await _history_frame(view,model,mode)
        baseline.append({"rest":await _history_frame(view,model,"rest","shared_f%d_rest_baseline"%faction),
            "damaged_move":await _history_frame(view,model,"damaged_move","shared_f%d_damaged_move_baseline"%faction)})
        await _history_frame(view,model,"rest")
    for model in models:
        model.visible=true
    var session: Dictionary=Review.new_index_session()
    var plans: Array[Dictionary]=[]
    var shared_ids: Dictionary={}
    var first_ids: Dictionary={}
    for i in range(models.size()):
        var plan: Dictionary=Review.prepare(models[i],session)
        var entries: Array=plan.get("entries",[])
        if entries.is_empty():
            parent.free()
            check(false,"prepare shared-pixel model")
            return {}
        for entry in entries:
            var mesh: ArrayMesh=entry["after"] as ArrayMesh
            var identity: int=mesh.get_instance_id()
            if i==0:
                first_ids[identity]=true
            elif first_ids.has(identity):
                shared_ids[identity]=true
        plans.append(plan)
    check(not shared_ids.is_empty(),"two factions use actual shared indexed resource identities")
    for i in range(models.size()):
        check(not Review.install_aliases(models[i],plans[i]).is_empty(),"install shared-pixel faction %d"%i)
    plans.clear()
    session.clear()
    var comparisons: int=0
    for i in range(models.size()):
        var model: Node3D=models[i]
        for other in models:
            other.visible=other==model
        for mode in ["rest","damaged_move"]:
            var faction: int=[0,5][i]
            var frame: Dictionary=await _history_frame(view,model,mode,"shared_f%d_%s_candidate"%[faction,mode])
            var exact: bool=frame==baseline[i][mode]
            check(exact,"shared index native state and pixel equality faction %d %s"%[i,mode])
            if exact:
                comparisons+=1
        await _history_frame(view,model,"rest")
    parent.free()
    return {"factions":[0,5],"shared_resource_count":shared_ids.size(),"exact_pixel_comparisons":comparisons,"archived_pairs":4}

# Exercise preparation across real process-frame boundaries without
# changing any active mesh until the complete guarded plan is installed.
func _incremental_probe(view: SubViewport)->Dictionary:
    var model: Node3D=Models.build("infantry_engineer",0,true,8)
    if model==null:
        check(false,"incremental real model")
        return {}
    view.add_child(model)
    Models.restore_model_pose("infantry_engineer",model)
    var before: Dictionary=_all_face_states(model)
    var reference: Dictionary=Review.prepare(model)
    var work: Dictionary=Review.begin_prepare(model)
    if work.is_empty() or reference.get("entries",[]).is_empty():
        model.free()
        check(false,"incremental and synchronous plans exist")
        return {}
    var steps: int=0
    var slots: int=0
    var max_step: int=0
    var step_peak_us: int=0
    while not bool(work.get("done",false)) and not work.is_empty():
        var start: int=Time.get_ticks_usec()
        var progress: Dictionary=Review.advance_prepare(work,7,2000)
        step_peak_us=maxi(step_peak_us,Time.get_ticks_usec()-start)
        var processed: int=int(progress["processed"])
        check(processed>0 and processed<=7 and progress["status"]!="cancelled","bounded preparation progress")
        if processed<=0 or progress["status"]=="cancelled":
            break
        steps+=1
        slots+=processed
        max_step=maxi(max_step,processed)
        await process_frame
    check(steps>1 and _all_face_states(model)==before,"no visible mutation during preparation")
    var incremental: Dictionary=Review.finish_prepare(work)
    check(not incremental.is_empty() and work.is_empty(),"finish consumes completed work")
    if incremental.is_empty():
        model.free()
        return {}
    for key in ["unique_resources","before_bytes","after_bytes","before_vertices","after_vertices","reasons","excluded_shield_instances"]:
        check(incremental[key]==reference[key],"incremental equals reference "+key)
    var expected: Array=reference["entries"]
    var actual: Array=incremental["entries"]
    check(expected.size()==actual.size(),"same selected slots")
    for i in range(mini(expected.size(),actual.size())):
        var a: Dictionary=actual[i]
        var b: Dictionary=expected[i]
        check(a["part"]==b["part"] and a["before"]==b["before"] and Review._surface(a["after"])==Review._surface(b["after"]),"exact incremental serialized replacement "+str(i))
    check(not Review.install_aliases(model,incremental).is_empty() and _all_face_states(model)==before,"atomic incremental installation preserves actual visual state")
    reference.clear()
    incremental.clear()
    model.free()
    # Invalidated work must never produce a plan, even when a processed
    # resource keeps the same instance ID but is edited in place.
    var rejected: int=0
    for mode in ["unfinished","hidden","freed","reparented","budget","changed_slot","changed_resource"]:
        var candidate: Node3D=Models.build("infantry_engineer",5,true,8)
        if candidate==null:
            check(false,"build stale-work fixture")
            continue
        view.add_child(candidate)
        var pending: Dictionary=Review.begin_prepare(candidate)
        if pending.is_empty():
            check(false,"begin stale-work fixture")
            candidate.free()
            continue
        var other_parent: Node3D=null
        var denied: bool=false
        match mode:
            "unfinished":
                denied=Review.finish_prepare(pending).is_empty()
            "hidden":
                Review.advance_prepare(pending,1,2000)
                candidate.hide()
                denied=Review.advance_prepare(pending,7,2000)["status"]=="cancelled"
            "freed":
                Review.advance_prepare(pending,1,2000)
                candidate.free()
                denied=Review.advance_prepare(pending,7,2000)["status"]=="cancelled"
            "reparented":
                Review.advance_prepare(pending,1,2000)
                other_parent=Node3D.new()
                view.add_child(other_parent)
                candidate.reparent(other_parent)
                denied=Review.advance_prepare(pending,7,2000)["status"]=="cancelled"
            "budget":
                denied=Review.advance_prepare(pending,0,2000)["status"]=="cancelled"
            "changed_slot","changed_resource":
                while not pending.is_empty() and not bool(pending.get("done",false)):
                    var progress: Dictionary=Review.advance_prepare(pending,128,1000000)
                    if progress["status"]=="cancelled":
                        break
                if not pending.is_empty() and not pending["entries"].is_empty():
                    var first: Dictionary=pending["entries"][0]
                    var part: MeshInstance3D=first["part"] as MeshInstance3D
                    var old: ArrayMesh=first["before"] as ArrayMesh
                    if mode=="changed_slot":
                        part.mesh=old.duplicate() as ArrayMesh
                        denied=Review.finish_prepare(pending).is_empty()
                        part.mesh=old
                    else:
                        var old_name: String=old.surface_get_name(0)
                        old.surface_set_name(0,old_name+"_qa_stale")
                        denied=Review.finish_prepare(pending).is_empty()
                        old.surface_set_name(0,old_name)
        check(denied and pending.is_empty(),"cancel stale incremental plan "+mode)
        if denied and pending.is_empty():
            rejected+=1
        if is_instance_valid(candidate):
            candidate.free()
        if is_instance_valid(other_parent):
            other_parent.free()
    check(rejected==7,"all stale incremental plans rejected")
    return {"steps":steps,"slots":slots,"max_slots_per_step":max_step,
        "soft_budget_us":2000,"observed_step_peak_us":step_peak_us,
        "rejected_stale_plans":rejected,"exact_reference":true,
        "scope":"soft host step timing, not a guaranteed Android frame deadline"}


func _run()->void:
    _synthetic()
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(INDEX_OUT+"/history"))==OK,"QA output")
    var view:=SubViewport.new()
    view.size=Vector2i(840,700)
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var world:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#182a39")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#e7eff4")
    env.ambient_light_energy=0.83
    world.environment=env
    view.add_child(world)
    var sun:=DirectionalLight3D.new()
    sun.rotation_degrees=Vector3(-50,-38,0)
    sun.light_energy=2.45
    view.add_child(sun)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=3.6
    view.add_child(camera)
    camera.position=Vector3(-4.1,2.25,-2.6)
    camera.look_at(Vector3(0,1.40,0),Vector3.UP)
    camera.current=true
    var hero: Node3D=Models.build("infantry_engineer",0,true,13)
    check(hero!=null and Review.prepare(hero).is_empty(),"hero excluded")
    if hero!=null:
        hero.free()
    var other: Node3D=Models.build("line",0,true,8)
    check(other!=null and Review.prepare(other).is_empty(),"other role excluded")
    if other!=null:
        other.free()
    # Measure before the A/B loop: its per-faction snapshots may retain
    # shared originals until the enclosing coroutine finishes.
    var retention: Dictionary=await _retention_probe(view)
    check(not retention.is_empty(),"complete selected-resource lifetime receipt")
    print("INDEX retention selected byte delta: ",retention.get("selected_encoded_byte_delta","unavailable"))
    var alias_retention: Dictionary=await _retention_probe(view,true)
    check(not alias_retention.is_empty(),"complete alias lifetime receipt")
    print("INDEX alias retention selected byte delta: ",alias_retention.get("selected_encoded_byte_delta","unavailable"))
    var multi_index: Dictionary=await _multi_index_probe(view)
    check(not multi_index.is_empty(),"complete eight-live index receipt")
    var multi_shared: Dictionary=await _multi_index_probe(view,true)
    check(not multi_shared.is_empty(),"complete shared eight-live index receipt")
    if not multi_index.is_empty() and not multi_shared.is_empty():
        check(int(multi_shared["session"]["hits"])>0,"actual cross-unit exact cache reuse")
        check(int(multi_shared["session"]["scratch_bytes"])<=Review.SESSION_MAX_RAW_BYTES and int(multi_shared["session"]["entries"])<=Review.SESSION_MAX_ENTRIES,"bounded transient session snapshots")
        check(int(multi_shared["indexed_live"]["count"])<int(multi_index["indexed_live"]["count"]),"fewer unique indexed resources with shared session")
        check(int(multi_shared["indexed_live"]["encoded_bytes"])<int(multi_index["indexed_live"]["encoded_bytes"]),"lower actual indexed payload with shared session")
        check(int(multi_shared["selected_live_encoded_bytes"])<int(multi_index["selected_live_encoded_bytes"]),"net shared selected buffers decrease further")
    var shared_pixels: Dictionary=await _shared_pixel_probe(view)
    check(not shared_pixels.is_empty() and int(shared_pixels.get("exact_pixel_comparisons",0))==4,"complete shared-pixel proof")
    var history: Array[Dictionary]=[]
    for faction in [0,5]:
        var row: Dictionary=await _alias_history_probe(view,faction)
        check(not row.is_empty(),"complete alias history receipt")
        history.append(row)
    var records: Array[Dictionary]=[]
    for faction in range(8):
        var model: Node3D=Models.build("infantry_engineer",faction,true,8)
        check(model!=null,"real factory")
        if model==null:
            continue
        view.add_child(model)
        Models.restore_model_pose("infantry_engineer",model)
        var before: Dictionary=_state(model)
        var plan: Dictionary=Review.prepare(model)
        var entries: Array=plan.get("entries",[])
        print("INDEX faction ",faction,": ",plan.get("reasons",{}))
        check(not entries.is_empty() and int(plan.get("before_bytes",0))>int(plan.get("after_bytes",0)),"actual unique geometry payload reduced")
        if entries.is_empty():
            model.free()
            continue
        check(int(plan.get("excluded_shield_instances",0))>0,"articulated shield exclusion exercised")
        for entry in entries:
            check(not Review.excluded_scope(entry["part"] as MeshInstance3D,model),"no indexed shield part")
        var photo_before: Image=await _capture(view,"before_f%d"%faction)
        var photo_repeat: Image=await _capture(view,"baseline_repeat_f%d"%faction)
        var ray_before: Array[Dictionary]=_depth_candidates(model,camera)
        var aa_equal: bool=photo_before!=null and photo_repeat!=null and photo_before.get_data()==photo_repeat.get_data()
        check(aa_equal,"baseline A/A repeat is exact F%d"%faction)
        check(Review.switch(plan,true),"atomic index candidate swap")
        var after: Dictionary=_state(model)
        check(before.size()==after.size(),"same visible hierarchy")
        for path in before:
            check(after.has(path),"same node path "+str(path))
            if not after.has(path):
                continue
            var b: Dictionary=before[path]
            var a: Dictionary=after[path]
            check(b["node"]==a["node"] and b["transform"]==a["transform"] and b["material"]==a["material"] and b["faces"]==a["faces"],"exact real face stream, material and transform "+str(path))
        var photo_after: Image=await _capture(view,"after_f%d"%faction)
        var ab_equal: bool=photo_before!=null and photo_after!=null and photo_before.get_data()==photo_after.get_data()
        check(ab_equal,"exact same-camera native pixels F%d"%faction)
        var ray_after: Array[Dictionary]=_depth_candidates(model,camera)
        check(ray_before==ray_after,"closest physical pixel ray intersections unchanged")
        check(Review.switch(plan,false),"restore baseline immediately for A/B/A control")
        var photo_restored: Image=await _capture(view,"baseline_restored_f%d"%faction)
        var restore_equal: bool=photo_before!=null and photo_restored!=null and photo_before.get_data()==photo_restored.get_data()
        check(restore_equal,"baseline A/B/A restoration exact F%d"%faction)
        check(Review.switch(plan,true),"reapply index candidate for pose proof")
        for spec in [["move",0.375],["aim",0.8],["attack",0.22],["repair",0.25],["capture",0.5]]:
            check(Models.pose_model("infantry_engineer",model,str(spec[0]),float(spec[1])),"real pose "+str(spec[0]))
            for entry in entries:
                check((entry["part"] as MeshInstance3D).mesh==entry["after"],"pose retains indexed resource")
        Models.restore_model_pose("infantry_engineer",model)
        check(Review.switch(plan,false),"restore exact original resources")
        for entry in entries:
            check((entry["part"] as MeshInstance3D).mesh==entry["before"],"restored resource identity")
        var row: Dictionary=plan.duplicate()
        row.erase("entries")
        row["faction"]=faction
        row["replaced_instances"]=entries.size()
        row["diagnostic"]={"aa_equal":aa_equal,"ab_equal":ab_equal,
            "restore_equal":restore_equal,"ray_before":ray_before,"ray_after":ray_after}
        if photo_before!=null and photo_repeat!=null and photo_after!=null and photo_restored!=null:
            row["diagnostic"]["pixel_rgba"]=[photo_before.get_pixel(545,325).to_html(),
                photo_repeat.get_pixel(545,325).to_html(),photo_after.get_pixel(545,325).to_html(),
                photo_restored.get_pixel(545,325).to_html()]
        records.append(row)
        model.free()
    check(records.size()==8 and photos==32,"complete eight-faction pixel evidence")
    var incremental: Dictionary=await _incremental_probe(view)
    check(not incremental.is_empty(),"complete incremental prepare evidence")
    print("ENGINEER INDEX INCREMENTAL ",JSON.stringify(incremental))
    var file: FileAccess=FileAccess.open(INDEX_OUT+"/native-receipt.json",FileAccess.WRITE)
    check(file!=null,"native receipt")
    if file!=null:
        file.store_string(JSON.stringify({"schema":1,"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"measurement":"exact encoded vertex/normal/tangent buffer and 16-bit index bytes, unique accepted source resources only; not total GPU memory or FPS","records":records,"retention":retention,"alias_retention":alias_retention,"alias_history":history,"multi_index":multi_index,"multi_shared_index":multi_shared,"shared_pixels":shared_pixels,"incremental_prepare":incremental},"  "))
        file.close()
    if failed>0:
        push_error("FAIL ENGINEER LOD8 LOSSLESS INDEX: %d"%failed)
        quit(1)
    else:
        print("PASS ENGINEER LOD8 LOSSLESS INDEX: 8 factions; 32 native PNG; exact face streams and pixels")
        quit(0)
