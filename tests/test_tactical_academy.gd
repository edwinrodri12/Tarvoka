extends SceneTree

const Practice = preload("res://scripts/ui/OrderPractice.gd")
const Vision = preload("res://scripts/core/Visibility.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func _check(ok: bool, label: String) -> void:
    if not ok:
        failures += 1
        push_error("ACADEMIA: "+label)

func _tap(drill: Practice, cell: Vector2i) -> void:
    drill.board.tap_tactical_cell(cell)
    drill._refresh()

func _coordinate(drill: Practice, cell: Vector2i) -> void:
    drill.column_picker.select(cell.x)
    drill.row_picker.select(cell.y)
    drill._refresh_coordinate()

func _move(drill: Practice, origin: Vector2i, destination: Vector2i) -> void:
    _tap(drill,origin)
    _tap(drill,destination)
    _check(not drill.confirm.disabled,"previsualización de movimiento")
    drill._confirm()

func _next(drill: Practice, expected: int) -> bool:
    _check(drill.completed and not drill.next_lesson.disabled,"lección desbloqueada")
    drill.next_lesson.pressed.emit()
    var ok := drill.lesson == expected and not drill.completed and not drill.board.campaign_locked
    _check(ok,"transición a lección %d" % expected)
    return ok

func _run() -> void:
    var host := Control.new()
    root.add_child(host)
    var drill := Practice.new()
    root.add_child(drill)
    drill.start(host,true)
    var board := drill.board
    _check(not board.ai_enabled and not board.autosave_enabled,"sesión desechable")
    _check(drill.next_lesson.disabled,"avance inicial bloqueado")
    drill.next_lesson.pressed.emit()
    _check(drill.lesson == Practice.MOVE,"no se salta la práctica")
    _check(not drill.coordinate_panel.visible,"control alternativo opcional")
    drill.coordinate_toggle.button_pressed=true
    _check(drill.coordinate_panel.visible,"control por casillas visible")
    _coordinate(drill,Vector2i(1,2))
    _check(drill.coordinate_info.text.contains("Aliado A"),"identidad textual de unidad")
    drill.coordinate_action.pressed.emit()
    _check(board.selected_id=="A","selección alternativa real")
    _check(drill.action_feedback.visible and not drill.action_feedback.text.is_empty(),"retroalimentación textual")
    _coordinate(drill,Vector2i(2,2))
    _check(drill.coordinate_info.text.contains("Destino válido"),"alcance textual")
    var before_preview: Dictionary = board.state.duplicate(true)
    drill.coordinate_action.pressed.emit()
    _check(board.pending_order.get("kind")=="move" and board.state==before_preview,"previsualización alternativa no consume acción")
    drill.confirm.pressed.emit()
    _check(drill.completed and drill.coordinate_action.disabled,"movimiento completo y entrada bloqueada")
    if not _next(drill,Practice.COMBAT):
        quit(1)
        return

    var initial: Dictionary = board.state.duplicate(true)
    _move(drill,Vector2i(1,2),Vector2i(2,2))
    _check(not drill.completed and board.selected_id=="A","mover no basta para superar combate")
    _check(drill.heading.text=="ATACA AL RIVAL","instrucción de combate tras movimiento")
    _tap(drill,Vector2i(3,2))
    _check(board.pending_order.get("kind")=="attack","ataque legal preparado")
    var prepared: Dictionary = board.state.duplicate(true)
    drill._cancel()
    _check(board.state==prepared and not drill.completed,"cancelación sin daño")
    _tap(drill,Vector2i(3,2))
    drill._confirm()
    _check(drill.completed and int(board.state["units"][1]["hp"]) < int(initial["units"][1]["hp"]),"ataque real")
    _check(int(board.state["units"][0]["hp"]) < int(initial["units"][0]["hp"]),"contraataque real")
    var final: Dictionary = board.state.duplicate(true)
    drill._confirm()
    _check(board.state==final,"confirmación duplicada inocua")
    if not _next(drill,Practice.FOG):
        quit(1)
        return

    _check(not Vision.is_unit_visible(board.state,0,"X"),"contacto inicialmente oculto")
    _coordinate(drill,Vector2i(5,2))
    _check(not drill.coordinate_info.text.contains("Rival X"),"coordenadas no revelan contacto oculto")
    _check(drill.coordinate_info.text.contains("Sin explorar") or drill.coordinate_info.text.contains("Fuera de visión"),"estado textual de niebla")
    _move(drill,Vector2i(1,2),Vector2i(4,2))
    _check(drill.completed and Vision.is_unit_visible(board.state,0,"X"),"descubrimiento mediante movimiento")
    _check(drill.coordinate_info.text.contains("Rival X"),"contacto textual visible tras explorar")
    if not _next(drill,Practice.CAPTURE):
        quit(1)
        return

    var balance := int(board.state["economy"]["credits"][0])
    _check(drill.special.disabled and board.state["economy"]["sites"][2]["owner"]==-1,"captura aún no disponible")
    _check(drill.confirm.get_index()<drill.special.get_index(),"primero se confirma el movimiento")
    _move(drill,Vector2i(2,4),Vector2i(3,4))
    _check(not drill.completed and not drill.special.disabled,"infantería ocupa ciudad neutral")
    _check(drill.special.get_index()<drill.confirm.get_index() and drill.confirm.get_index()+1==drill.cancel.get_index(),"y después lo primero es cerrar el turno")
    _check(drill.heading.text=="CIERRA EL TURNO","instrucción de captura según fase")
    _check(board.state["economy"]["sites"][2]["owner"]==-1,"no captura antes de cerrar turno")
    drill.special.pressed.emit()
    var site: Dictionary = Economy.site_at(board.state.economy, Practice.CAPTURE_CITY)
    _check(not drill.completed and site.owner == -1, "primer turno conserva la propiedad neutral")
    _check(Economy.capture_left(site, 0, "A") == 10 and board.state.economy.credits[0] == balance + 100, "progreso real e ingreso sin la ciudad")
    _check(drill.instruction.text.contains("Quedan 10 de 20 puntos"), "instrucción sobre el segundo cierre")
    balance = int(board.state.economy.credits[0])
    drill.special.pressed.emit()
    _check(drill.completed and Economy.site_at(board.state.economy, Practice.CAPTURE_CITY).owner == 0, "captura 20/20 al cerrar el segundo turno")
    _check(int(board.state["economy"]["credits"][0])==balance+200,"ingresos reales al turno siguiente")
    if not _next(drill,Practice.PRODUCTION):
        quit(1)
        return

    var count := int(board.state["units"].size())
    balance = int(board.state["economy"]["credits"][0])
    _check(drill.special.disabled,"producción sin taller seleccionado rechazada")
    _check(drill.special.get_index()<drill.confirm.get_index(),"lo que pide la lección está a la vista")
    _tap(drill,Vector2i(0,3))
    _check(not drill.special.disabled and not drill.cancel.disabled,"taller disponible y cancelable")
    _coordinate(drill,Vector2i(0,3))
    _check(drill.coordinate_info.text.contains("Cuartel · Aliada"),"instalación textual")
    drill._cancel()
    _check(drill.special.disabled and board.selected_factory_pos==Vector2i(-1,-1),"cancelar taller no gasta créditos")
    _check(int(board.state["economy"]["credits"][0])==balance,"cancelación conserva presupuesto")
    _tap(drill,Vector2i(0,3))
    drill.special.pressed.emit()
    _check(drill.completed and board.state["units"].size()==count+1,"recluta real")
    _check(int(board.state["economy"]["credits"][0])==balance-Economy.cost("line"),"precio real")
    _check(bool(board.state["units"].back()["acted"]),"sin acción en turno de compra")
    if not _next(drill,Practice.SUPPLY):
        quit(1)
        return

    balance = int(board.state["economy"]["credits"][0])
    _check(drill.special.disabled,"servicio sin selección rechazado")
    _tap(drill,Vector2i(0,1))
    _check(not drill.special.disabled,"suministro desde instalación propia")
    drill.special.pressed.emit()
    _check(drill.completed and int(board.state["units"][0]["ammo"])==Logistics.ammo_capacity("tank"),"munición repuesta")
    _check(int(board.state["units"][0]["fuel"])==Logistics.fuel_capacity("tank"),"combustible repuesto")
    _check(int(board.state["economy"]["credits"][0])<balance,"servicio pagado")
    if not _next(drill,Practice.CARGO):
        quit(1)
        return
    _check(drill.special.disabled and drill.cargo.is_empty(),"embarque exige selección")
    _tap(drill,Vector2i(1,2))
    _check(not drill.special.disabled,"escuadra adyacente disponible")
    drill.special.pressed.emit()
    _check(not drill.completed and drill.cargo.size()==1 and Field.unit(board.state,"G").is_empty(),"embarque real sin duplicación")
    _move(drill,Vector2i(2,2),Practice.CARRIER_TARGET)
    _check(not drill.completed and drill.cargo.size()==1,"mover transporte no completa práctica")
    if board.selected_id!="A":
        _tap(drill,Practice.CARRIER_TARGET)
    _check(not drill.special.disabled,"desembarque disponible")
    drill.special.pressed.emit()
    _check(drill.completed and drill.cargo.is_empty() and Field.unit(board.state,"G").get("pos")==Practice.LANDING_TARGET,"desembarque real")
    _check(bool(Field.unit(board.state,"G").get("acted",false)),"desembarco consume acción")
    if not _next(drill,Practice.ELECTRONIC):
        quit(1)
        return
    _check(drill.electronic_state["charge"]==3 and drill.special.disabled,"apoyo requiere especialista")
    _tap(drill,Vector2i(7,3))
    _check(not drill.special.disabled,"estación dentro del alcance")
    drill.special.pressed.emit()
    _check(drill.electronic_state["records"]==["north"] and drill.electronic_state["charge"]==2,"escucha de campaña real")
    _check(bool(Field.unit(board.state,"E").get("acted",false)) and not drill.completed,"una acción por ronda")
    drill.special.pressed.emit()
    _check(drill.electronic_state["turn"]==2 and not bool(Field.unit(board.state,"E").get("acted",true)),"cierre real de ronda")
    _tap(drill,Vector2i(7,3))
    drill.special.pressed.emit()
    _check(drill.completed and drill.electronic_state["jam"]=="north" and drill.electronic_state["charge"]==1,"interferencia de campaña real")
    _check(not drill.next_lesson.visible,"sin siguiente lección ficticia")
    drill.previous_lesson.pressed.emit()
    _check(drill.lesson==Practice.CARGO and not drill.completed and drill.cargo.is_empty() and board.fixed_support_id.is_empty(),"repaso aislado y órdenes normales restauradas")
    drill._advance()
    _check(drill.lesson==Practice.ELECTRONIC and not drill.completed and drill.electronic_state["charge"]==3,"regreso al progreso desbloqueado")
    _tap(drill,Vector2i(7,3))
    var fixed: Dictionary = board.state.duplicate(true)
    _check(board.legal_action_hints()["moves"].is_empty() and board.legal_action_hints()["attacks"].is_empty(),"sin alcance de órdenes normales en apoyo")
    _tap(drill,Vector2i(7,2))
    _tap(drill,Vector2i(7,2))
    _check(board.state==fixed and board.pending_order.is_empty() and drill.confirm.disabled,"toques normales no desvían la práctica")
    _check(not board._commit_order({"unit_id":"E","cell":Vector2i(7,2),"kind":"move","target_id":""}),"confirmación directa denegada")
    _coordinate(drill,Vector2i(7,2))
    _check(not drill.coordinate_info.text.contains("Destino válido"),"coordenadas sin falsa oferta de movimiento")
    drill.coordinate_action.pressed.emit()
    _check(board.state==fixed and board.selected_id=="E" and not drill.special.disabled and drill.electronic_state["charge"]==3,"apoyo sigue disponible tras toques ajenos")
    drill._reset()
    _check(drill.board.state==drill.electronic_board_baseline and not board.campaign_locked,"reinicio de escenario")
    drill.stop()
    await process_frame
    _check(drill.board==null and not is_instance_valid(board),"liberación del tablero")
    drill.start(host,false)
    _check(drill.lesson==Practice.MOVE and drill.next_lesson.disabled and not drill.coordinate_panel.visible,"nueva visita desde cero")
    drill.stop()
    await process_frame
    drill.free()
    host.free()
    if failures==0:
        print("PASS tactical academy: eight real lessons, reaction, fog, capture, income, production, resupply, cargo, support, cancellation, replay and cleanup")
    quit(int(failures>0))
