extends SceneTree

const SaveStore = preload("res://scripts/core/SaveStore.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    # Main activates the production autosave paths during _ready. Never
    # instantiate it in the developer's or player's real data directory.
    var original_data_dir := OS.get_user_data_dir()
    ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
    ProjectSettings.set_setting("application/config/custom_user_dir_name",
        "tarvoka-test-main-buttons-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()])
    var test_data_dir := OS.get_user_data_dir()
    if test_data_dir == original_data_dir or ProjectSettings.globalize_path(SaveStore.DEFAULT_PATH).get_base_dir().simplify_path() != test_data_dir.simplify_path() or DirAccess.make_dir_absolute(test_data_dir) != OK:
        push_error("Main button QA requires a fresh, isolated user data directory")
        quit(1)
        return
    # Native Android Buttons need touch-to-mouse emulation enabled.
    assert(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch") == true)

    var scene: PackedScene = load("res://scenes/Main.tscn")
    var main: Control = scene.instantiate()
    root.add_child(main)
    var controls: Dictionary = {}
    for child in main.find_children("*", "Button", true, false):
        var button: Button = child as Button
        controls[button.text] = button
    assert(controls.size() >= 5) # Includes ConfirmationDialog internal buttons
    assert(controls.has("Cancelar seleccion"))
    assert(controls.has("Nueva partida"))
    assert(controls.has("Terminar turno"))
    assert(controls.has("Guardar partida"))
    assert(controls.has("Cargar partida"))

    var board = main.get("board")
    assert(board != null)
    var original: Dictionary = board.state.duplicate(true)
    main._process(0.0)
    assert(not controls["Terminar turno"].disabled)
    assert(controls["Cancelar seleccion"].disabled)
    board.selected_id = "A"
    main._process(0.0)
    assert(not controls["Cancelar seleccion"].disabled)
    controls["Cancelar seleccion"].pressed.emit()
    assert(board.selected_id == "")
    assert(board.state == original)
    controls["Terminar turno"].pressed.emit()
    # The human end-turn button advances the enemy AI and returns control.
    assert(board.state.get("faction", -1) == 0)
    assert(board.state != original)

    var path: String = SaveStore.DEFAULT_PATH
    var path_abs: String = ProjectSettings.globalize_path(path)
    var had_previous: bool = FileAccess.file_exists(path)
    # The test has its own disposable user:// directory on every run.
    assert(not had_previous)
    controls["Guardar partida"].pressed.emit()
    assert(FileAccess.file_exists(path))
    var snapshot: Dictionary = board.state.duplicate(true)
    assert(board.message == "Partida guardada.")

    board.state["units"][0]["pos"] = Vector2i(0, 0)
    controls["Cargar partida"].pressed.emit()
    assert(board.state == snapshot)
    assert(board.message == "Partida cargada.")
    assert(DirAccess.remove_absolute(path_abs) == OK)
    var before_restart: Dictionary = board.state.duplicate(true)
    controls["Nueva partida"].pressed.emit()
    assert(board.state == before_restart) # Merely opening the dialog must not erase progress.
    var dialog: ConfirmationDialog = main.get("new_game_dialog")
    assert(dialog != null)
    dialog.confirmed.emit()
    # A new match always starts with the complete army on its own places.
    assert(board.modern_roster)
    var fresh: Array = preload("res://scripts/core/UnitRoles.gd").modern_armies(false)
    assert(board.state["units"].size() == fresh.size())
    assert(board.state["units"][0]["pos"] != Vector2i(0, 0))
    assert(board.state["faction"] == 0)
    assert(board.state["winner"] == -1)
    board.state["winner"] = 0
    main._process(0.0)
    assert(controls["Terminar turno"].disabled)
    controls["Nueva partida"].pressed.emit()
    main._process(0.0)
    assert(controls["Terminar turno"].disabled) # Battle stays terminal until confirmed.
    dialog.confirmed.emit()
    main._process(0.0)
    assert(not controls["Terminar turno"].disabled)
    var auto_path := "user://tarvoka_autosave_v1.json"
    assert(FileAccess.file_exists(auto_path))
    main.queue_free()
    await process_frame
    for slot in [auto_path,path]:
        for suffix in ["",".bak",".tmp"]:
            if FileAccess.file_exists(slot+suffix):
                assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(slot+suffix)) == OK)
    assert(DirAccess.remove_absolute(test_data_dir) == OK)
    print("PASS main button storage isolation: real buttons use temporary profile only")
    print("PASS main UI: end turn, save, load, new game and autosave wired to battle state")
    quit(0)
