extends RefCounted
## Local, deterministic A03 inspection playback. No battle authority.
const Art=preload("res://scripts/ui/A03LoiteringArtV1.gd")
const DURATIONS:Dictionary={"move":2.4,"impact":1.0,"destroy":1.8}
var _actor:Node3D
var _stage:int=0
var _kind:String="idle"
var _elapsed:float=0.0
var _active:bool=false
var _paused:bool=false
var _shown:bool=false
var _ambient_phase:float=0.0
var _playback_id:int=0
var _completed_id:int=0
var _resumes:int=0
var _serial:int=0
var _last:String=""

func _valid()->bool:
    return is_instance_valid(_actor) and not _actor.is_queued_for_deletion() and Art.has_model(_actor)

func _phase()->float:
    return clampf(_elapsed/float(DURATIONS[_kind]),0.0,1.0) if _active else 0.0

func _ack(action:String)->void:
    _serial+=1
    _last=action

func _apply(actor:Node3D)->bool:
    return Art.pose(actor,_kind if _active else "idle",_phase() if _active else _ambient_phase,_stage)

# The caller owns actor lifetime. Replacing the visual instance for LOD
# changes must preserve the playback, including an active pause.
func bind(actor:Node3D)->bool:
    if not is_instance_valid(actor) or actor.is_queued_for_deletion() or not Art.has_model(actor):
        return false
    if not _apply(actor):
        return false
    _actor=actor
    _ack("bind")
    return true

func trigger(kind:String)->bool:
    if not _valid() or not DURATIONS.has(kind) or (_stage==4 and kind!="destroy"):
        return false
    if _active and _kind==kind:
        _paused=not _paused
        if not _paused:
            _resumes+=1
        _ack("pause" if _paused else "resume")
        return true
    # Destruction preview does not change the tactical unit. Once started,
    # cancellation returns to the consumed visual state until explicit reset.
    var next_stage:int=4 if kind=="destroy" else _stage
    if not Art.pose(_actor,kind,0.0,next_stage):
        return false
    _stage=next_stage
    _kind=kind
    _elapsed=0.0
    _active=true
    _paused=false
    _shown=false
    _ambient_phase=0.0
    _playback_id+=1
    _resumes=0
    _ack("start:"+kind)
    return true

func stop()->bool:
    if not _valid() or not Art.pose(_actor,"idle",0.0,_stage):
        return false
    _kind="idle"
    _elapsed=0.0
    _active=false
    _paused=false
    _shown=false
    _ambient_phase=0.0
    _ack("stop")
    return true

func set_damage(stage:int)->bool:
    if not _valid() or stage<0 or stage>4 or not Art.pose(_actor,"idle",0.0,stage):
        return false
    _stage=stage
    _kind="idle"
    _elapsed=0.0
    _active=false
    _paused=false
    _shown=false
    _ambient_phase=0.0
    _ack("damage:%d"%stage)
    return true

func advance(delta:float)->bool:
    if not _valid() or not _active or _paused or not is_finite(delta) or delta<=0.0:
        return false
    var duration:float=float(DURATIONS[_kind])
    var next:float=_elapsed+minf(delta,duration-_elapsed)
    # A single delayed frame must not skip the entire visible action.
    if next>=duration and not _shown:
        next=duration*0.5
    if next>=duration:
        if not Art.pose(_actor,"idle",0.0,_stage):
            return false
        _completed_id=_playback_id
        _kind="idle"
        _elapsed=0.0
        _active=false
        _paused=false
        _shown=false
        _ambient_phase=0.0
        _ack("complete")
        return true
    if not Art.pose(_actor,_kind,next/duration,_stage):
        return false
    _elapsed=next
    _shown=_shown or next>0.0
    return true

# Ambient smoke is part of the same playback state, including LOD changes.
func advance_ambient(delta:float)->bool:
    if not _valid() or _active or _stage not in [2,3] or not is_finite(delta) or delta<=0.0:
        return false
    var phase:float=fposmod(_ambient_phase+fposmod(delta,2.4)/2.4,1.0)
    if not Art.pose(_actor,"idle",phase,_stage):
        return false
    _ambient_phase=phase
    return true

func repaint(faction:int)->bool:
    if not _valid() or not Art.repaint(_actor,faction):
        return false
    _ack("faction:%d"%faction)
    return true

func clear()->void:
    _actor=null
    _stage=0
    _kind="idle"
    _elapsed=0.0
    _active=false
    _paused=false
    _resumes=0
    _shown=false
    _ambient_phase=0.0
    _ack("clear")

func snapshot()->Dictionary:
    var valid:bool=_valid()
    return {"actor_id":_actor.get_instance_id() if valid else 0,
        "action":_kind,"damage":_stage,"progress":_phase() if valid else 0.0,
        "playing":_active and not _paused and valid,"paused":_active and _paused and valid,
        "playback_id":_playback_id,"completed_id":_completed_id,
        "resumes":_resumes,"serial":_serial,"last":_last,
        "shown":_shown and valid,"ambient_phase":_ambient_phase if valid else 0.0}
