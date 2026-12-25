extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Escort = preload("res://scripts/core/CampaignEscort.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C24"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const LIMIT := 7
const GROUP := Vector2i(6,4)
const EXIT := Vector2i(1,4)
const SAM := "S"
const ALLIES := ["G","R","B",SAM]
const REAR := ["G","R"]
const HOSTILES := ["N","P","A"]
const FLIGHT: Array[Vector2i] = [Vector2i(8,1),Vector2i(6,2),Vector2i(3,2),Vector2i(2,3)]
const EVENTS := {
    "air":"RADIO: La batería cubre la retirada. El helicóptero ya no puede cerrar la salida.",
    "rescued":"RADIO: El grupo de retaguardia salió por el corredor oeste.",
    "win":"La retaguardia se reúne con la columna. Perdimos el terreno y recuperamos al personal.",
    "defeat":"El relevo no llegó. El puesto se pierde y el mando ordena reagruparse al oeste. El expediente continúa."
}

static func terrain() -> Array:
    return [
        ["mountain","forest","forest","plain","mountain","plain","forest","plain","forest","mountain"],
        ["forest","plain","plain","forest","plain","plain","forest","plain","plain","forest"],
        ["road","road","road","road","road","road","road","road","road","road"],
        ["plain","plain","plain","plain","forest","plain","plain","forest","plain","plain"],
        ["road","road","road","road","road","road","road","road","road","road"],
        ["plain","plain","plain","plain","plain","plain","plain","plain","plain","plain"],
        ["forest","plain","forest","plain","forest","plain","forest","plain","forest","plain"],
        ["forest","mountain","forest","plain","forest","plain","forest","plain","forest","forest"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var map: Array = terrain()
    var units: Array = Logistics.equip_army([
        Roles.make_unit("G",0,Vector2i(6,5),"line"),
        Roles.make_unit("R",0,Vector2i(7,4),"scout"),
        Roles.make_unit("B",0,Vector2i(6,3),"bulwark"),
        Roles.make_unit(SAM,0,Vector2i(3,3),"sam"),
        Roles.make_unit("N",1,Vector2i(9,3),"line"),
        Roles.make_unit("P",1,Vector2i(9,5),"piercer"),
        Roles.make_unit("A",1,FLIGHT[0],"attack_heli")
    ])
    return {"field":{"units":Turns.begin_turn(units,0),"terrain":map,"faction":0},
        "history":[],"status":"active","turn":1,"failure":"","flight":0,
        "crew":Escort.start("rear_guard",GROUP,EXIT,map),"events_seen":[]}

static func choice_pending(_state: Dictionary) -> bool:
    return false

static func _route(state: Dictionary) -> Array:
    var map: Array = state["field"]["terrain"].duplicate(true)
    if not state["crew"]["arrived"]:
        var cell: Vector2i = state["crew"]["pos"]
        map[cell.y][cell.x] = "water"
    return map

static func reachable(state: Dictionary, id: String) -> Dictionary:
    return Field.reachable(state["field"],id,0,_route(state)) if state["status"] == "active" else {}

static func markers(state: Dictionary) -> Dictionary:
    return {} if state["crew"]["arrived"] else {state["crew"]["pos"]:"RETAGUARDIA"}

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func escort_order(id: String, cell: Vector2i) -> String:
    return "escort:%s:%d:%d" % [id,cell.x,cell.y]

static func _move(state: Dictionary, order: String, id: String, cell: Vector2i) -> bool:
    if order != move_order(id,cell):
        return false
    var field: Dictionary = state["field"]
    var result: Dictionary = Move.move(field["units"],id,cell,0,_route(state))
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
        state["events_seen"].append("rescued")
    return true

static func _end(state: Dictionary) -> void:
    var field: Dictionary = state["field"]
    field["units"] = Turns.begin_turn(field["units"],1)
    var step: int = state["flight"]+1
    if step < FLIGHT.size():
        var motion: Dictionary = Move.move(field["units"],"A",Maps.at(state,FLIGHT)[step],1,field["terrain"])
        if motion["valid"]:
            field["units"] = motion["units"]
            state["flight"] = step
    var original: Array = field["terrain"]
    field["terrain"] = _route(state)
    Field.approach(field,"N",1,Maps.at(state,Vector2i(7,3)) if state["turn"] < 4 else Maps.at(state,Vector2i(4,3)))
    Field.approach(field,"P",1,Maps.at(state,Vector2i(7,5)) if state["turn"] < 3 else Maps.at(state,Vector2i(6,5)))
    field["terrain"] = original
    for rival in HOSTILES:
        for target in Field.targets(field,rival,ALLIES):
            if Field.fire(field,rival,target,1):
                break
    field["units"] = Turns.begin_turn(field["units"],0)
    state["crew"] = Escort.begin_turn(state["crew"])

static func _defeat(state: Dictionary, reason: String) -> void:
    state["status"] = "lost"
    state["failure"] = reason
    state["events_seen"].append("defeat")

static func _withdraw(state: Dictionary, id: String) -> bool:
    var actor: Dictionary = Field.unit(state["field"],id)
    if actor["hp"] <= 0 or Field.distance(actor["pos"],Maps.at(state,EXIT)) > 2:
        return false
    if state["crew"]["arrived"]:
        state["status"] = "won"
        state["events_seen"].append("win")
        return true
    if state["turn"] < 3:
        return false
    _defeat(state,"withdrawn")
    return true

static func act(state: Dictionary, order: String) -> Dictionary:
    var denied := {"valid":false,"state":state}
    if state.get("status") != "active":
        return denied
    var parts := order.split(":")
    var next: Dictionary = state.duplicate(true)
    var field: Dictionary = next["field"]
    if order == "end":
        _end(next)
        if state["turn"] == Level.limit(state,LIMIT,CHAPTER):
            _defeat(next,"deadline")
        else:
            next["turn"] += 1
    elif parts.size() == 4 and parts[1] in ALLIES:
        var cell := Vector2i(parts[2].to_int(),parts[3].to_int())
        if parts[0] == "move":
            if not _move(next,order,parts[1],cell):
                return denied
        elif order != escort_order(parts[1],cell) or not parts[1] in REAR or not _escort(next,parts[1],cell):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in ALLIES and parts[2] in HOSTILES:
        if not Field.fire(field,parts[1],parts[2],0):
            return denied
        if parts[2] == "A" and Field.unit(field,"A")["hp"] <= 0:
            next["events_seen"].append("air")
    elif parts.size() == 2 and parts[0] == "withdraw" and parts[1] in REAR:
        if not _withdraw(next,parts[1]):
            return denied
    else:
        return denied
    if next["status"] == "active" and REAR.all(func(id): return Field.unit(field,id)["hp"] <= 0):
        _defeat(next,"rearguard")
    next["history"].append(order)
    return {"valid":true,"state":next}

static func progress_text(state: Dictionary) -> String:
    return "Ronda %d/%d · Retaguardia %s" % [state["turn"],Level.limit(state,LIMIT,CHAPTER),"a salvo" if state["crew"]["arrived"] else "en el corredor"]

static func completed(state: Dictionary) -> bool:
    return state.get("status") in ["won","lost"] and not encode(state).is_empty()

static func narrative_record(state: Dictionary) -> Dictionary:
    if not completed(state):
        return {}
    var flags := ["c24_retirada_registrada"]
    if state["crew"]["arrived"]:
        flags.append("c24_retaguardia_rescatada")
    if state["status"] == "lost":
        flags.append("c24_derrota_registrada")
    return {"flags":flags,"decision":{"tactical_result":state["status"],"rear_guard_saved":state["crew"]["arrived"]}}

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
