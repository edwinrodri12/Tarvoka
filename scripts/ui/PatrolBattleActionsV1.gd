extends Node
class_name TarvokaPatrolBattleActionsV1

# Visual playback of an ALREADY committed order on the existing public
# battle model. No game state, no spawned units, no additional mesh.
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const FLAG := "tarvoka_m01_live_battle_action"
const SfxLease=preload("res://scripts/audio/SfxNativeLeaseV1.gd")
var _sfx_lease:=SfxLease.new()
const MOVE_TIME: float=0.85
const ATTACK_TIME: float=0.95
const SINK_TIME: float=1.7
const WRECK_FLAG := "tarvoka_m01_wreck_visual"
const MAX_WRECKS: int=2
const HIT_TIME: float=0.55
const HIT_FLAG := "tarvoka_m01_hit_visual"
const MAX_HITS: int=2
# Idle smoke/fire only on already public D2/D3 models. Round-robin
# updates avoid increasing mesh/material counts or scanning the board.
const AMBIENT_INTERVAL: float=0.125
const AMBIENT_PERIOD: float=2.4
const AMBIENT_BATCH: int=8
var _model: Node3D
var _kind: String=""
var _elapsed: float=0.0
var _attack_flash_shown: bool=false
var _start: Vector3
var _end: Vector3
var _rest_yaw: float=0.0
var _heading: Vector2i=Vector2i.ZERO
var _wrecks: Array[Dictionary]=[]
var _hits: Array[Dictionary]=[]
var _ambient: Array[Node3D]=[]
var _ambient_cursor: int=0
var _ambient_time: float=0.0
var _ambient_pending: float=0.0

func _ready() -> void:
    var scene: Node=get_parent()
    if scene!=null and bool(scene.get_meta("visual_only",false)):
        for child in scene.get_children():
            if child is Node3D and _public_damaged(child as Node3D):
                _ambient.append(child as Node3D)
    _refresh_processing()

func _public_damaged(model: Node3D) -> bool:
    var scene: Node=get_parent()
    if not is_instance_valid(model) or scene==null or model.get_parent()!=scene or model.is_queued_for_deletion():
        return false
    if not bool(scene.get_meta("visual_only",false)) or not str(model.name).begins_with("Unidad3D_") or not model.has_meta("patrol_art_revision"):
        return false
    var stage: int=int(model.get_meta("patrol_damage",0))
    if stage<2 or stage>=4:
        return false
    var cell: Variant=model.get_meta("cell",null)
    var cells: Dictionary=scene.get_meta("public_cells",{})
    if not cell is Vector2i or not cells.has(cell):
        return false
    var tile: Dictionary=cells[cell]
    return bool(tile.get("seen",false)) and bool(tile.get("visible",false))

func ambient_count() -> int:
    return _ambient.size()

func _refresh_processing() -> void:
    set_process(active() or not _wrecks.is_empty() or not _hits.is_empty() or not _ambient.is_empty())

func advance_ambient(delta: float) -> void:
    if _ambient.is_empty() or not is_finite(delta) or delta<=0.0:
        return
    _ambient_time=fposmod(_ambient_time+fposmod(delta,AMBIENT_PERIOD),AMBIENT_PERIOD)
    _ambient_pending+=minf(delta,AMBIENT_INTERVAL)
    if _ambient_pending<AMBIENT_INTERVAL:
        return
    _ambient_pending=fposmod(_ambient_pending,AMBIENT_INTERVAL)
    var visits: int=mini(_ambient.size(),AMBIENT_BATCH)
    for i in range(visits):
        if _ambient.is_empty():
            break
        var index: int=posmod(_ambient_cursor,_ambient.size())
        var reference: Variant=_ambient[index]
        if not is_instance_valid(reference) or not _public_damaged(reference as Node3D):
            _ambient.remove_at(index)
            _ambient_cursor=index
            continue
        var model: Node3D=reference as Node3D
        _ambient_cursor=(index+1)%_ambient.size()
        # Orders and confirmed impacts retain exclusive control of their
        # effect transforms; the ambient clock resumes after cleanup.
        if (active() and _model==model) or model.has_meta(HIT_FLAG):
            continue
        var cell: Vector2i=model.get_meta("cell")
        var phase: float=fposmod(_ambient_time/AMBIENT_PERIOD+float(cell.x*3+cell.y*5)*0.071,1.0)
        Models.animate_patrol_damage(model,phase)
    _refresh_processing()

