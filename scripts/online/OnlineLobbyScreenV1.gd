extends Control
# Host injects an already configured provider/controller. Standalone scene
# is deliberately disabled without trusted deployment configuration.
signal back_requested
signal workshop_requested
signal match_ready(id: String)
const Provider = preload("res://scripts/online/SupabaseSessionProviderV1.gd")
const Controller = preload("res://scripts/online/OnlineSessionControllerV1.gd")
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
var _session
var _provider
var _templates: Array=[]
var _rooms_enabled:=false
var _ranked_enabled:=false
var _ranked_bar: HFlowContainer
var _ranked_consent: Button
var _queue_template: OptionButton
var _queue_refresh: Button
var _queue_enter: Button
var _queue_cancel: Button
var _queue_retry: Button
var _queue_discard: Button
var _queue_status: Label
var _room_bar: HFlowContainer
var _room_new: Button
var _room_quick: Button
var _room_status: Button
var _room_cancel: Button
var _room_retry: Button
var _room_recover: Button
var _room_discard: Button
var _generation := -1
var _pending: Dictionary={}
var _invite_retry: Dictionary={}
var _selected: Dictionary={}
var _kind := "invitations"
var _profile_seen := false
var _email: LineEdit
var _password: LineEdit
var _handle: LineEdit
var _discoverable: CheckButton
var _lookup: LineEdit
var _template: OptionButton
var _login: Button
var _renew: Button
var _logout: Button
var _profile: Button
var _register: Button
var _find: Button
var _invite: Button
var _refresh: Button
var _more: Button
var _act: Button
var _retry: Button
var _resume: Button
var _online: VBoxContainer
var _opponent: Label
var _summary: Label
var _status: Label
var _list: ItemList
var _tabs: TabBar
var _confirm: ConfirmationDialog

func bind_runtime(session: Variant, provider: Variant, templates: Array, rooms_enabled: bool=false, ranked_enabled: bool=false) -> bool:
    if is_inside_tree() or not session is Controller or not provider is Provider or not provider.configured_for(session) or templates.size()>8:
        return false
    var checked: Array=[]
    for item in templates:
        if not item is Dictionary or not Protocol.exact(item,["id","title"]) or not item["id"] is String or not Protocol._matches("^[a-z0-9._-]{1,64}$",item["id"]) or not item["title"] is String or item["title"].strip_edges().is_empty() or item["title"].length()>80:
            return false
        for prior in checked:
            if prior["id"]==item["id"]:
                return false
        checked.append(item.duplicate(true))
    _session=session
    _provider=provider
    _templates=checked
    _rooms_enabled=rooms_enabled
    _ranked_enabled=ranked_enabled
    return true

