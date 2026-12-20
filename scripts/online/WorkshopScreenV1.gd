extends Control
# Standalone Workshop screen. Inject the shared authenticated controller before
# entering the tree. No credentials, endpoint configuration or login UI here.
signal back_requested
signal offline_battle_ready(state: Dictionary)
signal edit_draft_requested(id: String)
signal editor_requested

const Controller = preload("res://scripts/online/OnlineSessionControllerV1.gd")
const Canvas = preload("res://scripts/community/CommunityMapCanvasV1.gd")
const Drafts = preload("res://scripts/community/CommunityMapDraftStoreV1.gd")
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
# U2 #1857: each confirmation names its own consequence.
const CONFIRM_LABELS := {"submit":["Enviar a moderación","primary"],"withdraw":["Retirar publicación","danger"],
    "rate":["Guardar valoración","primary"],"report":["Enviar reporte","primary"],"remove":["Eliminar descarga","danger"]}
const STATES := {"pending":"Pendiente de revisión","approved":"Aprobado","rejected":"Rechazado","withdrawn":"Retirado","revoked":"Revocado"}
const KINDS := ["catalogue","own","offline"]
var _session
var _drafts = Drafts.new()
var _tabs: TabBar
var _list: ItemList
var _search: LineEdit
var _remote_tools: VBoxContainer
var _remote_query: LineEdit
var _remote_size: OptionButton
var _remote_search: Button
var _remote_active: Label
var _session_label: Label
var _status: Label
var _title: Label
var _details: Label
var _empty: Label
var _canvas
var _draft_choice: OptionButton
var _starter: OptionButton
var _confirm: ConfirmationDialog
var _refresh_button: Button
var _more: Button
var _rating_label: Label
var _rating_choice: OptionButton
var _reason_choice: OptionButton
var _rating_refresh: Button
var _rate: Button
var _report: Button
var _feedback: Dictionary={}
var _download: Button
var _withdraw: Button
var _submit: Button
var _play: Button
var _copy: Button
var _remove: Button
var _edit: Button
var _pending: Dictionary={}
var _selected: Dictionary={}
var _rows: Array=[]
var _kind := "catalogue"
var _generation := -1
var _last_draft := ""
var _last_submission := ""
var _last_draft_generation := -1

func bind_session(controller: Variant, drafts: Variant = null) -> bool:
    if is_inside_tree() or not controller is Controller or not is_instance_valid(controller):
        return false
    if drafts!=null and not drafts is Drafts:
        return false
    _session=controller
    if drafts!=null:
        _drafts=drafts
    return true