# BattleSession returns a destination, not an authoritative route. Only
# interpolate a one-cell confirmed move between two public water cells.
# Longer/unknown routes get the sailing pose at the final position.
static func can_interpolate(cells: Dictionary, origin: Vector2i, target: Vector2i) -> bool:
    var step: Vector2i=target-origin
    if absi(step.x)+absi(step.y)!=1:
        return false
    for cell in [origin,target]:
        var tile: Dictionary=cells.get(cell,{})
        if str(tile.get("kind",""))!="water" or not bool(tile.get("seen",false)) or not bool(tile.get("visible",false)):
            return false
    return true

func active() -> bool:
    return is_instance_valid(_model) and not _model.is_queued_for_deletion()

func play(unit_id: String,kind: String,from_position: Vector3,
        heading: Vector2i=Vector2i(0,-1),translate: bool=false) -> bool:
    if unit_id.is_empty() or kind not in ["move","attack"] or not from_position.is_finite():
        return false
    var scene: Node=get_parent()
    if scene==null or not bool(scene.get_meta("visual_only",false)):
        return false
    var candidate: Node3D=scene.find_child("Unidad3D_"+unit_id,false,false) as Node3D
    if candidate==null or candidate.is_queued_for_deletion() or not candidate.has_meta("patrol_art_revision") or int(candidate.get_meta("patrol_damage",4))>=4:
        return false
    if int(candidate.get_meta("faction",-2))!=int(scene.get_meta("viewer",-1)):
        return false
    stop()
    _model=candidate
    _kind=kind
    _heading=heading
    _end=candidate.position
    _start=from_position if kind=="move" and translate else _end
    _rest_yaw=candidate.rotation.y
    _elapsed=0.0
    _attack_flash_shown=false
    if kind=="move":
        _model.position=_start
        if heading!=Vector2i.ZERO:
            _model.rotation.y=atan2(-float(heading.x),-float(heading.y))
    _model.set_meta(FLAG,kind)
    set_process(true)
    advance(0.0)
    return true

func bind_confirmed_sfx(audio: Node, owner: Control) -> void:
    if active() and _sfx_lease.bind(audio,owner) and _kind=="move":
        _sfx_lease.loop("boat_light",-20.0,MOVE_TIME)

func _exit_tree() -> void:
    _sfx_lease.cancel()
    for entry in _wrecks:
        _cancel_wreck_audio(entry)
    for entry in _hits:
        SfxLease.cancel_record(entry)

func advance(delta: float) -> void:
    _sfx_lease.live()
    if not is_finite(delta) or delta<0.0:
        return
    if not active():
        stop()
        return
    if int(_model.get_meta("patrol_damage",4))>=4:
        stop()
        return
    _elapsed+=maxf(delta,0.0)
    var duration: float=MOVE_TIME if _kind=="move" else ATTACK_TIME
    var t: float=clampf(_elapsed/duration,0.0,1.0)
    # The native flash is visible only in phase (0.02, 0.20).
    # A slow frame must present it once before advancing past that window.
    if _kind=="attack" and not _attack_flash_shown and t>=0.20:
        t=0.10
        _elapsed=duration*t
    if _kind=="attack" and t>0.02 and t<0.20:
        if not _attack_flash_shown:
            _sfx_lease.cue("mounted_mg",-13.0)
        _attack_flash_shown=true
    if _kind=="move":
        _model.position=_start.lerp(_end,t*t*(3.0-2.0*t))
    Models.pose_model("patrol",_model,_kind,t,_heading)
    Models.animate_patrol_damage(_model,t)
    if t>=1.0:
        stop()

