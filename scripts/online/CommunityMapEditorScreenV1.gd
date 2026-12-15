extends Control
# Offline authored-map editor. The host owns navigation and the shared library.
signal back_requested
signal offline_battle_ready(state: Dictionary)
const Maps = preload("res://scripts/online/CommunityMapV1.gd")
const Editor = preload("res://scripts/online/CommunityMapEditorV1.gd")
const Library = preload("res://scripts/online/CommunityMapDraftStoreV1.gd")
const Canvas = preload("res://scripts/online/CommunityMapCanvasV1.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const TV1 = preload("res://scripts/online/WorkshopTV1ImportV1.gd")
const SIZES := [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]
const TERRAINS := ["plain","forest","road","mountain","water"]
const ROLE_OPTIONS := ["line","scout","apc","tank","uav_recon","fpv","patrol"]
var _editor = Editor.new()
var _library = Library.new()
var _canvas
var _title: LineEdit
var _tv1_code: LineEdit
var _pending_import: Dictionary={}
var _size_choice: OptionButton
var _mode: OptionButton
var _terrain: OptionButton
var _seat: OptionButton
var _role: OptionButton
var _drafts: OptionButton
var _fog: CheckButton
var _starter: OptionButton
var _status: Label
var _confirm: ConfirmationDialog
var _pending := ""
var _last_saved := ""
var _initial_document: Dictionary={}

func bind_library(library: Variant, draft_id: String = "") -> bool:
    if is_inside_tree() or not library is Library:
        return false
    var selected: Dictionary={}
    if not draft_id.is_empty():
        selected=library.load_document(draft_id)
        if selected.is_empty():
            return false
    _library=library
    _initial_document=selected
    return true

func _ready() -> void:
    var root := VBoxContainer.new()
    add_child(root)
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var heading := Label.new()
    heading.text = "TARVOKA | Workshop — editor local"
    heading.add_theme_font_size_override("font_size",24)
    var header := HBoxContainer.new()
    root.add_child(header)
    heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    header.add_child(heading)
    _button(header,"Volver al Workshop",func(): _ask("back"))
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
    scroll.custom_minimum_size = Vector2(240,0)
    body.add_child(scroll)
    var panel := VBoxContainer.new()
    panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    scroll.add_child(panel)
    _title = LineEdit.new()
    _title.max_length = 80
    _title.placeholder_text = "Nombre del mapa"
    panel.add_child(_title)
    _title.text_submitted.connect(_rename)
    _button(panel,"Aplicar nombre",func(): _rename(_title.text))
    _size_choice = _options(panel,["10 × 8","24 × 18","40 × 30"])
    _button(panel,"Nuevo mapa",func(): _ask("new"))
    _tv1_code=LineEdit.new()
    _tv1_code.max_length=64
    _tv1_code.placeholder_text="Código TV1"
    panel.add_child(_tv1_code)
    _button(panel,"Importar terreno TV1",_ask_tv1)
    _tv1_code.text_submitted.connect(func(_value: String): _ask_tv1())
    _mode = _options(panel,["Pintar terreno","Colocar unidad","Retirar unidad"])
    _terrain = _options(panel,["Pradera","Bosque","Carretera","Montaña","Agua"])
    _seat = _options(panel,["Jugador 1","Jugador 2"])
    _role = OptionButton.new()
    for i in range(ROLE_OPTIONS.size()):
        if Roles.valid(ROLE_OPTIONS[i]):
            _role.add_item(Roles.label(ROLE_OPTIONS[i]),i)
    panel.add_child(_role)
    _fog = CheckButton.new()
    _fog.text = "Niebla de guerra"
    _fog.toggled.connect(func(value: bool): _edit_result(_editor.set_fog(value)))
    panel.add_child(_fog)
    _button(panel,"Deshacer",func(): _edit_result(_editor.undo()))
    _button(panel,"Rehacer",func(): _edit_result(_editor.redo()))
    _button(panel,"Guardar revisión local",_save)
    _drafts = OptionButton.new()
    panel.add_child(_drafts)
    _button(panel,"Abrir mapa guardado",func(): _ask("load"))
    _button(panel,"Validar batalla",_preview)
    _starter=_options(panel,["Inicia jugador 1","Inicia jugador 2"])
    _button(panel,"Jugar mapa local",_play_local)
    _status = Label.new()
    _status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    root.add_child(_status)
    _confirm = ConfirmationDialog.new()
    _confirm.title = "Cambiar de mapa"
    _confirm.dialog_text = "Se perderán los cambios no guardados. ¿Continuar?"
    add_child(_confirm)
    _confirm.confirmed.connect(_perform_pending)
    _confirm.canceled.connect(_cancel_pending)
    var initial: Dictionary=Maps.blank(SIZES[0]) if _initial_document.is_empty() else _initial_document
    _editor.load_document(Maps.encode(initial))
    _last_saved=_editor.export_document() if not _initial_document.is_empty() else ""
    _size_choice.select(SIZES.find(Vector2i(initial["terrain"][0].size(),initial["terrain"].size())))
    _refresh()
    _refresh_drafts()
    _status.text = "Selecciona una herramienta y toca una casilla."

func _options(parent: Control, labels: Array) -> OptionButton:
    var menu := OptionButton.new()
    for label in labels:
        menu.add_item(label)
    parent.add_child(menu)
    return menu

func _button(parent: Control, label: String, action: Callable) -> void:
    var button := Button.new()
    button.text = label
    button.custom_minimum_size.y = 36
    button.pressed.connect(action)
    parent.add_child(button)

func _refresh() -> void:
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

func _rename(value: String) -> void:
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

func _save() -> void:
    var id: String = _library.save_document(_editor.document())
    if id.is_empty():
        _status.text = "No se pudo guardar la revisión."
        return
    _last_saved = _editor.export_document()
    _refresh_drafts()
    _status.text = "Revisión guardada localmente."

func _refresh_drafts() -> void:
    _drafts.clear()
    for entry in _library.list_documents():
        _drafts.add_item(entry["title"]+" · "+entry["id"].left(8))
        _drafts.set_item_metadata(_drafts.item_count-1,entry["id"])

func _cancel_pending() -> void:
    _pending=""
    _pending_import={}

func _ask_tv1() -> void:
    var draft: Dictionary=TV1.make_draft(_tv1_code.text)
    if draft.is_empty():
        _status.text="Código TV1 inválido o terreno no compatible."
        return
    _pending_import=draft
    _pending="tv1"
    _confirm.dialog_text="Importar únicamente el terreno como un mapa nuevo? Reemplazará los cambios no guardados. Incluye dos unidades iniciales; bioma visual, reglas y bandos no se transfieren."
    _confirm.popup_centered()

func _ask(action: String) -> void:
    _pending_import={}
    _confirm.dialog_text="Se perderán los cambios no guardados. ¿Continuar?"
    if action=="load" and _drafts.selected<0:
        _status.text = "No hay mapas guardados."
        return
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
    elif _pending=="tv1":
        data=_pending_import.duplicate(true)
    var action := _pending
    _cancel_pending()
    if data.is_empty() or not _editor.load_document(Maps.encode(data)):
        _status.text = "No se pudo abrir el mapa."
        return
    _last_saved = _editor.export_document() if action=="load" else ""
    _size_choice.select(SIZES.find(Vector2i(data["terrain"][0].size(),data["terrain"].size())))
    _refresh()
    _status.text = "Terreno TV1 importado. Revisa las unidades antes de guardar o publicar." if action=="tv1" else "Mapa abierto."

func _play_local() -> void:
    var battle: Dictionary=_editor.preview(_starter.selected)
    if battle.is_empty():
        _status.text="El mapa no produce un estado táctico válido."
        return
    _status.text="Mapa listo para iniciar una batalla local."
    offline_battle_ready.emit(battle)

func _preview() -> void:
    var battle: Dictionary = _editor.preview()
    _status.text = "Estado táctico válido; vista de batalla pendiente." if not battle.is_empty() else "El mapa no produce un estado táctico válido."
