extends SceneTree

const Saved = preload("res://scripts/ui/SavedMatchesMenu.gd")
const Store = preload("res://scripts/core/SaveStore.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    # Never delete real saves and rely on reaching the restoration step:
    # a failed assertion or interrupted test could permanently lose them.
    var original_data_dir := OS.get_user_data_dir()
    ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
    ProjectSettings.set_setting("application/config/custom_user_dir_name",
        "tarvoka-test-saved-menu-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()])
    var test_data_dir := OS.get_user_data_dir()
    if test_data_dir == original_data_dir or ProjectSettings.globalize_path(Saved.AUTO_PATH).get_base_dir().simplify_path() != test_data_dir.simplify_path() or ProjectSettings.globalize_path(Saved.MANUAL_PATH).get_base_dir().simplify_path() != test_data_dir.simplify_path() or DirAccess.make_dir_absolute(test_data_dir) != OK:
        push_error("Saved match QA requires a fresh, isolated user data directory")
        quit(1)
        return
    var paths := [
        Saved.AUTO_PATH,Saved.AUTO_PATH+".bak",Saved.AUTO_PATH+".tmp",
        Saved.MANUAL_PATH,Saved.MANUAL_PATH+".bak",Saved.MANUAL_PATH+".tmp"
    ]
    for path in paths:
        assert(not FileAccess.file_exists(path))

    var board = Board.new()
    board.autosave_enabled = false
    root.add_child(board)
    var original: Dictionary = board.state.duplicate(true)
    var saved_state: Dictionary = original.duplicate(true)
    saved_state["visual_factions"] = {"0":"union_verde","1":"orden_onix"}
    assert(Store.save(saved_state,Saved.AUTO_PATH,false))
    assert(Store.save(saved_state,Saved.MANUAL_PATH,false))

    var menu = Saved.new()
    root.add_child(menu)
    await process_frame
    menu.refresh_slots()
    assert(menu.slot_cards.get_child_count() == 6)
    assert(menu.slot_cards.columns == 3)
    assert(menu.slot_buttons.size() == 6)
    assert(menu.slot_previews.size() == 6)
    assert(menu.slot_faction_crests.size() == 6)
    assert(menu.slot_previews["auto"].snapshot["visual_factions"] == saved_state["visual_factions"])
    assert(menu.slot_previews["auto"].snapshot["terrain"] == saved_state["terrain"])
    assert(menu.slot_faction_crests["auto"][0].texture is AtlasTexture)
    assert(menu.slot_faction_crests["auto"][1].texture is AtlasTexture)
    assert(menu.slot_faction_crests["manual"][0].texture is AtlasTexture)
    assert(menu.slot_faction_crests["manual"][1].texture is AtlasTexture)
    assert(not menu.slot_buttons["auto"].disabled)
    assert(not menu.slot_buttons["manual"].disabled)
    assert(menu.slot_summaries["auto"].text.contains("Unión Verde"))
    assert(menu.slot_summaries["auto"].text.contains("Orden Ónix"))
    assert(menu.slot_summaries["auto"].text.contains("unidades propias activas"))
    assert(menu.slot_summaries["auto"].text.contains("×"))
    assert(menu.slot_statuses["auto"].text == Saved.Slots.saved_at("auto") and menu.slot_statuses["auto"].text.contains(":"))
    assert(not menu.slot_marks["auto"].visible)
    assert(menu.slot_summaries["manual"].text == menu.slot_summaries["auto"].text)

    var requested: Array[String] = []
    menu.load_requested.connect(func(path: String): requested.append(path))
    menu.slot_buttons["auto"].pressed.emit()
    assert(menu.confirmation_panel.visible)
    assert(menu._pending_path == Saved.AUTO_PATH)
    assert(menu.confirm_load_button.custom_minimum_size.y >= 48)
    assert(menu.cancel_load_button.custom_minimum_size.y >= 48)
    assert(requested.is_empty())
    assert(board.state == original)
    menu.cancel_load_button.pressed.emit()
    assert(not menu.confirmation_panel.visible)
    assert(requested.is_empty())
    assert(board.state == original)

    menu.slot_buttons["auto"].pressed.emit()
    menu.confirm_load_button.pressed.emit()
    assert(requested.size() == 1 and requested[0] == Saved.AUTO_PATH)
    assert(not menu.confirmation_panel.visible)
    assert(board.state == original)

    # If a file disappears between preview and confirmation, do not emit load.
    menu.refresh_slots()
    menu.slot_buttons["manual"].pressed.emit()
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(Saved.MANUAL_PATH)) == OK)
    menu.confirm_load_button.pressed.emit()
    assert(requested.size() == 1)
    assert(menu.slot_buttons["manual"].disabled)
    assert(menu.slot_statuses["manual"].text == "VACÍA")
    assert(menu.slot_previews["manual"].snapshot.is_empty())
    assert(menu.slot_faction_crests["manual"][0].texture == null)
    assert(menu.status_label.text.contains("No se cargó"))

    # A corrupted primary may still offer a validated previous checkpoint.
    assert(Store.save(saved_state,Saved.AUTO_PATH))
    var corrupt := FileAccess.open(Saved.AUTO_PATH,FileAccess.WRITE)
    assert(corrupt != null)
    corrupt.store_string("{}")
    corrupt.close()
    menu.refresh_slots()
    assert(menu.slot_marks["auto"].visible and menu.slot_marks["auto"].text == "COPIA DE SEGURIDAD RECUPERADA")
    assert(menu.slot_previews["auto"].is_recovered)
    menu.slot_buttons["auto"].pressed.emit()
    assert(menu.confirmation_label.text.contains("recuperada"))
    menu.confirm_load_button.pressed.emit()
    assert(requested.size() == 2 and requested[1] == Saved.AUTO_PATH)
    assert(board.state == original)

    root.size = Vector2i(960,540)
    await process_frame
    menu._reflow()
    assert(menu.slot_cards.columns == 3)
    assert(menu.confirm_load_button.custom_minimum_size.y >= 48)
    assert(menu.cancel_load_button.custom_minimum_size.y >= 48)
    for dims in [Vector2i(915,412),Vector2i(780,360)]:
        menu.reflow_for_size(Vector2(dims))
        assert(menu.compact_landscape)
        assert(menu.slot_cards.columns == (3 if dims.x >= 900 else 2))
        assert(not menu.page_explanation.visible)
        assert(menu.slot_buttons["auto"].custom_minimum_size.y >= 44)
        assert(menu.slot_buttons["manual"].custom_minimum_size.y >= 44)
        assert(menu.confirm_load_button.custom_minimum_size.y >= 44)
        assert(menu.cancel_load_button.custom_minimum_size.y >= 44)
        assert(menu.slot_previews["auto"].custom_minimum_size.y <= 90)
        assert(board.state == original)
    menu.reflow_for_size(Vector2(1280,720))
    assert(not menu.compact_landscape)
    assert(menu.page_explanation.visible)
    assert(menu.slot_cards.columns == 3)

    # The saved version and fallback remain untouched by presentation code.
    assert(Store.load(Saved.AUTO_PATH) == saved_state)
    _check_preview_identity(menu,board,original,saved_state,requested)
    menu.queue_free()
    board.queue_free()
    await process_frame
    for path in paths:
        if FileAccess.file_exists(path):
            assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK)
    assert(DirAccess.remove_absolute(test_data_dir) == OK)
    print("PASS saved menu storage isolation: production save names restricted to temporary profile")

    print("PASS saved matches: eight-faction preview, landscape, confirmation, cancel, stale file and recovery")
    quit(0)


