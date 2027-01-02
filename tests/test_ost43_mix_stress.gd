extends SceneTree
const OstMaster=preload("res://tests/helpers/OstMaster.gd")
# Real digital PCM stress; intentionally maximizes simultaneous public cues.
const Director=preload("res://scripts/audio/AudioDirector.gd")
const Sfx=preload("res://scripts/audio/SfxPlayerV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var failures: int=0
var rows: Array[Dictionary]=[]

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    if not ok:
        failures+=1
        push_error("OST43 STRESS: "+label)

func measure(capture: AudioEffectCapture) -> Dictionary:
    return measure_frames(capture.get_buffer(capture.get_frames_available()))

func measure_frames(frames: PackedVector2Array) -> Dictionary:
    var peak: float=0.0
    var over: int=0
    var energy: float=0.0
    for frame: Vector2 in frames:
        var value: float=maxf(absf(frame.x),absf(frame.y))
        peak=maxf(peak,value)
        energy+=frame.length_squared()
        if value>=1.0:
            over+=1
    return {"frames":frames.size(),"peak":peak,"over":over,"rms":sqrt(energy/maxf(1.0,2.0*frames.size()))}

func _run() -> void:
    # Native effect owners may precede the music director on entering a scene.
    var s:=Sfx.new()
    root.add_child(s)
    var d:=Director.new()
    d.config_path="user://ost43_mix_stress.cfg"
    root.add_child(d)
    var output: int=AudioServer.get_bus_index(Director.BUS_MASTER)
    check(output>0 and AudioServer.get_bus_effect_count(output)==1,"single output limiter")
    check(AudioServer.get_bus_effect(output,0) is AudioEffectHardLimiter,"Godot hard limiter")
    for bus in [Mixer.SFX,Mixer.AMBIENCE,Director.BUS_MUSIC,Director.BUS_EFFECTS]:
        var index: int=AudioServer.get_bus_index(bus)
        check(index>output and AudioServer.get_bus_send(index)==Director.BUS_MASTER,"sum route "+str(bus))
    check(AudioServer.get_bus_send(output)==&"Master","output route")
    check(d.set_preferences({"master":100,"music":100,"effects":100,"ambience":100}),"max master and music")
    check(Mixer.level("effects")==100 and Mixer.level("ambience")==100,"max native sliders")
    d._ensure_limiter()
    check(AudioServer.get_bus_effect_count(output)==1,"idempotent output setup")
    check(d.set_track("tormenta_de_acero","battle"),"real master")
    check(OstMaster.matches(d.music.stream,"tormenta_de_acero"),"not fixture")
    d.music.seek(25.0)
    var dry:=AudioEffectCapture.new()
    var wet:=AudioEffectCapture.new()
    dry.buffer_length=2.0
    wet.buffer_length=2.0
    AudioServer.add_bus_effect(output,dry,0)
    AudioServer.add_bus_effect(0,wet)
    var wet_index: int=AudioServer.get_bus_effect_count(0)-1
    await create_timer(0.20).timeout
    # Start and end both captures in the same mixer block. Computing dry RMS
    # before reading wet used to include extra beats on slower machines.
    AudioServer.lock()
    dry.clear_buffer()
    wet.clear_buffer()
    AudioServer.unlock()
    await create_timer(0.65).timeout
    AudioServer.lock()
    var dry_frames:=dry.get_buffer(dry.get_frames_available())
    var wet_frames:=wet.get_buffer(wet.get_frames_available())
    AudioServer.unlock()
    check(dry_frames.size()>=2048 and dry_frames.size()==wet_frames.size(),"aligned normal PCM windows")
    var normal_dry: Dictionary=measure_frames(dry_frames)
    var normal_wet: Dictionary=measure_frames(wet_frames)
    check(float(normal_dry["rms"])>0.001 and float(normal_dry["peak"])<0.5,"normal music below ceiling")
    check(absf(float(normal_wet["rms"])/maxf(0.000001,float(normal_dry["rms"]))-1.0)<0.08,"normal music not compressed")
    var ceiling: float=db_to_linear(-1.0)+0.002
    for cue in ["explosion_heavy","tank_cannon","artillery","naval_cannon","airframe_crash","impact_structure","rocket_salvo"]:
        s.stop_all()
        s.set_weather("rain",true)
        await create_timer(1.3).timeout
        check(s._weather.playing and s._weather.volume_db>-50.0,"active ambience "+cue)
        check(d.set_track("punta_de_lanza" if d.base_track=="tormenta_de_acero" else "tormenta_de_acero","battle"),"active crossfade "+cue)
        dry.clear_buffer()
        wet.clear_buffer()
        var accepted: int=0
        for i in range(Sfx.MAX_VOICES):
            if not s.play_cue(cue,-6.0).is_empty():
                accepted+=1
        var legacy: int=0
        for i in range(Director.VOICES):
            if d.play_effect("ui_accept"):
                legacy+=1
        check(accepted==8 and legacy==4,"all 12 effect voices "+cue)
        await create_timer(0.65).timeout
        var before: Dictionary=measure(dry)
        var after: Dictionary=measure(wet)
        check(int(after["frames"])>=2048 and int(before["frames"])>=2048,"PCM callbacks "+cue)
        check(float(before["rms"])>0.001,"actual simultaneous music and effects "+cue)
        check(is_finite(float(after["peak"])) and float(after["peak"])<=ceiling and int(after["over"])==0,"bounded output "+cue)
        rows.append({"cue":cue,"native":accepted,"legacy":legacy,"dry":before,"wet":after})
        await create_timer(0.65).timeout
    s.stop_all()
    d.set_preferences({"master":0,"music":100,"effects":100,"ambience":100})
    await create_timer(0.20).timeout
    wet.clear_buffer()
    await create_timer(0.35).timeout
    check(float(measure(wet)["peak"])<0.0001,"master mute after overload")
    AudioServer.remove_bus_effect(output,0)
    AudioServer.remove_bus_effect(0,wet_index)
    check(AudioServer.get_bus_effect_count(output)==1,"only production limiter retained")
    dry=null
    wet=null
    s.free()
    d.free()
    await create_timer(0.20).timeout
    print("STRESS RECEIPT: "+JSON.stringify({"normal_dry":normal_dry,"normal_wet":normal_wet,"bursts":rows}))
    if failures==0:
        print("PASS OST43 STRESS: seven maximum-voice bursts, transparent normal gain, bounded output, master mute and idempotent bus")
    quit(0 if failures==0 else 1)
