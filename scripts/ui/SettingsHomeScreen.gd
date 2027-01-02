extends PanelContainer
class_name TarvokaSettingsHomeScreen

const SafeMenuExtent = preload("res://scripts/ui/MenuSafeLayout.gd")

# A standalone, read-only-until-tapped settings dashboard for Home.
# All real changes use Main.gd's original saved preferences handlers.
# Sound sliders own a separate versioned audio config, never a battle rule or save.
signal close_requested
signal setting_requested(key: String)
# A graphics option changed (saved by GraphicsPreferences itself).
signal graphics_changed(key: String)

const Practice = preload("res://scripts/ui/OrderPractice.gd")
const GraphicsPrefs = preload("res://scripts/ui/GraphicsPreferences.gd")
const BattleViewMode = preload("res://scripts/ui/BattleViewMode.gd")
const Language = preload("res://scripts/lang/Language.gd")
const GRAPHICS_LABELS := {"shadows":["SOMBRAS","ACTIVADAS","DESACTIVADAS"],
    "native_resolution":["RESOLUCIÓN 3D","NATIVA","EQUILIBRADA"],
    "antialiasing":["SUAVIZADO DE BORDES","ACTIVADO","DESACTIVADO"],
    "weather_effects":["LLUVIA Y NIEVE ANIMADAS","ACTIVADAS","DESACTIVADAS"]}
var graphics_buttons: Dictionary = {}
var _graphics_saved := true
var practice: Practice
var academy := false # Opened from the menu as the Academy, without the other sections.
var tabs_row: HBoxContainer

