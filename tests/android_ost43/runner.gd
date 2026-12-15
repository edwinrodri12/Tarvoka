extends Control
# Test-only scene, never a release entry point. Android lifecycle is driven by ADB HOME/resume.
const Director=preload("res://scripts/audio/AudioDirector.gd")
const Native=preload("res://scripts/audio/SfxPlayerV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Prologue=preload("res://scripts/ui/CampaignPrologue.gd")
const EXPECT_REAL_MASTERS: bool=true
const PHASES: Array[String]=["battle","intro","manual_pause"]
var failures: Array[String]=[]
var results: Array[Dictionary]=[]
var director: Director
var native: Native
var intro: Prologue
var capture: AudioEffectCapture
var capture_slot: int=-1
var phase: int=0
var state: String="setup"
var pause_position: float=0.0
var pause_elapsed: float=0.0
var status: Label
var android: bool=false

func _ready() -> void:
    android=OS.get_name()=="Android" and OS.has_feature("android")
    status=Label.new()
    status.text="TARVOKA · QA INTERNA DE AUDIO"
    status.position=Vector2(24,24)
    add_child(status)
    director=Director.new()
    director.config_path="user://ost43_android_qa.cfg"
    add_child(director)
    native=Native.new()
    add_child(native)
    intro=Prologue.new()
    add_child(intro)
    intro.playback_pause_changed.connect(director.set_intro_paused)
    intro.replay_requested.connect(director.replay_intro)
    check(director.set_preferences({"master":100,"music":100,"effects":100,"ambience":100}),"isolated preferences")
    check(Mixer.level("effects")==100 and Mixer.level("ambience")==100,"native gains")
    capture=AudioEffectCapture.new()
    capture.buffer_length=1.0
    AudioServer.add_bus_effect(0,capture)
    capture_slot=AudioServer.get_bus_effect_count(0)-1
    call_deferred("_prepare")

func check(ok: bool,label: String) -> void:
    if not ok:
        failures.append(label)
        push_error("OST43_ANDROID_CHECK: "+label)

func sample() -> Dictionary:
    capture.clear_buffer()
    await get_tree().create_timer(0.30).timeout
    var samples: PackedVector2Array=capture.get_buffer(capture.get_frames_available())
    var peak: float=0.0
    var energy: float=0.0
    for frame: Vector2 in samples:
        peak=maxf(peak,maxf(absf(frame.x),absf(frame.y)))
        energy+=frame.length_squared()
    check(samples.size()>=2048 and is_finite(peak) and peak<1.0,"valid PCM frames")
    return {"frames":samples.size(),"peak":peak,"rms":sqrt(energy/maxf(1.0,2.0*samples.size()))}

func _prepare() -> void:
    if phase>=PHASES.size():
        _finish()
        return
    state="setup"
    var kind: String=PHASES[phase]
    if kind=="battle":
        check(director.set_track("alianza_norte","battle"),"faction music")
        check(director.music.stream is AudioStreamOggVorbis,"Vorbis stream")
        if EXPECT_REAL_MASTERS:
            check(absf(director.music.stream.get_length()-128.0)<0.15,"exact faction duration")
        director.music.seek(12.0)
        native.set_weather("rain",true)
    else:
        native.stop_all()
        if kind=="intro":
            check(director.set_track("introduccion","menu"),"intro score")
            intro.open()
        else:
            intro.toggle_playback()
            check(director.music.stream_paused and not intro._playing,"manual pause before HOME")
    # Allow queued mixer blocks and the limiter to drain after a manual pause.
    await get_tree().create_timer(0.35).timeout
    var before: Dictionary=await sample()
    check(float(before["peak"])<0.0001 if kind=="manual_pause" else float(before["rms"])>0.00001,"expected pre-background PCM "+kind)
    if kind=="battle":
        check(not native.play_cue("explosion_heavy",-10.0).is_empty(),"native playback available")
        native.enqueue("explosion_heavy",30.0,-10.0)
        check(native._pending.size()==1,"delayed cue before HOME")
    results.append({"phase":kind,"before":before})
    state="wait_pause"
    status.text="TARVOKA · QA / "+kind
    print("OST43_ANDROID_READY "+kind)
    if not android:
        # Local regression only: no claim of Android lifecycle or a device.
        propagate_notification(NOTIFICATION_APPLICATION_PAUSED)
        await get_tree().create_timer(0.40).timeout
        propagate_notification(NOTIFICATION_APPLICATION_RESUMED)

func _notification(what: int) -> void:
    if what==NOTIFICATION_APPLICATION_PAUSED and state=="wait_pause":
        pause_position=director.music.get_playback_position()
        pause_elapsed=intro.elapsed
        state="wait_resume"
        print("OST43_ANDROID_PAUSE "+PHASES[phase])
    elif what==NOTIFICATION_APPLICATION_RESUMED and state=="wait_resume":
        state="verify"
        call_deferred("_after_resume")

func _after_resume() -> void:
    var kind: String=PHASES[phase]
    var position: float=director.music.get_playback_position()
    check(not director._paused and not native._suspended and not intro._application_suspended,"owners resumed")
    check(native._pending.is_empty(),"stale delayed cue removed")
    check(director.preferences()=={"master":100,"music":100,"effects":100,"ambience":100},"saved V2 preferences preserved")
    check(AudioServer.is_bus_mute(AudioServer.get_bus_index(Director.BUS_MUSIC))==(kind=="manual_pause"),"music gate restored")
    check(absf(position-pause_position)<1.2,"music position preserved across background")
    if kind!="battle":
        check(absf(intro.elapsed-pause_elapsed)<0.6,"prologue visual clock preserved")
    check(director.music.stream_paused==(kind=="manual_pause"),"manual pause survives OS resume")
    if kind=="battle":
        native.set_weather("rain",true)
    await get_tree().create_timer(0.15).timeout
    var after: Dictionary=await sample()
    check(float(after["peak"])<0.0001 if kind=="manual_pause" else float(after["rms"])>0.00001,"expected resumed PCM "+kind)
    results[phase]["after"]=after
    results[phase]["position_difference"]=absf(position-pause_position)
    print("OST43_ANDROID_RESUMED "+kind)
    phase+=1
    _prepare()

func _finish() -> void:
    state="done"
    intro.close()
    native.stop_all()
    check(director.set_preferences({"master":0,"music":100,"effects":100,"ambience":100}),"master mute")
    await get_tree().create_timer(0.35).timeout
    var silent: Dictionary=await sample()
    check(float(silent["peak"])<0.0001,"master output silent")
    check(results.size()==PHASES.size(),"three completed phases")
    var receipt: Dictionary={"status":"PASS" if failures.is_empty() else "FAIL","runtime_os":OS.get_name(),"android_feature":OS.has_feature("android"),"physical_phone":false,"notification_source":"android_os" if android else "injected_linux","asset_mode":"originals" if EXPECT_REAL_MASTERS else "fixtures","results":results,"master_silent":silent,"failures":failures}
    var file:=FileAccess.open("user://ost43_android_receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify(receipt))
        file.close()
    else:
        failures.append("receipt write")
    print("OST43_ANDROID_RECEIPT "+JSON.stringify(receipt))
    print("OST43_ANDROID_PASS" if failures.is_empty() else "OST43_ANDROID_FAIL")
    if not android:
        AudioServer.remove_bus_effect(0,capture_slot)
        capture=null
        director.queue_free()
        native.queue_free()
        await get_tree().create_timer(0.20).timeout
        get_tree().quit(0 if failures.is_empty() else 1)
