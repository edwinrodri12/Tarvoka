extends SceneTree
# QA only. Restore byte-exact real Android 4.3 saves in an isolated
# candidate-engine profile. Never use a player's existing data.
const Codec = preload("res://scripts/core/SaveCodec.gd")
const SaveStore = preload("res://scripts/core/SaveStore.gd")
const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
const AUTO = "user://tarvoka_autosave_v1.json"
const MANUAL = "user://tarvoka_battle_v1.json"
const PREFS = "user://tarvoka_display_preferences_v1.cfg"
const FIRST_SHA = "1a3e3a6b2a5bf09da052755575eab69977de9ee4b44ad766194a02e390caf471"
const SECOND_SHA = "fedc1746e38e6ef9d3fbc7adc0c7aa8bd510e7e36bb38e00c7c5265344fbb712"
const THIRD_SHA = "996cc7b38026758e4c0e84d68345d57d4673ff03dc9d955f9217d02a2e8fcd9c"

func _initialize() -> void:
    call_deferred("_run")

func _settle() -> void:
    for i in range(8):
        await process_frame
    await create_timer(0.45).timeout

func _checked(path: String, digest: String) -> PackedByteArray:
    assert(path.is_absolute_path() and FileAccess.file_exists(path))
    assert(FileAccess.get_sha256(path) == digest)
    var data := FileAccess.get_file_as_bytes(path)
    assert(not data.is_empty() and data.size() <= SaveStore.MAX_BYTES)
    return data

func _write(path: String, data: PackedByteArray) -> void:
    assert(not FileAccess.file_exists(path))
    var file := FileAccess.open(path,FileAccess.WRITE)
    assert(file != null)
    file.store_buffer(data)
    file.flush()
    assert(file.get_error() == OK)
    file.close()
    assert(FileAccess.get_file_as_bytes(path) == data)

func _setup(scene: PackedScene) -> Control:
    var screen: Control = scene.instantiate()
    root.add_child(screen)
    screen._set_compact_hud(true)
    screen.board.set_isometric(true)
    screen.board.set_ai_detailed(false)
    screen._show_home_menu()
    return screen

func _run() -> void:
    assert(Profile.begin([AUTO,MANUAL,PREFS]))
    var inputs: String = OS.get_environment("TARVOKA_MIGRATION_FIXTURES")
    var output: String = OS.get_environment("TARVOKA_MIGRATION_OUTPUT")
    assert(inputs.is_absolute_path() and output.is_absolute_path())
    assert(DirAccess.dir_exists_absolute(inputs) and DirAccess.dir_exists_absolute(output))
    assert(inputs.simplify_path() != output.simplify_path())
    var first := _checked(inputs.path_join("first-manual.json"),FIRST_SHA)
    var second := _checked(inputs.path_join("second-auto.json"),SECOND_SHA)
    var third := _checked(inputs.path_join("third-auto.json"),THIRD_SHA)
    var expected_first: Dictionary = Codec.decode(first.get_string_from_utf8())
    var expected_second: Dictionary = Codec.decode(second.get_string_from_utf8())
    var expected_third: Dictionary = Codec.decode(third.get_string_from_utf8())
    assert(not expected_first.is_empty() and not expected_second.is_empty() and not expected_third.is_empty())
    assert(expected_first != expected_second and expected_second != expected_third)
    _write(AUTO,second)
    _write(MANUAL,first)
    assert(SaveStore.load_report(AUTO) == {"state":expected_second,"recovered":false})
    assert(SaveStore.load_report(MANUAL) == {"state":expected_first,"recovered":false})

    root.content_scale_size = Vector2i(1520,720)
    root.size = Vector2i(1520,720)
    var scene: PackedScene = load("res://scenes/Main.tscn")
    var screen: Control = _setup(scene)
    await _settle()
    assert(screen.board.state == expected_second)
    assert(FileAccess.get_sha256(AUTO) == SECOND_SHA and FileAccess.get_sha256(MANUAL) == FIRST_SHA)
    screen.home_menu.primary_buttons["Continuar"].pressed.emit()
    await _settle()
    assert(screen.board.is_visible_in_tree() and screen.board.state == expected_second)
    assert(screen.board.selected_id == "" and screen.board.pending_order.is_empty())
    screen.immersive_battle_hud.end_turn_button.pressed.emit()
    await _settle()
    assert(screen.board.state == expected_third)
    assert(SaveStore.load(AUTO) == expected_third)
    assert(FileAccess.get_sha256(AUTO+".bak") == SECOND_SHA)
    assert(FileAccess.get_sha256(MANUAL) == FIRST_SHA)
    var new_third := FileAccess.get_file_as_bytes(AUTO)
    _write(output.path_join("new-third-auto.json"),new_third)
    screen.queue_free()
    await process_frame
    screen = _setup(scene)
    await _settle()
    assert(screen.board.state == expected_third)
    assert(FileAccess.get_file_as_bytes(AUTO) == new_third)
    assert(FileAccess.get_sha256(MANUAL) == FIRST_SHA)

    # Exercise actual saved-match selection and confirmation on original data.
    screen.home_menu.primary_buttons["Partidas guardadas"].pressed.emit()
    await _settle()
    var slots: Control = screen.saved_matches_menu
    assert(slots.visible and not slots.slot_buttons["auto"].disabled and not slots.slot_buttons["manual"].disabled)
    slots.slot_buttons["manual"].pressed.emit()
    await _settle()
    assert(slots.confirmation_panel.visible and screen.board.state == expected_third)
    slots.cancel_load_button.pressed.emit()
    await _settle()
    assert(not slots.confirmation_panel.visible and screen.board.state == expected_third)
    assert(FileAccess.get_file_as_bytes(AUTO) == new_third and FileAccess.get_sha256(MANUAL) == FIRST_SHA)
    slots.slot_buttons["manual"].pressed.emit()
    slots.confirm_load_button.pressed.emit()
    await _settle()
    assert(not slots.visible and screen.board.is_visible_in_tree())
    assert(screen.board.state == expected_first and SaveStore.load(AUTO) == expected_first)
    assert(FileAccess.get_sha256(MANUAL) == FIRST_SHA)
    _write(output.path_join("new-auto-from-manual.json"),FileAccess.get_file_as_bytes(AUTO))
    assert(FileAccess.get_sha256(inputs.path_join("first-manual.json")) == FIRST_SHA)
    assert(FileAccess.get_sha256(inputs.path_join("second-auto.json")) == SECOND_SHA)
    assert(FileAccess.get_sha256(inputs.path_join("third-auto.json")) == THIRD_SHA)
    screen.queue_free()
    await process_frame
    assert(Profile.finish())
    print("PASS cross-engine saves: archived Android slots restore, exact next turn, cold scene, manual confirmation and original bytes")
    quit(0)
