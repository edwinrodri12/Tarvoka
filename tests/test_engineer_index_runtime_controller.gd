extends "res://tests/test_engineer_index_battle_rebuild.gd"

const Controller=preload("res://scripts/ui/InfantryEngineerBattleIndexController.gd")
const RUNTIME_OUT: String="res://build/qa/engineer-index-runtime"
var controller=Controller.new()

func _public_scene(round_index: int, count: int)->Dictionary:
    var fixture: Dictionary=_fixture(round_index)
    var state: Dictionary=fixture["state"]
    var cells: Dictionary=fixture["cells"]
    var units: Array=state["units"]
    var reduced: Array[Dictionary]=[]
    for i in range(count):
        reduced.append(units[i])
    reduced.append(units[9])
    reduced.append(units[10])
    state["units"]=reduced
    var before: Dictionary=state.duplicate(true)
    var before_cells: Dictionary=cells.duplicate(true)
    var scene:=Node3D.new()
    root.add_child(scene)
    var stats: Dictionary=Battle._make_units(scene,state,cells,"g05_0",0)
    check(int(stats["visible"])==count and int(stats["hidden_enemies"])==1,"runtime public scene population")
    check(not scene.has_node("Unidad3D_hidden") and not scene.has_node("Unidad3D_dead"),"runtime fog and dead exclusion")
    return {"scene":scene,"state":state,"cells":cells,"before":before,"before_cells":before_cells}

func _public_snapshots(scene: Node3D)->Dictionary:
    var out: Dictionary={}
    for child in scene.get_children():
        if child is Node3D:
            out[str(child.name)]=_snapshot(child as Node3D)
    return out

func _run_until_idle()->int:
    var frames: int=0
    while controller.pending() and frames<1000:
        controller.step()
        frames+=1
        await process_frame
    check(not controller.pending(),"bounded controller completion")
    return frames

func _model_mesh_refs(scene: Node3D)->Dictionary:
    var refs: Dictionary={}
    for item in scene.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        if part.mesh is ArrayMesh and part.mesh.get_surface_count()==1 and part.mesh.surface_get_array_index_len(0)>0:
            var mesh: ArrayMesh=part.mesh as ArrayMesh
            var identity: int=mesh.get_instance_id()
            if not refs.has(identity):
                refs[identity]={"ref":weakref(mesh),"bytes":Review.payload(mesh)}
    return refs

func _run()->void:
    var rows: Array[Dictionary]=[]
    # No work or cache on sparse maps; real 1/2-unit geometry stays intact.
    for count in [1,2]:
        var fixture: Dictionary=_public_scene(0,count)
        var scene: Node3D=fixture["scene"]
        var before: Dictionary=_public_snapshots(scene)
        var row: Dictionary=controller.attach(scene)
        controller.step()
        check(row["policy"]=="skip" and not controller.pending() and controller._session.is_empty(),"sparse policy bypass")
        check(_public_snapshots(scene)==before,"sparse geometry unchanged")
        rows.append({"kind":"sparse","receipt":row})
        scene.free()
        controller.close()
    # Eight actual visible detailed models; ninth is unchanged fallback.
    # Rebuild while incomplete, then let a new generation finish.
    var stale: Dictionary=_public_scene(0,9)
    var old: Node3D=stale["scene"]
    var old_snapshot: Dictionary=_public_snapshots(old)
    controller.attach(old)
    controller.step()
    controller.step()
    check(controller.pending(),"real pending generation")
    controller.detach_for_rebuild()
    check(not controller.pending() and _public_snapshots(old)==old_snapshot,"cancel before first atomic install")
    old.free()
    for round_index in range(2):
        var fixture: Dictionary=_public_scene(round_index,9)
        var scene: Node3D=fixture["scene"]
        var before: Dictionary=_public_snapshots(scene)
        var row: Dictionary=controller.attach(scene)
        check(row["eligible"]==8 and row["policy"]=="dense","actual eight detailed eligible actors")
        var frames: int=await _run_until_idle()
        row=controller.receipt()
        check(row["installed"]==8 and row["rejected"]==0 and row["steps"]>8,"all dense actors incrementally installed")
        check(_public_snapshots(scene)==before,"all model geometry/material/transform/selection snapshots unchanged")
        for i in range(8):
            var model: Node3D=scene.get_node("Unidad3D_g05_%d"%i) as Node3D
            check(bool(model.get_meta(Controller.INSTALLED,false)),"actual installed actor marker")
        check(not scene.get_node("Unidad3D_g05_8").has_meta(Controller.INSTALLED),"fallback not optimized")
        check(fixture["state"]==fixture["before"] and fixture["cells"]==fixture["before_cells"],"authoritative state and fog unchanged")
        if round_index==1:
            check(row["misses"]==0 and row["hits"]>0,"warm map exact cache hits")
        row["frames"]=frames
        rows.append({"kind":"dense","receipt":row})
        # Track only resources held by this scoped index cache.
        var indexed: Dictionary={}
        for bucket in controller._session["buckets"].values():
            for entry in bucket:
                var mesh: ArrayMesh=entry["mesh"] as ArrayMesh
                indexed[mesh.get_instance_id()]={"ref":weakref(mesh),"bytes":Review.payload(mesh)}
        if round_index==0:
            controller.detach_for_rebuild()
            scene.free()
            check(int(_weak_payload(indexed)["count"])>0,"bounded cache retained for next dense map")
        else:
            # Let step detect the freed scene even after pending work ended.
            scene.free()
            controller.step()
            await process_frame
            await process_frame
            check(controller._session.is_empty() and _weak_payload(indexed)=={"count":0,"encoded_bytes":0},"idle stale-scene cleanup releases cache")
    # Free a queued actor and hide another while preparing a dense map.
    var fixture: Dictionary=_public_scene(0,8)
    var scene: Node3D=fixture["scene"]
    controller.attach(scene)
    controller.step()
    var first: Node3D=scene.get_node("Unidad3D_g05_0") as Node3D
    first.hide()
    controller.step()
    first.show()
    var second: Node3D=scene.get_node("Unidad3D_g05_1") as Node3D
    second.free()
    var cancelled_frames: int=await _run_until_idle()
    var interrupted: Dictionary=controller.receipt()
    check(int(interrupted["rejected"])==2 and int(interrupted["installed"])==6 and not first.has_meta(Controller.INSTALLED),"hidden and freed work rejected")
    interrupted["frames"]=cancelled_frames
    rows.append({"kind":"interrupted","receipt":interrupted})
    controller.close()
    scene.free()
    check(controller._session.is_empty() and not controller.pending(),"explicit close releases controller")
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(RUNTIME_OUT))==OK,"runtime receipt folder")
    var file: FileAccess=FileAccess.open(RUNTIME_OUT+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"runtime receipt file")
    if file!=null:
        file.store_string(JSON.stringify({"schema":1,"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows},"  "))
        file.close()
    print("ENGINEER RUNTIME CONTROLLER ",JSON.stringify(rows))
    if failures>0:
        quit(1)
    else:
        print("PASS ENGINEER INDEX RUNTIME: dense/sparse, warm rebuild, stale and close cancellation")
        quit(0)