func stop() -> void:
    _sfx_lease.cancel()
    if active():
        _model.position=_end
        _model.rotation.y=_rest_yaw
        # A D4 model must never be raised/repaired by action cleanup.
        var stage: int=int(_model.get_meta("patrol_damage",4))
        if stage<4:
            Models.set_patrol_damage(_model,stage)
            Models.restore_model_pose("patrol",_model)
        _model.remove_meta(FLAG)
    _model=null
    _kind=""
    _elapsed=0.0
    _attack_flash_shown=false
    _refresh_processing()

# Consume only a previously displayed, detached model from the confirmed
# attack. No mesh duplication, no lookup of hidden units and no tactical ID.
# Ownership transfers on success only; the caller frees rejected models.
func play_wreck(wreck: Node3D) -> bool:
    var scene: Node=get_parent()
    if not is_instance_valid(wreck) or wreck.is_queued_for_deletion() or wreck.get_parent()!=null or scene==null:
        return false
    if not bool(scene.get_meta("visual_only",false)) or _wrecks.size()>=MAX_WRECKS:
        return false
    if not wreck.has_meta("patrol_art_revision") or wreck.has_meta(WRECK_FLAG) or not str(wreck.name).begins_with("Unidad3D_"):
        return false
    var cell: Variant=wreck.get_meta("cell",null)
    var cells: Dictionary=scene.get_meta("public_cells",{})
    if not cell is Vector2i or not cells.has(cell) or not bool(cells[cell].get("visible",false)) or not bool(cells[cell].get("seen",false)):
        return false
    if scene.has_node(NodePath(str(wreck.name))):
        return false
    wreck.name="EfectoHundimientoM01_"+str(wreck.name).trim_prefix("Unidad3D_")
    for key in ["cell","selected","faction","visual_layer",FLAG]:
        if wreck.has_meta(key):
            wreck.remove_meta(key)
    wreck.set_meta(WRECK_FLAG,true)
    scene.add_child(wreck)
    Models.set_patrol_damage(wreck,4,0.0)
    _wrecks.append({"model":wreck,"elapsed":0.0,"cell":cell,"viewer":int(scene.get_meta("viewer",-1))})
    set_process(true)
    return true

# Transfer only during a confirmed order's visual rebuild. The original
# viewer and public cell are controller bookkeeping, not tactical metadata.
# The caller owns detached nodes until a new controller accepts them.
func bind_confirmed_wreck_sfx(model: Node3D,audio: Node,owner: Control) -> void:
    for entry in _wrecks:
        if entry.get("model")==model and not entry.has("sfx_wreck"):
            var lease:=SfxLease.new()
            if lease.bind(audio,owner):
                entry["sfx_wreck"]=lease
            return

func take_wrecks_for_refresh() -> Array[Dictionary]:
    var carried: Array[Dictionary]=[]
    var scene: Node=get_parent()
    for entry in _wrecks:
        var reference: Variant=entry.get("model")
        if not is_instance_valid(reference):
            _cancel_wreck_audio(entry)
            continue
        var wreck: Node3D=reference as Node3D
        if wreck==null or wreck.is_queued_for_deletion() or wreck.get_parent()!=scene:
            _cancel_wreck_audio(entry)
            continue
        scene.remove_child(wreck)
        carried.append(entry)
    _wrecks.clear()
    _refresh_processing()
    return carried

func resume_wreck(entry: Dictionary) -> bool:
    var reference: Variant=entry.get("model")
    if not is_instance_valid(reference):
        return false
    var wreck: Node3D=reference as Node3D
    var scene: Node=get_parent()
    if wreck==null or wreck.is_queued_for_deletion() or wreck.get_parent()!=null or scene==null:
        return false
    if not bool(scene.get_meta("visual_only",false)) or _wrecks.size()>=MAX_WRECKS:
        return false
    var viewer: int=int(scene.get_meta("viewer",-1))
    if viewer not in [0,1] or viewer!=int(entry.get("viewer",-2)):
        return false
    var cell: Variant=entry.get("cell")
    var cells: Dictionary=scene.get_meta("public_cells",{})
    if not cell is Vector2i or not cells.has(cell):
        return false
    if not bool(cells[cell].get("visible",false)) or not bool(cells[cell].get("seen",false)):
        return false
    var elapsed: float=float(entry.get("elapsed",-1.0))
    if not is_finite(elapsed) or elapsed<0.0 or elapsed>=SINK_TIME:
        return false
    if not bool(wreck.get_meta(WRECK_FLAG,false)) or int(wreck.get_meta("patrol_damage",0))!=4 or not str(wreck.name).begins_with("EfectoHundimientoM01_"):
        return false
    if scene.has_node(NodePath(str(wreck.name))):
        return false
    # Preserve the existing transforms and phase, without rebuilding or
    # restarting D4. New wrecks get priority when the bounded pool is full.
    scene.add_child(wreck)
    _wrecks.append(entry)
    set_process(true)
    return true

