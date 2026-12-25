extends Control
class_name TarvokaChapter04Screen

const RadioLog = preload("res://scripts/ui/CampaignRadioLog.gd")
const CheckpointReview = preload("res://scripts/ui/CampaignCheckpointReview.gd")
const Mission = preload("res://scripts/core/CampaignConvoyMission.gd")
const Orders = preload("res://scripts/core/CampaignConvoyOrders.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Store = preload("res://scripts/core/CampaignConvoyStore.gd")
const RescueStore = preload("res://scripts/core/CampaignRescueStore.gd")
const Board = preload("res://scripts/ui/CampaignConvoyBoard.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Navigation = preload("res://scripts/ui/CampaignNavigation.gd")
const Shell = preload("res://scripts/ui/CampaignBattleShell.gd")
const Level = preload("res://scripts/core/CampaignLevel.gd")
const Tape = preload("res://scripts/core/ActionTape.gd")
const TERMS := "14 turnos · Combate solo contra blindaje identificado"
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")

var checkpoint_path: String = Store.DEFAULT_PATH
var c03_path: String = RescueStore.DEFAULT_PATH
var archive_path: String = Access.C03_ARCHIVE
var completion_path: String = Access.C04_ARCHIVE
var mission: Dictionary = {}
var view: Dictionary = {}
var report: Dictionary = {}
var selected := ""
var pending := Vector2i(-1,-1)
var reachable: Dictionary = {}
var board: Control
var columns: BoxContainer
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
var inspect_button: Button
var escort_mode := false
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
    crest.texture = Style.emblem_texture(1)
    crest.custom_minimum_size = Vector2(50,50)
    crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    header.add_child(crest)
    var title_box := VBoxContainer.new()
    title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    header.add_child(title_box)
    var kicker := _label(title_box,"PACTO ESCARLATA  /  RED DE MERIDIAN",12)
    kicker.add_theme_color_override("font_color",Chrome.GOLD)
    _label(title_box,"04 · CONVOY PERDIDO",21)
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
    objective_label = _label(panel,"Inspecciona C1 y C2, recupera el registro junto al convoy CV y escolta a los rescatistas hasta E. El puesto N es neutral.",16)
    terms_label = _label(panel,TERMS,13)
    selection_label = _label(panel,"",15)
    dialogue_label = _label(panel,"COMANDANCIA: Me pidieron una lista de culpables. Tengo una lista de desaparecidos.",15)
    radio_history = RadioLog.new()
    radio_history.name = "HistorialRadio"
    panel.add_child(radio_history)
    radio_history.configure("COMANDANCIA: Me pidieron una lista de culpables. Tengo una lista de desaparecidos.",Mission.EVENTS)
    dialogue_label.add_theme_color_override("font_color",Chrome.MUTED)
    notice_label = _label(panel,"",14)
    notice_label.add_theme_color_override("font_color",Chrome.GOLD)
    _label(panel,"V1: vehículo de infantería · P: Rompedor · G: Guardia · CV: convoy · C1/C2: contactos · ?: sin identificar · N: neutral. Azul: movimiento; turquesa: escolta.",12)
    # Keep essential controls visible even when the narrative panel scrolls.
    action_footer = VBoxContainer.new()
    action_footer.add_theme_constant_override("separation",5)
    sidebar_layout.add_child(action_footer)
    begin_button = _button(action_footer,"INICIAR RESCATE DEL CONVOY",_begin,"primary")
    var orders := HBoxContainer.new()
    action_footer.add_child(orders)
    confirm_button = _button(orders,"CONFIRMAR",_confirm,"primary")
    cancel_button = _button(orders,"CANCELAR",_cancel)
    var operations := HBoxContainer.new()
    action_footer.add_child(operations)
    mode_button = _button(operations,"ESCOLTAR",_toggle_mode)
    inspect_button = _button(operations,"INSPECCIONAR",_inspect,"success")
    # Long contextual labels must not enlarge the tactical sidebar.
    mode_button.add_theme_font_size_override("font_size",14)
    inspect_button.add_theme_font_size_override("font_size",14)
    mode_button.custom_minimum_size.x = 92
    inspect_button.custom_minimum_size.x = 92
    end_button = _button(action_footer,"TERMINAR TURNO",_end_turn)
    restart_button = _button(action_footer,"REINICIAR MISIÓN",_ask_restart)
    restart_dialog = ConfirmationDialog.new()
    restart_dialog.title = "Reiniciar rescate del convoy"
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
    shell = Shell.new({"title":"04 · CONVOY PERDIDO","faction":1,"board":board,"native":board.native_board,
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
    return Access.can_start_c04(c03_path,archive_path,checkpoint_path,completion_path)

func _completed(state: Dictionary) -> bool:
    return Mission.available_unlocks(state) == ["G04"]

func _remember_completion(state: Dictionary) -> bool:
    return checkpoint_path != completion_path and Access.remember_c04(state,completion_path)

func _present_checkpoint() -> void:
    CheckpointReview.present(report,begin_button,notice_label,"INICIAR RESCATE DEL CONVOY","REANUDAR CONVOY","REVISAR MISIÓN")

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
    escort_mode = false
    dialogue_label.text = "COMANDANCIA: Me pidieron una lista de culpables. Tengo una lista de desaparecidos."
    notice_label.text = "Rescate iniciado. Guardado independiente."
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
    return Orders.escort_moves(mission,selected) if escort_mode else Orders.movement(mission,selected)

func _staged() -> bool:
    return pending.x >= 0 or pending_attack

func _cell_pressed(cell: Vector2i) -> void:
    if not _active() or not Rules.inside(cell,view["field"]["terrain"]):
        return
    for unit in view["field"]["units"]:
        if int(unit["hp"]) <= 0 or unit["pos"] != cell:
            continue
        if unit["faction"] == 0:
            selected = str(unit["id"])
            pending = Vector2i(-1,-1)
            pending_attack = false
            escort_mode = false
            _refresh()
            return
        if not escort_mode and not Orders.attack_preview(mission,selected).is_empty():
            pending = Vector2i(-1,-1)
            pending_attack = true
            notice_label.text = "Ataque preparado. Revisa la previsión y confirma."
            _refresh()
            return
    pending_attack = false
    if reachable.has(cell):
        pending = cell
        notice_label.text = "Ruta del convoy preparada." if escort_mode else "Movimiento preparado."
    else:
        pending = Vector2i(-1,-1)
        notice_label.text = "Casilla no disponible. Los contactos neutrales no son objetivos."
    _refresh()

func _toggle_mode() -> void:
    if not _active() or _staged():
        return
    if not escort_mode and Orders.escort_moves(mission,selected).is_empty():
        return
    escort_mode = not escort_mode
    pending = Vector2i(-1,-1)
    pending_attack = false
    _refresh()

func _inspect() -> void:
    if not _active() or _staged() or escort_mode:
        return
    var choices: Array = Orders.inspections(mission,selected)
    if choices.size() == 1:
        Tape.begin()
        _apply(Mission.inspect(mission,selected,choices[0]))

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
    escort_mode = false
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
    elif reachable.has(pending):
        if escort_mode:
            Tape.begin()
            _apply(Mission.escort(mission,selected,pending))
        else:
            Tape.begin()
            _apply(Mission.move(mission,selected,pending),true)

func _cancel() -> void:
    selected = ""
    pending = Vector2i(-1,-1)
    pending_attack = false
    escort_mode = false
    _refresh()

func _end_turn() -> void:
    if _active() and not _staged():
        Tape.begin()
        _apply(Mission.end_turn(mission))

func _ask_restart() -> void:
    if not mission.is_empty() and DisplayServer.get_name() != "headless":
        restart_dialog.popup_centered()

func _restart_confirmed() -> void:
    if not mission.is_empty():
        _new_mission()

func _back() -> void:
    get_tree().set_meta("tarvoka_return_to_story",5 if mission.get("status") == "completed" else 4)
    get_tree().change_scene_to_file.call_deferred("res://scenes/Main.tscn")

func _refresh() -> void:
    radio_history.sync_state(mission)
    var started: bool = not mission.is_empty()
    view = Mission.observed(mission if started else Level.open(Mission.start(),Level.Difficulty.preferred(),Mission.CHAPTER))
    if view.is_empty():
        return
    var active: bool = _active()
    if escort_mode and Orders.escort_moves(mission,selected).is_empty():
        escort_mode = false
    reachable = _compute_reachable()
    board.set_escort_mode(escort_mode)
    var marked: Vector2i = pending
    if pending_attack:
        for unit in view["field"]["units"]:
            if unit["id"] == Mission.HOSTILE:
                marked = unit["pos"]
    board.set_snapshot(view,selected,marked,reachable,active)
    terms_label.text = Level.say(TERMS,Level.of(mission) if started else Level.Difficulty.preferred(),Mission.CHAPTER)
    progress_label.text = "Turno %d/%d · Contactos %d/2" % [view["turn"],view["limit"],view["inspected"].size()]
    objective_label.text = "C1/C2: %d/2\nRegistro: %s\nPuesto N (opcional): %s\nConvoy: %s" % [
        view["inspected"].size(),"RECUPERADO" if view["record"] else "PENDIENTE",
        "REGISTRADO" if view["post_logged"] else "PENDIENTE",
        "A SALVO" if view["convoy"]["arrived"] else "PENDIENTE"]
    if started and mission["status"] == "completed":
        progress_label.text = "MISIÓN COMPLETADA · Rompedor"
    elif started and mission["status"] == "failed":
        progress_label.text = "MISIÓN INCOMPLETA · "+("Plazo agotado" if view["failure"] == "timeout" else "Escoltas perdidos")
    selection_label.text = "Selecciona una unidad de rescate." if active else "Recupera pruebas; no presupongas hostilidad."
    for unit in view["field"]["units"]:
        if unit["id"] == selected and unit["faction"] == 0:
            var availability: String = "Acción consumida" if unit["acted"] else ("Puede actuar" if unit.get("moved",false) else "Movimiento %d" % unit["move_points"])
            selection_label.text = "%s · %s · Munición %d" % [Roles.label(unit["role"]),availability,unit["ammo"]]
    var forecast: Dictionary = Orders.attack_preview(mission,selected) if active and pending_attack else {}
    if not forecast.is_empty():
        selection_label.text += "\nDaño %d · Contraataque máximo %d" % [forecast["damage"],forecast["max_counter"]]
    begin_button.visible = not started
    begin_button.disabled = not _allowed() if not started else true
    if not started and begin_button.disabled:
        notice_label.text = "Completa el capítulo 03 para iniciar este rescate."
    confirm_button.text = "ATACAR" if pending_attack else ("ESCOLTAR" if escort_mode else "CONFIRMAR")
    confirm_button.disabled = not active or (forecast.is_empty() if pending_attack else not reachable.has(pending))
    cancel_button.disabled = not active or selected.is_empty()
    end_button.disabled = not active or _staged()
    mode_button.text = "MOVER" if escort_mode else "ESCOLTAR"
    mode_button.disabled = not active or _staged() or (not escort_mode and Orders.escort_moves(mission,selected).is_empty())
    var choices: Array = Orders.inspections(mission,selected) if active and not escort_mode else []
    var labels := {"truck":"INSPECCIONAR C1","last_signal":"INSPECCIONAR C2","record":"REGISTRO","neutral":"PUESTO NEUTRAL"}
    inspect_button.text = labels.get(choices[0],"INSPECCIONAR") if choices.size() == 1 else "INSPECCIONAR"
    inspect_button.disabled = not active or _staged() or choices.size() != 1
    restart_button.disabled = not started
    confirm_button.get_parent().visible = active
    mode_button.get_parent().visible = active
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
