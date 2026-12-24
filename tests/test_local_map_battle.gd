extends SceneTree

# A map made by the player, from the skirmish menu to the end of its battle:
# fingers on the 3D board, tools, sheet, back, confirmation, saves and the
# map opened again.
const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
const Saves = preload("res://scripts/core/SaveStore.gd")
const Slots = preload("res://scripts/ui/SavedMatchesMenu.gd")
const Map = preload("res://scripts/community/PlayerMap.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")

var _checks := 0

func _initialize() -> void:
    call_deferred("_run")

func _check(ok: bool, what: String) -> void:
    _checks += 1
    if not ok:
        printerr("FAIL ",what)
        quit(1)
    assert(ok,what)

func _frames(count: int = 2) -> void:
    for i in range(count):
        await process_frame

func _capture(label: String) -> void:
    if DisplayServer.get_name() == "headless":
        return
    await RenderingServer.frame_post_draw
    var output := ProjectSettings.globalize_path("res://build/qa")
    DirAccess.make_dir_recursive_absolute(output)
    assert(root.get_texture().get_image().save_png(output.path_join(label+".png"))==OK)

# Where every tile is on the glass, asked to the board itself.
func _places(board) -> Dictionary:
    var sums := {}
    var area: Vector2 = board.holder.size
    for y in range(4,int(area.y),7):
        for x in range(4,int(area.x),7):
            var cell: Vector2i = board.pick_cell(Vector2(x,y))
            if cell.x >= 0:
                var entry: Array = sums.get(cell,[Vector2.ZERO,0])
                sums[cell] = [entry[0]+Vector2(x,y),entry[1]+1]
    for cell in sums:
        sums[cell] = sums[cell][0]/float(sums[cell][1])
    return sums

func _finger(board, index: int, at: Vector2, down: bool) -> void:
    var touch := InputEventScreenTouch.new()
    touch.index = index
    touch.position = at
    touch.pressed = down
    board._on_input(touch)

func _slide(board, index: int, from: Vector2, to: Vector2) -> void:
    var drag := InputEventScreenDrag.new()
    drag.index = index
    drag.position = to
    drag.relative = to-from
    board._on_input(drag)

func _stroke(board, places: Dictionary, path: Array) -> void:
    _finger(board,0,places[path[0]],true)
    for i in range(1,path.size()):
        _slide(board,0,places[path[i-1]],places[path[i]])
    _finger(board,0,places[path.back()],false)

