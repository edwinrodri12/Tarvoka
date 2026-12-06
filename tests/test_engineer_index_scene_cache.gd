extends "res://tests/test_engineer_index_battle_rebuild.gd"

# Experimental scoped cache, not a production invocation. Count the
# conservative scratch snapshot cost as well as all live selected meshes.
const CACHE_OUT: String="res://build/qa/engineer-index-scene-cache"
var cache: Dictionary={}
var all_indexed: Dictionary={}

func _index_cache_batch(parent: Node3D)->Dictionary:
    var models: Array[Node3D]=[]
    var plans: Array[Dictionary]=[]
    var originals: Dictionary={}
    var indexed: Dictionary={}
    var hits_before: int=int(cache["hits"])
    var misses_before: int=int(cache["misses"])
    var start: int=Time.get_ticks_usec()
    for child in parent.get_children():
        if not child is Node3D or not child.is_visible_in_tree():
            continue
        if str(child.get_meta("tarvoka_engineer_game_role",""))!="engineer" or int(child.get_meta(Accessory.INSTALLED,0))!=480:
            continue
        var model: Node3D=child as Node3D
        var plan: Dictionary=Review.prepare(model,cache)
        if plan.get("entries",[]).is_empty():
            check(false,"eligible cache model must prepare")
            continue
        models.append(model)
        plans.append(plan)
        for entry in plan["entries"]:
            for key in ["before","after"]:
                var mesh: ArrayMesh=entry[key] as ArrayMesh
                var target: Dictionary=originals if key=="before" else indexed
                var identity: int=mesh.get_instance_id()
                if not target.has(identity):
                    target[identity]={"ref":weakref(mesh),"bytes":Review.payload(mesh)}
    var prepare_us: int=Time.get_ticks_usec()-start
    var baseline: Dictionary=_weak_payload(originals)
    var installed: int=0
    var install_us: int=0
    for i in range(models.size()):
        var before: Dictionary=_snapshot(models[i])
        start=Time.get_ticks_usec()
        var result: Dictionary=Review.install_aliases(models[i],plans[i])
        install_us+=Time.get_ticks_usec()-start
        check(not result.is_empty(),"guarded cache install")
        if not result.is_empty():
            installed+=1
        check(_snapshot(models[i])==before,"cache installation preserves actual faces and materials")
    all_indexed.merge(indexed)
    return {"models":models,"originals":originals,"indexed":indexed,"baseline":baseline,
        "hits":int(cache["hits"])-hits_before,"misses":int(cache["misses"])-misses_before,
        "installed":installed,"prepare_us":prepare_us,"install_us":install_us}

