extends Control

# Ground campaign missions provide their scenario, store and briefings. This
# controller owns selection, confirmation, save-before-apply and replay UI.
const Maps = preload("res://scripts/core/CampaignMaps.gd")
const CheckpointReview = preload("res://scripts/ui/CampaignCheckpointReview.gd")
const RadioLog = preload("res://scripts/ui/CampaignRadioLog.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Navigation = preload("res://scripts/ui/CampaignNavigation.gd")
const Shell = preload("res://scripts/ui/CampaignBattleShell.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Board = preload("res://scripts/ui/CampaignFieldBoard.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Cards = preload("res://scripts/core/CampaignCards.gd")
const Power = preload("res://scripts/core/CampaignPower.gd")
const Flash = preload("res://scripts/ui/CommanderFlash.gd")
const Prefs = preload("res://scripts/ui/DisplayPreferences.gd")
const Level = preload("res://scripts/core/CampaignLevel.gd")
const Tape = preload("res://scripts/core/ActionTape.gd")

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
var side: PanelContainer
var briefing_scroll: ScrollContainer
var instructions: VBoxContainer
var objective_label: Label
var optional_label: Label
var letters_label: Label
var _told := -1 # The edition whose letters are explained.
var return_button: Button
var status_label: Label
var radio: Label
var radio_history: RadioLog
var notice: Label
var begin: Button
var confirm: Button
var cancel: Button
var pass_turn: Button
var power_button: Button # What the leader of the chapter can do, once.
var power_note: Label
var restart: Button
var choices: HBoxContainer
var restart_dialog: ConfirmationDialog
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
    # Give the title the remaining width instead of a quarter of the header.
    for control in header.get_children():
        if control is Button:
            control.size_flags_horizontal = Control.SIZE_SHRINK_END
    side = PanelContainer.new()
    resized.connect(_fit_debrief)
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
    objective_label = _label(instructions,"",16)
    optional_label = _label(instructions,"",14)
    letters_label = _label(instructions,"",14)
    letters_label.add_theme_color_override("font_color",Chrome.GOLD)
    if Power.available(_chapter()):
        _label(instructions,"PODER DE %s · %s. %s Una vez por misión, desde la segunda ronda." % [
            str(Style.FACTIONS[briefing["faction"]]["name"]).to_upper(),Power.title(_chapter()),Power.description(_chapter())],14)
    radio_history = RadioLog.new()
    radio_history.name = "HistorialRadio"
    detail.add_child(radio_history)
    radio_history.configure(briefing["opening"], briefing["events"])
    notice = _label(panel,"",14)
    notice.hide()
    notice.add_theme_color_override("font_color",Chrome.GOLD)
    begin = _button(panel,"INICIAR MISIÓN",_begin)
    choices = HBoxContainer.new()
    panel.add_child(choices)
    for choice in briefing["choices"]:
        _button(choices,briefing["choices"][choice],_apply.bind(choice))
    power_note = _label(panel,"",14)
    power_note.name = "NotaDePoder"
    power_note.hide()
    var approval := HBoxContainer.new()
    panel.add_child(approval)
    confirm = _button(approval,"CONFIRMAR",_commit)
    cancel = _button(approval,"CANCELAR",_clear)
    var footer := HBoxContainer.new()
    panel.add_child(footer)
    power_button = _button(footer,"PODER",_read_power)
    power_button.name = "PoderDelLider"
    pass_turn = _button(footer,"FIN DE TURNO",_apply.bind("end"))
    restart = _button(footer,"REINICIAR",_confirm_restart)
    restart_dialog = ConfirmationDialog.new()
    restart_dialog.title = "Reiniciar misión"
    Chrome.style_confirmation(restart_dialog,"Reiniciar misión","Cancelar","danger")
    restart_dialog.dialog_text = "Se reemplazará el avance de esta misión."
    restart_dialog.confirmed.connect(_restart)
    add_child(restart_dialog)
    recovery_dialog = CheckpointReview.new()
    add_child(recovery_dialog)
    recovery_dialog.confirmed.connect(_replace_unreadable_checkpoint)
    recovery_dialog.canceled.connect(_cancel_recovery)
    add_child(Navigation.new(_back, _cancel_for_system_back, [recovery_dialog, restart_dialog]))
    shell = Shell.new({"title":briefing["title"],"faction":briefing["faction"],"board":board,"native":board.native_board,
        "side":side,"briefing":briefing_scroll,"legacy":margin,"back":return_button,
        "archive":[restart],"resync":_refresh,"begin":_begin,"resolved":_offers_next,
        "mission":func() -> Dictionary: return mission,"again":_restart,
        "saved":func() -> bool: return mission.is_empty() and not report.get("state",{}).is_empty(),"lost":func() -> bool: return mission.get("status") == "lost" and not _campaign_resolved(),
        "status":func() -> String: return status_label.text,
        "radio":func() -> String: return radio.text,
        "waiting":func() -> bool: return mission.get("status") != "active" or mission_rules.choice_pending(mission)})
    add_child(shell)
    report = CheckpointReview.read_report(checkpoint_path, store.load_report)
    _present_checkpoint()
    _refresh()

# A blank wrapped Label still reserves lines. Release that space for the
# mission report, while preserving failures raised outside a refresh.
func _set_notice(message: String) -> void:
    notice.text = message
    notice.visible = not message.is_empty()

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

func _allowed() -> bool:
    return false

func _archive() -> bool:
    return false

func _present_checkpoint() -> void:
    CheckpointReview.present(report, begin, notice, "INICIAR MISIÓN", "REANUDAR MISIÓN", "REVISAR MISIÓN")
    notice.visible = not notice.text.is_empty()

func _checkpoint_unchanged() -> bool:
    var current := CheckpointReview.read_report(checkpoint_path, store.load_report)
    if current == report:
        return true
    report = current
    _present_checkpoint()
    _set_notice("El guardado cambió. Revisa la opción disponible antes de continuar.\n" + notice.text)
    _refresh()
    return false

func _begin() -> void:
    if not mission.is_empty() or not _allowed() or recovery_dialog.pending or not _checkpoint_unchanged():
        return
    if not report["state"].is_empty():
        mission = report["state"]
        _set_notice("Reanudada desde la copia anterior." if report["recovered"] else "")
        _preserve_award()
        _refresh()
    elif report["exists"]:
        recovery_dialog.request()
    else:
        _restart()

func _cancel_recovery() -> void:
    if recovery_dialog.consume():
        _set_notice("Inicio cancelado. El guardado se conserva.")

func _replace_unreadable_checkpoint() -> void:
    if recovery_dialog.consume() and mission.is_empty():
        _restart(true)

func _confirm_restart() -> void:
    restart_dialog.popup_centered()

func _restart(replace_unreadable: bool = false) -> void:
    if not _allowed():
        return
    if mission.is_empty():
        if not _checkpoint_unchanged() or not report["state"].is_empty():
            return
        if report["exists"] != replace_unreadable:
            return
    if not _preserve_award():
        return
    var fresh: Dictionary = Level.open(briefing["setup"].call() if briefing.has("setup") else mission_rules.start(),Level.Difficulty.preferred(),mission_rules.CHAPTER)
    if not store.save(fresh,checkpoint_path):
        _set_notice("No se pudo guardar el inicio. Inténtalo de nuevo.")
        return
    mission = fresh
    radio_history.reset()
    selected = ""
    _set_notice("")
    _clear()

func _preserve_award() -> bool:
    if not _campaign_resolved() or _archive():
        return true
    _set_notice("Resultado guardado. El archivo de campaña requiere otro intento.")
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

func _chapter() -> int:
    return Power.number(mission_rules.CHAPTER)

# First what it does and to how many; then the player confirms.
func _read_power() -> void:
    if mission.get("status") != "active" or mission_rules.choice_pending(mission):
        return
    var offer: Dictionary = Power.quote(_chapter(),mission)
    pending = Vector2i(-1,-1)
    pending_order = Power.ORDER if offer["ready"] else ""
    _refresh()
    power_note.text = "%s · %s\n%s" % [Power.title(_chapter()).to_upper(),Power.description(_chapter()),offer["summary"] if offer["ready"] else offer["reason"]]
    power_note.show()
    shell.sync()

func _apply(order: String) -> void:
    Tape.begin()
    var result: Dictionary = Power.activate(_chapter(),mission) if order == Power.ORDER else mission_rules.act(mission,order)
    var steps: Array = Tape.end()
    if not result["valid"]:
        return
    if not store.save(result["state"],checkpoint_path):
        _set_notice("No se pudo guardar la orden. Puedes volver a intentarlo.")
        return
    mission = result["state"]
    _set_notice("")
    _preserve_award()
    board.tell(steps)
    _clear()
    if order == Power.ORDER:
        Flash.present(self,Power.key(_chapter()),Power.title(_chapter()),result["summary"],bool(Prefs.load_config(OS.has_feature("mobile"))["battery_saver"]),not steps.is_empty())

func _clear() -> void:
    pending = Vector2i(-1,-1)
    pending_order = ""
    _refresh()

func _fit_debrief() -> void:
    var finished: bool = not mission.is_empty() and mission.get("status") != "active"
    side.custom_minimum_size.x = clampf(size.x * 0.50,320,540) if finished else 320

func _refresh() -> void:
    _refresh_mission()
    shell.sync()

# The rounds that the words mention are those of the level in play.
func _at_level(words: String) -> String:
    return Level.say(words,Level.Difficulty.preferred() if mission.is_empty() else Level.of(mission),mission_rules.CHAPTER)

# The words of the mission and what the letters on the map stand for. One that
# began before its reinforcements (CampaignMaps) is told as it was.
func _tell(view: Dictionary) -> void:
    var before: Dictionary = {} if Maps.reinforced(view) else briefing.get("before",{})
    var objective: String = before.get("objective",briefing["objective"])
    var optional: String = before.get("optional",briefing["optional"])
    objective_label.text = _at_level(objective)
    optional_label.text = _at_level(optional)
    var edition: int = Maps.edition_of(view)
    if edition != _told:
        _told = edition
        letters_label.text = Cards.key("%s %s" % [objective,optional],mission_rules.start(edition))
        letters_label.visible = not letters_label.text.is_empty()

func _refresh_mission() -> void:
    _fit_debrief()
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
    power_note.hide()
    power_button.visible = active and not choosing and not confirm.visible and Power.available(_chapter()) and not Power.used(mission)
    if power_button.visible:
        power_button.text = "★ PODER" if Power.quote(_chapter(),mission)["ready"] else "PODER"
    confirm.text = "CONFIRMAR ATAQUE" if pending_order.begins_with("attack:") else "CONFIRMAR MOVIMIENTO"
    if pending_order == Power.ORDER:
        confirm.text = "ACTIVAR PODER"
    cancel.visible = confirm.visible
    confirm.get_parent().visible = confirm.visible
    pass_turn.visible = active and not choosing
    pass_turn.disabled = confirm.visible
    restart.visible = not mission.is_empty()
    var view: Dictionary = mission if not mission.is_empty() else mission_rules.start()
    _tell(view)
    # The briefing names the places of the first map of the chapter.
    board.markers = Maps.at(view,briefing["markers"]).duplicate()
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
        radio_history.sync_state({})
        return
    var previous_message := radio.text
    match mission["status"]:
        "won":
            status_label.text = briefing["victory"]
        "lost":
            status_label.text = "DERROTA · "+_at_level(briefing["failures"][mission["failure"]])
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
    var ending: String = radio.text if mission["status"] == "won" and briefing.has("closing") else ""
    radio_history.sync_state(mission, ending)
    if previous_message != radio.text:
        briefing_scroll.scroll_vertical = 0

func _zoom() -> void:
    board.toggle_zoom()
    zoom_button.text = "VISTA GENERAL" if board.magnification > 1.0 else "ACERCAR"

# The last acts have their own button inside the report.
func _offers_next() -> bool:
    return not mission.is_empty() and _campaign_resolved()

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

func _cancel_for_system_back() -> bool:
    if shell.go_back():
        return true
    if pending_order.is_empty():
        return false
    _clear()
    return true
