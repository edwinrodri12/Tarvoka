extends SceneTree

const Storage = preload("res://tests/qa_isolated_user_data.gd")
var failures: Array[String] = []

func _initialize() -> void:
    call_deferred("_run")

func check(condition: bool, label: String) -> void:
    if not condition:
        failures.append(label)
        push_error(label)

func _run() -> void:
    if not Storage.begin("home_visibility_control"):
        quit(1)
        return
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    var board: Control = main.board
    var initial_state: Dictionary = board.state.duplicate(true)
    var process_mode_before: int = board.process_mode
    var processing_before: bool = board.is_processing()
    for cycle in range(3):
        main._show_home_menu()
        check(main.home_menu.visible and not main.main_layout.visible, "Home hides only battle layout")
        check(not board.is_visible_in_tree(), "Board is occluded")
        main._open_settings_from_home()
        check(main.home_settings_menu.visible and not main.home_menu.visible, "Settings navigation")
        check(main.main_layout.visible, "Original layout restored when Home hides")
        main._close_settings_from_home()
        check(main.home_menu.visible and not main.main_layout.visible, "Return hides layout again")
        main._continue_from_home()
        check(not main.home_menu.visible and board.is_visible_in_tree(), "Continue restores battle")
        check(board.state == initial_state, "Navigation does not modify battle")
        check(board.process_mode == process_mode_before and board.is_processing() == processing_before, "Board processing unchanged")
    main.queue_free()
    await process_frame
    check(Storage.finish(["user://tarvoka_autosave_v1.json", "user://tarvoka_battle_v1.json", "user://tarvoka_display_preferences_v1.cfg"]), "Isolated profile cleanup")
    if failures.is_empty():
        print("PASS visibility-only home control: three navigation cycles, unchanged battle and processing")
    quit(0 if failures.is_empty() else 1)
