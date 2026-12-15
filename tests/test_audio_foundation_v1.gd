extends SceneTree

const Prefs=preload("res://scripts/audio/AudioPreferences.gd")
const Director=preload("res://scripts/audio/AudioDirector.gd")
const Catalog=preload("res://scripts/audio/SoundtrackCatalog.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Hints=preload("res://scripts/core/TacticalHints.gd")
const QA_PATH="user://tarvoka_audio_qa_v1.cfg"
var failures: int=0

func _initialize() -> void:
    call_deferred("_run")

func check(value: bool,label: String) -> void:
    if not value:
        failures+=1
        push_error("Audio V1: "+label)

func _run() -> void:
    check(Prefs.valid(Prefs.defaults()),"valid default")
    check(not Prefs.valid({"master":1,"music":2,"effects":101}),"reject out of range")
    check(not Prefs.valid({"master":true,"music":2,"effects":3}),"reject wrong type")
    check(not Prefs.valid({"master":1,"music":2,"effects":3,"extra":1}),"reject unknown field")
    for path in ["res://bad.cfg","user://../bad.cfg","user://folder/bad.cfg","user://bad.txt"]:
        check(not Prefs.valid_path(path),"reject outside profile")
    var initial: Dictionary={"master":73,"music":42,"effects":81}
    check(Prefs.write(initial,QA_PATH),"write config")
    check(Prefs.read(QA_PATH)==initial,"roundtrip")
    var before: PackedByteArray=FileAccess.get_file_as_bytes(QA_PATH)
    check(not Prefs.write({"master":-1,"music":0,"effects":0},QA_PATH) and FileAccess.get_file_as_bytes(QA_PATH)==before,"invalid write preserves bytes")
    var bad:=ConfigFile.new()
    bad.set_value("audio","version",99)
    bad.set_value("audio","master",0)
    check(bad.save(QA_PATH)==OK and Prefs.read(QA_PATH)==Prefs.defaults(),"unknown version defaults")
    bad.set_value("audio","version",1)
    bad.set_value("audio","music","invalid")
    check(bad.save(QA_PATH)==OK and Prefs.read(QA_PATH)=={"master":0,"music":45,"effects":70},"field isolation")
    check(Prefs.write(initial,QA_PATH),"replace config")

    var global_volume: float=AudioServer.get_bus_volume_db(0)
    var director:=Director.new()
    director.config_path=QA_PATH
    root.add_child(director)
    check(director.preferences()==initial,"director restores values")
    check(director.effects.size()==Director.VOICES,"bounded pool")
    var master: int=AudioServer.get_bus_index(Director.BUS_MASTER)
    var music: int=AudioServer.get_bus_index(Director.BUS_MUSIC)
    var effects: int=AudioServer.get_bus_index(Director.BUS_EFFECTS)
    check(master>0 and music>master and effects>master,"dedicated buses")
    check(AudioServer.get_bus_send(master)==StringName(Mixer.OUTPUT) and AudioServer.get_bus_send(music)==Director.BUS_MASTER and AudioServer.get_bus_send(effects)==Director.BUS_MASTER,"route")
    check(is_equal_approx(AudioServer.get_bus_volume_db(0),global_volume),"engine master unchanged")
    check(is_equal_approx(AudioServer.get_bus_volume_db(music),linear_to_db(0.42)),"linear gain")
    check(director.set_context("menu"),"load menu music")
    var menu:=director.music.stream as AudioStreamOggVorbis
    check(menu!=null and menu.get_length()>0.0 and menu.loop and is_zero_approx(menu.loop_offset),"approved V3 imported menu theme")
    check(is_equal_approx(director.music.volume_db,Catalog.gain("estandarte_de_acero_v3")),"music headroom")
    var legacy: AudioStreamWAV=director._clip("menu_loop",true)
    check(legacy!=null and legacy.mix_rate==22050 and legacy.loop_mode==AudioStreamWAV.LOOP_FORWARD and legacy.loop_end==352800,"preserved legacy fallback")
    check(director.set_context("menu") and director.music.stream==menu,"same context shares resource")
    check(director.set_context("battle") and director.music.stream!=menu,"distinct battle loop")
    var battle:=director.music.stream as AudioStreamOggVorbis
    check(battle!=null and battle.get_length()>0.0 and battle.loop and is_zero_approx(battle.loop_offset),"approved V3 imported battle loop")
    check(director.set_context("battle") and director.music.stream==battle,"battle stream not restarted")
    check(not director.set_context("unknown") and director.context=="battle","unknown context rejected")
    for cue in Director.EFFECTS:
        var clip: AudioStreamWAV=director._clip(cue,false)
        check(clip!=null and clip.loop_mode==AudioStreamWAV.LOOP_DISABLED and clip.mix_rate==22050 and not clip.stereo,"actual imported cue "+cue)
        check(director._clip(cue,false)==clip,"cached cue "+cue)
    check(not director.play_effect("hidden_enemy"),"unknown effect rejected")
    for i in range(Director.VOICES):
        check(director.play_effect("victory"),"pooled voice %d"%i)
    check(not director.play_effect("victory") and director.effects_started==Director.VOICES,"overflow rejected")
    director.set_suspended(true)
    check(director.music.stream_paused and not director.play_effect("turn"),"suspend playback")
    director.set_suspended(false)
    check(not director.music.stream_paused,"resume music")
    check(director.set_preferences({"master":0,"music":100,"effects":100}),"persist mute")
    check(AudioServer.is_bus_mute(master) and director.music.stream_paused and not director.play_effect("turn"),"master mute")
    check(director.set_preferences({"master":100,"music":0,"effects":100}),"music mute")
    check(AudioServer.is_bus_mute(music) and not AudioServer.is_bus_mute(effects) and director.play_effect("turn"),"independent music mute")
    check(director.set_preferences({"master":100,"music":100,"effects":0}),"effects mute")
    check(AudioServer.is_bus_mute(effects) and not AudioServer.is_bus_mute(music) and not director.play_effect("turn"),"independent effects mute")
    check(director.set_preferences(initial),"restore mix")
    var retired: WeakRef=weakref(director)
    director.free()
    check(retired.get_ref()==null,"standalone director retired")
    # Drain asynchronous audio mixer retirement before constructing another owner.
    await create_timer(0.15).timeout

    # The real Main scene attaches only when it is the active scene. Detached
    # native menu/board fixtures keep the four historical settings categories.
    var packed: PackedScene=load("res://scenes/Main.tscn") as PackedScene
    var host: Control=packed.instantiate() as Control
    root.add_child(host)
    current_scene=host
    await process_frame
    await process_frame
    var bridge: Node=host.get_node("AudioBridge")
    var live: Director=bridge.get("director") as Director
    if live==null:
        check(false,"real scene attached")
        host.free()
        quit(1)
        return
    host.call("_show_home_menu")
    await process_frame
    check(live.context=="menu" and live.music.stream is AudioStreamOggVorbis,"real home uses approved theme")
    host.call("_open_settings_from_home")
    await process_frame
    var settings: Control=host.get("home_settings_menu") as Control
    check(settings.category_buttons.size()==5,"real audio category")
    settings.category_buttons[4].pressed.emit()
    await process_frame
    var sliders: Dictionary=settings.sound_levels
    check(settings.sound_panel.visible and sliders.size()==4,"four real audio controls")
    sliders["master"].value=65
    sliders["music"].value=25
    sliders["effects"].value=80
    sliders["ambience"].value=60
    check(live.preferences()["master"]==65 and live.preferences()["music"]==25,"music settings persisted")
    check(Prefs.read()==live.preferences(),"music config")
    check(Mixer.level("effects")==80 and Mixer.level("ambience")==60,"SFX controls preserved")
    check(Mixer.load_config()["effects"]==80 and Mixer.load_config()["ambience"]==60,"SFX config")
    var native_bus: int=AudioServer.get_bus_index(Mixer.SFX)
    check(is_equal_approx(AudioServer.get_bus_volume_db(native_bus),linear_to_db(0.65*0.8)),"master reaches native SFX")
    sliders["master"].value=0
    check(Mixer.bus_muted(Mixer.SFX) and Mixer.bus_muted(Mixer.AMBIENCE),"master mutes both native buses")
    sliders["master"].value=65
    check(not Mixer.bus_muted(Mixer.SFX),"native resume")
    sliders["music"].value=0
    check(live.music.stream_paused and not Mixer.bus_muted(Mixer.SFX),"independent music mute")
    sliders["music"].value=25
    sliders["effects"].value=0
    check(Mixer.bus_muted(Mixer.SFX) and not Mixer.bus_muted(Mixer.AMBIENCE),"effects mute preserves ambience")
    check(AudioServer.is_bus_mute(AudioServer.get_bus_index(Director.BUS_EFFECTS)) and not live.play_effect("turn"),"native effects slider also mutes UI and turn")
    sliders["effects"].value=80
    check(not AudioServer.is_bus_mute(AudioServer.get_bus_index(Director.BUS_EFFECTS)),"legacy cue bus resumes")
    host.call("_close_settings_from_home")
    host.call("_open_settings_from_home")
    settings.category_buttons[4].pressed.emit()
    await process_frame
    check(int(sliders["master"].value)==65 and int(sliders["music"].value)==25,"settings reopen")
    host.call("_close_settings_from_home")
    host.call("_continue_from_home")
    await process_frame
    await process_frame
    check(live.context=="battle" and live.music.stream is AudioStreamOggVorbis,"real battle uses approved theme")
    var board: Control=host.get("board") as Control
    board.autosave_enabled=false
    board.ai_enabled=false
    board.new_game()
    board.selected_id="A"
    var raw_moves: Variant=Hints.for_unit(board.state,"A").get("moves",[])
    var moves: Array=raw_moves.keys() if raw_moves is Dictionary else (raw_moves if raw_moves is Array else [])
    # Use the actual order preview and commit methods, not a fabricated receipt.
    if moves.is_empty():
        check(false,"valid move available")
    else:
        live.set_suspended(true)
        live.set_suspended(false)
        var count: int=live.effects_started
        board._request_order(moves[0],{})
        check(not board.pending_order.is_empty() and live.effects_started==count,"preview silent")
        board.cancel_prepared_order()
        check(live.effects_started==count,"cancel silent")
        board._request_order(moves[0],{})
        check(board.confirm_pending_order() and live.effects_started==count,"native move has no duplicate legacy cue")
        check(not board.confirm_pending_order() and live.effects_started==count,"duplicate confirm silent")
        board.finish_turn()
        check(live.effects_started==count+1,"human turn audible")
        # A synthetic negative signal on the real board models hidden AI
        # authority; no audio even if its result is marked valid.
        board.ai_enabled=true
        check(board.state.get("faction")==1,"AI side fixture")
        board.tactical_action_committed.emit({"kind":"attack","result":{"valid":true}})
        board.tactical_phase_completed.emit(1)
        check(live.effects_started==count+1,"AI signals silent")
    var retired_host: WeakRef=weakref(host)
    current_scene=null
    host.free()
    check(retired_host.get_ref()==null,"active Main retired")
    menu=null
    battle=null
    legacy=null
    await process_frame
    await process_frame
    await create_timer(0.20).timeout
    DirAccess.remove_absolute(ProjectSettings.globalize_path(QA_PATH))
    if failures>0:
        quit(1)
        return
    print("PASS AUDIO V1: preferences, buses, eleven imported clips, bounded voices, real Main settings and committed human orders")
    quit(0)
