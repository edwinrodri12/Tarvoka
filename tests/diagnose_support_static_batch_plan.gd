extends "res://tests/diagnose_support_exact_instancing.gd"

# Offline preparation of exact, portable group memberships. Training happens
# only in QA, never while building a tactical board. All living damage stages
# and eight palettes must agree on a group before it enters a shared plan.
const Preview=preload("res://scripts/ui/SupportTacticalPreview.gd")
const EW_DAMAGE=preload("res://scripts/ui/G15AntennaFinishDamageV5.gd")
const LOG_DAMAGE=preload("res://scripts/ui/G16PremiumMaterialsDamageV5.gd")
const PLAN_OUT="res://build/qa/support-static-batch-plan"
var plans: Dictionary={}
var validation: Array[Dictionary]=[]
var excluded_damage_paths: Dictionary={}

func art_role(role: String) -> String:
    return Preview.role_art(role)

func action_list(role: String) -> Array[String]:
    var result: Array[String]=[]
    result.assign(["idle","move","deploy","scan","jam","damage"] if role=="ew" else ["idle","move","deploy","unload","resupply","camp","pack","hit"])
    return result

func fixed_damage(model: Node3D,role: String,stage: int) -> bool:
    return EW_DAMAGE.set_damage(model,stage) if role=="ew" else LOG_DAMAGE.set_damage(model,stage)

func reset_fixed(model: Node3D,role: String,stage: int) -> bool:
    # The original G15 Studio restore explicitly repairs visual damage.
    # A tactical model must restore its confirmed HP-dependent stage instead.
    Models.restore_model_pose(art_role(role),model)
    return fixed_damage(model,role,stage)

func pose_fixed(model: Node3D,role: String,stage: int,kind: String,phase: float,direction: Vector2i) -> bool:
    # Fixed-stage poses only, not a simulated HP change or impact transition.
    # Reapply the actual living damage stage after the authored pose.
    return Models.pose_model(art_role(role),model,kind,phase,direction) and fixed_damage(model,role,stage)

func create_actor(role: String,faction: int,hp: int) -> Node3D:
    var model: Node3D=Preview.build(role,faction,hp,TILE)
    check(model!=null,"authored tactical factory "+role)
    if model!=null:
        viewport.add_child(model)
    return model

# V5.set_damage explicitly assigns visibility to every impact and shard on
# every call. Even a constant living stage would show the hidden originals.
# Exclude the whole controller-owned subtree, not just observed pairs.
func controller_owned_path(role: String,path: String) -> bool:
    return role=="ew" and str(EW_DAMAGE.DAMAGE) in path.split("/")

func train_groups(model: Node3D,role: String,stage: int) -> Dictionary:
    var candidates: Dictionary={}
    var samples: int=0
    var support: String="jam" if role=="ew" else "resupply"
    var hit: String="damage" if role=="ew" else "hit"
    for kind: String in ["idle","move",support,hit]:
        for direction: Vector2i in [Vector2i(0,-1),Vector2i(1,0)]:
            for phase: float in [0.0,0.5,0.95]:
                check(reset_fixed(model,role,stage),"fixed stage restore")
                check(pose_fixed(model,role,stage,kind,phase,direction),"fixed stage pose")
                if samples==0:
                    var parts: Array[MeshInstance3D]=[]
                    mesh_nodes(model,parts)
                    for part: MeshInstance3D in parts:
                        var path: String=str(model.get_path_to(part))
                        if controller_owned_path(role,path):
                            excluded_damage_paths[path]=true
                            continue
                        var key: String=mesh_key(part)
                        if not key.is_empty():
                            candidates[path]={"key":key,"transform":part.transform}
                else:
                    for path in candidates.keys():
                        var part:=model.get_node_or_null(NodePath(path)) as MeshInstance3D
                        var item: Dictionary=candidates[path]
                        if part==null or mesh_key(part)!=item["key"] or part.transform!=item["transform"]:
                            candidates.erase(path)
                samples+=1
    check(samples==24,"training count")
    check(reset_fixed(model,role,stage),"restore original living stage")
    var buckets: Dictionary={}
    for path in candidates:
        var item: Dictionary=candidates[path]
        var key: String=item["key"]
        if not buckets.has(key):
            buckets[key]=[]
        buckets[key].append(path)
    var groups: Dictionary={}
    for paths: Array in buckets.values():
        if paths.size()>=2:
            paths.sort()
            groups[JSON.stringify(paths)]=paths
    return groups

