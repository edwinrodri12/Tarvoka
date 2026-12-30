extends SceneTree
const OstMaster=preload("res://tests/helpers/OstMaster.gd")
const Director=preload("res://scripts/audio/AudioDirector.gd")
const Sfx=preload("res://scripts/audio/SfxPlayerV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var failures: int=0
var readings: Dictionary={}
var capture: AudioEffectCapture

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    if not ok:
        failures+=1
        push_error("OST43 PCM: "+label)

func measure(label: String,seconds: float=0.32) -> Dictionary:
    capture.clear_buffer()
    await create_timer(seconds).timeout
    var frames: PackedVector2Array=capture.get_buffer(capture.get_frames_available())
    var peak: float=0.0
    var squares: float=0.0
    for sample: Vector2 in frames:
        peak=maxf(peak,maxf(absf(sample.x),absf(sample.y)))
        squares+=sample.length_squared()
    var rms: float=sqrt(squares/maxf(1.0,float(frames.size())*2.0))
    var row: Dictionary={"frames":frames.size(),"peak":peak,"rms":rms}
    readings[label]=row
    check(frames.size()>=2048,"audio callback captured "+label)
    check(is_finite(peak) and is_finite(rms) and peak<1.0,"finite unclipped output "+label)
    return row

func _run() -> void:
    var d:=Director.new()
    d.config_path="user://ost43_pcm_qa.cfg"
    root.add_child(d)
    var sfx:=Sfx.new()
    root.add_child(sfx)
    check(d.set_preferences({"master":100,"music":100,"effects":100,"ambience":100}),"isolated full gain")
    check(Mixer.level("effects")==100 and Mixer.level("ambience")==100,"native controls")
    var index: int=AudioServer.get_bus_index(&"Master")
    capture=AudioEffectCapture.new()
    capture.buffer_length=1.0
    AudioServer.add_bus_effect(index,capture)
    var effect_index: int=AudioServer.get_bus_effect_count(index)-1
    check(d.set_track("estandarte_de_acero_v3","menu"),"actual master loaded")
    check(OstMaster.matches(d.music.stream,"estandarte_de_acero_v3"),"real master not fixture")
    d.music.seek(12.0)
    await create_timer(0.18).timeout
    var music: Dictionary=await measure("music_only")
    check(float(music["rms"])>0.0001,"nonzero actual Vorbis output")
    check(d.set_preferences({"master":100,"music":0,"effects":100,"ambience":100}),"music mute")
    await create_timer(0.12).timeout
    var quiet: Dictionary=await measure("music_muted")
    check(float(quiet["peak"])<0.0001,"music bus really silent")
    var handle: Dictionary=sfx.play_cue("explosion_heavy",-12.0)
    check(not handle.is_empty(),"native explosion accepted")
    var fx: Dictionary=await measure("native_effect_only")
    check(float(fx["rms"])>0.0001,"effects audible while music muted")
    sfx.stop_all()
    check(d.set_preferences({"master":100,"music":0,"effects":0,"ambience":100}),"native effect mute")
    await create_timer(0.12).timeout
    var muted: Dictionary=await measure("both_muted")
    check(float(muted["peak"])<0.0001,"independent mute produces silence")
    check(d.set_preferences({"master":100,"music":100,"effects":100,"ambience":100}),"music resume")
    check(d.set_track("pacto_escarlata","battle"),"crossfade actual masters")
    sfx.play_cue("explosion_heavy",-12.0)
    var combined: Dictionary=await measure("music_crossfade_and_native_effect")
    check(float(combined["rms"])>0.0001,"combined output audible")
    await create_timer(0.65).timeout
    check(d._outgoing.stream==null,"fade resources released")
    sfx.stop_all()
    check(d.set_preferences({"master":0,"music":100,"effects":100,"ambience":100}),"master mute")
    await create_timer(0.12).timeout
    var master_muted: Dictionary=await measure("master_muted")
    check(float(master_muted["peak"])<0.0001,"master output really silent")
    AudioServer.remove_bus_effect(index,effect_index)
    capture=null
    sfx.free()
    d.free()
    await create_timer(0.15).timeout
    print("PCM RECEIPT: "+JSON.stringify(readings))
    if failures==0:
        print("PASS OST43 PCM: actual music output, native effects, independent mute, master mute and bounded crossfade")
    quit(0 if failures==0 else 1)
