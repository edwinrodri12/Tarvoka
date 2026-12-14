extends SceneTree
# QA only. Exact SFX and music candidates coexist without source edits.
const Player=preload("res://scripts/audio/SfxPlayerV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Director=preload("res://scripts/audio/AudioDirector.gd")
var sfx:Player
var director:Director
var capture:AudioEffectCapture
var rows:Array[Dictionary]=[]
var failures:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("Joint audio QA: "+label)

func _observe(name:String,seconds:float,want_quiet:bool=false)->void:
    await create_timer(seconds,true,false,true).timeout
    var count:int=capture.get_frames_available()
    var samples:PackedVector2Array=capture.get_buffer(count)
    check(count>=int(AudioServer.get_mix_rate()*seconds*0.65) and count==samples.size() and capture.get_discarded_frames()==0,"actual capture coverage "+name)
    var peak:float=0.0
    var energy:float=0.0
    var over:int=0
    var raw:=FileAccess.open("res://receipts/joint_"+name+".f32le",FileAccess.WRITE)
    check(raw!=null,"raw capture "+name)
    for v in samples:
        check(is_finite(v.x) and is_finite(v.y),"finite joint sample "+name)
        var p:float=maxf(absf(v.x),absf(v.y))
        peak=maxf(peak,p)
        energy+=v.x*v.x+v.y*v.y
        if p>1.0:
            over+=1
        if raw!=null:
            raw.store_float(v.x)
            raw.store_float(v.y)
    if raw!=null:
        raw.close()
    var rms:float=sqrt(energy/maxf(1.0,2.0*count))
    var row:Dictionary={"name":name,"frames":count,"rate":AudioServer.get_mix_rate(),"peak":peak,"rms":rms,"overrange":over,"expected_quiet":want_quiet,"quiet":peak<=0.0001,"music_preferences":director.preferences(),"sfx_effects":Mixer.level("effects"),"sfx_ambience":Mixer.level("ambience"),"managed_voices":Mixer.managed_voice_count()}
    rows.append(row)
    print("JOINT_AUDIO "+JSON.stringify(row))

func _settle()->void:
    await create_timer(0.35,true,false,true).timeout
    capture.clear_buffer()

func _run()->void:
    if DisplayServer.get_name()=="headless":
        push_error("Joint audio requires actual display")
        quit(1)
        return
    sfx=Player.new()
    sfx.prewarm_enabled=false
    root.add_child(sfx)
    director=Director.new()
    director.config_path="user://joint_music_qa.cfg"
    root.add_child(director)
    check(Mixer.set_level("effects",100) and Mixer.set_level("ambience",100),"isolated SFX settings")
    check(director.set_preferences({"master":100,"music":100,"effects":100}),"isolated music settings")
    capture=AudioEffectCapture.new()
    capture.buffer_length=4.0
    AudioServer.set_bus_mute(0,false)
    AudioServer.set_bus_volume_db(0,0.0)
    AudioServer.add_bus_effect(0,capture)
    await _settle()
    await _observe("idle",0.45,true)
    check(director.set_context("battle"),"actual music loop")
    await _settle()
    await _observe("music_only",1.8)
    capture.clear_buffer()
    for i in range(8):
        check(not sfx.play_cue("tank_cannon",-6.0).is_empty(),"native SFX voice")
    for cue in ["ui_accept","turn","victory","impact"]:
        check(director.play_effect(cue),"music candidate effect "+cue)
    await _observe("music_and_combat",1.8)
    sfx.stop_all()
    await _settle()
    check(not sfx.play_cue("engine_wheeled",-12.0,-1.0).is_empty(),"continuous native motor")
    check(director.set_preferences({"master":0,"music":100,"effects":100}),"set candidate master zero")
    await _settle()
    await _observe("candidate_master_zero",0.6,true)
    check(director.set_preferences({"master":100,"music":0,"effects":0}),"set candidate music/effects zero")
    await _settle()
    await _observe("candidate_effects_zero",0.6,true)
    check(Mixer.set_level("effects",0) and Mixer.set_level("ambience",0),"both native groups muted")
    await _settle()
    await _observe("both_systems_muted",0.6,true)
    sfx.stop_all()
    director.set_suspended(true)
    var routes:Dictionary={}
    for name in ["Master","TarvokaMaster","TarvokaMusic","TarvokaEffects","TarvokaSFX","TarvokaAmbience"]:
        var index:int=AudioServer.get_bus_index(name)
        if index>=0:
            routes[name]={"index":index,"send":AudioServer.get_bus_send(index) if index>0 else "output","muted":AudioServer.is_bus_mute(index),"db":AudioServer.get_bus_volume_db(index)}
    AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
    sfx.queue_free()
    director.queue_free()
    await process_frame
    await process_frame
    await create_timer(0.35,true,false,true).timeout
    var out:=FileAccess.open("res://receipts/joint.json",FileAccess.WRITE)
    check(out!=null,"joint receipt")
    if out!=null:
        out.store_string(JSON.stringify({"schema":1,"scope":"unmodified pinned native SFX and music candidates; diagnostic only","failures":failures,"windows":rows,"routes":routes},"  "))
        out.close()
    print("Joint audio capture: failures=%d"%failures)
    quit(1 if failures else 0)
