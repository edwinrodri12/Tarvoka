extends SceneTree

const Preferences = preload("res://scripts/ui/DisplayPreferences.gd")
const SfxMixer = preload("res://scripts/audio/SfxMixerV1.gd")

func _initialize() -> void:
    call_deferred("_run")

func _remove(path: String) -> void:
    if FileAccess.file_exists(path):
        assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK)

func _run() -> void:
    # Main uses the real user:// paths. Redirect this test process before
    # touching them, rather than removing settings or a player's autosave.
    var original_data_dir := OS.get_user_data_dir()
    ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
    ProjectSettings.set_setting("application/config/custom_user_dir_name",
        "tarvoka-test-display-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()])
    var test_data_dir := OS.get_user_data_dir()
    if test_data_dir == original_data_dir or DirAccess.make_dir_absolute(test_data_dir) != OK:
        push_error("Display preferences test requires a fresh, isolated user data directory")
        quit(1)
        return
    var local_path := "user://tarvoka_display_preferences_test.cfg"
    assert(Preferences.load_config(false,local_path) == {
        "isometric":false,"battery_saver":false,"minimap_enabled":true,"ai_detailed":false
    })
    assert(Preferences.load_config(true,local_path) == {
        "isometric":true,"battery_saver":false,"minimap_enabled":true,"ai_detailed":false
    })
    var stored := {"isometric":true,"battery_saver":true,"minimap_enabled":false,"ai_detailed":true}
    assert(Preferences.save_config(stored,local_path))
    assert(Preferences.load_config(false,local_path) == stored)
    assert(not Preferences.save_config({"isometric":1,"battery_saver":true,"minimap_enabled":false},local_path))
    assert(Preferences.load_config(false,local_path) == stored)
    # Old and tampered configs fall back safely; no unsafe arbitrary types.
    var invalid := ConfigFile.new()
    invalid.set_value("display","version",3)
    invalid.set_value("display","isometric",false)
    assert(invalid.save(local_path) == OK)
    assert(Preferences.load_config(true,local_path)["isometric"] == true)
    # A matching-looking string and a composite version used to bypass
    # validation or abort loading. CI must exercise both through ConfigFile.
    invalid.set_value("display","battery_saver",true)
    for malformed_version in [str(Preferences.VERSION), [Preferences.VERSION]]:
        invalid.set_value("display","version",malformed_version)
        assert(invalid.save(local_path) == OK)
        if Preferences.load_config(true,local_path) != Preferences.defaults(true):
            push_error("Malformed display preference version did not restore defaults: %s" % var_to_str(malformed_version))
            _remove(local_path)
            DirAccess.remove_absolute(test_data_dir)
            quit(1)
            return
    invalid.set_value("display","version",Preferences.VERSION)
    invalid.set_value("display","isometric","yes")
    assert(invalid.save(local_path) == OK)
    assert(Preferences.load_config(false,local_path)["isometric"] == false)
    _remove(local_path)

    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    var board = main.board
    board.autosave_enabled = false
    var before: Dictionary = board.state.duplicate(true)
    assert(not board.iso_enabled)
    assert(not board.battery_saver)
    assert(main._minimap_preference)
    assert(not main.battle_minimap.visible)
    main._set_compact_hud(true)
    assert(main.immersive_battle_hud.radar_panel.visible)
    main._toggle_isometric_view()
    assert(board.iso_enabled)
    assert(main.battle_minimap.visible) # Original behavior: iso shows minimap by default.
    main._toggle_minimap()
    assert(not main.battle_minimap.visible)
    assert(not main.minimap_caption.visible)
    assert(not main.immersive_battle_hud.radar_panel.visible)
    assert(main.immersive_battle_hud.camera_buttons.visible)
    assert(not main._minimap_preference)
    main._toggle_isometric_view()
    assert(not board.iso_enabled)
    assert(not main.battle_minimap.visible)
    assert(not main._minimap_preference) # Remember until next iso switch.
    assert(not main.immersive_battle_hud.radar_panel.visible)
    main._set_compact_hud(false)
    main._set_compact_hud(true)
    assert(not main.immersive_battle_hud.radar_panel.visible)
    main._toggle_isometric_view()
    assert(not main.battle_minimap.visible)
    main._toggle_minimap()
    assert(main.battle_minimap.visible)
    assert(main.immersive_battle_hud.radar_panel.visible)
    main._toggle_battery_saver()
    assert(board.battery_saver)
    assert(board.state == before) # No movement, credit changes or saved turn.
    var saved: Dictionary = Preferences.load_config(false)
    assert(saved == {"isometric":true,"battery_saver":true,"minimap_enabled":true,"ai_detailed":false})
    main._show_home_menu()
    main.home_menu.primary_buttons["Ajustes"].pressed.emit()
    var settings: Control = main.home_settings_menu
    assert(settings.visible and not main.home_menu.visible)
    assert(not main.command_menu.visible)
    assert(settings.setting_buttons.size() == 6 and not settings.setting_buttons.has("isometric"))
    assert(settings.category_buttons.size() == 5)
    settings.category_buttons[4].pressed.emit()
    assert(settings.sound_panel.visible and settings.sound_levels.size()==2)
    var original_display: PackedByteArray=FileAccess.get_file_as_bytes(Preferences.FILE_PATH)
    var fx: int=AudioServer.get_bus_index(SfxMixer.SFX)
    var env: int=AudioServer.get_bus_index(SfxMixer.AMBIENCE)
    var master_db: float=AudioServer.get_bus_volume_db(0)
    var master_mute: bool=AudioServer.is_bus_mute(0)
    assert(fx>0 and env>0 and fx!=env)
    settings.sound_levels["effects"].value=0
    settings.sound_levels["ambience"].value=35
    assert(AudioServer.is_bus_mute(fx) and not AudioServer.is_bus_mute(env))
    assert(is_equal_approx(AudioServer.get_bus_volume_db(env),linear_to_db(0.35)))
    assert(SfxMixer.load_config()=={"effects":0,"ambience":35})
    assert(settings.sound_labels["effects"].text=="EFECTOS · 0%")
    assert(settings.sound_labels["ambience"].text=="AMBIENTE · 35%")
    var persisted_audio: PackedByteArray=FileAccess.get_file_as_bytes(SfxMixer.PATH)
    var blocked: String=ProjectSettings.globalize_path(SfxMixer.PATH+".tmp")
    assert(DirAccess.make_dir_absolute(blocked)==OK)
    settings.sound_levels["effects"].value=45
    assert(settings.sound_save_notice.visible and AudioServer.is_bus_mute(fx))
    assert(settings.sound_save_notice.text.contains("volumen anterior"))
    assert(settings.sound_levels["effects"].value==0)
    assert(settings.sound_labels["effects"].text=="EFECTOS · 0%")
    assert(SfxMixer.level("effects")==0 and SfxMixer.load_config()=={"effects":0,"ambience":35})
    settings.sound_levels["ambience"].value=0
    assert(settings.sound_save_notice.visible and not AudioServer.is_bus_mute(env))
    assert(settings.sound_levels["ambience"].value==35)
    assert(settings.sound_labels["ambience"].text=="AMBIENTE · 35%")
    assert(is_equal_approx(AudioServer.get_bus_volume_db(env),linear_to_db(0.35)))
    assert(FileAccess.get_file_as_bytes(SfxMixer.PATH)==persisted_audio)
    assert(DirAccess.remove_absolute(blocked)==OK)
    settings.sound_levels["effects"].value=50
    assert(not settings.sound_save_notice.visible)
    assert(SfxMixer.load_config()=={"effects":50,"ambience":35})
    assert(is_equal_approx(AudioServer.get_bus_volume_db(fx),linear_to_db(0.5)))
    assert(is_equal_approx(AudioServer.get_bus_volume_db(0),master_db) and AudioServer.is_bus_mute(0)==master_mute)
    assert(FileAccess.get_file_as_bytes(Preferences.FILE_PATH)==original_display and board.state==before)
    persisted_audio=FileAccess.get_file_as_bytes(SfxMixer.PATH)
    settings.category_buttons[0].pressed.emit()
    settings.category_buttons[4].pressed.emit()
    assert(FileAccess.get_file_as_bytes(SfxMixer.PATH)==persisted_audio)
    settings.category_buttons[0].pressed.emit()
    # Replace only the isolated test profile's file by a directory to
    # exercise a real ConfigFile write error, even under a privileged runner.
    var display_path := ProjectSettings.globalize_path(Preferences.FILE_PATH)
    assert(DirAccess.rename_absolute(display_path,display_path+".saved")==OK)
    assert(DirAccess.make_dir_absolute(display_path)==OK)
    main._save_display_preferences()
    assert(settings.display_save_notice.visible and settings.footer_note.text.contains("NO SE PUDIERON"))
    settings._change_category(1)
    assert(settings.display_save_notice.visible)
    settings._change_category(0)
    assert(DirAccess.remove_absolute(display_path)==OK)
    assert(DirAccess.rename_absolute(display_path+".saved",display_path)==OK)
    main._save_display_preferences()
    assert(not settings.display_save_notice.visible)
    assert(settings.setting_buttons["ranges"].text.contains("VISIBLES"))
    settings.setting_buttons["ranges"].pressed.emit()
    assert(settings.setting_buttons["ranges"].text.contains("OCULTOS") and not main.BattleViewMode.ranges())
    settings.setting_buttons["ranges"].pressed.emit()
    assert(main.BattleViewMode.ranges() and board.iso_enabled)
    settings.setting_buttons["minimap_enabled"].pressed.emit()
    assert(not main._minimap_preference)
    settings.setting_buttons["minimap_enabled"].pressed.emit()
    assert(main._minimap_preference)
    settings._change_category(1)
    settings.setting_buttons["battery_saver"].pressed.emit()
    assert(not board.battery_saver)
    settings.setting_buttons["battery_saver"].pressed.emit()
    assert(board.battery_saver)
    assert(settings.setting_buttons["ai_detailed"].visible)
    settings.setting_buttons["ai_detailed"].pressed.emit()
    assert(board.ai_detailed and Preferences.load_config(false)["ai_detailed"])
    settings.setting_buttons["ai_detailed"].pressed.emit()
    assert(not board.ai_detailed and not Preferences.load_config(false)["ai_detailed"])
    settings._change_category(2)
    assert(not settings.setting_buttons["ranges"].visible)
    settings._change_category(3)
    assert(settings.detail_copy.text.contains("Online"))
    settings.reflow_for_size(Vector2(915,412))
    assert(settings.compact_landscape)
    assert(not settings.content_rail.vertical)
    assert(settings.category_buttons[0].custom_minimum_size.y >= 44)
    settings.reflow_for_size(Vector2(780,360))
    assert(settings.category_buttons[3].custom_minimum_size.y >= 44)
    settings.reflow_for_size(Vector2(1280,720))
    assert(not settings.compact_landscape)
    settings.close_requested.emit()
    assert(main.home_menu.visible and not settings.visible)
    assert(board.state == before)
    assert(Preferences.load_config(false) == saved)
    main.command_menu.open_for(board,"Ajustes")
    main.command_menu.refresh()
    assert(main.command_menu.minimap_enabled)
    # Settings now presents one structured two-column dashboard instead of
    # the retired long vertical button list. Verify real controls, not an old
    # implementation's direct child count.
    assert(main.command_menu.settings_columns != null)
    assert(main.command_menu.settings_columns.get_child_count() == 2)
    assert(not main.command_menu.settings_columns.vertical)
    assert(main.command_menu.settings_body.get_child_count() == 1)
    assert(main.command_menu.settings_buttons.size() == 6 and not main.command_menu.settings_buttons.has("view"))
    assert(main.command_menu.graphics_buttons.size() == 4)
    assert(main.command_menu.settings_buttons["ranges"].text == "Alcances en el mapa: visibles")
    assert(main.command_menu.settings_buttons["battery"].text == "Ahorro de batería: activado")
    assert(main.command_menu.settings_buttons["minimap"].text == "Minimapa: visible")
    assert(main.command_menu.settings_buttons["ai_speed"].text == "Turno enemigo: rápido")
    main.command_menu.settings_buttons["ai_speed"].pressed.emit()
    assert(main.command_menu.settings_buttons["ai_speed"].text == "Turno enemigo: detallado")
    main.command_menu.hide()
    assert(board.ai_detailed and board.state == before)
    main.queue_free()
    await process_frame

    var restored: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(restored)
    await process_frame
    restored.board.autosave_enabled = false
    assert(restored.board.iso_enabled)
    assert(restored.board.battery_saver)
    assert(restored.board.ai_detailed)
    assert(restored.battle_minimap.visible)
    assert(restored._minimap_preference)
    restored._toggle_minimap()
    assert(not restored.battle_minimap.visible)
    assert(not restored.immersive_battle_hud.radar_panel.visible)
    assert(not Preferences.load_config(false)["minimap_enabled"])
    restored._show_home_menu()
    restored.home_menu.primary_buttons["Ajustes"].pressed.emit()
    restored.home_settings_menu.category_buttons[4].pressed.emit()
    assert(restored.home_settings_menu.sound_levels["effects"].value==50)
    assert(restored.home_settings_menu.sound_levels["ambience"].value==35)
    assert(SfxMixer.load_config()=={"effects":50,"ambience":35})
    restored.home_settings_menu.close_requested.emit()
    restored.queue_free()
    await process_frame
    _remove(Preferences.FILE_PATH)
    _remove(SfxMixer.PATH)
    for suffix in ["", ".bak", ".tmp"]:
        _remove("user://tarvoka_autosave_v1.json" + suffix)
    _remove("user://tarvoka_battle_view_v1.cfg")
    if DirAccess.remove_absolute(test_data_dir) != OK:
        push_error("Display preferences test did not clean its isolated user data directory")
        quit(1)
        return
    print("PASS persistent audio preferences: real UI sliders, independent buses, failed save recovery and recreated Main")
    print("PASS persistent display preferences: validation, UI toggles, minimized map, restart and save isolation")
    quit(0)
