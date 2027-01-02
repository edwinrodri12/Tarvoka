extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Transport = preload("res://scripts/core/CampaignTransport.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C15"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const LIMIT := 10
const SHIP := "D"
const PORT := Vector2i(8,4)
const NORTH_BEACH := Vector2i(8,2)
const SOUTH_BEACH := Vector2i(8,5)
const SQUADS := ["G","R"]
const PATROLS := ["P1","P2"]
const RIVALS := ["C","N"]
const EVENTS := {
    "boarding":"CAPITANÍA: El buque de desembarco está listo. Los patrulleros abrirán la ruta.",
    "first":"MANDO DE COSTA: Primera escuadra en tierra. Asegurad el puerto para recibir la segunda.",
    "landed":"MANDO DE COSTA: Las dos escuadras están en la costa. Tomad el puerto con infantería.",
    "win":"El puerto vuelve a recibir cargas. La guarnición de la ribera ya no depende de una sola carretera."
}

static func terrain() -> Array:
    return [
        ["forest","plain","water","water","water","water","water","water","plain","forest"],
        ["forest","plain","water","water","water","water","water","water","plain","forest"],
        ["road","plain","water","water","water","water","water","water","plain","road"],
        ["road","plain","water","water","plain","plain","water","water","road","plain"],
        ["road","plain","water","water","plain","plain","water","water","road","road"],
        ["road","plain","water","water","water","water","water","water","plain","road"],
        ["forest","plain","water","water","water","water","water","water","forest","plain"],
        ["forest","plain","water","water","water","water","water","water","forest","forest"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var units: Array = Logistics.equip_army([
        Roles.make_unit(SHIP,0,Vector2i(2,4),"landing_ship"),
        Roles.make_unit("G",0,Vector2i(1,4),"line"),
        Roles.make_unit("R",0,Vector2i(1,5),"scout"),
        Roles.make_unit("P1",0,Vector2i(2,2),"patrol"),
        Roles.make_unit("P2",0,Vector2i(3,5),"patrol"),
        Roles.make_unit("C",1,Vector2i(7,3),"patrol"),
        Roles.make_unit("N",1,Vector2i(9,3),"scout")
    ])
    return {"field":{"units":Turns.begin_turn(units,0),"terrain":terrain(),"faction":0},
        "history":[],"status":"active","turn":1,"failure":"","cargo":[],"landed":[],
        "events_seen":[],"ownership":{PORT:1}}

static func choice_pending(_state: Dictionary) -> bool:
    return false

static func _own() -> Array:
    return [SHIP]+SQUADS+PATROLS

static func reachable(state: Dictionary, id: String) -> Dictionary:
    return Field.reachable(state["field"],id,0,state["field"]["terrain"]) if state["status"] == "active" else {}

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func unload_order(cell: Vector2i) -> String:
    return "unload:%d:%d" % [cell.x,cell.y]

static func _move(state: Dictionary, order: String, parts: PackedStringArray) -> bool:
    var cell := Vector2i(parts[2].to_int(),parts[3].to_int())
    if order != move_order(parts[1],cell):
        return false
    var field: Dictionary = state["field"]
    var result: Dictionary = Move.move(field["units"],parts[1],cell,0,field["terrain"])
    if not result["valid"]:
        return false
    field["units"] = result["units"]
    return true

static func _land(state: Dictionary, cell: Vector2i) -> bool:
    if state["cargo"].is_empty():
        return false
    var passenger: String = state["cargo"][0]["id"]
    if not Transport.unload(state["field"],state["cargo"],SHIP,cell):
        return false
    if cell.x >= Maps.at(state,NORTH_BEACH).x and not passenger in state["landed"]:
        state["landed"].append(passenger)
        state["events_seen"].append("first" if state["landed"].size() == 1 else "landed")
    return true

static func _end(state: Dictionary) -> void:
    var field: Dictionary = state["field"]
    Field.occupy(field,state["ownership"],0)
    field["units"] = Turns.begin_turn(field["units"],1)
    var ship: Dictionary = Field.unit(field,SHIP)
    var passage: Vector2i = Maps.at(state,Vector2i(5,2 if ship["pos"].y < Maps.at(state,PORT).y else 5))
    Field.approach(field,"C",1,passage)
    for target in Field.targets(field,"C",[SHIP]+PATROLS):
        if Field.fire(field,"C",target,1):
            break
    Field.approach(field,"N",1,Maps.at(state,PORT))
    for target in Field.targets(field,"N",SQUADS):
        if Field.fire(field,"N",target,1):
            break
    Field.occupy(field,state["ownership"],1)
    field["units"] = Turns.begin_turn(field["units"],0)

static func _resolve(state: Dictionary, ended: bool) -> void:
    var field: Dictionary = state["field"]
    if Field.unit(field,SHIP)["hp"] <= 0:
        state["status"] = "lost"
        state["failure"] = "ship"
        state["cargo"].clear()
    elif SQUADS.any(func(id): return Field.unit(field,id).get("hp",1) <= 0 and not id in state["landed"]):
        state["status"] = "lost"
        state["failure"] = "squads"
    elif state["cargo"].is_empty() and SQUADS.all(func(id): return Field.unit(field,id).get("hp",0) <= 0):
        state["status"] = "lost"
        state["failure"] = "squads"
    elif ended and state["landed"].size() == 2 and state["ownership"][Maps.at(state,PORT)] == 0:
        state["status"] = "won"
        state["events_seen"].append("win")
    elif ended and state["turn"] == Level.limit(state,LIMIT,CHAPTER):
        state["status"] = "lost"
        state["failure"] = "deadline"
    elif ended:
        state["turn"] += 1

static func act(state: Dictionary, order: String) -> Dictionary:
    var denied := {"valid":false,"state":state}
    if state.get("status") != "active":
        return denied
    var next: Dictionary = state.duplicate(true)
    var parts := order.split(":")
    var ended: bool = order == "end"
    if ended:
        _end(next)
    elif parts.size() == 4 and parts[0] == "move" and parts[1] in _own():
        if not _move(next,order,parts):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in _own() and parts[2] in RIVALS:
        if not Field.fire(next["field"],parts[1],parts[2],0):
            return denied
    elif parts.size() == 2 and parts[0] == "embark" and parts[1] in SQUADS:
        if not Transport.embark(next["field"],next["cargo"],SHIP,parts[1],2):
            return denied
        if not "boarding" in next["events_seen"]:
            next["events_seen"].append("boarding")
    elif parts.size() == 3 and parts[0] == "unload":
        var cell := Vector2i(parts[1].to_int(),parts[2].to_int())
        if order != unload_order(cell) or not _land(next,cell):
            return denied
    else:
        return denied
    _resolve(next,ended)
    next["history"].append(order)
    return {"valid":true,"state":next}

static func progress_text(state: Dictionary) -> String:
    return "Ronda %d/%d · A bordo %d/2 · Desembarcadas %d/2" % [
        state["turn"],Level.limit(state,LIMIT,CHAPTER),state["cargo"].size(),state["landed"].size()]

static func completed(state: Dictionary) -> bool:
    return state.get("status") == "won" and not encode(state).is_empty()

static func narrative_record(state: Dictionary) -> Dictionary:
    if not completed(state):
        return {}
    var flags := ["c15_desembarco_completo","c15_puerto_abierto"]
    var escorted: bool = PATROLS.all(func(id): return Field.unit(state["field"],id)["hp"] > 0)
    if escorted:
        flags.append("c15_escolta_intacta")
    return {"flags":flags,"decision":{"escorts_survived":escorted}}

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
