extends SceneTree
const Catalog=preload("res://scripts/audio/SoundtrackCatalog.gd")
const Director=preload("res://scripts/audio/AudioDirector.gd")
var failures: int=0
func check(v: bool, label: String) -> void:
    if not v:
        failures+=1
        push_error("OST43: "+label)
func _initialize() -> void:
    call_deferred("_run")
func _run() -> void:
    check(Catalog.TRACKS.size()==43,"43 entries")
    for id in range(1,51):
        check(Catalog.TRACKS.has(Catalog.chapter(id)),"chapter %d"%id)
    check(Catalog.chapter(0)=="" and Catalog.chapter(51)=="","invalid chapters")
    for f in Catalog.FACTIONS:
        check(Catalog.TRACKS.has(Catalog.faction(f)) and Catalog.TRACKS.has(Catalog.power(f)),"faction "+f)
        check(not Catalog.looped(Catalog.power(f)),"one shot "+f)
    for id in Catalog.TRACKS:
        check(Catalog.gain(id)<=-9.0,"headroom "+id)
    var d:=Director.new()
    d.config_path="user://ost43_qa.cfg"
    root.add_child(d)
    check(d.set_track("alianza_norte","battle"),"battle route")
    check(d.active_track=="alianza_norte","real imported fixture route")
    var old: AudioStream=d.music.stream
    check(d.set_track("alianza_norte","battle") and d.music.stream==old,"idempotent")
    check(d.play_power("alianza_norte"),"power")
    check(d.active_track=="poder_alianza_norte" and not d.play_power("alianza_norte"),"power dedupe")
    check(d.play_power("alianza_norte",true) and d.active_track=="superpoder","super preempts")
    d.set_suspended(true)
    check(d.music.stream_paused and d._outgoing.stream_paused,"both players paused")
    d.set_suspended(false)
    d.finish_power()
    check(d.active_track=="alianza_norte","return base")
    check(d.set_critical("ultima_linea") and d.active_track=="ultima_linea","critical")
    check(d.play_power("pacto_escarlata"),"power over critical")
    d.finish_power()
    check(d.active_track=="ultima_linea","restore critical")
    check(d.show_result(true) and d.active_track=="la_bandera_permanece","result preempts")
    check(not d.play_power("alianza_norte"),"terminal blocks power")
    check(d.show_result(true),"result dedupe")
    d.clear_result()
    check(d.active_track=="alianza_norte","new battle clears result")
    d.free()
    old=null
    await process_frame
    await process_frame
    # Actual production scene entry and menu routes, using temporary OGG fixtures.
    check(change_scene_to_file("res://scenes/Main.tscn")==OK,"main scene")
    for i in range(8):
        await process_frame
    var host: Node=current_scene
    var bridge: Node=host.get_node_or_null("AudioBridge") if host!=null else null
    var live: Director=bridge.get("director") as Director if bridge!=null else null
    check(live!=null,"production bridge")
    if live!=null:
        host.call("_show_home_menu")
        for i in range(4):
            await process_frame
        check(live.active_track=="estandarte_de_acero_v3","real home")
        host.call("_open_credits_from_home")
        for i in range(4):
            await process_frame
        check(live.active_track=="mas_alla_de_meridian","existing credits screen")
        host.call("_close_credits_from_home")
        for i in range(4):
            await process_frame
        check(live.active_track=="estandarte_de_acero_v3","return from credits")
        host.call("_prepare_skirmish")
        for i in range(4):
            await process_frame
        check(live.active_track=="sala_de_estrategia","real setup planning music")
        host.call("_open_faction_selection")
        for i in range(4):
            await process_frame
        check(live.active_track=="seleccion_comandantes","real faction picker")
        host.call("_show_home_menu")
        host.call("_continue_from_home")
        for i in range(6):
            await process_frame
        check(live.context=="battle" and live.active_track in Catalog.FACTIONS,"real battle faction")
    var prior: WeakRef=weakref(host) if host!=null else null
    for chapter in [1,23,50]:
        check(change_scene_to_file("res://scenes/CampaignChapter%02d.tscn"%chapter)==OK,"chapter scene")
        for i in range(8):
            await process_frame
        check(prior==null or prior.get_ref()==null,"previous scene released")
        host=current_scene
        var audio: Director=host.get_node_or_null("CampaignAudioDirector") as Director if host!=null else null
        check(audio!=null and audio.active_track==Catalog.chapter(chapter),"real campaign route")
        prior=weakref(host) if host!=null else null
    if is_instance_valid(current_scene):
        host=current_scene
        current_scene=null
        host.free()
    live=null
    bridge=null
    host=null
    for i in range(4):
        await process_frame
    DirAccess.remove_absolute(ProjectSettings.globalize_path("user://ost43_qa.cfg"))
    if failures==0:
        print("PASS OST43: catalog, 50 chapters, route, crossfade, pause, power, priority and release")
    quit(0 if failures==0 else 1)
