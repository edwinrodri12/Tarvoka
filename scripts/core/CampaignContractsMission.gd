extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Escort = preload("res://scripts/core/CampaignEscort.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C21"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const LIMIT := 10
const EXIT := Vector2i(1,4)
const CARGO := Vector2i(8,4)
const EW := "E"
const ALLIES := ["G","R",EW]
const GUARDS := ["X","Y"]
const STATIONS := {"north":Vector2i(6,2),"south":Vector2i(4,5)}
const EVENTS := {
    "north":"CONTRATO: La compañía factura la escolta incluso cuando el cargamento debe esperar.",
    "south":"ANEXO: Al cerrar la ruta civil, el transporte privado cobra un suplemento.",
    "jam":"CONTROL ELECTRÓNICO: La estación permanecerá fuera de servicio durante la próxima respuesta.",
    "alarm":"RADIO: La estación ha comunicado la posición del convoy. Se acerca una patrulla.",
    "delivery":"La carga llegó. La cuadrilla espera una decisión sobre los contratos.",
    "publish":"Se publican los anexos. El consejo deberá explicar por qué cerrar la ruta aumentaba los ingresos.",
    "reserve":"Se conservan los anexos para contrastarlos con más testimonios."
}

static func terrain() -> Array:
    return [
        ["forest","forest","plain","forest","mountain","plain","forest","plain","forest","forest"],
        ["plain","plain","plain","forest","plain","plain","road","road","plain","forest"],
        ["road","road","road","road","road","road","road","road","road","road"],
        ["plain","plain","plain","forest","plain","plain","plain","forest","plain","plain"],
        ["road","road","road","road","road","road","road","road","road","road"],
        ["plain","plain","plain","plain","plain","plain","plain","plain","plain","plain"],
        ["forest","plain","plain","forest","plain","plain","forest","plain","forest","plain"],
        ["forest","forest","mountain","plain","forest","plain","forest","plain","forest","forest"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var map: Array = terrain()
    var units: Array = Logistics.equip_army([
        Roles.make_unit("G",0,Vector2i(8,3),"line"),
        Roles.make_unit("R",0,Vector2i(8,5),"scout"),
        Roles.make_unit(EW,0,Vector2i(7,3),"ew"),
        Roles.make_unit("X",1,Vector2i(4,2),"line"),
        Roles.make_unit("Y",1,Vector2i(5,7),"scout")
    ])
    return {"field":{"units":Turns.begin_turn(units,0),"terrain":map,"faction":0},
        "history":[],"status":"active","turn":1,"failure":"","crew":Escort.start("contract_equipment",CARGO,EXIT,map),
        "charge":3,"jam":"","alarm":"","records":[],"decision":"","events_seen":[]}

static func choice_pending(state: Dictionary) -> bool:
    return state["crew"]["arrived"] and not state["records"].is_empty() and state["decision"].is_empty()

static func _event(state: Dictionary, event: String) -> void:
    if not event in state["events_seen"]:
        state["events_seen"].append(event)

static func _routing(state: Dictionary) -> Array:
    var map: Array = state["field"]["terrain"].duplicate(true)
    if not state["crew"]["arrived"]:
        var cell: Vector2i = state["crew"]["pos"]
        map[cell.y][cell.x] = "water"
    return map

static func reachable(state: Dictionary, id: String) -> Dictionary:
    return Field.reachable(state["field"],id,0,_routing(state)) if state["status"] == "active" else {}

static func markers(state: Dictionary) -> Dictionary:
    return {} if state["crew"]["arrived"] else {state["crew"]["pos"]:"EQUIPOS"}

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func escort_order(id: String, cell: Vector2i) -> String:
    return "escort:%s:%d:%d" % [id,cell.x,cell.y]

static func _move(state: Dictionary, order: String, parts: PackedStringArray, cell: Vector2i) -> bool:
    if order != move_order(parts[1],cell):
        return false
    var field: Dictionary = state["field"]
    var result: Dictionary = Move.move(field["units"],parts[1],cell,0,_routing(state))
    if not result["valid"]:
        return false
    field["units"] = result["units"]
    return true

static func _escort(state: Dictionary, id: String, cell: Vector2i) -> bool:
    var field: Dictionary = state["field"]
    var result: Dictionary = Escort.advance(state["crew"],field["units"],id,0,cell,Maps.at(state,EXIT),field["terrain"])
    if not result["valid"]:
        return false
    state["crew"] = result["convoy"]
    field["units"] = result["units"]
    if state["crew"]["arrived"]:
        _event(state,"delivery")
    return true

static func _electronics(state: Dictionary, action: String, station: String) -> bool:
    var field: Dictionary = state["field"]
    var operator: Dictionary = Field.unit(field,EW)
    if not STATIONS.has(station) or state["charge"] < 1 or not Turns.can_act(operator,0):
        return false
    if Field.distance(operator["pos"],Maps.at(state,STATIONS)[station]) > 2:
        return false
    if action == "listen":
        if station in state["records"] or not state["jam"].is_empty():
            return false
        state["records"].append(station)
        _event(state,station)
    else:
        if not state["jam"].is_empty():
            return false
        state["jam"] = station
        _event(state,"jam")
    state["charge"] -= 1
    field["units"] = Turns.mark_acted(field["units"],EW,0)["units"]
    return true

static func _end(state: Dictionary) -> void:
    var field: Dictionary = state["field"]
    state["alarm"] = ""
    if not state["crew"]["arrived"]:
        for station in STATIONS:
            if station != state["jam"] and Field.distance(state["crew"]["pos"],Maps.at(state,STATIONS)[station]) <= 2:
                state["alarm"] = station
                _event(state,"alarm")
                break
    field["units"] = Turns.begin_turn(field["units"],1)
    var original_map: Array = field["terrain"]
    var route_map: Array = _routing(state)
    for rival in GUARDS:
        if not state["alarm"].is_empty():
            field["terrain"] = route_map
            Field.approach(field,rival,1,state["crew"]["pos"])
            field["terrain"] = original_map
        for target in Field.targets(field,rival,ALLIES):
            if Field.fire(field,rival,target,1):
                break
    field["units"] = Turns.begin_turn(field["units"],0)
    state["crew"] = Escort.begin_turn(state["crew"])
    state["jam"] = ""
    if state["turn"] == Level.limit(state,LIMIT,CHAPTER):
        state["status"] = "lost"
        state["failure"] = "deadline"
    else:
        state["turn"] += 1

static func act(state: Dictionary, command: String) -> Dictionary:
    var denied := {"valid":false,"state":state}
    if state.get("status") != "active":
        return denied
    var next: Dictionary = state.duplicate(true)
    var parts := command.split(":")
    if choice_pending(state):
        if command not in ["publish","reserve"]:
            return denied
        next["decision"] = command
        next["status"] = "won"
        _event(next,command)
    elif command == "end":
        _end(next)
    elif parts.size() == 2 and parts[0] in ["listen","jam"]:
        if not _electronics(next,parts[0],parts[1]):
            return denied
    elif parts.size() == 4 and parts[1] in ALLIES:
        var cell := Vector2i(parts[2].to_int(),parts[3].to_int())
        if parts[0] == "move":
            if not _move(next,command,parts,cell):
                return denied
        elif command != escort_order(parts[1],cell) or not parts[1] in ["G","R"] or not _escort(next,parts[1],cell):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in ["G","R"] and parts[2] in GUARDS:
        if not Field.fire(next["field"],parts[1],parts[2],0):
            return denied
    else:
        return denied
    if next["status"] == "active":
        if not next["crew"]["arrived"] and ["G","R"].all(func(id): return Field.unit(next["field"],id)["hp"] <= 0):
            next["status"] = "lost"
            next["failure"] = "escort"
        elif next["records"].is_empty() and Field.unit(next["field"],EW)["hp"] <= 0:
            next["status"] = "lost"
            next["failure"] = "evidence"
    next["history"].append(command)
    return {"valid":true,"state":next}

static func progress_text(state: Dictionary) -> String:
    var text: String = "Ronda %d/%d · Interferencia: %d cargas · Expedientes %d/2" % [
        state["turn"],Level.limit(state,LIMIT,CHAPTER),state["charge"],state["records"].size()]
    if not state["jam"].is_empty():
        text += "\nInterferencia activa para la próxima respuesta."
    elif not state["alarm"].is_empty():
        text += "\nEl convoy fue detectado en la última ronda."
    return text

static func completed(state: Dictionary) -> bool:
    return state.get("status") == "won" and not encode(state).is_empty()

static func narrative_record(state: Dictionary) -> Dictionary:
    if not completed(state):
        return {}
    var flags := ["c21_equipos_entregados","c21_contratos_recuperados"]
    if state["decision"] == "publish":
        flags.append("c21_contratos_publicados")
    return {"flags":flags,"decision":{"publication":state["decision"],"contracts":state["records"].duplicate()}}

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
