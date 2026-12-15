extends Node
class_name TarvokaAudioDirector

const Catalog=preload("res://scripts/audio/SoundtrackCatalog.gd")
const NativeMixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Prefs=preload("res://scripts/audio/AudioPreferences.gd")
const BUS_MASTER: StringName=&"TarvokaMaster"
const BUS_MUSIC: StringName=&"TarvokaMusic"
const BUS_EFFECTS: StringName=&"TarvokaEffects"
const ROOT: String="res://assets/audio/v1/"
const MUSIC: Dictionary={"menu":"menu_loop","battle":"battle_loop","campaign":"campaign_loop"}
# Owner-approved Estandarte de acero V3. The original WAVs remain fallbacks.
const APPROVED_MUSIC: Dictionary={
    "menu":"res://assets/audio/music/estandarte_de_acero_v3.ogg",
    "battle":"res://assets/audio/music/estandarte_de_acero_v3_battle.ogg"
}
const EFFECTS: Array[String]=["ui_accept","ui_cancel","ui_denied","move","attack","impact","turn","victory","defeat"]
const VOICES: int=4
var config_path: String=Prefs.FILE_PATH
# Live game uses the native effects slider for both SFX and legacy UI/turn cues.
var use_native_effect_settings: bool=false
var music: AudioStreamPlayer
var effects: Array[AudioStreamPlayer]=[]
var context: String=""
var _values: Dictionary=Prefs.defaults()
var _clips: Dictionary={}
var _paused: bool=false
var _intro_paused: bool=false
var effects_started: int=0
var active_track: String=""
var base_track: String=""
var _base_category: String=""
var _critical: String=""
var _critical_resume_position: float=0.0
var _critical_resume_track: String=""
var _power: String=""
var _terminal: String=""
var _after_result: String=""
var _base_position: float=0.0
var _resume_track: String=""
var _outgoing: AudioStreamPlayer
var _outgoing_track: String=""
var _fade_new_start_linear: float=0.0
var _fade_elapsed: float=0.0
var _fade_duration: float=0.0
var _fade_old_linear: float=0.0
var _fade_target_db: float=-9.0


func _ready() -> void:
    process_mode=Node.PROCESS_MODE_ALWAYS
    NativeMixer.ensure_output()
    _bus(BUS_MASTER,StringName(NativeMixer.OUTPUT))
    _bus(BUS_MUSIC,BUS_MASTER)
    _bus(BUS_EFFECTS,BUS_MASTER)
    _values=Prefs.read(config_path)
    music=AudioStreamPlayer.new()
    music.name="Music"
    music.bus=BUS_MUSIC
    music.volume_db=-3.0
    # Stop before child exit pauses playback (same lifecycle as native SFX).
    music.tree_exiting.connect(music.stop)
    add_child(music)
    music.finished.connect(_music_finished)
    _outgoing=AudioStreamPlayer.new()
    _outgoing.name="MusicOutgoing"
    _outgoing.bus=BUS_MUSIC
    _outgoing.tree_exiting.connect(_outgoing.stop)
    add_child(_outgoing)
    set_process(false)
    for index in range(VOICES):
        var voice:=AudioStreamPlayer.new()
        voice.name="Effect%d"%index
        voice.bus=BUS_EFFECTS
        voice.max_polyphony=1
        voice.volume_db=-6.0
        voice.tree_exiting.connect(voice.stop)
        add_child(voice)
        effects.append(voice)
    _apply_mix()

static func _bus(name_: StringName,send: StringName) -> int:
    var index: int=AudioServer.get_bus_index(name_)
    if index<0:
        AudioServer.add_bus()
        index=AudioServer.bus_count-1
        AudioServer.set_bus_name(index,name_)
    AudioServer.set_bus_send(index,send)
    return index

static func _gain(bus: StringName,volume: int) -> void:
    var index: int=AudioServer.get_bus_index(bus)
    if index<0:
        return
    AudioServer.set_bus_mute(index,volume==0)
    AudioServer.set_bus_volume_db(index,-80.0 if volume==0 else linear_to_db(float(volume)/100.0))

func preferences() -> Dictionary:
    return _values.duplicate()

