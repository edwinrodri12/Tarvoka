extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C13"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const LIMIT := 8
const WORKSHOP := Vector2i(1,4)
const CONSOLE := Vector2i(3,2)
const REFINERY := Vector2i(6,4)
const AA := "AA"
const AIR := "D"
const TRUCK := "C"
const INFANTRY := ["G","R"]
const TANK_FUEL := 8
const AIR_PATH: Array[Vector2i] = [Vector2i(8,1),Vector2i(7,2),Vector2i(6,2),Vector2i(5,3),REFINERY]
const EVENTS := {
    "tank":"TALLER: El tanque está reacondicionado. Sale en la próxima ronda con ocho puntos de combustible.",
    "aa":"CONTROL: La batería de la refinería vuelve a operar. El dron se aproxima desde el noreste.",
    "intercept":"CONTROL: La batería interceptó el dron antes de que alcanzara la refinería.",
    "supply":"LOGÍSTICA: El tanque ha recibido los suministros del camión. El depósito sigue siendo finito.",
    "win":"OPERACIONES: La refinería está bajo control y el personal puede volver a trabajar."
}

static func terrain() -> Array:
    return [
        ["mountain","forest","forest","plain","forest","water","forest","plain","forest","mountain"],
        ["forest","plain","plain","forest","plain","water","plain","plain","plain","forest"],
        ["plain","road","road","road","road","road","road","road","plain","forest"],
        ["forest","plain","plain","forest","plain","water","plain","plain","forest","plain"],
        ["road","road","road","road","road","road","road","road","road","road"],
        ["forest","plain","plain","forest","plain","water","plain","plain","forest","plain"],
        ["forest","plain","road","road","plain","water","plain","forest","plain","plain"],
        ["forest","mountain","forest","plain","forest","water","forest","plain","forest","mountain"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var units: Array = Logistics.equip_army([
        Roles.make_unit("G",0,Vector2i(2,4),"line"),
        Roles.make_unit("R",0,Vector2i(2,3),"scout"),
        Roles.make_unit(TRUCK,0,Vector2i(1,5),"logistics"),
        Roles.make_unit(AA,0,Vector2i(3,3),"mobile_aa"),
        Roles.make_unit("N",1,Vector2i(7,4),"line"),
        Roles.make_unit("P",1,Vector2i(8,5),"piercer"),
        Roles.make_unit(AIR,1,AIR_PATH[0],"fpv")
    ])
    units[2]["supply_ammo"] = 2
    units[2]["supply_fuel"] = 8
    var economy := {"credits":[Economy.cost("tank"),0],"turn":0,"next_unit":1,"modern":true,
        "sites":[{"kind":"armor_plant","pos":WORKSHOP,"owner":0,"produced_turn":-1}]}
    return {"field":{"units":Turns.begin_turn(units,0),"terrain":terrain(),"faction":0,"winner":-1,"economy":economy},
        "history":[],"status":"active","turn":1,"drone_step":0,"failure":"","tank":"","air_defense":false,
        "events_seen":[],"ownership":{REFINERY:1}}

static func choice_pending(_state: Dictionary) -> bool:
    return false

static func _player_units(state: Dictionary) -> Array:
    return INFANTRY+[TRUCK] if state["tank"].is_empty() else INFANTRY+[TRUCK,state["tank"]]

static func reachable(state: Dictionary, id: String) -> Dictionary:
    if state["status"] != "active" or not id in _player_units(state):
        return {}
    return Field.reachable(state["field"],id,0,state["field"]["terrain"])

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func _event(state: Dictionary, id: String) -> void:
    if not id in state["events_seen"]:
        state["events_seen"].append(id)

static func _buy(state: Dictionary) -> bool:
    if not state["tank"].is_empty():
        return false
    var result: Dictionary = Economy.purchase(state["field"],Maps.at(state,WORKSHOP),"tank")
    if not result["valid"]:
        return false
    state["field"] = result["state"]
    state["tank"] = result["unit_id"]
    Field.unit(state["field"],state["tank"])["fuel"] = TANK_FUEL
    _event(state,"tank")
    return true

static func _movement(state: Dictionary, command: String, parts: PackedStringArray) -> bool:
    var cell := Vector2i(parts[2].to_int(),parts[3].to_int())
    if command != move_order(parts[1],cell):
        return false
    var field: Dictionary = state["field"]
    var result: Dictionary = Move.move(field["units"],parts[1],cell,0,field["terrain"])
    if not result["valid"]:
        return false
    field["units"] = result["units"]
    return true

static func _activate(state: Dictionary, id: String) -> bool:
    if state["air_defense"]:
        return false
    var field: Dictionary = state["field"]
    var actor: Dictionary = Field.unit(field,id)
    if not Turns.can_act(actor,0) or actor["pos"] != Maps.at(state,CONSOLE):
        return false
    field["units"] = Turns.mark_acted(field["units"],id,0)["units"]
    state["air_defense"] = true
    _event(state,"aa")
    return true

static func _resupply(state: Dictionary, id: String) -> bool:
    if id != state["tank"] or id.is_empty():
        return false
    var result: Dictionary = Logistics.resupply(state["field"],id)
    if not result.get("valid",false) or result.get("source_id") != TRUCK:
        return false
    state["field"] = result["state"]
    _event(state,"supply")
    return true

static func _air_phase(state: Dictionary) -> void:
    var field: Dictionary = state["field"]
    var drone: Dictionary = Field.unit(field,AIR)
    if drone["hp"] <= 0 or state["turn"] < 2:
        return
    var step: int = state["drone_step"]+1
    if step >= AIR_PATH.size():
        return
    var flight: Dictionary = Move.move(field["units"],AIR,Maps.at(state,AIR_PATH)[step],1,field["terrain"])
    if flight["valid"]:
        field["units"] = flight["units"]
        state["drone_step"] = step
    if state["air_defense"] and Field.fire(field,AA,AIR,0,false) and Field.unit(field,AIR)["hp"] <= 0:
        _event(state,"intercept")
    drone = Field.unit(field,AIR)
    if drone["hp"] > 0 and drone["pos"] == Maps.at(state,REFINERY):
        state["status"] = "lost"
        state["failure"] = "refinery"

static func _round(state: Dictionary) -> void:
    var field: Dictionary = state["field"]
    Field.occupy(field,state["ownership"],0)
    field["units"] = Turns.begin_turn(field["units"],1)
    _air_phase(state)
    if state["status"] == "lost":
        return
    for id in ["N","P"]:
        for target in Field.targets(field,id,_player_units(state)+[AA]):
            if Field.fire(field,id,target,1):
                break
    Field.occupy(field,state["ownership"],1)
    field["units"] = Turns.begin_turn(field["units"],0)
    field["economy"]["turn"] += 1
    var refinery_secured: bool = field["units"].any(func(unit): return unit["faction"] == 0 and unit["pos"] == Maps.at(state,REFINERY) and Economy.can_capture(unit))
    if refinery_secured and state["ownership"][Maps.at(state,REFINERY)] == 0 and Field.unit(field,AIR)["hp"] == 0 and not state["tank"].is_empty():
        state["status"] = "won"
        _event(state,"win")
    elif state["turn"] == Level.limit(state,LIMIT,CHAPTER):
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
    if command == "end":
        _round(next)
    elif command == "fabricate":
        if not _buy(next):
            return denied
    elif parts.size() == 4 and parts[0] == "move" and parts[1] in _player_units(state):
        if not _movement(next,command,parts):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in _player_units(state) and parts[2] in ["N","P"]:
        if not Field.fire(next["field"],parts[1],parts[2],0):
            return denied
    elif parts.size() == 2 and parts[0] == "aa" and parts[1] in INFANTRY:
        if not _activate(next,parts[1]):
            return denied
    elif parts.size() == 2 and parts[0] == "supply":
        if not _resupply(next,parts[1]):
            return denied
    else:
        return denied
    if next["status"] == "active" and INFANTRY.all(func(id): return Field.unit(next["field"],id)["hp"] <= 0):
        next["status"] = "lost"
        next["failure"] = "infantry"
    next["history"].append(command)
    return {"valid":true,"state":next}

static func progress_text(state: Dictionary) -> String:
    var defense: String = "operativa" if state["air_defense"] else "apagada"
    return "Ronda %d/%d · Defensa aérea %s\nTaller %d créditos" % [
        state["turn"],Level.limit(state,LIMIT,CHAPTER),defense,state["field"]["economy"]["credits"][0]]

static func earned_profiles(state: Dictionary) -> Array:
    return ["G09"] if state.get("status") == "won" and not encode(state).is_empty() else []

static func narrative_flags(state: Dictionary) -> Array:
    if earned_profiles(state).is_empty():
        return []
    return ["c13_refineria_intacta","c13_dron_interceptado"]

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