func _ready() -> void:
    if not is_instance_valid(_session):
        _session=Controller.new()
        add_child(_session)
    _session.changed.connect(_session_changed)
    _session.operation_result.connect(_result)
    var background := ColorRect.new()
    background.color=Color("111b25")
    background.mouse_filter=Control.MOUSE_FILTER_IGNORE
    add_child(background)
    background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var margin := MarginContainer.new()
    add_child(margin)
    margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    for side in ["left","right","top","bottom"]:
        margin.add_theme_constant_override("margin_"+side,18)
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation",12)
    margin.add_child(column)
    var header := HBoxContainer.new()
    column.add_child(header)
    var heading := _label(header,"TARVOKA  /  WORKSHOP",30)
    heading.modulate=Color("e3c481")
    heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    _session_label=_label(header,"",18)
    _button(header,"Volver",func(): back_requested.emit())
    _tabs=TabBar.new()
    for title in ["Comunidad","Mis publicaciones","Descargas offline"]:
        _tabs.add_tab(title)
    _tabs.add_theme_font_size_override("font_size",22)
    _tabs.add_theme_constant_override("h_separation",18)
    column.add_child(_tabs)
    _tabs.tab_changed.connect(_tab_changed)
    var main := HBoxContainer.new()
    main.add_theme_constant_override("separation",16)
    main.size_flags_vertical=Control.SIZE_EXPAND_FILL
    column.add_child(main)
    var left := _panel(main)
    var left_panel := left.get_parent() as PanelContainer
    left_panel.custom_minimum_size.x=300
    left_panel.size_flags_stretch_ratio=1.0
    var tools := HBoxContainer.new()
    left.add_child(tools)
    _refresh_button=_button(tools,"Actualizar",func(): _refresh(false))
    _more=_button(tools,"Más mapas",func(): _refresh(true))
    _remote_tools=VBoxContainer.new()
    left.add_child(_remote_tools)
    _remote_query=LineEdit.new()
    _remote_query.placeholder_text="Buscar en toda la comunidad"
    _remote_query.max_length=80
    _remote_tools.add_child(_remote_query)
    _remote_size=OptionButton.new()
    for option in [{"label":"Todos los tamaños","width":0},{"label":"10 × 8","width":10},{"label":"24 × 18","width":24},{"label":"40 × 30","width":40}]:
        _remote_size.add_item(option["label"],option["width"])
    _remote_tools.add_child(_remote_size)
    _remote_search=_button(_remote_tools,"Buscar en servidor",_search_server)
    _remote_query.text_submitted.connect(func(_value: String): _search_server())
    _remote_active=_label(_remote_tools,"Catálogo general",16)
    _remote_active.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    _search=LineEdit.new()
    _search.placeholder_text="Filtrar mapas cargados"
    _search.max_length=80
    _search.custom_minimum_size.y=44
    left.add_child(_search)
    _search.text_changed.connect(func(_text: String): _render_list(false))
    _list=ItemList.new()
    _list.size_flags_vertical=Control.SIZE_EXPAND_FILL
    _list.add_theme_font_size_override("font_size",20)
    _list.add_theme_constant_override("v_separation",12)
    left.add_child(_list)
    _list.item_selected.connect(_select)
    _empty=_label(left,"",17)
    _empty.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    var right := _panel(main)
    var right_panel := right.get_parent() as PanelContainer
    right_panel.size_flags_stretch_ratio=1.45
    var scroll := ScrollContainer.new()
    scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
    scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
    right.add_child(scroll)
    var detail := VBoxContainer.new()
    detail.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    detail.add_theme_constant_override("separation",10)
    scroll.add_child(detail)
    _title=_label(detail,"Selecciona un mapa",25)
    _title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    _details=_label(detail,"",18)
    _details.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    _canvas=Canvas.new()
    _canvas.custom_minimum_size=Vector2(240,220)
    detail.add_child(_canvas)
    _download=_button(detail,"Descargar mapa",_download_selected)
    _rating_label=_label(detail,"Consulta la valoración del mapa.",18)
    _rating_refresh=_button(detail,"Consultar valoración",_fetch_rating)
    _rating_choice=OptionButton.new()
    for score in range(1,6):
        _rating_choice.add_item("%d / 5" % score,score)
    _rating_choice.select(4)
    _rating_choice.custom_minimum_size.y=44
    detail.add_child(_rating_choice)
    _rate=_button(detail,"Guardar valoración",func(): _ask("rate"))
    _reason_choice=OptionButton.new()
    for reason in ["Título inapropiado","Contenido copiado","Mapa injugable","Otros motivos"]:
        _reason_choice.add_item(reason)
    _reason_choice.select(0)
    _reason_choice.custom_minimum_size.y=44
    detail.add_child(_reason_choice)
    _report=_button(detail,"Reportar mapa",func(): _ask("report"))
    _withdraw=_button(detail,"Retirar publicación",func(): _ask("withdraw"))
    _starter=OptionButton.new()
    _starter.add_item("Inicia jugador 1",0)
    _starter.add_item("Inicia jugador 2",1)
    _starter.custom_minimum_size.y=44
    detail.add_child(_starter)
    _play=_button(detail,"Preparar batalla offline",_prepare_battle)
    _copy=_button(detail,"Crear copia editable",_copy_selected)
    _remove=_button(detail,"Eliminar descarga",func(): _ask("remove"))
    _draft_choice=OptionButton.new()
    _draft_choice.custom_minimum_size.y=44
    detail.add_child(_draft_choice)
    _draft_choice.item_selected.connect(func(_index: int): _update_actions())
    _submit=_button(detail,"Enviar borrador a revisión",func(): _ask("submit"))
    _edit=_button(detail,"Abrir editor local",func(): editor_requested.emit())
    _status=_label(column,"Selecciona una sección. Las descargas funcionan sin sesión.",18)
    _status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    _confirm=ConfirmationDialog.new()
    _confirm.title="Confirmar acción"
    _confirm.confirmed.connect(_confirm_action)
    _confirm.canceled.connect(func(): _pending={})
    add_child(_confirm)
    # Canvas is a read-only preview in this screen.
    _canvas.mouse_filter=Control.MOUSE_FILTER_IGNORE
    _generation=_session.session_generation()
    _render_list()
    _refresh_drafts()

