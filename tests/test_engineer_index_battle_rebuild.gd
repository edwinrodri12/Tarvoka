extends SceneTree
# Isolated integration experiment: exercise actual battle renderer, then
# opt in to the verified candidate on its public LOD8 nodes only.
# Does not change production invocation or tactical state.
const Battle=preload("res://scripts/ui/BattleTerrain3D.gd")
const Review=preload("res://scripts/ui/InfantryEngineerLod8IndexReview.gd")
const Accessory=preload("res://scripts/ui/InfantryEngineerLod8AccessoryReview.gd")
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Style=preload("res://scripts/ui/VisualStyle.gd")
const Damage=preload("res://scripts/ui/InfantryFamilyV1.gd")
const V17=preload("res://scripts/ui/InfantryEngineerOuterArmorV17.gd")
const OUT: String="res://build/qa/engineer-index-battle"
var failures: int=0

func _initialize()->void:
    preload("res://tests/reduced_models.gd").units()
    call_deferred("_run")

func check(ok: bool,message: String)->void:
    if not ok:
        failures+=1
        push_error("ENGINEER INDEX BATTLE: "+message)

func _snapshot(model: Node3D)->Dictionary:
    var rows: Dictionary={}
    for node in model.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=node as MeshInstance3D
        if part.mesh==null:
            continue
        var materials: Array[int]=[]
        for surface in range(part.mesh.get_surface_count()):
            var mat: Material=part.get_active_material(surface)
            materials.append(mat.get_instance_id() if mat!=null else 0)
        rows[str(model.get_path_to(part))]={"faces":part.mesh.get_faces(),
            "transform":part.transform,"visible":part.visible,"materials":materials}
    return {"parts":rows,"transform":model.transform,"cell":model.get_meta("cell",null),
        "selected":model.get_meta("selected",false),"faction":model.get_meta("faction",-1)}

func _weak_payload(rows: Dictionary)->Dictionary:
    var count: int=0
    var bytes: int=0
    for row in rows.values():
        var weak: WeakRef=row["ref"] as WeakRef
        if weak.get_ref()!=null:
            count+=1
            bytes+=int(row["bytes"])
    return {"count":count,"encoded_bytes":bytes}

func _plan_unchanged(plan: Dictionary)->bool:
    for entry in plan["entries"]:
        var part: MeshInstance3D=entry["part"] as MeshInstance3D
        if not is_instance_valid(part) or part.mesh!=entry["before"]:
            return false
    return true

func _reject_unknown_aliases(model: Node3D,plan: Dictionary)->int:
    var first: Dictionary=plan["entries"][0]
    var part: MeshInstance3D=first["part"] as MeshInstance3D
    var original: ArrayMesh=first["before"] as ArrayMesh
    var before: Dictionary=_snapshot(model)
    var rig:=Node3D.new()
    rig.name="QAUnknownAliasRig"
    model.add_child(rig)
    var cases: Array[Dictionary]=[
        {"node":model,"key":"qa_root_alias","value":{"nested":[{"mesh":original}]}},
        {"node":rig,"key":"qa_rig_alias","value":[original]},
        {"node":part,"key":"qa_nested_alias","value":{"unknown":{"data":[original]}}},
        {"node":part,"key":"qa_key_alias","value":{original:"reference in dictionary key"}}]
    var count: int=0
    for row in cases:
        var owner: Node=row["node"] as Node
        var key: String=row["key"]
        owner.set_meta(key,row["value"])
        var rejected: bool=Review.install_aliases(model,plan).is_empty()
        var unchanged: bool=_plan_unchanged(plan) and _snapshot(model)==before and owner.get_meta(key)==row["value"]
        check(rejected and unchanged,"unknown alias refused atomically: "+key)
        if rejected and unchanged:
            count+=1
        owner.remove_meta(key)
    # A supported slot must not silently retain additional nested aliases.
    for entry in plan["entries"]:
        var target: MeshInstance3D=entry["part"] as MeshInstance3D
        var found: bool=false
        for key in Review.ALIAS_META:
            if not target.has_meta(key):
                continue
            var raw: Variant=target.get_meta(key)
            if not raw is Dictionary or raw.get("mesh")!=entry["before"]:
                continue
            var changed: Dictionary=raw.duplicate()
            changed["qa_extra_alias"]=[entry["before"]]
            target.set_meta(key,changed)
            var rejected: bool=Review.install_aliases(model,plan).is_empty()
            var unchanged: bool=_plan_unchanged(plan) and _snapshot(model)==before and target.get_meta(key)==changed
            check(rejected and unchanged,"supported metadata slot with extra alias refused")
            if rejected and unchanged:
                count+=1
            target.set_meta(key,raw)
            found=true
            break
        if found:
            break
    rig.free()
    check(count==5,"all five unknown alias cases rejected")
    return count


