extends Control
# V1 elimination screen. Displays server projection, sends only explicit
# orders, and cannot mutate the offline game or predict server results.
signal back_requested
const Controller = preload("res://scripts/online/OnlineSessionControllerV1.gd")
const Provider = preload("res://scripts/online/SupabaseSessionProviderV1.gd")
const Canvas = preload("res://scripts/online/OnlineProjectionCanvasV1.gd")
const Model = preload("res://scripts/online/OnlineTacticalIntentV1.gd")
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
var _session
var _provider
var _id := ""
var _seat := -1
var _generation := -1
var _view: Dictionary={}
var _pending: Dictionary={}
var _cell := Vector2i(-1,-1)
var _canvas
var _own: OptionButton
var _enemy: OptionButton
var _mode: OptionButton
var _header: Label
var _status: Label
var _target: Label
var _submit: Button
var _refresh: Button
var _retry: Button
var _surrender: Button
var _timeout: Button
var _deadline: Label
var _confirm: ConfirmationDialog

func bind_match(session: Variant, provider: Variant, id: String) -> bool:
    if is_inside_tree() or not session is Controller or not provider is Provider or not provider.configured_for(session) or not provider.has_session() or not Protocol.valid_uuid(id) or session.selected_match_id()!=id:
        return false
    var seat := -1
    for item in session.inbox("matches"):
        if item["id"]==id:
            seat=int(item["seat"])
            break
    if seat not in [0,1] or session.current_view().is_empty():
        return false
    _session=session
    _provider=provider
    _id=id
    _seat=seat
    _generation=session.session_generation()
    return true

func _ready() -> void:
    var bg:=ColorRect.new()
    bg.color=Color("111b25")
    bg.mouse_filter=Control.MOUSE_FILTER_IGNORE
    add_child(bg)
    bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var column:=VBoxContainer.new()
    add_child(column)
    column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var header:=HBoxContainer.new()
    column.add_child(header)
    _header=_label(header,"TARVOKA / PARTIDA ONLINE",24)
    _header.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    _refresh=_button(header,"Actualizar",_refresh_view)
    _surrender=_button(header,"Rendirse",_ask_surrender)
    _button(header,"Volver",_back)
    var clock_row:=HFlowContainer.new()
    column.add_child(clock_row)
    _deadline=_label(clock_row,"",18)
    _deadline.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    _timeout=_button(clock_row,"Reclamar por inactividad",_ask_timeout)
    _canvas=Canvas.new()
    _canvas.size_flags_vertical=Control.SIZE_EXPAND_FILL
    _canvas.custom_minimum_size.y=230
    column.add_child(_canvas)
    _canvas.cell_selected.connect(_selected_cell)
    var controls:=HFlowContainer.new()
    column.add_child(controls)
    _mode=OptionButton.new()
    for text_ in ["Mover","Atacar","Reabastecer","Finalizar turno"]:
        _mode.add_item(text_)
    _mode.custom_minimum_size.y=48
    controls.add_child(_mode)
    _own=OptionButton.new()
    _own.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    _own.custom_minimum_size.y=48
    controls.add_child(_own)
    _enemy=OptionButton.new()
    _enemy.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    _enemy.custom_minimum_size.y=48
    controls.add_child(_enemy)
    _submit=_button(controls,"Confirmar orden",_ask_order)
    _retry=_button(controls,"Recuperar orden",_ask_retry)
    _target=_label(column,"Selecciona una casilla para mover.",18)
    _target.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    _status=_label(column,"La autoridad del servidor decide todas las acciones.",18)
    _status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    _confirm=ConfirmationDialog.new()
    _confirm.title="Confirmar orden"
    _confirm.confirmed.connect(_confirmed)
    _confirm.canceled.connect(func(): _pending={})
    add_child(_confirm)
    for option in [_mode,_own,_enemy]:
        option.item_selected.connect(func(_index: int): _actions())
    if _bound():
        _session.changed.connect(_changed)
        _session.operation_result.connect(_result)
        _provider.changed.connect(_changed)
    _changed()

func _label(parent: Control, text_: String, font_size: int) -> Label:
    var label:=Label.new()
    label.text=text_
    label.add_theme_font_size_override("font_size",font_size)
    parent.add_child(label)
    return label

func _button(parent: Control, text_: String, action: Callable) -> Button:
    var button:=Button.new()
    button.text=text_
    button.custom_minimum_size.y=48
    button.pressed.connect(action)
    parent.add_child(button)
    return button

