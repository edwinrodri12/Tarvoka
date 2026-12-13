extends "res://tests/diagnose_support_tactical_art.gd"

# Experimental same-parent, exact-geometry instancing, never used in gameplay.
# All original parts survive, including names, animation and damage metadata.
# Rebuild groups only for this diagnostic, not a proposed per-frame algorithm.
var persistent_records: Array[Dictionary]=[]

# A render group rebuilt for every pose is not a viable mobile optimization.
# Measure only parts with the same parent, material, mesh and exact local
# transform at every sampled pose. Parent animation may still move them.
func persistent_candidate(model: Node3D,code: String,faction: int,role: String,action: String,damage: String,initial: Dictionary) -> void:
    var stable: Dictionary={}
    var samples: int=0
    var baseline_count: int=0
    for kind: String in ["idle","move",action,damage]:
        for direction: Vector2i in [Vector2i(0,-1),Vector2i(1,0)]:
            for phase: float in [0.0,0.5,0.95]:
                Models.restore_model_pose(role,model)
                var ok: bool=Models.pose_model(role,model,kind,phase,direction)
                check(ok,"persistent pose "+code+" "+kind)
                if not ok:
                    stable.clear()
                    Models.restore_model_pose(role,model)
                    return
                if samples==0:
                    var parts: Array[MeshInstance3D]=[]
                    mesh_nodes(model,parts)
                    for part in parts:
                        var key: String=mesh_key(part)
                        if not key.is_empty():
                            stable[part.get_instance_id()]={"node":part,"key":key,"transform":part.transform}
                    baseline_count=stable.size()
                else:
                    for id in stable.keys():
                        var item: Dictionary=stable[id]
                        var part:=item["node"] as MeshInstance3D
                        if not is_instance_valid(part) or mesh_key(part)!=item["key"] or part.transform!=item["transform"]:
                            stable.erase(id)
                samples+=1
    var buckets: Dictionary={}
    for item: Dictionary in stable.values():
        var key: String=item["key"]
        buckets[key]=int(buckets.get(key,0))+1
    var sizes: Array[int]=[]
    var source_nodes: int=0
    for count: int in buckets.values():
        if count>=2:
            sizes.append(count)
            source_nodes+=count
    sizes.sort()
    check(samples==24 and source_nodes<=stable.size() and stable.size()<=baseline_count,"persistent candidate accounting")
    Models.restore_model_pose(role,model)
    check(snapshot(model)==initial,"persistent sampling restores rig "+code)
    persistent_records.append({"code":code,"faction":faction,"samples":samples,"baseline_eligible_nodes":baseline_count,"stable_eligible_nodes":stable.size(),"group_sizes":sizes,"groups":sizes.size(),"source_nodes":source_nodes,"render_nodes_saved":source_nodes-sizes.size()})

func mesh_key(n: MeshInstance3D) -> String:
    if not n.is_visible_in_tree() or n.get_child_count()!=0 or n.mesh==null or n.mesh.get_surface_count()!=1:
        return ""
    var mat:=n.material_override as StandardMaterial3D
    if mat==null or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or n.material_overlay!=null:
        return ""
    if n.skin!=null or n.transparency!=0.0 or n.transform.basis.determinant()<=0.0:
        return ""
    if n.visibility_range_begin!=0.0 or n.visibility_range_end!=0.0 or n.lod_bias!=1.0:
        return ""
    # Godot 4.3 exposes surface_get_primitive_type only on ArrayMesh.
    # Restrict this first experiment to built-in triangle primitives.
    # Imported/custom ArrayMesh LODs and blend shapes are not equivalent.
    if not n.mesh is PrimitiveMesh:
        return ""
    var hash:=HashingContext.new()
    if hash.start(HashingContext.HASH_SHA256)!=OK:
        return ""
    if hash.update(var_to_bytes(n.mesh.surface_get_arrays(0)))!=OK:
        return ""
    # Identical material resource, mesh bytes and render settings. Same parent
    # keeps each transform in its existing coordinate system.
    return "%d:%d:%d:%d:%s"%[n.get_parent().get_instance_id(),mat.get_instance_id(),n.layers,n.cast_shadow,hash.finish().hex_encode()]

