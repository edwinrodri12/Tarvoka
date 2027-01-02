extends RefCounted
class_name TarvokaEngineerBattleIndexController

# Visual-only opt-in controller owned by one battle view. No global cache,
# authoritative state, hidden unit discovery, or asynchronous worker.
const Review=preload("res://scripts/ui/InfantryEngineerLod8IndexReview.gd")
const Accessory=preload("res://scripts/ui/InfantryEngineerLod8AccessoryReview.gd")
const MIN_DENSE: int=4
const MAX_DETAILED: int=8
const STEP_SLOTS: int=7
const STEP_SOFT_US: int=2000
const INTERACTION_SETTLE_FRAMES: int=3
const INSTALLED: String="tarvoka_engineer_index_installed"
var _scene: WeakRef
var _queue: Array[WeakRef]=[]
var _work: Dictionary={}
var _session: Dictionary={}
var _current: WeakRef
var _receipt: Dictionary={}
var _generation: int=0
var _settle_frames: int=0

# A ready-made engineer (UnitArtShelf.gd) is a single mesh, shared by all.
func _eligible(model: Node3D,scene: Node3D)->bool:
    return is_instance_valid(model) and not model.has_meta(&"unit_art") and not model.is_queued_for_deletion() and model.get_parent()==scene and model.is_visible_in_tree() and str(model.name).begins_with("Unidad3D_") and str(model.get_meta("tarvoka_engineer_game_role",""))=="engineer" and int(model.get_meta("tarvoka_infantry_lod",0))==8 and int(model.get_meta(Accessory.INSTALLED,0))==Accessory.EXPECTED_SAVING and Review._eligible(model)

func _active_scene()->Node3D:
    if _scene==null:
        return null
    var scene: Node3D=_scene.get_ref() as Node3D
    if not is_instance_valid(scene) or scene.is_queued_for_deletion() or not scene.is_inside_tree() or not scene.is_visible_in_tree():
        return null
    return scene

func _cancel_work()->void:
    if not _work.is_empty():
        Review.cancel_prepare(_work)
    _queue.clear()
    _current=null
    _scene=null
    _settle_frames=0

# Before a view frees/replaces its tree, cancel private unfinished work.
# Retain the bounded session only for another dense map in this view.
func detach_for_rebuild()->void:
    _generation+=1
    _cancel_work()
    _receipt={}

func close()->void:
    detach_for_rebuild()
    _session.clear()

func attach(scene: Node3D)->Dictionary:
    detach_for_rebuild()
    if not is_instance_valid(scene) or scene.is_queued_for_deletion() or not scene.is_inside_tree() or not scene.is_visible_in_tree():
        _session.clear()
        return {}
    var visible: Array[Node3D]=[]
    for child in scene.get_children():
        if child is Node3D and _eligible(child as Node3D,scene):
            visible.append(child as Node3D)
    _receipt={"generation":_generation,"eligible":visible.size(),"installed":0,"rejected":0,
        "steps":0,"processed_slots":0,"peak_begin_us":0,"peak_prepare_us":0,"peak_finish_install_us":0,
        "interaction_paused_frames":0,"settle_paused_frames":0,
        "policy":"dense" if visible.size()>=MIN_DENSE and visible.size()<=MAX_DETAILED else "skip"}
    # Sparse maps do not subsidize a retained raw-snapshot cache.
    # Fail closed if the actual battle detail budget ever changes.
    if visible.size()<MIN_DENSE or visible.size()>MAX_DETAILED:
        _session.clear()
        return _receipt.duplicate(true)
    _scene=weakref(scene)
    if _session.is_empty():
        _session=Review.new_index_session()
    _receipt["start_hits"]=int(_session["hits"])
    _receipt["start_misses"]=int(_session["misses"])
    for model in visible:
        if not bool(model.get_meta(INSTALLED,false)):
            _queue.append(weakref(model))
    return receipt()

func pending()->bool:
    return not _queue.is_empty() or not _work.is_empty()

func receipt()->Dictionary:
    var out: Dictionary=_receipt.duplicate(true)
    if not _session.is_empty() and not out.is_empty():
        out["hits"]=int(_session["hits"])-int(out.get("start_hits",0))
        out["misses"]=int(_session["misses"])-int(out.get("start_misses",0))
        out["cache_entries"]=int(_session["entries"])
        out["scratch_bytes"]=int(_session["scratch_bytes"])
    out["pending"]=pending()
    return out

func _reject_current()->void:
    Review.cancel_prepare(_work)
    _current=null
    _receipt["rejected"]=int(_receipt.get("rejected",0))+1

# Exactly one incremental preparation step or one finish/install per call.
# Finishing is deliberately on a separate frame; its validation/install
# is atomic and measured independently, not subject to a hard deadline.
func step(interaction_busy: bool=false)->void:
    if _scene==null:
        return
    var scene: Node3D=_active_scene()
    if scene==null:
        close()
        return
    if not pending():
        return
    # Never spend conversion/atomic-install CPU during gestures or
    # authoritative order playback. Still validate the scene above so
    # interaction cannot keep a freed scene or its cache alive.
    if interaction_busy:
        _settle_frames=INTERACTION_SETTLE_FRAMES
        _receipt["interaction_paused_frames"]=int(_receipt.get("interaction_paused_frames",0))+1
        return
    if _settle_frames>0:
        _settle_frames-=1
        _receipt["settle_paused_frames"]=int(_receipt.get("settle_paused_frames",0))+1
        return
    if _work.is_empty():
        var handle: WeakRef=_queue.pop_front()
        var model: Node3D=handle.get_ref() as Node3D
        if not _eligible(model,scene) or bool(model.get_meta(INSTALLED,false)):
            _reject_current()
            return
        var started: int=Time.get_ticks_usec()
        _work=Review.begin_prepare(model,_session)
        _receipt["peak_begin_us"]=maxi(int(_receipt["peak_begin_us"]),Time.get_ticks_usec()-started)
        if _work.is_empty():
            _reject_current()
            return
        _current=handle
        return
    var current: Node3D=_current.get_ref() as Node3D if _current!=null else null
    if not _eligible(current,scene) or bool(current.get_meta(INSTALLED,false)):
        _reject_current()
        return
    if bool(_work.get("done",false)):
        var started: int=Time.get_ticks_usec()
        var plan: Dictionary=Review.finish_prepare(_work)
        var result: Dictionary={}
        if not plan.is_empty():
            result=Review.install_aliases(current,plan)
        if result.is_empty():
            _reject_current()
        else:
            current.set_meta(INSTALLED,true)
            _receipt["installed"]=int(_receipt["installed"])+1
            _current=null
        _receipt["peak_finish_install_us"]=maxi(int(_receipt["peak_finish_install_us"]),Time.get_ticks_usec()-started)
        return
    var start: int=Time.get_ticks_usec()
    var progress: Dictionary=Review.advance_prepare(_work,STEP_SLOTS,STEP_SOFT_US)
    _receipt["steps"]=int(_receipt["steps"])+1
    _receipt["processed_slots"]=int(_receipt["processed_slots"])+int(progress["processed"])
    _receipt["peak_prepare_us"]=maxi(int(_receipt["peak_prepare_us"]),Time.get_ticks_usec()-start)
    if progress["status"]=="cancelled":
        _reject_current()
