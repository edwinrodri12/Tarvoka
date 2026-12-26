extends Control
class_name TarvokaChapter01Screen

# Campaign owns only narrative goals and checkpoint; the real TouchBoard
# continues resolving moves, attacks, AI turns, fog and camera gestures.
const BoardScript = preload("res://scripts/ui/TouchBoard.gd")
const CheckpointReview = preload("res://scripts/ui/CampaignCheckpointReview.gd")
const RadioLog = preload("res://scripts/ui/CampaignRadioLog.gd")
const Mission = preload("res://scripts/core/CampaignMission.gd")
const Store = preload("res://scripts/core/CampaignStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const MinimapScript = preload("res://scripts/ui/BattleMinimap.gd")
const NativeBoard = preload("res://scripts/ui/CampaignNativeBoard3D.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Navigation = preload("res://scripts/ui/CampaignNavigation.gd")
const Shell = preload("res://scripts/ui/CampaignBattleShell.gd")
const Level = preload("res://scripts/core/CampaignLevel.gd")
var native_board: Control
var use_native_3d := Shell.ViewMode.always_3d()

var checkpoint_path: String = Store.DEFAULT_PATH
var mission: Dictionary = {}
var board: Control
var shell: Shell
var board_holder: MarginContainer
var objective_label: Label
var progress_label: Label
var dialogue_label: Label
var radio_history: RadioLog
var battlefield_label: Label
var notice_label: Label
var end_button: Button
var confirm_button: Button
var cancel_button: Button
var restart_dialog: ConfirmationDialog
var restart_button: Button
var start_placeholder: Label
var _entry_report: Dictionary = {}
var _restart_pending := false
var minimap: Control
var _draw_hash: int = -1

func _ready() -> void:
    var background := ColorRect.new()
    background.color = Color("#0D1720")
    background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    background.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(background)

    board_holder = MarginContainer.new()
    add_child(board_holder)

    board = BoardScript.new()
    board.autosave_enabled = false # Never overwrite skirmish autosave.
    board.require_order_confirmation = true
    board.ai_enabled = true
    board.quick_show = true
    board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    board.size_flags_vertical = Control.SIZE_EXPAND_FILL
    board.tactical_action_committed.connect(_on_tactical_action)
    board.tactical_phase_completed.connect(_on_tactical_phase)
    board_holder.add_child(board)
    board.set_isometric(true)
    native_board = NativeBoard.new()
    board.add_child(native_board)
    native_board.cues = board
    native_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    native_board.cell_pressed.connect(board.tap_tactical_cell)
    native_board.hide()
    start_placeholder = Label.new()
    start_placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    start_placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    start_placeholder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    start_placeholder.text = "El ejercicio comenzará cuando exista un guardado válido."
    start_placeholder.hide()
    board_holder.add_child(start_placeholder)

    var sidebar := PanelContainer.new()
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation",6)
    sidebar.add_child(column)
    var scrolling := ScrollContainer.new()
    scrolling.follow_focus = true
    scrolling.size_flags_vertical = Control.SIZE_EXPAND_FILL
    scrolling.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    column.add_child(scrolling)
    var panel := VBoxContainer.new()
    panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    panel.add_theme_constant_override("separation",8)
    scrolling.add_child(panel)
    var title := Label.new()
    title.text = "TARVOKA · MODO HISTORIA"
    title.add_theme_color_override("font_color",Color("#FFD875"))
    title.add_theme_font_size_override("font_size",19)
    panel.add_child(title)
    var subtitle := Label.new()
    subtitle.text = "01 / 50 — ESCUDO COMPARTIDO"
    subtitle.add_theme_font_size_override("font_size",17)
    panel.add_child(subtitle)
    objective_label = Label.new()
    objective_label.text = "Captura las 2 balizas con Guardia y mantenlas durante la respuesta rival, o elimina a todos los enemigos."
    objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    objective_label.add_theme_font_size_override("font_size",16)
    panel.add_child(objective_label)
    progress_label = Label.new()
    progress_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    progress_label.add_theme_color_override("font_color",Color("#9BE4BD"))
    progress_label.add_theme_font_size_override("font_size",16)
    panel.add_child(progress_label)

    minimap = MinimapScript.new()
    minimap.custom_minimum_size = Vector2(230,130)
    minimap.call("set_board",board)
    panel.add_child(minimap)

    var dialogue_heading := Label.new()
    dialogue_heading.text = "COMUNICACIONES · MERIDIAN"
    dialogue_heading.add_theme_color_override("font_color",Color("#FFD875"))
    panel.add_child(dialogue_heading)
    dialogue_label = Label.new()
    dialogue_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    dialogue_label.add_theme_font_size_override("font_size",16)
    panel.add_child(dialogue_label)
    battlefield_label = Label.new()
    battlefield_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    panel.add_child(battlefield_label)

    notice_label = Label.new()
    notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    notice_label.add_theme_color_override("font_color",Color("#FFD27A"))
    column.add_child(notice_label)
    var commands := HBoxContainer.new()
    column.add_child(commands)
    confirm_button = _button(commands,"Confirmar",_confirm_order)
    cancel_button = _button(commands,"Cancelar",_cancel_order)
    end_button = _button(column,"Terminar turno",_finish_turn)
    radio_history = RadioLog.new()
    radio_history.name = "HistorialRadio"
    panel.add_child(radio_history)
    radio_history.configure("Ejercicio conjunto. Munición de simulación; sin bajas reales.",Mission.EVENTS)
    var lower := HBoxContainer.new()
    panel.add_child(lower)
    _button(lower,"Guardar",_save_checkpoint)
    restart_button = _button(lower,"Reiniciar",_ask_restart)
    var return_button := _button(self,"VOLVER",_back_to_main)
    restart_dialog = ConfirmationDialog.new()
    restart_dialog.title = "Reiniciar capítulo 01"
    Chrome.style_confirmation(restart_dialog,"Reiniciar capítulo","Cancelar","danger")
    restart_dialog.dialog_text = "Se reemplazará el guardado del capítulo 01. Tus partidas libres se conservan."
    restart_dialog.confirmed.connect(_confirm_restart)
    restart_dialog.canceled.connect(_cancel_restart)
    add_child(restart_dialog)
    add_child(Navigation.new(_back_to_main, _cancel_for_system_back, [restart_dialog]))
    shell = Shell.new({"title":"01 · ESCUDO COMPARTIDO","faction":0,"board":board_holder,"native":native_board,
        "side":sidebar,"briefing":scrolling,"back":return_button,
        "resync":_refresh,"status":_shell_status,"mission":func() -> Dictionary: return mission,"again":_start_fresh,
        "saved":func() -> bool: return mission.is_empty() and not _entry_report.get("state",{}).is_empty(),
        "resolved":func() -> bool: return mission.get("status") == "completed","lost":func() -> bool: return mission.get("status") == "failed",
        "radio":func() -> String: return dialogue_label.text,
        "waiting":func() -> bool: return mission.is_empty() or str(mission["status"]) in ["completed","failed"]})
    add_child(shell)
    _entry_report = _entry_checkpoint_report()
    if _entry_report["state"].is_empty():
        if _entry_report["exists"]:
            _show_start_blocked("No se encontró una copia válida. No se ha reemplazado el guardado.")
        else:
            _start_fresh()
    else:
        _apply_loaded(_entry_report["state"],bool(_entry_report["recovered"]))
    set_process(true)

func _button(parent: Node, title: String, handler: Callable) -> Button:
    var button := Button.new()
    button.text = title
    button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    button.custom_minimum_size.y = 44
    button.pressed.connect(handler)
    parent.add_child(button)
    return button

func _shell_status() -> String:
    if mission.is_empty() or str(mission["status"]) in ["completed","failed"]:
        return progress_label.text
    return progress_label.text+"\n"+battlefield_label.text
func _entry_checkpoint_report() -> Dictionary:
    var report: Dictionary = CheckpointReview.read_report(checkpoint_path, Store.load_report)
    report["exists"] = FileAccess.file_exists(checkpoint_path) or FileAccess.file_exists(checkpoint_path+".bak")
    return report

func _show_start_blocked(message: String) -> void:
    board.campaign_locked = true
    board.hide()
    native_board.hide_board()
    minimap.hide()
    start_placeholder.show()
    radio_history.sync_state({})
    progress_label.text = "CAPÍTULO SIN INICIAR"
    battlefield_label.text = ""
    dialogue_label.text = "El guardado requiere revisión antes de iniciar."
    end_button.disabled = true
    confirm_button.disabled = true
    cancel_button.disabled = true
    restart_button.text = "REANUDAR" if not _entry_report.get("state",{}).is_empty() else "INICIAR DE NUEVO"
    notice_label.text = message
    notice_label.show()
    shell.sync()

func _review_entry_checkpoint() -> bool:
    var current: Dictionary = _entry_checkpoint_report()
    if current == _entry_report:
        return true
    _entry_report = current
    _show_start_blocked("El guardado cambió. Revisa la opción disponible antes de continuar.")
    return false

func _start_fresh() -> void:
    # Keep a completed chapter earned even when its replay slot is replaced.
    if checkpoint_path == Store.DEFAULT_PATH and Mission.available_unlocks(mission) == ["G01"]:
        if not Access.remember_c01(mission):
            notice_label.text = "No se pudo preservar el progreso. No se reinició el capítulo."
            return
    # Stage both the initial field and its opening dialogue. Nothing in
    # the live board or transcript changes until the store accepts them.
    var fresh: Dictionary = Level.open(Mission.start_c01(),Level.Difficulty.preferred(),Mission.CHAPTER_ID)
    var opening: Dictionary = Mission.acknowledge_event(fresh,"C01_START")
    if not opening.get("valid",false) or not Store.save(opening["state"],checkpoint_path):
        var failure := "No se pudo guardar el inicio. El estado anterior permanece intacto."
        if mission.is_empty():
            _entry_report = _entry_checkpoint_report()
            _show_start_blocked(failure)
        else:
            notice_label.text = failure
        return
    mission = opening["state"]
    radio_history.reset()
    _set_board(mission)
    _show_dialogue("C01_START")
    notice_label.text = "Ejercicio iniciado. Las balizas 1 y 2 están marcadas en amarillo."
    _refresh()
    # The first look at the map comes with its orders beside it.
    shell.open_briefing()

func _apply_loaded(restored: Dictionary, recovered: bool) -> void:
    mission = restored.duplicate(true)
    _set_board(mission)
    var history: Array = mission["events_seen"]
    if not history.is_empty():
        _show_dialogue(str(history.back()))
    else:
        dialogue_label.text = "El ejercicio conjunto está en marcha."
    notice_label.text = "Se recuperó un guardado anterior del capítulo." if recovered else "Capítulo reanudado."

func _set_board(data: Dictionary) -> void:
    start_placeholder.hide()
    board.show()
    minimap.show()
    restart_button.text = "Reiniciar"
    board.clear_show()
    native_board.forget()
    board.state = data["battle"].duplicate(true)
    board.ai_enabled = true
    board.autosave_enabled = false
    board.campaign_locked = str(data["status"]) in ["completed","failed"]
    board.campaign_markers = Mission.beacon_cells(board.state)
    board.selected_id = ""
    board.inspected_enemy_id = ""
    board.pending_order.clear()
    board.message = "Ejercicio conjunto: selecciona una Guardia."
    board.queue_redraw()
    if minimap != null:
        minimap.queue_redraw()
    _draw_hash = -1
    _refresh()

func _on_tactical_action(facts: Dictionary) -> void:
    if mission.is_empty() or str(mission["status"]) in ["completed","failed"]:
        return
    mission["battle"] = board.state.duplicate(true)
    if str(facts.get("kind","")) == "attack":
        var result: Dictionary = facts.get("result",{})
        _emit_narrative("C01_FIRST_ATTACK",{"valid":true,"attacker_id":str(facts.get("unit_id",""))})
    _emit_narrative("C01_FIRST_CAPTURE")
    if int(board.state.get("winner",-1)) != -1:
        mission = Mission.resolve_terminal(mission,board.state)
    _finish_if_terminal()
    _save_checkpoint()
    board.queue_redraw()

func _on_tactical_phase(completed_side: int) -> void:
    if mission.is_empty() or str(mission["status"]) in ["completed","failed"]:
        return
    mission = Mission.after_phase(mission,board.state,completed_side)
    _emit_narrative("C01_FIRST_CAPTURE")
    _finish_if_terminal()
    _save_checkpoint()
    board.queue_redraw()

func _finish_if_terminal() -> void:
    var outcome: String = str(mission.get("status",""))
    if outcome == "completed":
        _emit_narrative("C01_SUCCESS")
        board.campaign_locked = true
        notice_label.text = "CAPÍTULO COMPLETADO · Guardia desbloqueada para la campaña. Siguiente: Dos minutos de silencio. Vuelve al mapa de capítulos."
    elif outcome == "failed":
        board.campaign_locked = true
        notice_label.text = "EJERCICIO FALLIDO · Te has quedado sin infantería para las balizas; puedes reiniciar sin penalización."

func _emit_narrative(event_id: String, context: Dictionary = {}) -> void:
    var result: Dictionary = Mission.acknowledge_event(mission,event_id,context)
    if not bool(result["valid"]):
        return
    mission = result["state"]
    _show_dialogue(event_id)

func _show_dialogue(event_id: String) -> void:
    dialogue_label.text = RadioLog.event_text(Mission.EVENTS.get(event_id,[]))
    radio_history.sync_state(mission)

func _save_checkpoint() -> void:
    if mission.is_empty():
        return
    # The board is authoritative; never snapshot the old pre-action army.
    mission["battle"] = board.state.duplicate(true)
    if not Store.save(mission,checkpoint_path):
        notice_label.text = "Atención: no se pudo guardar el capítulo."
    elif checkpoint_path == Store.DEFAULT_PATH and Mission.available_unlocks(mission) == ["G01"]:
        if not Access.remember_c01(mission):
            notice_label.text = "Guardado listo, pero no se pudo archivar el desbloqueo."
    _refresh()

func _confirm_order() -> void:
    board.confirm_pending_order()

func _cancel_order() -> void:
    board.cancel_selection()

func _finish_turn() -> void:
    if mission.is_empty():
        return
    if not board.pending_order.is_empty():
        notice_label.text = "Confirma o cancela la orden antes de finalizar el turno."
        return
    board.finish_turn()
    _refresh()

func _ask_restart() -> void:
    if _restart_pending:
        return
    if mission.is_empty():
        if not _review_entry_checkpoint():
            return
        if not _entry_report["state"].is_empty():
            _apply_loaded(_entry_report["state"],bool(_entry_report["recovered"]))
            return
        if not _entry_report["exists"]:
            _start_fresh()
            return
        restart_dialog.title = "Guardado no recuperable"
        restart_dialog.dialog_text = "No se encontró una copia válida. Iniciar de nuevo sustituirá únicamente el avance de esta misión."
        Chrome.style_confirmation(restart_dialog,"Iniciar de nuevo","Cancelar","danger")
    else:
        restart_dialog.title = "Reiniciar capítulo 01"
        restart_dialog.dialog_text = "Se reemplazará el guardado del capítulo 01. Tus partidas libres se conservan."
        Chrome.style_confirmation(restart_dialog,"Reiniciar capítulo","Cancelar","danger")
    _restart_pending = true
    if DisplayServer.get_name() != "headless":
        restart_dialog.popup_centered()
        restart_dialog.get_cancel_button().grab_focus()

func _cancel_restart() -> void:
    if not _restart_pending:
        return
    _restart_pending = false
    notice_label.text = "Reinicio cancelado. El guardado no ha cambiado."

func _confirm_restart() -> void:
    if not _restart_pending:
        return
    _restart_pending = false
    if mission.is_empty() and not _review_entry_checkpoint():
        return
    _start_fresh()

func _back_to_main() -> void:
    # Return to the chapter selector, not a misleading skirmish screen.
    # SceneTree metadata is transient UI routing, never saved battle state.
    get_tree().set_meta("tarvoka_return_to_story",2 if mission.get("status") == "completed" else 1)
    Shell.Curtain.leave(get_tree(),1)

func _process(_delta: float) -> void:
    if board == null or mission.is_empty():
        return
    var state_key: int = hash([board.state,mission["status"],board.selected_id,board.pending_order,board.message])
    if state_key != _draw_hash:
        _draw_hash = state_key
        _refresh()
        if minimap != null:
            minimap.queue_redraw()

func _sync_native() -> void:
    if native_board == null:
        return
    board.covered = use_native_3d and not mission.is_empty()
    if not board.covered:
        native_board.hide_board()
        return
    if board.get("_ai_running"):
        return # The whole turn of the rival is shown when it ends.
    var labels: Dictionary = {}
    for i in range(board.campaign_markers.size()):
        labels[board.campaign_markers[i]] = "BALIZA %d" % (i+1)
    var hints: Dictionary = board.legal_action_hints() if not board.selected_id.is_empty() else {}
    var target: Vector2i = board.pending_order.get("cell",Vector2i(-1,-1))
    var active: bool = not board.campaign_locked and not bool(board.get("_ai_running")) and int(board.state.get("winner",-1)) == -1 and int(board.state.get("faction",0)) == 0
    native_board.scenery = Shell.Maps.scenery("C01",board.state)
    native_board.sync_board(board.state,board.selected_id,target,hints.get("moves",{}),
        hints.get("attacks",{}),labels,active,0)

func _refresh() -> void:
    if mission.is_empty() or board == null or progress_label == null:
        return
    radio_history.sync_state(mission)
    var held: int = 0
    for cell in Mission.beacon_cells(board.state):
        for u in board.state.get("units",[]):
            if u is Dictionary and int(u.get("hp",0)) > 0 and int(u.get("faction",-1)) == 0 and u.get("pos") == cell and str(u.get("role","")) in Mission.INFANTRY_ROLES:
                held += 1
                break
    var stage: String = str(mission["status"])
    progress_label.text = ("Balizas aseguradas: %d/2 · %s" % [held,"resiste el turno del Pacto" if stage == "holding" else "ocupa ambas"]) if stage in ["active","holding"] else ("VICTORIA NARRATIVA · 01/50" if stage == "completed" else "OBJETIVO FALLIDO · REINTENTAR")
    battlefield_label.text = "Turno %s · %s" % ["Alianza Norte" if int(board.state.get("faction",0)) == 0 else "Pacto Escarlata",str(board.message)]
    if stage == "completed":
        battlefield_label.text = "Ejercicio superado · Guardia desbloqueada"
    elif stage == "failed":
        battlefield_label.text = "Reinicia el ejercicio para volver a intentarlo."
    var locked: bool = board.campaign_locked or int(board.state.get("winner",-1)) != -1 or int(board.state.get("faction",0)) != 0
    end_button.disabled = locked or not board.pending_order.is_empty()
    confirm_button.disabled = locked or board.pending_order.is_empty()
    cancel_button.disabled = board.pending_order.is_empty() and board.selected_id.is_empty()
    confirm_button.get_parent().visible = not (confirm_button.disabled and cancel_button.disabled)
    end_button.visible = stage in ["active","holding"]
    notice_label.visible = not notice_label.text.is_empty()
    _sync_native()
    shell.sync()

func _cancel_for_system_back() -> bool:
    if shell.go_back():
        return true
    if board.pending_order.is_empty():
        return false
    _cancel_order()
    return true