func set_preferences(values: Dictionary) -> bool:
    if not Prefs.valid(values) or not Prefs.write(values,config_path):
        return false
    _values=values.duplicate()
    _apply_mix()
    return true

func effective_effects() -> int:
    return NativeMixer.level("effects") if use_native_effect_settings else int(_values["effects"])

func refresh_mix() -> void:
    _apply_mix()

func _apply_mix() -> void:
    var live_master: int=0 if _paused else int(_values["master"])
    _gain(BUS_MASTER,live_master)
    NativeMixer.set_music_master(live_master)
    # Pause both players and gate their bus: a queued mixer callback can
    # briefly emit PCM after stream_paused is set during a crossfade.
    # This is transient; never change or save the user's music preference.
    _gain(BUS_MUSIC,0 if _paused or _intro_paused else int(_values["music"]))
    _gain(BUS_EFFECTS,effective_effects())
    if music!=null:
        music.stream_paused=_paused or _intro_paused or _values["master"]==0 or _values["music"]==0
    if _outgoing!=null:
        _outgoing.stream_paused=_paused or _intro_paused or _values["master"]==0 or _values["music"]==0
    if _values["master"]==0 or effective_effects()==0:
        _stop_effects()

func _clip(name_: String,loop: bool) -> AudioStreamWAV:
    if _clips.has(name_):
        return _clips[name_] as AudioStreamWAV
    var imported: AudioStreamWAV=ResourceLoader.load(ROOT+name_+".wav") as AudioStreamWAV
    if imported==null:
        return null
    var clip: AudioStreamWAV=imported.duplicate() as AudioStreamWAV
    if clip==null or clip.format!=AudioStreamWAV.FORMAT_16_BITS or clip.stereo:
        return null
    clip.loop_mode=AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED
    if loop:
        clip.loop_begin=0
        clip.loop_end=int(clip.data.size()/2)
    _clips[name_]=clip
    return clip

func _load_music(id: String) -> AudioStreamOggVorbis:
    if not Catalog.TRACKS.has(id):
        return null
    var path: String=Catalog.ROOT+id+".ogg"
    if not ResourceLoader.exists(path):
        return null
    var clip:=ResourceLoader.load(path,"AudioStreamOggVorbis",ResourceLoader.CACHE_MODE_IGNORE) as AudioStreamOggVorbis
    if clip!=null:
        clip.loop=Catalog.looped(id)
        clip.loop_offset=0.0
    return clip

func _clear_fade() -> void:
    set_process(false)
    _fade_duration=0.0
    _fade_old_linear=0.0
    _fade_new_start_linear=0.0
    _outgoing_track=""
    if _outgoing!=null:
        _outgoing.stop()
        _outgoing.stream=null

func _switch(id: String, category: String, allow_fallback: bool, position: float=0.0, duration: float=0.55) -> bool:
    if music==null:
        return false
    var resolved: String=id
    var clip: AudioStream
    if active_track==id and music.playing:
        return true
    clip=_load_music(id)
    if clip==null and allow_fallback and Catalog.DEFAULTS.has(category):
        resolved=str(Catalog.DEFAULTS[category])
        if active_track==resolved and music.playing:
            return true
        clip=_load_music(resolved)
        if clip==null:
            resolved="legacy:"+category
            if active_track==resolved and music.playing:
                return true
            clip=_clip(str(MUSIC[category]),true)
    if clip==null:
        return false
    # Snapshot both audible voices before retiring either. Rapid navigation
    # can interrupt a fade while the incoming voice is still almost silent.
    var previous_clip: AudioStream
    var previous_track: String=""
    var previous_position: float=0.0
    var previous_db: float=-80.0
    var incoming_start: float=0.0
    if duration>0.0:
        if music.playing and music.stream!=null and not music.stream_paused:
            previous_clip=music.stream
            previous_track=active_track
            previous_position=music.get_playback_position()
            previous_db=music.volume_db
        if _outgoing.playing and _outgoing.stream!=null and not _outgoing.stream_paused:
            if resolved==_outgoing_track and Catalog.looped(resolved) and position==0.0:
                # Reverse an in-progress fade back to the same looping score.
                # Keep its exact stream, cursor and current level; never
                # layer a second copy of the same composition over itself.
                clip=_outgoing.stream
                position=_outgoing.get_playback_position()
                incoming_start=db_to_linear(_outgoing.volume_db)
            elif previous_clip==null or _outgoing.volume_db>previous_db:
                # A third destination is limited to two voices. Preserve
                # the dominant audible old voice, not a nearly silent one.
                previous_clip=_outgoing.stream
                previous_track=_outgoing_track
                previous_position=_outgoing.get_playback_position()
                previous_db=_outgoing.volume_db
    _clear_fade()
    var can_fade: bool=previous_clip!=null or incoming_start>0.0
    _fade_new_start_linear=incoming_start
    if previous_clip!=null:
        _outgoing.stream=previous_clip
        _outgoing_track=previous_track
        _outgoing.volume_db=previous_db
        _fade_old_linear=db_to_linear(previous_db)
        _outgoing.play(previous_position)
    music.stop()
    music.stream=clip
    active_track=resolved
    _fade_target_db=Catalog.gain(resolved) if clip is AudioStreamOggVorbis else -3.0
    music.volume_db=linear_to_db(maxf(0.0001,incoming_start)) if can_fade else _fade_target_db
    music.play(clampf(position,0.0,maxf(0.0,clip.get_length()-0.02)))
    if can_fade:
        _fade_elapsed=0.0
        _fade_duration=duration
        set_process(true)
    _apply_mix()
    return true