func _panel(parent: Control) -> VBoxContainer:
    var panel := PanelContainer.new()
    panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    var style := StyleBoxFlat.new()
    style.bg_color=Color("1c2b38")
    style.border_color=Color("41505b")
    style.set_border_width_all(1)
    style.set_corner_radius_all(10)
    for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
        style.set_content_margin(side,14)
    panel.add_theme_stylebox_override("panel",style)
    parent.add_child(panel)
    var content := VBoxContainer.new()
    content.add_theme_constant_override("separation",10)
    panel.add_child(content)
    return content

func _label(parent: Control, value: String, font_size: int) -> Label:
    var label := Label.new()
    label.text=value
    label.add_theme_font_size_override("font_size",font_size)
    parent.add_child(label)
    return label

func _button(parent: Control, value: String, action: Callable) -> Button:
    var button := Button.new()
    button.text=value
    button.custom_minimum_size.y=48
    button.add_theme_font_size_override("font_size",18)
    button.pressed.connect(action)
    parent.add_child(button)
    return button

func refresh_local_library() -> void:
    if not is_node_ready():
        return
    _refresh_drafts()
    _render_list()

func _tab_changed(index: int) -> void:
    if index<0 or index>=KINDS.size():
        return
    _pending={}
    _confirm.hide()
    _kind=KINDS[index]
    _feedback={}
    _selected={}
    # Clear the filter without emitting text_changed against the old tab cache.
    _search.set_block_signals(true)
    _search.clear()
    _search.set_block_signals(false)
    _render_list()
    _refresh_drafts()
    _status.text="Biblioteca local disponible sin conexión." if _kind=="offline" else "Pulsa Actualizar para consultar el servidor."

func _session_changed() -> void:
    if _generation!=_session.session_generation():
        _generation=_session.session_generation()
        _pending={}
        _confirm.hide()
        _selected={}
        _last_draft=""
        _last_submission=""
        _last_draft_generation=-1
        _feedback={}
    _render_list()

func _render_list(reload: bool = true) -> void:
    var previous: String=str(_selected.get("map_id" if _kind=="offline" else "id",""))
    if reload:
        var source: String="search" if _kind=="catalogue" and not _session.workshop_search_context().is_empty() else _kind
        _rows=_session.offline_maps() if _kind=="offline" else _session.workshop_items(source)
    _list.clear()
    _selected={}
    var filter_text := _search.text.strip_edges().to_lower()
    for item in _rows:
        if not filter_text.is_empty() and not str(item["title"]).to_lower().contains(filter_text):
            continue
        var title: String=item["title"]
        var line := "%s  ·  %d × %d" % [title,int(item["width"]),int(item["height"])]
        if _kind=="own":
            line+="  ·  "+STATES.get(item["status"],"")
        _list.add_item(line)
        var index := _list.item_count-1
        _list.set_item_metadata(index,item.duplicate(true))
        if str(item.get("map_id" if _kind=="offline" else "id",""))==previous:
            _list.select(index)
            _selected=item.duplicate(true)
    if _kind!="catalogue" or _feedback.get("id")!=_selected.get("id"):
        _feedback={}
    _empty.text="" if _list.item_count>0 else ("No hay descargas que mostrar." if _kind=="offline" else ("No hay resultados cargados." if _session.has_session() else "Inicia sesión desde el menú del juego."))
    _session_label.text="Sesión activa" if _session.has_session() else "Modo local"
    _show_selection()
    _update_actions()

