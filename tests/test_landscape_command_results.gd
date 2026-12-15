extends SceneTree

const ResultsData = preload("res://scripts/ui/ResultsData.gd")
const Prefs = preload("res://scripts/ui/DisplayPreferences.gd")
const SfxMixer = preload("res://scripts/audio/SfxMixerV1.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Report = preload("res://scripts/ui/BattleReport.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    _check_public_battle_facts()
    var pref_path: String = Prefs.FILE_PATH
    var had_settings: bool = FileAccess.file_exists(pref_path)
    var saved_settings: PackedByteArray = FileAccess.get_file_as_bytes(pref_path) if had_settings else PackedByteArray()
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    main.board.autosave_enabled = false
    main.board.ai_enabled = false
    var state_before: Dictionary = main.board.state.duplicate(true)

    main._show_home_menu()
    main._open_settings_from_home()
    var settings: Control = main.home_settings_menu
    var menu: Control = main.command_menu
    assert(settings.visible and not main.home_menu.visible)
    assert(not menu.visible) # In-battle command menu stays isolated.
    assert(settings.category_buttons.size() == 5)
    assert(settings.setting_buttons.size() == 4)
    assert(settings.category_buttons[4].text == "SONIDO")
    _check_sound_settings(settings,main.board,state_before)
    assert(not settings.content_rail.vertical)
    var view: Button = settings.setting_buttons["isometric"]
    var saver: Button = settings.setting_buttons["battery_saver"]
    var map: Button = settings.setting_buttons["minimap_enabled"]
    assert(view.custom_minimum_size.y >= 44)
    assert(saver.custom_minimum_size.y >= 44)
    assert(map.custom_minimum_size.y >= 44)
    assert(settings.setting_buttons["ai_detailed"].custom_minimum_size.y >= 44)

    # The original saved display handlers still own each real preference.
    var iso_at_start: bool = main.board.iso_enabled
    var battery_at_start: bool = main.board.battery_saver
    var mini_at_start: bool = main._minimap_preference
    view.pressed.emit()
    assert(main.board.iso_enabled != iso_at_start)
    assert(view.text.contains("ISOMÉTRICA" if main.board.iso_enabled else "CLÁSICA"))
    saver.pressed.emit()
    assert(main.board.battery_saver != battery_at_start)
    map.pressed.emit()
    assert(main._minimap_preference != mini_at_start)
    assert(main.board.state == state_before)
    # Restore actual values; opening/closing the menu never changes a battle.
    view.pressed.emit()
    saver.pressed.emit()
    map.pressed.emit()
    assert(main.board.iso_enabled == iso_at_start)
    assert(main.board.battery_saver == battery_at_start)
    assert(main._minimap_preference == mini_at_start)
    settings.close_requested.emit()
    assert(main.home_menu.visible and not settings.visible)

    main.home_menu.hide()
    main._open_command_menu()
    assert(menu.tabs.current_tab == 0)
    assert(menu.battle_columns != null)
    assert(not menu.battle_columns.vertical)
    assert(menu.battle_columns.get_child_count() == 2)
    assert(menu.battle_body.get_child_count() == 1)
    var portraits: Control = menu.battle_columns.find_child("ComandantesDelCentroDeMando",true,false)
    assert(portraits != null and portraits.portraits.size() == 2)
    assert(portraits.portraits[0].texture != null)
    assert(portraits.portraits[1].texture != null)
    assert(menu.command_buttons.size() == 7)
    assert(menu.command_buttons["surrender"].disabled)
    assert(menu.command_buttons["surrender"].pressed.get_connections().is_empty())
    assert(menu.command_buttons["resume"].custom_minimum_size.y >= 44)
    assert(menu.command_map != null and menu.command_map.board == main.board)
    assert(menu.command_map.mouse_filter == Control.MOUSE_FILTER_IGNORE)
    assert(menu.command_overview_title.text.contains("Alianza Norte"))
    assert(not menu.command_overview_title.text.contains("ALBION"))
    assert(menu.operational_values["allies"] != null)
    assert(menu.operational_values["contacts"] != null)

    # Short Android horizontal screens use 2x3 commands and a real fog-safe
    # tactical map. Opening/closing/tapping tabs does not issue a turn.
    menu.reflow_for_size(Vector2(915,412))
    assert(menu.command_compact)
    assert(menu.command_grid.columns == 2)
    assert(menu.command_buttons["exit"].custom_minimum_size.y >= 44)
    assert(not menu.command_commander_strip.visible)
    menu.reflow_for_size(Vector2(780,360))
    assert(menu.command_compact and menu.command_grid.columns == 2)
    menu.reflow_for_size(Vector2(1600,900))
    assert(not menu.command_compact and menu.command_grid.columns == 1)
    assert(menu.command_commander_strip.visible)
    menu.command_buttons["units"].pressed.emit()
    assert(menu.tabs.current_tab == 1)
    assert(menu.army_filter_picker.item_count == 3)
    assert(menu.army_row_nodes.size() == menu.army_roster_units.size())
    assert(menu.army_stats_grid != null)
    assert(menu.army_stat_cells.size() == 6)
    menu._set_army_filter(1)
    for soldier in menu.army_roster_units:
        var uid: String = str(soldier.get("id",""))
        assert(menu.army_row_nodes[uid].visible ==
            not bool(soldier.get("acted",true)))
    menu._set_army_filter(2)
    for soldier in menu.army_roster_units:
        var uid: String = str(soldier.get("id",""))
        var damaged_or_alert: bool = (
            int(soldier.get("hp",0)) <= 5 or
            not Logistics.alert(soldier).is_empty())
        assert(menu.army_row_nodes[uid].visible == damaged_or_alert)
    menu._set_army_filter(0)
    for uid in menu.army_row_nodes:
        assert(menu.army_row_nodes[uid].visible)
    menu.reflow_for_size(Vector2(780,360))
    assert(menu.army_stats_grid.columns == 1)
    assert(menu.army_filter_picker.custom_minimum_size.y >= 44)
    menu.reflow_for_size(Vector2(1600,900))
    assert(menu.army_stats_grid.columns == 2)
    assert(main.board.state == state_before)
    menu.command_buttons["settings"].pressed.emit()
    assert(menu.tabs.current_tab == 3)
    var speed_at_start: bool = main.board.ai_detailed
    assert(menu.settings_buttons.has("ai_speed"))
    menu.settings_buttons["ai_speed"].pressed.emit()
    assert(main.board.ai_detailed != speed_at_start)
    assert(Prefs.load_config(false)["ai_detailed"] == main.board.ai_detailed)
    menu.settings_buttons["ai_speed"].pressed.emit()
    assert(main.board.ai_detailed == speed_at_start)
    assert(main.board.state == state_before)
    menu.tabs.current_tab = 0
    menu.command_buttons["exit"].pressed.emit()
    assert(menu.command_confirm_exit.visible)
    assert(main.board.state == state_before)
    menu.command_confirm_exit.hide()
    assert(main.board.state == state_before)
    await _check_exit_dialog_identity(main,menu)

    # Radar V12 reads the authorized, fog-safe view model and keeps the same
    # tactical actions. Compact phone navigation never commits board orders.
    main._open_objectives_radar()
    var radar: Control = main.objectives_panel
    assert(radar.visible and not menu.visible)
    assert(radar.faction_mark.texture is AtlasTexture)
    assert(radar.tabs.get_tab_count() == 3)
    assert(radar.metric_labels.size() == 3)
    assert(radar.mission_label.text == str(radar._data.get("objective","")))
    assert(radar.metric_labels["cities"].text.contains(
        str(radar._data.get("owned_cities",0))))
    assert(radar.metric_labels["bases"].text.contains(
        str(radar._data.get("owned_bases",0))))
    assert(radar.metric_labels["alerts"].text.contains(
        str(radar._priorities.get("total",0))))
    radar.reflow_for_size(Vector2(915,412))
    assert(radar.radar_compact)
    assert(radar.close_button.custom_minimum_size.y >= 44)
    assert(not radar.summary_label.visible)
    radar.reflow_for_size(Vector2(780,360))
    assert(radar.radar_compact)
    assert(radar.close_button.custom_minimum_size.y >= 44)
    radar.reflow_for_size(Vector2(1600,900))
    assert(not radar.radar_compact)
    assert(radar.summary_label.visible)
    radar.open_alerts_with_state(state_before,0,false)
    assert(radar.tabs.current_tab == 2)
    assert(main.board.state == state_before)
    radar.close_requested.emit()
    assert(not radar.visible)
    assert(main.board.state == state_before)

    var terminal: Dictionary = state_before.duplicate(true)
    terminal["winner"] = 0
    assert(bool(ResultsData.report(terminal).get("valid",false)))
    var panel: Control = main.results_panel
    panel.open_for(terminal,0)
    assert(panel.visible)
    assert(panel.result_columns != null)
    assert(panel.result_columns.get_child_count() == 2)
    assert(not panel.result_columns.vertical)
    # The compact layout groups heading, metrics and explanatory text
    # inside one scrollable content node. Verify the actual scroll contract,
    # rather than requiring the obsolete direct-child hierarchy.
    assert(panel.stats_scroll.is_ancestor_of(panel.stats_column))
    assert(panel.stats_column.get_parent() == panel._scroll_content)
    assert(panel._scroll_content.get_parent() == panel.stats_scroll)
    assert(panel.stats_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED)
    assert(not panel.stats_scroll.is_ancestor_of(panel.action_buttons))
    assert(panel.title_label.text.contains("VICTORIA"))
    assert(panel.commander_matchup.portraits.size() == 2)
    assert(panel.stats_column.get_child_count() >= 3)
    assert(main.board.state == state_before)
    panel.hide()

    # Verify a horizontal phone viewport never stacks battle or result cards.
    root.size = Vector2i(960,540)
    await process_frame
    panel._reflow()
    assert(not panel.result_columns.vertical)
    assert(not menu.battle_columns.vertical)

    if had_settings:
        var old_file := FileAccess.open(pref_path,FileAccess.WRITE)
        assert(old_file != null)
        old_file.store_buffer(saved_settings)
        old_file.close()
    elif FileAccess.file_exists(pref_path):
        assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(pref_path)) == OK)

    main.queue_free()
    print("PASS landscape dashboards: battle commands, live settings toggles, horizontal truth-only results and unchanged battle")
    quit(0)

