extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C25"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const LIMIT := 8
const NORTH := Vector2i(1,1)
const SOUTH := Vector2i(1,6)
const HELO := "H"
const AA := "A"
const TRUCK := "T"
const BATTERY := "Q"
const ALLIES := [HELO,AA,TRUCK,"G"]
const DRONES := {"N1":[Vector2i(9,1),Vector2i(7,1),Vector2i(5,1),Vector2i(3,1),NORTH],
    "N2":[Vector2i(9,6),Vector2i(7,6),Vector2i(5,6),Vector2i(3,6),SOUTH]}
const EVENTS := {
    "standard":"CONTROL: No llegaron refuerzos del oeste. El camión solo tiene la carga prevista.",
    "reinforced":"CONTROL: Personal recuperado de la retaguardia preparó dos reservas más de combustible para el corredor.",
    "supply":"LOGÍSTICA: Reabastecimiento confirmado. La carga del camión sigue siendo finita.",
    "south":"CONTROL: Segundo dron aproximándose por el corredor sur.",
    "win":"Ambos corredores quedan abiertos. Los equipos civiles pueden volver a cruzar."
}

static func terrain() -> Array:
    return [
        ["forest","plain","forest","mountain","forest","plain","plain","forest","plain","mountain"],
        ["road","road","road","road","road","road","road","road","road","road"],
        ["plain","road","road","road","road","road","plain","forest","plain","plain"],
        ["forest","plain","road","plain","road","plain","plain","plain","forest","plain"],
        ["road","road","road","road","road","road","road","road","road","road"],
        ["forest","plain","road","road","plain","plain","forest","plain","plain","forest"],
        ["road","road","road","road","road","road","road","road","road","road"],
        ["mountain","forest","plain","forest","plain","forest","plain","forest","plain","mountain"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var units: Array = Logistics.equip_army([
        Roles.make_unit(HELO,0,Vector2i(2,4),"attack_heli"),
        Roles.make_unit(AA,0,Vector2i(3,2),"mobile_aa"),
        Roles.make_unit(TRUCK,0,Vector2i(2,3),"logistics"),
        Roles.make_unit("G",0,Vector2i(4,5),"line"),
        Roles.make_unit(BATTERY,1,Vector2i(6,4),"mobile_aa"),
        Roles.make_unit("N1",1,DRONES["N1"][0],"fpv"),
        Roles.make_unit("N2",1,DRONES["N2"][0],"fpv")
    ])
    units[0]["ammo"] = 1
    units[1]["ammo"] = 1
    units[2]["supply_ammo"] = 6
    units[2]["supply_fuel"] = 8
    return {"field":{"units":Turns.begin_turn(units,0),"terrain":terrain(),"faction":0,"winner":-1,
        "economy":{"modern":true,"credits":[0,0],"sites":[{"kind":"airbase","pos":Vector2i(2,4),"owner":0,"produced_turn":-1}]}},
        "history":[],"status":"active","turn":1,"failure":"","kit":"","air_steps":{"N1":0,"N2":0},
        "events_seen":[],"supplied":[]}

static func begin(reinforced: bool) -> Dictionary:
    return act(start(),"reinforced" if reinforced else "standard")["state"]

static func choice_pending(_state: Dictionary) -> bool:
    return false

static func reachable(state: Dictionary, id: String) -> Dictionary:
    return Field.reachable(state["field"],id,0,state["field"]["terrain"]) if state["status"] == "active" else {}

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func _move(state: Dictionary, command: String, parts: PackedStringArray) -> bool:
    var cell := Vector2i(parts[2].to_int(),parts[3].to_int())
    if command != move_order(parts[1],cell):
        return false
    var field: Dictionary = state["field"]
    var result: Dictionary = Move.move(field["units"],parts[1],cell,0,field["terrain"])
    if not result["valid"]:
        return false
    field["units"] = result["units"]
    return true

static func _supply(state: Dictionary, id: String) -> bool:
    var result: Dictionary = Logistics.resupply(state["field"],id)
    if not result.get("valid",false) or result.get("source_id") != TRUCK:
        return false
    state["field"] = result["state"]
    if not id in state["supplied"]:
        state["supplied"].append(id)
    if not "supply" in state["events_seen"]:
        state["events_seen"].append("supply")
    return true

static func _flight(state: Dictionary, id: String) -> bool:
    var field: Dictionary = state["field"]
    if Field.unit(field,id)["hp"] <= 0 or (id == "N2" and state["turn"] < 3):
        return true
    var path: Array = Maps.at(state,DRONES)[id]
    var step: int = state["air_steps"][id]+1
    var result: Dictionary = Move.move(field["units"],id,path[step],1,field["terrain"])
    if result["valid"]:
        field["units"] = result["units"]
        state["air_steps"][id] = step
    return state["air_steps"][id] < path.size()-1

static func _round(state: Dictionary) -> void:
    var field: Dictionary = Logistics.apply_turn_upkeep(state["field"])
    state["field"] = field
    field["units"] = Turns.begin_turn(field["units"],1)
    if state["turn"] == 3:
        state["events_seen"].append("south")
    if not _flight(state,"N1") or not _flight(state,"N2"):
        state["status"] = "lost"
        state["failure"] = "breach"
        return
    Field.fire(field,BATTERY,HELO,1)
    field["units"] = Turns.begin_turn(field["units"],0)
    if Field.unit(field,AA)["hp"] <= 0 or Field.unit(field,HELO)["hp"] <= 0:
        state["status"] = "lost"
        state["failure"] = "defense"
    elif [BATTERY,"N1","N2"].all(func(id): return Field.unit(field,id)["hp"] <= 0):
        state["status"] = "won"
        state["events_seen"].append("win")
    elif state["turn"] == Level.limit(state,LIMIT,CHAPTER):
        state["status"] = "lost"
        state["failure"] = "deadline"
    else:
        state["turn"] += 1

static func act(state: Dictionary, order: String) -> Dictionary:
    var denied := {"valid":false,"state":state}
    if state.get("status") != "active":
        return denied
    var next: Dictionary = state.duplicate(true)
    var parts := order.split(":")
    if state["kit"].is_empty():
        if not order in ["standard","reinforced"]:
            return denied
        next["kit"] = order
        if order == "reinforced":
            Field.unit(next["field"],TRUCK)["supply_fuel"] += 2
        next["events_seen"].append(order)
    elif order == "end":
        _round(next)
    elif parts.size() == 4 and parts[0] == "move" and parts[1] in ALLIES:
        if not _move(next,order,parts):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in ALLIES and parts[2] in [BATTERY,"N1","N2"]:
        if not Field.fire(next["field"],parts[1],parts[2],0):
            return denied
    elif parts.size() == 2 and parts[0] == "supply" and parts[1] in [AA,HELO]:
        if not _supply(next,parts[1]):
            return denied
    else:
        return denied
    next["history"].append(order)
    return {"valid":true,"state":next}

static func progress_text(state: Dictionary) -> String:
    var field: Dictionary = state["field"]
    return "Ronda %d/%d · Helicóptero: %d disparos · Antiaéreo: %d disparos\nReserva del camión: %d" % [
        state["turn"],Level.limit(state,LIMIT,CHAPTER),Field.unit(field,HELO)["ammo"],Field.unit(field,AA)["ammo"],Field.unit(field,TRUCK)["supply_ammo"]]

static func completed(state: Dictionary) -> bool:
    return state.get("status") == "won" and not encode(state).is_empty()

static func narrative_record(state: Dictionary) -> Dictionary:
    if not completed(state):
        return {}
    return {"flags":["c25_corredores_aereos_defendidos"],"decision":{"support":state["kit"],"field_supply":state["supplied"].duplicate()}}

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act,true)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act,true)
