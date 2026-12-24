extends PanelContainer
class_name TarvokaResultsPanel

const SafeOverlay = preload("res://scripts/ui/OverlaySafeLayout.gd")
var _safe_overlay_viewport := Rect2()
var _safe_overlay_key: Array = []

signal map_requested
signal new_battle_requested
signal home_requested

const Data = preload("res://scripts/ui/ResultsData.gd")
const GameUiTheme = preload("res://scripts/ui/GameUiTheme.gd")
const CommanderStrip = preload("res://scripts/ui/CommanderIdentityStrip.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")

var title_label: Label
var cause_label: Label
var story_label: Label
var stats_column: VBoxContainer
var commander_matchup: Control
var result_columns: BoxContainer
var stats_scroll: ScrollContainer
var identity_scroll: ScrollContainer
var action_buttons: HBoxContainer
var _body_stack: VBoxContainer
var _statistics_stack: VBoxContainer
var _scroll_content: VBoxContainer
var _statistics_heading: Label
var _statistics_divider: HSeparator
var _panel_style: StyleBoxFlat
var _identity_style: StyleBoxFlat
var _statistics_style: StyleBoxFlat
var _side_labels: Array[String] = ["AZUL","ROJO"]
var _side_tints: Array[Color] = [Color("#82C5FF"),Color("#FF9D96")]
var hint_label: Label
var _data: Dictionary = {}
var report_viewer := -1

# Read-only, mobile-first terminal screen. The battlefield remains mounted,
# and returning to the map does NOT start a new turn or delete autosaves.
func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_STOP
    var panel_style: StyleBoxFlat = GameUiTheme.box_style(Color("#0B263B"),GameUiTheme.EDGE_BRIGHT,10,14)
    panel_style.content_margin_left = 17
    panel_style.content_margin_right = 17
    panel_style.content_margin_top = 18
    panel_style.content_margin_bottom = 18
    _panel_style = panel_style
    add_theme_stylebox_override("panel",panel_style)

    var main := VBoxContainer.new()
    main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    main.size_flags_vertical = Control.SIZE_EXPAND_FILL
    main.add_theme_constant_override("separation",10)
    add_child(main)
    _body_stack = main
    # Landscape screen: winner and approved commander portraits remain visible
    # at left while the truthful recorded statistics scroll independently at
    # right. Both sides share the same battle state, never fabricated data.
    result_columns = BoxContainer.new()
    result_columns.name = "ResultadosHorizontales"
    result_columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    result_columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
    result_columns.add_theme_constant_override("separation",12)
    main.add_child(result_columns)

    var identity_card := PanelContainer.new()
    identity_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    identity_card.size_flags_stretch_ratio = 0.98
    _identity_style = GameUiTheme.box_style(Color("#10283A"),GameUiTheme.EDGE,8,10)
    identity_card.add_theme_stylebox_override("panel",_identity_style)
    result_columns.add_child(identity_card)
    # Keep the outcome/commander content independently scrollable only
    # when its natural minimum height would compete with the fixed actions.
    identity_scroll = ScrollContainer.new()
    identity_scroll.name = "ResultadoComandantesScroll"
    identity_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    identity_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    identity_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    identity_card.add_child(identity_scroll)
    var identity_stack := VBoxContainer.new()
    identity_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    identity_stack.add_theme_constant_override("separation",10)
    identity_scroll.add_child(identity_stack)
    var outcome_heading := _label("DESENLACE",14,GameUiTheme.GOLD)
    identity_stack.add_child(outcome_heading)
    title_label = _label("RESULTADOS",27,Color("#F6D78F"))
    title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    identity_stack.add_child(title_label)
    cause_label = _label("",15,Color("#C2D6E1"))
    cause_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    identity_stack.add_child(cause_label)
    commander_matchup = CommanderStrip.new()
    commander_matchup.name = "ComandantesDelResultado"
    identity_stack.add_child(commander_matchup)
    story_label = _label("",16,GameUiTheme.TEXT)
    story_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    identity_stack.add_child(story_label)

    var statistics_card := PanelContainer.new()
    statistics_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    statistics_card.size_flags_stretch_ratio = 1.02
    _statistics_style = GameUiTheme.box_style(Color("#0D2232"),GameUiTheme.EDGE_BRIGHT,8,9)
    statistics_card.add_theme_stylebox_override("panel",_statistics_style)
    result_columns.add_child(statistics_card)
    var statistics_stack := VBoxContainer.new()
    statistics_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
    statistics_stack.add_theme_constant_override("separation",7)
    statistics_card.add_child(statistics_stack)
    _statistics_stack = statistics_stack
    _statistics_heading = _label("BALANCE DE FUERZAS",16,GameUiTheme.GOLD)
    statistics_stack.add_child(_statistics_heading)
    _statistics_divider = HSeparator.new()
    statistics_stack.add_child(_statistics_divider)
    stats_scroll = ScrollContainer.new()
    stats_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    stats_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    statistics_stack.add_child(stats_scroll)
    _scroll_content = VBoxContainer.new()
    _scroll_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _scroll_content.add_theme_constant_override("separation",6)
    stats_scroll.add_child(_scroll_content)
    stats_column = VBoxContainer.new()
    stats_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    stats_column.add_theme_constant_override("separation",8)
    _scroll_content.add_child(stats_column)
    hint_label = _label("«Ver mapa» muestra cómo quedó el campo de batalla.",12,Color("#9FB3C4"))
    statistics_stack.add_child(hint_label)

    action_buttons = HBoxContainer.new()
    action_buttons.name = "AccionesResultadoFijas"
    action_buttons.add_theme_constant_override("separation",6)
    main.add_child(action_buttons)
    _button(action_buttons,"Ver mapa",func(): map_requested.emit())
    _button(action_buttons,"Otra batalla",func(): new_battle_requested.emit())
    _button(action_buttons,"Inicio",func(): home_requested.emit())
    get_viewport().size_changed.connect(_reflow)
    _reflow()
    hide()

