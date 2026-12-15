extends SceneTree
# Actual Main creates the standalone SFX buses before attaching the director.
# Capture real native output on Master; no physical speaker or synthetic PCM.
const Bank=preload("res://scripts/audio/SfxBankV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Director=preload("res://scripts/audio/AudioDirector.gd")
var checks: int=0
var failures: int=0
var capture: AudioEffectCapture
var voice: AudioStreamPlayer
var director: Director
var rows: Array[Dictionary]=[]

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> bool:
    checks+=1
    if not ok:
        failures+=1
        push_error("Master bus order: "+label)
    return ok

func settle(seconds: float=0.35) -> void:
    await create_timer(seconds,true,false,true).timeout

func measure(bus: String,cue: String,level: int) -> float:
    voice.stop()
    check(director.set_preferences({"master":level,"music":0,"effects":100,"ambience":100}),"actual profile apply "+bus+" "+str(level))
    await settle()
    voice.bus=bus
    voice.stream=Bank.clip(cue)
    if not check(voice.stream!=null,"certified bank stream "+cue):
        return 0.0
    voice.play()
    await settle(0.25)
    capture.clear_buffer()
    await settle(1.2)
    var count: int=capture.get_frames_available()
    var samples: PackedVector2Array=capture.get_buffer(count)
    var rate: float=AudioServer.get_mix_rate()
    check(count>=int(rate*0.8) and samples.size()==count and capture.get_discarded_frames()==0,"real frame coverage "+bus)
    var peak: float=0.0
    var sum2: float=0.0
    var finite: bool=true
    for frame in samples:
        finite=finite and is_finite(frame.x) and is_finite(frame.y)
        peak=maxf(peak,maxf(absf(frame.x),absf(frame.y)))
        sum2+=float(frame.x)*float(frame.x)+float(frame.y)*float(frame.y)
    check(finite and peak<=1.0,"finite unclipped native signal "+bus)
    var rms: float=sqrt(sum2/maxf(1.0,float(count)*2.0))
    var row: Dictionary={"bus":bus,"cue":cue,"master":level,"frames":count,"rate":rate,"rms":rms,"peak":peak}
    rows.append(row)
    print("MASTER_BUS_PCM "+JSON.stringify(row))
    voice.stop()
    return rms

func _run() -> void:
    var legacy: bool=OS.get_environment("TARVOKA_EXPECT_LEGACY_BUS_ORDER")=="1"
    if not check(DisplayServer.get_name()!="headless","real display required for mixer capture"):
        quit(1)
        return
    root.size=Vector2i(1280,720)
    if not check(change_scene_to_file("res://scenes/Main.tscn")==OK,"actual Main scene"):
        quit(1)
        return
    await settle()
    var main: Control=current_scene as Control
    if not check(main!=null and main.board!=null,"actual board initialized"):
        quit(1)
        return
    main.board.autosave_enabled=false
    main._show_home_menu()
    await settle()
    var bridge: Node=main.get_node_or_null("AudioBridge")
    director=bridge.get("director") as Director if bridge!=null else null
    if not check(director!=null and director.music!=null and Mixer._combined_owned_by(director),"actual deferred combined director"):
        quit(1)
        return
    main.board._sfx.stop_all()
    main.board.set_process(false)
    main.board._sfx.set_process(false)
    var original_state: Dictionary=main.board.state.duplicate(true)
    var parent: int=AudioServer.get_bus_index(Director.BUS_MASTER)
    var sfx: int=AudioServer.get_bus_index(Mixer.SFX)
    var ambience: int=AudioServer.get_bus_index(Mixer.AMBIENCE)
    var music: int=AudioServer.get_bus_index(Director.BUS_MUSIC)
    var ui: int=AudioServer.get_bus_index(Director.BUS_EFFECTS)
    var layout: Dictionary={"parent":parent,"sfx":sfx,"ambience":ambience,"music":music,"ui":ui}
    print("MASTER_BUS_LAYOUT "+JSON.stringify(layout))
    check(parent>0 and sfx>0 and ambience>0 and music>0 and ui>0,"all five owned buses")
    check(AudioServer.get_bus_send(parent)=="Master" and AudioServer.get_bus_send(sfx)==Director.BUS_MASTER and AudioServer.get_bus_send(ambience)==Director.BUS_MASTER,"declared route names")
    check(music>parent and ui>parent,"music and UI correctly ordered")
    check((sfx<parent and ambience<parent) if legacy else (sfx>parent and ambience>parent),"observed legacy or corrected tactical order")
    capture=AudioEffectCapture.new()
    capture.buffer_length=4.0
    AudioServer.add_bus_effect(0,capture)
    AudioServer.set_bus_mute(0,false)
    AudioServer.set_bus_volume_db(0,0.0)
    voice=AudioStreamPlayer.new()
    voice.volume_db=-12.0
    root.add_child(voice)
    for spec in [[Mixer.SFX,"engine_tracked"],[Mixer.AMBIENCE,"rain"]]:
        var bus: String=spec[0]
        var cue: String=spec[1]
        var full: float=await measure(bus,cue,100)
        check(full>0.001,"audible full volume "+bus)
        for level in [50,25,0]:
            var rms: float=await measure(bus,cue,level)
            var ratio: float=rms/maxf(full,0.000001)
            if level==0:
                check(rms<=0.0001,"master zero silence "+bus)
            elif legacy:
                check(absf(ratio-1.0)<0.20,"reproduced master bypass "+bus+" "+str(level))
            else:
                check(absf(ratio-float(level)/100.0)<0.12,"real master attenuation "+bus+" "+str(level))
            print("MASTER_BUS_RATIO "+JSON.stringify({"bus":bus,"master":level,"ratio":ratio}))
    check(main.board.state==original_state,"volume changes never alter battle state")
    voice.stop()
    voice.stream=null
    voice.queue_free()
    AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
    main.queue_free()
    await process_frame
    await process_frame
    await settle()
    check(Mixer.managed_voice_count()==0,"no retained tactical reservations")
    var output: String=OS.get_environment("TARVOKA_MASTER_BUS_RECEIPT")
    if not output.is_empty():
        var file:=FileAccess.open(output,FileAccess.WRITE)
        if check(file!=null,"write measurement receipt"):
            file.store_string(JSON.stringify({"legacy":legacy,"layout":layout,"windows":rows,"failures":failures,"physical_audio_tested":false},"  "))
            file.close()
    print("Master bus order: legacy=%s checks=%d failures=%d"%[str(legacy),checks,failures])
    quit(1 if failures else 0)