func _ready() -> void:
    var bg := ColorRect.new()
    bg.color=Color("111b25")
    bg.mouse_filter=Control.MOUSE_FILTER_IGNORE
    add_child(bg)
    bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var margin := MarginContainer.new()
    add_child(margin)
    margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    for side in ["top","bottom","left","right"]:
        margin.add_theme_constant_override("margin_"+side,18)
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation",10)
    margin.add_child(column)
    var header := HBoxContainer.new()
    column.add_child(header)
    var title := _label(header,"TARVOKA / ONLINE",30)
    title.modulate=Color("e3c481")
    title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    _button(header,"Workshop",func(): workshop_requested.emit())
    _button(header,"Volver",_back)
    var scroll := ScrollContainer.new()
    scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
    scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
    column.add_child(scroll)
    var content := VBoxContainer.new()
    content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    content.add_theme_constant_override("separation",10)
    scroll.add_child(content)
    var auth := HBoxContainer.new()
    content.add_child(auth)
    _email=_field(auth,"Correo",254)
    _password=_field(auth,"Contraseña",1024)
    _password.secret=true
    _login=_button(auth,"Entrar",_sign_in)
    _renew=_button(auth,"Renovar",_renew_session)
    _logout=_button(auth,"Cerrar sesión",_sign_out)
    _online=VBoxContainer.new()
    _online.add_theme_constant_override("separation",10)
    content.add_child(_online)
    var profile_row := HBoxContainer.new()
    _online.add_child(profile_row)
    _handle=_field(profile_row,"Alias (a-z, 0-9, _)",24)
    _discoverable=CheckButton.new()
    _discoverable.text="Permitir búsqueda por alias"
    profile_row.add_child(_discoverable)
    _profile=_button(profile_row,"Consultar perfil",func(): _sent(_session.refresh_profile()))
    _register=_button(profile_row,"Guardar perfil",_save_profile)
    var search_row := HBoxContainer.new()
    _online.add_child(search_row)
    _lookup=_field(search_row,"Buscar jugador por alias",24)
    _find=_button(search_row,"Buscar",_find_player)
    _template=OptionButton.new()
    _template.custom_minimum_size.y=48
    search_row.add_child(_template)
    for item in _templates:
        _template.add_item(item["title"])
        _template.set_item_metadata(_template.item_count-1,item["id"])
    _invite=_button(search_row,"Invitar",func(): _ask("invite"))
    _opponent=_label(_online,"",18)
    _tabs=TabBar.new()
    _tabs.add_tab("Invitaciones")
    _tabs.add_tab("Partidas")
    if _rooms_enabled: _tabs.add_tab("Salas públicas")
    _tabs.add_tab("Historial")
    if _ranked_enabled: _tabs.add_tab("Clasificación piloto")
    _online.add_child(_tabs)
    _tabs.tab_changed.connect(_tab)
    var tools := HBoxContainer.new()
    _online.add_child(tools)
    _refresh=_button(tools,"Actualizar",func(): _refresh_list(false))
    _more=_button(tools,"Más resultados",func(): _refresh_list(true))
    _act=_button(tools,"Seleccionar",_act_selected)
    _room_bar=HFlowContainer.new()
    _online.add_child(_room_bar)
    _room_new=_button(_room_bar,"Crear sala",func(): _ask("room_new"))
    _room_quick=_button(_room_bar,"Partida rápida",func(): _ask("room_quick"))
    _room_status=_button(_room_bar,"Consultar",func(): _room_action("status"))
    _room_cancel=_button(_room_bar,"Cancelar",func(): _ask("room_cancel"))
    _room_retry=_button(_room_bar,"Reintentar",_retry_room)
    _room_recover=_button(_room_bar,"Recuperar",func(): _sent(_session.recover_room()))
    _room_discard=_button(_room_bar,"Descartar reintento",func(): _ask("room_discard"))
    _ranked_bar=HFlowContainer.new()
    _online.add_child(_ranked_bar)
    _ranked_consent=_button(_ranked_bar,"Participar",func(): _ask("ranked_consent"))
    _queue_refresh=_button(_ranked_bar,"Consultar cola",func(): _sent(_session.refresh_ranked_queue()))
    _queue_template=OptionButton.new()
    _queue_template.custom_minimum_size.y=48
    _ranked_bar.add_child(_queue_template)
    _queue_template.item_selected.connect(func(_i: int): _actions())
    _queue_enter=_button(_ranked_bar,"Buscar rival",func(): _ask("ranked_enqueue"))
    _queue_cancel=_button(_ranked_bar,"Cancelar búsqueda",func(): _ask("ranked_queue_cancel"))
    _queue_retry=_button(_ranked_bar,"Reintentar búsqueda",func(): _sent(_session.retry_ranked_mutation()))
    _queue_discard=_button(_ranked_bar,"Descartar reintento",func(): _ask("ranked_queue_discard"))
    _queue_status=_label(_online,"",18)
    _queue_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    _list=ItemList.new()
    _list.custom_minimum_size.y=190
    _list.add_theme_font_size_override("font_size",20)
    _list.add_theme_constant_override("v_separation",12)
    _online.add_child(_list)
    _list.item_selected.connect(_select)
    _summary=_label(_online,"",18)
    _summary.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    var recovery := HBoxContainer.new()
    _online.add_child(recovery)
    _resume=_button(recovery,"Actualizar partida",func(): _sent(_session.refresh_match()))
    _retry=_button(recovery,"Recuperar orden pendiente",func(): _ask("retry"))
    _status=_label(column,"Acceso no configurado.",18)
    _status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    _confirm=ConfirmationDialog.new()
    _confirm.title="Confirmar acción"
    _confirm.confirmed.connect(_confirmed)
    _confirm.canceled.connect(func(): _pending={})
    add_child(_confirm)
    if _configured():
        _session.changed.connect(_changed)
        _session.operation_result.connect(_result)
        _provider.changed.connect(_changed)
        _provider.completed.connect(_auth_result)
        _status.text="Accede con una cuenta existente."
    _changed()

