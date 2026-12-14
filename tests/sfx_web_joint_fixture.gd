extends Control
# QA-only native controls for the exact joint reference overlay.
const Player=preload("res://scripts/audio/SfxPlayerV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Director=preload("res://scripts/audio/AudioDirector.gd")
const Bank=preload("res://scripts/audio/SfxBankV1.gd")
const ACTIONS:Array[String]=["music","fx","master_zero","master_full","music_zero","music_full","effects_zero","effects_full","env","stop","prior"]
var sfx:Player
var director:Director
var other:AudioStreamPlayer
var serial:int=0
var prior:int
var master_db:float
var master_mute:bool
var controls:Dictionary={}
var accepted:bool=false
var label:Label

func _ready()->void:
    master_db=AudioServer.get_bus_volume_db(0)
    master_mute=AudioServer.is_bus_mute(0)
    prior=AudioServer.get_bus_count()
    AudioServer.set_bus_count(prior+1)
    AudioServer.set_bus_name(prior,"QA_unrelated")
    AudioServer.set_bus_send(prior,"Master")
    AudioServer.set_bus_volume_db(prior,-17.0)
    sfx=Player.new()
    sfx.prewarm_enabled=false
    add_child(sfx)
    Mixer.set_level("effects",73)
    Mixer.set_level("ambience",100)
    director=Director.new()
    director.config_path="user://joint_web_qa.cfg"
    add_child(director)
    var ok:bool=director.set_preferences({"master":100,"music":100,"effects":100})
    other=AudioStreamPlayer.new()
    other.bus="QA_unrelated"
    other.volume_db=-12.0
    other.tree_exiting.connect(other.stop)
    add_child(other)
    label=Label.new()
    label.position=Vector2(20,16)
    label.text="TARVOKA joint audio reference QA"
    add_child(label)
    for i in range(ACTIONS.size()):
        var key:String=ACTIONS[i]
        var button:=Button.new()
        button.position=Vector2(24+float(i%2)*310.0,50+float(i/2)*60.0)
        button.size=Vector2(280,48)
        button.text=key
        button.pressed.connect(_action.bind(key))
        add_child(button)
        controls[key]=[(button.position.x+button.size.x/2.0)/640.0,(button.position.y+button.size.y/2.0)/480.0]
    _publish("ready",ok)

func _action(key:String)->void:
    serial+=1
    accepted=false
    var values:Dictionary=director.preferences()
    var ok:bool=true
    match key:
        "music":
            ok=director.set_context("battle")
        "fx":
            accepted=not sfx.play_cue("engine_wheeled",-12.0,-1.0).is_empty()
        "master_zero","master_full":
            values["master"]=0 if key=="master_zero" else 100
            ok=director.set_preferences(values)
        "music_zero","music_full":
            values["music"]=0 if key=="music_zero" else 100
            ok=director.set_preferences(values)
        "effects_zero","effects_full":
            values["effects"]=0 if key=="effects_zero" else 100
            ok=director.set_preferences(values)
        "env":
            sfx.set_weather("rain",true,"coastal")
        "stop":
            sfx.stop_all()
            other.stop()
            values["music"]=0
            ok=director.set_preferences(values)
        "prior":
            other.stream=Bank.clip("engine_wheeled")
            other.play()
    label.text=key+" #"+str(serial)
    _publish(key,ok)

func _publish(key:String,ok:bool)->void:
    var routes:Dictionary={}
    for name in ["TarvokaSFX","TarvokaAmbience","TarvokaMaster","TarvokaMusic","TarvokaEffects"]:
        var i:int=AudioServer.get_bus_index(name)
        if i>0:
            routes[name]={"index":i,"send":AudioServer.get_bus_send(i),"muted":AudioServer.is_bus_mute(i)}
    var p:int=AudioServer.get_bus_index("QA_unrelated")
    var state:Dictionary={"serial":serial,"action":key,"ok":ok,"accepted":accepted,"controls":controls,"preferences":director.preferences(),"routes":routes,"effective_fx":Mixer.level("effects"),"standalone_fx":Mixer.load_config()["effects"],"managed_count":Mixer.managed_voice_count(),"master_unchanged":AudioServer.get_bus_index("Master")==0 and is_equal_approx(AudioServer.get_bus_volume_db(0),master_db) and AudioServer.is_bus_mute(0)==master_mute,"prior_unchanged":p==prior and AudioServer.get_bus_send(p)=="Master" and is_equal_approx(AudioServer.get_bus_volume_db(p),-17.0)}
    if OS.has_feature("web"):
        JavaScriptBridge.eval("window.__tarvokaJointAudio="+JSON.stringify(state),true)
