extends Node
class_name TarvokaG13BattleActionsV70

# Approved V69 model animation in the existing live 3D battle.
# This component never changes BattleSession, ammo, turns, or saved data.
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const G13 = preload("res://scripts/ui/G13MobileAirDefenseV1.gd")
const FLAG := "tarvoka_g13_v70_live_battle_action"
const MOVE_TIME: float = 0.85
const ATTACK_TIME: float = 1.12

const SfxClock=preload("res://scripts/audio/SfxRigClockV1.gd")
var _sfx_clock:=SfxClock.new()
var _sfx: Node
var _sfx_owner: WeakRef
var _sfx_epoch: int=-1
var _sfx_move: Dictionary={}
var _model: Node3D = null
var _kind: String = ""
var _elapsed: float = 0.0
var _start: Vector3 = Vector3.ZERO
var _end: Vector3 = Vector3.ZERO
var _heading: Vector2i = Vector2i.ZERO

func _ready() -> void:
    set_process(false)

func active() -> bool:
    return _model != null and is_instance_valid(_model)

func play(unit_id: String,kind: String,from_position: Vector3,
        heading: Vector2i = Vector2i(0,-1)) -> bool:
    if unit_id.is_empty() or kind not in ["move","attack"]:
        return false
    var scene: Node = get_parent()
    if scene == null:
        return false
    var candidate := scene.find_child("Unidad3D_"+unit_id,
        false,false) as Node3D
    # Never instantiate a fog-hidden or generic enemy through animation.
    if candidate == null or not G13.has_model(candidate) or (
            str(candidate.get_meta("tarvoka_g13_game_role",""))!="mobile_aa"):
        return false
    if kind=="move" and from_position.distance_to(candidate.position)<0.005:
        return false
    stop()
    _model = candidate
    # BattleTerrain3D.TOUCHED: this model is rebuilt with the next scene.
    _model.set_meta("tarvoka_model_touched",true)
    _kind = kind
    _start = from_position
    _end = candidate.position
    _heading = heading
    _elapsed = 0.0
    if kind=="move":
        _model.position = _start
    _model.set_meta(FLAG,kind)
    set_process(true)
    advance(0.0)
    return true

# Only the live map can bind a player after claiming a matching public
# receipt. Direct showroom calls never create a second sound source.
func bind_confirmed_sfx(audio: Node, owner: Control=null) -> void:
    if not active() or not is_instance_valid(audio) or is_instance_valid(_sfx):
        return
    _sfx=audio
    _sfx_epoch=audio.scope_epoch()
    _sfx_owner=weakref(owner) if is_instance_valid(owner) else null
    _sfx_clock.begin("mobile_aa","attack_air",ATTACK_TIME)
    if _kind=="move":
        _sfx_move=_sfx.play_cue("engine_wheeled",-20.0,MOVE_TIME)

func _release_sfx() -> void:
    if is_instance_valid(_sfx):
        _sfx.stop_cue(_sfx_move)
    _sfx_move={}
    _sfx=null
    _sfx_owner=null
    _sfx_epoch=-1
    _sfx_clock.cancel()

func _exit_tree() -> void:
    _release_sfx()

func advance(delta: float) -> void:
    if not active():
        _release_sfx()
        return
    if not is_finite(delta) or delta<0.0:
        return
    if is_instance_valid(_sfx) and _sfx.scope_epoch()!=_sfx_epoch:
        _release_sfx()
    if _sfx_owner!=null:
        var owner: Variant=_sfx_owner.get_ref()
        if not is_instance_valid(owner) or not owner.is_visible_in_tree():
            _release_sfx()
    _elapsed += maxf(0.0,delta)
    var duration: float = MOVE_TIME if _kind=="move" else ATTACK_TIME
    var t: float = clampf(_elapsed/duration,0.0,1.0)
    if _kind=="move":
        var ease: float = t*t*(3.0-2.0*t)
        _model.position = _start.lerp(_end,ease)
        Models.pose_model("mobile_aa",_model,"move",t,_heading)
    elif _kind=="attack":
        Models.pose_model("mobile_aa",_model,"attack_air",t,_heading)
        if is_instance_valid(_sfx):
            for event in _sfx_clock.advance(t):
                _sfx.play_cue(str(event["cue"]),float(event["gain"]))
    if t>=1.0:
        stop()

func stop() -> void:
    _release_sfx()
    set_process(false)
    if active():
        _model.position = _end
        Models.restore_model_pose("mobile_aa",_model)
        _model.remove_meta(FLAG)
    _model = null
    _kind = ""
    _elapsed = 0.0

func _process(delta: float) -> void:
    advance(delta)
