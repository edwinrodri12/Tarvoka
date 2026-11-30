extends Node
class_name TarvokaPatrolBattleActionsV1

# Visual playback of an ALREADY committed order on the existing public
# battle model. No game state, no spawned units, no additional mesh.
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const FLAG := "tarvoka_m01_live_battle_action"
const MOVE_TIME: float=0.85
const ATTACK_TIME: float=0.95
var _model: Node3D
var _kind: String=""
var _elapsed: float=0.0
var _start: Vector3
var _end: Vector3
var _rest_yaw: float=0.0
var _heading: Vector2i=Vector2i.ZERO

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
    set_process(false)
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

func _process(delta: float) -> void:
    advance(delta)