func _label(parent: Control, value: String, font_size: int) -> Label:
    var node := Label.new()
    node.text=value
    node.add_theme_font_size_override("font_size",font_size)
    parent.add_child(node)
    return node

func _field(parent: Control, placeholder: String, limit: int) -> LineEdit:
    var node := LineEdit.new()
    node.placeholder_text=placeholder
    node.max_length=limit
    node.custom_minimum_size.y=48
    node.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    parent.add_child(node)
    node.text_changed.connect(func(_value: String): _actions())
    return node

func _button(parent: Control, label: String, action: Callable) -> Button:
    var node := Button.new()
    node.text=label
    node.custom_minimum_size.y=48
    node.add_theme_font_size_override("font_size",18)
    node.pressed.connect(action)
    parent.add_child(node)
    return node

func _configured() -> bool:
    return is_instance_valid(_session) and is_instance_valid(_provider) and _provider.configured_for(_session)

func _authenticated() -> bool:
    return _configured() and _provider.has_session()

func _idle() -> bool:
    return _authenticated() and not _provider.busy() and not _session.busy()

func _back() -> void:
    _password.clear()
    _pending={}
    _confirm.hide()
    back_requested.emit()

func _sign_in() -> void:
    if not _configured() or _login.disabled:
        return
    var accepted: bool=_provider.sign_in(_email.text,_password.text)
    _password.clear()
    _status.text="Verificando identidad…" if accepted else "No se pudo iniciar el acceso."
    _actions()

func _renew_session() -> void:
    if _idle():
        _status.text="Renovando sesión…" if _provider.renew() else "No se pudo renovar la sesión."

func _sign_out() -> void:
    if _configured():
        _password.clear()
        _email.clear()
        _provider.logout_local()
        _status.text="Sesión cerrada en este dispositivo."

func _changed() -> void:
    var gen: int=_session.session_generation() if _configured() else -1
    if gen!=_generation or not _authenticated():
        _generation=gen
        _pending={}
        _confirm.hide()
        _invite_retry={}
        _selected={}
        _profile_seen=false
        _handle.clear()
        _lookup.clear()
        _discoverable.button_pressed=false
    _render()
    _actions()

