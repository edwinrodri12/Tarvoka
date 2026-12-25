extends Control

const RadioLog = preload("res://scripts/ui/CampaignRadioLog.gd")
const CheckpointReview = preload("res://scripts/ui/CampaignCheckpointReview.gd")
const Mission = preload("res://scripts/core/CampaignHarborMission.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Store = preload("res://scripts/core/CampaignHarborStore.gd")
const SupplyStore = preload("res://scripts/core/CampaignLogisticsStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Board = preload("res://scripts/ui/CampaignHarborBoard.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Navigation = preload("res://scripts/ui/CampaignNavigation.gd")
const Shell = preload("res://scripts/ui/CampaignBattleShell.gd")
const Level = preload("res://scripts/core/CampaignLevel.gd")
const Tape = preload("res://scripts/core/ActionTape.gd")
const TERMS := "Defiende PASO durante 12 turnos. Las patrullas tienen combustible y munición limitados."
const Style = preload("res://scripts/ui/VisualStyle.gd")

const ACTION_LABELS := {
    "move":"NAVEGAR","relief":"INSPECCIONAR","inspect":"IDENTIFICAR",
    "intercept":"INTERCEPTAR","attack":"ABRIR FUEGO"
}
const FAILURES := {
    "port":"La embarcación armada alcanzó la bocana.",
    "patrols":"Las dos patrullas quedaron fuera de servicio.",
    "deadline":"Venció el plazo de entrada del carguero."
}

var checkpoint_path: String = Store.DEFAULT_PATH
var completion_path: String = Access.C07_ARCHIVE
var c06_path: String = SupplyStore.DEFAULT_PATH
var c06_archive: String = Access.C06_ARCHIVE

var mission: Dictionary = {}
var report: Dictionary = {}
var selected := ""
var pending := Vector2i(-1,-1)
var orders: Array[String] = []
var board: Control
var progress: Label
var terms_label: Label
var dialogue: Label
var radio_history: RadioLog
var notice: Label
var begin_button: Button
var end_button: Button
var reset_button: Button
var action_buttons: Array[Button] = []
var cancel_button: Button
var policy: HBoxContainer
var reset_dialog: ConfirmationDialog
var recovery_dialog: CheckpointReview
var shell: Shell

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
    var layout := VBoxContainer.new()
    margin.add_child(layout)
    var header := HBoxContainer.new()
    layout.add_child(header)
    var crest := TextureRect.new()
    crest.texture = Style.emblem_texture(6)
    crest.custom_minimum_size = Vector2(48,48)
    crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    header.add_child(crest)
    var title := _label(header,"07 · UN PUERTO CERRADO",24)
    title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    var return_button := _button(header,"VOLVER",_back)

    var columns := HBoxContainer.new()
    columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
    columns.add_theme_constant_override("separation",10)
    layout.add_child(columns)
    board = Board.new()
    board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    board.size_flags_vertical = Control.SIZE_EXPAND_FILL
    columns.add_child(board)
    board.cell_pressed.connect(_cell_pressed)

    var sidebar := PanelContainer.new()
    sidebar.custom_minimum_size.x = 320
    columns.add_child(sidebar)
    var panel := VBoxContainer.new()
    panel.add_theme_constant_override("separation",5)
    sidebar.add_child(panel)
    var scroll := ScrollContainer.new()
    scroll.follow_focus = true
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    panel.add_child(scroll)
    var intel := VBoxContainer.new()
    intel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    scroll.add_child(intel)
    _label(intel,"DOMINIO TURQUESA",13).add_theme_color_override("font_color",Chrome.GOLD)
    _label(intel,"Identifica ambos contactos, detén la embarcación armada y abre paso a la ayuda. Para interceptar sin abrir fuego, sitúa las dos patrullas junto al contacto confirmado.",16)
    terms_label = _label(intel,TERMS,14)
    var evidence: Dictionary = Ledger.record_for(6,SupplyStore.load(c06_path),SupplyStore.load(c06_archive))
    if not evidence.is_empty():
        var copied: bool = "c06_documentos_duplicados" in evidence["flags"]
        var context := "Solar envió combustible y conservó una copia del registro de mantenimiento." if copied else "Solar priorizó el suministro. El registro completo sigue pendiente."
        _label(intel,context,14).add_theme_color_override("font_color",Chrome.MUTED)
    progress = _label(intel,"",16)
    dialogue = _label(intel,"COMANDANCIA: Inspeccionamos primero. La orden era proteger nuestra costa, no dejarla sin comida.",15)
    radio_history = RadioLog.new()
    radio_history.name = "HistorialRadio"
    intel.add_child(radio_history)
    radio_history.configure("COMANDANCIA: Inspeccionamos primero. La orden era proteger nuestra costa, no dejarla sin comida.",Mission.EVENTS)
    notice = _label(panel,"",14)
    notice.add_theme_color_override("font_color",Chrome.GOLD)
    begin_button = _button(panel,"INICIAR PATRULLA",_begin)
    policy = HBoxContainer.new()
    panel.add_child(policy)
    _button(policy,"REINSPECCIONAR",_apply.bind("rigorous"))
    _button(policy,"ESCOLTAR",_apply.bind("escort"))
    var actions := HBoxContainer.new()
    panel.add_child(actions)
    for i in range(2):
        action_buttons.append(_button(actions,"",_choose_order.bind(i)))
    var footer := HBoxContainer.new()
    panel.add_child(footer)
    cancel_button = _button(footer,"CANCELAR",_cancel)
    end_button = _button(footer,"FIN DE TURNO",_apply.bind("end"))
    reset_button = _button(footer,"REINICIAR",_ask_restart)
    reset_dialog = ConfirmationDialog.new()
    reset_dialog.title = "Reiniciar la patrulla"
    Chrome.style_confirmation(reset_dialog,"Reiniciar misión","Cancelar","danger")
    reset_dialog.dialog_text = "Se reemplazará el avance de esta misión."
    reset_dialog.confirmed.connect(_restart)
    add_child(reset_dialog)
    recovery_dialog = CheckpointReview.new()
    recovery_dialog.confirmed.connect(_replace_unreadable_checkpoint)
    recovery_dialog.canceled.connect(_cancel_recovery)
    add_child(Navigation.new(_back, _cancel_for_system_back, [recovery_dialog, reset_dialog]))
    add_child(recovery_dialog)
    shell = Shell.new({"title":title.text,"faction":6,"board":board,"native":board.native_board,
        "side":sidebar,"briefing":scroll,"legacy":margin,"back":return_button,
        "archive":[reset_button],"resync":_refresh,"begin":_begin,"mission":func() -> Dictionary: return mission,"again":_restart,
        "saved":func() -> bool: return mission.is_empty() and not report.get("state",{}).is_empty(),
        "resolved":func() -> bool: return mission.get("status") == "won","lost":func() -> bool: return mission.get("status") == "lost",
        "status":func() -> String: return progress.text,
        "radio":func() -> String: return dialogue.text,
        "waiting":func() -> bool: return mission.get("status") != "active" or policy.visible})
    add_child(shell)

    report = CheckpointReview.read_report(checkpoint_path, Store.load_report)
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

func _present_checkpoint() -> void:
    CheckpointReview.present(report,begin_button,notice,"INICIAR PATRULLA","REANUDAR PATRULLA","REVISAR PATRULLA")

func _checkpoint_unchanged() -> bool:
    var current: Dictionary = CheckpointReview.read_report(checkpoint_path, Store.load_report)
    if current == report:
        return true
    report = current
    _present_checkpoint()
    notice.text = "El guardado cambió. Revisa la opción disponible antes de continuar.\n"+notice.text
    _refresh()
    return false

func _begin() -> void:
    if not mission.is_empty() or not Access.can_start_c07(c06_path,c06_archive,checkpoint_path,completion_path) or recovery_dialog.pending:
        return
    if not _checkpoint_unchanged():
        return
    if not report["state"].is_empty():
        mission = report["state"]
        notice.text = "Reanudada desde la copia anterior." if report["recovered"] else ""
        _update_archive()
        _refresh()
    elif report.get("exists",false):
        recovery_dialog.request()
    else:
        _restart()

func _cancel_recovery() -> void:
    if recovery_dialog.consume():
        notice.text = "Inicio cancelado. El guardado no se ha modificado."

func _replace_unreadable_checkpoint() -> void:
    if not recovery_dialog.consume():
        return
    if not mission.is_empty() or not Access.can_start_c07(c06_path,c06_archive,checkpoint_path,completion_path) or not _checkpoint_unchanged():
        return
    if report["state"].is_empty() and report.get("exists",false):
        _restart(true)

func _ask_restart() -> void:
    reset_dialog.popup_centered()

func _restart(replace_unreadable: bool = false) -> void:
    if mission.is_empty():
        if not Access.can_start_c07(c06_path,c06_archive,checkpoint_path,completion_path) or not _checkpoint_unchanged():
            return
        if not report["state"].is_empty() or (report.get("exists",false) and not replace_unreadable):
            return
    # The replay slot can only be replaced after preserving an earned result.
    if not mission.is_empty() and not _update_archive():
        return
    var fresh: Dictionary = Level.open(Mission.start(),Level.Difficulty.preferred(),Mission.CHAPTER)
    if not Store.save(fresh,checkpoint_path):
        notice.text = "No se pudo guardar el inicio. Inténtalo de nuevo."
        return
    mission = fresh
    recovery_dialog.pending = false
    radio_history.reset()
    selected = ""
    notice.text = ""
    _cancel()

func _update_archive() -> bool:
    if mission.get("status") != "won" or Access.remember_c07(mission,completion_path):
        return true
    notice.text = "Victoria guardada. El archivo de campaña requiere otro intento."
    return false

func _cell_pressed(cell: Vector2i) -> void:
    if mission.get("status") != "active":
        return
    orders.clear()
    pending = cell
    for unit in mission["field"]["units"]:
        if unit["hp"] <= 0 or unit["pos"] != cell:
            continue
        if unit["faction"] == 0:
            selected = unit["id"]
            pending = Vector2i(-1,-1)
        elif not selected.is_empty():
            _stage("inspect:"+selected)
            _stage("intercept:"+selected)
            _stage("attack:"+selected)
        _refresh()
        return
    if not selected.is_empty():
        if cell == Mission.convoy_cell(mission):
            _stage("relief:"+selected)
        else:
            _stage(Mission.move_order(selected,cell))
    _refresh()

func _stage(command: String) -> void:
    if Mission.act(mission,command)["valid"]:
        orders.append(command)

func _choose_order(index: int) -> void:
    if index < orders.size():
        _apply(orders[index])

func _apply(command: String) -> void:
    Tape.begin()
    var result: Dictionary = Mission.act(mission,command)
    var steps: Array = Tape.end()
    if not result["valid"]:
        return
    var next: Dictionary = result["state"]
    if not Store.save(next,checkpoint_path):
        notice.text = "No se pudo guardar la orden. Puedes volver a intentarlo."
        return
    mission = next
    notice.text = ""
    _update_archive()
    board.tell(steps)
    _cancel()

func _cancel() -> void:
    pending = Vector2i(-1,-1)
    orders.clear()
    _refresh()

func _refresh() -> void:
    _refresh_mission()
    notice.visible = not notice.text.is_empty()
    shell.sync()

func _refresh_mission() -> void:
    radio_history.sync_state(mission)
    terms_label.text = Level.say(TERMS,Level.Difficulty.preferred() if mission.is_empty() else Level.of(mission),Mission.CHAPTER)
    var active: bool = mission.get("status") == "active"
    begin_button.visible = mission.is_empty()
    begin_button.disabled = not Access.can_start_c07(c06_path,c06_archive,checkpoint_path,completion_path) if mission.is_empty() else true
    end_button.visible = active
    end_button.disabled = not orders.is_empty()
    reset_button.visible = not mission.is_empty()
    cancel_button.visible = active and not orders.is_empty()
    policy.visible = active and not mission["inspector"].is_empty() and mission["method"].is_empty()
    for i in range(action_buttons.size()):
        action_buttons[i].visible = active and i < orders.size()
        if action_buttons[i].visible:
            action_buttons[i].text = ACTION_LABELS[orders[i].get_slice(":",0)]
    var view: Dictionary = mission if not mission.is_empty() else Mission.start()
    board.set_snapshot(view,selected,pending,Mission.reachable(view,selected) if active else {},active)
    if mission.is_empty():
        progress.text = "Completa el capítulo 06 para abrir el puerto." if begin_button.disabled else ""
        return
    match mission["status"]:
        "won":
            progress.text = "VICTORIA · PATRULLERO DESBLOQUEADO"
        "lost":
            progress.text = "DERROTA · "+FAILURES[mission["failure"]]
        "active":
            progress.text = "Turno %d/%d · Carguero %d/%d" % [mission["turn"],Level.limit(mission,Mission.LIMIT,Mission.CHAPTER),mission["convoy_step"],Mission.COURSE.size()-1]
            for unit in mission["field"]["units"]:
                if unit["id"] == selected:
                    progress.text += "\n%s · %d PV · %d combustible · %d disparos" % [selected,unit["hp"],unit["fuel"],unit["ammo"]]
    if not mission["events_seen"].is_empty():
        dialogue.text = Mission.EVENTS[mission["events_seen"].back()]
    else:
        dialogue.text = "CAPITANÍA: Toca una patrulla y luego una casilla azul o un contacto adyacente."

func _back() -> void:
    get_tree().set_meta("tarvoka_return_to_story",8 if mission.get("status") == "won" else 7)
    get_tree().change_scene_to_file.call_deferred("res://scenes/Main.tscn")

func _cancel_for_system_back() -> bool:
    if shell.go_back():
        return true
    if pending == Vector2i(-1,-1):
        return false
    _cancel()
    return true
