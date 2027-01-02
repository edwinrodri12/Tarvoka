extends PanelContainer
# Optional, spoiler-free animated introduction to the approved Meridian story.
# Presentation only: no checkpoint, battle, unlock or gameplay dependencies.
signal closed
signal playback_pause_changed(paused: bool)
signal replay_requested
# Where its last button leads.
var way_out:="VOLVER AL MAPA"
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
# What is behind the words: real views of the maps of the game, two for each
# page, that come slowly closer and melt into one another. Only the clock of the
# screen moves them, so a pause stops them too. Without them the plain backdrop
# remains. tools/art/prologue_views.gd keeps them compressed.
class Reel extends Control:
    const FADE := 1.5
    const CLOSER := 0.13
    # Where each view goes while it is seen, as a part of what it can move.
    const WAYS: Array[Vector2] = [Vector2(1,0.4),Vector2(-1,0.2),Vector2(0.6,-0.8),Vector2(-0.8,-0.4)]
    var count := 0
    var _now := -1
    var _before := -1
    var _along := 0.0
    var _fade := 1.0
    var _pictures := {} # Only the one that is seen and the one that leaves.

    static func path(index: int) -> String:
        return "res://assets/ui/story/prologue%d.res" % index

    # Halted, the clock could not finish a change of view: then it is a cut.
    func show_at(seconds: float, span: float, moving: bool) -> void:
        var index := clampi(int(seconds/span),0,count-1)
        if index != _now:
            _before = _now if moving else -1
            _now = index
            for old in _pictures.keys():
                if old != _now and old != _before:
                    _pictures.erase(old)
            if not _pictures.has(index) and ResourceLoader.exists(path(index)):
                _pictures[index] = load(path(index))
        _along = clampf(seconds-index*span,0.0,span)/span
        _fade = clampf(_along*span/FADE,0.0,1.0) if _before >= 0 else 1.0
        queue_redraw()

    func forget() -> void:
        _now = -1
        _before = -1
        _pictures.clear()

    func _draw() -> void:
        if _fade < 1.0:
            _view(_before,1.0+_along,1.0)
        _view(_now,_along,smoothstep(0.0,1.0,_fade))

    func _view(index: int, along: float, alpha: float) -> void:
        var picture: Texture2D = _pictures.get(index)
        if picture == null or size.x < 1.0 or size.y < 1.0:
            return
        var whole: Vector2 = picture.get_size()
        # Fills the screen whatever its shape, and never shows an edge.
        var part: Vector2 = size*minf(whole.x/size.x,whole.y/size.y)*(0.97-CLOSER*0.5*along)
        var room: Vector2 = (whole-part)*0.5
        var step: Vector2 = (room/1.5).min(whole*0.035)
        draw_texture_rect_region(picture,Rect2(Vector2.ZERO,size),Rect2(room+WAYS[index%WAYS.size()]*step*(along-0.5),part),Color(1,1,1,alpha))

const VIEWS_PER_PAGE: int=2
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
var _emblem_grid: GridContainer
var _reel: Reel
var _shade: TextureRect