func _refresh_drafts() -> void:
    var selected := _draft_id()
    _draft_choice.clear()
    for entry in _drafts.list_documents():
        _draft_choice.add_item(entry["title"]+" · "+entry["id"].left(8))
        var index := _draft_choice.item_count-1
        _draft_choice.set_item_metadata(index,entry["id"])
        if entry["id"]==selected:
            _draft_choice.select(index)
    if _draft_choice.item_count>0 and _draft_choice.selected<0:
        _draft_choice.select(0)
    _update_actions()

func _draft_id() -> String:
    return str(_draft_choice.get_item_metadata(_draft_choice.selected)) if _draft_choice.selected>=0 else ""

func _select(index: int) -> void:
    _pending={}
    _confirm.hide()
    _feedback={}
    _selected=_list.get_item_metadata(index).duplicate(true)
    _show_selection()
    _update_actions()

func _show_selection() -> void:
    _title.text=str(_selected.get("title","Selecciona un mapa"))
    var local: Dictionary={}
    if not _selected.is_empty():
        local=_session.offline_map(_selected["map_id"])
    _canvas.show_map(local)
    _canvas.visible=not local.is_empty()
    if _selected.is_empty():
        _details.text="Los mapas se descargan tras la aprobación. Las copias locales no acreditan elegibilidad competitiva."
    else:
        _details.text="%d × %d · 2 jugadores" % [int(_selected["width"]),int(_selected["height"])]
        if _kind=="own":
            _details.text+=" · "+STATES.get(_selected["status"],"")
        _details.text+="\nVista previa local disponible." if not local.is_empty() else "\nDescarga el mapa aprobado para ver el terreno."

func _update_actions() -> void:
    var online: bool=_session.has_session() and not _session.busy()
    var chosen := not _selected.is_empty()
    _refresh_button.disabled=_kind!="offline" and not online
    _more.visible=_kind!="offline"
    var search: Dictionary=_session.workshop_search_context() if _kind=="catalogue" else {}
    _remote_tools.visible=_kind=="catalogue"
    _remote_search.disabled=not online
    _remote_active.text="Catálogo general" if search.is_empty() else "Búsqueda aplicada: "+str(search["query"] if not search["query"].is_empty() else "todos los nombres")+" · "+(str(search["width"])+" columnas" if search["width"]!=0 else "todos los tamaños")
    _more.disabled=not online or not _session.workshop_has_more("search" if not search.is_empty() else _kind)
    _download.visible=_kind=="catalogue"
    _download.disabled=not online or not chosen
    var show_feedback := _kind=="catalogue" and chosen
    var allowed: bool=show_feedback and _feedback.get("id")==_selected.get("id") and _feedback.get("can_rate")==true
    for control in [_rating_label,_rating_refresh,_rating_choice,_rate,_reason_choice,_report]:
        control.visible=show_feedback
    _rating_refresh.disabled=not online or not show_feedback
    _rating_choice.disabled=not online or not allowed
    _reason_choice.disabled=not online or not allowed
    _rate.disabled=not online or not allowed
    _report.disabled=not online or not allowed
    if _feedback.is_empty():
        _rating_label.text="Consulta la valoración del mapa."
    elif int(_feedback["count"])==0:
        _rating_label.text="Sin valoraciones todavía."
    else:
        _rating_label.text="%.1f / 5 · %d votos" % [float(_feedback["total"])/float(_feedback["count"]),int(_feedback["count"])]
    if not _feedback.is_empty() and not allowed:
        _rating_label.text+=" · No puedes valorar este mapa."
    _withdraw.visible=_kind=="own"
    _withdraw.disabled=not online or not chosen or _selected.get("status","") not in ["pending","approved"]
    _starter.visible=_kind=="offline"
    _play.visible=_kind=="offline"
    _copy.visible=_kind=="offline"
    _remove.visible=_kind=="offline"
    _play.disabled=not chosen
    _copy.disabled=not chosen
    _remove.disabled=not chosen
    _draft_choice.visible=_kind=="own"
    _submit.visible=_kind=="own"
    _submit.disabled=not online or _draft_id().is_empty()
    _edit.visible=_kind!="catalogue"

