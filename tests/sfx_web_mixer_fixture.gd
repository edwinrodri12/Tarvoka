extends Control
# QA-only Web scene: native buttons call the production mixer and player.
# No JS playback, gain changes, audio resume, or alternate PCM.
const Bank=preload("res://scripts/audio/SfxBankV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Player=preload("res://scripts/audio/SfxPlayerV1.gd")
const OTHER: String="QA_existing_bus"
const ACTIONS: Array[String]=["start_fx","mute_fx","restore_fx","start_env","mute_env","restore_env","stop","start_other","burst8","burst16","burst_staggered","started_mute","started_replace"]
var audio: Player
var second: Player
var other: AudioStreamPlayer
var serial: int=0
var started: Array[String]=[]
var controls: Dictionary={}
var initial_count: int=0
var master_db: float=0.0
var master_mute: bool=false
var last_handle: bool=false
var nested_handle: Dictionary={}
var started_mute_saved: bool=false
var burst_count:int=0
var burst_epoch:int=0
var burst_complete:int=0
var label: Label

func _ready() -> void:
    initial_count=AudioServer.get_bus_count()
    master_db=AudioServer.get_bus_volume_db(0)
    master_mute=AudioServer.is_bus_mute(0)
    AudioServer.set_bus_count(initial_count+1)
    AudioServer.set_bus_name(initial_count,OTHER)
    AudioServer.set_bus_send(initial_count,"Master")
    AudioServer.set_bus_volume_db(initial_count,-17.0)
    audio=Player.new()
    audio.prewarm_enabled=false
    add_child(audio)
    audio.cue_started.connect(func(cue: String) -> void: started.append(cue))
    second=Player.new()
    second.prewarm_enabled=false
    add_child(second)
    second.cue_started.connect(func(cue: String) -> void: started.append(cue))
    other=AudioStreamPlayer.new()
    other.bus=OTHER
    other.volume_db=-12.0
    other.tree_exiting.connect(other.stop)
    add_child(other)
    label=Label.new()
    label.position=Vector2(24,20)
    label.text="TARVOKA · isolated Web audio QA"
    add_child(label)
    for i in range(ACTIONS.size()):
        var key: String=ACTIONS[i]
        var button:=Button.new()
        button.position=Vector2(24+float(i%2)*310.0,55+float(i/2)*56.0)
        button.size=Vector2(280,48)
        button.text=key
        button.pressed.connect(_action.bind(key))
        add_child(button)
        controls[key]=[(button.position.x+button.size.x/2.0)/640.0,(button.position.y+button.size.y/2.0)/480.0]
    _publish("ready",true)

func _action(key: String) -> void:
    serial+=1
    last_handle=false
    nested_handle={}
    started_mute_saved=false
    var ok: bool=true
    match key:
        "start_fx":
            last_handle=not audio.play_cue("engine_wheeled",-12.0,-1.0).is_empty()
        "mute_fx":
            ok=Mixer.set_level("effects",0)
        "restore_fx":
            ok=Mixer.set_level("effects",80)
        "start_env":
            audio.set_weather("rain",true,"coastal")
        "mute_env":
            ok=Mixer.set_level("ambience",0)
        "restore_env":
            ok=Mixer.set_level("ambience",65)
        "stop":
            burst_epoch+=1
            audio.stop_all()
            second.stop_all()
            other.stop()
        "start_other":
            other.stream=Bank.clip("engine_wheeled")
            other.play()
        "started_mute","started_replace":
            audio.stop_all()
            second.stop_all()
            other.stop()
            audio.cue_started.connect(_mute_from_started.bind(key=="started_replace"),CONNECT_ONE_SHOT)
            last_handle=not audio.play_cue("engine_wheeled",-12.0,-1.0).is_empty()
            ok=started_mute_saved
        "burst8","burst16","burst_staggered":
            audio.stop_all()
            second.stop_all()
            other.stop()
            ok=Mixer.set_level("effects",100)
            burst_epoch+=1
            burst_count=0
            burst_complete=0
            if key=="burst_staggered":
                _stagger_burst(burst_epoch,serial)
            else:
                for i in range(8 if key=="burst8" else 16):
                    var player: Player=audio if i<8 else second
                    if not player.play_cue("tank_cannon",-10.0).is_empty():
                        burst_count+=1
                burst_complete=serial
    label.text="TARVOKA · "+key+" #"+str(serial)
    _publish(key,ok)

func _mute_from_started(_cue: String,replace: bool) -> void:
    started_mute_saved=Mixer.set_level("effects",0) and Mixer.set_level("effects",80)
    if started_mute_saved and replace:
        nested_handle=audio.play_cue("engine_tracked",-12.0,-1.0)

func _stagger_burst(epoch:int,action_serial:int)->void:
    for i in range(8):
        if epoch!=burst_epoch or serial!=action_serial:
            return
        if not audio.play_cue("explosion_heavy",-10.0).is_empty():
            burst_count+=1
        await get_tree().create_timer(0.025).timeout
    if epoch==burst_epoch and serial==action_serial:
        burst_complete=serial
        _publish("burst_staggered",true)

func _publish(key: String,ok: bool) -> void:
    var fx: int=AudioServer.get_bus_index(Mixer.SFX)
    var env: int=AudioServer.get_bus_index(Mixer.AMBIENCE)
    var prior: int=AudioServer.get_bus_index(OTHER)
    var live_cues: Array[String]=[]
    for voice in audio._voices:
        if voice.playing:
            live_cues.append(str(voice.get_meta("cue","")))
    var state: Dictionary={
        "serial":serial,"action":key,"ok":ok,"handle":last_handle,"controls":controls,
        "nested_handle":not nested_handle.is_empty(),"started_mute_saved":started_mute_saved,"live_cues":live_cues,
        "started":started.duplicate(),"burst_count":burst_count,"burst_complete":burst_complete,
        "managed_count":Mixer.managed_voice_count(),"master_index":AudioServer.get_bus_index("Master"),
        "master_unchanged":is_equal_approx(AudioServer.get_bus_volume_db(0),master_db) and AudioServer.is_bus_mute(0)==master_mute,
        "count":AudioServer.get_bus_count(),"initial":initial_count,"prior":prior,"effects":fx,"ambience":env,
        "prior_unchanged":prior==initial_count and AudioServer.get_bus_send(prior)=="Master" and is_equal_approx(AudioServer.get_bus_volume_db(prior),-17.0) and not AudioServer.is_bus_mute(prior),
        "fx_route":AudioServer.get_bus_send(fx),"env_route":AudioServer.get_bus_send(env),
        "fx_muted":Mixer.bus_muted(Mixer.SFX),"env_muted":Mixer.bus_muted(Mixer.AMBIENCE),
        "engine_source":Bank.source_of("engine_wheeled"),"rain_source":Bank.source_of("rain")
    }
    if OS.has_feature("web"):
        JavaScriptBridge.eval("window.__tarvokaCoreAudio="+JSON.stringify(state),true)
