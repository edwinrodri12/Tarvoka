extends SceneTree
# Private A/B of the genuine player and Master bus. This never installs v33
# in the production bank or writes a baked resource. Test-only cache entries
# are restored on exit; run in an isolated Godot process.
const Bank=preload("res://scripts/audio/SfxBankV1.gd")
const Center=preload("res://scripts/audio/SfxLoopCenterCandidateV33.gd")
const Player=preload("res://scripts/audio/SfxPlayerV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var a:Player
var b:Player
var capture:AudioEffectCapture
var failures:int=0
var output:String
var rate:float
var rows:Array[Dictionary]=[]
var original:Dictionary={}
var centered:Dictionary={}
var unchanged:Dictionary={}

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("Mechanical A/B: "+label)

func wait_real(seconds:float)->void:
    await create_timer(seconds,true,false,true).timeout

func stats(data:PackedVector2Array,start:int,count:int)->Dictionary:
    if start<0 or count<=0 or start+count>data.size():
        check(false,"missing actual sample window")
        return {"mean":0.0,"ac_rms":0.0,"peak":0.0,"max_delta":0.0}
    var total:float=0.0
    var sum2:float=0.0
    var peak:float=0.0
    var max_delta:float=0.0
    var previous:Vector2=Vector2.ZERO
    var finite:bool=true
    for i in range(start,start+count):
        var v:Vector2=data[i]
        finite=finite and is_finite(v.x) and is_finite(v.y)
        total+=float(v.x)+float(v.y)
        sum2+=float(v.x)*float(v.x)+float(v.y)*float(v.y)
        peak=maxf(peak,maxf(absf(v.x),absf(v.y)))
        if i>start:
            max_delta=maxf(max_delta,maxf(absf(v.x-previous.x),absf(v.y-previous.y)))
        previous=v
    check(finite,"finite native samples")
    var mean:float=total/(2.0*count)
    return {"mean":mean,"ac_rms":sqrt(maxf(0.0,sum2/(2.0*count)-mean*mean)),"peak":peak,"max_delta":max_delta}

# Digest the actual stream selected by the player, never a declared cue name
# alone. The replay auditor compares these bytes to the independent v32/v33
# receipt and requires identical unchanged sources in both mixed windows.
func record_input(inputs:Dictionary,cue:String,stream:AudioStreamWAV,expected:AudioStreamWAV)->void:
    if stream==null or not Bank.matches_spec(cue,stream) or stream!=expected or inputs.has(cue):
        check(false,"actual source stream identity "+cue)
        return
    var h:=HashingContext.new()
    if h.start(HashingContext.HASH_SHA256)!=OK or h.update(stream.data)!=OK:
        check(false,"actual PCM hash "+cue)
        return
    inputs[cue]={"bytes":stream.data.size(),"pcm_sha256":h.finish().hex_encode()}

func select_bank(mode:String)->void:
    for cue in Center.MECHANICAL:
        Bank._cache[cue]=original[cue] if mode=="v32" else centered[cue]
        Bank._sources[cue]="private_ab_"+mode

func run_window(mode:String,name:String,cues:Array[String],mixed:bool)->Dictionary:
    a.stop_all()
    b.stop_all()
    await wait_real(.35)
    check(Mixer.managed_voice_count()==0,"no old gain reservations")
    select_bank(mode)
    capture.clear_buffer()
    var inputs:Dictionary={}
    for i in range(cues.size()):
        var owner:Player=a if i<Player.MAX_VOICES else b
        var cue:String=cues[i]
        var handle:Dictionary=owner.play_cue(cue,-12.0,-1.0)
        check(not handle.is_empty(),"actual accepted loop "+cue)
        if not handle.is_empty():
            var expected:AudioStreamWAV=original[cue] if mode=="v32" else centered[cue]
            record_input(inputs,cue,owner._voices[handle["index"]].stream as AudioStreamWAV,expected)
    if mixed:
        a.set_weather("rain",true,"coastal")
        check(a._weather.playing,"mixed actual weather")
        record_input(inputs,"rain",a._weather.stream as AudioStreamWAV,unchanged["rain"])
        for cue in ["explosion_heavy","rifle"]:
            var handle:Dictionary=b.play_cue(cue,-12.0)
            check(not handle.is_empty(),"mixed effect "+cue)
            if not handle.is_empty():
                record_input(inputs,cue,b._voices[handle["index"]].stream as AudioStreamWAV,unchanged[cue])
    check(inputs.size()==cues.size()+(3 if mixed else 0),"complete actual input inventory")
    check(Mixer.managed_voice_count()>=cues.size(),"actual loop reservations")
    await wait_real(.45)
    var steady_start:int=capture.get_frames_available()
    var steady_count:int=roundi(rate*2.0) if mixed else roundi(2.0*float(original[cues[0]].data.size()>>1)*rate/Bank.RATE)
    await wait_real(float(steady_count)/rate+.35)
    var stop_frame:int=capture.get_frames_available()
    check(stop_frame>=steady_start+steady_count,"two full steady periods or mixed window")
    a.stop_all()
    b.stop_all()
    check(Mixer.managed_voice_count()==0,"explicit stop releases mix")
    await wait_real(.55)
    var count:int=capture.get_frames_available()
    var data:PackedVector2Array=capture.get_buffer(count)
    check(data.size()==count and capture.get_discarded_frames()==0,"complete native capture")
    var whole:Dictionary=stats(data,0,count)
    var steady:Dictionary=stats(data,steady_start,steady_count)
    var start:Dictionary=stats(data,0,steady_start)
    var stop:Dictionary=stats(data,stop_frame,count-stop_frame)
    var tail_count:int=roundi(rate*.12)
    var tail:Dictionary=stats(data,count-tail_count,tail_count)
    check(whole["peak"]<=.90 and steady["ac_rms"]>=.0003 and start["peak"]>=.001,"audible with headroom "+mode+" "+name)
    check(tail["peak"]<=.0001,"actual stopped silence "+mode+" "+name)
    var filename:String=mode+"_"+name+".f32le"
    var raw:=FileAccess.open(output.path_join(filename),FileAccess.WRITE)
    check(raw!=null,"capture file")
    if raw!=null:
        for v in data:
            raw.store_float(v.x)
            raw.store_float(v.y)
        raw.close()
    var row:Dictionary={"mode":mode,"name":name,"file":filename,"rate":rate,"frames":count,"steady_start":steady_start,"steady_count":steady_count,"stop_frame":stop_frame,"tail_count":tail_count,"whole":whole,"steady":steady,"start":start,"stop":stop,"tail":tail,"inputs":inputs}
    rows.append(row)
    print("DC_AB "+JSON.stringify(row))
    return row

func _run()->void:
    if DisplayServer.get_name()=="headless":
        printerr("Mechanical A/B requires native display and Dummy mixer")
        quit(1)
        return
    output=OS.get_environment("TARVOKA_DC_AB_OUT")
    if not output.is_absolute_path() or DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)!=OK:
        printerr("Mechanical A/B requires a fresh absolute output directory")
        quit(1)
        return
    var old_dir:String=OS.get_user_data_dir()
    ProjectSettings.set_setting("application/config/use_custom_user_dir",true)
    ProjectSettings.set_setting("application/config/custom_user_dir_name","tarvoka-dc-ab-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()])
    var isolated:String=OS.get_user_data_dir()
    if isolated==old_dir or DirAccess.dir_exists_absolute(isolated) or DirAccess.make_dir_recursive_absolute(isolated)!=OK:
        printerr("Cannot isolate audio preferences")
        quit(1)
        return
    var saved_cache:Dictionary=Bank._cache.duplicate()
    var saved_sources:Dictionary=Bank._sources.duplicate()
    for cue in Center.MECHANICAL:
        original[cue]=Bank.synthesize(cue)
        centered[cue]=Center.candidate_clip(cue)
        if original[cue]==null or centered[cue]==null:
            printerr("Cannot prepare A/B stream "+cue)
            quit(1)
            return
    for cue in ["rain","explosion_heavy","rifle"]:
        var actual:AudioStreamWAV=Bank.clip(cue)
        var reference:AudioStreamWAV=Bank.synthesize(cue)
        if actual==null or reference==null or Bank.source_of(cue)!="baked" or not Bank.matches_spec(cue,actual) or actual.data!=reference.data:
            printerr("Unchanged mixed source differs from exact v32 synthesis "+cue)
            quit(1)
            return
        unchanged[cue]=actual
    Mixer.ensure()
    check(Mixer.set_level("effects",100) and Mixer.set_level("ambience",100),"isolated maximum mix")
    AudioServer.set_bus_mute(0,false)
    AudioServer.set_bus_volume_db(0,0.0)
    capture=AudioEffectCapture.new()
    capture.buffer_length=8.0
    var effect_index:int=AudioServer.get_bus_effect_count(0)
    AudioServer.add_bus_effect(0,capture)
    rate=AudioServer.get_mix_rate()
    a=Player.new()
    b=Player.new()
    a.prewarm_enabled=false
    b.prewarm_enabled=false
    root.add_child(a)
    root.add_child(b)
    for cue in Center.MECHANICAL:
        var single:Array[String]=[cue]
        var before:Dictionary=await run_window("v32",cue,single,false)
        var after:Dictionary=await run_window("v33",cue,single,false)
        var old_mean:float=absf(before["steady"]["mean"])
        var new_mean:float=absf(after["steady"]["mean"])
        var old_ac:float=before["steady"]["ac_rms"]
        var new_ac:float=after["steady"]["ac_rms"]
        check(old_mean>=.003 and new_mean<=.001 and new_mean<=old_mean*.10,"actual destination DC reduction "+cue)
        check(old_ac>0.0 and absf(new_ac-old_ac)<=old_ac*.05,"actual AC level preserved "+cue)
    await run_window("v32","mixed",Center.MECHANICAL,true)
    await run_window("v33","mixed",Center.MECHANICAL,true)
    check(rows.size()==22,"complete A/B inventory")
    AudioServer.remove_bus_effect(0,effect_index)
    a.queue_free()
    b.queue_free()
    await process_frame
    await process_frame
    await wait_real(.35)
    check(Mixer.managed_voice_count()==0,"all final reservations released")
    Bank._cache=saved_cache
    Bank._sources=saved_sources
    original.clear()
    centered.clear()
    unchanged.clear()
    capture=null
    var out:=FileAccess.open(output.path_join("ab.json"),FileAccess.WRITE)
    if out==null:
        failures+=1
    else:
        out.store_string(JSON.stringify({"schema":2,"scope":"native Master A/B, private cache substitution, not physical speaker or Web","windows":rows,"failures":failures},"  "))
        out.close()
    print("Mechanical A/B: 22 native Master windows; failures=%d"%failures)
    quit(1 if failures else 0)
