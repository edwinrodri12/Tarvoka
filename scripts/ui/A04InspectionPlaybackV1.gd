extends RefCounted
## Local inspection playback only. Never owns authoritative battle state.
const Art=preload("res://scripts/ui/A04CombatDroneV1.gd")
const DURATIONS:Dictionary={"move":2.4,"attack":1.4,"impact":1.1,"wreck":2.2}
var _actor:Node3D
var _stage:int=0
var _kind:String="idle"
var _elapsed:float=0.0
var _active:bool=false
var _paused:bool=false
var _playback_id:int=0
var _completed_id:int=0
var _resumes:int=0
var _serial:int=0
var _last:String=""

func _valid()->bool:
    return is_instance_valid(_actor) and Art.has_model(_actor) and not _actor.is_queued_for_deletion()

func _phase()->float:
    return clampf(_elapsed/float(DURATIONS.get(_kind,1.0)),0.0,1.0) if _active else 0.0

func _rest_kind()->String:
    return "wreck" if _stage==4 else "idle"

func _rest_phase()->float:
    return 1.0 if _stage==4 else 0.0

# Inspection-only fall. The native wreck silhouette is retained; a bounded
# vertical settling offset and progressive roll distinguish the replay from
# the static D4 selector. No tactical pose or authoritative state is changed.
func _pose(actor:Node3D,kind:String,phase:float,stage:int)->bool:
    if not Art.pose(actor,kind,phase,stage):
        return false
    if kind=="wreck":
        var body:=actor.get_node("Airframe") as Node3D
        var settled:float=smoothstep(0.0,1.0,phase)
        body.position.y=-0.52+0.32*(1.0-settled)
        body.rotation.z*=lerpf(0.65,1.0,settled)
        body.rotation.x*=lerpf(0.65,1.0,settled)
    return true

func _ack(action:String)->void:
    _serial+=1
    _last=action

# Replacing the inspected actor for a different faction or LOD is not a
# new playback. Apply the existing phase to the new actor before switching.
# Ownership/freeing remains with the calling Studio, not this controller.
func bind(actor:Node3D)->bool:
    if not Art.has_model(actor) or actor.is_queued_for_deletion():
        return false
    if not _pose(actor,_kind if _active else _rest_kind(),_phase() if _active else _rest_phase(),_stage):
        return false
    _actor=actor
    _ack("bind")
    return true

func trigger(kind:String)->bool:
    if not _valid() or not DURATIONS.has(kind) or (_stage==4 and kind!="wreck"):
        return false
    if _active and _kind==kind:
        if _paused:
            _paused=false
            _resumes+=1
            _ack("resume")
        else:
            _paused=true
            _ack("pause")
        return true
    var next_stage:int=4 if kind=="wreck" else _stage
    if not _pose(_actor,kind,0.0,next_stage):
        return false
    _stage=next_stage
    _kind=kind
    _elapsed=0.0
    _active=true
    _paused=false
    _playback_id+=1
    _resumes=0
    _ack("start:"+kind)
    return true

func stop()->bool:
    if not _valid() or not _pose(_actor,_rest_kind(),_rest_phase(),_stage):
        return false
    _kind=_rest_kind()
    _elapsed=0.0
    _active=false
    _paused=false
    _ack("stop")
    return true

func set_damage(stage:int)->bool:
    if not _valid() or stage<0 or stage>4:
        return false
    var rest:String="wreck" if stage==4 else "idle"
    if not _pose(_actor,rest,1.0 if stage==4 else 0.0,stage):
        return false
    _stage=stage
    _kind=rest
    _elapsed=0.0
    _active=false
    _paused=false
    _ack("damage:%d"%stage)
    return true

func advance(delta:float)->bool:
    if not _valid() or not _active or _paused or not is_finite(delta) or delta<=0.0:
        return false
    var duration:float=float(DURATIONS[_kind])
    # Clamp before adding: no overflow even for an unusually long frame.
    var next:float=_elapsed+minf(delta,duration-_elapsed)
    if next>=duration:
        if not _pose(_actor,_rest_kind(),_rest_phase(),_stage):
            return false
        _completed_id=_playback_id
        _kind=_rest_kind()
        _elapsed=0.0
        _active=false
        _paused=false
        _ack("complete")
        return true
    if not _pose(_actor,_kind,next/duration,_stage):
        return false
    _elapsed=next
    return true

func clear()->void:
    _actor=null
    _stage=0
    _kind="idle"
    _elapsed=0.0
    _active=false
    _paused=false
    _resumes=0
    _ack("clear")

# No object reference or gameplay data escapes; UI may read this receipt.
func snapshot()->Dictionary:
    return {"actor_id":_actor.get_instance_id() if _valid() else 0,
        "action":_kind,"damage":_stage,"progress":_phase(),
        "playing":_active and not _paused and _valid(),"paused":_active and _paused and _valid(),
        "playback_id":_playback_id,"completed_id":_completed_id,
        "resumes":_resumes,"serial":_serial,"last":_last}
