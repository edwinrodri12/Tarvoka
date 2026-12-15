extends SceneTree

const Settings = preload("res://scripts/ui/SettingsHomeScreen.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func _check(ok: bool, label: String) -> void:
    if not ok:
        failures += 1
        push_error("Práctica · " + label)

func _touch(board: Board, cell: Vector2i, canceled := false) -> void:
    var point := board._board_origin() + (Vector2(cell) + Vector2(0.5,0.5)) * board._cell_size()
    for down in [true,false]:
        var event := InputEventScreenTouch.new()
        event.pressed = down
        event.canceled = canceled and not down
        event.position = board.get_global_transform_with_canvas() * point
        root.push_input(event,true)
    await process_frame
    await process_frame

func _run() -> void:
    var live := Board.new()
    live.autosave_enabled = false
    root.add_child(live)
    live.hide()
    var initial := live.state.duplicate(true)
    var menu := Settings.new()
    root.add_child(menu)
    menu.open_for(live,true)
    var drill := menu.practice
    _check(drill.board == null,"sin tablero inactivo")
    menu.category_buttons[2].pressed.emit()
    for frame in 6:
        await process_frame
    var board := drill.board
    _check(board != live and not board.autosave_enabled and not board.ai_enabled,"sesión aislada")
    var before := board.state.duplicate(true)
    await _touch(board,Vector2i(1,2),true)
    _check(board.selected_id.is_empty(),"toque interrumpido")
    await _touch(board,Vector2i(1,2))
    _check(board.selected_id=="A" and drill.heading.text.begins_with("02"),"selección")
    await _touch(board,Vector2i(4,3))
    _check(board.pending_order.is_empty() and board.state==before,"río fuera de alcance")
    if board.selected_id.is_empty():
        await _touch(board,Vector2i(1,2))
    await _touch(board,Vector2i(2,2))
    _check(not drill.confirm.disabled and not drill.cancel.disabled and drill.heading.text.begins_with("03"),"previsualización")
    drill.cancel.pressed.emit()
    _check(board.pending_order.is_empty() and board.state==before,"cancelación")
    await _touch(board,Vector2i(2,2))
    drill.confirm.pressed.emit()
    var after := board.state.duplicate(true)
    _check(drill.completed and drill.confirm.disabled and after!=before,"confirmación")
    drill.confirm.pressed.emit()
    _check(board.state==after,"pulsación repetida")
    drill.reset.pressed.emit()
    _check(not drill.completed and not board.campaign_locked and board.state==before,"reinicio")
    await _touch(board,Vector2i(1,5))
    await _touch(board,Vector2i(2,5))
    await _touch(board,Vector2i(2,5))
    _check(drill.completed,"doble toque sobre destino")
    menu.category_buttons[0].pressed.emit()
    await process_frame
    _check(drill.board==null and not is_instance_valid(board),"cambio de pestaña")
    menu.category_buttons[2].pressed.emit()
    _check(not drill.completed and drill.board.state==before,"nueva sesión")
    menu.hide()
    await process_frame
    _check(drill.board==null and live.state==initial,"salida sin modificar la batalla")
    menu.open_for(live,true,2)
    await process_frame
    _check(menu.category_index==2 and is_instance_valid(drill.board),"entrada directa a academia")
    _check(live.state==initial,"entrada directa conserva partida")
    menu.hide()
    await process_frame
    _check(drill.board==null,"limpieza de entrada directa")
    menu.free()
    live.free()
    await process_frame
    if not failures:
        print("PASS practice: touch, interrupt, preview, cancel, confirm, duplicate, reset, retap, cleanup, live state")
    quit(int(failures>0))
