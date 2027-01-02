extends PanelContainer
class_name TarvokaSkirmishSetup

const Relays = preload("res://scripts/core/RelayControl.gd")
const SIGNAL_TARGETS := [Relays.DEFAULT_TARGET, 10, Relays.MAX_TARGET]
const SafeMenuExtent = preload("res://scripts/ui/MenuSafeLayout.gd")

signal start_requested(options: Dictionary)
signal back_requested
signal factions_requested
signal custom_map_requested(state: Dictionary)
const MapEditor = preload("res://scripts/community/PlayerMapEditorScreen.gd")
var map_editor: Control
var editor_button: Button
var layout: VBoxContainer

const Catalog = preload("res://scripts/ui/SkirmishMapCatalog.gd")
const MapCode = preload("res://scripts/ui/SkirmishMapCode.gd")
const Conquest = preload("res://scripts/core/ConquestOpening.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Backplate = preload("res://scripts/ui/GameUiBackdrop.gd")
const MapPreview = preload("res://scripts/ui/BattlefieldPreview.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Winter = preload("res://scripts/ui/WinterBattleBiome.gd")
const Weather = preload("res://scripts/core/Weather.gd")

var scenario_picker: OptionButton
var biome_picker: OptionButton
var size_picker: OptionButton
const Powers = preload("res://scripts/core/CommanderPowers.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")
var evolution_toggle := CheckButton.new()
var power_preview := Label.new()
# Who plays (Edwin, 23-dic): teams of up to four against up to four, or
# everybody alone. Together they make a MatchCommands format; "" is the duel.
const FREE_FORMATS := ["ffa","ffa6","ffa8"]
var format_picker: OptionButton
var allies_picker: OptionButton
var rivals_picker: OptionButton
var free_picker: OptionButton
var people_picker: OptionButton
const Levels = preload("res://scripts/core/Difficulty.gd")
const DifficultyPicker = preload("res://scripts/ui/DifficultyPicker.gd")
var level_picker: DifficultyPicker
var level_heading: Label
var rounds_picker: OptionButton
const ROUNDS := [0,15,25,40]
var _format := ""
var _over_wifi := false
# Kept as they are when a map is rolled at random; everything else changes.
var size_lock := CheckBox.new()
var biome_lock := CheckBox.new()
var weather_lock := CheckBox.new()
var legend: Label
# One picker for each command beyond the first of its side, and the nations
# asked for in every format (index = command, "" = automatic).
var nation_pickers: Array[OptionButton] = []
var _nation_commands: Array[int] = []
var _nation_wishes: Dictionary = {}
var _buildings_key: Array = []
var _buildings: Array = []
var _cities := 0
var roster_picker: OptionButton
var fog_picker: OptionButton
var weather_picker: OptionButton
var weather_cycle_picker: OptionButton
# Enemy intel shown when an enemy is tapped (Edwin, 20-dic). Fixed at start.
var enemy_intel_picker: OptionButton
# Complete army with its bases, or conquest; both with every class.
const FULL_ARMY := 2
const BUILDINGS := {"armor_plant":"Talleres de Blindados","artillery_depot":"Depósitos de artillería",
    "drone_center":"Centros de drones","airbase":"Bases aéreas","shipyard":"Astilleros"}
var building_toggles: Dictionary = {}
var objective_picker: OptionButton
var signal_picker: OptionButton
var balance_picker: OptionButton
var first_picker: OptionButton
var seed_picker: SpinBox
var generate_button: Button
var catalog_picker: OptionButton
var map_code_field: LineEdit
var map_code_status: Label
var copy_map_button: Button
var paste_map_button: Button
var apply_map_button: Button
var summary: Label
var start_button: Button
var map_preview: Control
var map_section:Label
var map_title:=Label.new()
var preview_caption: Label
var selected_factions: Dictionary = Identity.defaults()
var faction_summary: Label
var faction_button: Button
var footer_faction_button: Button
var faction_portraits: Array[TextureRect] = []
var faction_names: Array[Label] = []
var rival_rank: Label
var faction_crests: Array[TextureRect] = []
var briefing_line: Label
var heading: Label
var preflight_columns: BoxContainer
var map_scroll: ScrollContainer
var rules_scroll: ScrollContainer

# Preflight overlay. Changing these widgets NEVER touches game state.
# Main translates the values into its existing authoritative pickers, then
# offers the same new-game confirmation as the legacy settings page.
func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_STOP
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var bg := StyleBoxFlat.new()
    bg.bg_color = Color("#081824")
    bg.border_color = Chrome.EDGE_BRIGHT
    bg.border_width_top = 3
    bg.content_margin_left = 12
    bg.content_margin_right = 12
    bg.content_margin_top = 8
    bg.content_margin_bottom = 8
    add_theme_stylebox_override("panel",bg)
    var backdrop := Backplate.new()
    backdrop.mode = "command"
    add_child(backdrop)

    layout = VBoxContainer.new()
    layout.add_theme_constant_override("separation",8)
    layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
    add_child(layout)
    var header := HBoxContainer.new()
    layout.add_child(header)
    heading = Label.new()
    heading.text = "ESCARAMUZA"
    heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    heading.add_theme_color_override("font_color",Color("#F1D58C"))
    heading.add_theme_font_size_override("font_size",26)
    header.add_child(heading)
    var header_tag := Label.new()
    header_tag.text = "DESPLIEGUE · PARTIDA PERSONALIZADA"
    header_tag.add_theme_font_size_override("font_size",13)
    header_tag.add_theme_color_override("font_color",Chrome.MUTED)
    header_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    header.add_child(header_tag)
    var back := Button.new()
    back.text = "Volver"
    back.custom_minimum_size = Vector2(90,46)
    back.pressed.connect(func(): back_requested.emit())
    header.add_child(back)
    Chrome.emphasize(back,"secondary")

    # Real landscape composition: terrain and mission on the left; chosen
    # factions and battle rules on the right. Both columns scroll independently.
    # This replaces one excessively long vertical preflight on Android.
    # The overview always stays in sight as each scroll column moves.
    briefing_line = Label.new()
    briefing_line.name = "ResumenCompactoEnVivo"
    briefing_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    briefing_line.add_theme_font_size_override("font_size",13)
    briefing_line.add_theme_color_override("font_color",Chrome.GOLD)
    layout.add_child(briefing_line)

    preflight_columns = BoxContainer.new()
    preflight_columns.name = "ConfiguracionHorizontal"
    preflight_columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    preflight_columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
    preflight_columns.add_theme_constant_override("separation",12)
    layout.add_child(preflight_columns)

    map_scroll = ScrollContainer.new()
    map_scroll.name = "EscenarioYMapa"
    map_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    map_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    map_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    preflight_columns.add_child(map_scroll)
    var content := VBoxContainer.new()
    content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    content.add_theme_constant_override("separation",8)
    map_scroll.add_child(content)

    rules_scroll = ScrollContainer.new()
    rules_scroll.name = "BandosYReglas"
    rules_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    rules_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    rules_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    preflight_columns.add_child(rules_scroll)
    var rules_content := VBoxContainer.new()
    rules_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    rules_content.add_theme_constant_override("separation",8)
    rules_scroll.add_child(rules_content)

    map_section=_section(content,"01  /  MAPA Y TERRENO")
    scenario_picker = _picker(content,"Escenario",[
        "Campo abierto","Bosque de las Dos Rutas","Puentes de la Cuenca",
        "Costa de las Dos Bahías","Mapa aleatorio (semilla)","Geografía del bioma",
        "Todo al azar · relieve, agua, caminos y pueblos"
    ])
    var seed_row := HBoxContainer.new()
    seed_row.add_theme_constant_override("separation",8)
    content.add_child(seed_row)
    var seed_caption := Label.new()
    seed_caption.text = "Semilla"
    seed_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    seed_row.add_child(seed_caption)
    seed_picker = SpinBox.new()
    seed_picker.min_value = Scenarios.MIN_SEED
    seed_picker.max_value = Scenarios.MAX_SEED
    seed_picker.step = 1
    seed_picker.value = 12345
    seed_picker.custom_minimum_size = Vector2(136,48)
    seed_picker.value_changed.connect(func(_v: float): _changed(true))
    seed_row.add_child(seed_picker)
    generate_button = _map_button(seed_row,"Mapa al azar",_generate_map)
    Chrome.emphasize(generate_button,"primary")
    # What the player wants to keep; choosing one by hand also keeps it.
    var locks := HBoxContainer.new()
    locks.name = "FijarAlSortear"
    content.add_child(locks)
    var locks_caption := Label.new()
    locks_caption.text = "Fijar"
    locks.add_child(locks_caption)
    for entry in [[size_lock,"Tamaño"],[biome_lock,"Bioma"],[weather_lock,"Clima"]]:
        var lock: CheckBox = entry[0]
        lock.text = entry[1]
        lock.custom_minimum_size.y = 48
        lock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        lock.tooltip_text = "No cambia al pulsar Mapa al azar"
        locks.add_child(lock)
    catalog_picker = OptionButton.new()
    catalog_picker.custom_minimum_size.y = 48
    catalog_picker.fit_to_longest_item = false
    catalog_picker.clip_text = true
    catalog_picker.get_popup().max_size = Vector2i(660,360)
    catalog_picker.get_popup().add_theme_constant_override("v_separation",22)
    catalog_picker.add_item("Catálogo · %d mapas tácticos" % Catalog.MAPS.size())
    catalog_picker.set_item_disabled(0,true)
    for entry in Catalog.MAPS:
        var dims: Vector2i = MapPreview.SIZES[entry.size]
        var type: String = ["Campo","Rutas","Puentes","Costa"][Scenarios.seeded_template(entry.seed)]
        catalog_picker.add_item("%s  ·  %s  ·  %d×%d" % [entry.name,type,dims.x,dims.y])
    catalog_picker.item_selected.connect(_select_catalog_map)
    content.add_child(catalog_picker)
    # Live preview reuses the real scenario generator. Pure UI: it never
    # creates units, reveals fog from a running match or replaces save data.
    var map_card := PanelContainer.new()
    map_card.add_theme_stylebox_override("panel",
        Chrome.box_style(Color("#10293B"),Chrome.EDGE_BRIGHT,10,10))
    content.add_child(map_card)
    var map_column := VBoxContainer.new()
    map_column.add_theme_constant_override("separation",6)
    map_card.add_child(map_column)
    map_title.text = "RECONOCIMIENTO DEL TERRENO"
    map_title.add_theme_color_override("font_color",Chrome.GOLD)
    map_title.add_theme_font_size_override("font_size",15)
    map_column.add_child(map_title)
    map_preview = MapPreview.new()
    map_preview.name = "VistaPreviaRealDelTerreno"
    map_column.add_child(map_preview)
    preview_caption = Label.new()
    preview_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    preview_caption.add_theme_font_size_override("font_size",13)
    preview_caption.add_theme_color_override("font_color",Chrome.MUTED)
    map_column.add_child(preview_caption)
    legend = Label.new()
    legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    legend.add_theme_font_size_override("font_size",13)
    legend.add_theme_color_override("font_color",Chrome.MUTED)
    map_column.add_child(legend)

    biome_picker = _picker(content,"Bioma · nueve paisajes",[
        "Valle boscoso · templado",
        "Bioma nevado · pinos, nieve y hielo",
        "Cañón rocoso · montañas secas",
        "Delta costero · bosque húmedo y litoral",
        "Desierto · arena y dunas",
        "Urbano · plazas y asfalto",
        "Selva tropical · palmeras",
        "Pantanos · barro y juncos",
        "Archipiélagos · playas e islas"
    ])
    biome_picker.item_selected.connect(func(_index: int): biome_lock.set_pressed_no_signal(true))
    size_picker = _picker(content,"Tamaño",[])
    var size_names := ["10 x 8 · Rápida","24 x 18 · Mapa amplio","40 x 30 · Gran batalla",
        "16 x 12 · Duelo corto","32 x 24 · Alianzas","48 x 36 · Guerra total"]
    for id: int in Conquest.Rules.SIZE_ORDER:
        size_picker.add_item(size_names[id],id)
    size_picker.item_selected.connect(func(_index: int): size_lock.set_pressed_no_signal(true))
    editor_button = Button.new()
    editor_button.text = "CREA TU PROPIO MAPA EN 3D"
    editor_button.custom_minimum_size.y = 52
    editor_button.pressed.connect(open_map_editor)
    content.add_child(editor_button)
    Chrome.emphasize(editor_button,"secondary")
    _build_map_exchange(content)

    content = rules_content
    level_heading = _section(content,"DIFICULTAD DEL RIVAL")
    level_picker = DifficultyPicker.new()
    level_picker.tooltip_text = Levels.FAIR
    level_picker.item_selected.connect(func(_index: int):
        Levels.prefer(level_picker.level())
        _changed(true))
    content.add_child(level_picker)
    _section(content,"02  /  LA BATALLA")
    roster_picker = _picker(content,"Comienzo",[])
    roster_picker.add_item("Con ejército y todas las bases",FULL_ARMY)
    roster_picker.add_item("Conquista · infantería y ciudades por tomar",Conquest.ROSTER_ID)
    format_picker = _picker(content,"Batalla",["Equipos y alianzas","Todos contra todos"])
    format_picker.name = "FormatoPartida"
    allies_picker = _picker(content,"Tu equipo",["Solo tú","Tú y 1 aliado","Tú y 2 aliados","Tú y 3 aliados"])
    rivals_picker = _picker(content,"Rivales",["1 rival","2 rivales","3 rivales","4 rivales"])
    free_picker = _picker(content,"Rivales",["3 rivales, sin alianzas","5 rivales, sin alianzas","7 rivales, sin alianzas"])
    people_picker = _picker(content,"Personas",["Una · los aliados son IA","Dos en este móvil, mismo equipo"])

    _section(content,"03  /  FACCIONES Y COMANDANTES")
    var faction_card := PanelContainer.new()
    faction_card.add_theme_stylebox_override("panel",
        Chrome.box_style(Color("#0D273A"),Chrome.GOLD,10,12))
    content.add_child(faction_card)
    var faction_column := VBoxContainer.new()
    faction_column.add_theme_constant_override("separation",8)
    faction_card.add_child(faction_column)
    var match_row := HBoxContainer.new()
    match_row.add_theme_constant_override("separation",7)
    faction_column.add_child(match_row)
    for side in range(2):
        var profile := PanelContainer.new()
        profile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        profile.add_theme_stylebox_override("panel",
            Chrome.box_style(Color("#10283A"),Chrome.EDGE,7,5))
        match_row.add_child(profile)
        var profile_column := VBoxContainer.new()
        profile_column.add_theme_constant_override("separation",3)
        profile.add_child(profile_column)
        var rank := Label.new()
        rank.text = "TU EJÉRCITO" if side == 0 else "RIVAL"
        rival_rank = rank
        rank.add_theme_font_size_override("font_size",13)
        rank.add_theme_color_override("font_color",Chrome.GOLD)
        profile_column.add_child(rank)
        var member := HBoxContainer.new()
        member.add_theme_constant_override("separation",5)
        profile_column.add_child(member)
        var portrait := TextureRect.new()
        portrait.custom_minimum_size = Vector2(75,68)
        portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
        portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
        portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
        member.add_child(portrait)
        faction_portraits.append(portrait)
        var crest := TextureRect.new()
        crest.name = "EscudoOficialBandos%d" % side
        crest.custom_minimum_size = Vector2(38,43)
        crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
        crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
        crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
        crest.tooltip_text = "Emblema oficial de la facción"
        member.add_child(crest)
        faction_crests.append(crest)
        var name := Label.new()
        name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        name.add_theme_font_size_override("font_size",13)
        member.add_child(name)
        faction_names.append(name)
    faction_summary = Label.new()
    faction_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    faction_summary.add_theme_color_override("font_color",Chrome.TEXT)
    faction_summary.add_theme_font_size_override("font_size",14)
    faction_column.add_child(faction_summary)
    for i in range(Conquest.Commands.MAX_COMMANDS-2):
        var field: OptionButton = _picker(faction_column,"Nación",Style.FACTIONS.map(func(info): return info["name"]))
        field.name = "NacionDeMando%d" % i
        field.item_selected.disconnect(field.item_selected.get_connections()[0]["callable"])
        field.item_selected.connect(_choose_nation.bind(i))
        field.get_parent().visible = false
        nation_pickers.append(field)
    faction_button = Button.new()
    faction_button.text = "CAMBIAR FACCIONES  ·  8 DISPONIBLES"
    faction_button.custom_minimum_size.y = 54
    faction_button.pressed.connect(func(): factions_requested.emit())
    Chrome.emphasize(faction_button,"primary")
    faction_column.add_child(faction_button)

    _section(content,"04  /  REGLAS DE COMBATE")
    fog_picker = _picker(content,"Visibilidad",["Mapa descubierto","Niebla de guerra"])
    evolution_toggle.name = "Evolucion"
    evolution_toggle.text = "Evolución y poderes de facción"
    evolution_toggle.custom_minimum_size.y = 52
    evolution_toggle.set_pressed_no_signal(true)
    evolution_toggle.toggled.connect(func(_on:bool): _changed(true))
    content.add_child(evolution_toggle)
    power_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    power_preview.add_theme_color_override("font_color",Chrome.TEXT)
    content.add_child(power_preview)
    objective_picker = _picker(content,"Victoria",["Eliminar al rival","Control territorial"])
    rounds_picker = _picker(content,"Duración",["Sin límite de rondas","15 rondas · partida corta","25 rondas","40 rondas · partida larga"])
    rounds_picker.name = "Duracion"
    rounds_picker.tooltip_text = "Al acabar la última ronda gana quien conserve más ejército y edificios."
    signal_picker = _picker(content,"Señal",["5 puntos · rápida","10 puntos · media","20 puntos · larga"])
    signal_picker.get_popup().add_theme_constant_override("v_separation",22)
    balance_picker = _picker(content,"Equilibrio",["Entrenamiento","Dos fuerzas simétricas"])
    first_picker = _picker(content,"Primer turno",["Empiezas tú","Empieza el rival"])

    weather_picker = _picker(content,"Clima",[
        "Despejado · movilidad normal",
        "Lluvia · ruedas frenan fuera de carretera",
        "Nieve · hielo y terreno difícil"
    ])
    weather_picker.item_selected.connect(func(_index: int): weather_lock.set_pressed_no_signal(true))
    weather_cycle_picker = _picker(content,"Cambios",[
        "Sin cambios de clima",
        "El clima cambia durante la batalla"
    ])
    enemy_intel_picker = _picker(content,"Info. enemiga",[
        "Completa · vida, movimiento y alcance",
        "Básica · solo tipo y vida"
    ])
    _section(content,"05  /  EDIFICIOS EN EL MAPA")
    var buildings := GridContainer.new()
    buildings.name = "EdificiosEnElMapa"
    buildings.columns = 2
    content.add_child(buildings)
    for kind in BUILDINGS:
        var toggle := CheckBox.new()
        toggle.text = BUILDINGS[kind]
        toggle.button_pressed = true
        toggle.custom_minimum_size.y = 48
        toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        toggle.tooltip_text = "Sin marcar: no aparece en el mapa ni se pueden comprar sus unidades"
        toggle.toggled.connect(func(_on: bool): _changed(true))
        buildings.add_child(toggle)
        building_toggles[kind] = toggle
    var buildings_help := Label.new()
    buildings_help.text = "Desmarca los que no quieras. Ciudades y cuarteles están siempre; los astilleros solo salen donde hay agua para navegar."
    buildings_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    buildings_help.add_theme_font_size_override("font_size",14)
    buildings_help.add_theme_color_override("font_color",Chrome.MUTED)
    content.add_child(buildings_help)
    _section(content,"06  /  ORDEN DE DESPLIEGUE")
    summary = Label.new()
    summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    summary.add_theme_font_size_override("font_size",16)
    summary.add_theme_color_override("font_color",Chrome.TEXT)
    var summary_card := PanelContainer.new()
    summary_card.add_theme_stylebox_override("panel",Chrome.box_style(Color("#122B3D"),Chrome.EDGE_BRIGHT,10,12))
    content.add_child(summary_card)
    summary_card.add_child(summary)

    var actions := HBoxContainer.new()
    actions.add_theme_constant_override("separation",6)
    layout.add_child(actions)
    # Keep faction selection reachable at all times on a phone. The
    # scrollable dossier still contains the detailed button for context.
    footer_faction_button = Button.new()
    footer_faction_button.text = "ELEGIR FACCIONES"
    footer_faction_button.custom_minimum_size.y = 54
    footer_faction_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    footer_faction_button.pressed.connect(func(): factions_requested.emit())
    actions.add_child(footer_faction_button)
    Chrome.emphasize(footer_faction_button,"secondary")
    start_button = Button.new()
    start_button.text = "INICIAR BATALLA"
    start_button.custom_minimum_size.y = 54
    start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    start_button.pressed.connect(func(): start_requested.emit(options()))
    actions.add_child(start_button)
    Chrome.emphasize(start_button,"success")
    get_viewport().size_changed.connect(_reflow)
    call_deferred("_reflow")
    apply_defaults()
    hide()

func _reflow() -> void:
    if map_preview == null or preflight_columns == null:
        return
    var viewport: Vector2 = SafeMenuExtent.extent(self)
    # Android is locked to landscape in project.godot. This fallback only
    # keeps tiny desktop/editor windows usable, never defines a portrait game.
    var narrow: bool = viewport.y > viewport.x * 1.12
    preflight_columns.vertical = narrow
    # Leave the actual map and all 48 px inputs above the fold on phones.
    var compact:bool=not narrow and viewport.y<600.0
    map_section.visible=not compact
    map_title.visible=not compact
    map_preview.custom_minimum_size = Vector2(250,150 if narrow else
        (162 if viewport.y < 600.0 else 222))
    map_scroll.size_flags_stretch_ratio = 1.13
    rules_scroll.size_flags_stretch_ratio = 1.0

func _section(parent: VBoxContainer, text_value: String) -> Label:
    var item := Label.new()
    item.text = text_value
    Chrome.section(item)
    parent.add_child(item)
    return item

func _picker(parent: VBoxContainer, caption: String, items: Array) -> OptionButton:
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation",6)
    parent.add_child(row)
    var label := Label.new()
    label.text = caption
    label.custom_minimum_size.x = 92
    row.add_child(label)
    var field := OptionButton.new()
    field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    field.fit_to_longest_item = false
    field.clip_text = true
    field.custom_minimum_size.y = 48
    for i in range(items.size()):
        field.add_item(str(items[i]),i)
    field.item_selected.connect(func(_index: int): _changed(true))
    row.add_child(field)
    return field

# Puts a MatchCommands format into the pickers.
func select_format(format: String) -> void:
    var free: int = FREE_FORMATS.find(format)
    format_picker.select(1 if free >= 0 else 0)
    free_picker.select(maxi(0,free))
    var homes: Array = Conquest.homes("" if free >= 0 else format)
    allies_picker.select(homes[0]-1)
    rivals_picker.select(homes[1]-1)
    people_picker.select(int(Conquest.Commands.FORMATS.get(format,{"human":[0]})["human"].size() > 1))

func _chosen_format() -> String:
    if format_picker.selected == 1:
        return FREE_FORMATS[free_picker.selected]
    return Conquest.Commands.team_format(allies_picker.selected+1,rivals_picker.selected+1,people_picker.selected == 1)

static func format_name(format: String) -> String:
    if format.is_empty():
        return "1 contra 1"
    var data: Dictionary = Conquest.Commands.FORMATS[format]
    var homes: Array = Conquest.homes(format)
    if data.get("free",false):
        return "Todos contra todos · tú y %d IA" % (homes[0]+homes[1]-1)
    var team := "%d contra %d" % homes
    if data["human"].size() > 1:
        return team+" · dos personas en el mismo móvil"
    return team+("" if homes[0] == 1 else (" · con 1 aliado IA" if homes[0] == 2 else " · con %d aliados IA" % (homes[0]-1)))

func _size_id() -> int:
    return size_picker.get_selected_id()

func _select_size(id: int) -> void:
    size_picker.select(size_picker.get_item_index(id))

# What a new match starts from: a map of its own, the complete army, every
# building and changing weather (Edwin, 23-dic).
func apply_defaults() -> void:
    select_format("")
    for lock in [size_lock,biome_lock,weather_lock]:
        lock.set_pressed_no_signal(false)
    for kind in building_toggles:
        building_toggles[kind].set_pressed_no_signal(true)
    evolution_toggle.set_pressed_no_signal(true)
    for picker in [biome_picker,signal_picker,weather_picker,objective_picker,first_picker,enemy_intel_picker]:
        picker.select(0)
    for picker in [fog_picker,weather_cycle_picker,balance_picker]:
        picker.select(1)
    level_picker.choose(Levels.preferred())
    rounds_picker.select(0)
    scenario_picker.select(Scenarios.WORLD_SCENARIO_ID)
    _select_size(1)
    select_army(FULL_ARMY)
    _changed()

func quick_choices(factions: Dictionary) -> void:
    apply_defaults()
    set_factions(factions)
    _select_size(MapPreview.SIZES.find(Vector2i(16,12)))
    size_lock.set_pressed_no_signal(true)
    _generate_map()
    size_lock.set_pressed_no_signal(false)
    rounds_picker.select(ROUNDS.find(25)) # Two dug-in armies could go on for ever.

func select_army(id: int) -> void:
    roster_picker.select(maxi(0,roster_picker.get_item_index(id)))

# Kinds of building the player has taken off the map.
func _without() -> Array:
    return building_toggles.keys().filter(func(kind): return not building_toggles[kind].button_pressed)
func load_choices(values: Dictionary) -> void:
    map_scroll.scroll_vertical = 0
    rules_scroll.scroll_vertical = 0
    map_code_field.clear()
    selected_factions = Identity.resolved(values.get("factions",{}))
    for name in ["scenario","biome","fog","weather","enemy_intel","objective","balance","first"]:
        var picker: OptionButton = get(name + "_picker")
        picker.select(clampi(int(values.get(name,0)),0,picker.item_count-1))
    level_picker.choose(values.get("level",Levels.USUAL))
    rounds_picker.select(maxi(0,ROUNDS.find(int(values.get("rounds",0)))))
    # Old matches with a smaller army come back with the complete one.
    select_army(int(values.get("roster",FULL_ARMY)))
    # These two are only changed by the player, never by the current match.
    if values.has("weather_cycle"):
        weather_cycle_picker.select(clampi(int(values["weather_cycle"]),0,1))
    if values.has("without"):
        for kind in building_toggles:
            building_toggles[kind].set_pressed_no_signal(kind not in values["without"])
    _select_size(clampi(int(values.get("size",0)),0,size_picker.item_count-1))
    signal_picker.select(maxi(0,SIGNAL_TARGETS.find(values.get("signal_target",Relays.DEFAULT_TARGET))))
    if values.has("evolution"):
        evolution_toggle.set_pressed_no_signal(values["evolution"])
    select_format(str(values.get("format","")))
    _format = _chosen_format() # Its size and rules come in the same values.
    _nation_wishes = {values.get("format",""):values.get("nations",[]).duplicate()}
    seed_picker.value = clampi(int(values.get("seed",12345)),Scenarios.MIN_SEED,Scenarios.MAX_SEED)
    _changed(true)

# A match over Wi-Fi: who plays each command is settled afterwards, when the
# phones come in, so nobody shares this one.
func set_duel(value: bool) -> void:
    _over_wifi = value
    heading.text = "PARTIDA POR WI-FI" if value else "ESCARAMUZA"
    if value:
        people_picker.select(0)
    editor_button.text = "JUGAR EN UN MAPA PROPIO" if value else "CREA TU PROPIO MAPA EN 3D"
    start_button.text = "CREAR Y VER EL CÓDIGO" if value else "INICIAR BATALLA"
    _changed(true)

func set_factions(values: Dictionary) -> void:
    if not Identity.is_valid(values):
        return
    selected_factions = values.duplicate(true)
    _changed(true)

func _changed(_manual: bool = false) -> void:
    if roster_picker == null or summary == null:
        return
    _settle_format()
    var conquest: bool = roster_picker.get_selected_id() == Conquest.ROSTER_ID
    signal_picker.get_parent().visible = objective_picker.selected == 1
    power_preview.visible = evolution_toggle.button_pressed
    if power_preview.visible:
        power_preview.text = "Tres niveles de tecnología y experiencia. Gestiona las mejoras en Mando → Evolución.\nEn un duelo, quien empieza da 3 órdenes en su primer turno y quien responde recibe %d créditos más." % Opening.REPLY_CREDITS
        if objective_picker.selected == 1 and not conquest and _format.is_empty() and MapPreview.SIZES[_size_id()] == Vector2i(10,8):
            power_preview.text += " En este tamaño empieza además con %d de señal." % Opening.signal_for(SIGNAL_TARGETS[signal_picker.selected])
        var fighting: Array = [selected_factions["0"],selected_factions["1"]] if _format.is_empty() else _nations()
        for nation in fighting:
            var profile:Array = Powers.POWERS[nation]
            power_preview.text += "\n%s · %s  —  %s" % [Style.faction_info(Identity.index_for(nation))["name"],profile[0],profile[1]]
    balance_picker.disabled = conquest
    objective_picker.disabled = not _format.is_empty()
    first_picker.disabled = not _format.is_empty()
    if conquest:
        balance_picker.select(1)
    _map_message("")
    var seeded: bool = Scenarios.uses_seed(scenario_picker.selected)
    var geographic: bool = scenario_picker.selected == Scenarios.GEOGRAPHIC_SCENARIO_ID
    seed_picker.editable = seeded
    var random_world: bool = scenario_picker.selected == Scenarios.WORLD_SCENARIO_ID
    generate_button.text = "Otro al azar" if random_world else "Mapa al azar"
    var catalog_index := Catalog.find_map(int(seed_picker.value),_size_id(),biome_picker.selected) if scenario_picker.selected == Scenarios.RANDOM_SCENARIO_ID else -1
    catalog_picker.select(catalog_index+1)
    var preset_summary: String = "%s · %s · %s" % [
        scenario_picker.get_item_text(scenario_picker.selected),
        size_picker.get_item_text(size_picker.selected),
        roster_picker.get_item_text(roster_picker.selected)
    ]
    preset_summary += "\n%s · %s" % [
        fog_picker.get_item_text(fog_picker.selected),
        objective_picker.get_item_text(objective_picker.selected)
    ]
    if objective_picker.selected == 1:
        preset_summary += " · %d de señal" % SIGNAL_TARGETS[signal_picker.selected]
    preset_summary += " · Bioma: %s" % [
        Winter.label_for(Winter.from_index(biome_picker.selected))]
    preset_summary += " · Clima: %s (%s)" % [
        ["Despejado","Lluvia","Nieve"][weather_picker.selected],
        "cambia al azar" if weather_cycle_picker.selected == 1 else "fijo"]
    var absent: Array = _without().map(func(kind): return str(BUILDINGS[kind]).to_lower())
    if not absent.is_empty():
        preset_summary += "\nSin %s." % ", ".join(absent)
    if seeded:
        preset_summary += "\nSemilla reproducible: %d" % int(seed_picker.value)
    var blue: String = Identity.name_for({Identity.STATE_FIELD:selected_factions},0)
    var red: String = Identity.name_for({Identity.STATE_FIELD:selected_factions},1)
    if faction_summary != null:
        faction_summary.text = "Poderes activos · consulta sus efectos en Reglas de combate." if power_preview.visible else "Sin poderes: todas las facciones combaten igual."
    if faction_portraits.size() == 2:
        for side in range(2):
            var key: String = str(selected_factions[str(side)])
            var index: int = Identity.index_for(key)
            faction_portraits[side].texture = Style.commander_texture(index)
            if faction_crests.size() == 2:
                faction_crests[side].texture = Style.emblem_texture(index)
                faction_crests[side].tooltip_text = "Escudo oficial de %s" % (blue if side == 0 else red)
            faction_names[side].text = blue if side == 0 else red
            faction_names[side].add_theme_color_override("font_color",Style.faction_color(index).lightened(0.30))
    var chosen_size: Vector2i = MapPreview.SIZES[_size_id()]
    map_preview.configure(scenario_picker.selected,_size_id(),int(seed_picker.value),
        Winter.from_index(biome_picker.selected))
    var buildings: Array = _preview_buildings(chosen_size) if conquest else []
    start_button.disabled = conquest and not Conquest.available(scenario_picker.selected,chosen_size)
    if conquest:
        preset_summary += "\n%d infantes y %d créditos por bando. %d ciudades a +%d por turno; conquista cuarteles y bases para producir más." % [
            Conquest.infantry_count(scenario_picker.selected,chosen_size),Conquest.credits(scenario_picker.selected,chosen_size),
            _cities if random_world else Conquest.city_count(scenario_picker.selected,chosen_size),Economy.DISTRICT_CITY_INCOME]
    if not _format.is_empty():
        preset_summary = _format_summary(preset_summary,chosen_size)
        faction_summary.text = _format_nations()
    _show_nations()
    rival_rank.text = "RIVAL" if _format.is_empty() else "RIVAL 1"
    summary.text = preset_summary + "\n%s vs. %s\nSe solicitará confirmación antes de sustituir la batalla actual." % [blue,red]
    if briefing_line != null:
        briefing_line.text = "RECONOCIMIENTO ACTIVO   ·   %s%s  |  %s  |  %s" % [
            "RIVAL "+Levels.title(computer_level()).to_upper()+"  |  " if plays_computer() else "",
            size_picker.get_item_text(size_picker.selected),
            "NIEBLA" if fog_picker.selected == 1 else "VISIÓN ABIERTA",
            "CLIMA VARIABLE" if weather_cycle_picker.selected == 1 else "CLIMA FIJO"]
    if map_preview != null:
        map_preview.show_buildings(buildings)
        legend.text = "Edificios con el color de su nación · dorados: por conquistar" if conquest else "Bosque · Carretera · Montaña · Agua / Azul y rojo: despliegue orientativo"
        if geographic:
            preview_caption.text = "Geografía del bioma · mismo mapa y cruces para ambos bandos."+_naval_note()
            return
        if random_world:
            preview_caption.text = "Todo al azar · %s · las dos mitades son iguales%s." % [
                size_picker.get_item_text(size_picker.selected),
                ", una girada respecto a la otra" if Conquest.Layout.turned(map_preview.preview_map) else ""]
            preview_caption.text += _naval_note()
            return
        var template := Scenarios.seeded_template(int(seed_picker.value)) if seeded else scenario_picker.selected
        var focus: String = ["Campo abierto · elige el eje de avance.",
            "Rutas interiores · compite por los accesos al centro.",
            "Dos cruces terrestres · controla los puentes.",
            "Costa · dos vías marítimas y un frente terrestre."][template]
        if template in [2,3] and not conquest:
            focus += " Sin astilleros." if "shipyard" in _without() else " Astilleros activos."
        preview_caption.text = focus


func _naval_note() -> String:
    if "shipyard" in _without():
        return " Sin astilleros."
    return " No hay agua para navegar: sin astilleros." if Conquest.Layout.seas(map_preview.preview_map).is_empty() else " Aguas navegables: con astilleros."

# Choosing a format of several commands brings the rules it needs; changing
# one of those rules afterwards goes back to the duel.
func _settle_format() -> void:
    var chosen: String = _chosen_format()
    if not chosen.is_empty() and chosen != _format:
        select_army(Conquest.ROSTER_ID)
        objective_picker.select(0)
        first_picker.select(0)
        # The size that suits so many, unless the player keeps another one.
        if not size_lock.button_pressed or not _size_fits(chosen,_size_id()):
            _select_size(Conquest.best_size(chosen))
    elif not chosen.is_empty() and (roster_picker.get_selected_id() != Conquest.ROSTER_ID or objective_picker.selected != 0 or not _size_fits(chosen,_size_id())):
        chosen = ""
        select_format("")
    _format = chosen
    var free: bool = format_picker.selected == 1
    allies_picker.get_parent().visible = not free
    rivals_picker.get_parent().visible = not free
    free_picker.get_parent().visible = free
    rounds_picker.get_parent().visible = not free
    people_picker.get_parent().visible = not free and allies_picker.selected > 0 and not _over_wifi
    # Two people over Wi-Fi: there is no computer to choose a level for.
    level_picker.visible = plays_computer()
    level_heading.visible = plays_computer()
    for i in range(size_picker.item_count):
        size_picker.set_item_disabled(i,not _size_fits(chosen,size_picker.get_item_id(i)))

static func _size_fits(format: String, id: int) -> bool:
    return Conquest.available_format(format,MapPreview.SIZES[id])

# The cities and bases of the battle about to start, in their colours.
func _preview_buildings(dims: Vector2i) -> Array:
    var format: String = _format
    var seed: int = Conquest.town_seed(scenario_picker.selected,int(seed_picker.value))
    var key: Array = [map_preview.preview_map,seed,format,selected_factions,_nation_wishes.get(format,[]),_without()]
    if key == _buildings_key:
        return _buildings
    _buildings_key = key.duplicate(true)
    var land: Array = map_preview.preview_map
    var economy: Dictionary = {}
    if not format.is_empty():
        economy = Conquest.deploy_format(format,land,false,seed,_without())["economy"]
        if not economy.is_empty():
            economy[Identity.Commands.FIELD][Identity.Commands.NATIONS] = _nations()
    elif Conquest.available(scenario_picker.selected,dims):
        economy = Conquest.deploy(scenario_picker.selected,land,seed,_without())["economy"]
    var state := {Identity.STATE_FIELD:selected_factions,"economy":economy}
    var list: Array = []
    _cities = economy.get("sites",[]).filter(func(site): return site["kind"] == "city").size()
    for site in economy.get("sites",[]):
        list.append([site["pos"],Identity.color_for(state,Identity.seat_of(state,site,site["owner"])) if site["owner"] >= 0 else Color("#D5BE79")])
    _buildings = list
    return list

# Nation of every command in the chosen format.
func _nations() -> Array:
    return Identity.roster(selected_factions,Conquest.Commands.FORMATS[_format]["sides"],_nation_wishes.get(_format,[])).duplicate()

func _choose_nation(index: int, slot: int) -> void:
    var wishes: Array = _nations()
    wishes[_nation_commands[slot]] = str(Style.FACTIONS[index]["key"])
    _nation_wishes[_format] = wishes
    _changed(true)

func _show_nations() -> void:
    _nation_commands.clear()
    var data: Dictionary = Conquest.Commands.FORMATS.get(_format,{})
    var nations: Array = [] if _format.is_empty() else _nations()
    var met := [0,0]
    for command in range(nations.size()):
        var side: int = data["sides"][command]
        met[side] += 1
        if met[side] == 1:
            continue
        var field: OptionButton = nation_pickers[_nation_commands.size()]
        _nation_commands.append(command)
        (field.get_parent().get_child(0) as Label).text = "Rival %d" % command if data.get("free",false) else "Rival %d" % met[1] if side == 1 else ("Jugador 2" if command in data["human"] else ("Aliado" if data["sides"].count(0) == 2 else "Aliado %d" % (met[0]-1)))
        for i in range(field.item_count):
            var key: String = str(Style.FACTIONS[i]["key"])
            field.set_item_disabled(i,key in nations and key != nations[command])
        field.select(Identity.index_for(nations[command]))
    for i in range(nation_pickers.size()):
        nation_pickers[i].get_parent().visible = i < _nation_commands.size()

func _format_nations() -> String:
    var sides: Array = Conquest.Commands.FORMATS[_format]["sides"]
    var nations: Array = _nations()
    var groups: Array = [[],[]]
    var free: bool = Conquest.Commands.FORMATS[_format].get("free",false)
    for command in range(sides.size()):
        groups[int(command > 0) if free else sides[command]].append(Style.faction_info(Identity.index_for(nations[command]))["name"])
    return "Tu bando: %s\nRivales: %s" % [" + ".join(groups[0])," + ".join(groups[1])]

func _format_summary(base: String, dims: Vector2i) -> String:
    var homes: Array = Conquest.homes(_format)
    var own: Dictionary = Conquest.Layout.start_plan(dims,homes[0],homes[1])
    var rival: Dictionary = Conquest.Layout.start_plan(dims,homes[1],homes[0])
    var lines: PackedStringArray = base.split("\n")
    var bond: String = "los aliados comparten visión y victoria"
    if Conquest.Commands.FORMATS[_format].get("free",false):
        bond = "nadie tiene aliados y gana el último en pie"
    lines[-1] = "%s. Cada mando tiene su ciudad, su dinero y su turno; %s.\nEmpiezas con %d infantes y %d créditos; cada rival con %d y %d." % [
        "%s · cada puesto, una persona o la IA" % format_name(_format).get_slice(" · ",0) if _over_wifi else format_name(_format),bond,own["infantry"],own["credits"],rival["infantry"],rival["credits"]]
    return "\n".join(lines)

# Edwin (23-dic): really everything at random, any kind of map, except what
# the player keeps. Never submits an order or saves.
func _generate_map() -> void:
    scenario_picker.select(Scenarios.WORLD_SCENARIO_ID)
    if not size_lock.button_pressed:
        var sizes: Array = range(size_picker.item_count).filter(func(i): return _size_fits(_format,size_picker.get_item_id(i)))
        size_picker.select(sizes[randi()%sizes.size()])
    if not biome_lock.button_pressed:
        biome_picker.select(randi()%biome_picker.item_count)
    if not weather_lock.button_pressed:
        weather_picker.select(Weather.TYPES.find(Weather.pick(Weather.sky(Winter.from_index(biome_picker.selected)),randi())))
    var next := randi_range(Scenarios.MIN_SEED,Scenarios.MAX_SEED)
    if next == int(seed_picker.value):
        next = next%Scenarios.MAX_SEED+1
    seed_picker.value = next # Single value_changed refresh.
    map_scroll.scroll_vertical = 0

func _select_catalog_map(index: int) -> void:
    if index < 1 or index > Catalog.MAPS.size():
        return
    var entry: Dictionary = Catalog.MAPS[index-1]
    scenario_picker.select(Scenarios.RANDOM_SCENARIO_ID)
    _select_size(entry.size)
    biome_picker.select(entry.biome)
    seed_picker.set_value_no_signal(entry.seed)
    _changed(true)
    map_scroll.scroll_vertical = 0

# Over Wi-Fi the computer only plays the seats that nobody takes.
func plays_computer() -> bool:
    return not _over_wifi or not _format.is_empty()

func computer_level() -> String:
    return level_picker.level() if plays_computer() else Levels.USUAL

# In a free-for-all somebody is always ahead of somebody: no points there.
func rounds() -> int:
    return 0 if format_picker.selected == 1 else ROUNDS[rounds_picker.selected]

func options() -> Dictionary:
    var config := {
        "scenario":scenario_picker.get_selected_id(),
        "biome":biome_picker.get_selected_id(),
        "size":size_picker.get_selected_id(),
        "roster":roster_picker.get_selected_id(),
        "fog":fog_picker.get_selected_id(),
        "weather":weather_picker.get_selected_id(),
        "weather_cycle":weather_cycle_picker.get_selected_id(),
        "enemy_intel":enemy_intel_picker.get_selected_id(),
        "economy":1, # Every army recruits, so there is always production.
        "objective":objective_picker.get_selected_id(),
        "balance":balance_picker.get_selected_id(),
        "first":first_picker.get_selected_id(),
        "seed":int(seed_picker.value),
        "factions":selected_factions.duplicate(true)
    }
    if rounds() > 0:
        config.rounds = rounds()
    if computer_level() != "":
        config.level = computer_level()
    if objective_picker.selected == 1 and signal_picker.selected > 0:
        config.signal_target = SIGNAL_TARGETS[signal_picker.selected]
    if evolution_toggle.button_pressed:
        config.evolution=true
    if not _without().is_empty():
        config.without = _without()
    if not _format.is_empty():
        config.format = _format
        if _nation_wishes.get(_format,[]).size() > 0:
            config.nations = _nations()
    return config

func open_map_editor() -> void:
    if is_instance_valid(map_editor) or not is_visible_in_tree():
        return
    var editor := MapEditor.new()
    editor.from_skirmish = true
    mount_map_tool(editor)

# Also accepts the separately staged Workshop host without a network dependency.
func mount_map_tool(tool: Control) -> void:
    if is_instance_valid(map_editor) or not is_visible_in_tree() or tool.is_inside_tree():
        return
    map_editor = tool
    map_editor.back_requested.connect(close_map_editor)
    map_editor.offline_battle_ready.connect(func(state: Dictionary): custom_map_requested.emit(state))
    layout.hide()
    add_child(map_editor)

func close_map_editor() -> void:
    if is_instance_valid(map_editor):
        map_editor.hide()
        map_editor.queue_free()
        map_editor = null
    layout.show()

func _build_map_exchange(content: VBoxContainer) -> void:
    _section(content,"CÓDIGO DE MAPA")
    map_code_status = Label.new()
    map_code_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    map_code_status.custom_minimum_size.y = 48
    content.add_child(map_code_status)

    map_code_field = LineEdit.new()
    map_code_field.placeholder_text = "Escribe o pega un código TV1"
    map_code_field.custom_minimum_size.y = 48
    map_code_field.clear_button_enabled = true
    map_code_field.max_length = MapCode.MAX_INPUT + 1
    map_code_field.text_changed.connect(func(_text: String): _map_message(""))
    map_code_field.text_submitted.connect(_apply_map_code)
    content.add_child(map_code_field)
    var actions := HBoxContainer.new()
    content.add_child(actions)
    var clipboard := DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
    copy_map_button = _map_button(actions,"Copiar mapa" if clipboard else "Ver código",_copy_map)
    paste_map_button = _map_button(actions,"Pegar",_paste_map)
    paste_map_button.visible = clipboard
    apply_map_button = _map_button(actions,"Aplicar",func(): _apply_map_code(map_code_field.text))
    Chrome.emphasize(apply_map_button,"primary")

func _map_button(row: HBoxContainer, caption: String, action: Callable) -> Button:
    var button := Button.new()
    button.text = caption
    button.custom_minimum_size.y = 48
    button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    button.pressed.connect(action)
    Chrome.emphasize(button,"secondary")
    row.add_child(button)
    return button

func _map_message(message: String, error: bool = false) -> void:
    var color := Chrome.GOLD
    if message.is_empty():
        message = "Comparte el terreno, el tamaño y el bioma. Cada jugador elige sus reglas y facciones."
        color = Chrome.MUTED
    map_code_status.text = message
    map_code_status.add_theme_color_override("font_color",Color("#FFB3AA") if error else color)

func _copy_map() -> void:
    var code := MapCode.encode(scenario_picker.selected,_size_id(),
        biome_picker.selected,int(seed_picker.value))
    if code.is_empty():
        _map_message("No se pudo generar el código de este mapa.",true)
        return
    if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
        DisplayServer.clipboard_set(code)
        _map_message("Código copiado · " + code)
    else:
        _map_message("Código del mapa · " + code)

func _paste_map() -> void:
    # Read only on explicit request. Never display unrelated clipboard data.
    var value := DisplayServer.clipboard_get()
    if MapCode.decode(value).is_empty():
        _map_message("El portapapeles no contiene un código de mapa compatible.",true)
        return
    map_code_field.text = value.strip_edges().to_upper()
    _map_message("Pulsa Aplicar para ver el mapa.")

func _apply_map_code(code: String) -> void:
    var choices := MapCode.decode(code)
    if choices.is_empty():
        _map_message("Código inválido o incompatible. Comprueba el código y la versión del juego.",true)
        return
    scenario_picker.select(choices["scenario"])
    _select_size(choices["size"])
    biome_picker.select(choices["biome"])
    if choices.has("seed") and int(seed_picker.value) != choices["seed"]:
        seed_picker.value = choices["seed"] # value_changed refreshes the preview.
    else:
        _changed(true)
    map_code_field.release_focus()
    map_code_field.clear()
    _map_message("Mapa aplicado a la vista previa. Las reglas se conservan.")
    map_scroll.scroll_vertical = 0
