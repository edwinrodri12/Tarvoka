extends SceneTree
# Exercises real decoder/mixer callbacks and natural endings, never emits finished manually.
const Catalog=preload("res://scripts/audio/SoundtrackCatalog.gd")
const Director=preload("res://scripts/audio/AudioDirector.gd")
var failures: int=0
var completed: int=0
var rows: Array[Dictionary]=[]
var capture: AudioEffectCapture

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    if not ok:
        failures+=1
        push_error("OST43 playback: "+label)

func sample() -> Dictionary:
    capture.clear_buffer()
    await create_timer(0.20).timeout
    var frames: PackedVector2Array=capture.get_buffer(capture.get_frames_available())
    var peak: float=0.0
    var energy: float=0.0
    for frame: Vector2 in frames:
        peak=maxf(peak,maxf(absf(frame.x),absf(frame.y)))
        energy+=frame.length_squared()
    return {"frames":frames.size(),"peak":peak,"rms":sqrt(energy/maxf(1.0,2.0*frames.size()))}

func _finished() -> void:
    completed+=1

func _run() -> void:
    var d:=Director.new()
    d.config_path="user://ost43_catalog_playback_qa.cfg"
    root.add_child(d)
    check(d.set_preferences({"master":100,"music":100,"effects":100,"ambience":100}),"isolated profile")
    var bus: int=AudioServer.get_bus_index(&"Master")
    capture=AudioEffectCapture.new()
    capture.buffer_length=1.0
    AudioServer.add_bus_effect(bus,capture)
    var slot: int=AudioServer.get_bus_effect_count(bus)-1
    var player:=AudioStreamPlayer.new()
    player.bus=Director.BUS_MUSIC
    player.tree_exiting.connect(player.stop)
    root.add_child(player)
    player.finished.connect(_finished)
    for id: String in Catalog.TRACKS:
        var clip: AudioStreamOggVorbis=d._load_music(id)
        if clip==null:
            check(false,"missing track "+id)
            continue
        var length: float=clip.get_length()
        check(length>5.0,"real master "+id)
        player.stream=clip
        player.volume_db=Catalog.gain(id)
        player.play(length*0.40)
        await create_timer(0.10).timeout
        var measured: Dictionary=await sample()
        check(int(measured["frames"])>=2048 and float(measured["rms"])>0.00001 and float(measured["peak"])<1.0,"decoded PCM "+id)
        player.stop()
        var count: int=completed
        player.play(maxf(0.0,length-0.14))
        await create_timer(0.48).timeout
        if clip.loop:
            check(player.playing and player.get_playback_position()<2.0 and completed==count,"automatic loop wrap "+id)
        else:
            check(not player.playing and completed==count+1,"natural one-shot finish "+id)
        rows.append({"id":id,"duration":length,"loop":clip.loop,"pcm":measured,"finished_delta":completed-count,"end_position":player.get_playback_position()})
        player.stop()
        player.stream=null
        clip=null
    check(rows.size()==43,"all originals exercised")
    player.free()
    # Actual finished callback of the production director resumes nested base and powers.
    check(d.set_track("alianza_norte","battle"),"base track")
    d.music.seek(10.0)
    await create_timer(0.08).timeout
    check(d.play_power("alianza_norte"),"power starts")
    d.music.seek(d.music.stream.get_length()-0.12)
    await create_timer(0.80).timeout
    check(d.active_track=="alianza_norte" and d.music.playing and d.music.get_playback_position()>=9.0,"natural power end resumes original base position")
    check(d.set_critical("cuenta_regresiva") and d.play_power("alianza_norte") and d.play_power("alianza_norte",true),"superpower priority")
    d.music.seek(d.music.stream.get_length()-0.12)
    await create_timer(0.80).timeout
    check(d.active_track=="cuenta_regresiva" and d.music.playing,"natural superpower end restores tension")
    check(d.set_critical("") and d.active_track=="alianza_norte","clearing tension returns base")
    check(d.set_track("precio_de_la_paz","campaign") and d.show_result(true,true),"final victory")
    d.music.seek(d.music.stream.get_length()-0.12)
    await create_timer(0.8).timeout
    check(d.active_track=="mas_alla_de_meridian" and d.music.playing,"natural fanfare end starts credits")
    d.music.seek(d.music.stream.get_length()-0.12)
    await create_timer(0.8).timeout
    check(d.active_track=="mas_alla_de_meridian" and not d.music.playing,"credits finish once")
    d.free()
    AudioServer.remove_bus_effect(bus,slot)
    capture=null
    await create_timer(0.20).timeout
    print("CATALOG PCM RECEIPT: "+JSON.stringify(rows))
    if failures==0:
        print("PASS OST43 PLAYBACK: 43 decoded masters, automatic loops/ends, power resume and final credits")
    quit(0 if failures==0 else 1)
