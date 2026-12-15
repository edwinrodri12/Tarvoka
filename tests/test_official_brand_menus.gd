extends SceneTree

const Scenarios = preload("res://scripts/core/Scenarios.gd")
const SaveStore = preload("res://scripts/core/SaveStore.gd")
const SavedUI = preload("res://scripts/ui/SavedMatchesMenu.gd")
const CreditsUI = preload("res://scripts/ui/CreditsHomeScreen.gd")
const LocalProfile = preload("res://tests/qa_isolated_user_data.gd")
const ExternalProfile = preload("res://tests/helpers/ExternalQaProfile.gd")
const PROFILE_SLOTS := [
    SavedUI.AUTO_PATH, SavedUI.MANUAL_PATH,
    "user://tarvoka_display_preferences_v1.cfg"
]

func _initialize() -> void:
    call_deferred("_run")

func _compact_credits_fit() -> bool:
    var viewport := SubViewport.new()
    root.add_child(viewport)
    var credits := CreditsUI.new()
    viewport.add_child(credits)
    credits.open_for()
    for dimensions in [Vector2i(1280,720), Vector2i(780,360), Vector2i(915,412), Vector2i(1280,720)]:
        viewport.size = dimensions
        for frame in range(5):
            await process_frame
        var bounds := Rect2(Vector2.ZERO, Vector2(dimensions))
        var controls: Array = [credits.back_button, credits.done_button]
        controls.append_array(credits.category_buttons)
        controls.append_array(credits.crest_buttons)
        for button: Button in controls:
            if not button.is_visible_in_tree() or not bounds.encloses(button.get_global_rect()):
                push_error("Credits control outside viewport %s: %s %s" % [
                    dimensions, button.text if not button.text.is_empty() else button.name,
                    button.get_global_rect()])
                viewport.queue_free()
                return false
    viewport.queue_free()
    return true