func _refresh(more: bool) -> void:
    if _kind=="offline":
        _render_list()
        _status.text="Biblioteca actualizada."
        return
    var applied: Dictionary=_session.workshop_search_context() if _kind=="catalogue" else {}
    if more and not applied.is_empty():
        _sent(_session.search_workshop(applied["query"],int(applied["width"]),true))
    else:
        _sent(_session.refresh_workshop(_kind,more))

func _search_server() -> void:
    if _kind!="catalogue" or _remote_search.disabled: return
    var query: String=_remote_query.text.strip_edges()
    if query.length()==1:
        _status.text="Escribe al menos dos caracteres, o deja el nombre vacío."
        return
    _sent(_session.search_workshop(query,_remote_size.get_selected_id()))

func _sent(ok: bool) -> void:
    _status.text="Comunicando con el servidor…" if ok else "No se pudo iniciar la solicitud. Comprueba la sesión e inténtalo de nuevo."
    _update_actions()

func _download_selected() -> void:
    if _kind=="catalogue" and not _selected.is_empty():
        _sent(_session.download_workshop_map(_selected["id"]))

func _fetch_rating() -> void:
    if _kind=="catalogue" and not _selected.is_empty() and not _rating_refresh.disabled:
        _sent(_session.workshop_rating(_selected["id"]))

func _prepare_battle() -> void:
    if _kind!="offline" or _selected.is_empty():
        return
    var state: Dictionary=_session.start_offline_map(_selected["map_id"],_starter.get_selected_id())
    if state.is_empty():
        _status.text="No se pudo preparar el mapa con las reglas actuales."
        return
    _status.text="Estado táctico preparado. El anfitrión debe abrir la pantalla de batalla."
    offline_battle_ready.emit(state)

func _copy_selected() -> void:
    if _kind!="offline" or _selected.is_empty():
        return
    var id: String=_session.copy_offline_map_to_drafts(_selected["map_id"],_drafts)
    if id.is_empty():
        _status.text="No se pudo crear la copia editable."
        return
    _refresh_drafts()
    _status.text="Copia guardada en el editor local. El original no cambió."
    edit_draft_requested.emit(id)

func _ask(action: String) -> void:
    if action=="submit":
        if _submit.disabled:
            return
        _pending={"action":action,"id":_draft_id(),"generation":_generation}
        _confirm.dialog_text="Enviar este borrador a moderación. No será visible hasta que se apruebe."
    elif action=="withdraw":
        if _withdraw.disabled or _selected.is_empty():
            return
        _pending={"action":action,"id":_selected["id"],"generation":_generation}
        _confirm.dialog_text="Retirar esta publicación del catálogo. Las copias ya descargadas pueden seguir existiendo."
    elif action=="rate" or action=="report":
        if _selected.is_empty() or (action=="rate" and _rate.disabled) or (action=="report" and _report.disabled):
            return
        _pending={"action":action,"id":_selected["id"],"generation":_generation}
        if action=="rate":
            _pending["rating"]=_rating_choice.get_selected_id()
            _confirm.dialog_text="Guardar tu valoración de %d / 5. Puedes modificarla después." % _pending["rating"]
        else:
            _pending["reason"]=["inappropriate_title","copied_content","unplayable","other"][_reason_choice.selected]
            _confirm.dialog_text="Enviar un reporte privado a moderación. No se retirará automáticamente el mapa."
    elif action=="remove":
        if _remove.disabled or _selected.is_empty():
            return
        _pending={"action":action,"id":_selected["map_id"],"generation":_generation}
        _confirm.dialog_text="Eliminar solo esta descarga local. Los borradores y la publicación no cambian."
    else:
        return
    Chrome.style_confirmation(_confirm,CONFIRM_LABELS[action][0],"Cancelar",CONFIRM_LABELS[action][1])
    _confirm.popup_centered(Vector2i(520,180))

