extends PanelContainer
class_name TarvokaSavedMatchesMenu

const SafeMenuExtent = preload("res://scripts/ui/MenuSafeLayout.gd")

signal back_requested
signal load_requested(path: String)
signal save_requested(path: String)
# Files came from another phone, or went back; battle: also the one going on.
signal copied(battle: bool)

const SaveStore = preload("res://scripts/core/SaveStore.gd")
const Slots = preload("res://scripts/core/SaveSlots.gd")
const RoundLimit = preload("res://scripts/core/RoundLimit.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const ViewMode = preload("res://scripts/ui/BattleViewMode.gd")
const Backplate = preload("res://scripts/ui/GameUiBackdrop.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Preview = preload("res://scripts/ui/SavedMatchMinimap.gd")
const Difficulty = preload("res://scripts/core/Difficulty.gd")
const Transfer = preload("res://scripts/ui/SaveTransferPanel.gd")

const AUTO_PATH: String = Slots.PATHS["auto"]
const MANUAL_PATH: String = Slots.PATHS["manual"]

var slot_buttons: Dictionary = {}
var slot_summaries: Dictionary = {}
var slot_statuses: Dictionary = {}
var slot_marks: Dictionary = {}
var slot_previews: Dictionary = {}
var slot_faction_crests: Dictionary = {}
var slot_titles: Dictionary = {}
var slot_bodies: Dictionary = {}
var page_title: Label
var page_explanation: Label
var back_button: Button
var page: VBoxContainer
var transfer_button: Button
var transfer: Transfer # Only while it is open.
var compact_landscape := false
var status_label: Label
var slot_scroll: ScrollContainer
var slot_cards: GridContainer
var slots: Array[PanelContainer] = []
# The same screen chooses what to load or where to save, over the main menu or
# over a battle.
var saving := false
var over_battle := false
# Two people sharing the device see only what the one on turn does.
var against_computer := true

var confirmation_panel: PanelContainer
var confirmation_label: Label
var confirm_load_button: Button
var cancel_load_button: Button
var _pending_path := ""
# Independent validated reports displayed in this menu. Do not use the
# mutable thumbnail as the authority for what the player confirmed.
var _preview_reports: Dictionary = {}

# This UI never writes saves, changes turns or reads data outside the slots.
# SaveStore validates snapshots (and their backups) first.
func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_STOP
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_theme_stylebox_override("panel",Chrome.box_style(Chrome.BACKGROUND,Chrome.EDGE_BRIGHT,11,12))
    var backdrop := Backplate.new()
    backdrop.mode = "command"
    add_child(backdrop)

    var column := VBoxContainer.new()
    page = column
    column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    column.size_flags_vertical = Control.SIZE_EXPAND_FILL
    column.add_theme_constant_override("separation",8)
    add_child(column)

    var heading := HBoxContainer.new()
    heading.add_theme_constant_override("separation",10)
    column.add_child(heading)
    page_title = Label.new()
    page_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    page_title.add_theme_color_override("font_color",Chrome.GOLD)
    page_title.add_theme_font_size_override("font_size",21)
    page_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    heading.add_child(page_title)
    transfer_button = Button.new()
    transfer_button.text = "LLEVAR A OTRO TELÉFONO"
    transfer_button.pressed.connect(open_transfer)
    heading.add_child(transfer_button)
    Chrome.emphasize(transfer_button,"secondary")
    back_button = Button.new()
    back_button.text = "‹ VOLVER"
    back_button.custom_minimum_size = Vector2(105,48)
    back_button.pressed.connect(func(): _clear_pending(); back_requested.emit())
    heading.add_child(back_button)
    Chrome.emphasize(back_button,"secondary")

    page_explanation = Label.new()
    page_explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    page_explanation.add_theme_color_override("font_color",Chrome.MUTED)
    page_explanation.add_theme_font_size_override("font_size",15)
    column.add_child(page_explanation)

    slot_scroll = ScrollContainer.new()
    slot_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    slot_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    slot_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    column.add_child(slot_scroll)

    slot_cards = GridContainer.new()
    slot_cards.name = "RanurasDeGuardado"
    slot_cards.columns = 3
    slot_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    slot_cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
    slot_cards.add_theme_constant_override("h_separation",10)
    slot_cards.add_theme_constant_override("v_separation",10)
    slot_scroll.add_child(slot_cards)
    for key in Slots.keys():
        _slot(key)

    # A themed, in-page confirmation avoids Godot's default grey modal.
    # Both actions stay in the fixed footer, also at 960x540 landscape.
    confirmation_panel = PanelContainer.new()
    confirmation_panel.name = "ConfirmacionDeCarga"
    confirmation_panel.add_theme_stylebox_override("panel",
        Chrome.box_style(Color("#233044"),Chrome.GOLD,9,7))
    column.add_child(confirmation_panel)
    var confirmation_row := HBoxContainer.new()
    confirmation_row.add_theme_constant_override("separation",10)
    confirmation_panel.add_child(confirmation_row)
    confirmation_label = Label.new()
    confirmation_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    confirmation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    confirmation_label.add_theme_font_size_override("font_size",15)
    confirmation_row.add_child(confirmation_label)
    confirm_load_button = Button.new()
    confirm_load_button.custom_minimum_size = Vector2(152,48)
    confirm_load_button.pressed.connect(_confirm)
    confirmation_row.add_child(confirm_load_button)
    cancel_load_button = Button.new()
    cancel_load_button.text = "CANCELAR"
    cancel_load_button.custom_minimum_size = Vector2(112,48)
    cancel_load_button.pressed.connect(_cancel)
    confirmation_row.add_child(cancel_load_button)
    Chrome.emphasize(cancel_load_button,"secondary")
    confirmation_panel.hide()

    status_label = Label.new()
    status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    status_label.add_theme_color_override("font_color",Chrome.MUTED)
    status_label.add_theme_font_size_override("font_size",14)
    column.add_child(status_label)
    _word_purpose()
    get_viewport().size_changed.connect(_reflow)
    call_deferred("_reflow")
    hide()

# Another phone, or another installation of the game.
func open_transfer() -> void:
    _clear_pending()
    transfer = Transfer.new()
    transfer.closed.connect(_close_transfer)
    transfer.brought.connect(func(battle: bool): copied.emit(battle))
    add_child(transfer)
    page.hide()
    _reflow()

func _close_transfer() -> void:
    if transfer == null:
        return
    transfer.queue_free()
    transfer = null
    page.show()
    refresh_slots()

func open_for(to_save: bool, in_battle: bool) -> void:
    _close_transfer()
    saving = to_save
    over_battle = in_battle
    _word_purpose()
    refresh_slots()
    slot_scroll.scroll_vertical = 0

func _word_purpose() -> void:
    page_title.text = "TARVOKA  /  GUARDAR PARTIDA" if saving else "TARVOKA  /  PARTIDAS GUARDADAS"
    page_explanation.text = ("Elige dónde guardar esta batalla. Si la ranura está ocupada se pregunta antes de reemplazarla."
        if saving else "ESCARAMUZAS · La automática se guarda sola; las otras cinco las llenas tú desde el centro de mando. La historia se guarda aparte, capítulo a capítulo.")
    transfer_button.visible = not saving and not over_battle
    confirm_load_button.text = "REEMPLAZAR" if saving else "CARGAR PARTIDA"
    Chrome.emphasize(confirm_load_button,"danger" if saving else "primary")

func _reflow() -> void:
    reflow_for_size(SafeMenuExtent.extent(self))

func reflow_for_size(viewport: Vector2) -> void:
    if slot_cards == null:
        return
    compact_landscape = viewport.x > viewport.y and viewport.y <= 560.0
    var tiny: bool = ViewMode.small_letters(compact_landscape)
    slot_cards.columns = 1 if viewport.y > viewport.x*1.12 else (3 if viewport.x >= 900.0 else 2)
    page_explanation.visible = not compact_landscape
    page_title.add_theme_font_size_override(
        "font_size",17 if tiny else 21)
    back_button.custom_minimum_size = (
        Vector2(90,44) if compact_landscape else Vector2(105,48))
    transfer_button.custom_minimum_size = Vector2(210,44) if compact_landscape else Vector2(250,48)
    transfer_button.add_theme_font_size_override("font_size",14 if tiny else 16)
    if transfer != null:
        transfer.reflow_for_size(viewport)
    status_label.visible = not compact_landscape or confirmation_panel.visible
    for key in slot_titles:
        slot_titles[key].add_theme_font_size_override(
            "font_size",14 if tiny else 17)
        slot_statuses[key].add_theme_font_size_override(
            "font_size",12 if tiny else 14)
        slot_marks[key].add_theme_font_size_override(
            "font_size",11 if tiny else 13)
        slot_summaries[key].add_theme_font_size_override(
            "font_size",12 if tiny else 14)
        slot_previews[key].custom_minimum_size = (
            Vector2(112,76) if compact_landscape else Vector2(156,106))
        for crest in slot_faction_crests[key]:
            crest.custom_minimum_size = (
                Vector2(22,22) if compact_landscape else Vector2(28,28))
        slot_buttons[key].custom_minimum_size.y = 44 if compact_landscape else 48
        slot_buttons[key].add_theme_font_size_override("font_size",14 if tiny else 16)
        slot_bodies[key].add_theme_constant_override(
            "separation",4 if compact_landscape else 7)
    confirm_load_button.custom_minimum_size = (
        Vector2(132,44) if compact_landscape else Vector2(152,48))
    cancel_load_button.custom_minimum_size = (
        Vector2(95,44) if compact_landscape else Vector2(112,48))
    confirmation_label.add_theme_font_size_override(
        "font_size",13 if tiny else 15)

func _slot(key: String) -> void:
    var card := PanelContainer.new()
    card.add_theme_stylebox_override("panel",
        Chrome.box_style(Color("#11293B"),Chrome.EDGE_BRIGHT if key == Slots.AUTO else Chrome.EDGE,10,11))
    slot_cards.add_child(card)
    card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    card.size_flags_vertical = Control.SIZE_EXPAND_FILL
    slots.append(card)

    var body := VBoxContainer.new()
    slot_bodies[key] = body
    card.add_child(body)
    var title_row := HBoxContainer.new()
    title_row.add_theme_constant_override("separation",6)
    body.add_child(title_row)
    var heading := Label.new()
    heading.text = Slots.title(key)
    slot_titles[key] = heading
    heading.add_theme_color_override("font_color",Chrome.GOLD)
    title_row.add_child(heading)
    var crests: Array[TextureRect] = []
    for side in range(2):
        var crest := TextureRect.new()
        crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
        crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
        crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
        title_row.add_child(crest)
        crests.append(crest)
    slot_faction_crests[key] = crests
    var badge := Label.new()
    badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    title_row.add_child(badge)
    slot_statuses[key] = badge

    var recon := HBoxContainer.new()
    recon.size_flags_vertical = Control.SIZE_EXPAND_FILL
    recon.add_theme_constant_override("separation",10)
    body.add_child(recon)
    var tactical_map: Control = Preview.new()
    tactical_map.name = "MinimapaDeGuardado_%s" % key
    tactical_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
    tactical_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    tactical_map.size_flags_stretch_ratio = 0.75
    recon.add_child(tactical_map)
    slot_previews[key] = tactical_map
    var words := VBoxContainer.new()
    words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    words.add_theme_constant_override("separation",2)
    recon.add_child(words)
    var mark := Label.new()
    mark.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    mark.add_theme_color_override("font_color",Chrome.GOLD)
    words.add_child(mark)
    slot_marks[key] = mark
    var descriptor := Label.new()
    descriptor.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    descriptor.add_theme_color_override("font_color",Chrome.TEXT)
    words.add_child(descriptor)
    slot_summaries[key] = descriptor

    var action := Button.new()
    action.disabled = true
    action.pressed.connect(func(): _request(Slots.PATHS[key]))
    body.add_child(action)
    slot_buttons[key] = action

# These are presentation facts from a validated snapshot.
static func describe_state(state: Dictionary) -> String:
    var terrain: Array = state.get("terrain",[])
    if terrain.is_empty():
        return "No hay ninguna partida guardada."
    var alive := 0
    for unit in state.get("units",[]):
        if unit is Dictionary and int(unit.get("faction",-1)) == 0 and int(unit.get("hp",0)) > 0:
            alive += 1
    var economy: Variant = state.get("economy")
    var facts: Array = ["Ronda %d" % RoundLimit.current(state)] if economy is Dictionary and economy.has("turn") else ["Batalla sin economía"]
    var teams := _teams(economy)
    if not teams.is_empty():
        facts.append(teams)
    facts.append("%d × %d" % [terrain[0].size(),terrain.size()])
    if bool(state.get("fog_enabled",false)):
        facts.append("niebla")
    if state.has("control"):
        facts.append("relés")
    if state.has("ai_level"):
        facts.append("rival "+Difficulty.title(state["ai_level"]))
    var winner: int = int(state.get("winner",-1))
    return "%s contra %s\n%s\n%s · %s" % [Identity.name_for(state,0),Identity.name_for(state,1),
        " · ".join(facts),"1 unidad propia activa" if alive == 1 else "%d unidades propias activas" % alive,
        "terminada, ganó %s" % Identity.name_for(state,winner) if winner in [0,1] else "turno de %s" % Identity.name_for(state,int(state.get("faction",0)))]

static func _teams(economy: Variant) -> String:
    var format: String = Identity.Commands.format_of(economy)
    if format.begins_with("ffa"):
        return "todos contra todos"
    var teams := format.split("v")
    return "%s contra %s" % [teams[0],teams[1]] if teams.size() == 2 else ("2 contra 2" if not format.is_empty() else "")

func refresh_slots() -> void:
    _clear_pending()
    _preview_reports.clear()
    var any_found := false
    var mine: String = Slots.current() if over_battle else ""
    for key in Slots.keys():
        var path: String = Slots.PATHS[key]
        var report: Dictionary = SaveStore.load_report(path)
        _preview_reports[path] = report
        var state: Dictionary = report.get("state",{})
        var ready: bool = not state.is_empty()
        var damaged: bool = not ready and Slots.used(key)
        any_found = any_found or ready
        slot_summaries[key].text = (describe_state(state) if ready else
            "Hay un archivo que no se puede leer." if damaged else "Ranura libre." if saving and key != Slots.AUTO else "No hay ninguna partida guardada.")
        slot_previews[key].set_snapshot(state,bool(report.get("recovered",false)),0 if against_computer else int(state.get("faction",0)))
        slot_previews[key].visible = ready
        for side in range(2):
            var crest: TextureRect = slot_faction_crests[key][side]
            crest.visible = ready
            crest.texture = Style.emblem_texture(Identity.index_for(Identity.key_for(state,side))) if ready else null
            crest.tooltip_text = Identity.name_for(state,side) if ready else ""
        slot_statuses[key].text = Slots.saved_at(key) if ready else ("DAÑADA" if damaged else "VACÍA")
        slot_statuses[key].add_theme_color_override("font_color",Color("#75CDB2") if ready else (Chrome.GOLD if damaged else Chrome.MUTED))
        var marks: Array = ["ESTA BATALLA"] if ready and key == mine else []
        if bool(report.get("recovered",false)):
            marks.append("COPIA DE SEGURIDAD RECUPERADA")
        slot_marks[key].text = " · ".join(marks)
        slot_marks[key].visible = not marks.is_empty()
        _word_button(key,ready,damaged)
        slot_buttons[key].visible = saving or ready
    status_label.text = _advice(any_found)

func _advice(any_found: bool) -> String:
    if saving:
        return "La batalla sigue donde estaba: guardar no termina el turno."
    return "Elige una partida para revisar y confirmar la carga." if any_found else "Aún no hay partidas guardadas. Puedes empezar una escaramuza."

func _word_button(key: String, ready: bool, damaged: bool) -> void:
    var button: Button = slot_buttons[key]
    if saving:
        button.disabled = key == Slots.AUTO
        button.text = "SE GUARDA SOLA" if key == Slots.AUTO else ("REEMPLAZAR" if ready or damaged else "GUARDAR AQUÍ")
        Chrome.emphasize(button,"secondary" if ready or damaged else "primary")
    else:
        button.disabled = not ready
        button.text = "REVISAR Y CARGAR"
        Chrome.emphasize(button,"primary" if key == Slots.AUTO else "secondary")
    button.add_theme_font_size_override("font_size",14 if ViewMode.small_letters(compact_landscape) else 16)

func _request(path: String) -> void:
    var key: String = Slots.key_of(path)
    if key.is_empty() or slot_buttons[key].disabled:
        return
    if saving and not Slots.used(key):
        _clear_pending()
        save_requested.emit(path)
        return
    _pending_path = path
    var recovery := " Se utilizará la copia válida recuperada." if not saving and bool(_preview_reports.get(path,{}).get("recovered",false)) else ""
    if saving:
        confirmation_label.text = "¿Reemplazar lo que hay en %s? Esa partida se pierde." % Slots.called(key)
    else:
        confirmation_label.text = "¿Cargar %s? Sustituirá la batalla activa.%s" % [Slots.called(key),recovery]
    confirmation_panel.show()
    status_label.text = "Nada cambia hasta que lo confirmes."
    status_label.show()

func _clear_pending() -> void:
    _pending_path = ""
    if confirmation_panel != null:
        confirmation_panel.hide()
        status_label.visible = not compact_landscape

# Keep the confirmation's own cancellation and status logic.
func request_system_back() -> void:
    if not is_visible_in_tree():
        return
    if transfer != null:
        transfer.go_back()
    elif confirmation_panel.visible:
        _cancel()
    else:
        back_requested.emit()

func _cancel() -> void:
    _clear_pending()
    status_label.text = "Cancelado. No ha cambiado nada."

func _confirm() -> void:
    var path: String = _pending_path
    if Slots.key_of(path).is_empty():
        return
    # Confirm the actual snapshot and its recovery status, not merely
    # that some valid file still exists. Refresh requires a new consent
    # if an external write changed the selected slot after its preview.
    var now: Dictionary = SaveStore.load_report(path)
    if now != _preview_reports.get(path,{}) or (not saving and now.get("state",{}).is_empty()):
        refresh_slots()
        status_label.text = "Esa ranura cambió mientras tanto. No se %s nada: vuelve a elegir." % ("guardó" if saving else "cargó")
        status_label.show()
        return
    _clear_pending()
    if saving:
        save_requested.emit(path)
    else:
        load_requested.emit(path)
