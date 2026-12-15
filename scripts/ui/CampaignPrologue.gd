extends PanelContainer
# Optional, spoiler-free animated introduction to the approved Meridian story.
# Presentation only: no checkpoint, battle, unlock or gameplay dependencies.
signal closed
signal playback_pause_changed(paused: bool)
signal replay_requested
const Chrome=preload("res://scripts/ui/GameUiTheme.gd")
const Style=preload("res://scripts/ui/VisualStyle.gd")
const Backdrop=preload("res://scripts/ui/GameUiBackdrop.gd")
const SECONDS_PER_PAGE: float=19.75
const PAGES: Array[Dictionary]=[
    {"title":"UNA RED. OCHO NACIONES.","text":"Durante treinta y dos años, Meridian ha conectado territorios que antes vivían separados. Puentes, ferrocarriles, presas y puertos sostienen una paz compartida.","factions":[0,1,2,3,4,5,6,7]},
    {"title":"EL EQUILIBRIO DE MERIDIAN","text":"Cada nación protege algo distinto: su población, sus recursos, su energía, sus rutas o sus comunicaciones. Ninguna puede conservarlo todo por sí sola.","factions":[2,3,4,5,6,7]},
    {"title":"CORREDOR DE ARVEN","text":"Alianza Norte y Pacto Escarlata preparan un ejercicio conjunto. Las órdenes son claras: comprobar las comunicaciones y asegurar las balizas. La munición es de simulación.","factions":[0,1]},
    {"title":"ANTES DEL PRIMER DISPARO","text":"La red sigue en pie. Ocho banderas dependen de ella. Hoy comienza una historia en la que proteger una posición será más sencillo que encontrar una paz duradera.","factions":[0,1,2,3,4,5,6,7]}
]
var page: int=0
var elapsed: float=0.0
var _playing: bool=false
var _application_suspended: bool=false
var _heading: Label
var _copy: Label
var _page_label: Label
var _progress: ProgressBar
var _previous: Button
var _next: Button
var _pause: Button
var _skip: Button
var _crests: Array[TextureRect]=[]
var _card: VBoxContainer
var _fade: Tween
var _scroll: ScrollContainer
var _body: BoxContainer
var _emblem_grid: GridContainer

func _ready() -> void:
    theme=Chrome.create_theme()
    mouse_filter=Control.MOUSE_FILTER_STOP
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_theme_stylebox_override("panel",Chrome.box_style(Chrome.BACKGROUND,Chrome.EDGE_BRIGHT,0,12))
    var background:=Backdrop.new()
    background.mode="command"
    background.mouse_filter=Control.MOUSE_FILTER_IGNORE
    add_child(background)
    var column:=VBoxContainer.new()
    column.add_theme_constant_override("separation",10)
    add_child(column)
    var header:=HBoxContainer.new()
    column.add_child(header)
    var mark:=Label.new()
    mark.text="TARVOKA · PRÓLOGO"
    mark.add_theme_color_override("font_color",Chrome.GOLD)
    mark.add_theme_font_size_override("font_size",14)
    mark.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    header.add_child(mark)
    _skip=_button(header,"OMITIR",close)
    _skip.custom_minimum_size.x=100
    _skip.size_flags_horizontal=Control.SIZE_SHRINK_END
    _page_label=Label.new()
    _page_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
    _page_label.add_theme_color_override("font_color",Chrome.MUTED)
    column.add_child(_page_label)
    _progress=ProgressBar.new()
    _progress.max_value=float(PAGES.size())*SECONDS_PER_PAGE
    _progress.show_percentage=false
    _progress.custom_minimum_size.y=7
    column.add_child(_progress)
    var panel:=PanelContainer.new()
    panel.size_flags_vertical=Control.SIZE_EXPAND_FILL
    panel.add_theme_stylebox_override("panel",Chrome.box_style(Color("#0C202FEB"),Chrome.EDGE,8,14))
    column.add_child(panel)
    _scroll=ScrollContainer.new()
    _scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
    _scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
    panel.add_child(_scroll)
    _card=VBoxContainer.new()
    _card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    _card.add_theme_constant_override("separation",15)
    _scroll.add_child(_card)
    _heading=Label.new()
    _heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
    _heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    _heading.add_theme_font_size_override("font_size",25)
    _heading.add_theme_color_override("font_color",Chrome.GOLD)
    _card.add_child(_heading)
    _body=BoxContainer.new()
    _body.vertical=true
    _body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    _body.add_theme_constant_override("separation",16)
    _card.add_child(_body)
    var emblem_grid:=GridContainer.new()
    _emblem_grid=emblem_grid
    emblem_grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    emblem_grid.columns=4
    emblem_grid.add_theme_constant_override("h_separation",6)
    emblem_grid.add_theme_constant_override("v_separation",6)
    _body.add_child(emblem_grid)
    for i in range(Style.FACTIONS.size()):
        var crest:=TextureRect.new()
        crest.texture=Style.emblem_texture(i)
        crest.custom_minimum_size=Vector2(40,72)
        crest.size_flags_horizontal=Control.SIZE_EXPAND_FILL
        crest.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
        crest.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
        crest.mouse_filter=Control.MOUSE_FILTER_IGNORE
        crest.tooltip_text=str(Style.FACTIONS[i]["name"])
        emblem_grid.add_child(crest)
        _crests.append(crest)
    _copy=Label.new()
    _copy.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    _copy.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
    _copy.add_theme_font_size_override("font_size",18)
    _copy.add_theme_color_override("font_color",Chrome.TEXT)
    _copy.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    _copy.size_flags_stretch_ratio=1.2
    _copy.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
    _body.add_child(_copy)
    _body.move_child(_copy,0)
    var actions:=HBoxContainer.new()
    actions.add_theme_constant_override("separation",6)
    column.add_child(actions)
    _previous=_button(actions,"ANTERIOR",previous_page)
    _pause=_button(actions,"PAUSAR",toggle_playback)
    _next=_button(actions,"SIGUIENTE",next_page)
    Chrome.emphasize(_next,"primary")
    resized.connect(_reflow)
    call_deferred("_reflow")
    hide()
    set_process(false)

