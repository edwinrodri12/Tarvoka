extends SceneTree

const Storage = preload("res://tests/helpers/ExternalQaProfile.gd")
const Store = preload("res://scripts/core/SaveStore.gd")
const PATH := "user://qa_mobile_warning_autosave.json"

func _initialize() -> void:
    call_deferred("_run")

func _settle() -> void:
    await process_frame
    await process_frame
    await process_frame

func _assert_notice(hud: Control, warning: String) -> void:
    var notice: Label = hud.autosave_notice
    assert(not warning.is_empty())
    assert(notice.visible and notice.is_visible_in_tree())
    assert(notice.text == "SIN GUARDAR" and notice.tooltip_text == warning)
    assert(notice.mouse_filter == Control.MOUSE_FILTER_IGNORE)
    assert(hud.turn_status.mouse_filter == Control.MOUSE_FILTER_IGNORE)
    assert(not hud.turn_label.text.is_empty())
    assert(hud.top_bar.get_global_rect().encloses(notice.get_global_rect()))
    assert(not notice.get_global_rect().intersects(hud.turn_label.get_global_rect()))
    var font := notice.get_theme_font("font")
    var width := font.get_string_size(notice.text,HORIZONTAL_ALIGNMENT_LEFT,-1,notice.get_theme_font_size("font_size")).x
    assert(notice.size.x >= width)

# Window stretch can keep a larger logical viewport when a physical
# window shrinks. Pin the actual HUD Control to the target logical size
# and inspect resolved Container rectangles after frame sorting.
func _assert_warning_layout_matrix(hud: Control, warning: String) -> void:
    var original_size: Vector2 = hud.size
    hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
    hud.position = Vector2.ZERO
    for dimensions in [Vector2(915,412),Vector2(780,360),Vector2(640,300),
            Vector2(560,280),Vector2(1280,720),Vector2(560,280)]:
        hud.size = dimensions
        hud.reflow_for_size(dimensions)
        await _settle()
        assert(hud.size == dimensions,"HUD logical dimensions changed: %s" % dimensions)
        _assert_notice(hud,warning)
        var bounds: Rect2 = hud.get_global_rect().grow(0.5)
        assert(bounds.encloses(hud.top_bar.get_global_rect()),"Header overflow: %s" % dimensions)
        assert(bounds.encloses(hud.autosave_notice.get_global_rect()))
        assert(hud.turn_label.size.x > 1.0 and hud.turn_label.size.y > 1.0)
        var controls: Array[Control] = []
        for child in hud.top_bar.get_child(0).get_children():
            if child is Control and child.is_visible_in_tree():
                controls.append(child)
        for i in range(controls.size()):
            var rect: Rect2 = controls[i].get_global_rect()
            assert(bounds.encloses(rect),"Header control outside viewport: %s at %s" % [controls[i].name,dimensions])
            if controls[i] is Button:
                assert(rect.size.x >= 44.0 and rect.size.y >= 44.0)
            for j in range(i+1,controls.size()):
                assert(not rect.intersects(controls[j].get_global_rect()),
                    "Header controls overlap at %s" % dimensions)
    hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    hud.reflow_for_size(original_size)
    await _settle()

func _block_write() -> void:
    assert(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(PATH+".tmp")) == OK)

func _unblock_write() -> void:
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH+".tmp")) == OK)

func _run() -> void:
    if not Storage.begin(["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg",PATH]):
        push_error("Autosave warning HUD requires pre-start isolated profile")
        quit(1)
        return
    root.size = Vector2i(780,360)
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await _settle()
    main._continue_from_home()
    main._set_compact_hud(true)
    main.layout_for_size(Vector2(780,360))
    var board: Control = main.board
    board.ai_enabled = false
    board.autosave_enabled = true
    board.autosave_path = PATH
    board.new_game(0,false,true,false,false,true)
    await _settle()
    var hud: Control = main.immersive_battle_hud
    assert(hud.visible and not hud.autosave_notice.visible)
    assert(not main.sidebar.visible)
    var baseline: Dictionary = board.state.duplicate(true)
    var key: int = main._battle_summary_key()
    var bytes := FileAccess.get_file_as_string(PATH)
    assert(not bytes.is_empty() and Store.load(PATH) == baseline)
    var turn_text: String = hud.turn_label.text
    # No state change or summary invalidation is needed to show disk failure.
    _block_write()
    assert(not board._write_autosave())
    assert(board.state == baseline and main._battle_summary_key() == key)
    await _settle()
    _assert_notice(hud,board.autosave_warning)
    assert(hud.turn_label.text == turn_text)
    assert(FileAccess.get_file_as_string(PATH) == bytes)
    await _assert_warning_layout_matrix(hud,board.autosave_warning)

    # Opening the actual 3D view while the write is blocked must show the
    # same warning immediately, not a separate inferred status.
    main._open_battle_3d()
    await _settle()
    var view: Control = main.battle_3d_view
    assert(view.visible and view._live_board == board)
    var hud3d: Control = view.immersive_hud
    _assert_notice(hud3d,board.autosave_warning)
    assert(board.state == baseline)
    await _assert_warning_layout_matrix(hud3d,board.autosave_warning)
    print("PASS autosave warning layout matrix: twelve resolved 2D/3D headers, 560x280 minimum, no overflow or overlapping controls")
    for dimensions in [Vector2(780,360),Vector2(640,300)]:
        root.size = Vector2i(dimensions)
        main.layout_for_size(dimensions)
        hud3d.reflow_for_size(dimensions)
        await _settle()
        _assert_notice(hud3d,board.autosave_warning)

    # Clear and re-raise without changing authoritative state, while 3D is
    # already open. No stale warning may remain after a successful retry.
    _unblock_write()
    assert(board._write_autosave())
    await _settle()
    assert(not hud3d.autosave_notice.visible and hud3d.autosave_notice.tooltip_text.is_empty())
    assert(not hud.autosave_notice.visible and board.autosave_warning.is_empty())
    _block_write()
    assert(not board._write_autosave())
    await _settle()
    _assert_notice(hud3d,board.autosave_warning)
    view.close_view()
    await _settle()
    assert(not view.visible)
    _assert_notice(hud,board.autosave_warning)
    main._set_compact_hud(false)
    await _settle()
    assert(not hud.visible and not hud.is_processing())
    assert(main.autosave_alert.is_visible_in_tree() and main.autosave_alert.text == board.autosave_warning)
    _unblock_write()
    assert(board._write_autosave())
    await _settle()
    assert(not main.autosave_alert.visible and board.autosave_warning.is_empty())
    main._set_compact_hud(true)
    await _settle()
    assert(not hud.autosave_notice.visible and hud.is_processing())
    assert(board.state == baseline and Store.load(PATH) == baseline)
    main.queue_free()
    await _settle()
    assert(Storage.finish())
    print("PASS mobile autosave warning: real blocked saves, unchanged battle, compact and live 3D visibility, retry clears notice and no input interception")
    quit(0)
