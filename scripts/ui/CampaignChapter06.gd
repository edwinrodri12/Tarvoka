extends Control
class_name TarvokaChapter06Screen

const RadioLog = preload("res://scripts/ui/CampaignRadioLog.gd")
const CheckpointReview = preload("res://scripts/ui/CampaignCheckpointReview.gd")
const Mission = preload("res://scripts/core/CampaignLogisticsMission.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Orders = preload("res://scripts/core/CampaignLogisticsOrders.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Store = preload("res://scripts/core/CampaignLogisticsStore.gd")
const EvacuationStore = preload("res://scripts/core/CampaignEvacuationStore.gd")
const Board = preload("res://scripts/ui/CampaignLogisticsBoard.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Navigation = preload("res://scripts/ui/CampaignNavigation.gd")
const Shell = preload("res://scripts/ui/CampaignBattleShell.gd")
const Level = preload("res://scripts/core/CampaignLevel.gd")
const Tape = preload("res://scripts/core/ActionTape.gd")
const TERMS := "16 turnos · Reservas finitas · Evita el alcance rival"
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")

var checkpoint_path: String = Store.DEFAULT_PATH
var c05_path: String = EvacuationStore.DEFAULT_PATH
var archive_path: String = Access.C05_ARCHIVE
var completion_path: String = Access.C06_ARCHIVE
var mission: Dictionary = {}
var view: Dictionary = {}
var report: Dictionary = {}
var selected := ""
var pending := Vector2i(-1,-1)
var reachable: Dictionary = {}
var board: Control
var columns: BoxContainer
var prior_context_label: Label
var progress_label: Label
var terms_label: Label
var objective_label: Label
var dialogue_label: Label
var radio_history: RadioLog
var notice_label: Label
var selection_label: Label
var begin_button: Button
var confirm_button: Button
var cancel_button: Button
var end_button: Button
var mode_button: Button
var copy_button: Button
var priority_button: Button
var supply_mode := false
var pending_supply := ""
var pending_attack := false
var restart_button: Button
var restart_dialog: ConfirmationDialog
var recovery_dialog: CheckpointReview
var action_footer: VBoxContainer
var sidebar_scroll: ScrollContainer
var shell: Shell

func _ready() -> void:
    theme = Chrome.create_theme()
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
    frame.add_theme_constant_override("separation",8)
    margin.add_child(frame)
    var header := HBoxContainer.new()
    header.add_theme_constant_override("separation",10)
    frame.add_child(header)
    var crest := TextureRect.new()
    crest.texture = Style.emblem_texture(3)
    crest.custom_minimum_size = Vector2(50,50)
    crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    header.add_child(crest)
    var title_box := VBoxContainer.new()
    title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    header.add_child(title_box)
    var kicker := _label(title_box,"CONFEDERACIÓN SOLAR  /  RED DE MERIDIAN",12)
    kicker.add_theme_color_override("font_color",Chrome.GOLD)
    _label(title_box,"06 · INFORME INCOMPLETO",21)
    var return_button := _button(header,"VOLVER",_back)
    columns = BoxContainer.new()
    columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
    columns.add_theme_constant_override("separation",10)
    frame.add_child(columns)
    board = Board.new()
    board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    board.size_flags_vertical = Control.SIZE_EXPAND_FILL
    board.size_flags_stretch_ratio = 1.8
    columns.add_child(board)
    board.cell_pressed.connect(_cell_pressed)
    var sidebar := PanelContainer.new()
    sidebar.custom_minimum_size.x = 300
    sidebar.size_flags_vertical = Control.SIZE_EXPAND_FILL
    sidebar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    columns.add_child(sidebar)
    var sidebar_layout := VBoxContainer.new()
    sidebar_layout.add_theme_constant_override("separation",6)
    sidebar.add_child(sidebar_layout)
    var scroll := ScrollContainer.new()
    scroll.follow_focus = true
    sidebar_scroll = scroll
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    sidebar_layout.add_child(scroll)
    var panel := VBoxContainer.new()
    panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    panel.add_theme_constant_override("separation",8)
    scroll.add_child(panel)
    progress_label = _label(panel,"",19)
    progress_label.add_theme_color_override("font_color",Chrome.GOLD)
    objective_label = _label(panel,"Abastece los equipos A y B con el camión. Reserva combustible para regresar a BASE. Las reservas no se reponen durante la misión.",16)
    terms_label = _label(panel,TERMS,13)
    prior_context_label = _label(panel,Ledger.supply_briefing(EvacuationStore.load(c05_path),EvacuationStore.load(archive_path)),14)
    prior_context_label.add_theme_color_override("font_color",Chrome.MUTED)
    prior_context_label.visible = not prior_context_label.text.is_empty()
    selection_label = _label(panel,"",15)
    dialogue_label = _label(panel,"COMANDANCIA: Salvar vidas primero. Después hablaremos de firmas.",15)
    radio_history = RadioLog.new()
    radio_history.name = "HistorialRadio"
    panel.add_child(radio_history)
    radio_history.configure("COMANDANCIA: Salvar vidas primero. Después hablaremos de firmas.",Mission.EVENTS)
    dialogue_label.add_theme_color_override("font_color",Chrome.MUTED)
    notice_label = _label(panel,"",14)
    notice_label.add_theme_color_override("font_color",Chrome.GOLD)
    _label(panel,"T: camión · G: escolta · A/B: equipos · H: puesto rival. Azul: movimiento; turquesa: suministro; borde naranja: alcance rival.",12)
    # Keep essential controls visible even when the narrative panel scrolls.
    action_footer = VBoxContainer.new()
    action_footer.add_theme_constant_override("separation",5)
    sidebar_layout.add_child(action_footer)
    begin_button = _button(action_footer,"INICIAR SUMINISTRO",_begin,"primary")
    var orders := HBoxContainer.new()
    action_footer.add_child(orders)
    confirm_button = _button(orders,"CONFIRMAR",_confirm,"primary")
    cancel_button = _button(orders,"CANCELAR",_cancel)
    mode_button = _button(action_footer,"ABASTECER",_toggle_mode)
    var decisions := HBoxContainer.new()
    action_footer.add_child(decisions)
    copy_button = _button(decisions,"COPIAR REG.",_decide.bind("copied"))
    priority_button = _button(decisions,"PRIORIZAR",_decide.bind("priority"))
    for button in [copy_button,priority_button]:
        button.add_theme_font_size_override("font_size",14)
        button.custom_minimum_size.x = 92
    end_button = _button(action_footer,"TERMINAR TURNO",_end_turn)
    restart_button = _button(action_footer,"REINICIAR MISIÓN",_ask_restart)
    restart_dialog = ConfirmationDialog.new()
    restart_dialog.title = "Reiniciar suministro"
    Chrome.style_confirmation(restart_dialog,"Reiniciar capítulo","Cancelar","danger")
    restart_dialog.dialog_text = "Se reemplazará solo el avance de esta misión. Los capítulos completados y las partidas libres no se modificarán."
    restart_dialog.confirmed.connect(_restart_confirmed)
    add_child(restart_dialog)
    recovery_dialog = CheckpointReview.new()
    recovery_dialog.confirmed.connect(_replace_unreadable_checkpoint)
    recovery_dialog.canceled.connect(_cancel_recovery)
    add_child(Navigation.new(_back, _cancel_for_system_back, [recovery_dialog, restart_dialog]))
    add_child(recovery_dialog)
    # Warnings stay in sight when the briefing is closed.
    notice_label.reparent(action_footer)
    action_footer.move_child(notice_label,0)
    shell = Shell.new({"title":"06 · INFORME INCOMPLETO","faction":3,"board":board,"native":board.native_board,
        "side":sidebar,"briefing":sidebar_scroll,"legacy":margin,"back":return_button,
        "archive":[restart_button],"resync":_refresh,"status":_shell_status,"mission":func() -> Dictionary: return mission,"again":_new_mission,
        "saved":func() -> bool: return mission.is_empty() and not report.get("state",{}).is_empty(),"begin":_begin,"resolved":func() -> bool: return mission.get("status") == "completed","lost":func() -> bool: return mission.get("status") == "failed",
        "radio":func() -> String: return dialogue_label.text,
        "waiting":func() -> bool: return not _active()})
    add_child(shell)
    get_viewport().size_changed.connect(_layout)
    _layout()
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

func _button(parent: Node, value: String, handler: Callable, variant: String = "secondary") -> Button:
    var button := Button.new()
    button.text = value
    button.custom_minimum_size.y = 48
    button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    Chrome.emphasize(button,variant)
    button.pressed.connect(handler)
    parent.add_child(button)
    return button

func _layout() -> void:
    if columns == null:
        return
    var bounds: Vector2 = get_viewport_rect().size
    columns.vertical = bounds.y > bounds.x
    board.custom_minimum_size = Vector2(300,maxf(240,bounds.y*0.42)) if columns.vertical else Vector2(300,240)

func _allowed() -> bool:
    return Access.can_start_c06(c05_path,archive_path,checkpoint_path,completion_path)

func _completed(state: Dictionary) -> bool:
    return Mission.available_unlocks(state) == ["G16"]

func _remember_completion(state: Dictionary) -> bool:
    return checkpoint_path != completion_path and Access.remember_c06(state,completion_path)

func _present_checkpoint() -> void:
    CheckpointReview.present(report,begin_button,notice_label,"INICIAR SUMINISTRO","REANUDAR SUMINISTRO","REVISAR MISIÓN")

func _checkpoint_unchanged() -> bool:
    var current: Dictionary = CheckpointReview.read_report(checkpoint_path, Store.load_report)
    if current == report:
        return true
    report = current
    _present_checkpoint()
    notice_label.text = "El guardado cambió. Revisa la opción disponible antes de continuar.\n"+notice_label.text
    _refresh()
    return false

func _begin() -> void:
    if not mission.is_empty() or not _allowed() or recovery_dialog.pending:
        return
    if not _checkpoint_unchanged():
        return
    if not report["state"].is_empty():
        mission = report["state"]
        notice_label.text = "Copia anterior recuperada." if report["recovered"] else "Misión reanudada."
        _restore_dialogue()
        _refresh()
    elif report.get("exists",false):
        recovery_dialog.request()
    else:
        _new_mission()

func _cancel_recovery() -> void:
    if recovery_dialog.consume():
        notice_label.text = "Inicio cancelado. El guardado no se ha modificado."

func _replace_unreadable_checkpoint() -> void:
    if not recovery_dialog.consume():
        return
    if not mission.is_empty() or not _allowed() or not _checkpoint_unchanged():
        return
    if report["state"].is_empty() and report.get("exists",false):
        _new_mission(true)

func _new_mission(replace_unreadable: bool = false) -> void:
    if mission.is_empty():
        if not _allowed() or not _checkpoint_unchanged():
            return
        if not report["state"].is_empty() or (report.get("exists",false) and not replace_unreadable):
            return
    if not _allowed():
        return
    if _completed(mission):
        if not _remember_completion(mission):
            notice_label.text = "No se pudo preservar la misión completada. No se reinició."
            return
    var fresh: Dictionary = Level.open(Mission.start(),Level.Difficulty.preferred(),Mission.CHAPTER)
    if fresh.is_empty() or not Store.save(fresh,checkpoint_path):
        notice_label.text = "No se pudo guardar el inicio. Vuelve a intentarlo."
        return
    mission = fresh
    recovery_dialog.pending = false
    radio_history.reset()
    selected = ""
    pending = Vector2i(-1,-1)
    pending_attack = false
    pending_supply = ""
    supply_mode = false
    dialogue_label.text = "COMANDANCIA: Salvar vidas primero. Después hablaremos de firmas."
    notice_label.text = "Suministro iniciado. Guardado independiente."
    _refresh()

func _restore_dialogue() -> void:
    var events: Array = mission.get("events_seen",[])
    if not events.is_empty():
        dialogue_label.text = "RADIO: "+str(Mission.EVENTS[events.back()])

func _active() -> bool:
    return not mission.is_empty() and mission.get("status") == "active"

func _compute_reachable() -> Dictionary:
    if not _active() or selected.is_empty():
        return {}
    if supply_mode:
        var cells := {}
        var services: Dictionary = Orders.supplies(mission)
        for unit in view["field"]["units"]:
            if services.has(unit["id"]):
                cells[unit["pos"]] = 0
        return cells
    return Orders.movement(mission,selected)

func _staged() -> bool:
    return pending.x >= 0 or pending_attack or not pending_supply.is_empty()

func _cell_pressed(cell: Vector2i) -> void:
    if not _active() or not Rules.inside(cell,view["field"]["terrain"]):
        return
    pending_attack = false
    pending_supply = ""
    pending = Vector2i(-1,-1)
    if supply_mode:
        var services: Dictionary = Orders.supplies(mission)
        for unit in view["field"]["units"]:
            if unit["pos"] == cell and services.has(unit["id"]):
                pending_supply = unit["id"]
                pending = cell
                notice_label.text = "Entrega preparada. Revisa las reservas y confirma."
                _refresh()
                return
        notice_label.text = "No hay una entrega disponible en esta casilla."
        _refresh()
        return
    for unit in view["field"]["units"]:
        if unit["hp"] <= 0 or unit["pos"] != cell:
            continue
        if unit["id"] == Mission.TRUCK or unit["id"] in Mission.GUARDS:
            selected = str(unit["id"])
            _refresh()
            return
        if unit["id"] == Mission.HOSTILE and not Orders.attack_preview(mission,selected).is_empty():
            pending_attack = true
            notice_label.text = "Ataque preparado. Revisa la previsión y confirma."
            _refresh()
            return
    if reachable.has(cell):
        pending = cell
        notice_label.text = "Movimiento preparado."
    else:
        notice_label.text = "Casilla no disponible."
    _refresh()

func _toggle_mode() -> void:
    if not _active() or _staged() or selected != Mission.TRUCK:
        return
    if not supply_mode and Orders.supplies(mission).is_empty():
        return
    supply_mode = not supply_mode
    pending = Vector2i(-1,-1)
    pending_attack = false
    pending_supply = ""
    _refresh()

func _decide(choice: String) -> void:
    if _active() and not _staged() and choice in Orders.decisions(mission):
        Tape.begin()
        _apply(Mission.decide(mission,choice),true)

func _apply(action: Dictionary,keep_selection: bool = false) -> bool:
    var steps: Array = Tape.end()
    if not action.get("valid",false):
        notice_label.text = "Orden no válida. No se modificó la misión."
        return false
    var next: Dictionary = action["state"]
    if not Store.save(next,checkpoint_path):
        notice_label.text = "No se guardó la orden. Tu estado anterior sigue intacto."
        return false
    mission = next
    if not keep_selection:
        selected = ""
    pending = Vector2i(-1,-1)
    pending_attack = false
    pending_supply = ""
    supply_mode = false
    notice_label.text = "Avance guardado."
    if _completed(mission):
        if not _remember_completion(mission):
            notice_label.text = "Misión guardada; no se pudo archivar el desbloqueo. No reinicies sin preservarlo."
    _restore_dialogue()
    board.tell(steps)
    _refresh()
    return true

func _confirm() -> void:
    if not _active():
        return
    if pending_attack and not Orders.attack_preview(mission,selected).is_empty():
        Tape.begin()
        _apply(Mission.attack(mission,selected,Mission.HOSTILE))
    elif supply_mode and not pending_supply.is_empty() and Orders.supplies(mission).has(pending_supply):
        Tape.begin()
        _apply(Mission.supply(mission,pending_supply))
    elif not supply_mode and reachable.has(pending):
        Tape.begin()
        _apply(Mission.move(mission,selected,pending),true)

func _cancel() -> void:
    selected = ""
    pending = Vector2i(-1,-1)
    pending_attack = false
    pending_supply = ""
    supply_mode = false
    _refresh()

func _end_turn() -> void:
    if _active() and not _staged():
        Tape.begin()
        var result: Dictionary = Mission.end_turn(mission)
        if _apply(result):
            for event in result["events"]:
                if event["id"] == "enemy_attack":
                    dialogue_label.text = "RADIO: "+event["text"]

func _ask_restart() -> void:
    if not mission.is_empty() and DisplayServer.get_name() != "headless":
        restart_dialog.popup_centered()

func _restart_confirmed() -> void:
    if not mission.is_empty():
        _new_mission()

func _back() -> void:
    get_tree().set_meta("tarvoka_return_to_story",7 if mission.get("status") == "completed" else 6)
    get_tree().change_scene_to_file.call_deferred("res://scenes/Main.tscn")

func _refresh() -> void:
    radio_history.sync_state(mission)
    var started: bool = not mission.is_empty()
    view = Mission.observed(mission if started else Level.open(Mission.start(),Level.Difficulty.preferred(),Mission.CHAPTER))
    if view.is_empty():
        return
    var active: bool = _active()
    var services: Dictionary = Orders.supplies(mission) if active else {}
    if supply_mode and (selected != Mission.TRUCK or services.is_empty()):
        supply_mode = false
        pending_supply = ""
        pending = Vector2i(-1,-1)
    reachable = _compute_reachable()
    board.set_supply_mode(supply_mode)
    var marked: Vector2i = pending
    if pending_attack:
        for unit in view["field"]["units"]:
            if unit["id"] == Mission.HOSTILE:
                marked = unit["pos"]
    board.set_snapshot(view,selected,marked,reachable,active)
    var truck: Dictionary = {}
    for unit in view["field"]["units"]:
        if unit["id"] == Mission.TRUCK:
            truck = unit
            break
    terms_label.text = Level.say(TERMS,Level.of(mission) if started else Level.Difficulty.preferred(),Mission.CHAPTER)
    progress_label.text = "Turno %d/%d · Combustible %d" % [view["turn"],view["limit"],truck["fuel"]]
    var choice_text: String = "PENDIENTE" if view["decision"].is_empty() else ("COPIADO" if view["decision"] == "copied" else "PRIORIDAD")
    objective_label.text = "Entregas: %d/2 · Registro: %s\nCarga: %d munición / %d combustible\nReserva necesaria: %d / %d\nRegreso: mínimo %d combustible" % [
        view["delivered"].size(),choice_text,truck["supply_ammo"],truck["supply_fuel"],
        view["remaining"]["ammo"],view["remaining"]["fuel"],view["return_fuel_min"]]
    if truck["fuel"] < view["return_fuel_min"]:
        objective_label.text += "\nADVERTENCIA: combustible insuficiente."
    if started and mission["status"] == "completed":
        progress_label.text = "MISIÓN COMPLETADA · Vehículo logístico"
    elif started and mission["status"] == "failed":
        var failures := {"timeout":"Plazo agotado","truck_lost":"Camión destruido","team_lost":"Equipo perdido","insufficient_supplies":"Reservas insuficientes","stranded":"Sin combustible"}
        progress_label.text = "MISIÓN INCOMPLETA · "+str(failures.get(view["failure"],"Sin suministro"))
    selection_label.text = "Selecciona el camión o una escolta." if active else "Abastece ambos equipos y vuelve a la base."
    for unit in view["field"]["units"]:
        if unit["id"] == selected and unit["faction"] == 0:
            var availability: String = "Acción consumida" if unit["acted"] else ("Puede actuar" if unit.get("moved",false) else "Movimiento %d" % unit["move_points"])
            selection_label.text = "%s · %s" % [Roles.label(unit["role"]),availability]
            if unit["id"] == Mission.TRUCK:
                selection_label.text += " · Combustible %d" % unit["fuel"]
            else:
                selection_label.text += " · Munición %d" % unit["ammo"]
    var forecast: Dictionary = Orders.attack_preview(mission,selected) if active and pending_attack else {}
    if not forecast.is_empty():
        selection_label.text += "\nDaño %d · Contraataque máximo %d" % [forecast["damage"],forecast["max_counter"]]
    var delivery: Dictionary = services.get(pending_supply,{})
    if not delivery.is_empty():
        selection_label.text += "\nTransferir: %d munición / %d combustible" % [delivery["ammo"],delivery["fuel"]]
        if delivery["risks_delivery"]:
            selection_label.text += "\nADVERTENCIA: esta orden agota la reserva obligatoria."
    if active and selected == Mission.TRUCK and not supply_mode and pending.x >= 0:
        var advice: Dictionary = Orders.fuel_advice(mission,pending)
        if not advice.is_empty():
            selection_label.text += "\nCoste %d · Restan %d · Regreso mín. %d" % [advice["cost"],advice["fuel_after"],advice["return_min"]]
            if advice["below_return_min"]:
                selection_label.text += "\nADVERTENCIA: reserva de regreso insuficiente."
            if advice["in_hostile_range"]:
                selection_label.text += "\nADVERTENCIA: destino dentro del alcance rival."
    begin_button.visible = not started
    begin_button.disabled = not _allowed() if not started else true
    if not started and begin_button.disabled:
        notice_label.text = "Completa el capítulo 05 para iniciar este suministro."
    confirm_button.text = "ATACAR" if pending_attack else ("ENTREGAR" if supply_mode else "CONFIRMAR")
    confirm_button.disabled = not active or (forecast.is_empty() if pending_attack else (delivery.is_empty() if supply_mode else not reachable.has(pending)))
    cancel_button.disabled = not active or selected.is_empty()
    end_button.disabled = not active or _staged()
    mode_button.text = "MOVER" if supply_mode else "ABASTECER"
    mode_button.disabled = not active or _staged() or selected != Mission.TRUCK or (not supply_mode and services.is_empty())
    var choices: Array = Orders.decisions(mission) if active else []
    copy_button.disabled = not active or _staged() or not "copied" in choices
    priority_button.disabled = not active or _staged() or not "priority" in choices
    copy_button.get_parent().visible = active and view["delivered"].size() == 1 and view["decision"].is_empty()
    restart_button.disabled = not started
    confirm_button.get_parent().visible = active
    mode_button.visible = active
    end_button.visible = active
    restart_button.visible = started
    notice_label.visible = not notice_label.text.is_empty()
    shell.sync()

func _shell_status() -> String:
    var line: String = progress_label.text
    return line+"\n"+selection_label.text if _active() and not selected.is_empty() else line

func _cancel_for_system_back() -> bool:
    if shell.go_back():
        return true
    if pending == Vector2i(-1,-1):
        return false
    _cancel()
    return true
