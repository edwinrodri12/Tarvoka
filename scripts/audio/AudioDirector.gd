extends Node
class_name TarvokaAudioDirector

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
var music: AudioStreamPlayer
var effects: Array[AudioStreamPlayer]=[]
var context: String=""
var _values: Dictionary=Prefs.defaults()
var _clips: Dictionary={}
var _paused: bool=false
var effects_started: int=0

func _ready() -> void:
    process_mode=Node.PROCESS_MODE_ALWAYS
    _bus(BUS_MASTER,&"Master")
    _bus(BUS_MUSIC,BUS_MASTER)
    _bus(BUS_EFFECTS,BUS_MASTER)
    _values=Prefs.read(config_path)
    music=AudioStreamPlayer.new()
    music.name="Music"
    music.bus=BUS_MUSIC
    music.volume_db=-3.0
    add_child(music)
    for index in range(VOICES):
        var voice:=AudioStreamPlayer.new()
        voice.name="Effect%d"%index
        voice.bus=BUS_EFFECTS
        voice.max_polyphony=1
        voice.volume_db=-6.0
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

func _apply_mix() -> void:
    _gain(BUS_MASTER,int(_values["master"]))
    _gain(BUS_MUSIC,int(_values["music"]))
    _gain(BUS_EFFECTS,int(_values["effects"]))
    if music!=null:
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

func _music_clip(next: String) -> AudioStream:
    if APPROVED_MUSIC.has(next):
        var path: String=str(APPROVED_MUSIC[next])
        if _clips.has(path):
            return _clips[path] as AudioStreamOggVorbis
        if ResourceLoader.exists(path):
            var imported:=ResourceLoader.load(path) as AudioStreamOggVorbis
            if imported!=null:
                var clip:=imported.duplicate() as AudioStreamOggVorbis
                if clip!=null:
                    # Main theme repeats after its composed ending; battle is a cyclic score.
                    clip.loop=true
                    clip.loop_offset=0.0
                    _clips[path]=clip
                    return clip
    return _clip(str(MUSIC[next]),true)

func set_context(next: String) -> bool:
    if music==null or not MUSIC.has(next):
        return false
    if context==next and music.playing:
        return true
    var clip: AudioStream=_music_clip(next)
    if clip==null:
        return false
    music.stop()
    music.stream=clip
    # Keep headroom for four concurrent legacy effects; do not modify the score.
    music.volume_db=-9.0 if clip is AudioStreamOggVorbis else -3.0
    context=next
    music.play()
    _apply_mix()
    return true

# Bounded voices; never allocate an actor, sound or gameplay event on overflow.
func play_effect(cue: String) -> bool:
    if cue not in EFFECTS or _paused or _values["master"]==0 or _values["effects"]==0:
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
    if music!=null:
        music.stop()
    _stop_effects()
