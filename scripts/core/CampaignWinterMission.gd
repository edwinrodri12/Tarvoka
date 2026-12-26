extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Escort = preload("res://scripts/core/CampaignEscort.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C19"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const LIMIT := 12
const CARGO_POS := Vector2i(7,4)
const TRUCK := "T"
const ESCORTS := ["G","R"]
const PLAYERS := ["G","R",TRUCK]
const RIVALS := ["E","H"]
const ROUTES := {
    "rail":[CARGO_POS,Vector2i(6,4),Vector2i(5,4),Vector2i(4,4),Vector2i(3,4),Vector2i(2,4),Vector2i(1,4)],
    "forest":[CARGO_POS,Vector2i(7,5),Vector2i(6,5),Vector2i(6,6),Vector2i(5,6),
        Vector2i(4,6),Vector2i(3,6),Vector2i(2,6),Vector2i(1,6)]
}
const EVENTS := {
    "rail":"RED CIVIL: El ramal del centro está abierto. Es más corto, pero el enemigo domina la ladera norte.",
    "forest":"RED CIVIL: El desvío de los guardabosques añade dos tramos. Usad los corredores despejados.",
    "supply":"LOGÍSTICA: La escolta recibió munición del camión.",
    "win":"Los alimentos llegan al valle. Los vecinos despejan el andén con sus propias palas."
}

static func terrain() -> Array:
    return [
        ["mountain","forest","forest","plain","mountain","plain","forest","plain","forest","mountain"],
        ["forest","plain","plain","plain","forest","plain","forest","plain","plain","forest"],
        ["plain","plain","road","road","road","road","plain","forest","plain","forest"],
        ["forest","plain","plain","plain","plain","plain","plain","plain","plain","forest"],
        ["road","road","road","road","road","road","road","road","road","road"],
        ["forest","plain","plain","plain","plain","plain","plain","plain","plain","forest"],
        ["forest","plain","plain","plain","plain","plain","plain","plain","forest","plain"],
        ["mountain","plain","plain","plain","plain","plain","plain","plain","forest","forest"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var units: Array = Logistics.equip_army([
        Roles.make_unit("G",0,Vector2i(7,3),"line"),
        Roles.make_unit("R",0,Vector2i(8,4),"scout"),
        Roles.make_unit(TRUCK,0,Vector2i(8,5),"logistics"),
        Roles.make_unit("E",1,Vector2i(5,2),"line"),
        Roles.make_unit("H",1,Vector2i(3,2),"artillery")
    ])
    units[2]["supply_ammo"] = 12
    units[2]["supply_fuel"] = 6
    return {"field":{"units":Turns.begin_turn(units,0),"terrain":terrain(),"faction":0,"weather":"snow","winner":-1,
        "economy":{"modern":true,"credits":[0,0],"sites":[]}},
        "history":[],"status":"active","turn":1,"failure":"","route":"","step":0,"convoy":{},
        "events_seen":[]}

static func choice_pending(state: Dictionary) -> bool:
    return state["route"].is_empty()

static func _routing(state: Dictionary) -> Array:
    var map: Array = state["field"]["terrain"].duplicate(true)
    if not state["convoy"].get("arrived",false):
        var cell: Vector2i = state["convoy"].get("pos",Maps.at(state,CARGO_POS))
        map[cell.y][cell.x] = "water"
    return map

static func reachable(state: Dictionary, id: String) -> Dictionary:
    return Field.reachable(state["field"],id,0,_routing(state)) if state["status"] == "active" else {}

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func escort_order(id: String, cell: Vector2i) -> String:
    return "escort:%s:%d:%d" % [id,cell.x,cell.y]

static func markers(state: Dictionary) -> Dictionary:
    if state["convoy"].get("arrived",false):
        return {}
    var marker: Vector2i = state["convoy"].get("pos",Maps.at(state,CARGO_POS))
    var result := {marker:"CARGA"}
    if not choice_pending(state):
        var route: Array = Maps.at(state,ROUTES)[state["route"]]
        result[route.back()] = "SALIDA"
        result[route[state["step"]+1]] = "TRAMO"
    return result

static func _escort(state: Dictionary, id: String, cell: Vector2i) -> bool:
    var route: Array = Maps.at(state,ROUTES)[state["route"]]
    var index: int = state["step"]+1
    if cell != route[index]:
        return false
    var field: Dictionary = state["field"]
    var advance: Dictionary = Escort.advance(state["convoy"],field["units"],id,0,cell,route.back(),
        field["terrain"],[],field["weather"])
    if not advance["valid"]:
        return false
    state["convoy"] = advance["convoy"]
    field["units"] = advance["units"]
    state["step"] = index
    if advance["convoy"]["arrived"]:
        state["status"] = "won"
        state["events_seen"].append("win")
    return true

static func _move(state: Dictionary, command: String, parts: PackedStringArray, cell: Vector2i) -> bool:
    if command != move_order(parts[1],cell):
        return false
    var field: Dictionary = state["field"]
    var result: Dictionary = Move.move(field["units"],parts[1],cell,0,_routing(state),field["weather"])
    if not result["valid"]:
        return false
    field["units"] = result["units"]
    return true

static func _service(state: Dictionary, recipient: String) -> bool:
    if not recipient in ESCORTS:
        return false
    var result: Dictionary = Logistics.resupply(state["field"],recipient)
    if not result.get("valid",false) or result.get("source_id") != TRUCK:
        return false
    state["field"] = result["state"]
    if not "supply" in state["events_seen"]:
        state["events_seen"].append("supply")
    return true

static func _round(state: Dictionary) -> void:
    var field: Dictionary = state["field"]
    field["units"] = Turns.begin_turn(field["units"],1)
    for rival in RIVALS:
        for target in Field.targets(field,rival,PLAYERS):
            if Field.fire(field,rival,target,1):
                break
    field["units"] = Turns.begin_turn(field["units"],0)
    state["convoy"] = Escort.begin_turn(state["convoy"])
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
        if not ROUTES.has(command):
            return denied
        next["route"] = command
        next["convoy"] = Escort.start("provisions",Maps.at(state,CARGO_POS),Maps.at(state,ROUTES)[command].back(),next["field"]["terrain"])
        next["events_seen"].append(command)
    elif command == "end":
        _round(next)
    elif parts.size() == 4 and parts[1] in PLAYERS:
        var cell := Vector2i(parts[2].to_int(),parts[3].to_int())
        if parts[0] == "move":
            if not _move(next,command,parts,cell):
                return denied
        elif command != escort_order(parts[1],cell) or not parts[1] in ESCORTS or not _escort(next,parts[1],cell):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in ESCORTS and parts[2] in RIVALS:
        if not Field.fire(next["field"],parts[1],parts[2],0):
            return denied
    elif parts.size() == 2 and parts[0] == "supply":
        if not _service(next,parts[1]):
            return denied
    else:
        return denied
    if next["status"] == "active" and ESCORTS.all(func(id): return Field.unit(next["field"],id)["hp"] <= 0):
        next["status"] = "lost"
        next["failure"] = "escort"
    next["history"].append(command)
    return {"valid":true,"state":next}

static func progress_text(state: Dictionary) -> String:
    var length: int = 0 if choice_pending(state) else Maps.at(state,ROUTES)[state["route"]].size()-1
    return "Ronda %d/%d · Nieve · Carga %d/%d tramos" % [state["turn"],Level.limit(state,LIMIT,CHAPTER),state["step"],length]

static func completed(state: Dictionary) -> bool:
    return state.get("status") == "won" and not encode(state).is_empty()

static func narrative_record(state: Dictionary) -> Dictionary:
    if not completed(state):
        return {}
    return {"flags":["c19_alimentos_entregados"],"decision":{"route":state["route"],"used_field_supply":"supply" in state["events_seen"]}}

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