# The selected slot must still represent exactly the reviewed battle.
# Compare decoded state + recovery source, not filesystem timestamps.
func _check_preview_identity(menu: Control, board: Control, original: Dictionary, saved_state: Dictionary, requested: Array[String]) -> void:
    var changed: Dictionary = saved_state.duplicate(true)
    changed["units"][0]["hp"] = 9
    var newer: Dictionary = saved_state.duplicate(true)
    newer["units"][0]["hp"] = 8
    var count := requested.size()
    assert(Store.save(saved_state,Saved.AUTO_PATH,false))
    assert(Store.save(saved_state,Saved.MANUAL_PATH,false))
    menu.refresh_slots()
    # Valid replacement after the preview but before opening confirmation.
    assert(Store.save(changed,Saved.AUTO_PATH))
    menu.slot_buttons["auto"].pressed.emit()
    menu.confirm_load_button.pressed.emit()
    assert(requested.size() == count)
    assert(not menu.confirmation_panel.visible)
    assert(menu.slot_previews["auto"].snapshot == changed)
    assert(menu.status_label.text.contains("No se cargó"))
    # Another valid replacement after the confirmation opened.
    menu.slot_buttons["auto"].pressed.emit()
    assert(Store.save(newer,Saved.AUTO_PATH))
    menu.confirm_load_button.pressed.emit()
    assert(requested.size() == count)
    assert(menu.slot_previews["auto"].snapshot == newer)
    assert(not menu.confirmation_panel.visible)
    # Unchanged reviewed state can be confirmed even after a rewrite.
    menu.slot_buttons["auto"].pressed.emit()
    assert(Store.save(newer,Saved.AUTO_PATH))
    menu.confirm_load_button.pressed.emit()
    count += 1
    assert(requested.size() == count and requested.back() == Saved.AUTO_PATH)
    # Same decoded state, but the primary became a recovered backup:
    # the recovery disclosure must be reviewed again.
    menu.refresh_slots()
    menu.slot_buttons["auto"].pressed.emit()
    var corrupt := FileAccess.open(Saved.AUTO_PATH,FileAccess.WRITE)
    assert(corrupt != null)
    corrupt.store_string("{}")
    corrupt.close()
    assert(Store.load_report(Saved.AUTO_PATH) == {"state":newer,"recovered":true})
    menu.confirm_load_button.pressed.emit()
    assert(requested.size() == count)
    assert(menu.slot_previews["auto"].is_recovered)
    assert(menu.slot_marks["auto"].visible)
    assert(not menu.confirmation_panel.visible)
    # Changing the recovered backup itself also invalidates confirmation.
    menu.slot_buttons["auto"].pressed.emit()
    var other := FileAccess.open(Saved.AUTO_PATH+".bak",FileAccess.WRITE)
    assert(other != null)
    var codec = preload("res://scripts/core/SaveCodec.gd")
    other.store_string(codec.encode(changed))
    other.close()
    menu.confirm_load_button.pressed.emit()
    assert(requested.size() == count)
    assert(menu.slot_previews["auto"].snapshot == changed)
    assert(menu.slot_previews["auto"].is_recovered)
    # A change to the other slot is irrelevant to this confirmation.
    menu.slot_buttons["auto"].pressed.emit()
    assert(Store.save(newer,Saved.MANUAL_PATH))
    menu.confirm_load_button.pressed.emit()
    count += 1
    assert(requested.size() == count and requested.back() == Saved.AUTO_PATH)
    assert(board.state == original)
    assert(Store.load(Saved.AUTO_PATH) == changed)
    assert(Store.load(Saved.MANUAL_PATH) == newer)
    print("PASS saved preview identity: six replacement, recovery and unrelated-slot confirmation scenarios")
