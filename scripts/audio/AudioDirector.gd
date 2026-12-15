extends Node
class_name TarvokaAudioDirector

const Prefs=preload("res://scripts/audio/AudioPreferencesV2.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const SfxPlayer=preload("res://scripts/audio/SfxPlayerV1.gd")
const BUS_MASTER: StringName=&"TarvokaMaster"
const BUS_MUSIC: StringName=&"TarvokaMusic"
const BUS_EFFECTS: StringName=&"TarvokaEffects"
const ROOT: String="res://assets/audio/v1/"
const MUSIC: Dictionary={"menu":"menu_loop","battle":"battle_loop","campaign":"campaign_loop"}
const EFFECTS: Array[String]=["ui_accept","ui_cancel","ui_denied","turn","victory","defeat"]
const VOICES: int=4
var config_path: String=Prefs.PATH
var legacy_audio_path: String=Prefs.LEGACY_AUDIO
var legacy_sfx_path: String=Prefs.LEGACY_SFX
var profile_status: String=""
var music: AudioStreamPlayer
var effects: Array[AudioStreamPlayer]=[]
var context: String=""
var _values: Dictionary=Prefs.DEFAULTS.duplicate()
var _clips: Dictionary={}
var _paused: bool=false
var effects_started: int=0
# _ready runs only once unless explicitly requested. A director can leave
# and re-enter the tree while its children remain valid.
var _ready_attempted: bool=false
var _players_created: bool=false

func _enter_tree() -> void:
    remove_meta(SfxPlayer.RETIRING_META)

func _ready() -> void:
    _ready_attempted=true
    process_mode=Node.PROCESS_MODE_ALWAYS
    _activate_session()

func _activate_session() -> void:
    # Reacquire only the actual live combined session. Never steal another
    # owner's mixer or restart music/UI effects from the retired session.
    if not SfxPlayer.tree_accepts_audio(self) or not Mixer.combined_available_for(self):
        profile_status="owner_busy"
        return
    _bus(BUS_MASTER,&"Master")
    _bus(BUS_MUSIC,BUS_MASTER)
    _bus(BUS_EFFECTS,BUS_MASTER)
    if not Mixer.bind_combined_mix(self,str(BUS_MASTER)):
        profile_status="owner_busy"
        return
    var loaded: Dictionary=Prefs.open_or_migrate(config_path,legacy_audio_path,legacy_sfx_path)
    profile_status=str(loaded["status"])
    _values=loaded["values"].duplicate()
    if not _players_created:
        music=AudioStreamPlayer.new()
        music.name="Music"
        music.bus=BUS_MUSIC
        music.volume_db=-3.0
        music.tree_exiting.connect(_retire_child.bind(music))
        music.tree_entered.connect(_activate_child.bind(music))
        add_child(music)
        for index in range(VOICES):
            var voice:=AudioStreamPlayer.new()
            voice.name="Effect%d"%index
            voice.bus=BUS_EFFECTS
            voice.max_polyphony=1
            voice.volume_db=-6.0
            voice.tree_exiting.connect(_retire_child.bind(voice))
            voice.tree_entered.connect(_activate_child.bind(voice))
            voice.finished.connect(_release_finished_stream.bind(voice))
            add_child(voice)
            effects.append(voice)
        _players_created=true
    _apply_mix()

static func _bus(name_: StringName,send: StringName) -> int:
    var index: int=AudioServer.get_bus_index(name_)
    if index<0:
        index=AudioServer.get_bus_count()
        AudioServer.set_bus_count(index+1)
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
    if not SfxPlayer.tree_accepts_audio(self) or not Mixer._combined_owned_by(self) or not Prefs.valid(values) or not Prefs.write(values,config_path):
        return false
    _values=values.duplicate()
    profile_status="existing"
    _apply_mix()
    return true

func _owns_live_voice(voice: Variant) -> bool:
    return is_instance_valid(voice) and voice is AudioStreamPlayer and voice.get_parent()==self and SfxPlayer.tree_accepts_audio(voice)

func _apply_mix() -> void:
    if not SfxPlayer.tree_accepts_audio(self) or not Mixer._combined_owned_by(self):
        return
    _gain(BUS_MASTER,int(_values["master"]))
    _gain(BUS_MUSIC,int(_values["music"]))
    _gain(BUS_EFFECTS,int(_values["effects"]))
    if not Mixer.update_combined_mix(self,int(_values["effects"]),int(_values["ambience"]),_values["master"]==0):
        push_error("Cannot update combined audio session")
    if _owns_live_voice(music):
        music.stream_paused=_paused or _values["master"]==0 or _values["music"]==0
    if _values["master"]==0 or _values["effects"]==0:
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

func set_context(next: String) -> bool:
    # Deferred visibility callbacks can outlive the scene and its child players.
    if not SfxPlayer.tree_accepts_audio(self) or not _owns_live_voice(music) or not Mixer._combined_owned_by(self) or not MUSIC.has(next):
        return false
    if context==next and music.playing:
        return true
    var clip: AudioStreamWAV=_clip(str(MUSIC[next]),true)
    if clip==null:
        return false
    music.stop()
    music.stream=clip
    context=next
    music.play()
    _apply_mix()
    return true

# Bounded voices; never allocate an actor, sound or gameplay event on overflow.
func play_effect(cue: String) -> bool:
    if not SfxPlayer.tree_accepts_audio(self) or not Mixer._combined_owned_by(self) or cue not in EFFECTS or _paused or _values["master"]==0 or _values["effects"]==0:
        return false
    for voice in effects:
        if _owns_live_voice(voice) and not voice.playing:
            var clip: AudioStreamWAV=_clip(cue,false)
            if clip==null:
                return false
            voice.stream=clip
            voice.play()
            effects_started+=1
            return true
    return false

func _retire_child(voice: AudioStreamPlayer) -> void:
    if is_instance_valid(voice) and voice.get_parent()==self:
        voice.set_meta(SfxPlayer.RETIRING_META,true)
        _release_stream(voice)

func _activate_child(voice: AudioStreamPlayer) -> void:
    if is_instance_valid(voice):
        voice.remove_meta(SfxPlayer.RETIRING_META)

# Release per-player references while the scene tree is still live.
# The director's clip cache is independent and is cleared on owner exit.
func _release_stream(voice: AudioStreamPlayer) -> void:
    # Child exit has already released the original stream; do not interfere
    # with a transferred player's subsequent independent playback.
    if is_instance_valid(voice) and voice.get_parent()==self:
        voice.stop()
        if voice.stream!=null:
            voice.stream=null

func _release_finished_stream(voice: AudioStreamPlayer) -> void:
    if is_instance_valid(voice) and not voice.playing:
        _release_stream(voice)

func _stop_effects() -> void:
    for voice in effects:
        _release_stream(voice)

func set_suspended(value: bool) -> void:
    _paused=value
    if value:
        _stop_effects()
    _apply_mix()

func _notification(what: int) -> void:
    if what==NOTIFICATION_POST_ENTER_TREE and _ready_attempted:
        # Children have entered; their retirement markers have been cleared.
        # Restore the persisted current profile, not a stale detached draft.
        _activate_session()
    elif what==NOTIFICATION_APPLICATION_PAUSED:
        set_suspended(true)
    elif what==NOTIFICATION_APPLICATION_RESUMED:
        set_suspended(false)

func _exit_tree() -> void:
    set_meta(SfxPlayer.RETIRING_META,true)
    _release_stream(music)
    _stop_effects()
    _clips.clear()
    Mixer.unbind_combined_mix(self)
