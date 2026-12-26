extends SceneTree

const Storage = preload("res://tests/qa_isolated_user_data.gd")

const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    if not Storage.begin("mobile_menu_polish"):
        push_error("mobile_menu_polish QA requires an isolated profile")
        quit(1)
        return
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    var snapshot: Dictionary = main.board.state.duplicate(true)

    # The home screen puts active game modes ahead of long explanatory copy.
    var home: Control = main.home_menu
    main._show_home_menu()
    assert(home.primary_buttons.size() >= 8)
    assert(home.primary_buttons.has("Online"))
    assert(not home.primary_buttons["Online"].disabled)
    var master_preview := Image.new()
    assert(master_preview.load(home.OFFICIAL_ICON_HD) == OK)
    assert(master_preview.get_width() == 512)
    assert(master_preview.get_height() == 512)
    assert(home._brand_image.texture.get_width() == 512)
    assert(home.showcase_emblems.size() == 8)
    for emblem in home.showcase_emblems:
        assert(emblem.texture != null)
        assert(emblem.texture is AtlasTexture)
    assert(home.primary_buttons["Continuar"].custom_minimum_size.y >= 44)
    assert(home.primary_buttons["Escaramuza"].custom_minimum_size.y >= 44)
    assert(not home.primary_buttons["Multijugador"].disabled)
    assert(home._hero_subtitle.text.contains("tierra, mar y aire"))
    assert(not home._menu_caption.text.contains("Partidas guardadas y modos"))

    # A setup card must show the approved commander images, not yesterday's
    # incorrect message that artwork was still awaiting import.
    home.primary_buttons["Escaramuza"].pressed.emit()
    var setup: Control = main.skirmish_setup
    assert(setup.visible and not home.visible)
    assert(setup.heading.text == "ESCARAMUZA")
    assert(setup.footer_faction_button.text == "ELEGIR FACCIONES")
    assert(setup.footer_faction_button.custom_minimum_size.y >= 48)
    assert(setup.faction_portraits.size() == 2)
    assert(setup.faction_crests.size() == 2)
    assert(setup.faction_crests[0].texture is AtlasTexture)
    assert(setup.faction_crests[1].texture is AtlasTexture)
    assert(setup.briefing_line.text.contains("RECONOCIMIENTO ACTIVO"))
    assert(setup.roster_picker.item_count == 2 and setup.options()["roster"] == setup.FULL_ARMY)
    assert(setup.building_toggles.size() == 5 and setup.building_toggles.values().all(func(toggle): return toggle.custom_minimum_size.y >= 48))
    assert(setup.scenario_picker.custom_minimum_size.y >= 48)
    assert(setup.faction_names.size() == 2)
    assert(setup.faction_portraits[0].texture != null)
    assert(setup.faction_portraits[1].texture != null)
    assert(setup.faction_names[0].text == "Alianza Norte")
    assert(setup.faction_names[1].text == "Pacto Escarlata")
    assert(not setup.faction_summary.text.contains("pendientes de importar"))
    var picks := {"0":"dominio_turquesa","1":"legion_ambar"}
    setup.set_factions(picks)
    assert(setup.options()["factions"] == picks)
    assert(setup.faction_portraits[0].texture.resource_path.contains("dominio_turquesa"))
    assert(setup.faction_crests[0].texture is AtlasTexture)
    assert(setup.faction_portraits[1].texture.resource_path.contains("legion_ambar"))
    assert(setup.faction_names[0].text == "Dominio Turquesa")
    assert(setup.faction_names[1].text == "Legión Ámbar")
    assert(setup.faction_summary.text.contains("Poderes activos"))
    assert(main.board.state == snapshot)

    setup.footer_faction_button.pressed.emit()
    var chooser: Control = main.faction_selector
    assert(chooser.visible)
    assert(chooser.faction_grid != null)
    assert(chooser.faction_card_emblems.size() == 8)
    assert(chooser.faction_buttons.size() == 8)
    assert(chooser.side_commander_portraits.size() == 2)
    assert(chooser.side_emblems.size() == 2)
    for portrait_image in chooser.side_commander_portraits:
        assert(portrait_image.texture.resource_path.begins_with("res://assets/commanders/"))
    for real_crest in chooser.side_emblems:
        assert(real_crest.texture is AtlasTexture)
    assert(chooser.faction_grid.columns == 2)
    chooser.reflow_for_size(Vector2(412,915))
    assert(chooser.is_portrait_layout)
    assert(chooser.faction_grid.columns == 1)
    assert(not chooser.selection_status.visible)
    assert(chooser.commander_display_box.custom_minimum_size.x <= 82)
    assert(chooser.commander_portrait.texture.resource_path.begins_with("res://assets/commanders/"))
    chooser.reflow_for_size(Vector2(1280,720))
    assert(not chooser.is_portrait_layout)
    assert(chooser.faction_grid.columns == 2)
    chooser.reflow_for_size(Vector2(915,412))
    assert(chooser.compact_landscape)
    assert(chooser.faction_grid.columns == 4)
    assert(chooser.confirm_button.custom_minimum_size.y >= 44)
    assert(not chooser.header_note.visible)
    assert(chooser.side_commander_portraits[0].texture.resource_path.begins_with("res://assets/commanders/"))
    chooser.reflow_for_size(Vector2(780,360))
    assert(chooser.faction_grid.columns == 4)
    chooser.reflow_for_size(Vector2(1280,720))
    assert(not chooser.compact_landscape)
    assert(chooser.faction_grid.columns == 2)
    assert(chooser.header_note.visible)
    # Selecting an occupied emblem swaps the sides rather than duplicating it.
    chooser._choose_side(1)
    chooser._choose_faction(Identity.index_for(picks["0"]))
    assert(chooser.selected["0"] == picks["1"])
    assert(chooser.selected["1"] == picks["0"])
    assert(main.board.state == snapshot)
    assert(chooser.selection_status.visible)
    assert(main.board.state == snapshot)
    main._cancel_faction_selection()
    assert(setup.visible)
    assert(setup.options()["factions"] == picks)

    main.queue_free()
    await process_frame
    if not Storage.finish(["user://tarvoka_autosave_v1.json", "user://tarvoka_battle_v1.json", "user://tarvoka_display_preferences_v1.cfg"]):
        push_error("mobile_menu_polish QA could not clean its isolated profile")
        quit(1)
        return
    print("PASS mobile_menu_polish profile isolation: Main uses temporary player data")
    print("PASS mobile menu polish: compact home, authentic commander cards and adaptive faction dossier")
    quit(0)