func _render() -> void:
    var active := _authenticated()
    _online.visible=active
    var profile: Dictionary=_session.profile() if active else {}
    if not profile.is_empty() and not _profile_seen:
        _handle.text=profile["handle"]
        _discoverable.button_pressed=profile["discoverable"]
        _profile_seen=true
    _handle.editable=profile.is_empty()
    var opponent: Dictionary=_session.selected_opponent() if active else {}
    _opponent.text="Jugador encontrado: "+str(opponent["handle"]) if not opponent.is_empty() else "Busca un jugador por su alias público."
    var previous: String=str(_selected.get("id",""))
    _selected={}
    _list.clear()
    var entries: Array=[]
    if active:
        if _kind=="ranked": entries=_session.ranked_view().get("leaders",[])
        else: entries=_session.rooms_items() if _kind=="rooms" else _session.inbox(_kind)
    for item in entries:
        var text_: String
        if _kind=="ranked":
            text_="%d. %s · %d Elo · %d/%d victorias" % [_list.item_count+1,item["handle"],int(item["rating"]),int(item["wins"]),int(item["games"])]
        elif _kind=="rooms":
            text_="Sala "+item["id"].left(8)+" · "+item["template"]
        elif _kind=="history":
            var result_text: String="Victoria" if int(item["winner"])==int(item["seat"]) else "Derrota"
            var reason: String="Inactividad" if item["reason"]=="timeout" else ("Rendición" if item["reason"]=="surrender" else "Batalla")
            var date: String=Time.get_datetime_string_from_unix_time(int(item["ended_epoch"]),true)
            text_=result_text+" · "+reason+" · "+date+" UTC · "+item["id"].left(8)
        elif _kind=="matches":
            text_="Partida "+item["id"].left(8)+" · turno "+str(int(item["revision"]))+" · "+("Finalizada" if int(item["winner"])>=0 else ("Tu turno" if item["seat"]==item["active_seat"] else "Turno rival"))
        else:
            text_=("Recibida" if item["direction"]=="incoming" else "Enviada")+" · "+item["template"]+" · "+item["id"].left(8)
        _list.add_item(text_)
        var index := _list.item_count-1
        _list.set_item_metadata(index,item.duplicate(true))
        if _kind!="ranked" and item["id"]==previous:
            _selected=item.duplicate(true)
            _list.select(index)
    var view: Dictionary=_session.current_view() if active else {}
    var pending: Dictionary=_session.pending_order() if active else {}
    _summary.text="Sin partida seleccionada."
    if not view.is_empty():
        _summary.text="Partida consultada · revisión %d · %d unidades visibles." % [int(view["revision"]),view["units"].size()]
    if not pending.is_empty():
        _summary.text+="\nOrden pendiente: recupera el recibo original antes de enviar otra."
    _queue_status.visible=active and _kind=="ranked"
    if active and _kind=="ranked":
        _render_ranked_queue()
        var rank_view: Dictionary=_session.ranked_view()
        var own: Variant=rank_view.get("own")
        _summary.text="Consulta la temporada piloto. Las partidas casuales no cuentan."
        if not rank_view.is_empty():
            _summary.text="No hay temporada activa." if rank_view["season"]==null else "Temporada "+str(rank_view["season"])+" · Piloto controlado. Participar no inicia una partida."
            if own is Dictionary:
                _summary.text+="\nElo %d · %d partidas · %d victorias%s" % [int(own["rating"]),int(own["games"]),int(own["wins"])," · Provisional" if int(own["games"])<5 else ""]
    if active and _kind=="history":
        _summary.text="Resultados confirmados por el servidor · "+str(entries.size())+" cargados. Actualiza para consultar nuevas partidas finalizadas."
    if active and _kind=="rooms":
        var ticket: Dictionary=_session.rooms_ticket()
        var receipt: Dictionary=_session.rooms_receipt()
        _summary.text="Sin solicitud de sala." if ticket.is_empty() else "Solicitud "+str(ticket.get("id","")).left(8)+": "+str({"waiting":"esperando rival","matched":"emparejada","cancelled":"cancelada","expired":"vencida"}.get(receipt.get("code"),"sin confirmar"))
        if receipt.get("code")=="matched": _summary.text+=" · Actualiza la pestaña Partidas para jugar."
        if _session.room_journal_blocked(): _summary.text+="\nDiario de salas bloqueado; no se enviarán cambios."
        elif not _session.room_mutation().is_empty(): _summary.text+="\nOperación pendiente guardada. Reintenta exactamente o descarta solo el registro local."
    if active and _session.journal_blocked():
        _summary.text+="\nDiario local bloqueado; no se enviarán órdenes nuevas."

