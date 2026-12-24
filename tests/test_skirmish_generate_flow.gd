extends SceneTree

const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
const Saves = preload("res://scripts/core/SaveStore.gd")
const Slots = preload("res://scripts/ui/SavedMatchesMenu.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const MapCode = preload("res://scripts/ui/SkirmishMapCode.gd")
const Catalog = preload("res://scripts/ui/SkirmishMapCatalog.gd")

func _initialize() -> void:
    call_deferred("_run")

func _tap(button: Button) -> void:
    for pressed in [true,false]:
        var event := InputEventMouseButton.new()
        event.position = button.get_global_rect().get_center()
        event.button_index = MOUSE_BUTTON_LEFT
        event.pressed = pressed
        root.push_input(event,true)

func _run() -> void:
    if not Profile.begin([Slots.AUTO_PATH,Slots.MANUAL_PATH,"user://tarvoka_display_preferences_v1.cfg"]):
        quit(2)
        return
    var app = load("res://scenes/Main.tscn").instantiate()
    root.add_child(app)
    await process_frame
    var setup = app.skirmish_setup
    var original: Dictionary = app.board.state.duplicate(true)
    var old_save := FileAccess.get_file_as_bytes(Slots.AUTO_PATH)
    app.home_menu.primary_buttons["Escaramuza"].pressed.emit()
    setup.apply_defaults()
    for dims in [Vector2i(960,540),Vector2i(1280,720)]:
        root.content_scale_size = dims
        root.size = dims
        await process_frame
        await process_frame
        var rect: Rect2 = setup.map_scroll.get_global_rect()
        for field in [setup.scenario_picker,setup.generate_button,setup.seed_picker,setup.catalog_picker]:
            assert(rect.encloses(field.get_global_rect()) and field.size.y>=48)
        assert(rect.intersection(setup.map_preview.get_global_rect()).size.y>=110)
        setup.scenario_picker.select(0)
        setup._changed(true)
        var previous: Array = setup.map_preview.preview_map
        for i in range(3):
            _tap(setup.generate_button)
            await process_frame
            assert(setup.scenario_picker.selected==Scenarios.WORLD_SCENARIO_ID)
            assert(setup.map_preview.preview_map!=previous and setup.seed_picker.editable)
            previous = setup.map_preview.preview_map
            assert(previous==Scenarios.selected_terrain(Scenarios.WORLD_SCENARIO_ID,setup.map_preview.grid_size,int(setup.seed_picker.value),setup.map_preview.visual_biome))
        setup.catalog_picker.select(16)
        setup.catalog_picker.item_selected.emit(16)
        await process_frame
        await process_frame
        if DisplayServer.get_name() != "headless":
            await RenderingServer.frame_post_draw
            var folder := ProjectSettings.globalize_path("res://build/qa")
            DirAccess.make_dir_recursive_absolute(folder)
            assert(root.get_texture().get_image().save_png(folder.path_join("skirmish-catalog-%d.png"%dims.x))==OK)
    for i in range(Catalog.MAPS.size()):
        setup.catalog_picker.select(i+1)
        setup.catalog_picker.item_selected.emit(i+1)
        var entry: Dictionary = Catalog.MAPS[i]
        assert(setup.catalog_picker.selected==i+1 and setup.options().seed==entry.seed)
        assert(setup.options().size==entry.size and setup.options().biome==entry.biome)
        assert(setup.options().roster==2 and setup.options().fog==1 and setup.options().economy==1)
        var code := MapCode.encode(4,entry.size,entry.biome,entry.seed)
        var terrain: Array = setup.map_preview.preview_map
        setup.generate_button.pressed.emit()
        setup._apply_map_code(code)
        assert(setup.catalog_picker.selected==i+1 and terrain==setup.map_preview.preview_map)
    setup.start_button.pressed.emit()
    app.new_game_dialog.hide()
    app.new_game_dialog.canceled.emit()
    assert(app.board.state==original and FileAccess.get_file_as_bytes(Slots.AUTO_PATH)==old_save)
    setup.start_button.pressed.emit()
    app.new_game_dialog.hide()
    app.new_game_dialog.confirmed.emit()
    assert(app.board.state.terrain==setup.map_preview.preview_map)
    assert(app.board.state.map_seed==110415 and app.board.state.visual_biome=="desert")
    assert(Saves.load(Slots.AUTO_PATH)==app.board.state)
    assert(app._load_game(Slots.AUTO_PATH))
    assert(app.board.state.terrain==setup.map_preview.preview_map)
    app.queue_free()
    await process_frame
    print("PASS skirmish generator: six live taps, 24 TV1 catalogue selections, cancellation, 40x30 launch and exact autosave restore")
    quit(0 if Profile.finish() else 1)
