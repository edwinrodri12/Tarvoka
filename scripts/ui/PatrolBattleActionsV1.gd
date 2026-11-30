extends Node
class_name TarvokaPatrolBattleActionsV1

# Visual playback of an ALREADY committed order on the existing public
# battle model. No game state, no spawned units, no additional mesh.
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const FLAG := "tarvoka_m01_live_battle_action"
const MOVE_TIME: float=0.85
const ATTACK_TIME: float=0.95
const SINK_TIME: float=1.7
const WRECK_FLAG := "tarvoka_m01_wreck_visual"
const MAX_WRECKS: int=2
const HIT_TIME: float=0.55
const HIT_FLAG := "tarvoka_m01_hit_visual"
const MAX_HITS: int=2
var _model: Node3D
var _kind: String=""
var _elapsed: float=0.0
var _start: Vector3
var _end: Vector3
var _rest_yaw: float=0.0
var _heading: Vector2i=Vector2i.ZERO
var _wrecks: Array[Dictionary]=[]
var _hits: Array[Dictionary]=[]

func _ready() -> void:
    set_process(false)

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
    return is_instance_valid(_model)

func play(unit_id: String,kind: String,from_position: Vector3,
        heading: Vector2i=Vector2i(0,-1),translate: bool=false) -> bool:
    if unit_id.is_empty() or kind not in ["move","attack"]:
        return false
    var scene: Node=get_parent()
    if scene==null or not bool(scene.get_meta("visual_only",false)):
        return false
    var candidate: Node3D=scene.find_child("Unidad3D_"+unit_id,false,false) as Node3D
    if candidate==null or not candidate.has_meta("patrol_art_revision") or int(candidate.get_meta("patrol_damage",4))>=4:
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
    if kind=="move":
        _model.position=_start
        if heading!=Vector2i.ZERO:
            _model.rotation.y=atan2(-float(heading.x),-float(heading.y))
    _model.set_meta(FLAG,kind)
    set_process(true)
    advance(0.0)
    return true

func advance(delta: float) -> void:
    if not active():
        stop()
        return
    if int(_model.get_meta("patrol_damage",4))>=4:
        stop()
        return
    _elapsed+=maxf(delta,0.0)
    var duration: float=MOVE_TIME if _kind=="move" else ATTACK_TIME
    var t: float=clampf(_elapsed/duration,0.0,1.0)
    if _kind=="move":
        _model.position=_start.lerp(_end,t*t*(3.0-2.0*t))
    Models.pose_model("patrol",_model,_kind,t,_heading)
    Models.animate_patrol_damage(_model,t)
    if t>=1.0:
        stop()

func stop() -> void:
    set_process(not _wrecks.is_empty() or not _hits.is_empty())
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

# Consume only a previously displayed, detached model from the confirmed
# attack. No mesh duplication, no lookup of hidden units and no tactical ID.
# Ownership transfers on success only; the caller frees rejected models.
func play_wreck(wreck: Node3D) -> bool:
    var scene: Node=get_parent()
    if not is_instance_valid(wreck) or wreck.get_parent()!=null or scene==null:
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
    _wrecks.append({"model":wreck,"elapsed":0.0})
    set_process(true)
    return true

func wreck_count() -> int:
    return _wrecks.size()

func advance_wrecks(delta: float) -> void:
    for i in range(_wrecks.size()-1,-1,-1):
        var entry: Dictionary=_wrecks[i]
        var wreck: Node3D=entry["model"] as Node3D
        if not is_instance_valid(wreck):
            _wrecks.remove_at(i)
            continue
        var elapsed: float=float(entry["elapsed"])+maxf(delta,0.0)
        var phase: float=clampf(elapsed/SINK_TIME,0.0,1.0)
        Models.set_patrol_damage(wreck,4,phase)
        if phase>=1.0:
            # Remove from the scene immediately; no ghost/selection target
            # remains for subsequent orders. Queue destruction safely.
            if wreck.get_parent()!=null:
                wreck.get_parent().remove_child(wreck)
            wreck.queue_free()
            _wrecks.remove_at(i)
        else:
            entry["elapsed"]=elapsed
            _wrecks[i]=entry
    set_process(active() or not _wrecks.is_empty() or not _hits.is_empty())

# Only called with IDs of previously visible participants that lost HP
# in the confirmed exchange. Never query or synthesize hidden models.
func play_hit(unit_id: String, delay: float=0.0) -> bool:
    var scene: Node=get_parent()
    if unit_id.is_empty() or scene==null or not bool(scene.get_meta("visual_only",false)) or _hits.size()>=MAX_HITS:
        return false
    var model: Node3D=scene.find_child("Unidad3D_"+unit_id,false,false) as Node3D
    if model==null or not model.has_meta("patrol_art_revision") or int(model.get_meta("patrol_damage",4))>=4 or model.has_meta(HIT_FLAG):
        return false
    var cell: Variant=model.get_meta("cell",null)
    var cells: Dictionary=scene.get_meta("public_cells",{})
    if not cell is Vector2i or not cells.has(cell) or not bool(cells[cell].get("visible",false)) or not bool(cells[cell].get("seen",false)):
        return false
    model.set_meta(HIT_FLAG,true)
    _hits.append({"model":model,"elapsed":-clampf(delay,0.0,ATTACK_TIME),"started":false})
    set_process(true)
    return true

func hit_count() -> int:
    return _hits.size()

func advance_hits(delta: float) -> void:
    for i in range(_hits.size()-1,-1,-1):
        var entry: Dictionary=_hits[i]
        var model: Node3D=entry["model"] as Node3D
        if not is_instance_valid(model):
            _hits.remove_at(i)
            continue
        if int(model.get_meta("patrol_damage",4))>=4:
            model.remove_meta(HIT_FLAG)
            _hits.remove_at(i)
            continue
        # Never override a simultaneous firing/movement pose. The
        # counterattack feedback begins when that action has finished.
        if active() and _model==model:
            continue
        var elapsed: float=float(entry["elapsed"])+maxf(delta,0.0)
        entry["elapsed"]=elapsed
        _hits[i]=entry
        if elapsed<0.0:
            continue
        # Present an actual impact frame before allowing cleanup, even
        # when a slow frame has crossed the entire intended effect window.
        if not bool(entry["started"]):
            entry["started"]=true
            elapsed=clampf(elapsed,HIT_TIME*0.08,HIT_TIME*0.12)
            entry["elapsed"]=elapsed
            _hits[i]=entry
        var phase: float=clampf(elapsed/HIT_TIME,0.0,1.0)
        if phase>=1.0:
            Models.set_patrol_damage(model,int(model.get_meta("patrol_damage",0)))
            Models.restore_model_pose("patrol",model)
            model.remove_meta(HIT_FLAG)
            _hits.remove_at(i)
        else:
            Models.pose_model("patrol",model,"hit",phase)
            Models.animate_patrol_damage(model,phase)
    set_process(active() or not _wrecks.is_empty() or not _hits.is_empty())

func _process(delta: float) -> void:
    if active():
        advance(delta)
    advance_wrecks(delta)
    advance_hits(delta)
