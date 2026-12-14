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
    check(Mixer.set_level("effects",73) and Mixer.set_level("ambience",100),"standalone SFX settings")
    var other_index:int=AudioServer.get_bus_count()
    AudioServer.set_bus_count(other_index+1)
    AudioServer.set_bus_name(other_index,"QA_unrelated")
    AudioServer.set_bus_send(other_index,"Master")
    AudioServer.set_bus_volume_db(other_index,-17.0)
    director=Director.new()
    director.config_path="user://joint_music_qa.cfg"
    root.add_child(director)
    check(director.set_preferences({"master":100,"music":100,"effects":100}),"isolated combined settings")
    check(Mixer.level("effects")==100 and not Mixer.set_level("effects",50),"one effects authority in combined session")
    check(Mixer.load_config()["effects"]==73,"standalone persisted value preserved")
    check(AudioServer.get_bus_send(AudioServer.get_bus_index(Mixer.SFX))=="TarvokaMaster" and AudioServer.get_bus_send(AudioServer.get_bus_index(Mixer.AMBIENCE))=="TarvokaMaster","managed groups route through combined master")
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
    await _stress_simultaneous_groups()
    await _failed_combined_preferences()
    sfx.stop_all()
    await _settle()
    check(not sfx.play_cue("engine_wheeled",-12.0,-1.0).is_empty(),"continuous native motor")
    check(director.set_preferences({"master":0,"music":100,"effects":100}),"set candidate master zero")
    await _settle()
    await _observe("candidate_master_zero",0.6,true)
    check(sfx.play_cue("engine_wheeled",-12.0,-1.0).is_empty(),"master mute rejects fresh SFX")
    check(director.set_preferences({"master":100,"music":100,"effects":0}),"effects zero preserves music")
    await _settle()
    await _observe("music_effects_zero",0.6)
    check(Mixer.managed_voice_count()==0,"old motor does not resurrect")
    check(director.set_preferences({"master":100,"music":0,"effects":0}),"set candidate music/effects zero")
    await _settle()
    await _observe("candidate_effects_zero",0.6,true)
    check(sfx.play_cue("engine_wheeled",-12.0,-1.0).is_empty(),"effects mute rejects fresh SFX")
    sfx.set_weather("rain",true,"coastal")
    await create_timer(1.4,true,false,true).timeout
    capture.clear_buffer()
    await _observe("ambience_independent",0.6)
    check(director.set_preferences({"master":0,"music":0,"effects":0}),"master mutes ambience too")
    await _settle()
    await _observe("ambience_master_zero",0.6,true)
    check(director.set_preferences({"master":100,"music":0,"effects":100}),"restore combined master and effects")
    await _settle()
    await _observe("restore_no_stale",0.6,true)
    check(Mixer.managed_voice_count()==0,"no old weather or motor reservation")
    check(not sfx.play_cue("engine_wheeled",-12.0,-1.0).is_empty(),"fresh native motor after restore")
    await _settle()
    await _observe("fresh_after_restore",0.6)
    sfx.stop_all()
    check(director.set_preferences({"master":100,"music":0,"effects":0}) and Mixer.set_level("ambience",0),"all combined groups muted")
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
    director.queue_free()
    await process_frame
    await process_frame
    check(Mixer.level("effects")==73 and Mixer.load_config()["effects"]==73,"unbind restores original local preference")
    check(AudioServer.get_bus_send(AudioServer.get_bus_index(Mixer.SFX))=="Master" and AudioServer.get_bus_send(AudioServer.get_bus_index(Mixer.AMBIENCE))=="Master","unbind restores native routes")
    check(AudioServer.get_bus_index("QA_unrelated")==other_index and AudioServer.get_bus_send(other_index)=="Master" and is_equal_approx(AudioServer.get_bus_volume_db(other_index),-17.0),"unrelated bus unchanged")
    sfx.queue_free()
    await process_frame
    await process_frame
    await create_timer(0.35,true,false,true).timeout
    var out:=FileAccess.open("res://receipts/joint.json",FileAccess.WRITE)
    check(out!=null,"joint receipt")
    if out!=null:
        out.store_string(JSON.stringify({"schema":1,"scope":"isolated reference overlay on exact pinned SFX and music candidates; not final UI or profile migration","failures":failures,"windows":rows,"routes":routes},"  "))
        out.close()
    print("Joint audio capture: failures=%d"%failures)
    quit(1 if failures else 0)