func _render_ranked_queue() -> void:
    var context: Dictionary=_session.ranked_queue()
    var previous: String=str(_queue_template.get_item_metadata(_queue_template.selected)) if _queue_template.selected>=0 else ""
    _queue_template.clear()
    for ident in context.get("templates",[]):
        var label: String=ident
        for template in _templates:
            if template["id"]==ident: label=template["title"]
        _queue_template.add_item(label)
        var index: int=_queue_template.item_count-1
        _queue_template.set_item_metadata(index,ident)
        if ident==previous: _queue_template.select(index)
    var ticket: Variant=context.get("ticket")
    _queue_status.text="Consulta la cola competitiva. Piloto: 48 horas por turno; el rival podrá reclamar al vencer el plazo."
    if not context.is_empty() and context.get("season")==null:
        _queue_status.text+=" Cola desactivada."
    elif not context.is_empty() and context["templates"].is_empty():
        _queue_status.text+=" No hay mapas autorizados."
    if not context.is_empty() and context.get("season")!=null and not context.get("can_enqueue",false):
        _queue_status.text+="\nNo hay nueva búsqueda disponible: revisa la inscripción, una solicitud o partida activa y el límite diario; consulta la cola tras resolverla."
    if ticket is Dictionary:
        _queue_status.text+="\nSolicitud "+str(ticket["id"]).left(8)+": "+str({"waiting":"buscando rival","matched":"partida creada; consulta Partidas","cancelled":"cancelada","expired":"vencida"}[ticket["status"]])
    if _session.ranked_journal_blocked():
        _queue_status.text+="\nDiario competitivo bloqueado."
    elif not _session.ranked_mutation().is_empty():
        _queue_status.text+="\nOperación sin confirmar: reintenta con el identificador original o descarta únicamente el registro local."

func _actions() -> void:
    if _confirm==null:
        return
    var active := _authenticated()
    var ready := _idle()
    var configured := _configured()
    _login.disabled=not configured or active or _provider.busy() or _session.has_session() or _email.text.is_empty() or _password.text.is_empty()
    _email.editable=configured and not active and not _provider.busy()
    _password.editable=_email.editable
    _renew.disabled=not ready
    _logout.disabled=not configured or (not active and not _provider.busy() and not _session.has_session())
    _profile.disabled=not ready
    _register.disabled=not ready or not Protocol.handle_valid(_handle.text)
    _find.disabled=not ready or not Protocol.handle_valid(_lookup.text)
    _invite.disabled=not ready or _template.selected<0 or _session.selected_opponent().is_empty()
    _refresh.disabled=not ready
    _more.disabled=not ready or not (_session.rooms_has_more() if _kind=="rooms" else _session.inbox_has_more(_kind))
    _act.visible=_kind not in ["history","ranked"]
    _more.visible=_kind!="ranked"
    var rank_view: Dictionary=_session.ranked_view() if active and _kind=="ranked" else {}
    var own: Variant=rank_view.get("own")
    _ranked_bar.visible=_ranked_enabled and _kind=="ranked"
    _ranked_consent.disabled=not ready or rank_view.get("season")==null
    _ranked_consent.text="Salir de la temporada" if own is Dictionary and own["opted_in"] else "Participar en piloto"
    var queue: Dictionary=_session.ranked_queue() if active and _kind=="ranked" else {}
    var ticket_: Variant=queue.get("ticket")
    var waiting: bool=ticket_ is Dictionary and ticket_["status"]=="waiting"
    var pending_: bool=active and not _session.ranked_mutation().is_empty()
    var blocked: bool=active and _session.ranked_journal_blocked()
    _queue_refresh.disabled=not ready
    _queue_enter.disabled=not ready or pending_ or blocked or waiting or _queue_template.selected<0 or not queue.get("can_enqueue",false) or queue.get("season")==null or queue.get("season")!=rank_view.get("season") or not (own is Dictionary and own["opted_in"])
    _queue_cancel.disabled=not ready or pending_ or blocked or not waiting
    _queue_retry.disabled=not ready or blocked or not pending_
    _queue_discard.disabled=_queue_retry.disabled
    _act.disabled=not ready or _kind in ["history","ranked"] or _selected.is_empty() or (_kind=="matches" and (_session.journal_blocked() or not _session.pending_order().is_empty()))
    _act.text="Entrar a sala" if _kind=="rooms" else ("Consultar partida" if _kind=="matches" else ("Aceptar invitación" if _selected.get("direction")=="incoming" else "Cancelar invitación"))
    _room_bar.visible=_rooms_enabled and _kind=="rooms"
    var room_pending: bool=active and _session.rooms_pending()
    var ticket: Dictionary=_session.rooms_ticket() if active else {}
    var mutation_pending: bool=active and not _session.room_mutation().is_empty()
    var room_blocked: bool=active and _session.room_journal_blocked()
    _room_new.disabled=not ready or room_pending or room_blocked or _template.selected<0
    _room_quick.disabled=_room_new.disabled
    _room_status.disabled=not ready or mutation_pending or room_blocked or not ticket.has("template")
    _room_cancel.disabled=not ready or not room_pending or mutation_pending or room_blocked
    _room_recover.disabled=not ready or mutation_pending or room_blocked
    _room_retry.disabled=not ready or not mutation_pending or room_blocked
    _room_discard.disabled=_room_retry.disabled
    if _kind=="rooms" and (room_pending or room_blocked): _act.disabled=true
    _resume.disabled=not ready or not _session.has_selected_match()
    _retry.disabled=not ready or _session.journal_blocked() or _session.pending_order().is_empty()

