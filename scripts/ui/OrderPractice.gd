extends VBoxContainer

# A disposable copy of the actual board. The session, orders and camera
# never reference the live battle. No save path is opened by the lesson.
const Board = preload("res://scripts/ui/TouchBoard.gd")
const BRIDGES := 2
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")

var board: Board
var heading: Label
var instruction: Label
var cancel: Button
var confirm: Button
var reset: Button
var completed := false

func _ready() -> void:
    add_theme_constant_override("separation",10)
    heading = _text(18,Chrome.GOLD)
    instruction = _text(16,Chrome.TEXT)
    confirm = _action("CONFIRMAR ORDEN",_confirm,"primary")
    cancel = _action("CANCELAR ORDEN",_cancel)
    reset = _action("REINICIAR PRÁCTICA",_reset)

func _text(points: int, tint: Color) -> Label:
    var label := Label.new()
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    label.add_theme_font_size_override("font_size",points)
    label.add_theme_color_override("font_color",tint)
    add_child(label)
    return label

func _action(title: String, callback: Callable, style := "secondary") -> Button:
    var button := Button.new()
    button.text = title
    button.custom_minimum_size.y = 48
    Chrome.emphasize(button,style)
    button.pressed.connect(callback)
    add_child(button)
    return button

func start(parent: Control, low_power: bool) -> void:
    if is_instance_valid(board):
        return
    board = Board.new()
    board.name = "TableroDePractica"
    board.ai_enabled = false
    board.autosave_enabled = false
    board.require_order_confirmation = true
    board.clip_contents = true
    board.custom_minimum_size.y = 384
    parent.add_child(board)
    board.new_game(BRIDGES)
    board.set_battery_saver(low_power)
    board.gui_input.connect(_on_input)
    board.tactical_action_committed.connect(_on_commit)
    completed = false
    _refresh()

func stop() -> void:
    if is_instance_valid(board):
        board.hide()
        board.queue_free()
        board = null

func _on_input(event: InputEvent) -> void:
    if event is InputEventScreenTouch or event is InputEventMouseButton:
        call_deferred("_refresh")

func _on_commit(_facts: Dictionary) -> void:
    completed = true
    board.campaign_locked = true
    _refresh()

func _refresh() -> void:
    if not is_instance_valid(board):
        return
    confirm.disabled = completed or board.pending_order.is_empty()
    cancel.disabled = completed or board.selected_id.is_empty()
    if completed:
        heading.text = "MOVIMIENTO COMPLETADO"
        instruction.text = "La unidad ha llegado a destino. Puedes repetir la práctica con la otra unidad o volver al menú."
    elif not board.pending_order.is_empty():
        var cell: Vector2i = board.pending_order["cell"]
        heading.text = "03   CONFIRMA LA ORDEN"
        instruction.text = "Destino de %s · columna %d, fila %d. Toca de nuevo la casilla o confirma aquí. Cancelar permite elegir otro destino sin gastar movimiento." % [board.selected_id,cell.x+1,cell.y+1]
    elif not board.selected_id.is_empty():
        heading.text = "02   ELIGE UN DESTINO"
        instruction.text = "Elige una casilla azul para mover a %s. El número indica el coste de llegar allí. El río solo se cruza por los puentes." % board.selected_id
    else:
        heading.text = "01   SELECCIONA UNA UNIDAD"
        instruction.text = "Toca uno de los círculos azules, A o B. Las casillas resaltadas indican hasta dónde puede llegar. Desliza para mover la cámara y pellizca para ajustar el zoom."

func _confirm() -> void:
    if is_instance_valid(board) and not completed:
        board.confirm_pending_order()
        _refresh()

func _cancel() -> void:
    if is_instance_valid(board) and not completed:
        if board.pending_order.is_empty():
            board.cancel_selection()
        else:
            board.cancel_prepared_order()
        _refresh()

func _reset() -> void:
    if is_instance_valid(board):
        board.new_game(BRIDGES)
        completed = false
        _refresh()
