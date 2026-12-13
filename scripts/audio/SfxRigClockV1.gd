extends RefCounted
class_name TarvokaSfxRigClockV1

const Profiles=preload("res://scripts/audio/SfxProfilesV1.gd")
const Salvo=preload("res://scripts/ui/G11SequentialSalvoV8.gd")
var _events: Array[Dictionary]=[]
var _next:=0
var _last: float=-1.0
var _running:=false
var duration:=0.0

# Events are keyed to normalized native animation progress, NOT a timer
# started by the button. Frame skips cross all elapsed markers exactly once.
# Every animation start (even the same action twice) resets its own cursor.
static func markers(role: String, action: String) -> Array[Dictionary]:
    var out: Array[Dictionary]=[]
    if role=="mlrs" and action=="attack":
        for i in range(Salvo.ROCKET_COUNT):
            out.append({"at":Salvo.FIRST_SHOT+float(i)*Salvo.SHOT_INTERVAL,"cue":"rocket_pulse","gain":-21.0})
    elif role=="attack_heli":
        match action:
            "attack":
                out=[{"at":0.31,"cue":"autocannon_pulse","gain":-11.0},{"at":0.55,"cue":"autocannon_pulse","gain":-11.0}]
            "fire_missiles":
                out=[{"at":0.18,"cue":"rocket","gain":-13.0},{"at":0.36,"cue":"rocket","gain":-13.0}]
            "hit_bullet":
                out=[{"at":0.13,"cue":"impact_airframe","gain":-15.0},{"at":0.31,"cue":"impact_airframe","gain":-17.0}]
            "hit_explosive":
                out=[{"at":0.10,"cue":"explosion_heavy","gain":-12.0},{"at":0.24,"cue":"explosion_light","gain":-19.0}]
            "destroy":
                out=[{"at":0.10,"cue":"explosion_heavy","gain":-12.0},{"at":0.24,"cue":"explosion_light","gain":-18.0},{"at":0.68,"cue":"debris","gain":-14.0}]
            "move","hover":
                out=[{"at":0.0,"cue":"rotor_heavy","gain":-20.0,"loop":true}]
    elif role=="tank":
        match action:
            "attack": out=[{"at":0.0,"cue":"tank_cannon","gain":-10.0}]
            "damaged": out=[{"at":0.0,"cue":"impact_metal","gain":-12.0}]
            "move": out=[{"at":0.0,"cue":"engine_tracked","gain":-20.0,"loop":true}]
    elif role=="bomber":
        match action:
            # The Studio pose opens/closes the bay; it does not spawn a bomb.
            # Reserve bomb release for the real payload event in battle.
            "attack": out=[{"at":0.06,"cue":"bay_servo","gain":-19.0},{"at":0.87,"cue":"bay_servo","gain":-21.0}]
            "impact": out=[{"at":0.0,"cue":"impact_airframe","gain":-13.0}]
            "move": out=[{"at":0.0,"cue":"jet_heavy","gain":-21.0,"loop":true}]
            "destroy": out=[{"at":0.0,"cue":"explosion_heavy","gain":-12.0}]
    elif role=="apc":
        # Existing P06Audio owns all six native weapon reports. Never duplicate.
        match action:
            "move","move_turn": out=[{"at":0.0,"cue":"engine_wheeled","gain":-20.0,"loop":true}]
            "open_ramp","close_ramp": out=[{"at":0.0,"cue":"ramp","gain":-19.0}]
            "hit_bullet": out=[{"at":0.0,"cue":"impact_metal","gain":-13.0}]
            "hit_explosive": out=[{"at":0.0,"cue":"explosion_heavy","gain":-12.0}]
    elif role=="mlrs":
        match action:
            "move": out=[{"at":0.0,"cue":"engine_tracked","gain":-20.0,"loop":true}]
            "cooldown": out=[{"at":0.0,"cue":"bay_servo","gain":-21.0}]
            "hit_bullet","bullet": out=[{"at":0.0,"cue":"impact_metal","gain":-13.0}]
            "hit_explosive","explosive","damaged": out=[{"at":0.0,"cue":"explosion_heavy","gain":-12.0}]
    return out

func begin(role: String, action: String, seconds: float) -> void:
    _events=markers(role,action)
    _next=0
    _last=-1.0
    duration=maxf(0.05,seconds)
    _running=not _events.is_empty()

func advance(progress: float) -> Array[Dictionary]:
    var out: Array[Dictionary]=[]
    if not _running or not is_finite(progress):
        return out
    var t: float=clampf(progress,0.0,1.0)
    if t<_last:
        return out
    _last=t
    while _next<_events.size() and float(_events[_next]["at"])<=t:
        var event: Dictionary=_events[_next].duplicate()
        if bool(event.get("loop",false)):
            event["seconds"]=maxf(0.05,duration*(1.0-t))
        out.append(event)
        _next+=1
    if t>=1.0:
        _running=false
    return out

func cancel() -> void:
    _running=false
    _events.clear()
    _next=0
