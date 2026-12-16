extends SceneTree

const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
const Saves = preload("res://scripts/core/SaveStore.gd")
const Slots = preload("res://scripts/ui/SavedMatchesMenu.gd")
const Maps = preload("res://scripts/community/CommunityMapV1.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")

func _initialize() -> void:
    call_deferred("_run")

func _capture(label: String) -> void:
    if DisplayServer.get_name() == "headless":
        return
    await RenderingServer.frame_post_draw
    var output := ProjectSettings.globalize_path("res://build/qa")
    DirAccess.make_dir_recursive_absolute(output)
    assert(root.get_texture().get_image().save_png(output.path_join(label+".png"))==OK)

func _run() -> void:
    if not Profile.begin([Slots.AUTO_PATH,Slots.MANUAL_PATH,"user://tarvoka_display_preferences_v1.cfg"]):
        quit(2)
        return
    var app = load("res://scenes/Main.tscn").instantiate()
    root.add_child(app)
    await process_frame
    var board = app.board
    board.ai_enabled=false
    assert(Saves.save(board.state))
    var manual := FileAccess.get_file_as_bytes(Slots.MANUAL_PATH)
    var auto := FileAccess.get_file_as_bytes(Slots.AUTO_PATH)
    app.home_menu.primary_buttons["Escaramuza"].pressed.emit()
    var setup = app.skirmish_setup
    setup.editor_button.pressed.emit()
    var editor = setup.map_editor
    assert(editor._role.item_count==32)
    setup.editor_button.pressed.emit()
    await process_frame
    assert(editor==setup.map_editor and not app.main_layout.visible)
    var canvas = editor._canvas
    var grid := Maps.blank(Vector2i(10,8))
    grid.units[0].x=3
    grid.units[0].y=3
    grid.units[1].x=4
    grid.units[1].y=3
    assert(editor._editor.load_document(Maps.encode(grid)))
    editor._refresh()
    editor._title.text="Paso del lago"
    editor._commit_title()
    for x in range(10):
        editor._terrain.select(4)
        canvas.cell_tapped.emit(Vector2i(x,6))
        editor._terrain.select(2)
        canvas.cell_tapped.emit(Vector2i(x,4))
        editor._terrain.select(1 if x<4 else 3)
        canvas.cell_tapped.emit(Vector2i(x,1))
    assert(editor._editor.undo() and editor._editor.redo())
    editor._refresh()
    var doc: Dictionary=editor._editor.document()
    for dims in [Vector2i(960,540),Vector2i(1280,720)]:
        root.content_scale_size=dims
        root.size=dims
        await process_frame
        await process_frame
        assert(editor.get_global_rect().encloses(editor.play_button.get_global_rect()))
        assert(editor.get_global_rect().encloses(editor._status.get_global_rect()))
        await _capture("local-editor-"+str(dims.x))
    canvas.set_zoom(4.0)
    var button:=InputEventMouseButton.new()
    button.button_index=MOUSE_BUTTON_LEFT
    button.position=canvas.size*0.5
    button.pressed=true
    canvas._gui_input(button)
    var drag:=InputEventMouseMotion.new()
    drag.button_mask=MOUSE_BUTTON_MASK_LEFT
    drag.position=button.position+Vector2(99,30)
    canvas._gui_input(drag)
    button.position=drag.position
    button.pressed=false
    canvas._gui_input(button)
    assert(canvas.pan!=Vector2.ZERO and doc==editor._editor.document())
    canvas.set_zoom(1.0)
    app._route_system_back()
    assert(editor._pending=="back")
    app._route_system_back()
    assert(editor._pending.is_empty() and setup.map_editor==editor)
    editor.play_button.pressed.emit()
    assert(not app._pending_local_map.is_empty())
    app.new_game_dialog.hide()
    app.new_game_dialog.canceled.emit()
    app._confirm_local_map()
    assert(FileAccess.get_file_as_bytes(Slots.AUTO_PATH)==auto and setup.visible)
    editor.play_button.pressed.emit()
    app.new_game_dialog.hide()
    app.new_game_dialog.confirmed.emit()
    assert(not setup.visible and board.state.terrain==doc.terrain)
    assert(Identity.is_valid(board.state.visual_factions))
    assert(Saves.load(Slots.AUTO_PATH)==board.state)
    assert(not FileAccess.file_exists(Slots.AUTO_PATH+".bak"))
    assert(app._load_game(Slots.AUTO_PATH))
    assert(board.state.terrain==doc.terrain)
    for n in range(10):
        var own := Vector2i(3+int(board.state.faction),3)
        board.tap_tactical_cell(own)
        board.tap_tactical_cell(Vector2i(7-own.x,3))
        if not board.pending_order.is_empty():
            assert(board.confirm_pending_order())
        if board.state.winner!=-1:
            break
        board.finish_turn()
    assert(board.state.winner in [0,1] and Saves.load(Slots.AUTO_PATH)==board.state)
    assert(FileAccess.get_file_as_bytes(Slots.MANUAL_PATH)==manual)
    app._show_home_menu()
    app.home_menu.primary_buttons["Escaramuza"].pressed.emit()
    setup.editor_button.pressed.emit()
    var reopened=setup.map_editor
    assert(reopened._drafts.item_count==1)
    reopened._ask("load")
    assert(reopened._editor.document()==doc)
    app._route_system_back()
    assert(setup.map_editor==null and setup.layout.visible)
    print("PASS local editor: responsive layout, drag, back, confirmation, resume, playable elimination, draft and manual isolation")
    app.queue_free()
    await process_frame
    quit(0 if Profile.finish() else 1)