func _index_public(parent: Node3D)->Dictionary:
    var models: Array[Node3D]=[]
    var plans: Array[Dictionary]=[]
    var originals: Dictionary={}
    var indexed: Dictionary={}
    var session: Dictionary=Review.new_index_session()
    var started: int=Time.get_ticks_usec()
    for child in parent.get_children():
        if not child is Node3D or not str(child.name).begins_with("Unidad3D_"):
            continue
        if str(child.get_meta("tarvoka_engineer_game_role",""))!="engineer" or int(child.get_meta(Accessory.INSTALLED,0))!=480:
            continue
        var model: Node3D=child as Node3D
        var plan: Dictionary=Review.prepare(model,session)
        if plan.get("entries",[]).is_empty():
            check(false,"eligible public engineer has no candidate")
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
    var prepare_us: int=Time.get_ticks_usec()-started
    var baseline: Dictionary=_weak_payload(originals)
    var initial_indexed: Dictionary=_weak_payload(indexed)
    var rejected_aliases: int=0
    if not models.is_empty():
        rejected_aliases=_reject_unknown_aliases(models[0],plans[0])
    started=Time.get_ticks_usec()
    for i in range(models.size()):
        var before: Dictionary=_snapshot(models[i])
        check(not Review.install_aliases(models[i],plans[i]).is_empty(),"install public model "+str(i))
        check(_snapshot(models[i])==before,"exact public model snapshot "+str(i))
        check(int(models[i].get_meta(Accessory.INSTALLED,0))==480,"preserve prior accessory optimization")
    var install_us: int=Time.get_ticks_usec()-started
    var stats: Dictionary={}
    for key in ["hits","misses","entries","scratch_bytes"]:
        stats[key]=session[key]
    plans.clear()
    session.clear()
    return {"models":models,"originals":originals,"indexed":indexed,"baseline":baseline,
        "initial_indexed":initial_indexed,"prepare_us":prepare_us,"install_us":install_us,"session":stats,"rejected_aliases":rejected_aliases}

func _fixture(round_index: int)->Dictionary:
    var cells: Dictionary={}
    var units: Array[Dictionary]=[]
    for i in range(9):
        var cell:=Vector2i(i%3,i/3)
        cells[cell]={"kind":"plain","visible":true,"seen":true,"details":true}
        units.append({"id":"g05_%d"%i,"role":"engineer","faction":i%2,"hp":10,"pos":cell})
    var hidden_cell:=Vector2i(0,3)
    var dead_cell:=Vector2i(1,3)
    cells[hidden_cell]={"kind":"plain","visible":false,"seen":true,"details":false}
    cells[dead_cell]={"kind":"plain","visible":true,"seen":true,"details":true}
    units.append({"id":"hidden","role":"engineer","faction":1,"hp":10,"pos":hidden_cell})
    units.append({"id":"dead","role":"engineer","faction":1,"hp":0,"pos":dead_cell})
    var f0: int=(round_index*2)%8
    var f1: int=(f0+5)%8
    var state: Dictionary={"units":units,"visual_factions":{"0":Style.FACTIONS[f0]["key"],"1":Style.FACTIONS[f1]["key"]}}
    return {"state":state,"cells":cells,"factions":[f0,f1],"selected":"g05_%d"%round_index}