func _cache_round(round_index: int,unit_count: int)->Dictionary:
    var fixture: Dictionary=_fixture(round_index)
    var state: Dictionary=fixture["state"]
    var units: Array=state["units"]
    # Keep dead and hidden controls while varying the visible population.
    var reduced: Array[Dictionary]=[]
    for i in range(unit_count):
        reduced.append(units[i])
    reduced.append(units[9])
    reduced.append(units[10])
    state["units"]=reduced
    var cells: Dictionary=fixture["cells"]
    var before_state: Dictionary=state.duplicate(true)
    var before_cells: Dictionary=cells.duplicate(true)
    var parent:=Node3D.new()
    root.add_child(parent)
    var start: int=Time.get_ticks_usec()
    var public_report: Dictionary=Battle._make_units(parent,state,cells,"g05_0",0)
    var factory_us: int=Time.get_ticks_usec()-start
    check(int(public_report.get("visible",-1))==unit_count and int(public_report.get("hidden_enemies",-1))==1,"cache fixture visible count")
    var probe: Dictionary=_index_cache_batch(parent)
    check(int(probe["installed"])==unit_count,"all actual eligible units installed")
    await process_frame
    await process_frame
    var original_live: Dictionary=_weak_payload(probe["originals"])
    var indexed_live: Dictionary=_weak_payload(all_indexed)
    var baseline: int=int(probe["baseline"]["encoded_bytes"])
    var scratch: int=int(cache["scratch_bytes"])
    var conservative: int=int(original_live["encoded_bytes"])+int(indexed_live["encoded_bytes"])+scratch
    check(int(cache["entries"])<=Review.SESSION_MAX_ENTRIES and scratch<=Review.SESSION_MAX_RAW_BYTES,"bounded cache")
    var models: Array=probe["models"]
    if models.size()>=2:
        var first: Node3D=models[0] as Node3D
        var second: Node3D=models[1] as Node3D
        var snapshot: Dictionary=_snapshot(second)
        check(Damage.set_damage(first,3) and Models.pose_model("infantry_engineer",first,"move",0.375),"cache damage transition")
        check(_snapshot(second)==snapshot and Damage.damage_stage(second)==0,"cache cross-faction isolation")
        Models.restore_model_pose("infantry_engineer",first)
    check(state==before_state and cells==before_cells,"cache no gameplay or fog mutation")
    parent.free()
    await process_frame
    await process_frame
    var retained: Dictionary=_weak_payload(all_indexed)
    check(int(retained["count"])<=int(cache["entries"]),"cache owns only bounded indexed resources after map free")
    return {"round":round_index,"units":unit_count,"factions":fixture["factions"],
        "factory_us":factory_us,"prepare_us":probe["prepare_us"],"install_us":probe["install_us"],
        "hits":probe["hits"],"misses":probe["misses"],"entries":cache["entries"],
        "scratch_bytes":scratch,"baseline_encoded_bytes":baseline,
        "original_live":original_live,"indexed_live":indexed_live,"conservative_live_bytes":conservative,
        "conservative_saved_bytes":baseline-conservative,"retained_after_map_free":retained,
        "scope":"selected encoded buffers plus raw cache snapshots, not total memory or Android FPS"}

func _release_cache()->Dictionary:
    cache.clear()
    await process_frame
    await process_frame
    var released: Dictionary=_weak_payload(all_indexed)
    check(released=={"count":0,"encoded_bytes":0},"explicit scene-cache release drops all selected indexed resources")
    all_indexed.clear()
    return released

func _run()->void:
    var rows: Array[Dictionary]=[]
    # Measure one/two/four units independently: do not assume that a
    # persistent cache is beneficial for a sparse map.
    for n in [1,2,4]:
        cache=Review.new_index_session()
        var row: Dictionary=await _cache_round(0,n)
        row["after_cache_clear"]=await _release_cache()
        rows.append(row)
        print("ENGINEER CACHE ",JSON.stringify(row))
    # Reuse across three successive dense map rebuilds, including changes
    # of visual faction. Compare actual time and identity reuse, not FPS.
    cache=Review.new_index_session()
    var dense: Array[Dictionary]=[]
    for i in range(3):
        var row: Dictionary=await _cache_round(i,8)
        dense.append(row)
        check(int(row["conservative_saved_bytes"])>0,"dense cache net selected saving including snapshots")
        if i>0:
            check(int(row["misses"])==0 and int(row["hits"])>0,"warm rebuild reuses exact indexed resources")
            check(row["indexed_live"]==dense[0]["indexed_live"],"no indexed cache growth across faction changes")
        rows.append(row)
        print("ENGINEER CACHE ",JSON.stringify(row))
    var released: Dictionary=await _release_cache()
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE_OUT))==OK,"cache output directory")
    var file: FileAccess=FileAccess.open(CACHE_OUT+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"write cache receipt")
    if file!=null:
        file.store_string(JSON.stringify({"schema":1,"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),
            "rows":rows,"dense_after_cache_clear":released},"  "))
        file.close()
    if failures>0:
        quit(1)
    else:
        print("PASS ENGINEER INDEX SCENE CACHE: six real map builds, bounded lifetime, sparse/dense evidence")
        quit(0)