func prepare_plan(role: String,hp: int) -> Array:
    var stage: int=Preview.damage_stage(role,hp)
    var common: Dictionary={}
    for faction in range(8):
        var model: Node3D=create_actor(role,faction,hp)
        if model==null:
            return []
        var groups: Dictionary=train_groups(model,role,stage)
        if faction==0:
            common=groups
        else:
            for key in common.keys():
                if not groups.has(key):
                    common.erase(key)
        model.free()
    var keys: Array=common.keys()
    keys.sort()
    var result: Array=[]
    for key in keys:
        result.append(common[key])
    check(not result.is_empty(),"common group paths for all palettes")
    return result

func apply_plan(model: Node3D,groups: Array,role: String) -> Dictionary:
    # Validate every member and equivalence before allocating or hiding any
    # originals. No expensive pose training, no partial application on drift.
    var allowed: Dictionary={}
    var expected_saved: int=0
    var expected_sizes: Array[int]=[]
    var seen_keys: Dictionary={}
    for paths: Array in groups:
        if paths.size()<2:
            return {}
        var key: String=""
        for path: String in paths:
            if controller_owned_path(role,path):
                return {}
            var part:=model.get_node_or_null(NodePath(path)) as MeshInstance3D
            if part==null or allowed.has(part.get_instance_id()):
                return {}
            var actual: String=mesh_key(part)
            if actual.is_empty() or (not key.is_empty() and actual!=key):
                return {}
            key=actual
            allowed[part.get_instance_id()]=true
        if seen_keys.has(key):
            return {}
        seen_keys[key]=true
        expected_saved+=paths.size()-1
        expected_sizes.append(paths.size())
    var result: Dictionary=experiment(model,allowed,true)
    var actual_sizes: Array=result["group_sizes"]
    expected_sizes.sort()
    actual_sizes.sort()
    if result["hidden"].size()-result["instances"].size()!=expected_saved or actual_sizes!=expected_sizes or result["source_triangles"]!=result["instance_triangles"]:
        clear_experiment(result)
        return {}
    return result

func capture_fixed(model: Node3D,label: String,geometry: Dictionary) -> void:
    var low: Array=geometry["conservative_world_min"]
    var high: Array=geometry["conservative_world_max"]
    var min_point:=Vector3(low[0],low[1],low[2])
    var max_point:=Vector3(high[0],high[1],high[2])
    var center: Vector3=(min_point+max_point)*0.5
    camera.size=maxf(3.0,(max_point-min_point).length()*1.15)
    camera.position=center+Vector3(-6,4.1,-7)
    camera.look_at(center)
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image: Image=viewport.get_texture().get_image()
    check(image!=null and image.get_size()==Vector2i(960,720),"fixed stage image")
    if image!=null:
        check(image.save_png(PLAN_OUT.path_join(label+".png"))==OK,"saved fixed stage image")