func _label(text_value: String,size: int,color: Color) -> Label:
    var label := Label.new()
    label.text = text_value
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    label.add_theme_color_override("font_color",color)
    label.add_theme_font_size_override("font_size",size)
    return label

func _button(parent: HBoxContainer,caption: String,callback: Callable) -> void:
    var button := Button.new()
    button.text = caption
    button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    button.custom_minimum_size.y = 49
    button.add_theme_font_size_override("font_size",14)
    button.pressed.connect(callback)
    parent.add_child(button)
    if caption == "Otra batalla":
        GameUiTheme.emphasize(button,"primary")

func apply_safe_viewport_rect(safe: Rect2) -> bool:
    var local: Rect2=SafeOverlay.parent_rect(self,safe)
    if not local.has_area():
        return false
    var key: Array=[safe,local,(get_parent() as Control).size]
    if key==_safe_overlay_key:
        return true
    _safe_overlay_viewport=safe
    _safe_overlay_key=key
    _reflow()
    return true

func clear_safe_viewport_rect() -> void:
    if not _safe_overlay_viewport.has_area():
        return
    _safe_overlay_viewport=Rect2()
    _safe_overlay_key.clear()
    _reflow()

func _reflow() -> void:
    var safe: Rect2=SafeOverlay.parent_rect(self,_safe_overlay_viewport)
    var size_rect: Vector2 = safe.size if safe.has_area() else get_viewport_rect().size
    var portrait: bool = size_rect.y > size_rect.x
    var landscape_compact: bool = not portrait and size_rect.y < 570.0
    var very_short: bool = size_rect.y < 450.0
    if identity_scroll != null:
        identity_scroll.vertical_scroll_mode = (
            ScrollContainer.SCROLL_MODE_AUTO if very_short
            else ScrollContainer.SCROLL_MODE_DISABLED)
        if not very_short:
            identity_scroll.scroll_vertical = 0
    if result_columns != null:
        result_columns.vertical = portrait
    # Reserve the body height for actual metrics, not static decoration.
    # The original fixed caption and header consumed the scroll viewport.
    if _panel_style != null:
        _panel_style.content_margin_top = 8 if very_short else 18
        _panel_style.content_margin_bottom = 8 if very_short else 18
        _panel_style.content_margin_left = 9 if very_short else 17
        _panel_style.content_margin_right = 9 if very_short else 17
        _identity_style.content_margin_top = 5 if very_short else 10
        _identity_style.content_margin_bottom = 5 if very_short else 10
        _statistics_style.content_margin_top = 5 if very_short else 9
        _statistics_style.content_margin_bottom = 5 if very_short else 9
        _body_stack.add_theme_constant_override("separation",6 if very_short else 10)
        _statistics_stack.add_theme_constant_override("separation",4 if very_short else 7)
        _place_statistics_chrome(very_short)
        stats_scroll.custom_minimum_size.y = 44.0
        identity_scroll.custom_minimum_size.y = 44.0
    set_anchor(SIDE_LEFT,0.04 if portrait else (0.04 if landscape_compact else 0.10))
    set_anchor(SIDE_RIGHT,0.96 if portrait else (0.96 if landscape_compact else 0.90))
    offset_left = 0
    offset_right = 0
    if portrait:
        # On tall Android screens, the old 79%-height sheet left a long
        # empty lower half when the battle had just three result metrics.
        # Limit its size while keeping the metric list scrollable.
        # Short match reports should not have 150+ blank pixels below the
        # last stat. More complex economic/territorial games retain room for
        # a scrolling metric list.
        var metric_count: int = 3
        if bool(_data.get("has_relay",false)):
            metric_count += 1
        if bool(_data.get("has_economy",false)):
            metric_count += 4
        var panel_height: float = minf(size_rect.y*0.76,
            clampf(440.0 + metric_count*55.0,605.0,680.0))
        set_anchor(SIDE_TOP,0.5)
        set_anchor(SIDE_BOTTOM,0.5)
        offset_top = -panel_height*0.5
        offset_bottom = panel_height*0.5
    else:
        set_anchor(SIDE_TOP,0.025 if very_short else 0.07)
        set_anchor(SIDE_BOTTOM,0.975 if very_short else 0.92)
        offset_top = 0
        offset_bottom = 0
    SafeOverlay.remap_legacy_anchors(self,safe)

