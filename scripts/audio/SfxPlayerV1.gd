extends Node
class_name TarvokaSfxPlayerV1

const Bank=preload("res://scripts/audio/SfxBankV1.gd")
const Profiles=preload("res://scripts/audio/SfxProfilesV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const MAX_VOICES := 8
const MAX_PENDING := 24
const RETIRING_META := &"tarvoka_audio_retiring"
# Actual playback evidence only; never emitted by the headless no-audio path.
signal cue_started(cue: String)
# Accepted request diagnostic also works headless; never means audible output.
signal cue_requested(cue: String)
# Disabling a local owner must retire its current and delayed audio,
# including an immediate false/true transition inside a cue callback.
# Keep the global mix and other owners untouched.
var enabled: bool=true:
    set(value):
        if enabled==value:
            return
        enabled=value
        if not enabled:
            stop_all()
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _voice_serial:=0
var _weather: AudioStreamPlayer
var _weather_mode := ""
# Weather has its own revision; changing it must not invalidate combat.
var _weather_epoch: int=0
var _weather_target := -60.0
var _weather_nominal_db := -60.0
var _environment_cue := ""
var _environment_pending := ""
var _environment_gain := -60.0
var _environment_transition:=false
var _environment_generation: int=-1
var _thunder_clock := 12.0
var _pending: Array[Dictionary] = []
var _pending_serial:=0
var _local_rng := RandomNumberGenerator.new()
var _weather_rng := RandomNumberGenerator.new()
var _active := true
var _suspended := false
var _scope_epoch:=0
var prewarm_enabled:=true
var _warm_elapsed:=0.0
var _warm_queue: Array[String]=[]

func _enter_tree() -> void:
    remove_meta(RETIRING_META)

func _ready() -> void:
    _local_rng.seed=19731
    _weather_rng.seed=81473
    Mixer.ensure()
    for i in range(MAX_VOICES):
        var voice := AudioStreamPlayer.new()
        voice.max_polyphony=1
        voice.bus=Mixer.SFX
        # Godot 4.3 pauses players at NOTIFICATION_EXIT_TREE. Stop their
        # actual playback first so a removed owner cannot leave paused audio.
        voice.tree_exiting.connect(_retire_child.bind(voice))
        voice.tree_entered.connect(_activate_child.bind(voice))
        voice.finished.connect(_retire_finished_voice.bind(voice))
        add_child(voice)
        _voices.append(voice)
    _weather=AudioStreamPlayer.new()
    _weather.volume_db=-60.0
    _weather.bus=Mixer.AMBIENCE
    _weather.tree_exiting.connect(_retire_child.bind(_weather))
    _weather.tree_entered.connect(_activate_child.bind(_weather))
    _weather.finished.connect(_retire_finished_voice.bind(_weather))
    add_child(_weather)
    # Bounded opportunistic synthesis: one cached cue per idle interval.
    if DisplayServer.get_name()!="headless":
        for cue in ["rifle","rifle_single","step_grass","step_urban","step_mud","step_snow","impact_metal","impact_soft","rocket_pulse","autocannon_pulse","engine_tracked","engine_wheeled","explosion_light","explosion_heavy","rain","snow_wind"]:
            _warm_queue.append(cue)
        for cue in Bank.SPECS:
            if str(cue) not in _warm_queue:
                _warm_queue.append(str(cue))

# Preserve important short transients and destruction tails when the pool
# is full. Never allocate a ninth effect voice or evict a higher priority.
static func cue_priority(cue: String) -> int:
    if cue in ["explosion_heavy","explosion_light","airframe_crash","sinking_hull","body_fall","impact_structure"]:
        return 3
    if cue in ["pistol","rifle","rifle_single","sniper","mounted_mg","autocannon","autocannon_pulse","tank_cannon","artillery","naval_cannon","missile","rocket","rocket_pulse","rocket_salvo","torpedo","bomb_release","impact_metal","impact_airframe","impact_water","impact_soft"]:
        return 2
    if Bank.is_loop(cue) or cue.begins_with("step_") or cue.begins_with("ui_") or cue=="thunder":
        return 0
    return 1

static func choose_voice(slots: Array[Dictionary], incoming: int) -> int:
    var victim: int=-1
    var lowest: int=100
    var oldest: int=0
    for i in range(slots.size()):
        var slot: Dictionary=slots[i]
        if not bool(slot.get("available",true)):
            continue
        if not bool(slot.get("playing",false)):
            return i
        var priority: int=int(slot.get("priority",0))
        var serial: int=int(slot.get("serial",0))
        if priority<=incoming and (priority<lowest or (priority==lowest and serial<oldest)):
            victim=i
            lowest=priority
            oldest=serial
    return victim

static func is_ambient_cue(cue: String) -> bool:
    return cue in ["thunder","rain","snow_wind","wind","waves","forest_air","urban_air","desert_air"]

static func cue_bus(cue: String) -> String:
    return Mixer.AMBIENCE if is_ambient_cue(cue) else Mixer.SFX

# queue_free() retires a subtree only at frame end. Do not start a new
# stream or delayed receipt during that interval, including when an
# ancestor (rather than the mixer itself) is the queued node.
static func tree_accepts_audio(node: Variant) -> bool:
    if typeof(node)!=TYPE_OBJECT or not is_instance_valid(node) or not node is Node or not node.is_inside_tree():
        return false
    var cursor: Node=node
    while cursor!=null:
        if cursor.is_queued_for_deletion() or bool(cursor.get_meta(RETIRING_META,false)):
            return false
        cursor=cursor.get_parent()
    return true

# The pool is indexed by stable handles. Retired children must not be
# compacted/reused or treated as idle slots, even if the owner stays live.
func _owns_live_voice(voice: Variant) -> bool:
    return is_instance_valid(voice) and voice is AudioStreamPlayer and tree_accepts_audio(voice) and voice.get_parent()==self

func play_cue(cue: String, gain: float=-12.0, seconds: float=0.0) -> Dictionary:
    if not tree_accepts_audio(self) or not enabled or not _active or _suspended or cue.is_empty() or _voices.is_empty():
        return {}
    if not Bank.SPECS.has(cue) or not is_finite(gain) or not is_finite(seconds):
        return {}
    var epoch: int=_scope_epoch
    var weather_epoch: int=_weather_epoch
    var bus: String=cue_bus(cue)
    var was_muted: bool=Mixer.bus_muted(bus)
    var mute_generation: int=Mixer.mute_generation(bus)
    cue_requested.emit(cue)
    if not tree_accepts_audio(self):
        stop_all()
        return {}
    if _scope_epoch!=epoch or not _active or not enabled or _suspended or DisplayServer.get_name()=="headless":
        return {}
    if was_muted or Mixer.bus_muted(bus) or Mixer.mute_generation(bus)!=mute_generation or (cue=="thunder" and weather_epoch!=_weather_epoch):
        return {}
    # Free invalidated voices before priority selection, including a mute
    # transition between two native action callbacks in the same frame.
    _advance_voice_lifetimes(0.0)
    var slots: Array[Dictionary]=[]
    for voice in _voices:
        if not _owns_live_voice(voice):
            slots.append({"available":false})
            continue
        slots.append({"available":true,"playing":voice.playing,"priority":int(voice.get_meta("priority",0)),"serial":int(voice.get_meta("serial",0))})
    var priority: int=cue_priority(cue)
    var index: int=choose_voice(slots,priority)
    if index<0:
        return {}
    # Do not synthesize an uncached clip just to drop it under voice pressure.
    var stream: AudioStreamWAV=Bank.clip(cue)
    if stream==null:
        return {}
    _next=(index+1)%MAX_VOICES
    var voice: AudioStreamPlayer=_voices[index]
    if not _owns_live_voice(voice):
        return {}
    voice.stop()
    _voice_serial+=1
    voice.set_meta("priority",priority)
    voice.set_meta("serial",_voice_serial)
    voice.set_meta("cue",cue)
    voice.stream=stream
    voice.bus=bus
    voice.set_meta("mute_generation",Mixer.mute_generation(bus))
    Mixer.reserve_voice(voice,clampf(gain,-50.0,-6.0))
    voice.pitch_scale=1.0 if Bank.is_loop(cue) else (_weather_rng.randf_range(0.95,1.05) if is_ambient_cue(cue) else _local_rng.randf_range(0.95,1.05))
    voice.play()
    # Generation token prevents a stale controller handle killing a reused voice.
    var generation: int=int(voice.get_meta("generation",0))+1
    voice.set_meta("generation",generation)
    # A bounded per-voice countdown avoids detached SceneTreeTimer coroutines
    # when a battle or Studio owner is destroyed during a finite loop.
    var remaining: float=-1.0
    if Bank.is_loop(cue) and seconds>=0.0:
        remaining=seconds if seconds>0.0 else 0.32
    voice.set_meta("sfx_remaining",remaining)
    cue_started.emit(cue)
    if not tree_accepts_audio(self):
        stop_all()
        return {}
    var handle: Dictionary={"index":index,"generation":generation}
    # A cue_started listener can mute/unmute the group or synchronously
    # reuse this slot. Retire only this handle; never stop the replacement.
    if _scope_epoch!=epoch or not _active or not enabled or _suspended or Mixer.bus_muted(bus) or Mixer.mute_generation(bus)!=mute_generation or (cue=="thunder" and weather_epoch!=_weather_epoch):
        stop_cue(handle)
        return {}
    if not _owns_live_voice(voice):
        stop_cue(handle)
        return {}
    if not voice.playing or int(voice.get_meta("generation",-1))!=generation:
        return {}
    return handle

# Godot 4.3 emits tree_exiting before clearing inside_tree. A later
# synchronous listener must not restart the very slot being retired.
func _retire_child(voice: AudioStreamPlayer) -> void:
    if is_instance_valid(voice) and voice.get_parent()==self:
        voice.set_meta(RETIRING_META,true)
        _retire_voice(voice)

func _activate_child(voice: AudioStreamPlayer) -> void:
    if is_instance_valid(voice):
        voice.remove_meta(RETIRING_META)

# Stop and release the player's stream BEFORE the child leaves the tree.
# The bank retains its bounded shared cache; idle slots need no extra refs.
# Preserve the generation token so an old handle cannot retire a reused slot.
func _retire_voice(voice: AudioStreamPlayer) -> void:
    # The original tree exit already released our reservation. If a child
    # was transferred, its new owner alone may stop or release its stream.
    if not is_instance_valid(voice) or voice.get_parent()!=self:
        return
    voice.stop()
    if voice.stream!=null:
        voice.stream=null
    Mixer.release_voice(voice)
    voice.set_meta("sfx_remaining",-1.0)

func _retire_finished_voice(voice: AudioStreamPlayer) -> void:
    # A completion must not retire a replacement that is already playing.
    if is_instance_valid(voice) and not voice.playing:
        _retire_voice(voice)

func stop_cue(handle: Dictionary) -> void:
    var index: int=int(handle.get("index",-1))
    if index<0 or index>=_voices.size():
        return
    var voice: AudioStreamPlayer=_voices[index]
    if is_instance_valid(voice) and int(voice.get_meta("generation",-1))==int(handle.get("generation",-2)):
        _retire_voice(voice)

func _advance_voice_lifetimes(delta: float) -> void:
    var effects_muted: bool=Mixer.bus_muted(Mixer.SFX)
    var ambience_muted: bool=Mixer.bus_muted(Mixer.AMBIENCE)
    var fx_generation: int=Mixer.mute_generation(Mixer.SFX)
    var env_generation: int=Mixer.mute_generation(Mixer.AMBIENCE)
    for voice in _voices:
        if not _owns_live_voice(voice):
            if is_instance_valid(voice) and (voice.playing or voice.stream!=null):
                _retire_voice(voice)
            continue
        if not voice.playing:
            if voice.stream!=null:
                _retire_voice(voice)
            continue
        var generation: int=fx_generation if voice.bus==Mixer.SFX else env_generation
        if (voice.bus==Mixer.SFX and effects_muted) or (voice.bus==Mixer.AMBIENCE and ambience_muted) or int(voice.get_meta("mute_generation",-1))!=generation:
            _retire_voice(voice)
            continue
        var remaining: float=float(voice.get_meta("sfx_remaining",-1.0))
        if remaining<0.0:
            continue
        remaining=maxf(0.0,remaining-delta)
        voice.set_meta("sfx_remaining",remaining)
        if remaining<=0.0:
            _retire_voice(voice)

func enqueue(cue: String, delay: float, gain: float=-14.0) -> void:
    if not tree_accepts_audio(self) or not Bank.SPECS.has(cue) or not enabled or not _active or _suspended or not is_finite(delay) or not is_finite(gain):
        return
    var bus: String=cue_bus(cue)
    if Mixer.bus_muted(bus):
        return
    _discard_silenced_pending()
    # Keep the same bounded memory budget, but a pending footstep must not
    # cause a confirmed destruction to be discarded during a burst.
    if _pending.size()>=MAX_PENDING:
        var victim: int=-1
        var lowest: int=cue_priority(cue)
        var latest: float=-INF
        for i in range(_pending.size()):
            var old: Dictionary=_pending[i]
            var priority: int=cue_priority(str(old["cue"]))
            var remaining: float=float(old["delay"])
            if priority<lowest or (victim>=0 and priority==lowest and remaining>latest):
                victim=i
                lowest=priority
                latest=remaining
        if victim<0:
            return
        _pending.remove_at(victim)
    _pending_serial+=1
    _pending.append({"cue":cue,"delay":maxf(0.0,delay),"gain":gain,"serial":_pending_serial,"bus":bus,"mute_generation":Mixer.mute_generation(bus),"weather_epoch":_weather_epoch})

func _pending_audible(event: Dictionary) -> bool:
    var bus: String=str(event.get("bus",cue_bus(str(event.get("cue","")))))
    return not Mixer.bus_muted(bus) and int(event.get("mute_generation",-1))==Mixer.mute_generation(bus) and (event.get("cue")!="thunder" or int(event.get("weather_epoch",-1))==_weather_epoch)

func _discard_silenced_pending() -> void:
    for i in range(_pending.size()-1,-1,-1):
        if not _pending_audible(_pending[i]):
            _pending.remove_at(i)

# The exact same public cue is used by fallback and accepted native hits.
# Never derive the weapon from an unseen source, severity or private model.
static func public_impact_cue(effect: Dictionary) -> String:
    var origin: Vector2i=effect.get("origin",Vector2i(-1,-1))
    var hit: String="impact_structure" if bool(effect.get("structure",false)) else Profiles.cue(str(effect.get("defender_role","")),"impact")
    if hit.is_empty():
        hit="impact_soft"
    if origin.x<0:
        return hit
    var shot: String=Profiles.cue(str(effect.get("attacker_role","")),"attack")
    if shot in ["tank_cannon","artillery","naval_cannon"]:
        return "explosion_heavy"
    if shot in ["rocket","rocket_salvo","missile","torpedo","bomb_release"] or bool(effect.get("consumed",false)):
        return "explosion_light"
    return hit

# Only already visibility-filtered presentation records may reach here.
# Hidden origins never reveal weapon type, identity, counterfire or position.
func play_receipt(effect: Dictionary, native_attack: bool=false, impact_delay: float=0.16, native_impact: bool=false, native_wreck: bool=false, native_counter_wreck: bool=false, native_counter_hit: bool=false, native_counter_attack: bool=false) -> void:
    var origin: Vector2i=effect.get("origin",Vector2i(-1,-1))
    var epoch: int=_scope_epoch
    var was_muted: bool=Mixer.bus_muted(Mixer.SFX)
    var generation: int=Mixer.mute_generation(Mixer.SFX)
    var attacker: String=str(effect.get("attacker_role",""))
    var defender: String=str(effect.get("defender_role",""))
    var shot: String=""
    if origin.x>=0:
        shot=Profiles.cue(attacker,"attack")
        # APC's original rig keeps its own timed studio burst; this cue is
        # used by the generic board receipt only, not a second studio player.
        if not native_attack:
            play_cue(shot,-10.0)
    if was_muted or not _effects_scope_current(epoch,generation):
        return
    if int(effect.get("damage",0))>0 or bool(effect.get("destroyed",false)):
        var hit: String=public_impact_cue(effect)
        var destroyed: bool=bool(effect.get("destroyed",false))
        var explosive: bool=hit in ["explosion_heavy","explosion_light"]
        if destroyed and not native_wreck:
            var wreck: String="explosion_heavy" if bool(effect.get("structure",false)) else Profiles.cue(defender,"destroy")
            if wreck.is_empty(): wreck="body_fall"
            if native_impact or (explosive and wreck!=hit):
                enqueue(wreck,impact_delay+0.12,-17.0)
            else:
                hit=wreck
        if not native_impact:
            enqueue(hit,impact_delay,-12.0)
    if origin.x>=0 and int(effect.get("counter_damage",0))>0:
        # Accepted native M02/M06/UCAV counter launches follow the impact.
        # UCAV flash is at .12 of .95s, naval flash at .30 of .95s.
        # Retain generic reverse damage after each nominal visual marker.
        var native_reverse: bool=native_counter_attack and defender in ["missile_boat","submarine","ucav"] and not bool(effect.get("destroyed",false)) and not bool(effect.get("consumed",false)) and not bool(effect.get("structure",false))
        var reverse_hit_delay: float=impact_delay+0.30
        if native_reverse:
            reverse_hit_delay=maxf(reverse_hit_delay,0.72 if defender=="ucav" else 1.0)
        else:
            enqueue(Profiles.cue(defender,"attack"),impact_delay+0.16,-14.0)
        # Both endpoints are public here; reverse the roles for material/weapon
        # selection. Native wreck ownership replaces only the destruction tail.
        var counter_hit: String=public_impact_cue({"origin":origin,"attacker_role":defender,"defender_role":attacker})
        if not native_counter_hit:
            enqueue(counter_hit,reverse_hit_delay,-18.0)
        if bool(effect.get("counter_destroyed",false)) and not bool(effect.get("consumed",false)) and not native_counter_wreck:
            var counter_wreck: String=Profiles.cue(attacker,"destroy")
            if counter_wreck.is_empty(): counter_wreck="body_fall"
            if counter_wreck!=counter_hit:
                enqueue(counter_wreck,reverse_hit_delay+0.12,-17.0)

func _effects_scope_current(epoch: int,generation: int) -> bool:
    return accepts_scope() and _scope_epoch==epoch and not Mixer.bus_muted(Mixer.SFX) and Mixer.mute_generation(Mixer.SFX)==generation

static func movement_cue(role: String, weather: String, terrain: String="", biome: String="temperate") -> String:
    var move: String=Profiles.cue(role,"move")
    if not move.begins_with("step_"):
        return move
    if weather=="snow" or (biome=="winter" and weather!="rain"):
        return "step_snow"
    if terrain=="road":
        return "step_urban"
    if weather=="rain":
        return "step_mud"
    if terrain=="mountain" or biome=="canyon":
        return "step_gravel"
    if biome=="desert":
        return "step_sand"
    if biome=="urban" and terrain!="forest":
        return "step_urban"
    return move

func play_move(role: String, weather: String, terrain: String="", biome: String="temperate") -> void:
    var move: String=movement_cue(role,weather,terrain,biome)
    if move.begins_with("step_"):
        # Two contacts within the existing 0.32 s generic movement cue.
        var epoch: int=_scope_epoch
        var was_muted: bool=Mixer.bus_muted(Mixer.SFX)
        var generation: int=Mixer.mute_generation(Mixer.SFX)
        play_cue(move,-20.0)
        if not was_muted and _effects_scope_current(epoch,generation):
            enqueue(move,0.13,-24.0)
        return
    play_cue(move,-20.0,0.32)

# Only aggregate completed services for the same public viewer. Never play
# the AI's hidden service or the prior hotseat player's private resources.
# One sound per category per turn, independent of the number of camps.
func play_public_services(receipt: Dictionary,viewer: int,next_viewer: int) -> void:
    if viewer not in [0,1] or viewer!=next_viewer or receipt.get("side",-1)!=viewer:
        return
    var epoch: int=_scope_epoch
    var generation: int=Mixer.mute_generation(Mixer.SFX)
    if not _effects_scope_current(epoch,generation):
        return
    if receipt.get("supplied",false)==true:
        play_cue("supply",-17.0)
    # Synchronous listeners can mute, stop, or retire this owner.
    if receipt.get("treated",false)==true and _effects_scope_current(epoch,generation):
        play_cue("medical",-17.0)

# A delayed marker may only be armed while this owner accepts playback.
# Tree membership alone is not sufficient during suspension or inactivity.
func accepts_scope() -> bool:
    return tree_accepts_audio(self) and enabled and _active and not _suspended

func scope_epoch() -> int:
    return _scope_epoch

# Public visual biome only. Weather takes precedence over background ambience.
static func ambience_for(mode: String, biome: String) -> String:
    if mode=="rain":
        return "rain"
    if mode=="snow" or biome=="winter":
        return "snow_wind"
    if biome=="coastal":
        return "waves"
    match biome:
        "canyon": return "wind"
        "desert": return "desert_air"
        "urban": return "urban_air"
        "temperate": return "forest_air"
    return ""

static func ambience_gain(cue: String) -> float:
    match cue:
        "rain": return -25.0
        "snow_wind": return -31.0
        "waves": return -30.0
        "wind": return -34.0
        "forest_air": return -32.0
        "urban_air": return -34.0
        "desert_air": return -33.0
    return -60.0

func set_weather(mode: String, active: bool, biome: String="temperate") -> void:
    if not tree_accepts_audio(self):
        stop_all()
        return
    var was_active: bool=_active
    _active=active
    if not active or not enabled or _suspended:
        if was_active or not _pending.is_empty() or (is_instance_valid(_weather) and _weather.playing):
            stop_all()
        _active=false
        return
    if mode!=_weather_mode:
        _weather_epoch+=1
        # Do not carry an old rain thunder tail into a new climate. Do not
        # interrupt combat voices or fire bound to an actual wreck.
        if _weather_mode=="rain" and mode!="rain":
            for voice in _voices:
                if _owns_live_voice(voice) and voice.playing and voice.get_meta("cue","")=="thunder":
                    _retire_voice(voice)
        _weather_mode=mode
        _thunder_clock=12.0
        # Retire deferred thunder, including events from a previous storm.
        # The epoch also guards events already extracted into a due batch.
        for i in range(_pending.size()-1,-1,-1):
            if _pending[i].get("cue")=="thunder":
                _pending.remove_at(i)
    if not _owns_live_voice(_weather):
        _clear_ambience()
        return
    var cue: String=ambience_for(mode,biome)
    if DisplayServer.get_name()=="headless":
        return
    if Mixer.bus_muted(Mixer.AMBIENCE):
        _clear_ambience()
        return
    if _environment_generation!=Mixer.mute_generation(Mixer.AMBIENCE):
        _clear_ambience()
    if cue==_environment_pending and _environment_transition:
        return
    if cue==_environment_cue and (cue.is_empty() or _weather.playing):
        _environment_pending=cue
        _environment_transition=false
        _weather_target=ambience_gain(cue)
        return
    _environment_pending=cue
    _environment_gain=ambience_gain(cue)
    if _weather.playing:
        _environment_transition=true
        _weather_target=-60.0
    else:
        _start_pending_ambience()

# Silence and release only the environmental channel. Combat leases and
# pending receipts retain their own epoch and lifetime.
func _clear_ambience() -> void:
    if is_instance_valid(_weather):
        _retire_voice(_weather)
    _weather_nominal_db=-60.0
    _environment_cue=""
    _environment_pending=""
    _environment_transition=false
    _environment_generation=-1
    _weather_target=-60.0
    _environment_gain=-60.0

func _start_pending_ambience() -> void:
    if not _owns_live_voice(_weather):
        _clear_ambience()
        return
    _retire_voice(_weather)
    _weather_nominal_db=-60.0
    _environment_cue=_environment_pending
    _environment_transition=false
    _weather_target=_environment_gain
    if not _environment_cue.is_empty() and not Mixer.bus_muted(Mixer.AMBIENCE):
        _weather.stream=Bank.clip(_environment_cue)
        Mixer.reserve_voice(_weather,_weather_nominal_db)
        _environment_generation=Mixer.mute_generation(Mixer.AMBIENCE)
        _weather.play()

func _process(delta: float) -> void:
    if not tree_accepts_audio(self):
        stop_all()
        return
    if not _active or not enabled or _suspended or not is_finite(delta) or delta<0.0:
        return
    _advance_voice_lifetimes(delta)
    _discard_silenced_pending()
    # Preserve chronological order if one frame crosses multiple events.
    for event in _pending:
        event["delay"]=float(event["delay"])-delta
    var due: Array[Dictionary]=[]
    for i in range(_pending.size()-1,-1,-1):
        if float(_pending[i]["delay"])<=0.0:
            due.push_front(_pending[i])
            _pending.remove_at(i)
    due.sort_custom(func(a: Dictionary,b: Dictionary):
        if float(a["delay"])==float(b["delay"]):
            return int(a["serial"])<int(b["serial"])
        return float(a["delay"])<float(b["delay"])
    )
    var epoch: int=_scope_epoch
    for event in due:
        if not _pending_audible(event):
            continue
        play_cue(str(event["cue"]),float(event["gain"]))
        # The batch was extracted from _pending. A synchronous listener may
        # have stopped/reset the mixer while dispatching the first cue.
        if _scope_epoch!=epoch:
            return
    if prewarm_enabled and not _warm_queue.is_empty() and due.is_empty() and _pending.is_empty() and not (Mixer.bus_muted(Mixer.SFX) and Mixer.bus_muted(Mixer.AMBIENCE)):
        _warm_elapsed+=maxf(delta,0.0)
        if _warm_elapsed>=0.20:
            _warm_elapsed=0.0
            # Keep muted groups deferred rather than dropping their warm
            # inventory or repeatedly attempting the same clip every frame.
            for index in range(_warm_queue.size()):
                var next_cue: String=_warm_queue[index]
                var bus: String=cue_bus(next_cue)
                if Bank.is_cached(next_cue):
                    _warm_queue.remove_at(index)
                    break
                if not Mixer.bus_muted(bus):
                    _warm_queue.remove_at(index)
                    Bank.clip(next_cue)
                    break
    if not _owns_live_voice(_weather):
        _clear_ambience()
        return
    if _weather.playing and (Mixer.bus_muted(Mixer.AMBIENCE) or _environment_generation!=Mixer.mute_generation(Mixer.AMBIENCE)):
        _clear_ambience()
    if _weather.playing:
        _weather_nominal_db=move_toward(_weather_nominal_db,_weather_target,delta*35.0)
        Mixer.update_voice_gain(_weather,_weather_nominal_db)
        if _environment_transition and _weather_nominal_db<=-59.9:
            _start_pending_ambience()
        if _weather_mode=="rain" and _environment_cue=="rain" and not _environment_transition:
            _thunder_clock-=delta
            if _thunder_clock<=0.0:
                var storm_epoch: int=_weather_epoch
                if not Mixer.bus_muted(Mixer.AMBIENCE):
                    play_cue("thunder",-24.0)
                # A synchronous listener can change climate or retire this owner.
                if _weather_epoch==storm_epoch and _weather_mode=="rain":
                    _thunder_clock=_weather_rng.randf_range(18.0,42.0)

func _notification(what: int) -> void:
    if what==NOTIFICATION_APPLICATION_PAUSED:
        _suspended=true
        stop_all()
    elif what==NOTIFICATION_APPLICATION_RESUMED and _suspended:
        # Receipts can be produced by a deferred scene callback even while
        # suspended. Invalidate that epoch too, before accepting new actions.
        stop_all()
        _suspended=false

func stop_all() -> void:
    _scope_epoch+=1
    _weather_epoch+=1
    _pending.clear()
    for voice in _voices:
        if is_instance_valid(voice):
            _retire_voice(voice)
    _clear_ambience()
    _weather_mode=""

func _exit_tree() -> void:
    set_meta(RETIRING_META,true)
    # Child tree_exiting hooks have stopped playbacks before the engine's
    # pause notification. Retire public receipts and remaining stream refs.
    stop_all()