func _bound() -> bool:
    return is_instance_valid(_session) and is_instance_valid(_provider)

func _active() -> bool:
    return _bound() and _provider.has_session() and _session.session_generation()==_generation and _session.selected_match_id()==_id

func _idle() -> bool:
    return _active() and not _session.busy() and not _provider.busy()

func _clear_intent() -> void:
    _pending={}
    _cell=Vector2i(-1,-1)
    _confirm.hide()

func _chosen(option: OptionButton) -> String:
    return str(option.get_item_metadata(option.selected)) if option.selected>=0 else ""

func _render_units() -> void:
    var prior_own:=_chosen(_own)
    var prior_enemy:=_chosen(_enemy)
    _own.clear()
    _enemy.clear()
    for unit in _view.get("units",[]):
        if int(unit["hp"])<=0:
            continue
        var mine: bool=int(unit["faction"])==_seat
        var option:=_own if mine else _enemy
        option.add_item("%s · %d PV · %d,%d" % [Roles.label(unit["role"]),int(unit["hp"]),int(unit["pos"][0])+1,int(unit["pos"][1])+1])
        var index:=option.item_count-1
        option.set_item_metadata(index,unit["id"])
        if unit["id"]==(prior_own if mine else prior_enemy):
            option.select(index)

func _changed() -> void:
    if not _active():
        _clear_intent()
        _view={}
        _canvas.clear()
        _render_units()
        _header.text="Sesión o partida no disponible"
        _status.text="Vuelve al vestíbulo para consultar la partida."
    else:
        var view: Dictionary=_session.current_view()
        if view!=_view:
            _clear_intent()
            _view=view if _canvas.display(view,_seat) else {}
            if _view.is_empty():
                _header.text="Proyección no disponible"
            _render_units()
        if not _view.is_empty():
            _header.text="Revisión %d · %s" % [int(view["revision"]),("Victoria" if int(view["winner"])==_seat else "Derrota") if int(view["winner"])>=0 else ("Tu turno" if int(view["active_seat"])==_seat else "Turno rival")]
    _actions()

func _intent() -> Dictionary:
    return Model.build(_view,_seat,["move","attack","resupply","end_turn"][_mode.selected],_chosen(_own),_chosen(_enemy),_cell) if _mode.selected>=0 else {}

func _actions() -> void:
    var ready:=_idle()
    var can_send: bool=ready and _session.can_order()
    _refresh.disabled=not ready
    _surrender.disabled=not ready or not _session.can_surrender()
    _timeout.visible=_active() and _view.has("deadline_epoch")
    _deadline.visible=_timeout.visible
    _timeout.disabled=not ready or not _session.can_claim_timeout()
    if _deadline.visible:
        _deadline.text="Plazo del turno: "+Time.get_datetime_string_from_unix_time(int(_view["deadline_epoch"]),true)+" UTC · Actualiza para verificar."
    _submit.disabled=not can_send or _intent().is_empty()
    _retry.disabled=not ready or _session.journal_blocked() or _session.pending_order().is_empty()
    _own.disabled=not can_send or _mode.selected==3
    _enemy.visible=_mode.selected==1
    _enemy.disabled=not can_send or not _enemy.visible
    _mode.disabled=not can_send
    match _mode.selected:
        0:
            _target.text="Destino %d, %d" % [_cell.x+1,_cell.y+1] if _cell.x>=0 else "Selecciona una casilla de destino."
        1:
            _target.text="Selecciona un objetivo rival en la lista o en el mapa." if _enemy.item_count else "No hay enemigos visibles."
        2:
            _target.text="Selecciona la unidad que recibirá suministros."
        3:
            _target.text="Las acciones restantes se perderán al ceder el turno."
    if _active() and _session.journal_blocked():
        _status.text="Diario local bloqueado. No se enviarán órdenes nuevas."
    elif _active() and not _session.pending_order().is_empty():
        _status.text="Orden pendiente. Recupera el recibo original; no repitas con otro identificador."

func _selected_cell(cell: Vector2i) -> void:
    if not _active() or not Model.cell_valid(_view,cell):
        return
    _cell=cell
    if _mode.selected==1:
        # Don't attack a previous target after tapping an empty or fogged tile.
        _enemy.select(-1)
        for item in _view.units:
            if item.faction!=_seat and item.hp>0 and item.pos==[cell.x,cell.y]:
                for index in _enemy.item_count:
                    if _enemy.get_item_metadata(index)==item.id:
                        _enemy.select(index)
                        break
                break
    _pending={}
    _confirm.hide()
    _actions()

