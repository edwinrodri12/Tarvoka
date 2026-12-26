extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C17"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const LIMIT := 10
const RELAY := Vector2i(5,2)
const EXTRACT := Vector2i(1,5)
const PAD := Vector2i(1,2)
const DRONE := "D"
const SCOUT := "R"
const GUARD := "G"
const AA := "A"
const FRAGMENTS := {"north":Vector2i(7,1),"south":Vector2i(7,5)}
const EVENTS := {
    "restore":"ÓNIX: Repetidor operativo. Hay una transmisión en el noreste y otra sobre la ribera sur.",
    "north":"REGISTRO: El repetidor detectó un corte antes de recibir la alarma militar.",
    "south":"REGISTRO: Los equipos civiles intentaron restablecer el canal en medio del apagón.",
    "win":"Los registros salen del valle. La secuencia completa sigue sin conocerse."
}

static func terrain() -> Array:
    return [
        ["forest","plain","plain","forest","mountain","plain","forest","plain","plain","plain"],
        ["forest","plain","forest","plain","mountain","plain","forest","plain","plain","forest"],
        ["road","road","road","road","road","road","road","road","plain","plain"],
        ["forest","plain","plain","forest","mountain","water","plain","forest","plain","plain"],
        ["road","road","road","plain","mountain","water","plain","plain","plain","forest"],
        ["road","road","road","road","road","road","road","plain","plain","forest"],
        ["forest","plain","plain","forest","mountain","water","forest","plain","plain","plain"],
        ["forest","forest","mountain","plain","plain","water","plain","forest","forest","mountain"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var units: Array = Logistics.equip_army([
        Roles.make_unit(DRONE,0,PAD,"uav_recon"),
        Roles.make_unit(SCOUT,0,Vector2i(2,4),"scout"),
        Roles.make_unit(GUARD,0,Vector2i(2,5),"line"),
        Roles.make_unit(AA,1,Vector2i(9,0),"mobile_aa"),
        Roles.make_unit("N",1,Vector2i(8,6),"line")
    ])
    units[0]["fuel"] = 30
    var field: Dictionary = Visibility.update_exploration({
        "units":Turns.begin_turn(units,0),"terrain":terrain(),"faction":0,"fog_enabled":true,
        "economy":{"modern":true,"credits":[0,0],"sites":[{"kind":"drone_center","owner":0,"pos":PAD}]}
    })
    return {"field":field,"history":[],"status":"active","turn":1,"failure":"","restored":false,
        "fragments":[],"events_seen":[]}

static func choice_pending(_state: Dictionary) -> bool:
    return false

static func observed(state: Dictionary) -> Dictionary:
    var field: Dictionary = state["field"]
    var sight: Dictionary = Visibility.sight_snapshot(field,0)
    return {"field":Visibility.observed_state(field,0),"visible":sight["visible"],"explored":sight["explored"]}

static func discovered_markers(state: Dictionary) -> Dictionary:
    var explored: Dictionary = Visibility.explored_cells(state["field"],0)
    var markers := {}
    for id in FRAGMENTS:
        var cell: Vector2i = Maps.at(state,FRAGMENTS)[id]
        if explored.has(cell) and not id in state["fragments"]:
            markers[cell] = "REGISTRO"
    return markers

static func reachable(state: Dictionary, id: String) -> Dictionary:
    if state["status"] != "active":
        return {}
    var field: Dictionary = Visibility.observed_state(state["field"],0)
    var moves: Dictionary = Field.reachable(field,id,0,field["terrain"])
    var visible: Dictionary = Visibility.visible_cells(state["field"],0)
    for cell in moves.keys():
        if not visible.has(cell):
            moves.erase(cell)
    return moves

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func _move(state: Dictionary, parts: PackedStringArray, order: String) -> bool:
    var cell := Vector2i(parts[2].to_int(),parts[3].to_int())
    if order != move_order(parts[1],cell) or not reachable(state,parts[1]).has(cell):
        return false
    var field: Dictionary = state["field"]
    var result: Dictionary = Move.move(field["units"],parts[1],cell,0,field["terrain"])
    if not result["valid"]:
        return false
    field["units"] = result["units"]
    state["field"] = Visibility.update_exploration_owned(field)
    return true

static func _restore(state: Dictionary) -> bool:
    var field: Dictionary = state["field"]
    var scout: Dictionary = Field.unit(field,SCOUT)
    if state["restored"] or not Turns.can_act(scout,0) or scout["pos"] != Maps.at(state,RELAY):
        return false
    field["units"] = Turns.mark_acted(field["units"],SCOUT,0)["units"]
    state["restored"] = true
    state["events_seen"].append("restore")
    return true

static func _scan(state: Dictionary, fragment: String) -> bool:
    var field: Dictionary = state["field"]
    var scout: Dictionary = Field.unit(field,DRONE)
    if not state["restored"] or not FRAGMENTS.has(fragment) or fragment in state["fragments"] or not Turns.can_act(scout,0):
        return false
    var cell: Vector2i = Maps.at(state,FRAGMENTS)[fragment]
    if not Visibility.visible_cells(field,0).has(cell) or Field.distance(scout["pos"],cell) > 1:
        return false
    field["units"] = Turns.mark_acted(field["units"],DRONE,0)["units"]
    state["fragments"].append(fragment)
    state["events_seen"].append(fragment)
    return true

static func _exit(state: Dictionary) -> bool:
    var field: Dictionary = state["field"]
    var scout: Dictionary = Field.unit(field,SCOUT)
    var drone: Dictionary = Field.unit(field,DRONE)
    if state["fragments"].size() != FRAGMENTS.size() or scout["pos"] != Maps.at(state,EXTRACT) or drone["pos"] != Maps.at(state,PAD):
        return false
    state["status"] = "won"
    state["events_seen"].append("win")
    return true

static func _end(state: Dictionary) -> void:
    var field: Dictionary = Logistics.apply_turn_upkeep(state["field"])
    field["units"] = Turns.begin_turn(field["units"],1)
    if Visibility.is_unit_visible(field,1,DRONE):
        Field.fire(field,AA,DRONE,1,false)
    for target in Field.targets(field,"N",[SCOUT,GUARD]):
        if Visibility.is_unit_visible(field,1,target) and Field.fire(field,"N",target,1):
            break
    field["units"] = Turns.begin_turn(field["units"],0)
    state["field"] = Visibility.update_exploration_owned(field)
    if Field.unit(field,DRONE)["hp"] <= 0:
        state["status"] = "lost"
        state["failure"] = "air"
    elif Field.unit(field,SCOUT)["hp"] <= 0:
        state["status"] = "lost"
        state["failure"] = "scout"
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
    if order == "end":
        _end(next)
    elif order == "restore":
        if not _restore(next):
            return denied
    elif order == "extract":
        if not _exit(next):
            return denied
    elif parts.size() == 4 and parts[0] == "move" and parts[1] in [DRONE,SCOUT,GUARD]:
        if not _move(next,parts,order):
            return denied
    elif parts.size() == 2 and parts[0] == "scan":
        if not _scan(next,parts[1]):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in [SCOUT,GUARD] and parts[2] in ["N",AA]:
        if not Visibility.is_unit_visible(state["field"],0,parts[2]) or not Field.fire(next["field"],parts[1],parts[2],0):
            return denied
        next["field"] = Visibility.update_exploration_owned(next["field"])
        if Field.unit(next["field"],SCOUT)["hp"] <= 0:
            next["status"] = "lost"
            next["failure"] = "scout"
    else:
        return denied
    next["history"].append(order)
    return {"valid":true,"state":next}

static func progress_text(state: Dictionary) -> String:
    return "Ronda %d/%d · Registro %d/2 · Dron %d combustible" % [
        state["turn"],Level.limit(state,LIMIT,CHAPTER),state["fragments"].size(),Field.unit(state["field"],DRONE)["fuel"]]

static func completed(state: Dictionary) -> bool:
    return state.get("status") == "won" and not encode(state).is_empty()

static func narrative_record(state: Dictionary) -> Dictionary:
    if not completed(state):
        return {}
    return {"flags":["c17_repetidor_recuperado","c17_fragmentos_recuperados"],"decision":{}}

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
