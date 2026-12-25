extends Control
# Offline authored-map editor. The host owns navigation and the shared library.
signal back_requested
signal offline_battle_ready(state: Dictionary)
const Victory = preload("res://scripts/community/CommunityMapVictory.gd")
const Maps = preload("res://scripts/community/CommunityMapV1.gd")
const Editor = preload("res://scripts/community/CommunityMapEditorV1.gd")
const Library = preload("res://scripts/community/CommunityMapDraftStoreV1.gd")
const Canvas = preload("res://scripts/community/CommunityMapCanvasV1.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const SIZES := [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]
const TERRAINS := ["plain","forest","road","mountain","water"]
static var ROLE_OPTIONS: Array = Roles.ORDER + Roles.Arsenal.ORDER
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
var from_skirmish := false
var play_button: Button
var _victory_warning := ""
var _editor = Editor.new()
var _library = Library.new()
var _canvas
var _title: LineEdit
var _size_choice: OptionButton
var _mode: OptionButton
var _terrain: OptionButton
var _seat: OptionButton
var _role: OptionButton
var _drafts: OptionButton
var _open_draft: Button
var _fog: CheckButton
var _starter: OptionButton
var _status: Label
var _confirm: ConfirmationDialog
var _pending := ""
var _last_saved := ""
var _initial_document: Dictionary={}
var _revision_stored := false

func bind_library(library: Variant, draft_id: String = "") -> bool:
    if is_inside_tree() or not library is Library:
        return false
    var selected: Dictionary={}
    if not draft_id.is_empty():
        selected=library.load_document(draft_id)
        if selected.is_empty():
            return false
    _library=library
    _initial_document = selected
    _revision_stored = not selected.is_empty()
    return true

func _ready() -> void:
    var root := VBoxContainer.new()
    root.add_theme_constant_override("separation",8)
    add_child(root)
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var heading := Label.new()
    heading.text = "EDITOR DE MAPAS" if from_skirmish else "Workshop · Editor local"
    heading.add_theme_color_override("font_color",Color("f1d58c"))
    heading.clip_text = true
    heading.add_theme_font_size_override("font_size",24)
    var header := HBoxContainer.new()
    root.add_child(header)
    heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    header.add_child(heading)
    var back := _button(header,"Volver" if from_skirmish else "Volver al Workshop",request_back)
    header.move_child(back,0)
    _button(header,"Deshacer",func(): _edit_result(_editor.undo()))
    _button(header,"Rehacer",func(): _edit_result(_editor.redo()))
    play_button = _button(header,"Jugar mapa local",_play_local)
    Chrome.emphasize(play_button,"success")
    var body := HBoxContainer.new()
    body.size_flags_vertical = Control.SIZE_EXPAND_FILL
    root.add_child(body)
    _canvas = Canvas.new()
    _canvas.custom_minimum_size = Vector2(300,180)
    _canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
    body.add_child(_canvas)
    _canvas.cell_tapped.connect(_tap)
    var scroll := ScrollContainer.new()
    scroll.custom_minimum_size = Vector2(300,0)
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    scroll.follow_focus = true
    body.add_child(scroll)
    var panel := VBoxContainer.new()
    panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    scroll.add_child(panel)
    panel.add_theme_constant_override("separation",6)
    _section(panel,"HERRAMIENTAS")
    _mode = _options(panel,["Pintar terreno","Colocar unidad","Retirar unidad"])
    _terrain = _options(panel,["Pradera","Bosque","Carretera","Montaña","Agua"])
    _seat = _options(panel,["Jugador 1","Jugador 2"])
    _role = OptionButton.new()
    _role.custom_minimum_size.y = 48
    _role.fit_to_longest_item = false
    _role.clip_text = true
    _role.get_popup().max_size = Vector2i(520,340)
    for i in range(ROLE_OPTIONS.size()):
        if Roles.valid(ROLE_OPTIONS[i]):
            _role.add_item(Roles.symbol(ROLE_OPTIONS[i])+" · "+Roles.label(ROLE_OPTIONS[i]),i)
    panel.add_child(_role)
    _mode.item_selected.connect(_show_tool)
    _show_tool(0)
    _section(panel,"MAPA LOCAL")
    _title = LineEdit.new()
    _title.custom_minimum_size.y = 48
    _title.max_length = 80
    _title.placeholder_text = "Nombre del mapa"
    panel.add_child(_title)
    _title.text_submitted.connect(_rename)
    _title.focus_exited.connect(_commit_title)
    _starter=_options(panel,["Inicia jugador 1","Inicia jugador 2"])
    _fog = CheckButton.new()
    _fog.custom_minimum_size.y = 48
    _fog.text = "Niebla de guerra"
    _fog.toggled.connect(func(value: bool): _edit_result(_editor.set_fog(value)))
    panel.add_child(_fog)
    Chrome.emphasize(_button(panel,"Guardar revisión local",_save),"primary")
    _button(panel,"Validar batalla",_preview)
    _section(panel,"MIS REVISIONES")
    _drafts = _options(panel,[])
    _drafts.fit_to_longest_item = false
    _drafts.clip_text = true
    _open_draft = _button(panel,"Abrir mapa guardado",func(): _ask("load"))
    _section(panel,"NUEVO MAPA")
    _size_choice = _options(panel,["10 × 8","24 × 18","40 × 30"])
    _button(panel,"Nuevo mapa",func(): _ask("new"))
    _status = Label.new()
    _status.add_theme_color_override("font_color",Color("a9d8e5"))
    _status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    var footer := HBoxContainer.new()
    root.add_child(footer)
    _status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    footer.add_child(_status)
    _button(footer,"−",func(): _canvas.set_zoom(_canvas.zoom-0.5)).custom_minimum_size.x = 54
    _button(footer,"Ajustar",func(): _canvas.set_zoom(1.0))
    _button(footer,"+",func(): _canvas.set_zoom(_canvas.zoom+0.5)).custom_minimum_size.x = 54
    _confirm = ConfirmationDialog.new()
    _confirm.ok_button_text = "Descartar"
    _confirm.cancel_button_text = "Seguir editando"
    _confirm.title = "Cambiar de mapa"
    Chrome.style_confirmation(_confirm,"Descartar cambios","Seguir editando","danger")
    _confirm.dialog_text = "Se perderán los cambios no guardados. ¿Continuar?"
    add_child(_confirm)
    _confirm.confirmed.connect(_perform_pending)
    _confirm.canceled.connect(func(): _pending="")
    var initial: Dictionary=Maps.blank(SIZES[0]) if _initial_document.is_empty() else _initial_document
    _editor.load_document(Maps.encode(initial))
    _last_saved=_editor.export_document()
    _size_choice.select(SIZES.find(Vector2i(initial["terrain"][0].size(),initial["terrain"].size())))
    _refresh()
    _refresh_drafts()
    _status.text = "Toca para editar. Amplía y arrastra para desplazarte."

func _section(parent: Control, caption: String) -> void:
    var label := Label.new()
    label.text = caption
    label.add_theme_color_override("font_color",Color("f1d58c"))
    parent.add_child(label)

func _show_tool(mode: int) -> void:
    _terrain.visible = mode == 0
    _seat.visible = mode != 0
    _role.visible = mode == 1

func request_back() -> void:
    if _confirm.visible:
        _confirm.hide()
        _pending = ""
    else:
        _ask("back")

func _options(parent: Control, labels: Array) -> OptionButton:
    var menu := OptionButton.new()
    menu.custom_minimum_size.y = 48
    for label in labels:
        menu.add_item(label)
    parent.add_child(menu)
    return menu

func _button(parent: Control, label: String, action: Callable) -> Button:
    var button := Button.new()
    button.text = label
    button.custom_minimum_size.y = 48
    button.pressed.connect(action)
    parent.add_child(button)
    return button

func _refresh() -> void:
    _victory_warning = ""
    var data: Dictionary = _editor.document()
    _canvas.show_map(data)
    _title.text = data["title"]
    _fog.set_pressed_no_signal(data["fog"])

func _edit_result(ok: bool) -> void:
    if ok:
        _refresh()
        _status.text = "Cambio aplicado."
    else:
        _status.text = "Cambio no permitido o sin efecto."

func _commit_title() -> void:
    if is_inside_tree() and not is_queued_for_deletion():
        _rename(_title.text)

func _rename(value: String) -> void:
    if value == _editor.document()["title"]:
        return
    if value.strip_edges().is_empty():
        _title.text = _editor.document()["title"]
        _status.text = "El nombre no puede estar vacío."
        return
    _edit_result(_editor.rename(value))

func _tap(cell: Vector2i) -> void:
    match _mode.selected:
        0:
            _edit_result(_editor.paint(cell,TERRAINS[_terrain.selected]))
        1:
            if _role.selected>=0:
                _edit_result(_editor.add_unit(_seat.selected,ROLE_OPTIONS[_role.get_selected_id()],cell))
        2:
            var data: Dictionary = _editor.document()
            for i in range(data["units"].size()-1,-1,-1):
                var unit: Dictionary = data["units"][i]
                if int(unit["seat"])==_seat.selected and Vector2i(unit["x"],unit["y"])==cell:
                    _edit_result(_editor.remove_unit(i))
                    return
            _edit_result(false)

func show_start_error() -> void:
    _status.text = "No se pudo iniciar el mapa. Tu partida se conserva."

func save_before_play() -> bool:
    _commit_title()
    if _last_saved != _editor.export_document() or not _revision_stored:
        _save()
    return _revision_stored and _last_saved == _editor.export_document()

func _save() -> void:
    _commit_title()
    var id: String = _library.save_document(_editor.document())
    if id.is_empty():
        _status.text = "No se pudo guardar la revisión."
        return
    _last_saved = _editor.export_document()
    _revision_stored = true
    _refresh_drafts()
    for i in range(_drafts.item_count):
        if _drafts.get_item_metadata(i) == id:
            _drafts.select(i)
            break
    _status.text = "Revisión guardada localmente."

func _refresh_drafts() -> void:
    _drafts.clear()
    _drafts.text = ""
    for entry in _library.list_documents():
        _drafts.add_item(entry["title"]+" · "+entry["id"].left(8))
        _drafts.set_item_metadata(_drafts.item_count-1,entry["id"])

    _drafts.disabled = _drafts.item_count == 0
    _open_draft.disabled = _drafts.disabled
    if _drafts.disabled:
        _drafts.text = "Sin revisiones guardadas"

func _ask(action: String) -> void:
    if action=="load" and _drafts.selected<0:
        _status.text = "No hay mapas guardados."
        return
    _commit_title()
    _pending = action
    if _editor.export_document()!=_last_saved:
        _confirm.popup_centered()
    else:
        _perform_pending()

func _perform_pending() -> void:
    if _pending=="back":
        _pending=""
        back_requested.emit()
        return
    var data: Dictionary = {}
    if _pending=="new":
        data = Maps.blank(SIZES[_size_choice.selected])
    elif _pending=="load" and _drafts.selected>=0:
        data = _library.load_document(_drafts.get_item_metadata(_drafts.selected))
    var action := _pending
    _pending = ""
    if data.is_empty() or not _editor.load_document(Maps.encode(data)):
        _status.text = "No se pudo abrir el mapa."
        return
    _revision_stored = action=="load"
    _last_saved = _editor.export_document()
    _size_choice.select(SIZES.find(Vector2i(data["terrain"][0].size(),data["terrain"].size())))
    _refresh()
    _canvas.set_zoom(1.0)
    _status.text = "Mapa abierto."

func victory_warning() -> String:
    return _victory_warning

func _validated_preview() -> Dictionary:
    var battle: Dictionary = _editor.preview(_starter.selected)
    _victory_warning = Victory.warning(battle)
    if battle.is_empty():
        _status.text = "El mapa no produce un estado táctico válido."
    elif not _victory_warning.is_empty():
        _status.text = _victory_warning
    else:
        _status.text = "Estado táctico válido. Puedes iniciar la batalla."
    return battle

func _play_local() -> void:
    var battle := _validated_preview()
    if not battle.is_empty():
        offline_battle_ready.emit(battle)

func _preview() -> void:
    _validated_preview()
