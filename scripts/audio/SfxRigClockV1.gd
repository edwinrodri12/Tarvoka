extends RefCounted
class_name TarvokaSfxRigClockV1

const Profiles=preload("res://scripts/audio/SfxProfilesV1.gd")
const Salvo=preload("res://scripts/ui/G11SequentialSalvoV8.gd")
const G13=preload("res://scripts/ui/G13GroundAirFinishV4.gd")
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
                out=[{"at":0.13,"cue":"impact_airframe","gain":-15.0},{"at":0.31,"cue":"impact_airframe","gain":-17.0},{"at":0.49,"cue":"impact_airframe","gain":-17.0}]
            "hit_explosive":
                out=[{"at":0.10,"cue":"explosion_heavy","gain":-12.0},{"at":0.24,"cue":"explosion_light","gain":-19.0}]
            "destroy":
                out=[{"at":0.10,"cue":"explosion_heavy","gain":-12.0},{"at":0.24,"cue":"explosion_light","gain":-18.0},{"at":0.68,"cue":"debris","gain":-14.0}]
            "move","hover":
                out=[{"at":0.0,"cue":"rotor_heavy","gain":-20.0,"loop":true}]
    elif role=="transport_heli":
        # A06 is unarmed. Rotor, cargo ramp, visible hit and contact only.
        match action:
            "move","hover","land":
                out=[{"at":0.0001,"cue":"rotor_heavy","gain":-20.0,"loop":true}]
            "load","unload":
                out=[{"at":0.03,"cue":"ramp","gain":-19.0},{"at":0.55,"cue":"ramp","gain":-21.0}]
            "impact":
                out=[{"at":0.1001,"cue":"impact_airframe","gain":-13.0}]
            "destroy":
                out=[{"at":1.0,"cue":"airframe_crash","gain":-15.0}]
    elif role=="tank":
        match action:
            "attack": out=[{"at":0.0,"cue":"tank_cannon","gain":-10.0}]
            "damaged","hit_bullet": out=[{"at":0.0,"cue":"impact_metal","gain":-12.0}]
            "hit_explosion","hit_explosive": out=[{"at":0.0,"cue":"explosion_heavy","gain":-12.0}]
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
    elif role in ["aa_mobile","mobile_aa"]:
        match action:
            "attack","attack_ground","attack_air":
                var shots: int=G13.GROUND_SHOTS if action=="attack_ground" else (G13.AIR_SHOTS if action=="attack_air" else 12)
                for phase in range(shots):
                    var at: float=maxf(0.08,float(phase)/float(shots))+0.0001
                    if phase%3!=2 and at<minf(0.94,float(phase+1)/float(shots)):
                        out.append({"at":at,"cue":"autocannon_pulse","gain":-19.0})
            "move": out=[{"at":0.0,"cue":"engine_wheeled","gain":-20.0,"loop":true}]
            "scan": out=[{"at":0.12,"cue":"radar","gain":-25.0}]
    elif role=="ucav":
        # A04's authored inspection motion, flash and progressive fall.
        # Native attack is a flash presentation, not an extra projectile.
        match action:
            "move": out=[{"at":0.03,"cue":"jet_light","gain":-20.0,"loop":true}]
            "attack": out=[{"at":0.12,"cue":"missile","gain":-13.0}]
            "impact": out=[{"at":0.10,"cue":"impact_airframe","gain":-13.0}]
            "wreck": out=[{"at":0.65,"cue":"airframe_crash","gain":-15.0}]
    elif role=="fighter":
        match action:
            "move","hover": out=[{"at":0.0,"cue":"jet_light","gain":-20.0,"loop":true}]
            "attack": out=[{"at":0.14,"cue":"missile","gain":-12.0}]
            "hit","hit_bullet","damage","damaged": out=[{"at":0.04,"cue":"impact_airframe","gain":-13.0}]
            "hit_explosive": out=[{"at":0.04,"cue":"explosion_heavy","gain":-13.0}]
            "destroy","sink": out=[{"at":0.12,"cue":"airframe_crash","gain":-13.0}]
    elif role=="loitering":
        # A03 V1.6: native flight; impact flash; consumed airframe disappears
        # at CONSUME_AT=.28. No separate firearm, launch or flame is shown.
        match action:
            "move": out=[{"at":0.0001,"cue":"drone_rotor","gain":-20.0,"loop":true}]
            "impact": out=[{"at":0.01,"cue":"impact_airframe","gain":-13.0}]
            "destroy": out=[{"at":0.281,"cue":"explosion_light","gain":-15.0}]
    elif role in ["uav_recon","fpv"]:
        match action:
            "move","hover": out=[{"at":0.0,"cue":"drone_rotor","gain":-22.0,"loop":true}]
            "scan":
                if role=="uav_recon":
                    out=[{"at":0.12,"cue":"optical_servo","gain":-23.0}]
            "hit","hit_bullet": out=[{"at":0.12,"cue":"impact_airframe","gain":-15.0}]
            "destroy":
                # A01 reaches ground at 0.78 (V6 crash); A02 eases to rest.
                out=[{"at":0.78 if role=="uav_recon" else 0.85,"cue":"airframe_crash","gain":-16.0}]
    elif role in ["ew_mobile","logistics_mobile"]:
        match action:
            "move": out=[{"at":0.0,"cue":"engine_wheeled","gain":-21.0,"loop":true}]
            "deploy","pack": out=[{"at":0.10,"cue":"bay_servo","gain":-22.0}]
            "scan","jam":
                if role=="ew_mobile":
                    out=[{"at":0.15,"cue":"ew" if action=="jam" else "radar","gain":-24.0}]
            "camp","unload","resupply":
                if role=="logistics_mobile":
                    out=[{"at":0.26,"cue":"supply","gain":-20.0},{"at":0.68,"cue":"supply","gain":-23.0}]
            "damage","hit": out=[{"at":0.12,"cue":"impact_metal","gain":-14.0}]
            "destroy":
                if role=="logistics_mobile":
                    # Native V4 opens left/right components at D2/D3 and
                    # exposes the smoke/sparks only at D4 (floor(t*5)).
                    out=[{"at":0.40,"cue":"impact_metal","gain":-16.0},{"at":0.60,"cue":"debris","gain":-16.0},{"at":0.80,"cue":"explosion_heavy","gain":-12.0}]
    elif role=="missile_boat":
        # Match native M02MissileBoatV1 peak flashes and sinking midpoint.
        match action:
            "move": out=[{"at":0.0,"cue":"boat_light","gain":-20.0,"loop":true}]
            "attack": out=[{"at":0.30,"cue":"missile","gain":-13.0}]
            "impact": out=[{"at":0.20,"cue":"impact_metal","gain":-12.0}]
            "sink": out=[{"at":0.50,"cue":"sinking_hull","gain":-15.0}]
    elif role=="submarine":
        # M06 uses surface disturbance and the real damage pose as markers.
        # Dive/surface use the existing propulsion sound, not a fictitious sonar pulse.
        match action:
            "move": out=[{"at":0.0,"cue":"submarine","gain":-20.0,"loop":true}]
            "dive","surface": out=[{"at":0.02,"cue":"submarine","gain":-24.0,"loop":true}]
            "attack": out=[{"at":0.30,"cue":"torpedo","gain":-13.0}]
            "impact": out=[{"at":0.20,"cue":"impact_water","gain":-12.0}]
            "sink": out=[{"at":0.50,"cue":"sinking_hull","gain":-15.0}]
    elif role in ["patrol","destroyer"]:
        # Exact visible windows in UnitModels3D.pose_patrol/pose_destroyer.
        # Aiming/radar idle are not weapon reports.
        match action:
            "move": out=[{"at":0.0001,"cue":Profiles.cue(role,"move"),"gain":-20.0,"loop":true}]
            "attack","fire": out=[{"at":0.0201 if role=="patrol" else 0.0101,"cue":Profiles.cue(role,"attack"),"gain":-13.0}]
            "hit","hit_bullet": out=[{"at":0.0201 if role=="patrol" else 0.0001,"cue":"impact_metal","gain":-15.0}]
            "hit_blast":
                if role=="destroyer":
                    out=[{"at":0.0001,"cue":"explosion_heavy","gain":-12.0}]
            "sink":
                # Match M01's existing tactical sinking marker. M05 uses
                # the same design convention for its continuous descent.
                out=[{"at":0.24,"cue":"sinking_hull","gain":-15.0}]
    elif Profiles.cue(role,"move").begins_with("step_"):
        # Common gait/recoil markers are provisional until individual contacts
        # and tool contacts have been reviewed per native variant.
        match action:
            "move","run":
                for at in [0.0,0.25,0.50,0.75]:
                    out.append({"at":at,"cue":Profiles.cue(role,"move"),"gain":-23.0})
            "attack":
                var weapon_cue: String=Profiles.cue(role,"attack")
                if not weapon_cue.is_empty():
                    out=[{"at":0.12,"cue":"rifle_single" if weapon_cue=="rifle" else weapon_cue,"gain":-13.0}]
            "work","repair","heal","resupply":
                var tool_cue: String=Profiles.cue(role,"special")
                if not tool_cue.is_empty():
                    out=[{"at":0.42,"cue":tool_cue,"gain":-21.0}]
            "capture": out=[{"at":0.55,"cue":"capture","gain":-19.0}]
            "hit","hit_bullet","damage","damaged": out=[{"at":0.12,"cue":"impact_soft","gain":-16.0}]
            "hit_explosive": out=[{"at":0.12,"cue":"explosion_light","gain":-15.0}]
            "destroy": out=[{"at":0.35,"cue":"body_fall","gain":-17.0}]
    return out

func begin(role: String, action: String, seconds: float) -> void:
    # A malformed animation must invalidate the previous action, not emit
    # one-shots at zero or manufacture an infinite movement loop.
    if not is_finite(seconds) or seconds<=0.0:
        cancel()
        return
    _events=markers(role,action)
    _next=0
    _last=-1.0
    duration=maxf(0.05,seconds)
    _running=not _events.is_empty()

func advance(progress: float) -> Array[Dictionary]:
    var out: Array[Dictionary]=[]
    if not _running or not is_finite(progress) or progress<0.0:
        return out
    var t: float=clampf(progress,0.0,1.0)
    if t<_last:
        return out
    _last=t
    while _next<_events.size() and float(_events[_next]["at"])<=t:
        var event: Dictionary=_events[_next].duplicate()
        _next+=1
        if bool(event.get("loop",false)):
            # A frame arriving after completion must not restart an expired
            # engine/rotor loop. Preserve crossed one-shot reports below.
            if t>=1.0:
                continue
            event["seconds"]=maxf(0.05,duration*(1.0-t))
        out.append(event)
    if t>=1.0:
        _running=false
    return out

func cancel() -> void:
    _running=false
    _events.clear()
    _next=0
    _last=-1.0
    duration=0.0