func _tab(index: int) -> void:
    _pending={}
    _confirm.hide()
    _selected={}
    var kinds: Array=["invitations","matches"]
    if _rooms_enabled: kinds.append("rooms")
    kinds.append("history")
    if _ranked_enabled: kinds.append("ranked")
    if index<0 or index>=kinds.size(): return
    _kind=kinds[index]
    _render()
    _actions()

func _select(index: int) -> void:
    _pending={}
    _confirm.hide()
    _selected=_list.get_item_metadata(index).duplicate(true)
    _actions()

func _save_profile() -> void:
    if _idle() and Protocol.handle_valid(_handle.text):
        _sent(_session.register_profile(_handle.text,_discoverable.button_pressed))

func _find_player() -> void:
    if _idle():
        _sent(_session.lookup(_lookup.text))

func _act_selected() -> void:
    if not _idle() or _selected.is_empty() or _kind in ["history","ranked"]:
        return
    if _kind=="rooms":
        _ask("room_join")
    elif _kind=="matches":
        _sent(_session.open_match(_selected["id"]))
    else:
        _ask("join" if _selected["direction"]=="incoming" else "cancel")

func _ask(action: String) -> void:
    if not _idle():
        return
    _pending={"action":action,"generation":_generation}
    if action=="ranked_enqueue" and _ranked_enabled and _kind=="ranked" and not _queue_enter.disabled:
        _pending["season"]=_session.ranked_queue()["season"]
        _pending["template"]=_queue_template.get_item_metadata(_queue_template.selected)
        _confirm.dialog_text="¿Buscar partida competitiva? Aceptas 48 horas por turno, puntuación Elo y reclamación de victoria por inactividad. Una orden que finalice el turno antes de la reclamación sigue siendo válida."
    elif action=="ranked_queue_cancel" and not _queue_cancel.disabled:
        _pending["id"]=_session.ranked_queue()["ticket"]["id"]
        _confirm.dialog_text="¿Cancelar la búsqueda? Si el servidor ya encontró un rival, la partida seguirá disponible."
    elif action=="ranked_queue_discard" and not _queue_discard.disabled:
        _pending["mutation"]=_session.ranked_mutation()
        _confirm.dialog_text="¿Descartar solo el reintento local? No cancela la búsqueda ni la partida. Consulta la cola y Partidas después."
    elif action=="ranked_consent" and _ranked_enabled and _kind=="ranked":
        var rank_view: Dictionary=_session.ranked_view()
        if rank_view.get("season")==null:
            _pending={}
            return
        var own: Variant=rank_view.get("own")
        _pending["season"]=rank_view["season"]
        _pending["opted_in"]=not (own is Dictionary and own["opted_in"])
        _confirm.dialog_text="¿Participar en la temporada piloto? Los resultados de partidas competitivas admitidas cuentan para Elo. Tu alias solo aparecerá si es público." if _pending["opted_in"] else "¿Salir de la temporada? No borra resultados ni anula partidas competitivas ya admitidas."
    elif action in ["room_new","room_quick"] and _rooms_enabled and _template.selected>=0 and not _session.rooms_pending():
        _pending["template"]=_template.get_item_metadata(_template.selected)
        _confirm.dialog_text="¿Crear solicitud casual para este escenario?"
    elif action=="room_join" and _kind=="rooms" and not _selected.is_empty() and not _session.rooms_pending():
        _pending["id"]=_selected["id"]
        _confirm.dialog_text="¿Entrar a esta sala pública?"
    elif action=="room_discard" and not _session.room_mutation().is_empty():
        _pending["mutation"]=_session.room_mutation()
        _confirm.dialog_text="¿Descartar el reintento local? No cancela una operación ya aceptada. Recupera la sala y actualiza Partidas después."
    elif action=="room_cancel" and _session.rooms_pending():
        _pending["id"]=_session.rooms_ticket()["id"]
        _confirm.dialog_text="¿Cancelar la solicitud? Si ya se emparejó, la partida seguirá disponible."
    elif action=="invite":
        var opponent: Dictionary=_session.selected_opponent()
        if opponent.is_empty() or _template.selected<0:
            _pending={}
            return
        var template: String=_template.get_item_metadata(_template.selected)
        _pending["opponent"]=opponent["player_id"]
        _pending["template"]=template
        _confirm.dialog_text="¿Invitar a "+opponent["handle"]+" al escenario "+_template.get_item_text(_template.selected)+"?"
    elif action in ["join","cancel"] and not _selected.is_empty():
        _pending["id"]=_selected["id"]
        _confirm.dialog_text="¿Aceptar esta invitación?" if action=="join" else "¿Cancelar esta invitación?"
    elif action=="retry" and not _session.pending_order().is_empty():
        _pending["request"]=_session.pending_order()
        _confirm.dialog_text="Recuperar el recibo de la misma orden. No se creará una orden nueva."
    else:
        _pending={}
        return
    var labels: Array=_confirm_labels(action)
    Chrome.style_confirmation(_confirm,labels[0],labels[1])
    _confirm.popup_centered(Vector2i(500,180))

