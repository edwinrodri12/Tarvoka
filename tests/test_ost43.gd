extends SceneTree
const Router=preload("res://scripts/audio/CampaignAudioRouter.gd")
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
    for status in ["completed","won"]:
        check(Router.outcome(status)=="won","canonical victory "+status)
    for status in ["failed","lost"]:
        check(Router.outcome(status)=="lost","canonical defeat "+status)
    for status in ["","active","holding","unknown"]:
        check(Router.outcome(status)=="ongoing","nonterminal "+status)
    for remaining in [-1,0,3,10]:
        check(Router.deadline_track(remaining)=="","normal rounds")
    for remaining in [1,2]:
        check(Router.deadline_track(remaining)=="cuenta_regresiva","final rounds")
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
    check(d.set_preferences({"master":100,"music":100,"effects":100,"ambience":100}),"isolated V2 profile")
    var other:=Director.new()
    root.add_child(other)
    check(other.music==null and not other.set_track("alianza_norte","battle") and not other.set_preferences({"master":0,"music":0,"effects":0,"ambience":0}),"second owner cannot start or alter the mix")
    other.free()
    check(d.set_track("alianza_norte","battle"),"battle route")
    check(d.active_track=="alianza_norte","real imported fixture route")
    var old: AudioStream=d.music.stream
    check(d.set_track("alianza_norte","battle") and d.music.stream==old,"idempotent")
    check(d.set_track("pacto_escarlata","battle"),"crossfade destination")
    check(d._outgoing.stream==old and d._fade_duration>0.0,"outgoing stream retained only during fade")
    d._process(0.275)
    var mix: float=db_to_linear(d.music.volume_db)+db_to_linear(d._outgoing.volume_db)
    var ceiling: float=maxf(db_to_linear(Catalog.gain("alianza_norte")),db_to_linear(Catalog.gain("pacto_escarlata")))
    check(mix<=ceiling+0.001,"linear fade amplitude bounded")
    d._process(1.0)
    check(d._outgoing.stream==null and not d._outgoing.playing and not d.is_processing(),"old stream released at fade end")
    old=null
    check(d.set_track("alianza_norte","battle"),"rapid transition base")
    d._process(1.0)
    var stable: AudioStream=d.music.stream
    check(d.set_track("pacto_escarlata","battle"),"rapid intermediate")
    d._process(0.055)
    var dominant_level: float=d._outgoing.volume_db
    check(d.set_track("union_verde","battle"),"rapid third destination")
    check(d._outgoing.stream==stable and absf(d._outgoing.volume_db-dominant_level)<0.01,"third destination preserves dominant audible stream")
    d._process(0.11)
    var prior_sum: float=db_to_linear(d.music.volume_db)+db_to_linear(d._outgoing.volume_db)
    var prior_position: float=d._outgoing.get_playback_position()
    check(d.set_track("alianza_norte","battle"),"reverse fade to previous theme")
    check(d.music.stream==stable and absf(d.music.get_playback_position()-prior_position)<0.10,"reversal reuses original decoder stream and cursor")
    var reversal_sum: float=db_to_linear(d.music.volume_db)+db_to_linear(d._outgoing.volume_db)
    check(absf(prior_sum-reversal_sum)<0.001,"reversal preserves combined linear gain")
    d._process(0.275)
    var reversal_mid: float=db_to_linear(d.music.volume_db)+db_to_linear(d._outgoing.volume_db)
    check(reversal_mid<=maxf(prior_sum,db_to_linear(Catalog.gain("alianza_norte")))+0.001,"reversed crossfade stays bounded")
    d._process(1.0)
    check(d._outgoing.stream==null and d._outgoing_track.is_empty(),"interrupted fade retires both old references")
    stable=null
    check(d.set_track("alianza_norte","battle"),"restore test faction")
    check(d.play_power("alianza_norte"),"power")
    check(d.active_track=="poder_alianza_norte" and not d.play_power("alianza_norte"),"power dedupe")
    check(d.play_power("alianza_norte",true) and d.active_track=="superpoder","super preempts")
    d.set_suspended(true)
    check(d.music.stream_paused and d._outgoing.stream_paused,"both players paused")
    check(AudioServer.is_bus_mute(AudioServer.get_bus_index(Director.BUS_MUSIC)),"suspend gates music bus")
    d.set_suspended(false)
    d.finish_power()
    check(d.active_track=="alianza_norte","return base")
    check(d.set_critical("ultima_linea") and d.active_track=="ultima_linea","critical")
    check(d.play_power("pacto_escarlata"),"power over critical")
    d.finish_power()
    check(d.active_track=="ultima_linea","restore critical")
    check(d.set_critical("") and d.active_track=="alianza_norte" and d._critical_resume_track.is_empty(),"restore base after tension")
    check(d.play_power("alianza_norte"),"power before deadline")
    check(d.set_critical("cuenta_regresiva") and d.active_track=="poder_alianza_norte","deadline queues under power")
    d.finish_power()
    check(d.active_track=="cuenta_regresiva","deadline resumes after power")
    check(d.play_power("alianza_norte") and d.set_critical(""),"deadline cleared while power plays")
    d.finish_power()
    check(d.active_track=="alianza_norte" and d._critical_resume_track.is_empty(),"restore original base after power and deadline")
    check(d.show_result(true) and d.active_track=="la_bandera_permanece","result preempts")
    check(not d.play_power("alianza_norte"),"terminal blocks power")
    check(d.show_result(true),"result dedupe")
    d.clear_result()
    check(d.active_track=="alianza_norte","new battle clears result")
    check(not d.set_track("unknown","battle") and d.base_track=="alianza_norte","invalid track preserves state")
    check(d.set_track("precio_de_la_paz","campaign"),"final chapter music")
    check(d.show_result(true,true) and d.active_track=="la_bandera_permanece","final victory fanfare")
    # Inject the player's actual completion signal, not a fabricated gameplay win.
    d.music.stop()
    d.music.finished.emit()
    check(d.active_track=="mas_alla_de_meridian","final fanfare flows into credits")
    d.music.stop()
    d.music.finished.emit()
    check(not d.music.playing and d.active_track=="mas_alla_de_meridian","credits end once")
    d.clear_result()
    check(d.active_track=="precio_de_la_paz","final chapter restart clears credits")
    check(d.show_result(false,true),"final defeat")
    d.music.stop()
    d.music.finished.emit()
    check(d.active_track=="estandarte_caido" and not d.music.playing,"defeat never triggers credits")
    # Exercise a live outgoing fade during removal, not only stopped streams.
    check(d.set_track("alianza_norte","battle") and d.music.playing,"live music before teardown")
    var retired: WeakRef=weakref(d)
    old=null
    d.free()
    check(retired.get_ref()==null,"director retired")
    retired=null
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
        host.call("_open_story_selector",1)
        for i in range(4):
            await process_frame
        check(live.active_track=="mapas_de_meridian","real chapter selector")
        var story: Control=host.get("story_chapter_menu") as Control
        var before: Dictionary=host.get("board").get("state").duplicate(true)
        story.call("open_prologue")
        for i in range(4):
            await process_frame
        check(story.call("prologue_is_open") and live.active_track=="introduccion","actual optional prologue plays intro")
        var intro: Node=story.get_node("CampaignPrologue")
        var intro_stream: AudioStream=live.music.stream
        intro.call("next_page")
        check(int(intro.get("page"))==1,"intro navigation")
        intro.call("previous_page")
        check(int(intro.get("page"))==0,"intro previous")
        check(live.music.stream==intro_stream,"page transitions do not restart music")
        intro.call("toggle_playback")
        check(live.music.stream_paused and live._intro_paused,"prologue pause also pauses music")
        live.set_suspended(true)
        intro.call("toggle_playback")
        check(live.music.stream_paused and not live._intro_paused,"resume presentation preserves app suspension")
        live.set_suspended(false)
        check(not live.music.stream_paused,"app resume restores intro")
        intro.set("elapsed",79.0)
        intro.call("_process",0.0)
        live.music.stop()
        intro.call("toggle_playback")
        check(live.music.playing and live.active_track=="introduccion" and int(intro.get("page"))==0,"explicit replay restarts intro")
        intro.call("toggle_playback")
        check(live._intro_paused,"paused before skipping")
        intro.call("close")
        for i in range(4):
            await process_frame
        check(not story.call("prologue_is_open") and live.active_track=="mapas_de_meridian" and not live._intro_paused and not live.music.stream_paused,"skip restores playing chapter map")
        check(host.get("board").get("state")==before,"prologue does not change battle state")
        intro_stream=null
        story.call("open_prologue")
        for i in range(4):
            await process_frame
        host.call("_story_to_home")
        for i in range(4):
            await process_frame
        check(not story.call("prologue_is_open") and live.active_track=="estandarte_de_acero_v3","leaving story retires intro")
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
        # Actual local turn transitions, isolated in the test profile only.
        var tactical: Node=host.get("board") as Node
        tactical.set("autosave_enabled",false)
        tactical.set("ai_enabled",false)
        var public_state: Dictionary=tactical.get("state")
        public_state["visual_factions"]={"0":"union_verde","1":"dominio_turquesa"}
        public_state["faction"]=0
        tactical.set("state",public_state)
        bridge.call("_sync_context")
        check(live.base_track=="union_verde","hotseat first side")
        tactical.call("finish_turn")
        for i in range(6):
            await process_frame
        check(int(tactical.get("state")["faction"])==1 and live.base_track=="dominio_turquesa","actual hotseat turn selects second faction")
        tactical.call("finish_turn")
        for i in range(6):
            await process_frame
        check(int(tactical.get("state")["faction"])==0 and live.base_track=="union_verde","actual hotseat return restores first faction")
        check(bridge.battle_track({"faction":1,"visual_factions":{"0":"union_verde","1":"dominio_turquesa"}},true)=="union_verde","AI turn does not restart player music")
        check(bridge.battle_track({"faction":"bad"},false)=="alianza_norte","malformed side safe fallback")
    var prior: WeakRef=weakref(host) if host!=null else null
    for chapter in [1,23,31,50]:
        check(change_scene_to_file("res://scenes/CampaignChapter%02d.tscn"%chapter)==OK,"chapter scene")
        for i in range(8):
            await process_frame
        check(prior==null or prior.get_ref()==null,"previous scene released")
        host=current_scene
        var audio: Director=host.get_node_or_null("CampaignAudioDirector") as Director if host!=null else null
        check(audio!=null and audio.active_track==Catalog.chapter(chapter),"real campaign route")
        if audio!=null:
            # Exercise production adapter with an isolated public status fixture.
            # Restore synchronously before process/board/save handlers can run.
            var original: Dictionary=host.get("mission")
            var router: Node=root.get_node("CampaignAudioRouter")
            var observer_state: Dictionary={"previous":"ongoing"}
            if chapter==31:
                host.set("mission",{"status":"active","turn":6})
                router._observe(weakref(host),weakref(audio),observer_state)
                check(audio.active_track==Catalog.chapter(chapter),"normal rounds preserve composition")
                host.set("mission",{"status":"active","turn":8})
                router._observe(weakref(host),weakref(audio),observer_state)
                check(audio.active_track=="cuenta_regresiva","actual public deadline activates tension")
                var current_stream: AudioStream=audio.music.stream
                router._observe(weakref(host),weakref(audio),observer_state)
                check(audio.music.stream==current_stream,"observer does not restart")
                host.set("mission",{"status":"active","turn":1})
                router._observe(weakref(host),weakref(audio),observer_state)
                check(audio.active_track==Catalog.chapter(chapter),"retry restores theme")
                current_stream=null
            host.set("mission",{"status":"won" if chapter>6 else "completed"})
            router._observe(weakref(host),weakref(audio),observer_state)
            check(audio.active_track=="la_bandera_permanece","chapter victory status route")
            audio.music.stop()
            audio.music.finished.emit()
            check(audio.active_track==("mas_alla_de_meridian" if chapter==50 else "la_bandera_permanece"),"credits only final chapter")
            host.set("mission",{"status":"lost" if chapter>6 else "failed"})
            router._observe(weakref(host),weakref(audio),observer_state)
            check(audio.active_track=="estandarte_caido","chapter defeat status route")
            host.set("mission",{"status":"active"})
            router._observe(weakref(host),weakref(audio),observer_state)
            check(audio.active_track==Catalog.chapter(chapter),"chapter retry restores route")
            host.set("mission",original)
            if chapter==23:
                # Detached unready director rejects a real outcome request.
                # The observer must not acknowledge the failed transition.
                host.set("mission",{"status":"won"})
                var unavailable:=Director.new()
                var pending: Dictionary={"previous":"ongoing"}
                router._observe(weakref(host),weakref(unavailable),pending)
                check(pending["previous"]=="ongoing","undelivered outcome remains retryable")
                unavailable.free()
                router._observe(weakref(host),weakref(audio),pending)
                check(pending["previous"]=="won" and audio.active_track=="la_bandera_permanece","retry delivers same outcome once")
                # Recreate scene-owned audio against an already terminal
                # public state, as when loading a completed checkpoint.
                audio.free()
                router._attach(weakref(host))
                audio=host.get_node_or_null("CampaignAudioDirector") as Director
                check(audio!=null and audio.active_track=="la_bandera_permanece","terminal checkpoint attachment selects victory")
                if audio!=null:
                    var terminal_stream: AudioStream=audio.music.stream
                    router._observe(weakref(host),weakref(audio),{"previous":"won"})
                    check(audio.music.stream==terminal_stream,"terminal observation does not restart result")
                    terminal_stream=null
                host.set("mission",original)
        prior=weakref(host) if host!=null else null
    if is_instance_valid(current_scene):
        host=current_scene
        current_scene=null
        host.free()
    check(prior==null or prior.get_ref()==null,"final scene retired")
    prior=null
    live=null
    bridge=null
    host=null
    for i in range(4):
        await process_frame
    # Give the audio mixer a normal callback to retire stopped playbacks.
    await create_timer(0.15).timeout
    DirAccess.remove_absolute(ProjectSettings.globalize_path("user://ost43_qa.cfg"))
    if failures==0:
        print("PASS OST43: catalog, 50 chapters, route, crossfade, pause, power, priority and release")
    quit(0 if failures==0 else 1)