# The new fifth tab must not remove any of the four original preferences.
# Change each real slider independently, verify bus/config state, then restore
# the previous runtime values and exact on-disk profile.
func _check_sound_settings(settings: Control, board: Control, baseline: Dictionary) -> void:
    var path: String=SfxMixer.PATH
    var had_file: bool=FileAccess.file_exists(path)
    var original_bytes: PackedByteArray=FileAccess.get_file_as_bytes(path) if had_file else PackedByteArray()
    var effects: int=SfxMixer.level("effects")
    var ambience: int=SfxMixer.level("ambience")
    assert(not settings.sound_panel.visible)
    settings.category_buttons[4].pressed.emit()
    assert(settings.category_index==4 and settings.sound_panel.visible)
    assert(settings.sound_levels.size()==2)
    for key in settings.setting_buttons:
        assert(not settings.setting_buttons[key].visible)
    var fx: HSlider=settings.sound_levels["effects"]
    var env: HSlider=settings.sound_levels["ambience"]
    assert(fx.is_visible_in_tree() and env.is_visible_in_tree())
    assert(fx.custom_minimum_size.y>=44 and env.custom_minimum_size.y>=44)
    assert(fx.min_value==0 and fx.max_value==100 and env.min_value==0 and env.max_value==100)
    var next_fx: int=35 if effects!=35 else 45
    fx.value=next_fx
    assert(SfxMixer.level("effects")==next_fx and SfxMixer.level("ambience")==ambience)
    assert(SfxMixer.load_config()["effects"]==next_fx)
    var next_env: int=0 if ambience!=0 else 50
    env.value=next_env
    assert(SfxMixer.level("effects")==next_fx and SfxMixer.level("ambience")==next_env)
    assert(SfxMixer.load_config()=={"effects":next_fx,"ambience":next_env})
    assert(AudioServer.is_bus_mute(AudioServer.get_bus_index(SfxMixer.AMBIENCE))==(next_env==0))
    assert(board.state==baseline)
    # Compact labels remain readable after clicking a category (the theme
    # helper used to reset the font size). Keep 44px minimum touch heights.
    settings.reflow_for_size(Vector2(560,280))
    settings.category_buttons[0].pressed.emit()
    settings.category_buttons[4].pressed.emit()
    assert(settings.category_buttons[1].text=="REND.")
    assert(settings.category_buttons[1].tooltip_text=="RENDIMIENTO")
    assert(settings.category_buttons[4].text=="SONIDO")
    for button in settings.category_buttons:
        assert(button.get_theme_font_size("font_size")==12)
        assert(button.custom_minimum_size.y>=44)
    var persisted: PackedByteArray=FileAccess.get_file_as_bytes(path)
    var blocked: String=ProjectSettings.globalize_path(path+".tmp")
    assert(DirAccess.make_dir_absolute(blocked)==OK)
    var failed_value: int=55 if next_fx!=55 else 60
    fx.value=failed_value
    # SfxMixerV1 commits storage before touching the live buses. The UI
    # must restore the slider and preserve both channels if that write fails.
    assert(SfxMixer.level("effects")==next_fx and SfxMixer.level("ambience")==next_env)
    assert(int(fx.value)==next_fx and int(env.value)==next_env)
    assert(settings.sound_save_notice.is_visible_in_tree())
    assert(FileAccess.get_file_as_bytes(path)==persisted)
    assert(SfxMixer.load_config()=={"effects":next_fx,"ambience":next_env})
    assert(board.state==baseline)
    assert(DirAccess.remove_absolute(blocked)==OK)
    # Retry the attempted value, not the unchanged slider value (which
    # would correctly emit no signal).
    fx.value=failed_value
    assert(not settings.sound_save_notice.visible)
    assert(SfxMixer.level("effects")==failed_value and SfxMixer.level("ambience")==next_env)
    assert(SfxMixer.load_config()=={"effects":failed_value,"ambience":next_env})
    assert(board.state==baseline)
    settings.reflow_for_size(Vector2(1600,900))
    assert(settings.category_buttons[1].text=="RENDIMIENTO")
    assert(SfxMixer.set_level("effects",effects))
    assert(SfxMixer.set_level("ambience",ambience))
    if had_file:
        var saved:=FileAccess.open(path,FileAccess.WRITE)
        assert(saved!=null)
        saved.store_buffer(original_bytes)
        saved.close()
    elif FileAccess.file_exists(path):
        assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path))==OK)
    settings.category_buttons[0].pressed.emit()
    assert(not settings.sound_panel.visible and settings.setting_buttons["isometric"].visible)
    assert(board.state==baseline)