const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Backdrop = preload("res://scripts/ui/GameUiBackdrop.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const SfxMixer = preload("res://scripts/audio/SfxMixerV1.gd")
const UnifiedPanel=preload("res://scripts/audio/AudioSettingsPanel.gd")
const Director=preload("res://scripts/audio/AudioDirector.gd")
var audio_panel: UnifiedPanel

const TAB_NAMES := ["PANTALLA","RENDIMIENTO","CONTROLES","INFORMACIÓN","SONIDO"]
const COMPACT_TAB_NAMES := ["PANTALLA","REND.","CONTROL","INFO","SONIDO"]
var sound_panel: VBoxContainer
var sound_levels: Dictionary={}
var sound_labels: Dictionary={}
var sound_save_notice: Label
var category_buttons: Array[Button] = []
var size_button: Button
var language_button: Button
var setting_buttons: Dictionary = {}
var category_index := 0
var compact_landscape := false
# Opened from a story mission: its own view option, and no skirmish-only rows.
var story := false
var content_rail: BoxContainer
var primary_panel: PanelContainer
var info_panel: PanelContainer
var primary: VBoxContainer
var controls_scroll: ScrollContainer
var secondary: VBoxContainer
var section_heading: Label
var section_caption: Label
var detail_heading: Label
var detail_copy: Label
var secondary_badges: Label
var footer_note: Label
var display_save_notice: Label
var _display_saved := true
var heading_title: Label
var back_button: Button
var _current: Dictionary = {
    "minimap_enabled": true, "battery_saver": false, "ai_detailed": false
}

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_STOP
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_theme_stylebox_override("panel",
        Chrome.box_style(Chrome.BACKGROUND,Chrome.EDGE_BRIGHT,10,10))
    var backdrop := Backdrop.new()
    backdrop.mode = "command"
    add_child(backdrop)
    var frame := VBoxContainer.new()
    frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
    frame.add_theme_constant_override("separation",8)
    add_child(frame)

    var masthead := HBoxContainer.new()
    masthead.custom_minimum_size.y = 52
    masthead.add_theme_constant_override("separation",10)
    frame.add_child(masthead)
    heading_title = Label.new()
    heading_title.text = "TARVOKA  /  AJUSTES"
    heading_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    heading_title.add_theme_font_size_override("font_size",25)
    heading_title.add_theme_color_override("font_color",Chrome.GOLD)
    masthead.add_child(heading_title)
    var emblem := TextureRect.new()
    emblem.texture = Style.emblem_texture(0)
    emblem.custom_minimum_size = Vector2(42,42)
    emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
    masthead.add_child(emblem)
    back_button = Button.new()
    back_button.text = "‹ VOLVER"
    back_button.custom_minimum_size = Vector2(124,48)
    back_button.pressed.connect(func(): close_requested.emit())
    Chrome.emphasize(back_button,"secondary")
    masthead.add_child(back_button)

    var tabs := HBoxContainer.new()
    tabs.name = "SeccionesAjustes"
    tabs_row = tabs
    tabs.add_theme_constant_override("separation",7)
    frame.add_child(tabs)
    for index in range(TAB_NAMES.size()):
        var action := Button.new()
        action.text = TAB_NAMES[index]
        action.tooltip_text = TAB_NAMES[index]
        action.custom_minimum_size.y = 46
        action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        action.pressed.connect(_change_category.bind(index))
        tabs.add_child(action)
        category_buttons.append(action)

    content_rail = BoxContainer.new()
    content_rail.name = "PanelesAjustesAdaptables"
    content_rail.add_theme_constant_override("separation",12)
    content_rail.size_flags_vertical = Control.SIZE_EXPAND_FILL
    content_rail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    frame.add_child(content_rail)

    primary_panel = PanelContainer.new()
    primary_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    primary_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
    primary_panel.size_flags_stretch_ratio = 1.06
    primary_panel.add_theme_stylebox_override("panel",
        Chrome.box_style(Color("#0E293B"),Chrome.EDGE,8,10))
    content_rail.add_child(primary_panel)
    controls_scroll = ScrollContainer.new()
    controls_scroll.follow_focus = true
    controls_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    controls_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    primary_panel.add_child(controls_scroll)
    primary = VBoxContainer.new()
    primary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    primary.add_theme_constant_override("separation",9)
    controls_scroll.add_child(primary)

    section_heading = _label(primary,"PANTALLA",20,Chrome.GOLD)
    section_caption = _label(primary,"Elige cómo visualizar la batalla.",13,Chrome.MUTED)
    var keys: Array[String] = ["full_screen","minimap_enabled","ranges","battery_saver","fps","ai_detailed"]
    for key in keys:
        var button := Button.new()
        button.name = "Ajuste_%s" % key
        button.custom_minimum_size.y = 54
        button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        button.alignment = HORIZONTAL_ALIGNMENT_LEFT
        button.pressed.connect(_press_setting.bind(key))
        Chrome.emphasize(button,"secondary")
        primary.add_child(button)
        setting_buttons[key] = button

    size_button = Button.new()
    size_button.name = "TamanoInterfaz"
    size_button.custom_minimum_size.y = 54
    size_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    size_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
    size_button.tooltip_text = "Agranda todos los textos y botones del juego."
    size_button.pressed.connect(_press_size)
    Chrome.emphasize(size_button,"secondary")
    primary.add_child(size_button)
    language_button = Button.new()
    language_button.name = "Idioma"
    language_button.custom_minimum_size.y = 54
    language_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    language_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
    # Understood whatever language is on: nothing of it is translated.
    language_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
    language_button.tooltip_text = "Español / English"
    language_button.pressed.connect(_press_language)
    Chrome.emphasize(language_button,"secondary")
    primary.add_child(language_button)

    # Individual graphics options, shown under the RENDIMIENTO preset.
    for key in GraphicsPrefs.FIELDS:
        var option := Button.new()
        option.name = "Grafico_%s" % key
        option.custom_minimum_size.y = 54
        option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        option.alignment = HORIZONTAL_ALIGNMENT_LEFT
        option.pressed.connect(_press_graphics.bind(key))
        Chrome.emphasize(option,"secondary")
        primary.add_child(option)
        graphics_buttons[key] = option
    for key in ["fps","ai_detailed"]:
        primary.move_child(setting_buttons[key],primary.get_child_count()-1)

    display_save_notice = _label(primary,"No se pudieron guardar los ajustes. Solo se aplicarán durante esta sesión.",15,Chrome.GOLD)
    display_save_notice.hide()
    sound_panel=VBoxContainer.new()
    sound_panel.add_theme_constant_override("separation",12)
    primary.add_child(sound_panel)
    for key in ["effects","ambience"]:
        var label: Label=_label(sound_panel,"",16,Chrome.TEXT)
        var slider:=HSlider.new()
        slider.name="Volumen_"+key
        slider.min_value=0
        slider.max_value=100
        slider.step=5
        slider.custom_minimum_size.y=46
        slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
        slider.set_value_no_signal(SfxMixer.level(key))
        sound_panel.add_child(slider)
        sound_levels[key]=slider
        sound_labels[key]=label
        slider.value_changed.connect(_sound_level_changed.bind(key))
    sound_save_notice=_label(sound_panel,"No se pudo guardar. Se conserva el volumen anterior. Intenta de nuevo.",13,Chrome.GOLD)
    sound_save_notice.hide()
    info_panel = PanelContainer.new()
    info_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    info_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
    info_panel.size_flags_stretch_ratio = 0.94
    info_panel.add_theme_stylebox_override("panel",
        Chrome.box_style(Color("#091C2A"),Chrome.EDGE_BRIGHT,8,10))
    content_rail.add_child(info_panel)
    var info_scroll := ScrollContainer.new()
    info_scroll.follow_focus = true
    info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    info_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    info_panel.add_child(info_scroll)
    secondary = VBoxContainer.new()
    secondary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    secondary.add_theme_constant_override("separation",8)
    info_scroll.add_child(secondary)
    detail_heading = _label(secondary,"CONFIGURACIÓN ACTIVA",18,Chrome.GOLD)
    detail_copy = _label(secondary,"",16,Chrome.TEXT)
    secondary_badges = _label(secondary,"",13,Chrome.MUTED)

    practice = Practice.new()
    secondary.add_child(practice)
    visibility_changed.connect(_sync_practice)
    controls_scroll.resized.connect(_fit_practice_board)
    var footer := HBoxContainer.new()
    footer.custom_minimum_size.y = 42
    footer.alignment = BoxContainer.ALIGNMENT_END
    footer.add_theme_constant_override("separation",8)
    frame.add_child(footer)
    footer_note = _label(footer,"LOS CAMBIOS SE GUARDAN AUTOMÁTICAMENTE",13,Chrome.MUTED)
    footer_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    var finish := Button.new()
    finish.text = "LISTO"
    finish.custom_minimum_size = Vector2(138,48)
    finish.pressed.connect(func(): close_requested.emit())
    Chrome.emphasize(finish,"primary")
    footer.add_child(finish)
    _change_category(0)
    get_viewport().size_changed.connect(_reflow)
    call_deferred("_reflow")
    hide()

func _label(parent: Node, value: String, font_size: int, tint: Color) -> Label:
    var label := Label.new()
    label.text = value
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    label.add_theme_font_size_override("font_size",font_size)
    label.add_theme_color_override("font_color",tint)
    parent.add_child(label)
    return label

func open_for(board: Control, minimap_preference: bool, initial_category: int = 0) -> void:
    sync_from(board,minimap_preference)
    if is_instance_valid(audio_panel):
        audio_panel.reload()
    _change_category(clampi(initial_category,0,TAB_NAMES.size()-1))
    show()
    _reflow()

func sync_from(board: Control, minimap_preference: bool) -> void:
    if board == null:
        return
    _current["battery_saver"] = bool(board.battery_saver)
    _current["ai_detailed"] = bool(board.ai_detailed)
    _current["minimap_enabled"] = minimap_preference
    _refresh()

# Detached fixtures and standalone SFX remain unchanged. Only the active
# scene director switches the existing fifth category to the unified panel.
func bind_audio(director: Director) -> void:
    if not is_instance_valid(director) or is_instance_valid(audio_panel) or primary==null:
        return
    audio_panel=UnifiedPanel.new()
    audio_panel.bind_audio(director)
    primary.add_child(audio_panel)
    sound_panel.hide()
    for slider in sound_levels.values():
        slider.editable=false
    _refresh()
    _reflow()

func _sound_level_changed(value: float,key: String) -> void:
    if is_instance_valid(audio_panel):
        return
    var saved: bool=SfxMixer.set_level(key,int(value))
    sound_save_notice.visible=not saved
    _refresh()

func show_display_save_result(saved: bool) -> void:
    _display_saved = saved
    _refresh()

func _press_setting(key: String) -> void:
    if not setting_buttons.has(key):
        return
    setting_requested.emit(key)
    # Host Main.gd applies the real persisted preference and calls sync_from.

# Saves itself and takes effect at once, here and in every other screen.
func _press_size() -> void:
    _display_saved = BattleViewMode.set_interface_size((BattleViewMode.interface_size()+1)%BattleViewMode.SIZES.size())
    BattleViewMode.apply_interface_size(get_window())
    _refresh()

func _press_language() -> void:
    _display_saved = Language.choose(Language.CHOICES[(Language.CHOICES.find(Language.choice())+1)%Language.CHOICES.size()])
    _refresh()

func _press_graphics(key: String) -> void:
    if not key in GraphicsPrefs.FIELDS:
        return
    _graphics_saved = GraphicsPrefs.set_enabled(key,not GraphicsPrefs.enabled(key))
    graphics_changed.emit(key)
    _refresh()

func _sync_practice() -> void:
    if not is_instance_valid(practice):
        return
    if category_index == 2 and is_visible_in_tree():
        practice.start(primary,bool(_current["battery_saver"]))
        call_deferred("_fit_practice_board")
    else:
        practice.stop()

# Fit the small training map inside the actual allocated scroll viewport.
# Keep gesture input on the board; avoid requiring a vertical scroll just
# to reach its bottom rows on compact landscape displays.
func _fit_practice_board() -> void:
    if not is_instance_valid(practice) or not is_instance_valid(practice.board) or not is_instance_valid(controls_scroll):
        return
    var available: float = controls_scroll.size.y - 4.0
    if section_heading.visible:
        available -= section_heading.size.y + 9.0
    if section_caption.visible:
        available -= section_caption.size.y + 9.0
    if controls_scroll.size.y <= 0.0:
        return
    var target: float = floorf(clampf(available,96.0,1200.0 if practice.board.use_native_3d else 384.0))
    if not is_equal_approx(practice.board.custom_minimum_size.y,target):
        practice.board.custom_minimum_size.y = target

func _change_category(index: int) -> void:
    if index < 0 or index >= TAB_NAMES.size():
        return
    if index==4 and category_index!=4 and is_instance_valid(audio_panel):
        audio_panel.reload()
    if category_index != index:
        for body in [primary,secondary]:
            var scroll := body.get_parent() as ScrollContainer
            scroll.scroll_vertical = 0
    category_index = index
    for i in range(category_buttons.size()):
        Chrome.emphasize(category_buttons[i],"primary" if i == index else "secondary")
        # The theme helper sets its own font size; preserve compact sizing
        # on every category switch rather than only after a viewport resize.
        category_buttons[i].add_theme_font_size_override("font_size",12 if BattleViewMode.small_letters(compact_landscape) else 16)
    _refresh()

func _refresh() -> void:
    if section_heading == null or setting_buttons.is_empty():
        return
    var titles := ["VISUALIZACIÓN TÁCTICA","RENDIMIENTO","CONTROLES","ACERCA DEL JUEGO","EFECTOS DE SONIDO"]
    var subtitles := [
        "Elige cómo se muestra el mapa y qué se dibuja sobre él.",
        "Reduce el consumo sin modificar turnos ni reglas.",
        "Academia táctica · Ocho lecciones prácticas sin alterar tus partidas.",
        "La Red de Meridian · 50 capítulos en cinco actos.",
        "Ajusta los efectos tácticos y ambientales por separado."
    ]
    section_heading.text = titles[category_index]
    section_caption.text = subtitles[category_index]
    var display: bool = category_index == 0
    var power: bool = category_index == 1
    setting_buttons["full_screen"].visible = display
    size_button.visible = display
    language_button.visible = display
    language_button.text = "IDIOMA / LANGUAGE   ·   %s" % Language.NAMES[Language.choice()]
    size_button.text = "TEXTOS Y BOTONES   ·   %s" % BattleViewMode.SIZE_NAMES[BattleViewMode.interface_size()]
    setting_buttons["minimap_enabled"].visible = display and not story
    setting_buttons["ranges"].visible = display and not story
    setting_buttons["battery_saver"].visible = power
    setting_buttons["fps"].visible = power and not story
    setting_buttons["ai_detailed"].visible = power and not story
    for key in graphics_buttons:
        graphics_buttons[key].visible = power
        var names: Array = GRAPHICS_LABELS[key]
        graphics_buttons[key].text = "%s   ·   %s" % [names[0],names[1] if GraphicsPrefs.enabled(key) else names[2]]
    var combined: bool=is_instance_valid(audio_panel)
    sound_panel.visible=category_index==4 and not combined
    if combined:
        audio_panel.visible=category_index==4
        if category_index==4:
            section_heading.text="MEZCLA DE AUDIO"
            section_caption.text="General, música, efectos y ambiente."
    display_save_notice.visible = (display or power) and not (_display_saved and (_graphics_saved or not power))
    section_heading.visible = category_index != 2
    section_caption.visible = category_index == 3 or not compact_landscape and category_index != 2
    if display_save_notice.visible or (sound_panel.visible and sound_save_notice.visible):
        footer_note.text = "NO SE PUDIERON GUARDAR LOS CAMBIOS"
    elif category_index == 2:
        footer_note.text = "LA PRÁCTICA SE REINICIA AL SALIR"
    elif category_index == 3:
        footer_note.text = "Consulta los créditos para ver las licencias."
    else:
        footer_note.text = "LOS CAMBIOS SE GUARDAN AUTOMÁTICAMENTE"
    for key in sound_levels:
        sound_levels[key].set_value_no_signal(SfxMixer.level(key))
        sound_labels[key].text=("%s · %d%%" % ["EFECTOS" if key=="effects" else "AMBIENTE",SfxMixer.level(key)])
    setting_buttons["ai_detailed"].text = "TURNO ENEMIGO   ·   %s" % ("DETALLADO" if bool(_current["ai_detailed"]) else "RÁPIDO")
    setting_buttons["ranges"].text = "ALCANCES EN EL MAPA   ·   %s" % (
        "VISIBLES" if BattleViewMode.ranges() else "OCULTOS")
    setting_buttons["fps"].text = "MEDIDOR DE FPS   ·   %s" % (
        "ACTIVADO" if BattleViewMode.fps() else "DESACTIVADO")
    setting_buttons["full_screen"].text = "BATALLA   ·   %s" % (
        "PANTALLA COMPLETA" if BattleViewMode.full_screen() else "CON PANELES")
    if story:
        setting_buttons["full_screen"].text = "MISIÓN   ·   %s" % (
            "PANTALLA COMPLETA" if BattleViewMode.story_full_screen() else "VISTA INCLINADA")
    setting_buttons["minimap_enabled"].text = "MINIMAPA   ·   %s" % (
        "ACTIVADO" if bool(_current["minimap_enabled"]) else "DESACTIVADO")
    setting_buttons["battery_saver"].text = "GRÁFICOS   ·   %s" % (
        "RENDIMIENTO" if bool(_current["battery_saver"]) else "CALIDAD ALTA")
    setting_buttons["battery_saver"].tooltip_text = "Cambiar entre máxima calidad gráfica y ahorro de batería"
    practice.visible = category_index == 2
    var alone: bool = academy and category_index == 2
    tabs_row.visible = not alone
    heading_title.text = "TARVOKA  /  ACADEMIA" if alone else "TARVOKA  /  AJUSTES"
    primary_panel.size_flags_stretch_ratio = 1.9 if category_index == 2 else 1.06
    detail_heading.visible = category_index != 2
    secondary_badges.visible = category_index != 2 and not compact_landscape
    detail_copy.visible = category_index != 2
    _sync_practice()
    if category_index == 0:
        detail_heading.text = "RESUMEN DE PANTALLA"
        detail_copy.text = ("Batalla %s\nMinimapa %s\nAlcances %s\n\n"
            + "La pantalla completa extiende el mapa de borde a borde; el minimapa aparece al acercarlo. Los alcances marcan dónde puede moverse y atacar la unidad elegida.\n\n"
            + "Los cambios de apariencia no cambian los resultados de la batalla.") % [
            "a pantalla completa" if BattleViewMode.full_screen() else "con paneles",
            "visible" if bool(_current["minimap_enabled"]) else "oculto",
            "visibles" if BattleViewMode.ranges() else "ocultos"]
        if story:
            detail_copy.text = "La pantalla completa extiende el mapa de borde a borde. La vista inclinada lo muestra entero desde una esquina.\n\nLos cambios de apariencia no cambian los resultados de la misión."
        secondary_badges.text = "Estos ajustes valen para todas tus partidas"
    elif category_index == 1:
        detail_heading.text = "RENDIMIENTO ANDROID"
        detail_copy.text = ("CALIDAD ALTA (predeterminada en Android): mayor resolución y modelos tácticos completos.\n\n"
            + "RENDIMIENTO: reduce resolución, detalle distante y ambiente sin sustituir unidades por fichas. Las órdenes conservan sus efectos.\n\n"
            + "Perfil actual: %s.") % (
            "RENDIMIENTO" if bool(_current["battery_saver"]) else "CALIDAD ALTA")
        detail_copy.text += ("\n\nOpciones individuales:\n· Sombras: el efecto más costoso en Android.\n· Resolución 3D equilibrada: menos píxeles que la nativa.\n· Suavizado de bordes y lluvia/nieve animadas."
            + ("\nEl perfil RENDIMIENTO las desactiva todas." if bool(_current["battery_saver"]) else ""))
        detail_copy.text += "\n\nTurno enemigo %s Las decisiones son idénticas." % ("detallado: orden a orden, con todas las animaciones." if bool(_current["ai_detailed"]) else "rápido: lo ves seguido, en unos segundos; toca el mapa para adelantarlo.")
        secondary_badges.text = "No altera inteligencia artificial, economía ni turnos"
    elif category_index == 2:
        detail_heading.text = "ACADEMIA TÁCTICA"
        detail_copy.text = ""
    elif category_index==4:
        detail_heading.text="MEZCLA DE AUDIO"
        detail_copy.text="Efectos: unidades, disparos, impactos y acciones. Ambiente: lluvia, nieve y truenos.\n\n0% silencia el grupo correspondiente."
        secondary_badges.text="Preferencias independientes de las partidas y de la música."
        if combined:
            detail_copy.text="Cuatro niveles independientes. General controla toda la mezcla. Los cambios se oyen y se guardan al soltar el control."
            secondary_badges.text="Un perfil de sonido · sin cambios en las partidas."
    else:
        section_caption.text = ("La Red de Meridian · 50 capítulos en cinco actos.\n\n"
            + "En Historia, elige un acto para consultar sus misiones. El prólogo presenta a las ocho naciones. Cada misión guarda su avance por separado.\n\n"
            + "En Escaramuza puedes compartir el terreno con un código de mapa. El otro jugador elige sus reglas y facciones.")
        detail_heading.text = "TARVOKA %s" % ProjectSettings.get_setting("application/config/version","")
        detail_copy.text = ("Juego original de estrategia militar por turnos.\n"
            + "Campaña La Red de Meridian: 50 capítulos.\n"
            + "Online: partidas entre varios teléfonos por Wi-Fi, sin cuentas ni conexión a internet.")
        secondary_badges.text = "El juego no recoge datos personales."
    # Never present inactive categories as editable toggles.

func _reflow() -> void:
    reflow_for_size(SafeMenuExtent.extent(self))

func reflow_for_size(viewport: Vector2) -> void:
    if content_rail == null:
        return
    var portrait: bool = viewport.y > viewport.x*1.12
    compact_landscape = not portrait and viewport.y <= 560.0
    var tiny: bool = BattleViewMode.small_letters(compact_landscape)
    content_rail.vertical = portrait
    heading_title.add_theme_font_size_override(
        "font_size",18 if tiny else 25)
    back_button.custom_minimum_size = (
        Vector2(90,44) if compact_landscape else Vector2(124,48))
    for i in range(category_buttons.size()):
        category_buttons[i].text = COMPACT_TAB_NAMES[i] if viewport.x<720.0 else TAB_NAMES[i]
        category_buttons[i].custom_minimum_size.y = (
            44 if compact_landscape else 46)
        category_buttons[i].add_theme_font_size_override(
            "font_size",12 if tiny else 16)
    for key in graphics_buttons:
        graphics_buttons[key].custom_minimum_size.y = (
            44 if compact_landscape else 54)
        graphics_buttons[key].add_theme_font_size_override(
            "font_size",12 if tiny else 16)
    size_button.custom_minimum_size.y = 44 if compact_landscape else 54
    language_button.custom_minimum_size.y = size_button.custom_minimum_size.y
    size_button.add_theme_font_size_override("font_size",12 if tiny else 16)
    language_button.add_theme_font_size_override("font_size",12 if tiny else 16)
    for key in setting_buttons:
        setting_buttons[key].custom_minimum_size.y = (
            44 if compact_landscape else 54)
        setting_buttons[key].add_theme_font_size_override(
            "font_size",12 if tiny else 16)
    section_heading.add_theme_font_size_override(
        "font_size",16 if tiny else 20)
    detail_heading.add_theme_font_size_override(
        "font_size",14 if tiny else 18)
    detail_copy.add_theme_font_size_override(
        "font_size",12 if tiny else 16)
    section_heading.visible = category_index != 2
    section_caption.visible = category_index == 3 or not compact_landscape and category_index != 2
    secondary_badges.visible = category_index != 2 and not compact_landscape
    footer_note.visible = not compact_landscape
    call_deferred("_fit_practice_board")