func wreck_count() -> int:
    return _wrecks.size()

func _cancel_wreck_audio(entry: Dictionary) -> void:
    if entry.has("sfx_wreck"):
        entry["sfx_wreck"].cancel()

func advance_wrecks(delta: float) -> void:
    if not is_finite(delta) or delta<0.0:
        return
    for i in range(_wrecks.size()-1,-1,-1):
        var entry: Dictionary=_wrecks[i]
        var reference: Variant=entry["model"]
        if not is_instance_valid(reference):
            _cancel_wreck_audio(entry)
            _wrecks.remove_at(i)
            continue
        var wreck: Node3D=reference as Node3D
        if wreck==null or wreck.is_queued_for_deletion():
            _cancel_wreck_audio(entry)
            _wrecks.remove_at(i)
            continue
        var previous: float=float(entry["elapsed"])
        var elapsed: float=previous+delta
        # A delayed frame cannot erase the whole visible sinking effect.
        if previous<SINK_TIME*0.5 and elapsed>=SINK_TIME:
            elapsed=SINK_TIME*0.5
        var phase: float=clampf(elapsed/SINK_TIME,0.0,1.0)
        Models.set_patrol_damage(wreck,4,phase)
        var cells: Dictionary=get_parent().get_meta("public_cells",{}) if get_parent()!=null else {}
        var public_cell: Dictionary=cells.get(entry["cell"],{})
        if entry.has("sfx_wreck"):
            if get_parent()==null or not bool(public_cell.get("visible",false)) or int(get_parent().get_meta("viewer",-1))!=int(entry["viewer"]):
                _cancel_wreck_audio(entry)
            else:
                # M01 retains visible D4 flames; limit crepitation to the
                # exposed half of its existing sink, not the submerged hull.
                if phase<0.5:
                    entry["sfx_wreck"].fire_if_visible(wreck,NodePath("DanoPatrulla/Fuego"),SINK_TIME*0.5-elapsed)
                else:
                    entry["sfx_wreck"].stop_fire()
                entry["sfx_wreck"].once_at(phase,0.24,"sinking_hull",-15.0)
        if phase>=1.0:
            _cancel_wreck_audio(entry)
            # Remove from the scene immediately; no ghost/selection target
            # remains for subsequent orders. Queue destruction safely.
            if wreck.get_parent()!=null:
                wreck.get_parent().remove_child(wreck)
            wreck.queue_free()
            _wrecks.remove_at(i)
        else:
            entry["elapsed"]=elapsed
            _wrecks[i]=entry
    _refresh_processing()

# Only called with IDs of previously visible participants that lost HP
# in the confirmed exchange. Never query or synthesize hidden models.
func play_hit(unit_id: String, delay: float=0.0) -> bool:
    var scene: Node=get_parent()
    if unit_id.is_empty() or not is_finite(delay) or scene==null or not bool(scene.get_meta("visual_only",false)) or _hits.size()>=MAX_HITS:
        return false
    var model: Node3D=scene.find_child("Unidad3D_"+unit_id,false,false) as Node3D
    if model==null or model.is_queued_for_deletion() or not model.has_meta("patrol_art_revision") or int(model.get_meta("patrol_damage",4))>=4 or model.has_meta(HIT_FLAG):
        return false
    var cell: Variant=model.get_meta("cell",null)
    var cells: Dictionary=scene.get_meta("public_cells",{})
    if not cell is Vector2i or not cells.has(cell) or not bool(cells[cell].get("visible",false)) or not bool(cells[cell].get("seen",false)):
        return false
    model.set_meta(HIT_FLAG,true)
    _hits.append({"model":model,"elapsed":-clampf(delay,0.0,ATTACK_TIME),"started":false})
    set_process(true)
    return true