func _rebuild(round_index: int)->Dictionary:
    var fixture: Dictionary=_fixture(round_index)
    var state: Dictionary=fixture["state"]
    var cells: Dictionary=fixture["cells"]
    var saved_state: Dictionary=state.duplicate(true)
    var saved_cells: Dictionary=cells.duplicate(true)
    var parent:=Node3D.new()
    root.add_child(parent)
    var started: int=Time.get_ticks_usec()
    var public_report: Dictionary=Battle._make_units(parent,state,cells,fixture["selected"],0)
    var factory_us: int=Time.get_ticks_usec()-started
    check(int(public_report.get("visible",-1))==9 and int(public_report.get("detailed",-1))==Battle.MAX_DETAILED_UNITS and int(public_report.get("hidden_enemies",-1))==1,"public renderer budget")
    check(not parent.has_node("Unidad3D_hidden") and not parent.has_node("Unidad3D_dead"),"hidden/dead excluded")
    var fallback: Node3D=parent.get_node_or_null("Unidad3D_g05_8") as Node3D
    if fallback==null:
        parent.free()
        check(false,"existing fallback missing")
        return {}
    var fallback_before: Dictionary=_snapshot(fallback)
    var probe: Dictionary=_index_public(parent)
    var models: Array=probe["models"]
    check(models.size()==8 and int(probe["session"]["hits"])>0,"eight eligible real units share exact geometry")
    if models.size()!=8:
        parent.free()
        return {}
    for i in range(models.size()):
        var model: Node3D=models[i] as Node3D
        check(int(model.get_meta("tarvoka_engineer_visual_faction",-1))==int(fixture["factions"][i%2]),"mapped visual faction "+str(i))
        check(bool(model.get_meta("selected",false))==(str(model.name)=="Unidad3D_"+str(fixture["selected"])),"selection preserved "+str(i))
    check(_snapshot(fallback)==fallback_before and not fallback.has_meta(Accessory.INSTALLED),"ninth fallback untouched")
    await process_frame
    await process_frame
    var originals: Dictionary=_weak_payload(probe["originals"])
    var indexed: Dictionary=_weak_payload(probe["indexed"])
    var baseline: int=int(probe["baseline"]["encoded_bytes"])
    var total: int=int(originals["encoded_bytes"])+int(indexed["encoded_bytes"])
    check(indexed==probe["initial_indexed"] and total<baseline,"net selected buffer saving after plan release")
    var first: Node3D=models[0] as Node3D
    var second: Node3D=models[1] as Node3D
    var survivor: Dictionary=_snapshot(second)
    var isolation: int=0
    for stage in range(1,5):
        check(Damage.set_damage(first,stage),"D%d"%stage)
        check(Models.pose_model("infantry_engineer",first,"move",0.375),"damaged movement")
        var unchanged: bool=_snapshot(second)==survivor and Damage.damage_stage(second)==0
        check(unchanged,"other public faction unchanged")
        if unchanged:
            isolation+=1
    Models.restore_model_pose("infantry_engineer",first)
    check(V17.show_finish(first,false) and V17.show_finish(first,true),"historical comparison")
    first.free()
    check(_snapshot(second)==survivor,"surviving public unit unchanged")
    check(state==saved_state and cells==saved_cells,"state and visibility read-only")
    parent.free()
    await process_frame
    await process_frame
    var released: Dictionary=_weak_payload(probe["indexed"])
    check(int(released["count"])==0 and int(released["encoded_bytes"])==0,"no indexed resources retained after map free")
    return {"round":round_index,"factions":fixture["factions"],"factory_us":factory_us,
        "prepare_us":probe["prepare_us"],"install_us":probe["install_us"],"session":probe["session"],
        "baseline_encoded_bytes":baseline,"live_encoded_bytes":total,"saved_encoded_bytes":baseline-total,
        "damage_isolation_checks":isolation,"rejected_unknown_aliases":probe["rejected_aliases"],"indexed_after_free":released,"public_report":public_report,
        "scope":"host diagnostic timings and selected encoded buffers; not Android RAM or FPS"}

func _run()->void:
    var rows: Array[Dictionary]=[]
    for i in range(3):
        var row: Dictionary=await _rebuild(i)
        check(not row.is_empty(),"complete actual map rebuild receipt")
        if not row.is_empty():
            rows.append(row)
            print("ENGINEER INDEX MAP ",JSON.stringify(row))
    check(rows.size()==3,"three complete rebuild cycles")
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output directory")
    var file: FileAccess=FileAccess.open(OUT+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"write rebuild receipt")
    if file!=null:
        file.store_string(JSON.stringify({"schema":1,"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows},"  "))
        file.close()
    if failures>0:
        quit(1)
    else:
        print("PASS ENGINEER INDEX BATTLE: three real map rebuilds; fog and selection preserved")
        quit(0)
