extends SceneTree
# Diagnostic actual native floating-point master-bus capture, not a synthetic mix.
# No production DSP or waveform changes; over-range frames are reported for review.
const Player=preload("res://scripts/audio/SfxPlayerV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var a: Player
var b: Player
var capture: AudioEffectCapture
var failures:int=0
var reports:Array[Dictionary]=[]

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("SFX headroom: "+label)

func _capture_window(name:String,voices:int,levels:int,quiet:bool,seconds:float)->void:
    await create_timer(seconds,true,false,true).timeout
    var count:int=capture.get_frames_available()
    var data:PackedVector2Array=capture.get_buffer(count)
    var rate:float=AudioServer.get_mix_rate()
    check(data.size()==count and count>=int(rate*seconds*0.65),"actual sample coverage "+name)
    check(capture.get_discarded_frames()==0,"no capture overflow "+name)
    var peak:float=0.0
    var sum2:float=0.0
    var over:int=0
    var near:int=0
    var file:=FileAccess.open("res://receipts/headroom_"+name+".f32le",FileAccess.WRITE)
    check(file!=null,"raw capture output "+name)
    for v in data:
        check(is_finite(v.x) and is_finite(v.y),"finite real mixer samples "+name)
        var p:float=maxf(absf(v.x),absf(v.y))
        peak=maxf(peak,p)
        sum2+=float(v.x)*float(v.x)+float(v.y)*float(v.y)
        if p>1.0:
            over+=1
        if p>=0.999:
            near+=1
        if file!=null:
            file.store_float(v.x)
            file.store_float(v.y)
    if file!=null:
        file.close()
    var rms:float=sqrt(sum2/maxf(1.0,float(count)*2.0))
    if quiet:
        check(peak<=0.0001,"actual idle/mute silence "+name)
    else:
        check(peak>=0.01 and rms>=0.0003,"actual destination signal "+name)
    var row:Dictionary={"name":name,"requested_voices":voices,"effects_percent":levels,
        "frames":count,"rate":rate,"peak":peak,"rms":rms,"overrange_frames":over,
        "near_fullscale_frames":near,"quiet":quiet}
    reports.append(row)
    print("SFX_HEADROOM "+JSON.stringify(row))

func _reset(level:int)->void:
    a.stop_all()
    b.stop_all()
    check(Mixer.managed_voice_count()==0,"no retained gain reservations")
    check(Mixer.set_level("effects",level),"set actual effects level")
    check(Mixer.set_level("ambience",100),"set actual ambience level")
    a._local_rng.seed=19731
    b._local_rng.seed=19731
    await create_timer(0.35,true,false,true).timeout
    capture.clear_buffer()

func _burst(name:String,cue:String,gain:float,voices:int,level:int)->void:
    await _reset(level)
    for i in range(voices):
        var p:Player=a if i<Player.MAX_VOICES else b
        var handle:Dictionary=p.play_cue(cue,gain)
        check(not handle.is_empty(),"accepted native voice "+name)
        if voices==1 and not handle.is_empty():
            check(is_equal_approx(p._voices[handle["index"]].volume_db,gain),"solo effect keeps requested gain")
    check(Mixer.managed_voice_count()==voices,"all active voices registered "+name)
    await _capture_window(name,voices,level,false,1.8)

func _run()->void:
    if DisplayServer.get_name()=="headless":
        push_error("SFX headroom requires real display")
        quit(1)
        return
    Mixer.ensure()
    capture=AudioEffectCapture.new()
    capture.buffer_length=4.0
    AudioServer.add_bus_effect(0,capture)
    AudioServer.set_bus_mute(0,false)
    AudioServer.set_bus_volume_db(0,0.0)
    a=Player.new()
    b=Player.new()
    a.prewarm_enabled=false
    b.prewarm_enabled=false
    root.add_child(a)
    root.add_child(b)
    await _reset(100)
    await _capture_window("idle",0,100,true,0.45)
    await _burst("single_tank","tank_cannon",-10.0,1,100)
    await _burst("eight_explosion_default","explosion_heavy",-12.0,8,80)
    await _burst("eight_explosion_max","explosion_heavy",-12.0,8,100)
    await _burst("eight_tank_max","tank_cannon",-10.0,8,100)
    await _burst("eight_cannon_max_request","naval_cannon",-6.0,8,100)
    await _burst("two_pools_tank","tank_cannon",-10.0,16,100)
    await _reset(100)
    for i in range(8):
        check(not a.play_cue("explosion_heavy",-10.0).is_empty(),"staggered voice accepted")
        await create_timer(0.025,true,false,true).timeout
    await _capture_window("staggered_explosion",8,100,false,1.8)
    await _reset(100)
    a.set_weather("rain",true,"coastal")
    await create_timer(0.7,true,false,true).timeout
    capture.clear_buffer()
    for cue in ["tank_cannon","artillery","naval_cannon","rifle","missile","explosion_heavy","impact_metal","thunder"]:
        check(not a.play_cue(cue,-12.0).is_empty(),"accepted mixed native voice "+cue)
    await _capture_window("mixed_with_rain",8,100,false,1.8)
    await _reset(0)
    check(a.play_cue("tank_cannon",-10.0).is_empty(),"muted request must not allocate")
    await _capture_window("muted",0,0,true,0.45)
    await _reset(100)
    await _capture_window("restored_idle",0,100,true,0.45)
    AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
    a.queue_free()
    b.queue_free()
    await process_frame
    await process_frame
    await create_timer(0.35,true,false,true).timeout
    var out:=FileAccess.open("res://receipts/headroom.json",FileAccess.WRITE)
    if out==null:
        failures+=1
    else:
        out.store_string(JSON.stringify({"schema":1,"scope":"native Master float capture, not physical speaker","windows":reports,"failures":failures}, "  "))
        out.close()
    print("SFX headroom: failures=%d"%failures)
    quit(1 if failures else 0)
