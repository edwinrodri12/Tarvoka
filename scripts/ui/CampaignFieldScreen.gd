extends Control

# Ground campaign missions provide their scenario, store and briefings. This
# controller owns selection, confirmation, save-before-apply and replay UI.
const RadioLog = preload("res://scripts/ui/CampaignRadioLog.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Board = preload("res://scripts/ui/CampaignFieldBoard.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")

var mission_rules: Object
var store: Object
var checkpoint_path: String
var completion_path: String
var briefing: Dictionary
var mission: Dictionary = {}
var report: Dictionary
var selected := ""
var pending := Vector2i(-1,-1)
var pending_order := ""
var board: Control
var zoom_button: Button
var briefing_scroll: ScrollContainer
var instructions: VBoxContainer
var return_button: Button
var status_label: Label
var radio: Label
var radio_history: RadioLog
var notice: Label
var begin: Button
var confirm: Button
var cancel: Button
var pass_turn: Button
var restart: Button
var choices: HBoxContainer
var restart_dialog: ConfirmationDialog
var recovery_dialog: ConfirmationDialog
var _recovery_pending := false

func _ready() -> void:
    theme = Chrome.create_theme()
    var background := ColorRect.new()
    background.color = Chrome.BACKGROUND
    background.mouse_filter = Control.MOUSE_FILTER_IGNORE
    background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(background)
    var margin := MarginContainer.new()
    margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    for edge in ["margin_left","margin_right","margin_top","margin_bottom"]:
        margin.add_theme_constant_override(edge,10)
    add_child(margin)
    var frame := VBoxContainer.new()
    margin.add_child(frame)
    var header := HBoxContainer.new()
    frame.add_child(header)
    var crest := TextureRect.new()
    crest.texture = Style.emblem_texture(briefing["faction"])
    crest.custom_minimum_size = Vector2(48,48)
    crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    header.add_child(crest)
    var title := _label(header,briefing["title"],24)
    title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    zoom_button = _button(header,"ACERCAR",_zoom)
    return_button = _button(header,"VOLVER",_back)
    var columns := HBoxContainer.new()
    columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
    columns.add_theme_constant_override("separation",10)
    frame.add_child(columns)
    board = Board.new()
    board.set_region(mission_rules.CHAPTER)
    board.night = briefing.get("night",false)
    board.player_faction = briefing["faction"]
    board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    board.size_flags_vertical = Control.SIZE_EXPAND_FILL
    columns.add_child(board)
    board.cell_pressed.connect(_cell_pressed)
    _button(header,"3D / 2D",board.toggle_native_view)
    var side := PanelContainer.new()
    side.custom_minimum_size.x = 320
    columns.add_child(side)
    var panel := VBoxContainer.new()
    side.add_child(panel)
    briefing_scroll = ScrollContainer.new()
    briefing_scroll.follow_focus = true
    briefing_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    briefing_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    panel.add_child(briefing_scroll)
    var detail := VBoxContainer.new()
    detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    briefing_scroll.add_child(detail)
    status_label = _label(detail,"",16)
    status_label.add_theme_color_override("font_color",Chrome.GOLD)
    radio = _label(detail,briefing["opening"],15)
    instructions = VBoxContainer.new()
    detail.add_child(instructions)
    _label(instructions,briefing["objective"],16)
    _label(instructions,briefing["optional"],14)
    radio_history = RadioLog.new()
    radio_history.name = "HistorialRadio"
    detail.add_child(radio_history)
    radio_history.configure(briefing["opening"],briefing["events"])
    notice = _label(panel,"",14)
    notice.add_theme_color_override("font_color",Chrome.GOLD)
    begin = _button(panel,"INICIAR MISIÓN",_begin)
    choices = HBoxContainer.new()
    panel.add_child(choices)
    for choice in briefing["choices"]:
        _button(choices,briefing["choices"][choice],_apply.bind(choice))
    var approval := HBoxContainer.new()
    panel.add_child(approval)
    confirm = _button(approval,"CONFIRMAR",_commit)
    cancel = _button(approval,"CANCELAR",_clear)
    var footer := HBoxContainer.new()
    panel.add_child(footer)
    pass_turn = _button(footer,"FIN DE TURNO",_apply.bind("end"))
    restart = _button(footer,"REINICIAR",_confirm_restart)
    restart_dialog = ConfirmationDialog.new()
    restart_dialog.title = "Reiniciar misión"
    restart_dialog.dialog_text = "Se reemplazará el checkpoint de esta misión."
    restart_dialog.confirmed.connect(_restart)
    add_child(restart_dialog)
    recovery_dialog = ConfirmationDialog.new()
    recovery_dialog.title = "Guardado no recuperable"
    recovery_dialog.dialog_text = "No se encontró una copia válida de esta misión. Iniciar otra sustituirá el checkpoint actual. Los capítulos completados se conservan."
    recovery_dialog.ok_button_text = "INICIAR DE NUEVO"
    recovery_dialog.cancel_button_text = "CANCELAR"
    recovery_dialog.confirmed.connect(_replace_unreadable_checkpoint)
    recovery_dialog.canceled.connect(_cancel_recovery)
    add_child(recovery_dialog)
    report = store.load_report(checkpoint_path)
    _present_checkpoint()
    _refresh()

func _label(parent: Node, value: String, font_size: int) -> Label:
    var label := Label.new()
    label.text = value
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    label.add_theme_font_size_override("font_size",font_size)
    parent.add_child(label)
    return label

func _button(parent: Node, value: String, handler: Callable) -> Button:
    var button := Button.new()
    button.text = value
    button.custom_minimum_size.y = 46
    button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    button.add_theme_font_size_override("font_size",14)
    button.pressed.connect(handler)
    parent.add_child(button)
    return button

# Read only messages already delivered by the validated checkpoint. The
# event dictionary contains future branches too: never enumerate its keys.
static func communication_log(spec: Dictionary, state: Dictionary, ending: String = "") -> String:
    return RadioLog.transcript(spec,state,ending)

func _sync_radio_log() -> void:
    var ending: String = radio.text if mission.get("status") == "won" and briefing.has("closing") else ""
    radio_history.sync_state(mission,ending)

func _allowed() -> bool:
    return false

func _archive() -> bool:
    return false

# A preview is not authority for a future load. Never overwrite a newly
# valid checkpoint or silently replace an unreadable one from this screen.
func _present_checkpoint() -> void:
    if not report["state"].is_empty():
        begin.text = "REANUDAR MISIÓN" if report["state"]["status"] == "active" else "REVISAR MISIÓN"
        notice.text = "Hay una copia anterior recuperable." if report["recovered"] else "Guardado disponible. No se modifica hasta confirmar una orden."
    elif report.get("exists",false):
        begin.text = "INICIAR DE NUEVO"
        notice.text = "No se encontró una copia válida. El guardado existente no se ha reemplazado."
    else:
        begin.text = "INICIAR MISIÓN"
        notice.text = ""

func _checkpoint_unchanged() -> bool:
    var current: Dictionary = store.load_report(checkpoint_path)
    if current == report:
        return true
    report = current
    _present_checkpoint()
    notice.text = "El guardado cambió. Revisa la opción disponible antes de continuar.\n"+notice.text
    _refresh()
    return false

func _begin() -> void:
    if not mission.is_empty() or not _allowed() or _recovery_pending:
        return
    if not _checkpoint_unchanged():
        return
    if report["state"].is_empty():
        if report.get("exists",false):
            _recovery_pending = true
            recovery_dialog.popup_centered()
            recovery_dialog.get_cancel_button().grab_focus()
            return
        _restart()
    else:
        mission = report["state"]
        notice.text = "Reanudada desde la copia anterior." if report["recovered"] else ""
        _preserve_award()
        _refresh()

func _cancel_recovery() -> void:
    if not _recovery_pending:
        return
    _recovery_pending = false
    notice.text = "Inicio cancelado. El guardado no se ha modificado."

func _replace_unreadable_checkpoint() -> void:
    if not _recovery_pending:
        return
    _recovery_pending = false
    if not mission.is_empty() or not _allowed() or not _checkpoint_unchanged():
        return
    if report["state"].is_empty() and report.get("exists",false):
        _start_new_mission()

func _confirm_restart() -> void:
    restart_dialog.popup_centered()

func _restart() -> void:
    if mission.is_empty():
        if not _allowed() or not _checkpoint_unchanged():
            return
        if not report["state"].is_empty() or report.get("exists",false):
            return
    _start_new_mission()

func _start_new_mission() -> void:
    if not _preserve_award():
        return
    var fresh: Dictionary = briefing["setup"].call() if briefing.has("setup") else mission_rules.start()
    if not store.save(fresh,checkpoint_path):
        notice.text = "No se pudo guardar el inicio. Inténtalo de nuevo."
        return
    mission = fresh
    _recovery_pending = false
    radio_history.reset()
    selected = ""
    notice.text = ""
    _clear()

func _preserve_award() -> bool:
    if not _campaign_resolved() or _archive():
        return true
    notice.text = "Resultado guardado. El archivo de campaña requiere otro intento."
    return false

func _cell_pressed(cell: Vector2i) -> void:
    if mission.get("status") != "active" or mission_rules.choice_pending(mission):
        return
    pending_order = ""
    pending = Vector2i(-1,-1)
    var allies: Array[String] = []
    for unit in board.view["field"]["units"]:
        if unit["hp"] <= 0 or unit["pos"] != cell:
            continue
        if unit["faction"] == 0:
            allies.append(unit["id"])
        elif not selected.is_empty():
            var attack: String = "attack:%s:%s" % [selected,unit["id"]]
            if mission_rules.act(mission,attack)["valid"]:
                pending = cell
                pending_order = attack
                _refresh()
                return
    if not allies.is_empty():
        selected = allies[(allies.find(selected)+1)%allies.size()]
    elif not selected.is_empty():
        var order: String = mission_rules.move_order(selected,cell)
        if mission_rules.act(mission,order)["valid"]:
            pending = cell
            pending_order = order
    _refresh()

func _commit() -> void:
    if not pending_order.is_empty():
        _apply(pending_order)

func _apply(order: String) -> void:
    var result: Dictionary = mission_rules.act(mission,order)
    if not result["valid"]:
        notice.text = "La orden no está disponible. Comprueba la selección y el objetivo."
        return
    if not store.save(result["state"],checkpoint_path):
        notice.text = "No se pudo guardar la orden. Puedes volver a intentarlo."
        return
    mission = result["state"]
    notice.text = ""
    _preserve_award()
    _clear()

func _clear() -> void:
    pending = Vector2i(-1,-1)
    pending_order = ""
    _refresh()

func _refresh() -> void:
    var active: bool = mission.get("status") == "active"
    var choosing: bool = active and mission_rules.choice_pending(mission)
    var finished := not active and not mission.is_empty()
    instructions.visible = not finished
    return_button.text = "MAPA DE CAMPAÑA" if finished else "VOLVER"
    if finished or choosing or not pending_order.is_empty():
        briefing_scroll.scroll_vertical = 0
    begin.visible = mission.is_empty()
    begin.disabled = not _allowed() if mission.is_empty() else true
    choices.visible = choosing
    confirm.visible = active and not pending_order.is_empty()
    confirm.text = "CONFIRMAR ATAQUE" if pending_order.begins_with("attack:") else "CONFIRMAR MOVIMIENTO"
    cancel.visible = confirm.visible
    pass_turn.visible = active and not choosing
    pass_turn.disabled = confirm.visible
    restart.visible = not mission.is_empty()
    var view: Dictionary = mission if not mission.is_empty() else mission_rules.start()
    board.markers = briefing["markers"].duplicate()
    if briefing.has("dynamic_markers"):
        board.markers.merge(briefing["dynamic_markers"].call(view))
    board.attack_tiles = {}
    if active and not choosing and briefing.has("coverage"):
        board.attack_tiles = briefing["coverage"].call(view,selected,pending if pending_order.begins_with("move:") else Vector2i(-1,-1))
    board.set_snapshot(_public_view(view),selected,pending,mission_rules.reachable(view,selected) if active and not choosing else {},active and not choosing)
    zoom_button.visible = board.grid().x > 10
    status_label.visible = not mission.is_empty() or begin.disabled
    if mission.is_empty():
        status_label.text = briefing["locked"] if begin.disabled else ""
        _sync_radio_log()
        return
    var previous_message := radio.text
    match mission["status"]:
        "won":
            status_label.text = briefing["victory"]
        "lost":
            status_label.text = "DERROTA · "+briefing["failures"][mission["failure"]]
        "active":
            status_label.text = mission_rules.progress_text(mission)
            for unit in mission["field"]["units"]:
                if unit["id"] == selected:
                    status_label.text += "\n%s · %d PV · %d munición" % [Roles.label(unit["role"]),unit["hp"],unit["ammo"]]
                    if unit.has("fuel"):
                        status_label.text += " · %d combustible" % unit["fuel"]
    if mission["status"] == "won" and briefing.has("closing"):
        radio.text = briefing["closing"].call(mission)
    elif not mission["events_seen"].is_empty():
        radio.text = briefing["events"][mission["events_seen"].back()]
    else:
        radio.text = briefing["opening"]
    _sync_radio_log()
    if previous_message != radio.text:
        briefing_scroll.scroll_vertical = 0

func _zoom() -> void:
    board.toggle_zoom()
    zoom_button.text = "VISTA GENERAL" if board.magnification > 1.0 else "ACERCAR"

func _public_view(state: Dictionary) -> Dictionary:
    return briefing["presentation"].call(state) if briefing.has("presentation") else state

func _campaign_resolved() -> bool:
    if briefing.has("campaign_resolved"):
        return briefing["campaign_resolved"].call(mission)
    return mission.get("status") == "won"

func _back() -> void:
    var chapter: int = int(str(mission_rules.CHAPTER).trim_prefix("C"))
    get_tree().set_meta("tarvoka_return_to_story",mini(50,chapter+1) if _campaign_resolved() else chapter)
    get_tree().change_scene_to_file.call_deferred("res://scenes/Main.tscn")