func bind_confirmed_hit_sfx(id: String,audio: Node,owner: Control,cue: String) -> void:
    for entry in _hits:
        var model: Variant=entry.get("model")
        if is_instance_valid(model) and str(model.name)=="Unidad3D_"+id and not bool(entry["started"]) and not entry.has("sfx"):
            var lease:=SfxLease.new()
            if lease.bind(audio,owner):
                entry["sfx"]=lease
                entry["cue"]=cue
            return

func hit_count() -> int:
    return _hits.size()

func advance_hits(delta: float,primary_id: int=0,primary_consumed: float=0.0) -> void:
    if not is_finite(delta) or delta<0.0:
        return
    for i in range(_hits.size()-1,-1,-1):
        var entry: Dictionary=_hits[i]
        var reference: Variant=entry["model"]
        if not is_instance_valid(reference):
            SfxLease.cancel_record(entry)
            _hits.remove_at(i)
            continue
        var model: Node3D=reference as Node3D
        if model==null or model.is_queued_for_deletion():
            SfxLease.cancel_record(entry)
            _hits.remove_at(i)
            continue
        if int(model.get_meta("patrol_damage",4))>=4:
            SfxLease.cancel_record(entry)
            model.remove_meta(HIT_FLAG)
            _hits.remove_at(i)
            continue
        var cells: Dictionary=get_parent().get_meta("public_cells",{}) if get_parent()!=null else {}
        var tile: Dictionary=cells.get(model.get_meta("cell",null),{})
        if not model.is_visible_in_tree() or not bool(tile.get("visible",false)) or not bool(tile.get("seen",false)):
            SfxLease.cancel_record(entry)
        # Never override a simultaneous firing/movement pose. The
        # counterattack feedback begins when that action has finished.
        if active() and _model==model:
            continue
        var step: float=delta
        # On the frame the primary action ends, the same model's deferred
        # reaction consumes only time after that action, not the whole frame.
        if model.get_instance_id()==primary_id:
            step=maxf(0.0,delta-primary_consumed)
        var elapsed: float=float(entry["elapsed"])+step
        entry["elapsed"]=elapsed
        _hits[i]=entry
        if elapsed<0.0:
            continue
        # Present an actual impact frame before allowing cleanup, even
        # when a slow frame has crossed the entire intended effect window.
        if not bool(entry["started"]):
            if entry.has("sfx"):
                entry["sfx"].cue(str(entry["cue"]),-12.0)
            entry["started"]=true
            elapsed=clampf(elapsed,HIT_TIME*0.08,HIT_TIME*0.12)
            entry["elapsed"]=elapsed
            _hits[i]=entry
        var phase: float=clampf(elapsed/HIT_TIME,0.0,1.0)
        if phase>=1.0:
            SfxLease.cancel_record(entry)
            Models.set_patrol_damage(model,int(model.get_meta("patrol_damage",0)))
            Models.restore_model_pose("patrol",model)
            model.remove_meta(HIT_FLAG)
            _hits.remove_at(i)
        else:
            Models.pose_model("patrol",model,"hit",phase)
            Models.animate_patrol_damage(model,phase)
            if entry.has("sfx"):
                entry["sfx"].fire_if_visible(model,NodePath("DanoPatrulla/Fuego"),HIT_TIME-elapsed)
    _refresh_processing()

func _process(delta: float) -> void:
    if not is_finite(delta) or delta<0.0:
        return
    var primary_id: int=0
    var primary_consumed: float=0.0
    if active():
        primary_id=_model.get_instance_id()
        var duration: float=MOVE_TIME if _kind=="move" else ATTACK_TIME
        primary_consumed=minf(delta,maxf(0.0,duration-_elapsed))
        advance(delta)
    elif not _kind.is_empty():
        stop()
    if not _wrecks.is_empty():
        advance_wrecks(delta)
    if not _hits.is_empty():
        advance_hits(delta,primary_id,primary_consumed)
    advance_ambient(delta)
