extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C08"
const LIMIT := 7
const NORTH := Vector2i(3,2)
const SOUTH := Vector2i(4,5)
const VALLEY := Vector2i(6,4)
const EXIT := Vector2i(0,4)
const PLAYER := ["B","G1","G2","V1"]
const RIVALS := {"R1":NORTH,"R2":SOUTH,"R3":SOUTH,"R4":NORTH,"W1":SOUTH}
const EVENTS := {
    "orders":"OFICIAL: El general exige que mostremos fuerza en el valle. ¿Avanzamos o mantenemos el cordón?",
    "hold":"COMANDANCIA: Proteged ambos accesos. La sección tiene orden de no entrar al valle.",
    "advance":"COMANDANCIA: Desplegad una unidad en el valle. La vanguardia rival cubrirá su flanco.",
    "pivot":"OBSERVACIÓN: La vanguardia rival se ha apartado del acceso sur para cubrir el valle.",
    "win_hold":"La sección sostuvo el paso y dejó abierta la retirada. El general exige una explicación.",
    "win_advance":"El paso resistió. La maniobra en el valle ya circula en los partes fronterizos."
}

static func terrain() -> Array:
    return [
        ["forest","forest","mountain","mountain","mountain","water","mountain","mountain","forest","forest"],
        ["forest","plain","plain","forest","forest","water","mountain","plain","plain","forest"],
        ["road","road","road","forest","road","road","road","forest","plain","plain"],
        ["mountain","plain","forest","mountain","plain","water","plain","forest","plain","plain"],
        ["road","road","road","road","road","forest","plain","plain","plain","road"],
        ["forest","plain","plain","forest","forest","road","road","road","road","road"],
        ["forest","forest","plain","mountain","plain","water","plain","plain","plain","forest"],
        ["forest","mountain","forest","plain","mountain","water","plain","mountain","forest","forest"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var units: Array = Logistics.equip_army([
        Roles.make_unit("B",0,Vector2i(4,4),"bulwark"),
        Roles.make_unit("G1",0,NORTH,"line"),
        Roles.make_unit("G2",0,Vector2i(3,5),"line"),
        Roles.make_unit("R1",1,Vector2i(8,2),"piercer"),
        Roles.make_unit("R2",1,Vector2i(8,5),"line"),
        Roles.make_unit("R3",1,Vector2i(9,4),"scout"),
        Roles.make_unit("R4",1,Vector2i(9,1),"scout")
    ])
    return {"field":{"units":Turns.begin_turn(units,0),"terrain":terrain(),"faction":0},
        "history":[],"status":"active","turn":1,"failure":"","order":"","pivot":false,
        "events_seen":[],"ownership":{NORTH:0,SOUTH:0}}

static func _tiles(state: Dictionary) -> Array:
    var map: Array = state["field"]["terrain"]
    if state["order"] == "advance":
        return map
    var restricted: Array = map.duplicate(true)
    restricted[Maps.at(state,VALLEY).y][Maps.at(state,VALLEY).x] = "water"
    return restricted

static func reachable(state: Dictionary, id: String) -> Dictionary:
    if state["status"] != "active":
        return {}
    return Field.reachable(state["field"],id,0,_tiles(state))

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func _end_round(state: Dictionary) -> void:
    Field.occupy(state["field"],state["ownership"],0)
    var field: Dictionary = state["field"]
    field["units"] = Turns.begin_turn(field["units"],1)
    for id in Maps.present(state,RIVALS):
        var goal: Vector2i = Maps.at(state,RIVALS)[id]
        if id == "R3" and state["pivot"]:
            goal = Maps.at(state,Vector2i(8,3))
        Field.approach(field,id,1,goal)
        for target in Field.targets(field,id,Maps.present(state,PLAYER)):
            if Field.fire(field,id,target,1):
                break
    Field.occupy(field,state["ownership"],1)
    field["units"] = Turns.begin_turn(field["units"],0)

static func _resolve(state: Dictionary) -> void:
    if state["ownership"][Maps.at(state,NORTH)] == 1 and state["ownership"][Maps.at(state,SOUTH)] == 1:
        state["status"] = "lost"
        state["failure"] = "passes"
    elif Maps.present(state,PLAYER).all(func(id): return Field.unit(state["field"],id)["hp"] <= 0):
        state["status"] = "lost"
        state["failure"] = "army"
    elif state["turn"] == LIMIT:
        var exit_blocked: bool = state["field"]["units"].any(func(unit): return unit["hp"] > 0 and unit["pos"] == Maps.at(state,EXIT))
        if state["ownership"][Maps.at(state,NORTH)] == 0 and state["ownership"][Maps.at(state,SOUTH)] == 0 and not exit_blocked:
            state["status"] = "won"
            state["events_seen"].append("win_advance" if state["pivot"] else "win_hold")
        else:
            state["status"] = "lost"
            state["failure"] = "deadline"
    else:
        state["turn"] += 1
        if state["turn"] == 3:
            state["events_seen"].append("orders")

static func _move(state: Dictionary, parts: PackedStringArray, command: String) -> bool:
    var destination := Vector2i(parts[2].to_int(),parts[3].to_int())
    var id: String = parts[1]
    if command != move_order(id,destination):
        return false
    if destination == Maps.at(state,VALLEY) and state["order"] != "advance":
        return false
    var field: Dictionary = state["field"]
    var moved: Dictionary = Move.move(field["units"],id,destination,0,_tiles(state))
    if not moved["valid"]:
        return false
    field["units"] = moved["units"]
    if destination == Maps.at(state,VALLEY) and not state["pivot"]:
        state["pivot"] = true
        state["events_seen"].append("pivot")
    return true

static func act(state: Dictionary, command: String) -> Dictionary:
    var denied := {"valid":false,"state":state}
    if state.get("status") != "active":
        return denied
    var parts := command.split(":")
    var next: Dictionary = state.duplicate(true)
    if choice_pending(state):
        if command not in ["hold","advance"]:
            return denied
        next["order"] = command
        next["events_seen"].append(command)
    elif command == "end":
        _end_round(next)
        _resolve(next)
    elif parts.size() == 4 and parts[0] == "move" and parts[1] in PLAYER:
        if not _move(next,parts,command):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in PLAYER and RIVALS.has(parts[2]):
        if not Field.fire(next["field"],parts[1],parts[2],0):
            return denied
    else:
        return denied
    next["history"].append(command)
    return {"valid":true,"state":next}

static func choice_pending(state: Dictionary) -> bool:
    return state["turn"] >= 3 and state["order"].is_empty()

static func progress_text(state: Dictionary) -> String:
    var north: String = "Ámbar" if state["ownership"][Maps.at(state,NORTH)] == 0 else "rival"
    var south: String = "Ámbar" if state["ownership"][Maps.at(state,SOUTH)] == 0 else "rival"
    return "Ronda %d/%d · Norte %s · Sur %s" % [state["turn"],LIMIT,north,south]

static func available_unlocks(state: Dictionary) -> Array:
    return ["G06"] if state.get("status") == "won" and not encode(state).is_empty() else []

static func narrative_flags(state: Dictionary) -> Array:
    if available_unlocks(state).is_empty():
        return []
    return ["c08_orden_ejecutada" if state["pivot"] else "c08_orden_contestada"]

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
