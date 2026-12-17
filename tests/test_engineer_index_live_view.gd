extends "res://tests/test_engineer_index_battle_rebuild.gd"

const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Context=preload("res://scripts/ui/G11BattleContextV25.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Identity=preload("res://scripts/ui/FactionIdentity.gd")
const Biomes=preload("res://scripts/ui/WinterBattleBiome.gd")
const Controller=preload("res://scripts/ui/InfantryEngineerBattleIndexController.gd")
const VIEW_OUT: String="res://build/qa/engineer-index-live-view"

func _live_state(count: int, round_index: int=0)->Dictionary:
    var state: Dictionary=Context.make_state(0,Biomes.TEMPERATE)
    var units: Array[Dictionary]=[]
    for i in range(count):
        units.append(Roles.make_unit("G05-L%d"%i,0,Vector2i(1+i%4,1+i/4),"engineer"))
    state["units"]=units
    state[Identity.STATE_FIELD]={"0":Style.FACTIONS[(round_index*2)%8]["key"],
        "1":Style.FACTIONS[(round_index*2+5)%8]["key"]}
    return state

func _engineer_snapshots(scene: Node3D)->Dictionary:
    var rows: Dictionary={}
    for child in scene.get_children():
        if child is Node3D and str(child.name).begins_with("Unidad3D_G05-L"):
            rows[str(child.name)]=_snapshot(child as Node3D)
    return rows

func _cache_refs(view: Control)->Dictionary:
    var refs: Dictionary={}
    for bucket in view._engineer_index._session["buckets"].values():
        for entry in bucket:
            var mesh: ArrayMesh=entry["mesh"] as ArrayMesh
            refs[mesh.get_instance_id()]={"ref":weakref(mesh),"bytes":Review.payload(mesh)}
    return refs

func _wait_for_view(view: Control)->int:
    # Exercise the actual Control._process hook. Disable viewport drawing
    # during the long scheduling proof, not the controller or the scene.
    # Raster equivalence is certified separately by the native 76 PNG gate.
    view.preview.render_target_update_mode=SubViewport.UPDATE_DISABLED
    var frames: int=0
    while bool(view.engineer_index_receipt().get("pending",false)) and frames<1000:
        await process_frame
        frames+=1
    check(not bool(view.engineer_index_receipt().get("pending",false)),"live view completes bounded work")
    return frames

func _run()->void:
    var rows: Array[Dictionary]=[]
    var view: Control=View.new()
    root.add_child(view)
    await process_frame
    check(view._engineer_index_enabled==OS.has_feature("android"),"Android-only default")
    view.set_engineer_index_enabled(true)
    var sparse: Dictionary=_live_state(2)
    check(view.open_from_state(sparse,"G05-L0",0,false),"open real sparse view")
    if view._scene==null:
        quit(1)
        return
    check(view.engineer_index_receipt().get("policy","")=="skip" and view._engineer_index._session.is_empty(),"actual sparse path bypasses index")
    var sparse_before: Dictionary=_engineer_snapshots(view._scene)
    await _wait_for_view(view)
    check(_engineer_snapshots(view._scene)==sparse_before,"sparse geometry remains identical")
    rows.append({"kind":"sparse","receipt":view.engineer_index_receipt()})
    var refs: Dictionary={}
    for round_index in range(2):
        var state: Dictionary=_live_state(9,round_index)
        var saved: Dictionary=state.duplicate(true)
        var previous: WeakRef=weakref(view._scene)
        check(view.open_from_state(state,"G05-L0",0,false),"open real dense view")
        check(previous.get_ref()==null,"old live scene freed synchronously")
        if view._scene==null:
            quit(1)
            return
        var before: Dictionary=_engineer_snapshots(view._scene)
        check(before.size()==9,"actual nine public engineers")
        var initial: Dictionary=view.engineer_index_receipt()
        check(initial.get("eligible",0)==8 and initial.get("policy","")=="dense" and initial.get("pending",false),"real view scheduled eight detailed actors")
        # Invalid input must not cancel valid current work.
        check(not view.open_from_state({"terrain":[]},"",0,false),"invalid rebuild rejected")
        check(view.engineer_index_receipt().get("generation",-1)==initial.get("generation",-2),"invalid rebuild preserves generation")
        if round_index==0:
            # Hold a real view gesture while its work is pending, using
            # the same fields consumed by the production input handler.
            # A resize legitimately cancels any held gesture; let the first
            # layout of the laid-out view settle before holding one.
            var settle: int=0
            while view._last_input_extent!=view.holder.size and settle<30:
                await process_frame
                settle+=1
            check(view._last_input_extent==view.holder.size,"view layout settled before gesture")
            view.preview.render_target_update_mode=SubViewport.UPDATE_DISABLED
            view._mouse_down=true
            var frozen: Dictionary=view.engineer_index_receipt()
            for i in range(5):
                await process_frame
            var paused: Dictionary=view.engineer_index_receipt()
            check(paused["processed_slots"]==frozen["processed_slots"] and paused["installed"]==frozen["installed"],"mouse interaction pauses all optimization")
            check(int(paused["interaction_paused_frames"])>=4,"actual process hook records mouse pause")
            view._mouse_down=false
            view._touch_points={0:Vector2(120,120),1:Vector2(180,120)}
            for i in range(4):
                await process_frame
            var touch_paused: Dictionary=view.engineer_index_receipt()
            check(touch_paused["processed_slots"]==frozen["processed_slots"] and touch_paused["installed"]==frozen["installed"],"multitouch interaction pauses all optimization")
            view._touch_points.clear()
            view._order_quote={"qa_pending":true}
            for i in range(4):
                await process_frame
            var order_paused: Dictionary=view.engineer_index_receipt()
            check(order_paused["processed_slots"]==frozen["processed_slots"] and order_paused["installed"]==frozen["installed"],"pending order pauses background work")
            view._order_quote.clear()
            # The next few frames are reserved for settling after input.
            for i in range(2):
                await process_frame
            var settling: Dictionary=view.engineer_index_receipt()
            check(settling["processed_slots"]==frozen["processed_slots"],"settling frames do not process geometry")
        var frames: int=await _wait_for_view(view)
        var receipt: Dictionary=view.engineer_index_receipt()
        check(int(receipt.get("installed",0))==8 and int(receipt.get("rejected",-1))==0,"actual live view installs all eight")
        if round_index==0:
            check(int(receipt["interaction_paused_frames"])>=10 and int(receipt["settle_paused_frames"])==Controller.INTERACTION_SETTLE_FRAMES,"gesture pause and resume measured")
        check(_engineer_snapshots(view._scene)==before,"full live view geometry/material/selection unchanged")
        check(state==saved,"live view never changes game state")
        for i in range(8):
            var actor: Node3D=view._scene.get_node_or_null("Unidad3D_G05-L%d"%i) as Node3D
            check(actor!=null and bool(actor.get_meta(Controller.INSTALLED,false)),"installed actual public actor")
        var fallback: Node3D=view._scene.get_node_or_null("Unidad3D_G05-L8") as Node3D
        check(fallback!=null and not fallback.has_meta(Controller.INSTALLED),"actual fallback untouched")
        if round_index==1:
            check(int(receipt.get("misses",-1))==0 and int(receipt.get("hits",0))>0,"warm live rebuild exact cache hits")
        refs.merge(_cache_refs(view))
        receipt["frames"]=frames
        rows.append({"kind":"dense","receipt":receipt})
    # Rebuild into a sparse map; retained cache must be released, not
    # carried through the sparse policy. No stale index markers appear.
    check(view.open_from_state(sparse,"G05-L0",0,false),"dense to sparse real rebuild")
    await process_frame
    await process_frame
    check(view._engineer_index._session.is_empty() and _weak_payload(refs)=={"count":0,"encoded_bytes":0},"sparse transition releases dense cache")
    # Toggle off while a new real generation is pending.
    var dense: Dictionary=_live_state(8)
    check(view.open_from_state(dense,"G05-L0",0,false),"open cancellation fixture")
    view.preview.render_target_update_mode=SubViewport.UPDATE_DISABLED
    check(view.engineer_index_receipt().get("pending",false),"real pending work before disable")
    view.set_engineer_index_enabled(false)
    check(not view.engineer_index_receipt().get("pending",true) and view._engineer_index._session.is_empty(),"disable cancels and drops cache")
    for actor in view._scene.get_children():
        check(not actor.has_meta(Controller.INSTALLED),"no stale install after disable")
    view.set_engineer_index_enabled(true)
    check(view.engineer_index_receipt().get("pending",false),"re-enable attaches actual current scene")
    var closing: WeakRef=weakref(view._scene)
    view.close_view(false)
    await process_frame
    await process_frame
    check(closing.get_ref()==null and not view.visible and view._engineer_index._session.is_empty() and not view.engineer_index_receipt().get("pending",true),"close frees scene and cancels pending work")
    view.free()
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(VIEW_OUT))==OK,"live view output directory")
    var file: FileAccess=FileAccess.open(VIEW_OUT+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"live view receipt file")
    if file!=null:
        file.store_string(JSON.stringify({"schema":1,"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),
            "rows":rows,"scope":"actual Control lifecycle; Linux opt-in; not Android FPS; viewport drawing disabled during scheduling test"},"  "))
        file.close()
    print("ENGINEER INDEX LIVE VIEW ",JSON.stringify(rows))
    if failures>0:
        quit(1)
    else:
        print("PASS ENGINEER INDEX LIVE VIEW: real Android-path lifecycle, dense/sparse, warm and cancellation")
        quit(0)