func experiment(model: Node3D) -> Dictionary:
    var parts: Array[MeshInstance3D]=[]
    mesh_nodes(model,parts)
    var buckets: Dictionary={}
    for n in parts:
        var key: String=mesh_key(n)
        if key.is_empty():
            continue
        if not buckets.has(key):
            buckets[key]=[]
        buckets[key].append(n)
    var created: Array[MultiMeshInstance3D]=[]
    var hidden: Array[MeshInstance3D]=[]
    var source_triangles: int=0
    var instance_triangles: int=0
    var group_sizes: Array[int]=[]
    for bucket: Array in buckets.values():
        if bucket.size()<2:
            continue
        var first:=bucket[0] as MeshInstance3D
        var instance:=MultiMeshInstance3D.new()
        instance.name="QA_ExactInstances_%d"%created.size()
        instance.layers=first.layers
        instance.cast_shadow=first.cast_shadow
        instance.material_override=first.material_override
        var multi:=MultiMesh.new()
        multi.transform_format=MultiMesh.TRANSFORM_3D
        multi.mesh=first.mesh
        multi.instance_count=bucket.size()
        instance.multimesh=multi
        first.get_parent().add_child(instance)
        for i in range(bucket.size()):
            var part:=bucket[i] as MeshInstance3D
            multi.set_instance_transform(i,part.transform)
            source_triangles+=int(part.mesh.get_faces().size()/3)
            part.hide()
            hidden.append(part)
        instance_triangles+=int(first.mesh.get_faces().size()/3)*bucket.size()
        created.append(instance)
        group_sizes.append(bucket.size())
    return {"instances":created,"hidden":hidden,"group_sizes":group_sizes,"source_triangles":source_triangles,"instance_triangles":instance_triangles}

func clear_experiment(result: Dictionary) -> void:
    for instance: MultiMeshInstance3D in result["instances"]:
        instance.free()
    for part: MeshInstance3D in result["hidden"]:
        part.show()

func inspect_instances(code: String,role: String,faction: int) -> void:
    var model: Node3D=Models.build(role,faction,true,8)
    check(model!=null,"actual full factory "+code)
    if model==null:
        return
    viewport.add_child(model)
    var initial: Dictionary=snapshot(model)
    var action: String="jam" if code=="G15" else "resupply"
    var damage: String="damage" if code=="G15" else "hit"
    for kind in ["idle","move",action,damage]:
        Models.restore_model_pose(role,model)
        check(Models.pose_model(role,model,kind,0.0 if kind=="idle" else 0.75,Vector2i(0,-1)),"pose "+code+" "+kind)
        var original: Dictionary=snapshot(model)
        var geometry: Dictionary=measure(model)
        var label: String="instances-%s-%s"%[code.to_lower(),kind]
        if faction==0:
            await capture(model,label+"-original",geometry)
        var result: Dictionary=experiment(model)
        var hidden: int=result["hidden"].size()
        var groups: int=result["instances"].size()
        check(result["source_triangles"]==result["instance_triangles"],"exact instanced geometry count")
        check(hidden>=groups*2,"valid group size")
        var represented: int=measure(model)["visible_mesh_nodes"]+hidden
        check(represented==geometry["visible_mesh_nodes"],"all original visible meshes represented")
        if faction==0:
            await capture(model,label+"-candidate",geometry)
        clear_experiment(result)
        check(snapshot(model)==original,"reversible experiment "+code+" "+kind)
        Models.restore_model_pose(role,model)
        check(snapshot(model)==initial,"original rig restored "+code+" "+kind)
        records.append({"code":code,"faction":faction,"pose":kind,"original_nodes":geometry["visible_mesh_nodes"],"hidden_sources":hidden,"groups":groups,"group_sizes":result["group_sizes"],"candidate_render_nodes":geometry["visible_mesh_nodes"]-hidden+groups,"source_triangles":result["source_triangles"],"instance_triangles":result["instance_triangles"]})
    persistent_candidate(model,code,faction,role,action,damage,initial)
    model.free()
    await process_frame

func _run() -> void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output")
    viewport=SubViewport.new()
    viewport.size=Vector2i(960,720)
    viewport.own_world_3d=true
    viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    var world:=WorldEnvironment.new()
    var environment:=Environment.new()
    environment.background_mode=Environment.BG_COLOR
    environment.background_color=Color("#25333e")
    environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color=Color("#c9d8e0")
    environment.ambient_light_energy=0.9
    world.environment=environment
    viewport.add_child(world)
    var sun:=DirectionalLight3D.new()
    sun.rotation_degrees=Vector3(-42,-28,0)
    sun.light_energy=2.1
    viewport.add_child(sun)
    camera=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.near=0.5
    camera.far=24.0
    viewport.add_child(camera)
    camera.current=true
    for faction in range(-1,8):
        await inspect_instances("G15","ew_mobile",faction)
        await inspect_instances("G16","logistics_mobile",faction)
    check(records.size()==72 and captures.size()==16 and persistent_records.size()==18,"complete instancing experiment")
    var receipt: Dictionary={"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"diagnosis_only":true,"records":records,"persistent_records":persistent_records,"captures":captures,"failures":failures,"limits":["Same-parent same-material exact mesh instancing per sampled pose; not production optimization.","Original nodes remain allocated; no claim about memory or frame time.","Persistent candidates are a conservative intersection of 24 sampled poses in two directions, not proof of invariance between samples or during game events.","Only representative faction captures compared; no full animation or mobile certification."]}
    var file:=FileAccess.open(OUT.path_join("instances.json"),FileAccess.WRITE)
    if file==null:
        quit(1)
        return
    file.store_string(JSON.stringify(receipt,"  ")+"\n")
    file.close()
    viewport.free()
    if failures>0:
        quit(1)
        return
    print("PASS SUPPORT EXACT INSTANCING: 72 poses, 16 paired captures and restored original rigs")
    quit(0)
