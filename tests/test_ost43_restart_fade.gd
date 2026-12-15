extends SceneTree
# Real OGGs, count actual loader invocations rather than estimating memory.
class CountingDirector:
    extends "res://scripts/audio/AudioDirector.gd"
    var loads: Dictionary={}
    var missing: bool=false
    func _load_music(id: String) -> AudioStreamOggVorbis:
        loads[id]=int(loads.get(id,0))+1
        if missing:
            return null
        return super._load_music(id)

const Catalog=preload("res://scripts/audio/SoundtrackCatalog.gd")
var failures:=0
var checks:=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        push_error("OST43 RESTART FADE: "+label)

func total(d:CountingDirector)->float:
    return db_to_linear(d.music.volume_db)+db_to_linear(d._outgoing.volume_db)

func settle(d:CountingDirector)->void:
    d._process(1.0)

func _run()->void:
    var d:=CountingDirector.new()
    d.config_path="user://ost43_restart_fade_qa.cfg"
    root.add_child(d)
    check(d.set_preferences({"master":100,"music":100,"effects":100,"ambience":100}),"isolated profile")
    check(d.set_track("introduccion","menu"),"real intro")
    var intro:AudioStream=d.music.stream
    check(intro is AudioStreamOggVorbis and not Catalog.looped("introduccion"),"one-shot source")
    d.music.seek(9.0)
    await create_timer(.20).timeout
    check(d.set_context("menu"),"close prologue")
    var menu:AudioStream=d.music.stream
    check(d._outgoing.stream==intro and d._outgoing.get_playback_position()>5.0,"outgoing intro not finished")
    var level:float=total(d)
    check(d.set_track("introduccion","menu"),"open again")
    check(d.music.stream==intro and d._outgoing.stream==menu and d._outgoing_track!="introduccion","no duplicated one-shot")
    check(d.music.get_playback_position()<.15,"intro restarts rather than resumes")
    check(int(d.loads.get("introduccion",0))==1,"no redundant compressed resource allocation")
    check(absf(total(d)-level)<.001,"gain continuous")
    settle(d)
    check(d._outgoing.stream==null,"released old menu")
    check(d.set_track("alianza_norte","battle"),"battle")
    settle(d)
    check(d.show_result(true),"first victory")
    settle(d)
    var fanfare:AudioStream=d.music.stream
    d.music.seek(3.0)
    await create_timer(.15).timeout
    check(d.clear_result(),"retry")
    var battle:AudioStream=d.music.stream
    check(d._outgoing.stream==fanfare,"fanfare still outgoing")
    level=total(d)
    check(d.show_result(true),"second victory")
    check(d.music.stream==fanfare and d._outgoing.stream==battle,"no duplicated fanfare")
    check(d.music.get_playback_position()<.15,"fanfare starts at zero")
    check(int(d.loads.get("la_bandera_permanece",0))==1,"no duplicate fanfare load")
    check(absf(total(d)-level)<.001,"fanfare gain continuous")
    settle(d)
    check(d.clear_result(true),"clear result immediately")
    check(d.music.stream!=null and d._outgoing.stream==null,"immediate reset unchanged")
    check(d.set_track("alianza_norte","battle"),"current theme idempotent")
    var count:int=int(d.loads.get("alianza_norte",0))
    check(d.set_critical("ultima_linea"),"critical")
    check(d.set_critical(""),"reverse loop")
    check(int(d.loads.get("alianza_norte",0))==count,"outgoing loop not reloaded")
    settle(d)
    d.free()
    intro=null
    menu=null
    fanfare=null
    battle=null
    await process_frame
    var f:=CountingDirector.new()
    f.config_path="user://ost43_missing_once_qa.cfg"
    f.missing=true
    root.add_child(f)
    check(f.set_context("menu") and f.music.stream is AudioStreamWAV,"real fallback")
    check(int(f.loads.get("estandarte_de_acero_v3",0))==1,"same missing default not loaded twice")
    f.free()
    await process_frame
    print("OST43_RESTART_FADE checks=",checks," failures=",failures)
    quit(1 if failures else 0)