func _reflow() -> void:
    if not is_instance_valid(_body):
        return
    var wide: bool=size.x>size.y*1.15
    var compact: bool=wide and size.y<=480.0
    _body.vertical=not wide
    _heading.add_theme_font_size_override("font_size",21 if compact else 29)
    _copy.add_theme_font_size_override("font_size",16 if compact else (22 if wide else 18))
    _copy.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT if wide else HORIZONTAL_ALIGNMENT_CENTER
    _card.add_theme_constant_override("separation",8 if compact else 15)
    _body.add_theme_constant_override("separation",12 if compact else 22)
    _emblem_grid.columns=4
    for crest in _crests:
        crest.custom_minimum_size=Vector2(38,42 if compact else (100 if wide else 72))

func _button(parent: Node,label: String,callback: Callable) -> Button:
    var button:=Button.new()
    button.text=label
    button.custom_minimum_size.y=48
    button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    button.pressed.connect(callback)
    parent.add_child(button)
    return button

func open() -> void:
    elapsed=0.0
    _playing=true
    show()
    _reflow()
    _show_page(0,false)
    set_process(true)
    _next.grab_focus()

func close() -> void:
    if not visible:
        return
    _playing=false
    set_process(false)
    if _fade!=null and _fade.is_valid():
        _fade.kill()
    _fade=null
    hide()
    closed.emit()

func next_page() -> void:
    if page>=PAGES.size()-1:
        close()
    else:
        elapsed=float(page+1)*SECONDS_PER_PAGE
        _show_page(page+1,true)

func previous_page() -> void:
    if page>0:
        elapsed=float(page-1)*SECONDS_PER_PAGE
        _show_page(page-1,true)

func toggle_playback() -> void:
    if elapsed>=float(PAGES.size())*SECONDS_PER_PAGE:
        elapsed=0.0
        _playing=true
        _show_page(0,true)
        replay_requested.emit()
    else:
        _playing=not _playing
        playback_pause_changed.emit(not _playing)
    if not _playing:
        _finish_fade()
    _pause.text="PAUSAR" if _playing else "SEGUIR"

func _process(delta: float) -> void:
    if _application_suspended or not _playing or not is_visible_in_tree():
        return
    elapsed=minf(elapsed+delta,float(PAGES.size())*SECONDS_PER_PAGE)
    _progress.value=elapsed
    var next: int=mini(int(elapsed/SECONDS_PER_PAGE),PAGES.size()-1)
    if next!=page:
        _show_page(next,true)
    if elapsed>=_progress.max_value:
        _playing=false
        _finish_fade()
        _pause.text="REPETIR"

func _show_page(index: int,animate: bool) -> void:
    page=clampi(index,0,PAGES.size()-1)
    var content: Dictionary=PAGES[page]
    _heading.text=str(content["title"])
    _copy.text=str(content["text"])
    _page_label.text="LA RED DE MERIDIAN   /   %02d de %02d" % [page+1,PAGES.size()]
    for i in range(_crests.size()):
        _crests[i].visible=i in content["factions"]
    _previous.disabled=page==0
    _next.text="VOLVER AL MAPA" if page==PAGES.size()-1 else "SIGUIENTE"
    _pause.text="PAUSAR" if _playing else "SEGUIR"
    _progress.value=elapsed
    _scroll.scroll_vertical=0
    if _fade!=null and _fade.is_valid():
        _fade.kill()
    var transition: bool = animate and _playing and not _application_suspended
    _card.modulate=Color(1,1,1,0.2) if transition else Color.WHITE
    if transition:
        _fade=create_tween()
        _fade.tween_property(_card,"modulate",Color.WHITE,0.35)
        if _application_suspended:
            _fade.pause()

func _finish_fade() -> void:
    if _fade!=null and _fade.is_valid():
        _fade.kill()
    _fade=null
    if is_instance_valid(_card):
        _card.modulate=Color.WHITE

# The visual clock must obey the same OS lifecycle as the audio director.
# Do not overwrite the user's separate manual pause choice.
func _notification(what: int) -> void:
    if what==NOTIFICATION_APPLICATION_PAUSED:
        _application_suspended=true
        if _fade!=null and _fade.is_valid():
            _fade.pause()
    elif what==NOTIFICATION_APPLICATION_RESUMED:
        _application_suspended=false
        if _fade!=null and _fade.is_valid() and is_visible_in_tree():
            _fade.play()

func _exit_tree() -> void:
    if _fade!=null and _fade.is_valid():
        _fade.kill()
    _fade=null
