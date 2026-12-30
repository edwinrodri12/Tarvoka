extends SceneTree
const OstMaster=preload("res://tests/helpers/OstMaster.gd")
# Actual engine callbacks and PCM, with injected application lifecycle notifications.
# This Linux test does not claim Android OS/device lifecycle execution.
const Director=preload("res://scripts/audio/AudioDirector.gd")
const Native=preload("res://scripts/audio/SfxPlayerV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Prologue=preload("res://scripts/ui/CampaignPrologue.gd")
var failures: int=0
var capture: AudioEffectCapture
var rows: Array[Dictionary]=[]

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    if not ok:
        failures+=1
        push_error("OST43 LIFECYCLE: "+label)

func measure() -> Dictionary:
    capture.clear_buffer()
    await create_timer(0.25).timeout
    var frames: PackedVector2Array=capture.get_buffer(capture.get_frames_available())
    var peak: float=0.0
    for frame in frames:
        peak=maxf(peak,maxf(absf(frame.x),absf(frame.y)))
    check(frames.size()>=2048 and is_finite(peak) and peak<1.0,"valid mixer samples")
    return {"frames":frames.size(),"peak":peak}

func _run() -> void:
    var owner:=Node.new()
    root.add_child(owner)
    var d:=Director.new()
    d.config_path="user://ost43_lifecycle_qa.cfg"
    owner.add_child(d)
    var s:=Native.new()
    owner.add_child(s)
    var p:=Prologue.new()
    owner.add_child(p)
    p.playback_pause_changed.connect(d.set_intro_paused)
    p.replay_requested.connect(d.replay_intro)
    check(d.set_preferences({"master":100,"music":100,"effects":100,"ambience":100}),"isolated preferences")
    var music_bus: int=AudioServer.get_bus_index(Director.BUS_MUSIC)
    var saved_preferences: Dictionary=d.preferences()
    check(music_bus>=0 and not AudioServer.is_bus_mute(music_bus),"music bus ready")
    check(Mixer.level("effects")==100 and Mixer.level("ambience")==100,"native gains")
    capture=AudioEffectCapture.new()
    capture.buffer_length=1.0
    AudioServer.add_bus_effect(0,capture)
    var slot: int=AudioServer.get_bus_effect_count(0)-1
    check(d.set_track("alianza_norte","battle"),"real faction")
    check(OstMaster.matches(d.music.stream,"alianza_norte"),"actual original")
    d.music.seek(12.0)
    await create_timer(0.15).timeout
    for i in range(3):
        var id: String="pacto_escarlata" if d.base_track=="alianza_norte" else "alianza_norte"
        check(d.set_track(id,"battle") and d._fade_duration>0.0,"live crossfade")
        s.set_weather("rain",true)
        check(not s.play_cue("explosion_heavy",-6.0).is_empty() and d.play_effect("ui_accept"),"active voices")
        s.enqueue("explosion_heavy",0.4,-6.0)
        owner.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
        var position: float=d.music.get_playback_position()
        var fade: float=d._fade_elapsed
        check(d.music.stream_paused and d._outgoing.stream_paused,"both streams paused")
        check(AudioServer.is_bus_mute(music_bus) and AudioServer.is_bus_mute(AudioServer.get_bus_index(Director.BUS_MASTER)),"suspend gates music and master buses")
        check(d.preferences()==saved_preferences,"suspension preserves preferences")
        check(s._pending.is_empty() and not s._weather.playing,"native pending and ambience retired")
        check(not d.play_effect("ui_accept") and s.play_cue("explosion_heavy").is_empty(),"no background cue")
        s.enqueue("explosion_heavy",0.01)
        check(s._pending.is_empty(),"no background queue")
        # The Dummy driver mixes 4096-frame blocks (~93 ms at 44.1 kHz).
        # Allow three blocks plus limiter delay to drain before capturing the
        # steady suspended state. Immediate bus gates are checked above.
        await create_timer(0.35).timeout
        var silent: Dictionary=await measure()
        check(float(silent["peak"])<0.0001,"suspended PCM silent")
        check(absf(d.music.get_playback_position()-position)<0.12 and absf(d._fade_elapsed-fade)<0.001,"frozen playback and fade clock")
        owner.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
        check(not d.music.stream_paused and s._pending.is_empty(),"resume without stale queue")
        check(not AudioServer.is_bus_mute(music_bus) and absf(AudioServer.get_bus_volume_db(music_bus))<0.001,"resume restores stored music gain")
        s.set_weather("rain",true)
        await create_timer(0.75).timeout
        var resumed: Dictionary=await measure()
        check(float(resumed["peak"])>0.0001 and d.active_track==id and d._outgoing.stream==null,"resumed score, released old stream")
        rows.append({"cycle":i+1,"silence":silent,"resume":resumed})
    s.stop_all()
    check(d.set_track("introduccion","menu"),"intro score")
    p.open()
    await create_timer(0.15).timeout
    owner.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
    var before: float=p.elapsed
    # Exercise an update even if the platform temporarily still schedules frames.
    p._process(30.0)
    check(p.elapsed==before and p.page==0,"prologue clock freezes with audio")
    await create_timer(0.12).timeout
    var intro_silent: Dictionary=await measure()
    check(float(intro_silent["peak"])<0.0001,"intro silent in background")
    owner.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
    check(not d.music.stream_paused and p._playing,"intro resumes")
    p.toggle_playback()
    check(d.music.stream_paused and AudioServer.is_bus_mute(music_bus),"manual pause gates bus")
    owner.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
    owner.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
    check(d.music.stream_paused and AudioServer.is_bus_mute(music_bus) and not p._playing,"OS resume preserves manual pause")
    p.toggle_playback()
    check(not d.music.stream_paused and not AudioServer.is_bus_mute(music_bus),"manual resume restores bus")
    p.close()
    check(d.set_track("estandarte_de_acero_v3","menu"),"return home")
    check(d.set_preferences({"master":0,"music":100,"effects":100,"ambience":100}),"mute before suspend")
    owner.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
    owner.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
    check(d.music.stream_paused and Mixer.bus_muted(Mixer.SFX) and Mixer.bus_muted(Mixer.AMBIENCE),"resume preserves master mute")
    await create_timer(0.12).timeout
    var master_silent: Dictionary=await measure()
    check(float(master_silent["peak"])<0.0001,"muted PCM after resume")
    AudioServer.remove_bus_effect(0,slot)
    capture=null
    owner.free()
    await create_timer(0.2).timeout
    print("LIFECYCLE RECEIPT: "+JSON.stringify({"cycles":rows,"intro_silent":intro_silent,"master_silent":master_silent}))
    if failures==0:
        print("PASS OST43 LIFECYCLE: three crossfade suspends, native retirement, intro clock, manual pause and master mute")
    quit(0 if failures==0 else 1)