# Text remains available at every size. On short screens it scrolls with
# the metrics; on larger screens the original fixed header/footer return.
func _place_statistics_chrome(compact: bool) -> void:
    var target: VBoxContainer = _scroll_content if compact else _statistics_stack
    if _statistics_heading.get_parent() != target:
        _statistics_heading.reparent(target,false)
        _statistics_divider.reparent(target,false)
        hint_label.reparent(target,false)
        target.move_child(_statistics_heading,0)
        target.move_child(_statistics_divider,1)
        target.move_child(hint_label,target.get_child_count()-1)

func _line(label_text: String,blue: String,red: String) -> void:
    var panel := PanelContainer.new()
    var style: StyleBoxFlat = GameUiTheme.box_style(Color("#0D2335"),GameUiTheme.EDGE,7,10)
    style.content_margin_left = 10
    style.content_margin_right = 10
    style.content_margin_top = 8
    style.content_margin_bottom = 8
    panel.add_theme_stylebox_override("panel",style)
    stats_column.add_child(panel)
    var row := VBoxContainer.new()
    row.add_theme_constant_override("separation",4)
    panel.add_child(row)
    row.add_child(_label(label_text,13,Color("#E6D6AE")))
    var metrics := HBoxContainer.new()
    row.add_child(metrics)
    var blue_value := _label(_side_labels[0]+"  "+blue,15,_side_tints[0])
    blue_value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    metrics.add_child(blue_value)
    var red_value := _label(_side_labels[1]+"  "+red,15,_side_tints[1])
    red_value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    metrics.add_child(red_value)
    # Who holds more, at a glance.
    var share := HBoxContainer.new()
    share.add_theme_constant_override("separation",2)
    row.add_child(share)
    var amounts := [maxf(blue.to_float(),0.0),maxf(red.to_float(),0.0)]
    for side in [0,1]:
        var bar := ColorRect.new()
        bar.color = _side_tints[side] if amounts[0]+amounts[1] > 0.0 else Color("#24415A")
        bar.custom_minimum_size.y = 4
        bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        bar.size_flags_stretch_ratio = maxf(amounts[side],0.02*(amounts[0]+amounts[1])) if amounts[0]+amounts[1] > 0.0 else 1.0
        share.add_child(bar)

