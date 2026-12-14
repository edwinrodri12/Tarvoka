extends SceneTree
# QA only. Exact SFX and music candidates coexist without source edits.
const Player=preload("res://scripts/audio/SfxPlayerV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Director=preload("res://scripts/audio/AudioDirector.gd")
const Legacy=preload("res://scripts/audio/AudioPreferences.gd")
const Prefs=preload("res://scripts/audio/AudioPreferencesV2.gd")
const V2_PATH: String="user://joint_profile_v2_qa.cfg"
const LEGACY_MUSIC_PATH: String="user://joint_music_qa.cfg"
var legacy_music_bytes: PackedByteArray
var legacy_sfx_bytes: PackedByteArray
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
    check(Legacy.write({"master":55,"music":35,"effects":20},LEGACY_MUSIC_PATH),"seed legacy music profile")
    legacy_music_bytes=FileAccess.get_file_as_bytes(LEGACY_MUSIC_PATH)
    legacy_sfx_bytes=FileAccess.get_file_as_bytes(Mixer.PATH)
    director.config_path=V2_PATH
    director.legacy_audio_path=LEGACY_MUSIC_PATH
    root.add_child(director)
    check(director.profile_status=="migrated" and director.preferences()=={"master":55,"music":35,"effects":73,"ambience":100},"actual startup migrates both legacy profiles")
    check(Prefs.open_or_migrate(V2_PATH,LEGACY_MUSIC_PATH,Mixer.PATH)["values"]==director.preferences(),"actual migrated V2 is persisted")
    check(Mixer.level("effects")==73 and Mixer.level("ambience")==100,"migration applied to both live managed buses")
    check(director.set_preferences({"master":100,"music":100,"effects":100,"ambience":100}),"isolated combined settings")
    check(Mixer.level("effects")==100 and not Mixer.set_level("effects",50) and not Mixer.set_level("ambience",50),"one authority for both managed groups")
    var before_tactical: int=director.effects_started
    for cue in ["move","attack","impact"]:
        check(not director.play_effect(cue),"generic tactical duplicate denied "+cue)
    check(director.effects_started==before_tactical,"generic tactical duplicate does not allocate a voice")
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
    for cue in ["ui_accept","turn","victory","ui_cancel"]:
        check(director.play_effect(cue),"music candidate effect "+cue)
    await _observe("music_and_combat",1.8)
    await _stress_simultaneous_groups()
    await _failed_combined_preferences()
    await _check_competing_owner()
    sfx.stop_all()
    await _settle()
    check(not sfx.play_cue("engine_wheeled",-12.0,-1.0).is_empty(),"continuous native motor")
    check(director.set_preferences({"master":0,"music":100,"effects":100,"ambience":100}),"set candidate master zero")
    await _settle()
    await _observe("candidate_master_zero",0.6,true)
    check(sfx.play_cue("engine_wheeled",-12.0,-1.0).is_empty(),"master mute rejects fresh SFX")
    check(director.set_preferences({"master":100,"music":100,"effects":0,"ambience":100}),"effects zero preserves music")
    await _settle()
    await _observe("music_effects_zero",0.6)
    check(Mixer.managed_voice_count()==0,"old motor does not resurrect")
    check(director.set_preferences({"master":100,"music":0,"effects":0,"ambience":100}),"set candidate music/effects zero")
    await _settle()
    await _observe("candidate_effects_zero",0.6,true)
    check(sfx.play_cue("engine_wheeled",-12.0,-1.0).is_empty(),"effects mute rejects fresh SFX")
    sfx.set_weather("rain",true,"coastal")
    await create_timer(1.4,true,false,true).timeout
    capture.clear_buffer()
    await _observe("ambience_independent",0.6)
    check(director.set_preferences({"master":0,"music":0,"effects":0,"ambience":100}),"master mutes ambience too")
    await _settle()
    await _observe("ambience_master_zero",0.6,true)
    check(director.set_preferences({"master":100,"music":0,"effects":100,"ambience":100}),"restore combined master and effects")
    await _settle()
    await _observe("restore_no_stale",0.6,true)
    check(Mixer.managed_voice_count()==0,"no old weather or motor reservation")
    check(not sfx.play_cue("engine_wheeled",-12.0,-1.0).is_empty(),"fresh native motor after restore")
    await _settle()
    await _observe("fresh_after_restore",0.6)
    sfx.stop_all()
    check(director.set_preferences({"master":100,"music":0,"effects":0,"ambience":0}),"all combined groups muted in one commit")
    await _settle()
    await _observe("both_systems_muted",0.6,true)
    sfx.stop_all()
    director.set_suspended(true)
    var routes:Dictionary={}
    for name in ["Master","TarvokaMaster","TarvokaMusic","TarvokaEffects","TarvokaSFX","TarvokaAmbience"]:
        var index:int=AudioServer.get_bus_index(name)
        if index>=0:
            routes[name]={"index":index,"send":AudioServer.get_bus_send(index) if index>0 else "output","muted":AudioServer.is_bus_mute(index),"db":AudioServer.get_bus_volume_db(index)}
    director.queue_free()
    await process_frame
    await process_frame
    check(Mixer.level("effects")==73 and Mixer.load_config()["effects"]==73,"unbind restores original local preference")
    check(AudioServer.get_bus_send(AudioServer.get_bus_index(Mixer.SFX))=="Master" and AudioServer.get_bus_send(AudioServer.get_bus_index(Mixer.AMBIENCE))=="Master","unbind restores native routes")
    check(AudioServer.get_bus_index("QA_unrelated")==other_index and AudioServer.get_bus_send(other_index)=="Master" and is_equal_approx(AudioServer.get_bus_volume_db(other_index),-17.0),"unrelated bus unchanged")
    check(FileAccess.get_file_as_bytes(LEGACY_MUSIC_PATH)==legacy_music_bytes and FileAccess.get_file_as_bytes(Mixer.PATH)==legacy_sfx_bytes,"legacy bytes untouched after complete session")
    director=Director.new()
    director.config_path=V2_PATH
    director.legacy_audio_path=LEGACY_MUSIC_PATH
    root.add_child(director)
    check(director.profile_status=="existing" and director.preferences()=={"master":100,"music":0,"effects":0,"ambience":0},"recreated director uses committed V2 not legacy")
    check(Mixer.level("effects")==0 and Mixer.level("ambience")==0,"recreated session restores both managed mutes")
    check(director.set_context("battle"),"recreated actual music context")
    sfx.set_weather("rain",true,"coastal")
    check(sfx.play_cue("engine_wheeled",-12.0,-1.0).is_empty(),"recreated profile rejects motor")
    await _settle()
    await _observe("unified_recreated_silent",0.6,true)
    AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
    director.queue_free()
    sfx.queue_free()
    await process_frame
    await process_frame
    await create_timer(0.35,true,false,true).timeout
    var out:=FileAccess.open("res://receipts/joint.json",FileAccess.WRITE)
    check(out!=null,"joint receipt")
    if out!=null:
        out.store_string(JSON.stringify({"schema":1,"scope":"isolated unified V2 live reference on exact pinned SFX and music candidates; not final UI","failures":failures,"windows":rows,"routes":routes},"  "))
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
        check(director.set_preferences({"master":100,"music":100,"effects":100,"ambience":100}),"stress all gains "+context_name)
        check(Mixer.level("ambience")==100,"stress environment gain comes from V2")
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

# One actual profile commit governs all four live levels. A failed write
# must preserve the previous sound, both old files, and mute generations.
func _failed_combined_preferences() -> void:
    var full: Dictionary={"master":100,"music":100,"effects":100,"ambience":100}
    check(director.set_preferences(full),"unified transaction initial values")
    var profile_bytes: PackedByteArray=FileAccess.get_file_as_bytes(V2_PATH)
    check(not profile_bytes.is_empty(),"unified persisted profile")
    var blocked: String=ProjectSettings.globalize_path(V2_PATH+".tmp")
    var h: Dictionary=sfx.play_cue("engine_wheeled",-12.0,-1.0)
    sfx.set_weather("rain",true,"coastal")
    await create_timer(1.4,true,false,true).timeout
    check(not h.is_empty() and sfx._weather.playing and director.music.playing,"unified transaction active streams")
    var fx_generation: int=Mixer.mute_generation(Mixer.SFX)
    var env_generation: int=Mixer.mute_generation(Mixer.AMBIENCE)
    check(DirAccess.make_dir_absolute(blocked)==OK,"obstruct sole unified commit")
    var zero: Dictionary={"master":0,"music":0,"effects":0,"ambience":0}
    check(not director.set_preferences(zero),"failed unified four-field commit")
    check(not Mixer.set_level("effects",0) and not Mixer.set_level("ambience",0),"standalone writers rejected")
    check(director.preferences()==full and Mixer.level("effects")==100 and Mixer.level("ambience")==100,"retained effective values")
    check(FileAccess.get_file_as_bytes(V2_PATH)==profile_bytes,"retained exact V2 bytes")
    check(FileAccess.get_file_as_bytes(LEGACY_MUSIC_PATH)==legacy_music_bytes and FileAccess.get_file_as_bytes(Mixer.PATH)==legacy_sfx_bytes,"retained legacy bytes")
    check(not Mixer.bus_muted(Mixer.SFX) and not Mixer.bus_muted(Mixer.AMBIENCE) and Mixer.mute_generation(Mixer.SFX)==fx_generation and Mixer.mute_generation(Mixer.AMBIENCE)==env_generation,"retained live buses and generations")
    check(not director.music.stream_paused,"music unpaused after failed write")
    if not h.is_empty():
        check(sfx._voices[h["index"]].playing,"motor active after failed write")
    check(sfx._weather.playing,"weather active after failed write")
    capture.clear_buffer()
    await _observe("failed_profile_retains_mix",0.6)
    check(DirAccess.remove_absolute(blocked)==OK,"unblock unified commit")
    check(director.set_preferences(zero),"successful single four-field retry")
    check(Prefs.open_or_migrate(V2_PATH,LEGACY_MUSIC_PATH,Mixer.PATH)["values"]==zero,"zeroes committed together")
    await _settle()
    await _observe("profile_retry_silent",0.6,true)
    check(Mixer.managed_voice_count()==0,"successful retry retires streams")
    check(director.set_preferences(full),"restore previous four levels")
    await _settle()

# A second director must be rejected before any persistent or global change.
func _check_competing_owner() -> void:
    var other_legacy: String="user://joint_contender_legacy.cfg"
    var other_v2: String="user://joint_contender_v2.cfg"
    check(Legacy.write({"master":0,"music":0,"effects":0},other_legacy),"seed competing legacy profile")
    var other_bytes: PackedByteArray=FileAccess.get_file_as_bytes(other_legacy)
    var original: PackedByteArray=FileAccess.get_file_as_bytes(V2_PATH)
    var prefs: Dictionary=director.preferences()
    var motor: Dictionary=sfx.play_cue("engine_wheeled",-12.0,-1.0)
    sfx.set_weather("rain",true,"coastal")
    await create_timer(1.4,true,false,true).timeout
    check(not motor.is_empty() and sfx._weather.playing and director.music.playing,"original owner audio active")
    var generations: Array[int]=[Mixer.mute_generation(Mixer.SFX),Mixer.mute_generation(Mixer.AMBIENCE)]
    var before: Dictionary={}
    for i in range(AudioServer.get_bus_count()):
        before[AudioServer.get_bus_name(i)]=[AudioServer.get_bus_volume_db(i),AudioServer.is_bus_mute(i),AudioServer.get_bus_send(i)]
    var contender:=Director.new()
    contender.config_path=other_v2
    contender.legacy_audio_path=other_legacy
    root.add_child(contender)
    check(contender.profile_status=="owner_busy" and contender.music==null and contender.effects.is_empty(),"competing scene is inert")
    check(not Mixer._combined_owned_by(contender) and Mixer._combined_owned_by(director),"sole original owner")
    check(not FileAccess.file_exists(other_v2),"competing startup never migrates profile")
    check(not contender.set_preferences({"master":0,"music":0,"effects":0,"ambience":0}),"competing write denied")
    check(not contender.set_context("menu") and not contender.play_effect("ui_accept"),"competing playback denied")
    contender.set_suspended(true)
    contender.set_suspended(false)
    check(Mixer.bind_combined_mix(director,"TarvokaMaster"),"same owner bind idempotent")
    check(not Mixer.bind_combined_mix(director,"QA_unrelated"),"same owner cannot redirect buses")
    Mixer.unbind_combined_mix(contender)
    contender.queue_free()
    await process_frame
    await process_frame
    check(not is_instance_valid(contender) and Mixer._combined_owned_by(director),"retiring contender leaves original owner")
    var after: Dictionary={}
    for i in range(AudioServer.get_bus_count()):
        after[AudioServer.get_bus_name(i)]=[AudioServer.get_bus_volume_db(i),AudioServer.is_bus_mute(i),AudioServer.get_bus_send(i)]
    check(before==after and generations==[Mixer.mute_generation(Mixer.SFX),Mixer.mute_generation(Mixer.AMBIENCE)],"all global bus routes, gains, mute generations unchanged")
    check(director.preferences()==prefs and FileAccess.get_file_as_bytes(V2_PATH)==original,"original committed four levels intact")
    check(not FileAccess.file_exists(other_v2) and FileAccess.get_file_as_bytes(other_legacy)==other_bytes,"contender leaves its profile untouched")
    check(sfx._weather.playing and director.music.playing and not director.music.stream_paused,"original music and ambience still active")
    if not motor.is_empty():
        check(sfx._voices[motor["index"]].playing,"original motor still playing")
    capture.clear_buffer()
    await _observe("competing_owner_preserves_mix",0.6)
    sfx.stop_all()
    await _settle()
