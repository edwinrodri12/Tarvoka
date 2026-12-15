extends SceneTree
# Test-only cache substitution exercises the existing mixer at real board
# service gain. Does not change the V32 bank, production event route or assets.
const Bank=preload("res://scripts/audio/SfxBankV1.gd")
const Player=preload("res://scripts/audio/SfxPlayerV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Director=preload("res://scripts/audio/AudioDirector.gd")
const ROOT="res://tools/audio_candidates/service_v1/"
const PINS={"construction":"cf021d13353294eff66efc1d07f67e283a7690d2f0404b8a8b081cd9fd4cff46","production":"738e6fed4aa6f45b34365f3b32f33db9b73e7aaa2d743d24a3a3e2c4b0947550"}
const PROXY={"construction":"repair","production":"ui_confirm"}
var failures:=0
var checks:=0
var capture:AudioEffectCapture

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        push_error("SFX SERVICE CANDIDATE: "+label)

func measure(seconds:float)->Dictionary:
    capture.clear_buffer()
    await create_timer(seconds,true,false,true).timeout
    var frames:PackedVector2Array=capture.get_buffer(capture.get_frames_available())
    var peak:float=0.0
    var energy:float=0.0
    var finite:bool=true
    for v:Vector2 in frames:
        finite=finite and is_finite(v.x) and is_finite(v.y)
        peak=maxf(peak,maxf(absf(v.x),absf(v.y)))
        energy+=v.length_squared()
    check(finite and frames.size()>2048 and capture.get_discarded_frames()==0,"complete digital stereo samples")
    return {"frames":frames.size(),"peak":peak,"rms":sqrt(energy/maxf(1.0,2.0*frames.size()))}

func _run()->void:
    if DisplayServer.get_name()=="headless":
        push_error("Native display and Dummy mixer required")
        quit(1)
        return
    var a:=Player.new()
    a.prewarm_enabled=false
    root.add_child(a)
    var d:=Director.new()
    d.config_path="user://service_candidates_qa.cfg"
    root.add_child(d)
    var on:Dictionary={"master":100,"music":100,"effects":100,"ambience":100}
    var solo:Dictionary={"master":100,"music":0,"effects":100,"ambience":0}
    check(d.set_preferences(solo),"isolated solo profile")
    check(d.set_context("menu") and d.music.stream is AudioStreamOggVorbis,"exact original music loaded")
    capture=AudioEffectCapture.new()
    capture.buffer_length=3.0
    AudioServer.add_bus_effect(0,capture)
    var slot:int=AudioServer.get_bus_effect_count(0)-1
    var saved_cache:Dictionary=Bank._cache.duplicate()
    var saved_sources:Dictionary=Bank._sources.duplicate()
    for name:String in PROXY:
        var path:String=ROOT+name+".wav"
        var cue:String=PROXY[name]
        var old:AudioStreamWAV=Bank.clip(cue)
        var new:=ResourceLoader.load(path,"AudioStreamWAV",ResourceLoader.CACHE_MODE_IGNORE) as AudioStreamWAV
        var raw:PackedByteArray=FileAccess.get_file_as_bytes(path)
        check(FileAccess.get_sha256(path)==PINS[name],"exact source "+name)
        check(new!=null and new.format==AudioStreamWAV.FORMAT_16_BITS and not new.stereo and new.mix_rate==22050 and new.loop_mode==AudioStreamWAV.LOOP_DISABLED,"native format "+name)
        if new==null:
            continue
        check(new.data==raw.slice(44) and new!=old,"exact imported PCM "+name)
        a.stop_all()
        check(d.set_preferences(solo),"solo settings "+name)
        await create_timer(.35,true,false,true).timeout
        Bank._cache[cue]=new
        Bank._sources[cue]="private_service_candidate"
        var handle:Dictionary=a.play_cue(cue,-17.0)
        check(not handle.is_empty(),"actual service proxy accepted "+name)
        if not handle.is_empty():
            check(a._voices[handle["index"]].stream==new,"exact actual playback "+name)
        var only:Dictionary=await measure(.8)
        check(float(only["peak"])>.005 and float(only["peak"])<.5 and float(only["rms"])>.0003,"solo audible/headroom "+name)
        a.stop_all()
        check(d.set_preferences(on),"restore full mix "+name)
        a.set_weather("rain",true)
        d.music.seek(25.0)
        await create_timer(.45,true,false,true).timeout
        handle=a.play_cue(cue,-17.0)
        check(not handle.is_empty() and not a.play_cue("explosion_heavy",-6.0).is_empty(),"actual simultaneous cues "+name)
        check(a._weather.playing and d.music.playing and not d.music.stream_paused,"actual weather and music "+name)
        var mix:Dictionary=await measure(.8)
        check(float(mix["peak"])>.005 and float(mix["peak"])<.9,"combined output below ceiling "+name)
        var mute:Dictionary=on.duplicate()
        mute["master"]=0
        check(d.set_preferences(mute) and a.play_cue(cue,-17.0).is_empty(),"master mute rejects new service "+name)
        await create_timer(.35,true,false,true).timeout
        var silent:Dictionary=await measure(.3)
        check(float(silent["peak"])<.0001,"master mute silent "+name)
        print("SFX_SERVICE_CAPTURE "+JSON.stringify({"name":name,"solo":only,"mixed":mix,"muted":silent}))
        a.stop_all()
        check(Mixer.managed_voice_count()==0,"reservations retired "+name)
        Bank._cache[cue]=old
    Bank._cache=saved_cache
    Bank._sources=saved_sources
    AudioServer.remove_bus_effect(0,slot)
    a.free()
    d.free()
    capture=null
    await process_frame
    print("SFX_SERVICE_CANDIDATES checks=",checks," failures=",failures)
    quit(0 if failures==0 else 1)