# Exercise actual native buttons and stale callbacks without leaving a
# match until a fresh confirmation is issued for its current state.
func _check_exit_dialog_identity(main:Control,menu:Control)->void:
    var board:Control=main.board
    var original:Dictionary=board.state
    var snapshot:Dictionary=original.duplicate(true)
    var signals:Array=[]
    var listener:Callable=func(): signals.append(true)
    menu.home_requested.connect(listener)
    for mode in ["hidden","cancel","replacement","mutation","reopen","menu_hidden","tab","tab_roundtrip","refresh"]:
        board.state=original.duplicate(true)
        menu.open_for(board,"Batalla")
        menu.command_buttons["exit"].pressed.emit()
        assert(menu.command_confirm_exit.visible and not menu._exit_quote.is_empty())
        if mode=="hidden":
            menu.command_confirm_exit.hide()
        elif mode=="cancel":
            menu.command_confirm_exit.get_cancel_button().pressed.emit()
            await process_frame
        elif mode=="replacement":
            board.state=board.state.duplicate(true)
        elif mode=="mutation":
            board.state["units"][0]["hp"]-=1
        elif mode=="reopen":
            menu.open_for(board,"Batalla")
        elif mode=="menu_hidden":
            menu.hide()
        elif mode=="tab" or mode=="tab_roundtrip":
            menu.tabs.current_tab=1
            assert(menu._exit_quote.is_empty() and not menu.command_confirm_exit.visible)
            if mode=="tab_roundtrip":
                menu.tabs.current_tab=0
        else:
            menu.refresh()
            assert(menu._exit_quote.is_empty() and not menu.command_confirm_exit.visible)
        var exact:Dictionary=board.state
        var before:Dictionary=exact.duplicate(true)
        menu.command_confirm_exit.confirmed.emit()
        assert(signals.is_empty() and not main.home_menu.visible)
        assert(menu._exit_quote.is_empty() and not menu.command_confirm_exit.visible)
        assert(is_same(board.state,exact) and board.state==before)
    board.state=original
    menu.open_for(board,"Batalla")
    menu.command_buttons["exit"].pressed.emit()
    menu.command_confirm_exit.get_ok_button().pressed.emit()
    assert(signals==[true] and main.home_menu.visible and not menu.visible)
    assert(not menu.command_confirm_exit.visible and menu._exit_quote.is_empty())
    menu.command_confirm_exit.confirmed.emit()
    assert(signals==[true] and is_same(board.state,original) and board.state==snapshot)
    menu.home_requested.disconnect(listener)
    main.home_menu.hide()
    menu.open_for(board,"Batalla")
    print("PASS command exit identity: nine stale confirmations denied, native OK and replay isolation")

