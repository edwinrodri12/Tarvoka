extends SceneTree

const MapCode = preload("res://scripts/ui/SkirmishMapCode.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Store = preload("res://scripts/core/SaveStore.gd")
const SavedUI = preload("res://scripts/ui/SavedMatchesMenu.gd")
const Profile = preload("res://tests/qa_isolated_user_data.gd")
const ExternalProfile = preload("res://tests/helpers/ExternalQaProfile.gd")
const SLOTS := [SavedUI.AUTO_PATH,SavedUI.MANUAL_PATH,"user://tarvoka_display_preferences_v1.cfg"]
const RANDOM := "TV1-425-235789-B392A11A"
const FIXED := "TV1-311-000000-CD14EC4F"

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var external := not OS.get_environment("TARVOKA_QA_PROFILE").is_empty()
    var isolated := ExternalProfile.begin(SLOTS) if external else (
        DisplayServer.get_name() == "headless" and Profile.begin("map_code"))
    if not isolated:
        push_error("Use tools/run_isolated_godot_qa.py with an empty profile.")
        quit(1)
        return

    assert(MapCode.encode(4,2,5,235789) == RANDOM)
    assert(MapCode.encode(3,1,1,12345) == FIXED)
    for size_id in range(6):
        for biome in range(9):
            for scenario in range(4):
                var fixed := MapCode.encode(scenario,size_id,biome,999999)
                assert(MapCode.decode(fixed) == {"scenario":scenario,"size":size_id,"biome":biome})
            for value in [1,2,3,4,12345,999999]:
                var seeded := MapCode.encode(4,size_id,biome,value)
                assert(MapCode.decode("  "+seeded.to_lower()+"\n") == {
                    "scenario":4,"size":size_id,"biome":biome,"seed":value})
                var geo := MapCode.encode(5,size_id,biome,value)
                assert(MapCode.decode(geo) == {
                    "scenario":5,"size":size_id,"biome":biome,"seed":value})
                var world := MapCode.encode(6,size_id,biome,value)
                assert(MapCode.decode(world) == {
                    "scenario":6,"size":size_id,"biome":biome,"seed":value})
    for fields in [[-1,1,1,1],[7,1,1,1],[4,-1,1,1],[4,6,1,1],[6,1,1,0],[4,1,-1,1],
            [4,1,9,1],[5,1,1,0],[4,1,1,0],[4,1,1,1000000]]:
        assert(MapCode.encode(fields[0],fields[1],fields[2],fields[3]).is_empty())
    for index in range(RANDOM.length()):
        var bad := RANDOM
        bad[index] = "0" if bad[index] != "0" else "1"
        assert(MapCode.decode(bad).is_empty())
    for bad in ["",RANDOM+"-",RANDOM+" ".repeat(65),RANDOM.replace("425","4.5"),
            FIXED.replace("000000","000001"),RANDOM.replace("235789","+35789"),"{}"]:
        assert(MapCode.decode(bad).is_empty())
    print("PASS TV1 map codes: 1188 round trips, canonical vectors, range and corruption checks")

    var app: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(app)
    await process_frame
    app.home_menu.primary_buttons["Escaramuza"].pressed.emit()
    var setup = app.skirmish_setup
    setup.apply_defaults()
    setup.objective_picker.select(1)
    setup._changed(true)
    setup.weather_picker.select(1)
    setup.weather_cycle_picker.select(1)
    setup._changed(true)
    var baseline: Dictionary = app.board.state.duplicate(true)
    var saved := FileAccess.get_file_as_bytes(SavedUI.AUTO_PATH)
    var choices: Dictionary = setup.options()
    var old_map: Array = setup.map_preview.preview_map.duplicate(true)
    setup.map_code_field.text = RANDOM+"x"
    setup.apply_map_button.pressed.emit()
    assert(setup.options() == choices and setup.map_preview.preview_map == old_map)
    assert(setup.map_code_status.text.contains("inválido"))

    setup.map_code_field.text = FIXED
    setup.apply_map_button.pressed.emit()
    assert(not setup.seed_picker.editable)
    assert(setup.options()["seed"] == choices["seed"])
    assert(setup.map_preview.preview_map == Scenarios.terrain(3,Vector2i(24,18)))
    assert(setup.map_preview.visual_biome == "winter")
    setup.map_code_field.text = RANDOM
    setup.map_code_field.text_submitted.emit(RANDOM)
    assert(setup.seed_picker.editable)
    choices.merge(MapCode.decode(RANDOM),true)
    assert(setup.options() == choices)
    assert(setup.map_preview.preview_map == Scenarios.seeded_terrain(235789,Vector2i(40,30)))
    assert(setup.map_preview.visual_biome == "urban")
    assert(setup.map_code_field.text.is_empty())
    if not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
        setup.copy_map_button.pressed.emit()
        assert(setup.map_code_status.text.contains(RANDOM))
        assert(not setup.paste_map_button.visible)
    setup.start_button.pressed.emit()
    assert(app.board.state == baseline)
    assert(FileAccess.get_file_as_bytes(SavedUI.AUTO_PATH) == saved)
    assert(app.new_game_dialog.dialog_text.contains("semilla 235789"))
    app.new_game_dialog.confirmed.emit()
    assert(app.board.state["terrain"] == setup.map_preview.preview_map)
    assert(app.board.state["map_seed"] == 235789)
    assert(app.board.state["visual_biome"] == "urban")
    assert(Store.load(SavedUI.AUTO_PATH) == app.board.state)
    print("PASS TV1 live skirmish: imports preserve rules and save, confirmation starts exact map")
    app.queue_free()
    await process_frame
    var cleaned := ExternalProfile.finish() if external else Profile.finish(SLOTS)
    quit(0 if cleaned else 1)