func _confirm_action() -> void:
    var pending := _pending
    _pending={}
    if pending.is_empty() or pending["generation"]!=_session.session_generation():
        return
    var id: String=pending["id"]
    match pending["action"]:
        "submit":
            if not _session.has_session() or _session.busy():
                return
            var document: Dictionary=_drafts.load_document(id)
            if document.is_empty():
                _status.text="El borrador ya no está disponible."
                return
            if _last_draft!=id or _last_draft_generation!=_generation or _last_submission.is_empty():
                _last_draft=id
                _last_draft_generation=_generation
                _last_submission=Protocol.new_uuid()
            _sent(not _last_submission.is_empty() and _session.submit_workshop_map(_last_submission,document))
        "withdraw":
            _sent(_session.withdraw_workshop_map(id))
        "rate","report":
            if _kind!="catalogue" or _selected.get("id")!=id or _feedback.get("id")!=id or _feedback.get("can_rate")!=true or not _session.has_session() or _session.busy():
                return
            if pending["action"]=="rate":
                _sent(_session.rate_workshop_map(id,int(pending["rating"])))
            else:
                _sent(_session.report_workshop_map(id,pending["reason"]))
        "remove":
            var removed: bool=_session.remove_offline_map(id)
            _status.text="Descarga eliminada." if removed else "No se pudo eliminar la descarga."
            _render_list()

func _result(operation: String, reply: Dictionary) -> void:
    if not operation.begins_with("workshop_"):
        return
    if reply.get("ok")!=true:
        if operation in ["workshop_rating","workshop_rate"]:
            _feedback={}
        var messages := {"unauthorized":"Sesión caducada. Vuelve a iniciar sesión.","rate_limited":"Demasiadas solicitudes. Inténtalo más tarde.","submission_limit":"Límite de envíos alcanzado.","feedback_limit":"Límite de valoraciones o reportes alcanzado.","invalid_map":"El mapa no supera la validación.","submission_conflict":"El identificador del envío ya se utilizó.","invalid_response":"Respuesta o almacenamiento no válido.","unavailable":"Contenido no disponible.","busy":"Servidor ocupado.","transport_error":"Conexión interrumpida. Consulta tus publicaciones antes de repetir un envío."}
        _status.text=messages.get(reply.get("code",""),"No se pudo completar la operación.")
    else:
        match operation:
            "workshop_submit":
                _last_submission=""
                _last_draft=""
                _status.text="Envío registrado: "+STATES.get(reply["status"],"")+". Actualiza tus publicaciones."
            "workshop_withdraw":
                _status.text="Publicación retirada. Actualiza el listado."
            "workshop_rating","workshop_rate":
                if _kind=="catalogue" and reply.get("id")==_selected.get("id"):
                    _feedback=reply.duplicate(true)
                    if reply["own_rating"]!=null:
                        _rating_choice.select(int(reply["own_rating"])-1)
                    else:
                        _rating_choice.select(4)
                    _status.text="Valoración guardada." if operation=="workshop_rate" else "Valoración actualizada."
            "workshop_report":
                _status.text="Reporte recibido por moderación."
            "workshop_download":
                _status.text="Mapa verificado y guardado en Descargas offline."
            _:
                _status.text="Información actualizada."
    _render_list()
