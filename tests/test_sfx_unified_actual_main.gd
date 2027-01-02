extends SceneTree
const Director=preload("res://scripts/audio/AudioDirector.gd")
const Prefs=preload("res://scripts/audio/AudioPreferencesV2.gd")
const Legacy=preload("res://scripts/audio/AudioPreferences.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Hints=preload("res://scripts/core/TacticalHints.gd")
const Display=preload("res://scripts/ui/DisplayPreferences.gd")
var failures: int=0
var checks: int=0
var requests: Array[String]=[]

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("Unified Main: "+label)

func settle() -> void:
    for i in range(6):
        await process_frame

func protected() -> Dictionary:
    var result: Dictionary={}
    for base in [Display.FILE_PATH,"user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json"]:
        for suffix in ["",".bak",".tmp"]:
            var path: String=base+suffix
            result[path]=FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null
    return result

func draft(panel: Control,values: Dictionary) -> void:
    for key in Prefs.FIELDS:
        panel.sliders[key].value=values[key]

func _run() -> void:
    root.size=Vector2i(1280,720)
    check(Legacy.write({"master":65,"music":40,"effects":25}),"seed original music")
    check(Mixer.set_level("effects",78) and Mixer.set_level("ambience",55),"seed original SFX")
    var legacy_music: PackedByteArray=FileAccess.get_file_as_bytes(Prefs.LEGACY_AUDIO)
    var legacy_sfx: PackedByteArray=FileAccess.get_file_as_bytes(Prefs.LEGACY_SFX)
    check(not FileAccess.file_exists(Prefs.PATH),"fresh isolated V2 path")
    check(change_scene_to_file("res://scenes/Main.tscn")==OK,"actual Main scene")
    await settle()
    var main: Control=current_scene as Control
    var bridge: Node=main.get_node_or_null("AudioBridge") if main!=null else null
    var d: Director=bridge.get("director") as Director if bridge!=null else null
    if d==null:
        check(false,"active Main director attached")
        quit(1)
        return
    check(d.profile_status=="migrated" and d.preferences()=={"master":65,"music":40,"effects":78,"ambience":55},"real startup migration")
    main._show_home_menu()
    await settle()
    check(d.context=="menu" and d.music!=null,"actual menu context")
    var board: Control=main.board
    board.autosave_enabled=false
    var state_before: Dictionary=board.state.duplicate(true)
    var protected_before: Dictionary=protected()
    main.home_menu.primary_buttons["Ajustes"].pressed.emit()
    await settle()
    var settings: Control=main.home_settings_menu
    check(settings.visible and settings.category_buttons.size()==5,"actual fifth sound tab, not a duplicate tab")
    settings.category_buttons[4].pressed.emit()
    await settle()
    var panel: Control=settings.audio_panel
    if panel==null:
        check(false,"unified panel attached")
        quit(1)
        return
    check(panel.visible and not settings.sound_panel.visible and panel.sliders.size()==4,"only four unified sliders visible")
    check(panel._draft()==d.preferences(),"migrated settings shown")
    for slider in settings.sound_levels.values():
        check(not slider.editable,"legacy controls not editable while combined")
    var previous: PackedByteArray=FileAccess.get_file_as_bytes(Prefs.PATH)
    var values: Dictionary={"master":100,"music":40,"effects":80,"ambience":35}
    draft(panel,values)
    check(FileAccess.get_file_as_bytes(Prefs.PATH)==previous and d.preferences()["effects"]==78,"nothing written while a slider moves")
    panel.apply_button.pressed.emit()
    check(d.preferences()==values and Prefs.open_or_migrate()["values"]==values,"actual menu commits four fields")
    check(Mixer.level("effects")==80 and Mixer.level("ambience")==35,"actual managed buses reflect panel")
    check(protected()==protected_before and board.state==state_before,"menu audio never changes display or battle state")
    var committed: PackedByteArray=FileAccess.get_file_as_bytes(Prefs.PATH)
    var blocked: String=ProjectSettings.globalize_path(Prefs.PATH+".tmp")
    check(DirAccess.make_dir_absolute(blocked)==OK,"obstruct real profile save")
    draft(panel,{"master":0,"music":0,"effects":0,"ambience":0})
    panel.apply_button.pressed.emit()
    check(panel._draft()==values and panel.status.text.contains("No se pudieron guardar"),"actual panel reverts failed draft")
    check(FileAccess.get_file_as_bytes(Prefs.PATH)==committed and d.preferences()==values and not Mixer.bus_muted(Mixer.SFX),"actual failure preserves profile and buses")
    check(DirAccess.remove_absolute(blocked)==OK,"unblock")
    panel._restore_defaults()
    check(d.preferences()==Prefs.DEFAULTS,"restoring saves at once")
    draft(panel,values)
    settings.category_buttons[0].pressed.emit()
    settings.category_buttons[4].pressed.emit()
    check(panel._draft()==values and d.preferences()==values,"switching categories keeps what was chosen")
    check(protected()==protected_before and board.state==state_before,"settings navigation does not change protected state")
    settings.close_requested.emit()
    main._continue_from_home()
    await settle()
    check(d.context=="battle","actual battle context")
    board.ai_enabled=false
    board.new_game()
    board.selected_id="A"
    board._sfx.cue_requested.connect(func(cue: String): requests.append(cue))
    var raw_moves: Variant=Hints.for_unit(board.state,"A").get("moves",[])
    var moves: Array=raw_moves.keys() if raw_moves is Dictionary else (raw_moves if raw_moves is Array else [])
    check(not moves.is_empty(),"real move available")
    if not moves.is_empty():
        var director_count: int=d.effects_started
        requests.clear()
        board._request_order(moves[0],{})
        check(not board.pending_order.is_empty() and requests.is_empty() and d.effects_started==director_count,"preview silent")
        board.cancel_prepared_order()
        check(requests.is_empty() and d.effects_started==director_count,"cancel silent")
        board._request_order(moves[0],{})
        check(board.confirm_pending_order(),"real move confirmed")
        check(not requests.is_empty() and d.effects_started==director_count,"real SFX receipt, no generic duplicate")
        var receipt_count: int=requests.size()
        check(not board.confirm_pending_order() and requests.size()==receipt_count and d.effects_started==director_count,"duplicate confirm silent")
        board.finish_turn()
        check(d.effects_started==director_count+1,"human phase retains one turn cue")
        board.ai_enabled=true
        var count: int=d.effects_started
        board.tactical_action_committed.emit({"kind":"attack","result":{"valid":true}})
        board.tactical_phase_completed.emit(1)
        check(d.effects_started==count,"synthetic negative AI signals do not add music-director cues")
    check(FileAccess.get_file_as_bytes(Prefs.LEGACY_AUDIO)==legacy_music and FileAccess.get_file_as_bytes(Prefs.LEGACY_SFX)==legacy_sfx,"both legacy profiles unchanged")
    var last: WeakRef=weakref(d)
    for id in [1,23,50]:
        var path: String="res://scenes/CampaignChapter%02d.tscn"%id
        check(change_scene_to_file(path)==OK,"actual campaign transition "+str(id))
        await settle()
        check(last.get_ref()==null,"previous audio owner freed")
        var scene: Node=current_scene
        d=scene.get_node_or_null("CampaignAudioDirector") as Director if scene!=null else null
        if d==null:
            check(false,"campaign owner "+str(id))
            quit(1)
            return
        last=weakref(d)
        check(d.context=="campaign" and d.preferences()==values,"campaign uses unified profile")
        check(Mixer._combined_owned_by(d) and Mixer.level("ambience")==35,"campaign sole owner and ambience")
    check(change_scene_to_file("res://scenes/Main.tscn")==OK,"return to actual Main")
    await settle()
    check(last.get_ref()==null,"campaign owner retired")
    main=current_scene as Control
    bridge=main.get_node_or_null("AudioBridge") if main!=null else null
    d=bridge.get("director") as Director if bridge!=null else null
    check(d!=null and d.preferences()==values and d.profile_status=="existing","recreated Main preserves four-field profile")
    check(FileAccess.get_file_as_bytes(Prefs.PATH)==committed and FileAccess.get_file_as_bytes(Prefs.LEGACY_AUDIO)==legacy_music and FileAccess.get_file_as_bytes(Prefs.LEGACY_SFX)==legacy_sfx,"scene transitions do not rewrite audio profiles")
    if main!=null:
        main.queue_free()
    await settle()
    print("Unified actual Main: checks=%d failures=%d"%[checks,failures])
    quit(1 if failures else 0)