# Deliberately stress the exact reference mix at full user gains; this is
# stronger than a typical tactical turn and not a synthetic oscillator.
# Two actual eight-slot SFX owners, an ambient bed, all four music-director
# effects and each original music loop play concurrently.
func _stress_simultaneous_groups() -> void:
    var secondary:=Player.new()
    secondary.prewarm_enabled=false
    root.add_child(secondary)
    for context_name in ["menu","battle","campaign"]:
        sfx.stop_all()
        secondary.stop_all()
        director._stop_effects()
        check(director.set_context(context_name),"stress original loop "+context_name)
        check(director.set_preferences({"master":100,"music":100,"effects":100}),"stress all gains "+context_name)
        check(Mixer.set_level("ambience",100),"stress environment gain")
        sfx.set_weather("rain",true,"coastal")
        await create_timer(1.4,true,false,true).timeout
        check(sfx._weather.playing and director.music.playing,"stress weather and music active "+context_name)
        capture.clear_buffer()
        for i in range(Player.MAX_VOICES):
            check(not sfx.play_cue("explosion_heavy",-6.0).is_empty(),"stress first owner "+context_name)
            check(not secondary.play_cue("tank_cannon",-6.0).is_empty(),"stress second owner "+context_name)
        for cue in ["ui_accept","ui_cancel","turn","victory"]:
            check(director.play_effect(cue),"stress director voice "+cue)
        check(Mixer.managed_voice_count()==2*Player.MAX_VOICES+1,"stress exact managed inventory "+context_name)
        var director_count: int=0
        for voice in director.effects:
            if voice.playing:
                director_count+=1
        check(director_count==4,"stress four independent director effects")
        await _observe("stress_"+context_name,1.8)
    sfx.stop_all()
    secondary.stop_all()
    director._stop_effects()
    secondary.queue_free()
    await process_frame
    await process_frame
    check(not is_instance_valid(secondary),"stress second owner retired")
    check(Mixer.managed_voice_count()==0,"stress all managed reservations released")
    check(director.set_context("battle"),"restore original compatibility context")
    await _settle()

# Exercise the exact new SFX transaction while the reference director owns
# both managed routes. Fail both storage paths while sound is already active.
func _failed_combined_preferences() -> void:
    check(director.set_preferences({"master":100,"music":100,"effects":100}),"joint transaction initial director values")
    check(Mixer.set_level("ambience",100),"joint transaction initial ambience")
    var music_bytes: PackedByteArray=FileAccess.get_file_as_bytes(director.config_path)
    var sfx_bytes: PackedByteArray=FileAccess.get_file_as_bytes(Mixer.PATH)
    check(not music_bytes.is_empty() and not sfx_bytes.is_empty(),"joint transaction persisted profiles")
    var music_blocked: String=ProjectSettings.globalize_path(director.config_path+".tmp")
    var sfx_blocked: String=ProjectSettings.globalize_path(Mixer.PATH+".tmp")
    var h: Dictionary=sfx.play_cue("engine_wheeled",-12.0,-1.0)
    sfx.set_weather("rain",true,"coastal")
    await create_timer(1.4,true,false,true).timeout
    check(not h.is_empty() and sfx._weather.playing and director.music.playing,"joint transaction active streams")
    var fx_generation: int=Mixer.mute_generation(Mixer.SFX)
    var env_generation: int=Mixer.mute_generation(Mixer.AMBIENCE)
    check(DirAccess.make_dir_absolute(music_blocked)==OK,"joint transaction obstruct music write")
    check(DirAccess.make_dir_absolute(sfx_blocked)==OK,"joint transaction obstruct SFX write")
    check(not director.set_preferences({"master":0,"music":0,"effects":0}),"joint transaction failed director commit")
    check(not Mixer.set_level("ambience",0),"joint transaction failed ambience commit")
    check(not Mixer.set_level("effects",0),"standalone effect authority stays blocked")
    check(director.preferences()=={"master":100,"music":100,"effects":100} and Mixer.level("effects")==100 and Mixer.level("ambience")==100,"joint transaction retained effective preferences")
    check(FileAccess.get_file_as_bytes(director.config_path)==music_bytes and FileAccess.get_file_as_bytes(Mixer.PATH)==sfx_bytes,"joint transaction retained exact profile bytes")
    check(not Mixer.bus_muted(Mixer.SFX) and not Mixer.bus_muted(Mixer.AMBIENCE) and Mixer.mute_generation(Mixer.SFX)==fx_generation and Mixer.mute_generation(Mixer.AMBIENCE)==env_generation,"joint transaction retained live buses and generations")
    check(not director.music.stream_paused,"joint transaction keeps music unpaused")
    if not h.is_empty():
        check(sfx._voices[h["index"]].playing,"joint transaction keeps motor playing")
    check(sfx._weather.playing,"joint transaction keeps ambient stream")
    capture.clear_buffer()
    await _observe("failed_profile_retains_mix",0.6)
    check(DirAccess.remove_absolute(music_blocked)==OK,"joint transaction unblock director")
    check(DirAccess.remove_absolute(sfx_blocked)==OK,"joint transaction unblock SFX")
    check(director.set_preferences({"master":0,"music":0,"effects":0}),"joint transaction successful director retry")
    check(Mixer.set_level("ambience",0),"joint transaction successful ambient retry")
    await _settle()
    await _observe("profile_retry_silent",0.6,true)
    check(Mixer.managed_voice_count()==0,"joint transaction successful retry retires streams")
    check(director.set_preferences({"master":100,"music":100,"effects":100}) and Mixer.set_level("ambience",100),"joint transaction restore previous levels")
    await _settle()