func _ask_order() -> void:
    if _submit.disabled:
        return
    var intent:=_intent()
    if intent.is_empty():
        return
    _pending={"revision":int(_view["revision"]),"intent":intent}
    var source:=_own.get_item_text(_own.selected) if _own.selected>=0 else ""
    match intent.kind:
        "move":
            _confirm.dialog_text="¿Mover a %d, %d?\n%s" % [_cell.x+1,_cell.y+1,source]
            if _view.fog[_cell.y][_cell.x]!="visible":
                _confirm.dialog_text+="\nEl destino está bajo niebla. Un obstáculo puede detener la marcha y gastar el movimiento."
        "attack":
            _confirm.dialog_text="¿Atacar al objetivo?\nTu unidad · %s\nObjetivo · %s" % [source,_enemy.get_item_text(_enemy.selected)]
        "resupply":
            _confirm.dialog_text="¿Reabastecer esta unidad?\n"+source
        "end_turn":
            _confirm.dialog_text="¿Finalizar el turno y ceder el control al rival?"
    Chrome.style_confirmation(_confirm,"Enviar orden")
    _confirm.popup_centered(Vector2i(520,180))

func _ask_timeout() -> void:
    if _timeout.disabled:
        return
    _pending={"timeout":int(_view["revision"])}
    _confirm.dialog_text="¿Reclamar victoria por inactividad? El servidor comprueba el plazo y la revisión actual."
    Chrome.style_confirmation(_confirm,"Reclamar victoria")
    _confirm.popup_centered(Vector2i(520,180))

func _ask_surrender() -> void:
    if _surrender.disabled:
        return
    _pending={"surrender":int(_view["revision"])}
    _confirm.dialog_text="¿Rendirse? El rival ganará la partida. Esta decisión no se puede deshacer."
    Chrome.style_confirmation(_confirm,"Rendirse","Seguir jugando","danger")
    _confirm.popup_centered(Vector2i(520,180))

func _ask_retry() -> void:
    if _retry.disabled:
        return
    _pending={"retry":_session.pending_order()}
    _confirm.dialog_text="¿Recuperar el recibo de la misma orden pendiente?"
    Chrome.style_confirmation(_confirm,"Recuperar recibo")
    _confirm.popup_centered(Vector2i(520,180))

func _confirmed() -> void:
    var pending:=_pending
    _pending={}
    if not _idle() or pending.is_empty():
        return
    if pending.has("retry"):
        if pending["retry"]==_session.pending_order():
            _sent(_session.retry_order())
    elif pending.has("timeout"):
        if _session.can_claim_timeout() and int(_view.get("revision",-1))==pending["timeout"]:
            _sent(_session.send_order("claim_timeout",{}))
    elif pending.has("surrender"):
        if _session.can_surrender() and int(_view.get("revision",-1))==pending["surrender"]:
            _sent(_session.send_order("surrender",{}))
    elif _session.can_order() and int(_view.get("revision",-1))==pending["revision"] and _intent()==pending["intent"]:
        _sent(_session.send_order(pending["intent"]["kind"],pending["intent"]["args"]))

func _refresh_view() -> void:
    if _idle():
        _sent(_session.refresh_match())

func _sent(ok: bool) -> void:
    _status.text="Comunicando con el servidor…" if ok else "No se pudo iniciar la solicitud."
    _actions()

func _result(operation: String, result: Dictionary) -> void:
    if not _active() or operation not in ["view","submit"]:
        return
    if result.get("ok")==true:
        _status.text="Orden confirmada. Actualizando la posición oficial…" if operation=="submit" else "Estado oficial actualizado."
    else:
        _status.text="Solicitud no completada: "+str(result.get("code","unavailable"))
    _changed()
    if operation=="submit" and (result.get("ok")==true or result.get("code")=="stale_revision"):
        # Let all receipt listeners finish first. Never replay a mutation
        # here or refresh another session after a logout or match change.
        _sync_receipt.call_deferred(int(_view.get("revision",-1)))

func _sync_receipt(prior:int)->void:
    if not is_visible_in_tree() or is_queued_for_deletion() or not _idle():
        return
    if prior!=int(_view.get("revision",-1)) or not _session.pending_order().is_empty() or _session.journal_blocked():
        return
    if not _session.refresh_match():
        _status.text="No se pudo actualizar la partida. Pulsa Actualizar para volver a consultar."
    _actions()

func _back() -> void:
    _clear_intent()
    back_requested.emit()