func _run() -> void:
    if not Profile.begin([Slots.AUTO_PATH,Slots.MANUAL_PATH,"user://tarvoka_display_preferences_v1.cfg"]):
        quit(2)
        return
    var app = load("res://scenes/Main.tscn").instantiate()
    root.add_child(app)
    await process_frame
    var board = app.board
    board.ai_enabled = false
    _check(Saves.save(board.state),"manual save")
    var manual := FileAccess.get_file_as_bytes(Slots.MANUAL_PATH)
    var auto := FileAccess.get_file_as_bytes(Slots.AUTO_PATH)
    app.home_menu.primary_buttons["Escaramuza"].pressed.emit()
    var setup = app.skirmish_setup
    setup.editor_button.pressed.emit()
    var editor = setup.map_editor
    setup.editor_button.pressed.emit()
    await _frames(4)
    _check(editor == setup.map_editor and not app.main_layout.visible,"one editor")
    _check(not editor.board.unit_status.is_visible_in_tree(),"no health bars on a drawing")

    for dims in [Vector2i(960,540),Vector2i(1280,720)]:
        root.content_scale_size = dims
        root.size = dims
        await _frames(3)
        for tool in range(editor.TOOLS.size()):
            editor._tool_buttons[tool].pressed.emit()
            await _frames()
            _check(editor._tool_buttons.filter(func(button): return button.button_pressed).size() == 1,"one tool lit")
            for part in [editor.play_button,editor._status,editor._tool_buttons.back(),editor._panel.get_parent()]:
                _check(editor.get_global_rect().grow(1).encloses(part.get_global_rect()),"%s fits %s" % [part,dims])
        await _capture("map-editor-%d" % dims.x)

    # Fingers. Without a picture (headless) there is no projection to touch.
    editor._begin_map(Map.blank(Vector2i(10,8)),"")
    await _frames(4)
    var places := _places(editor.board)
    if places.size() == 80:
        editor.choose_tool(editor.Tool.GROUND)
        editor.ground = "water"
        _stroke(editor.board,places,[Vector2i(1,6),Vector2i(4,6),Vector2i(6,6)])
        editor.ground = "road"
        _stroke(editor.board,places,[Vector2i(1,1),Vector2i(3,1)])
        for x in range(1,7):
            _check(editor.editor.data["terrain"][6][x] == "water","the stroke leaves no gaps")
        _check(editor.editor.data["terrain"][1][2] == "road" and editor.editor.data["terrain"][6][2] == "water","a second stroke does not repaint the first")
        _check(editor._fresh.size() == 9,"both strokes wait to be modelled")
        var before: String = Map.encode(editor.editor.data)
        _finger(editor.board,0,places[Vector2i(4,4)],true)
        _finger(editor.board,1,places[Vector2i(7,4)],true)
        _slide(editor.board,1,places[Vector2i(7,4)],places[Vector2i(8,3)])
        _finger(editor.board,1,places[Vector2i(8,3)],false)
        _finger(editor.board,0,places[Vector2i(4,4)],false)
        _check(Map.encode(editor.editor.data) == before,"two fingers never paint")
        await create_timer(0.8).timeout
        _check(editor._fresh.is_empty(),"the new ground is modelled")
        _undo_all(editor)
    else:
        print("NOTE no projection: strokes sent to the tools directly")
        _check(DisplayServer.get_name() == "headless","tiles on the glass: %d" % places.size())

    # Every tool, through the same steps a finger takes.
    var tap := func(cell: Vector2i):
        editor._stroke_began(cell)
        editor._stroke_ended()
    editor.editor.change("title","Paso del lago")
    editor.choose_tool(editor.Tool.GROUND)
    editor.shape = 2
    editor.ground = "water"
    editor._stroke_began(Vector2i(0,6))
    editor._stroke_moved(Vector2i(9,7))
    editor._stroke_ended()
    _check(editor.editor.data["terrain"][7].count("water") == 10,"rectangle")
    editor.shape = 0
    editor.choose_tool(editor.Tool.SITES)
    editor.site = "headquarters"
    for who in [0,1]:
        editor.command = who
        tap.call(Vector2i(who*9,0))
    editor.site = "factory"
    editor.command = 0
    tap.call(Vector2i(1,0))
    editor.choose_tool(editor.Tool.UNITS)
    editor.role = "line"
    for who in [0,1]:
        editor.command = who
        tap.call(Vector2i(3+who,3))
    tap.call(Vector2i(8,5))
    editor.choose_tool(editor.Tool.MOVE)
    editor._stroke_began(Vector2i(8,5))
    editor._stroke_moved(Vector2i(8,4))
    editor._stroke_ended()
    _check(editor.editor.units_at(Vector2i(8,4)).size() == 1,"a unit is carried")
    editor.choose_tool(editor.Tool.ERASE)
    tap.call(Vector2i(8,4))
    _check(editor.editor.data["units"].size() == 2 and editor.editor.data["sites"].size() == 3,"erased")
    editor.choose_tool(editor.Tool.PICK)
    tap.call(Vector2i(1,0))
    _check(editor.tool == editor.Tool.SITES and editor.site == "factory" and editor.command == 0,"picked")
    _check(editor.editor.undo() and editor.editor.redo(),"undo and redo")
    editor.show_map()
    var made: Dictionary = editor.editor.data.duplicate(true)

    # The sheet closes with back; leaving keeps the work instead of asking.
    editor._open_sheet()
    app._route_system_back()
    _check(not editor._sheet.visible and setup.map_editor == editor,"back closes the sheet")
    await _capture("map-editor-made")

    editor.play_button.pressed.emit()
    _check(not app._pending_local_map.is_empty() and "Paso del lago" in app.new_game_dialog.dialog_text,"asks before starting")
    app.new_game_dialog.hide()
    app.new_game_dialog.canceled.emit()
    app._confirm_local_map()
    _check(FileAccess.get_file_as_bytes(Slots.AUTO_PATH) == auto and setup.visible,"cancelled without touching the match")
    editor.play_button.pressed.emit()
    app.new_game_dialog.hide()
    app.new_game_dialog.confirmed.emit()
    _check(not setup.visible and board.state.terrain == made["terrain"],"the battle is the map")
    _check(board.state.economy.sites.size() == 3 and board.state.economy.credits == [600,600],"with its buildings and money")
    _check(Identity.is_valid(board.state.visual_factions) and Saves.load(Slots.AUTO_PATH) == board.state,"saved")
    _check(not FileAccess.file_exists(Slots.AUTO_PATH+".bak") and app._load_game(Slots.AUTO_PATH),"resumed")
    _check(board.state.terrain == made["terrain"],"the same after resuming")
    for n in range(14):
        var own := Vector2i(3+int(board.state.faction),3)
        board.tap_tactical_cell(own)
        board.tap_tactical_cell(Vector2i(7-own.x,3))
        if not board.pending_order.is_empty():
            _check(board.confirm_pending_order(),"attack")
        if board.state.winner != -1:
            break
        board.finish_turn()
    _check(board.state.winner in [0,1] and Saves.load(Slots.AUTO_PATH) == board.state,"the battle ends")
    _check(FileAccess.get_file_as_bytes(Slots.MANUAL_PATH) == manual,"manual save untouched")

    # Back in the editor: the map waits as it was left.
    app._show_home_menu()
    app.home_menu.primary_buttons["Escaramuza"].pressed.emit()
    setup.editor_button.pressed.emit()
    var again = setup.map_editor
    _check(again.library.list().size() >= 1 and Map.encode(again.editor.data) == Map.encode(made),"the last map opens")
    var code: String = Map.share_code(again.editor.data)
    again.editor.change("title","Otro")
    _check(again.open_code(code) and again.editor.data["title"] == "Paso del lago","a shared code opens")
    _check(again.library.list().any(func(entry): return entry["title"] == "Otro"),"the map left behind was saved")
    again.start_random(Vector2i(24,18),"desert")
    again._set_rule(again.editor.set_match("2v2"))
    _check(again.editor.automatic_bases(),"bases for four")
    again.show_map()
    app._route_system_back()
    _check(setup.map_editor == null and setup.layout.visible,"back to the skirmish")

    # And a match of alliances from the editor.
    setup.editor_button.pressed.emit()
    var team = setup.map_editor
    _check(team.editor.data["match"] == "2v2" and Map.problems(team.editor.data).is_empty(),"alliance map ready")
    team.play_button.pressed.emit()
    app.new_game_dialog.hide()
    app.new_game_dialog.confirmed.emit()
    _check(board.map_dimensions() == Vector2i(24,18) and board.state[Map.Biomes.FIELD] == "desert","alliance battle started")
    _check(Commands.count(board.state.economy) == 4,"four commands")
    _check(Saves.load(Slots.AUTO_PATH) == board.state,"alliance saved")
    print("PASS 3D map editor in the skirmish: layout, fingers, tools, back, confirmation, resume, battle, library, code and alliances (%d checks)" % _checks)
    app.queue_free()
    await process_frame
    quit(0 if Profile.finish() else 1)

func _undo_all(editor) -> void:
    while editor.editor.undo():
        pass
    editor.show_map()