func _system_back_contract(screen: Control) -> bool:
    # Exercise the same native notification and deferred routing on an
    # isolated headless scene, without needing an Android input device.
    var previous_quit := quit_on_go_back
    screen._acquire_system_back()
    if quit_on_go_back:
        return false
    screen._show_home_menu()
    var state_before: Dictionary = screen.board.state.duplicate(true)
    var saved_before := {}
    for path in [SavedUI.AUTO_PATH,SavedUI.MANUAL_PATH,SavedUI.AUTO_PATH+".bak",SavedUI.MANUAL_PATH+".bak"]:
        saved_before[path] = {"exists":FileAccess.file_exists(path),
            "bytes":FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()}
    if not saved_before[SavedUI.AUTO_PATH]["exists"] or not saved_before[SavedUI.MANUAL_PATH]["exists"]:
        return false
    var home = screen.home_menu

    home.primary_buttons["Ajustes"].pressed.emit()
    screen.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
    screen.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
    for frame in range(3):
        if not screen._system_back_queued:
            break
        await process_frame
    if screen._system_back_queued or not home.visible or screen.home_settings_menu.visible or home.is_exit_confirmation_open():
        return false

    home.primary_buttons["Partidas guardadas"].pressed.emit()
    var slots = screen.saved_matches_menu
    slots.slot_buttons["manual"].pressed.emit()
    screen._route_system_back()
    if not slots.visible or slots.confirmation_panel.visible:
        return false
    screen._route_system_back()
    if not home.visible or slots.visible:
        return false

    screen._prepare_skirmish()
    screen._open_faction_selection()
    screen._route_system_back()
    if not screen.skirmish_setup.visible or screen.faction_selector.visible:
        return false
    # An already-open new-game confirmation takes priority over setup.
    # Showing the existing Window does not run the new-game action.
    screen._pending_visual_factions = {"back_contract":true}
    screen.new_game_dialog.show()
    screen._route_system_back()
    if screen.new_game_dialog.visible or not screen._pending_visual_factions.is_empty() or not screen.skirmish_setup.visible:
        return false
    screen._route_system_back()
    if not home.visible:
        return false

    home.primary_buttons["Modo historia"].pressed.emit()
    # Android Back closes the prologue before leaving the story menu.
    # Closing it must not deploy a chapter or modify the live battle.
    screen.story_chapter_menu.open_prologue()
    if not screen.story_chapter_menu.prologue_is_open():
        return false
    screen._route_system_back()
    if screen.story_chapter_menu.prologue_is_open() or not screen.story_chapter_menu.visible or home.visible:
        return false
    if screen.board.state!=state_before:
        return false
    screen.story_chapter_menu._launch_selected()
    var briefing = screen.story_chapter_menu._mission_briefing
    if not briefing.visible:
        return false
    screen._route_system_back()
    if briefing.visible or not screen.story_chapter_menu.visible:
        return false
    screen._route_system_back()
    if not home.visible:
        return false

    home.primary_buttons["Créditos"].pressed.emit()
    screen._route_system_back()
    if not home.visible or screen.home_credits_menu.visible:
        return false
    home.primary_buttons["Arsenal"].pressed.emit()
    screen._route_system_back()
    if not home.visible or screen.unit_art_gallery.visible:
        return false

    # Back at Home must open the existing confirmation, then cancel it.
    screen._route_system_back()
    if not home.is_exit_confirmation_open():
        return false
    screen._route_system_back()
    if home.is_exit_confirmation_open() or not home.visible:
        return false

    screen._continue_from_home()
    screen.board.cancel_selection()
    screen._route_system_back()
    if not screen.command_menu.visible:
        return false
    var menu: Control=screen.command_menu
    menu.tabs.current_tab=0
    menu._request_exit()
    if not menu.command_confirm_exit.visible or menu._exit_quote.is_empty():
        return false
    screen._route_system_back()
    if menu.command_confirm_exit.visible or not menu._exit_quote.is_empty() or not menu.visible:
        return false
    menu.command_confirm_exit.confirmed.emit()
    if not menu.visible or home.visible or screen.board.state!=state_before:
        return false
    screen._route_system_back()
    if screen.command_menu.visible or not screen.main_layout.visible:
        return false
    screen._open_objectives_radar()
    screen._route_system_back()
    if screen.objectives_panel.visible or screen.objectives_scrim.visible:
        return false
    # A UI-only prepared order is deliberately not a valid committed
    # movement; Back must discard it, never enter the confirm path.
    screen.board.pending_order = {"kind":"move","unit_id":"back-contract","cell":Vector2i(0,0),"target_id":""}
    screen._route_system_back()
    if not screen.board.pending_order.is_empty():
        return false

    screen._release_system_back()
    if quit_on_go_back != previous_quit or screen.board.state != state_before:
        return false
    for path in saved_before:
        var existed: bool = FileAccess.file_exists(path)
        if existed != saved_before[path]["exists"]:
            return false
        if existed and FileAccess.get_file_as_bytes(path) != saved_before[path]["bytes"]:
            return false
    # Preserve a caller's pre-existing disabled policy as well.
    quit_on_go_back = false
    screen._acquire_system_back()
    screen._release_system_back()
    if quit_on_go_back:
        return false
    quit_on_go_back = previous_quit
    screen._show_home_menu()
    print("PASS Android Back routing: one deferred navigation, cancel-only modals, unchanged battle and save bytes")
    return true