func _assert_field_parity(state: Dictionary, side: int, facts: Dictionary) -> void:
    var text: String = Report.field_summary(state,side)
    assert(text.begins_with(("%s: unidades %d | mover %d | atacar %d | HP %d" %
        ["AZUL" if side == 0 else "ROJO",facts["allies"],facts["move_ready"],facts["attack_ready"],facts["hp"]])))
    if facts["fog"]:
        assert(text.contains("Contactos enemigos visibles: %d" % facts["contacts"]))
    else:
        assert(text.contains("%s: %d unidades activas" % ["ROJO" if side == 0 else "AZUL",facts["contacts"]]))

func _check_public_battle_facts() -> void:
    var rows: int = 0
    var flags: int = 0
    var resources: int = 0
    var phases: int = 0
    for side in [0,1]:
        for fog in [false,true]:
            var own: Dictionary = Roles.make_unit("A",side,Vector2i(1,1),"tank")
            own["vision"] = 1
            own["hp"] = 10 # Explicit test fixture, independent of the tank profile maximum.
            var base: Dictionary = Session.start([own,Roles.make_unit("X",1-side,Vector2i(8,5),"line")],Scenarios.terrain(0),side,fog)
            base["units"][0]["ammo"] = 3
            base["units"][0]["fuel"] = 3
            var canonical: Dictionary = Report.operational_snapshot(base,side)
            assert(canonical["allies"] == 1 and canonical["hp"] == 10 and canonical["contacts"] == (0 if fog else 1), "Public facts %s/%s: %s" % [side,fog,canonical])
            assert(canonical["move_ready"] == 1 and canonical["attack_ready"] == 1)
            _assert_field_parity(base,side,canonical)
            for field in ["id","faction","hp","pos"]:
                var values: Array = {"id":[null,"",3,false,{},[]],
                    "faction":[null,str(side),float(side),bool(side),-1,{}],
                    "hp":[null,"10",10.0,true,0,{}],
                    "pos":[null,"1,1",Vector2(1,1),Vector2i(-1,1),Vector2i(99,1),{}]}[field]
                for value in values:
                    var state: Dictionary = base.duplicate(true)
                    state["units"][0][field] = value
                    var frozen: Dictionary = state.duplicate(true)
                    var actual: Dictionary = Report.operational_snapshot(state,side)
                    assert(actual["allies"] == 0 and actual["hp"] == 0 and actual["move_ready"] == 0 and actual["attack_ready"] == 0)
                    _assert_field_parity(state,side,actual)
                    assert(state == frozen)
                    rows += 1
            for field in ["moved","acted"]:
                for index in range(7):
                    var state: Dictionary = base.duplicate(true)
                    if index == 6:
                        state["units"][0].erase(field)
                    else:
                        state["units"][0][field] = [null,"false",0,0.0,{},[]][index]
                    var actual: Dictionary = Report.operational_snapshot(state,side)
                    if field == "moved" and index == 6:
                        assert(actual == canonical)
                    else:
                        assert(actual["allies"] == 1 and actual["hp"] == 10 and actual["move_ready"] == 0 and actual["attack_ready"] == 0)
                    _assert_field_parity(state,side,actual)
                    flags += 1
            for field in ["ammo","fuel","move_points"]:
                for value in [0,-1,"3",3.0,true,null]:
                    var state: Dictionary = base.duplicate(true)
                    state["units"][0][field] = value
                    var actual: Dictionary = Report.operational_snapshot(state,side)
                    assert(actual["allies"] == 1 and actual["hp"] == 10)
                    assert(actual["attack_ready"] == (0 if field == "ammo" else 1))
                    assert(actual["move_ready"] == (1 if field == "ammo" else 0))
                    _assert_field_parity(state,side,actual)
                    resources += 1
            for mode in range(6):
                var state: Dictionary = base.duplicate(true)
                match mode:
                    0: state["faction"] = 1-side
                    1: state["faction"] = str(side)
                    2: state["winner"] = 0
                    3: state["winner"] = "-1"
                    4: state.erase("winner")
                    5: state["opening"] = {}
                var actual: Dictionary = Report.operational_snapshot(state,side)
                assert(actual["allies"] == 1 and actual["hp"] == 10 and actual["move_ready"] == 0 and actual["attack_ready"] == 0)
                _assert_field_parity(state,side,actual)
                phases += 1
            assert(Report.operational_snapshot(base,side) == canonical)
    assert(rows == 96 and flags == 56 and resources == 72 and phases == 24)
    print("PASS battlefield public facts: 96 malformed rows, 56 action flags, 72 supply cases, 24 denied phases, exact field/dashboard parity")
