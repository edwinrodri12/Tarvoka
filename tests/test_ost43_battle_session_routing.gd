extends SceneTree
const Director=preload("res://scripts/audio/AudioDirector.gd")
const Catalog=preload("res://scripts/audio/SoundtrackCatalog.gd")
const SaveStore=preload("res://scripts/core/SaveStore.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Profile=preload("res://tests/helpers/ExternalQaProfile.gd")
const SAVE: String="user://ost43_match_replacement.json"
const MISSING: String="user://ost43_missing_match.json"
var checks: int=0
var failures: int=0
var replacements: int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("OST43 BATTLE SESSION: "+label)

func settle() -> void:
    for i in range(12):
        await process_frame

func _run() -> void:
    if not Profile.begin([SAVE,MISSING,"user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json"]):
        push_error("OST43 BATTLE SESSION: isolated profile required")
        quit(1)
        return
    if change_scene_to_file("res://scenes/Main.tscn")!=OK:
        quit(1)
        return
    await settle()
    var host: Node=current_scene
    var bridge: Node=host.get_node_or_null("AudioBridge")
    var audio: Director=bridge.get("director") as Director if bridge!=null else null
    if audio==null:
        push_error("OST43 BATTLE SESSION: actual audio owner missing")
        quit(1)
        return
    var board: Node=host.get("board")
    board.set("autosave_enabled",false)
    board.set("ai_enabled",false)
    host.call("_continue_from_home")
    await settle()
    board.call("new_game",0,false,false,false,false,false,false,0,0,Vector2i(10,8),{"0":"alianza_norte","1":"pacto_escarlata"})
    bridge.call("_sync_context")
    check(audio.active_track=="alianza_norte","initial live match")
    check(host.get("main_layout").visible and not host.get("results_panel").visible,"live layout without result")
    var original: Dictionary=board.get("state").duplicate(true)
    if host.has_signal("battle_session_replaced"):
        host.connect("battle_session_replaced",func(): replacements+=1)
    for faction: String in Catalog.FACTIONS:
        var state: Dictionary=original.duplicate(true)
        state["visual_factions"]={"0":faction,"1":"alianza_norte" if faction!="alianza_norte" else "pacto_escarlata"}
        check(SaveStore.save(state,SAVE),"valid save "+faction)
        check(bool(host.call("_load_game",SAVE)),"real in-battle load "+faction)
        await settle()
        check(audio.context=="battle" and audio.active_track==faction and audio.base_track==faction,"loaded faction score "+faction)
        check(board.get("state")==state,"audio preserves restored state "+faction)
    check(replacements==8,"one event for each successful load")
    var before: Dictionary=board.get("state").duplicate(true)
    var stream: AudioStream=audio.music.stream
    check(not bool(host.call("_load_game",MISSING)),"reject missing save")
    await settle()
    check(replacements==8 and board.get("state")==before and audio.music.stream==stream,"failed load preserves match and score")
    stream=null

    # A real confirmed new game from an already visible tactical layout.
    host.set("_pending_visual_factions",{"0":"confederacion_solar","1":"union_verde"})
    host.get("first_picker").select(0)
    host.get("roster_picker").select(0)
    host.get("economy_picker").select(0)
    host.call("_confirm_new_game")
    await settle()
    check(replacements==9 and audio.active_track=="confederacion_solar","confirmed new match routes immediately")

    # Create a valid terminal checkpoint using the same save authority.
    var terminal: Dictionary=original.duplicate(true)
    terminal["visual_factions"]={"0":"legion_ambar","1":"orden_onix"}
    terminal["units"]=terminal["units"].filter(func(unit): return int(unit["faction"])==0)
    terminal["winner"]=0
    terminal.erase("opening")
    check(SaveStore.save(terminal,SAVE),"valid terminal checkpoint")
    check(bool(host.call("_load_game",SAVE)),"load terminal checkpoint")
    await settle()
    check(audio.base_track=="legion_ambar" and audio.active_track=="la_bandera_permanece","terminal checkpoint selects its actual base and fanfare")
    audio.music.seek(12.0)
    await create_timer(0.2).timeout
    check(audio.music.get_playback_position()>8.0,"terminal cursor before reload")
    check(bool(host.call("_load_game",SAVE)),"reload same terminal checkpoint")
    await settle()
    check(audio.active_track=="la_bandera_permanece" and audio.music.playing and audio.music.get_playback_position()<2.0,"new presentation replays result from start")
    check(audio._outgoing_track!="la_bandera_permanece","no prior fanfare layered over new result")
    check(replacements==11 and Mixer._combined_owned_by(audio),"exact replacement count and single owner")
    check(board.get("state")==terminal,"terminal state unchanged by music")
    # Different faction with the same victory cue must retire the old
    # fanfare BEFORE switching base context, not crossfade two copies.
    terminal["visual_factions"]={"0":"dominio_turquesa","1":"pacto_escarlata"}
    check(SaveStore.save(terminal,SAVE),"valid replacement terminal faction")
    check(bool(host.call("_load_game",SAVE)),"load different terminal faction")
    await settle()
    check(audio.base_track=="dominio_turquesa" and audio.active_track=="la_bandera_permanece","replacement terminal faction and outcome")
    check(audio._outgoing_track!="la_bandera_permanece" and audio.music.get_playback_position()<2.0,"different terminal faction never layers old fanfare")
    check(replacements==12 and board.get("state")==terminal,"replacement terminal state and event count")
    current_scene=null
    host.free()
    await create_timer(0.2).timeout
    check(Profile.finish(),"isolated profile retained until exit")
    print("OST43 BATTLE SESSION: checks=%d failures=%d"%[checks,failures])
    if failures==0:
        print("PASS OST43 BATTLE SESSION: eight loaded faction themes, confirmed new match, rejected load and terminal replay")
    quit(1 if failures else 0)