func _run() -> void:
    # Historical direct headless runs remain supported, but cannot read
    # the real player's saved games. GL must be isolated before startup.
    var external: bool = not OS.get_environment("TARVOKA_QA_PROFILE").is_empty()
    var isolated: bool = false
    if external:
        isolated = ExternalProfile.begin(PROFILE_SLOTS)
    elif DisplayServer.get_name() == "headless":
        isolated = LocalProfile.begin("official_brand_menus")
    if not isolated:
        push_error("Official menu QA requires an isolated profile; use tools/run_isolated_godot_qa.py")
        quit(1)
        return
    if not await _compact_credits_fit():
        quit(1)
        return
    await process_frame
    var screen: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(screen)
    await process_frame
    var home = screen.home_menu
    # Approved commercial home adds Online, Créditos and Salir beyond the old 7-key registry.
    assert(home != null and home.primary_buttons.size() >= 8)
    assert(home.primary_buttons.has("Online"))
    assert(home.primary_buttons["Online"].disabled)
    assert(home.primary_buttons.has("Créditos"))
    assert(home.primary_buttons.has("Salir"))
    assert(home.showcase_emblems.size() == 8)
    for shield in home.showcase_emblems:
        assert(shield.texture != null)
    assert(home.primary_buttons.has("Partidas guardadas"))
    assert(home.primary_buttons["Multijugador"].disabled)
    assert(home.hero != null and home.action_card != null)
    assert(home._brand_image.texture != null)
    # Verify the exact imported resource used by an exported game, not
    # raw source bytes which may not exist inside an Android PCK.
    if ResourceLoader.exists(home.OFFICIAL_ICON_HD):
        var imported := ResourceLoader.load(home.OFFICIAL_ICON_HD) as Texture2D
        assert(imported != null and is_same(home._brand_image.texture,imported))
        assert(imported.get_width() == 512 and imported.get_height() == 512)
    var reference: Texture2D = home.get_script()._load_brand_texture(home.OFFICIAL_ICON)
    assert(reference != null and reference.get_width() == 64 and reference.get_height() == 64)
    assert(home.get_script()._load_brand_texture("res://assets/branding/nonexistent_test_asset.png") == null)
    print("PASS home branding: imported HD texture identity, 64px fallback and missing-resource denial")

    var board_mode: int = screen.board.process_mode
    var board_processing: bool = screen.board.is_processing()
    screen._show_home_menu()
    assert(home.visible)
    assert(not screen.main_layout.visible and not screen.board.is_visible_in_tree())
    var baseline: Dictionary = screen.board.state.duplicate(true)
    assert(screen.board.process_mode == board_mode and screen.board.is_processing() == board_processing)

    # Landscape navigation uses the same real save and battle controls.
    home._reflow()
    home.primary_buttons["Partidas guardadas"].pressed.emit()
    var slots = screen.saved_matches_menu
    assert(not home.visible and slots.visible)
    assert(not screen.main_layout.visible)
    assert(slots.slot_buttons.size() == 2)
    assert(screen.board.state == baseline)
    slots.back_requested.emit()
    assert(home.visible and not slots.visible)
    assert(not screen.main_layout.visible)

    screen._prepare_skirmish()
    var setup = screen.skirmish_setup
    assert(setup.visible and not home.visible)
    assert(not screen.main_layout.visible)
    assert(setup.map_preview != null)
    assert(setup.map_scroll.follow_focus and setup.rules_scroll.follow_focus)
    setup.apply_preset(2)
    assert(setup.active_preset == 2)
    assert(setup.faction_crests.size() == 2)
    assert(setup.faction_crests[0].texture is AtlasTexture)
    assert(setup.faction_crests[1].texture is AtlasTexture)
    assert(setup.map_preview.preview_map == Scenarios.seeded_terrain(
        int(setup.seed_picker.value),Vector2i(24,18)))
    setup.scenario_picker.select(1)
    setup.size_picker.select(0)
    setup._changed(true)
    assert(setup.active_preset == -1)
    assert(setup.map_preview.preview_map == Scenarios.terrain(1))
    var old_tiles: Array = setup.map_preview.preview_map.duplicate(true)
    setup.scenario_picker.select(Scenarios.RANDOM_SCENARIO_ID)
    setup.seed_picker.value = 77137
    setup._changed()
    assert(setup.map_preview.preview_map == Scenarios.seeded_terrain(77137))
    assert(setup.map_preview.preview_map != old_tiles)
    assert(screen.board.state == baseline)
    screen._open_faction_selection()
    assert(screen.faction_selector.visible and not screen.main_layout.visible)
    screen._cancel_faction_selection()
    assert(setup.visible and not screen.main_layout.visible)

    # User-readable save slots only enable after a real, validated file
    # is written. Requesting the list cannot load or erase the battle.
    assert(SaveStore.save(baseline,SavedUI.AUTO_PATH))
    assert(SaveStore.save(baseline,SavedUI.MANUAL_PATH))
    screen._show_home_menu()
    home.primary_buttons["Partidas guardadas"].pressed.emit()
    assert(slots.slot_buttons["auto"].disabled == false)
    assert(slots.slot_buttons["manual"].disabled == false)
    assert(str(slots.slot_summaries["auto"].text).contains("Batalla"))
    assert(screen.board.state == baseline)
    slots.slot_buttons["manual"].pressed.emit()
    assert(slots.visible and slots.confirmation_panel.visible)
    assert(screen.board.state == baseline) # Preview alone never loads.
    slots.cancel_load_button.pressed.emit()
    assert(slots.visible and not slots.confirmation_panel.visible)
    assert(screen.board.state == baseline)
    slots.slot_buttons["manual"].pressed.emit()
    slots.confirm_load_button.pressed.emit()
    assert(not slots.visible and screen.board.state == baseline)
    assert(screen.main_layout.visible and screen.board.is_visible_in_tree())

    # A rejected arbitrary save path cannot reach disk through this UI.
    screen._show_home_menu()
    home.primary_buttons["Partidas guardadas"].pressed.emit()
    screen._load_saved_match("res://fake_save.json")
    assert(slots.visible and screen.board.state == baseline)
    slots.back_requested.emit()
    assert(home.visible)

    # Credits V9 is a real, read-only screen with all eight official crests.
    home.primary_buttons["Créditos"].pressed.emit()
    var credits: Control = screen.home_credits_menu
    assert(credits.visible and not home.visible)
    assert(not screen.main_layout.visible)
    assert(credits.category_buttons.size() == 4)
    assert(credits.crest_buttons.size() == 8)
    assert(credits.hero_mark.texture is AtlasTexture)
    credits._choose_faction(7)
    assert(credits.selected_tab == 1 and credits.selected_faction == 7)
    assert(credits.portrait_title.text == "ORDEN ÓNIX")
    credits._change_tab(3)
    assert(credits.fact_values[0].text == "POR CONFIRMAR")
    credits.reflow_for_size(Vector2(915,412))
    assert(credits.compact_landscape)
    assert(credits.category_buttons[0].custom_minimum_size.y >= 44)
    credits.reflow_for_size(Vector2(780,360))
    assert(credits.done_button.custom_minimum_size.y >= 44)
    credits.reflow_for_size(Vector2(1280,720))
    assert(not credits.compact_landscape)
    credits.done_button.pressed.emit()
    assert(home.visible and not credits.visible)
    assert(not screen.main_layout.visible)
    assert(screen.board.state == baseline)

    # Academy uses the existing settings overlay but opens its practice directly.
    home.primary_buttons["Academia"].pressed.emit()
    assert(screen.home_settings_menu.visible and not home.visible)
    assert(screen.home_settings_menu.category_index==2)
    assert(is_instance_valid(screen.home_settings_menu.practice.board))
    assert(screen.home_settings_menu.practice.board!=screen.board)
    assert(screen.board.state==baseline and not screen.main_layout.visible)
    screen._route_system_back()
    assert(home.visible and not screen.home_settings_menu.visible)
    assert(screen.home_settings_menu.practice.board==null and screen.board.state==baseline)

    # Settings/Arsenal opened from the title screen must return to Inicio,
    # not silently expose the battle behind the menu.
    home.primary_buttons["Ajustes"].pressed.emit()
    var preferences: Control = screen.home_settings_menu
    assert(preferences.visible and not home.visible)
    assert(not screen.main_layout.visible)
    assert(not screen.command_menu.visible)
    assert(preferences.setting_buttons.size() == 4)
    assert(preferences.category_buttons.size() == 5)
    preferences._change_category(4)
    assert(preferences.sound_panel.visible and preferences.sound_levels.size()==2)
    preferences._change_category(0)
    assert(preferences.setting_buttons["isometric"].visible)
    assert(preferences.setting_buttons["minimap_enabled"].visible)
    assert(not preferences.setting_buttons["battery_saver"].visible)
    assert(not preferences.setting_buttons["ai_detailed"].visible)
    preferences._change_category(1)
    assert(preferences.setting_buttons["battery_saver"].visible)
    assert(preferences.setting_buttons["ai_detailed"].visible)
    preferences._change_category(2)
    assert(not preferences.setting_buttons["battery_saver"].visible)
    assert(not preferences.setting_buttons["ai_detailed"].visible)
    preferences._change_category(0)
    preferences.reflow_for_size(Vector2(915,412))
    assert(preferences.compact_landscape)
    assert(not preferences.content_rail.vertical)
    assert(preferences.category_buttons[0].custom_minimum_size.y >= 44)
    assert(screen.board.state == baseline)
    preferences.reflow_for_size(Vector2(1280,720))
    assert(not preferences.compact_landscape)
    preferences.close_requested.emit()
    assert(home.visible and not preferences.visible)
    assert(not screen.main_layout.visible)
    assert(not screen.command_menu.visible)
    home.primary_buttons["Arsenal"].pressed.emit()
    assert(screen._gallery_from_home and not home.visible)
    # The new official full-screen landscape Arsenal is a themed
    # PanelContainer, not the retired AcceptDialog with a confirmed signal.
    assert(screen.unit_art_gallery.visible and not screen.main_layout.visible)
    screen.unit_art_gallery.close_requested.emit()
    assert(not screen.unit_art_gallery.visible)
    assert(home.visible and not screen._gallery_from_home)
    assert(not screen.main_layout.visible)
    screen._continue_from_home()
    assert(not home.visible)
    assert(screen.main_layout.visible and screen.board.is_visible_in_tree())
    assert(screen.board.process_mode == board_mode and screen.board.is_processing() == board_processing)
    screen._open_command_menu()
    assert(screen.main_layout.visible and screen.board.is_visible_in_tree())
    assert(not screen._command_from_home)
    screen.command_menu.close_requested.emit()
    assert(not screen.command_menu.visible and not home.visible)
    screen._show_home_menu()

    # Reproduce the mobile shortcut strip that used to cover Act II.
    screen._set_compact_hud(true)
    await process_frame
    assert(not screen.compact_tactical_shortcuts.is_visible_in_tree())
    # Story navigation shows approved chapters without replacing battle state.
    home.primary_buttons["Modo historia"].pressed.emit()
    assert(screen.story_chapter_menu.visible and not home.visible)
    assert(not screen.main_layout.visible)
    screen._layout_compact_tactical_shortcuts()
    assert(not screen.compact_tactical_shortcuts.is_visible_in_tree())
    assert(screen.story_chapter_menu._play.disabled == false)
    # A real pre-battle briefing is now required before a C01 scene change.
    screen.story_chapter_menu._launch_selected()
    var briefing: Control = screen.story_chapter_menu._mission_briefing
    assert(briefing != null and briefing.visible)
    assert(briefing._map._start["id"] == "C01")
    assert(briefing._voice.text.contains("ALIANZA NORTE"))
    assert(briefing._voice.text.contains("PACTO ESCARLATA"))
    assert(briefing._launch.custom_minimum_size.y >= 48)
    assert(not briefing.open_for(2))
    assert(screen.board.state == baseline)
    briefing._toggle_radio()
    assert(briefing._voice_panel.visible)
    assert(briefing._toggle_dialogue.get_index()<briefing._voice_panel.get_index())
    briefing._toggle_radio()
    assert(not briefing._voice_panel.visible)
    briefing.back_requested.emit()
    assert(not briefing.visible and screen.story_chapter_menu.visible)
    screen.story_chapter_menu._select_chapter(24)
    assert(screen.story_chapter_menu._play.disabled)
    screen.story_chapter_menu._select_chapter(1)
    assert(not screen.story_chapter_menu._play.disabled)
    screen.story_chapter_menu.back_requested.emit()
    assert(home.visible and not screen.story_chapter_menu.visible)
    assert(not screen.main_layout.visible)
    assert(screen.board.state == baseline)
    assert(screen.board.process_mode == board_mode and screen.board.is_processing() == board_processing)
    # Two visible opaque siblings must never reveal the board when just one
    # closes. Direct visibility transitions exercise the aggregate authority.
    slots.show()
    home.hide()
    assert(slots.visible and not screen.main_layout.visible)
    slots.hide()
    assert(screen.main_layout.visible and screen.board.is_visible_in_tree())
    screen._open_unit_art_gallery()
    assert(screen.unit_art_gallery.visible and not screen.main_layout.visible)
    screen.unit_art_gallery.close_requested.emit()
    assert(screen.main_layout.visible and not screen.unit_art_gallery.visible)
    screen._show_home_menu()
    assert(not screen.main_layout.visible)
    assert(screen.board.state == baseline)
    print("PASS opaque navigation visibility: eight full-screen menus suppress tactical layout, overlapping visibility and battle command routes preserved")

    # The campaign button stays wired, but tests do not switch the scene.
    assert(home.primary_buttons["Modo historia"].disabled == false)
    assert(home.primary_buttons["Escaramuza"].disabled == false)
    assert(home.primary_buttons["Continuar"].disabled == false)
    screen._continue_from_home()
    await process_frame
    screen._layout_compact_tactical_shortcuts()
    assert(screen.compact_tactical_shortcuts.is_visible_in_tree())
    # Draw order must suppress the four tactical buttons that were
    # visible over the command screen in Android archive 16652728937.
    # Unlike opaque navigation, retain the real battle and its process.
    var before_command: Dictionary = screen.board.state.duplicate(true)
    screen.immersive_battle_hud.menu_button.pressed.emit()
    assert(screen.command_menu.visible and screen.main_layout.visible)
    assert(screen.board.is_visible_in_tree() and screen.board.state == before_command)
    assert(screen.board.process_mode == board_mode and screen.board.is_processing() == board_processing)
    for tactical: Control in [screen.compact_tactical_shortcuts, screen.compact_compare_button,
            screen.compact_compare_panel, screen.building_info_panel, screen.unit_detail_panel]:
        assert(screen.command_menu.z_index > tactical.z_index)
    # Even an overlapping opaque sibling must retain foreground order.
    slots.show()
    assert(not screen.main_layout.visible and screen.command_menu.z_index == 0)
    slots.hide()
    assert(screen.main_layout.visible and screen.command_menu.z_index == screen.COMMAND_CENTER_DRAW_LAYER)
    screen.command_menu.objectives_requested.emit()
    assert(not screen.command_menu.visible and screen.objectives_panel.visible and screen.main_layout.visible)
    screen._close_objectives_radar()
    assert(screen.board.state == before_command)
    screen._layout_compact_tactical_shortcuts()
    assert(screen.compact_tactical_shortcuts.is_visible_in_tree())
    print("PASS command center layering: tactical controls behind command, battle state/process preserved")
    if not await _system_back_contract(screen):
        push_error("Android Back routing contract failed")
        quit(1)
        return
    screen.queue_free()
    await process_frame
    var cleaned: bool = ExternalProfile.finish() if external else LocalProfile.finish(PROFILE_SLOTS)
    if not cleaned:
        push_error("Official menu QA profile verification/cleanup failed")
        quit(1)
        return
    print("PASS official menus profile isolation: production slots confined to temporary player data")
    print("PASS official brand home and save selection: fictional planet icon, functional routes, live scenario preview and safe slots")
    quit(0)