func _process(delta: float) -> void:
    if _fade_duration<=0.0 or music==null or music.stream_paused:
        return
    _fade_elapsed+=delta
    var x: float=clampf(_fade_elapsed/_fade_duration,0.0,1.0)
    # Linear amplitude crossfade: bounded sum, not two full-volume tracks.
    _outgoing.volume_db=linear_to_db(maxf(0.0001,_fade_old_linear*(1.0-x)))
    music.volume_db=linear_to_db(maxf(0.0001,lerpf(_fade_new_start_linear,db_to_linear(_fade_target_db),x)))
    if x>=1.0:
        music.volume_db=_fade_target_db
        _clear_fade()

func set_context(next: String) -> bool:
    if not Catalog.DEFAULTS.has(next):
        return false
    return set_track(str(Catalog.DEFAULTS[next]),next)

func set_track(id: String, category: String) -> bool:
    if not Catalog.TRACKS.has(id) or not MUSIC.has(category):
        return false
    if base_track==id and _base_category==category:
        if active_track==id and not Catalog.looped(id):
            return true
        if not _terminal.is_empty() or not _power.is_empty() or not _critical.is_empty():
            return true
        return _switch(id,category,true)
    # Commit logical state only when a real stream or preserved fallback loads.
    if not _switch(id,category,true):
        return false
    base_track=id
    _base_category=category
    context=category
    _intro_paused=false
    _apply_mix()
    _power=""
    _terminal=""
    _after_result=""
    _critical=""
    _reset_critical_resume()
    _base_position=0.0
    _resume_track=""
    return true

# Presentation pause is independent of application suspension and user mute.
func set_intro_paused(value: bool) -> void:
    if value and (context!="menu" or base_track!="introduccion"):
        return
    _intro_paused=value
    _apply_mix()

func replay_intro() -> bool:
    if context!="menu" or base_track!="introduccion" or active_track!="introduccion" or music.stream==null:
        return false
    _clear_fade()
    _intro_paused=false
    music.stop()
    music.volume_db=Catalog.gain("introduccion")
    music.play(0.0)
    _apply_mix()
    return true

func _reset_critical_resume() -> void:
    _critical_resume_position=0.0
    _critical_resume_track=""

func _base_or_fallback(track: String) -> bool:
    return track==base_track or track=="legacy:"+_base_category or track==str(Catalog.DEFAULTS.get(_base_category,""))