func _ready() -> void:
    theme=Chrome.create_theme()
    mouse_filter=Control.MOUSE_FILTER_STOP
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_theme_stylebox_override("panel",StyleBoxEmpty.new())
    var background:=Backdrop.new()
    background.mode="command"
    background.mouse_filter=Control.MOUSE_FILTER_IGNORE
    add_child(background)
    _reel=Reel.new()
    _reel.name="VistasDelPrologo"
    _reel.count=PAGES.size()*VIEWS_PER_PAGE
    _reel.mouse_filter=Control.MOUSE_FILTER_IGNORE
    _reel.clip_contents=true
    add_child(_reel)
    _shade=TextureRect.new()
    _shade.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    _shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
    _shade.texture=_dusk()
    add_child(_shade)
    var frame:=MarginContainer.new()
    for side in ["left","right","top","bottom"]:
        frame.add_theme_constant_override("margin_"+side,16)
    add_child(frame)
    var column:=VBoxContainer.new()
    column.add_theme_constant_override("separation",8)
    frame.add_child(column)
    var header:=HBoxContainer.new()
    column.add_child(header)
    var mark:=Label.new()
    mark.text="TARVOKA · PRÓLOGO"
    mark.add_theme_color_override("font_color",Chrome.GOLD)
    mark.add_theme_font_size_override("font_size",15)
    mark.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    _shadowed(mark)
    header.add_child(mark)
    _skip=_button(header,"OMITIR",close)
    _skip.custom_minimum_size.x=110
    _skip.size_flags_horizontal=Control.SIZE_SHRINK_END
    _scroll=ScrollContainer.new()
    _scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
    _scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
    column.add_child(_scroll)
    _card=VBoxContainer.new()
    _card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    _card.size_flags_vertical=Control.SIZE_EXPAND_FILL
    _card.alignment=BoxContainer.ALIGNMENT_END
    _scroll.add_child(_card)
    _emblem_grid=GridContainer.new()
    _emblem_grid.add_theme_constant_override("h_separation",10)
    _emblem_grid.add_theme_constant_override("v_separation",6)
    _card.add_child(_emblem_grid)
    for i in range(Style.FACTIONS.size()):
        var crest:=TextureRect.new()
        crest.texture=Style.emblem_texture(i)
        crest.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
        crest.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
        crest.mouse_filter=Control.MOUSE_FILTER_IGNORE
        crest.tooltip_text=str(Style.FACTIONS[i]["name"])
        _emblem_grid.add_child(crest)
        _crests.append(crest)
    _page_label=Label.new()
    _page_label.add_theme_font_size_override("font_size",14)
    _page_label.add_theme_color_override("font_color",Chrome.TEXT)
    _shadowed(_page_label)
    _card.add_child(_page_label)
    _heading=Label.new()
    _heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    _heading.add_theme_color_override("font_color",Chrome.GOLD)
    _shadowed(_heading)
    _card.add_child(_heading)
    _copy=Label.new()
    _copy.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    _copy.add_theme_color_override("font_color",Chrome.TEXT)
    _shadowed(_copy)
    _card.add_child(_copy)
    _progress=ProgressBar.new()
    _progress.max_value=float(PAGES.size())*SECONDS_PER_PAGE
    _progress.show_percentage=false
    _progress.custom_minimum_size.y=5
    column.add_child(_progress)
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

# Dark under the words and the buttons; clear where the land is looked at.
static func _dusk() -> GradientTexture2D:
    var shades:=Gradient.new()
    shades.offsets=PackedFloat32Array([0.0,0.16,0.38,0.70,1.0])
    shades.colors=PackedColorArray([Color(0.02,0.05,0.08,0.72),Color(0.02,0.05,0.08,0.10),
        Color(0.02,0.05,0.08,0.12),Color(0.02,0.05,0.08,0.80),Color(0.02,0.05,0.08,0.96)])
    var picture:=GradientTexture2D.new()
    picture.gradient=shades
    picture.width=8
    picture.height=256
    picture.fill_to=Vector2(0,1)
    return picture

static func _shadowed(label: Label) -> void:
    label.add_theme_color_override("font_shadow_color",Color(0,0,0,0.75))
    label.add_theme_constant_override("shadow_offset_y",2)

func _reflow() -> void:
    if not is_instance_valid(_card):
        return
    var wide: bool=size.x>size.y*1.15
    var compact: bool=wide and size.y<=480.0
    _heading.add_theme_font_size_override("font_size",23 if compact else (34 if wide else 27))
    _copy.add_theme_font_size_override("font_size",16 if compact else (22 if wide else 19))
    _card.add_theme_constant_override("separation",4 if compact else 8)
    _emblem_grid.columns=8 if wide else 4
    for crest in _crests:
        crest.custom_minimum_size=Vector2.ONE*(38 if compact else (64 if wide else 58))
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
    _reel.forget()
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
    _reel.forget()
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
        _show_page(0,true)
        _playing=true
        replay_requested.emit()
    else:
        _playing=not _playing
        playback_pause_changed.emit(not _playing)
    _pause.text="PAUSAR" if _playing else "SEGUIR"

func _process(delta: float) -> void:
    if _application_suspended or not _playing or not is_visible_in_tree():
        return
    elapsed=minf(elapsed+delta,float(PAGES.size())*SECONDS_PER_PAGE)
    _progress.value=elapsed
    _reel.show_at(elapsed,SECONDS_PER_PAGE/VIEWS_PER_PAGE,true)
    var next: int=mini(int(elapsed/SECONDS_PER_PAGE),PAGES.size()-1)
    if next!=page:
        _show_page(next,true)
    if elapsed>=_progress.max_value:
        _playing=false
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
    _next.text=way_out if page==PAGES.size()-1 else "SIGUIENTE"
    _pause.text="PAUSAR" if _playing else "SEGUIR"
    _progress.value=elapsed
    _reel.show_at(elapsed,SECONDS_PER_PAGE/VIEWS_PER_PAGE,_playing)
    _scroll.scroll_vertical=0
    if _fade!=null and _fade.is_valid():
        _fade.kill()
    _card.modulate=Color(1,1,1,0.2) if animate else Color.WHITE
    if animate:
        _fade=create_tween()
        _fade.tween_property(_card,"modulate",Color.WHITE,0.35)
        if _application_suspended:
            _fade.pause()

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