# U2 #1857: the OK button names this action; when it already says
# "Cancelar ...", the way out is "Volver" so the two never read alike.
func _confirm_labels(action: String) -> Array:
    match action:
        "ranked_enqueue": return ["Buscar partida","Cancelar"]
        "ranked_queue_cancel": return ["Cancelar búsqueda","Volver"]
        "ranked_queue_discard", "room_discard": return ["Descartar reintento","Volver"]
        "ranked_consent": return ["Participar" if bool(_pending.get("opted_in",false)) else "Salir de la temporada","Cancelar"]
        "room_new", "room_quick": return ["Crear solicitud","Cancelar"]
        "room_join": return ["Entrar a la sala","Cancelar"]
        "room_cancel": return ["Cancelar solicitud","Volver"]
        "invite": return ["Enviar invitación","Cancelar"]
        "join": return ["Aceptar invitación","Cancelar"]
        "cancel": return ["Cancelar invitación","Volver"]
        "retry": return ["Recuperar recibo","Cancelar"]
    return ["Confirmar","Cancelar"]

func _confirmed() -> void:
    var pending := _pending
    _pending={}
    if pending.is_empty() or not _idle() or pending["generation"]!=_session.session_generation():
        return
    match pending["action"]:
        "ranked_enqueue":
            if _kind=="ranked" and _session.ranked_queue().get("season")==pending["season"]:
                _sent(_session.enqueue_ranked(pending["template"],pending["season"]))
        "ranked_queue_cancel":
            _sent(_session.cancel_ranked_ticket(pending["id"]))
        "ranked_queue_discard":
            if _session.discard_ranked_mutation(pending["mutation"]):
                _status.text="Registro local descartado. Consulta la cola y Partidas."
        "ranked_consent":
            if _kind=="ranked" and _session.ranked_view().get("season")==pending["season"]:
                _sent(_session.consent_ranked(pending["season"],pending["opted_in"]))
        "room_new","room_quick":
            _sent(_session.create_room(pending["template"],"room" if pending["action"]=="room_new" else "quick"))
        "room_join":
            if _kind=="rooms" and _selected.get("id")==pending["id"]: _sent(_session.act_room("join",pending["id"]))
        "room_discard":
            if _session.discard_room_mutation(pending["mutation"]):
                _status.text="Registro local descartado. Recupera la sala y actualiza Partidas."
        "room_cancel":
            if _session.rooms_ticket().get("id")==pending["id"]: _sent(_session.act_room("cancel",pending["id"]))
        "invite":
            if _session.selected_opponent().get("player_id")!=pending["opponent"]:
                return
            var key := {"opponent":pending["opponent"],"template":pending["template"]}
            if _invite_retry.get("key")!=key:
                _invite_retry={"key":key,"id":Protocol.new_uuid()}
            _sent(_session.invite_selected(_invite_retry["id"],pending["template"]))
        "join","cancel":
            if _selected.get("id")==pending["id"]:
                _sent(_session.act_invitation(pending["id"],pending["action"]))
        "retry":
            if _session.pending_order()==pending["request"]:
                _sent(_session.retry_order())

