extends SceneTree
# Resume while the original theme is still the outgoing voice. Use the
# actual catalog and real AudioStreamOggVorbis, not synthetic scores.
const Director=preload("res://scripts/audio/AudioDirector.gd")
const Catalog=preload("res://scripts/audio/SoundtrackCatalog.gd")
var failures:=0
var checks:=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("OST43 RESUME FADE: "+label)

func combined(d: Director) -> float:
    return db_to_linear(d.music.volume_db)+db_to_linear(d._outgoing.volume_db)

func verify_resume(d: Director,base: AudioStream,temporary: AudioStream,saved: float,level: float,label: String) -> void:
    check(d.active_track=="alianza_norte" and d.music.stream==base,label+" original decoder reused")
    check(d._outgoing.stream==temporary and d._outgoing_track!="alianza_norte",label+" no duplicate original")
    check(absf(d.music.get_playback_position()-saved)<0.15,label+" explicit saved cursor")
    check(absf(combined(d)-level)<0.001,label+" gain continuity")
    d._process(0.275)
    check(combined(d)<=maxf(level,db_to_linear(Catalog.gain("alianza_norte")))+0.001,label+" bounded amplitude")
    d._process(1.0)
    check(d._outgoing.stream==null and not d._outgoing.playing,label+" outgoing released")

func _run() -> void:
    var d:=Director.new()
    d.config_path="user://ost43_resume_fade_qa.cfg"
    root.add_child(d)
    check(d.set_preferences({"master":100,"music":100,"effects":100,"ambience":100}),"isolated profile")
    check(d.set_track("alianza_norte","battle"),"real faction theme")
    var base: AudioStream=d.music.stream
    check(base is AudioStreamOggVorbis and base.get_length()>100.0,"exact original present")
    if not base is AudioStreamOggVorbis:
        d.free()
        quit(1)
        return
    d.music.seek(12.0)
    await create_timer(0.25).timeout
    check(d.play_power("alianza_norte"),"confirmed power API")
    var saved: float=d._base_position
    var power: AudioStream=d.music.stream
    check(saved>10.0 and d._outgoing.stream==base,"nonzero cursor and live original")
    d._process(0.02)
    var level: float=combined(d)
    d.finish_power()
    verify_resume(d,base,power,saved,level,"power")
    check(d._power.is_empty() and d._resume_track.is_empty(),"power state cleared")
    d.music.seek(24.0)
    await create_timer(0.25).timeout
    check(d.set_critical("ultima_linea"),"critical API")
    saved=d._critical_resume_position
    var alert: AudioStream=d.music.stream
    check(saved>20.0 and d._outgoing.stream==base,"critical saved cursor")
    d._process(0.055)
    level=combined(d)
    check(d.set_critical(""),"clear critical")
    verify_resume(d,base,alert,saved,level,"critical")
    check(d._critical.is_empty() and d._critical_resume_track.is_empty(),"critical state cleared")
    base=null
    power=null
    alert=null
    d.free()
    await process_frame
    print("OST43_RESUME_FADE checks=",checks," failures=",failures)
    quit(0 if failures==0 else 1)