func validate_fresh(role: String,hp: int,faction: int,groups: Array) -> void:
    var stage: int=Preview.damage_stage(role,hp)
    var model: Node3D=create_actor(role,faction,hp)
    if model==null:
        return
    check(reset_fixed(model,role,stage),"fresh stage reset")
    var initial: Dictionary=snapshot(model)
    var steps: Array[Dictionary]=[]
    var traces: Array[Dictionary]=[]
    var geometry: Dictionary={}
    var label: String="%s-d%d"%[role,stage]
    for direction: Vector2i in [Vector2i(0,1),Vector2i(-1,0)]:
        for kind: String in action_list(role):
            for phase: float in [0.17,0.63]:
                check(pose_fixed(model,role,stage,kind,phase,direction),"fresh baseline pose")
                steps.append({"direction":direction,"kind":kind,"phase":phase})
                traces.append(snapshot(model))
    if faction==0:
        geometry=measure(model)
        await capture_fixed(model,label+"-original",geometry)
    check(reset_fixed(model,role,stage) and snapshot(model)==initial,"baseline stage restored")
    # A malformed duplicate path must fail without changing original meshes.
    if faction==0:
        var bad: Array=groups.duplicate(true)
        if not bad.is_empty():
            bad.append(bad[0])
            check(apply_plan(model,bad,role).is_empty() and snapshot(model)==initial,"bad plan atomic rejection")
    var started: int=Time.get_ticks_usec()
    var result: Dictionary=apply_plan(model,groups,role)
    var setup_us: int=Time.get_ticks_usec()-started
    check(not result.is_empty(),"fresh static plan applied without training")
    if result.is_empty():
        model.free()
        return
    var hidden: Dictionary={}
    for part: MeshInstance3D in result["hidden"]:
        hidden[str(model.get_path_to(part))]={"node":part,"transform":part.transform,"key":mesh_key(part,false)}
    var invalid: int=0
    var first_mismatch: String=""
    for index in range(steps.size()):
        var step: Dictionary=steps[index]
        var ok: bool=pose_fixed(model,role,stage,step["kind"],step["phase"],step["direction"])
        var observed: Dictionary=snapshot(model)
        var baseline: Dictionary=traces[index]
        var equal: bool=ok and observed.size()==baseline.size()
        for path in baseline:
            if not equal or not observed.has(path):
                equal=false
                if first_mismatch.is_empty():
                    first_mismatch="pose or missing source "+str(path)
                break
            var old: Array=baseline[path]
            var now: Array=observed[path]
            if old[0]!=now[0]:
                equal=false
                if first_mismatch.is_empty():
                    first_mismatch="transform "+str(path)
                break
            if hidden.has(path):
                var item: Dictionary=hidden[path]
                var part: MeshInstance3D=item["node"]
                if not bool(old[1]) or bool(now[1]) or part.visible or part.transform!=item["transform"] or mesh_key(part,false)!=item["key"]:
                    equal=false
                    if first_mismatch.is_empty():
                        first_mismatch="batched source "+str(path)
                    break
            elif old[1]!=now[1]:
                equal=false
                if first_mismatch.is_empty():
                    first_mismatch="unbatched visibility "+str(path)
                break
        if not equal:
            invalid+=1
    if faction==0:
        await capture_fixed(model,label+"-candidate",geometry)
    var saved: int=result["hidden"].size()-result["instances"].size()
    clear_experiment(result)
    var restored: bool=reset_fixed(model,role,stage) and snapshot(model)==initial
    check(restored,"fresh plan teardown restores living damage")
    validation.append({"role":role,"stage":stage,"faction":faction,"samples":steps.size(),"invalid_samples":invalid,"first_mismatch":first_mismatch,"saved_render_nodes":saved,"setup_us":setup_us,"restored":restored})
    model.free()

func _run() -> void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PLAN_OUT))==OK,"output")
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
    for role: String in ["ew","logistics"]:
        var hp: int=int(Arsenal.profile(role)["hp"])
        for health: int in [hp,hp-2,hp-4,1]:
            var stage: int=Preview.damage_stage(role,health)
            var groups: Array=prepare_plan(role,health)
            plans["%s-d%d"%[role,stage]]=groups
            for faction in range(8):
                await validate_fresh(role,health,faction,groups)
    check(plans.size()==8 and validation.size()==64,"complete static plan matrix")
    var file:=FileAccess.open(PLAN_OUT.path_join("plan.json"),FileAccess.WRITE)
    if file==null:
        quit(1)
        return
    file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"diagnosis_only":true,"failures":failures,"plans":plans,"validation":validation,"excluded_damage_paths":excluded_damage_paths.keys(),"limits":["Static plan generated in QA for each living damage stage, eight palettes.","Fixed HP during sampled poses; no confirmed-order playback or HP transition certified.","Do not use a plan on a different source or damage stage.","No per-spawn pose training in the plan application; original nodes retained.","No production, Android or FPS certification."]},"  ")+"\n")
    file.close()
    viewport.free()
    if failures>0:
        quit(1)
        return
    print("PASS SUPPORT STATIC PLAN: eight plans, 64 fresh rigs and 1792 holdout poses")
    quit(0)