func _refresh_list(more: bool) -> void:
    if not _idle(): return
    if _kind=="ranked":
        if not more: _sent(_session.refresh_ranked())
        return
    _sent(_session.refresh_rooms(more) if _kind=="rooms" else _session.refresh_inbox(_kind,more))

func _room_action(action: String) -> void:
    if not _idle() or not _rooms_enabled: return
    var ticket: Dictionary=_session.rooms_ticket()
    if not ticket.is_empty(): _sent(_session.act_room(action,ticket["id"]))

func _retry_room() -> void:
    if not _idle() or not _rooms_enabled or _session.room_mutation().is_empty(): return
    _sent(_session.retry_room_mutation())

func _sent(ok: bool) -> void:
    _status.text="Consultando servidor…" if ok else "No se pudo iniciar la solicitud."
    _actions()

func _auth_result(result: Dictionary) -> void:
    _status.text="Identidad verificada. Consulta tu perfil." if result.get("ok")==true else "Acceso no completado. Vuelve a iniciar sesión."
    _changed()

func _result(operation: String, reply: Dictionary) -> void:
    if operation.begins_with("workshop_"):
        return
    if reply.get("ok")!=true:
        _status.text="No se completó la operación: "+str(reply.get("code","unavailable"))
        if operation.begins_with("ranked_"):
            _status.text=str({"consent_required":"Primero inscríbete en la temporada piloto.","room_conflict":"Ya existe una solicitud o partida competitiva activa. Consulta la cola y Partidas.","template_unavailable":"El mapa o la temporada ya no están disponibles.","room_limit":"Se alcanzó el límite de solicitudes. Consulta la cola antes de volver a intentar."}.get(reply.get("code"),_status.text))
    else:
        if operation in ["profile","register"]:
            _profile_seen=false
        if operation=="invite":
            _invite_retry={}
        _status.text="Información actualizada." if operation not in ["invite","join","cancel"] else "Invitación actualizada. Actualiza los listados."
        if operation in ["ranked_enqueue","ranked_queue_cancel"] and reply["ticket"]["status"]=="matched":
            _status.text="Rival encontrado. Actualiza Partidas para comenzar."
        if operation=="rooms_recover":
            _status.text="Solicitud activa recuperada." if reply.get("ticket")!=null else "No hay sala en espera. Consulta Partidas o reintenta la solicitud pendiente."
        if operation=="view" and _authenticated():
            var id: String=_session.selected_match_id()
            if not id.is_empty():
                match_ready.emit(id)
    _render()
    _actions()