func set_critical(id: String) -> bool:
    if not id.is_empty() and id not in Catalog.CRITICAL:
        return false
    if not _terminal.is_empty():
        return false
    if id==_critical:
        return true
    if not id.is_empty() and not ResourceLoader.exists(Catalog.ROOT+id+".ogg"):
        return false
    var entering: bool=_critical.is_empty() and not id.is_empty()
    var saved_track: String=active_track if _power.is_empty() else _resume_track
    var saved_position: float=music.get_playback_position() if _power.is_empty() else _base_position
    if not _power.is_empty():
        if entering and _base_or_fallback(saved_track) and _critical_resume_track.is_empty():
            _critical_resume_track=saved_track
            _critical_resume_position=saved_position
        _critical=id
        return true
    var position: float=_critical_resume_position if id.is_empty() and _base_or_fallback(_critical_resume_track) else 0.0
    if not _switch(base_track if id.is_empty() else id,_base_category,id.is_empty(),position):
        return false
    if entering and _base_or_fallback(saved_track):
        _critical_resume_track=saved_track
        _critical_resume_position=saved_position
    _critical=id
    if id.is_empty():
        _reset_critical_resume()
    return true

func play_power(faction: String, super_power: bool=false) -> bool:
    # Call only from a confirmed gameplay power event, never a UI preview.
    if context not in ["battle","campaign"] or not _terminal.is_empty() or _paused:
        return false
    if not _power.is_empty() and (not super_power or _power=="superpoder"):
        return false
    var id: String=Catalog.power(faction,super_power)
    if not ResourceLoader.exists(Catalog.ROOT+id+".ogg"):
        id="ruptura_de_limites"
    var previous: String=active_track
    var position: float=music.get_playback_position()
    if not _switch(id,_base_category,false,0.0,0.12):
        return false
    if _power.is_empty():
        _resume_track=previous
        _base_position=position
    _power=id
    return true

func finish_power() -> void:
    if _power.is_empty():
        return
    _power=""
    if not _terminal.is_empty():
        return
    var desired: String=base_track if _critical.is_empty() else _critical
    var resume_base_fallback: bool=_critical.is_empty() and (_resume_track=="legacy:"+_base_category or _resume_track==str(Catalog.DEFAULTS.get(_base_category,"")))
    var position: float=_base_position if _resume_track==desired or resume_base_fallback else 0.0
    if _critical.is_empty() and _base_or_fallback(_critical_resume_track):
        position=_critical_resume_position
    if not _switch(desired,_base_category,_critical.is_empty(),position):
        _critical=""
        _switch(base_track,_base_category,true,_critical_resume_position)
    if _critical.is_empty():
        _reset_critical_resume()
    _resume_track=""
    _base_position=0.0

func show_result(won: bool, final_epilogue: bool=false) -> bool:
    var id: String="la_bandera_permanece" if won else "estandarte_caido"
    if _terminal==id:
        return true
    if not _switch(id,_base_category,false,0.0,0.18):
        return false
    _terminal=id
    _after_result="mas_alla_de_meridian" if won and final_epilogue and context=="campaign" else ""
    _power=""
    _critical=""
    _reset_critical_resume()
    _resume_track=""
    _base_position=0.0
    return true

func clear_result() -> bool:
    if _terminal.is_empty():
        return true
    if not _switch(base_track,_base_category,true):
        return false
    _terminal=""
    _after_result=""
    return true

func _music_finished() -> void:
    if not _power.is_empty():
        finish_power()
    elif not _terminal.is_empty() and not _after_result.is_empty():
        var next: String=_after_result
        _after_result=""
        _switch(next,_base_category,false,0.0,0.0)
    # Other terminal/intro/credits remain silent after their authored ending.

# Bounded voices; never allocate an actor, sound or gameplay event on overflow.
func play_effect(cue: String) -> bool:
    if cue not in EFFECTS or _paused or _values["master"]==0 or effective_effects()==0:
        return false
    for voice in effects:
        if not voice.playing:
            var clip: AudioStreamWAV=_clip(cue,false)
            if clip==null:
                return false
            voice.stream=clip
            voice.play()
            effects_started+=1
            return true
    return false

func _stop_effects() -> void:
    for voice in effects:
        voice.stop()

func set_suspended(value: bool) -> void:
    _paused=value
    if value:
        _stop_effects()
    _apply_mix()

func _notification(what: int) -> void:
    if what==NOTIFICATION_APPLICATION_PAUSED:
        set_suspended(true)
    elif what==NOTIFICATION_APPLICATION_RESUMED:
        set_suspended(false)

func _exit_tree() -> void:
    _clear_fade()
    if music!=null:
        music.stop()
        music.stream=null
    _stop_effects()
    for voice in effects:
        voice.stream=null
    _clips.clear()