func _side_name(state: Dictionary, side: int) -> String:
    if Identity.Commands.present(state.get("economy")):
        return "BANDO %d" % (side+1)
    return Identity.name_for(state,side) if state.has(Identity.STATE_FIELD) else ("AZUL" if side == 0 else "ROJO")

func _clear() -> void:
    for child in stats_column.get_children():
        stats_column.remove_child(child)
        child.queue_free()

# Retire detached metric controls and old titles when authority is lost.
func retire_report() -> void:
    _data = {"valid":false}
    report_viewer = -1
    _clear()
    title_label.text = ""
    cause_label.text = ""
    commander_matchup.hide()
    hide()

func open_for(state: Dictionary, viewer: int = 0) -> bool:
    if viewer not in [0,1]:
        retire_report()
        return false
    _data = Data.report(state)
    if not _data["valid"]:
        retire_report()
        return false
    report_viewer = viewer
    _clear()
    identity_scroll.scroll_vertical = 0
    stats_scroll.scroll_vertical = 0
    commander_matchup.bind_state(state,false)
    commander_matchup.show()
    # Preserve the typed Array[String]; Godot 4 rejects replacing it
    # with an untyped conditional array at runtime.
    _side_labels[0] = _side_name(state,0)
    _side_labels[1] = _side_name(state,1)
    _side_tints[0] = Identity.color_for(state,0) if state.has(Identity.STATE_FIELD) else Color("#82C5FF")
    _side_tints[1] = Identity.color_for(state,1) if state.has(Identity.STATE_FIELD) else Color("#FF9D96")
    var winner: int = int(_data["winner"])
    var victory: bool = winner == viewer
    var winner_name: String = Identity.name_for(state,winner).to_upper()
    if not state.has(Identity.STATE_FIELD):
        winner_name = "AZUL" if winner == 0 else "ROJO"
    title_label.text = "VICTORIA" if victory else "DERROTA"
    title_label.add_theme_color_override("font_color",Color("#8FE3B6") if victory else Color("#FFA19B"))
    cause_label.text = "Gana %s · %s" % [winner_name,str(_data["cause"]).trim_prefix("Victoria ")]
    story_label.text = str(Data.banner(state,viewer)["detail"]).get_slice("\n",0)
    var ledger: Variant = state.get("economy")
    if ledger is Dictionary and ledger.get("turn") is int:
        story_label.text += "\nRondas jugadas: %d" % (int(ledger["turn"])/Identity.Commands.count(ledger)+1)
    _line("Unidades supervivientes",str(_data["survivors"][0]),str(_data["survivors"][1]))
    _line("PV restante",str(_data["hp"][0]),str(_data["hp"][1]))
    _line("Unidades perdidas",str(_data["recorded_losses"][0]),str(_data["recorded_losses"][1]))
    if bool(_data["has_relay"]):
        _line("Puntuación de relés (meta %d)" % int(_data["signal_target"]),
            str(_data["signal"][0]),str(_data["signal"][1]))
    if bool(_data["has_economy"]):
        _line("Ciudades controladas",str(_data["cities"][0]),str(_data["cities"][1]))
        _line("Bases productoras",str(_data["bases"][0]),str(_data["bases"][1]))
        _line("Ingresos por turno",str(_data["income"][0]),str(_data["income"][1]))
        _line("Créditos restantes",str(_data["credits"][0]),str(_data["credits"][1]))
    _reflow() # The number of metric cards determines the mobile sheet height.
    show()
    return true

func _unhandled_key_input(event: InputEvent) -> void:
    if visible and event.is_action_pressed("ui_cancel"):
        map_requested.emit()
        get_viewport().set_input_as_handled()
