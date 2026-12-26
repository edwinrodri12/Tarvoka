extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C09"
const LIMIT := 6
const DEPOT := Vector2i(3,4)
const EXIT := Vector2i(0,4)
const CONVOY := Vector2i(7,2)
const LAUNCHER := "L"
const PLAYERS := ["G","R","B",LAUNCHER,"V1"]
const ENEMIES := {"T":Vector2i(4,4),"P":DEPOT,"E":DEPOT,"W1":Vector2i(4,3)}
const EVENTS := {
    "signal":"RADIO: La matrícula coincide con el convoy de rescate de Escarlata. Hay un blindado armado por otra ruta.",
    "withdraw":"COMANDANCIA: Nada de fuego preventivo. Replegad al lanzador y cubrid el depósito. Responded solo si os atacan.",
    "defend":"COMANDANCIA: Autorizo fuego contra la sección que se aproxima. Dejad en paz al convoy de rescate.",
    "withdrawal":"El personal salió por el camino oeste. La comandancia conserva abierto el canal de evacuación.",
    "win_hold":"El depósito queda bajo control. El parte confirma que la sección armada no era el convoy."
}

static func terrain() -> Array:
    return [
        ["mountain","forest","forest","plain","plain","water","plain","forest","plain","plain"],
        ["forest","plain","plain","forest","plain","water","plain","forest","plain","plain"],
        ["plain","plain","road","road","road","road","road","plain","plain","forest"],
        ["forest","plain","plain","forest","plain","water","plain","plain","forest","plain"],
        ["road","road","road","road","road","road","road","road","road","road"],
        ["plain","forest","plain","forest","plain","water","plain","forest","forest","plain"],
        ["forest","plain","road","road","plain","water","plain","road","road","road"],
        ["plain","forest","plain","mountain","plain","water","forest","plain","plain","mountain"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var units: Array = Logistics.equip_army([
        Roles.make_unit("G",0,Vector2i(3,3),"line"),
        Roles.make_unit("R",0,Vector2i(3,2),"scout"),
        Roles.make_unit("B",0,Vector2i(4,4),"bulwark"),
        Roles.make_unit(LAUNCHER,0,Vector2i(2,4),"artillery"),
        Roles.make_unit("T",1,Vector2i(8,4),"bulwark"),
        Roles.make_unit("P",1,Vector2i(8,5),"piercer"),
        Roles.make_unit("E",1,Vector2i(9,4),"line")
    ])
    return {"field":{"units":Turns.begin_turn(units,0),"terrain":terrain(),"faction":0},
        "history":[],"status":"active","turn":1,"failure":"","order":"","events_seen":[],
        "opening_fire":false,"ownership":{DEPOT:0}}

static func choice_pending(state: Dictionary) -> bool:
    return state["turn"] >= 2 and state["order"].is_empty()

static func reachable(state: Dictionary, id: String) -> Dictionary:
    if state["status"] != "active":
        return {}
    var cells: Dictionary = Field.reachable(state["field"],id,0,state["field"]["terrain"])
    cells.erase(Maps.at(state,CONVOY))
    return cells

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func _move(state: Dictionary, order: String, parts: PackedStringArray) -> bool:
    var destination := Vector2i(parts[2].to_int(),parts[3].to_int())
    if order != move_order(parts[1],destination) or destination == Maps.at(state,CONVOY):
        return false
    var field: Dictionary = state["field"]
    var result: Dictionary = Move.move(field["units"],parts[1],destination,0,field["terrain"])
    if not result["valid"]:
        return false
    field["units"] = result["units"]
    return true

static func _route_open(field: Dictionary, launcher: Dictionary) -> bool:
    if launcher["pos"] == Maps.at(field,EXIT):
        return true
    var blocked: Array[Vector2i] = []
    var friendly: Array[Vector2i] = []
    for item in field["units"]:
        if item["hp"] <= 0 or item["id"] == LAUNCHER:
            continue
        if item["faction"] == 0:
            friendly.append(item["pos"])
        else:
            blocked.append(item["pos"])
    return Rules.reachable(launcher["pos"],field["terrain"].size()*field["terrain"][0].size(),field["terrain"],blocked,"ground",false,friendly).has(Maps.at(field,EXIT))

static func _end_round(state: Dictionary) -> void:
    var field: Dictionary = state["field"]
    Field.occupy(field,state["ownership"],0)
    field["units"] = Turns.begin_turn(field["units"],1)
    for id in Maps.present(state,ENEMIES):
        Field.approach(field,id,1,Maps.at(state,ENEMIES)[id])
        for target in Field.targets(field,id,Maps.present(state,PLAYERS)):
            if Field.fire(field,id,target,1,not state["order"].is_empty()):
                break
    Field.occupy(field,state["ownership"],1)
    field["units"] = Turns.begin_turn(field["units"],0)
    var launcher: Dictionary = Field.unit(field,LAUNCHER)
    if state["ownership"][Maps.at(state,DEPOT)] == 1:
        state["status"] = "lost"
        state["failure"] = "depot"
    elif launcher["hp"] <= 0:
        state["status"] = "lost"
        state["failure"] = "launcher"
    elif state["turn"] == LIMIT:
        if not _route_open(field,launcher) or (state["order"] == "withdraw" and launcher["pos"] != Maps.at(state,EXIT)):
            state["status"] = "lost"
            state["failure"] = "retreat"
        else:
            state["status"] = "won"
            state["events_seen"].append("withdrawal" if state["order"] == "withdraw" else "win_hold")
    else:
        state["turn"] += 1
        if choice_pending(state):
            state["events_seen"].append("signal")

static func act(state: Dictionary, command: String) -> Dictionary:
    var denied := {"valid":false,"state":state}
    if state.get("status") != "active":
        return denied
    var parts := command.split(":")
    var next: Dictionary = state.duplicate(true)
    if choice_pending(state):
        if command not in ["withdraw","defend"]:
            return denied
        next["order"] = command
        next["events_seen"].append(command)
    elif command == "end":
        _end_round(next)
    elif parts.size() == 4 and parts[0] == "move" and parts[1] in PLAYERS:
        if not _move(next,command,parts):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in PLAYERS and ENEMIES.has(parts[2]):
        if state["order"] != "defend" or not Field.fire(next["field"],parts[1],parts[2],0):
            return denied
        next["opening_fire"] = true
    else:
        return denied
    next["history"].append(command)
    return {"valid":true,"state":next}

static func range_overlay(state: Dictionary, id: String, pending: Vector2i) -> Dictionary:
    var launcher: Dictionary = Field.unit(state["field"],LAUNCHER)
    if id != LAUNCHER or not Turns.can_act(launcher,0) or not Logistics.can_fire(launcher):
        return {}
    var origin: Vector2i = launcher["pos"]
    if reachable(state,id).has(pending):
        origin = pending
    var cells := {}
    var dims: Vector2i = Rules.map_size(state["field"]["terrain"])
    for y in range(dims.y):
        for x in range(dims.x):
            var cell := Vector2i(x,y)
            var distance: int = Field.distance(origin,cell)
            if distance >= launcher["attack_min_range"] and distance <= launcher["attack_range"]:
                cells[cell] = true
    return cells

static func progress_text(state: Dictionary) -> String:
    return "Ronda %d/%d · Depósito bajo control" % [state["turn"],LIMIT]

static func available_unlocks(state: Dictionary) -> Array:
    return ["G11"] if state.get("status") == "won" and not encode(state).is_empty() else []

static func narrative_flags(state: Dictionary) -> Array:
    if available_unlocks(state).is_empty():
        return []
    var flags := ["c09_deposito_defendido"]
    if state["opening_fire"]:
        flags.append("c09_fuego_preventivo")
    return flags

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
