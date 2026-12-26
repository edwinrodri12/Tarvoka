extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Transport = preload("res://scripts/core/CampaignTransport.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C11"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const LIMIT := 8
const BRIDGE := Vector2i(4,3)
const CONTROL := Vector2i(5,3)
const WEST := Vector2i(3,3)
const APC := "A"
const GUARD := "G"
const SCOUT := "R"
# Since the third edition (CampaignMaps) a launcher covers the crossing, an
# ambulance has to reach the town and the rival sends a vehicle in round three.
const LAUNCHER := "V1"
const AMBULANCE := "V2"
const TOWN := Vector2i(9,2)
const PLAYERS := [APC,GUARD,SCOUT,LAUNCHER,AMBULANCE]
const ARMOR := "W1"
const ARRIVAL := 3
const RIVALS := {"N":Vector2i(6,3),"P":Vector2i(6,5),ARMOR:Vector2i(6,3)}
const EVENTS := {
    "embark":"OPERACIONES: La primera escuadra está a bordo. Solo la infantería desembarcada puede controlar el puesto.",
    "unload":"OPERACIONES: La escuadra ha desembarcado. El transporte cubrirá la retirada.",
    "choose":"COMANDANCIA: Podemos sostener el puente o inutilizarlo. Si lo destruimos, los suministros deberán tomar el vado.",
    "hold":"COMANDANCIA: Proteged el control oriental. Las ambulancias todavía necesitan el puente.",
    "open":"SANIDAD: La ambulancia sale hacia el pueblo. Nadie le dispara, pero necesita el camino libre. Conservad el control oriental.",
    "armor":"OPERACIONES: Un vehículo rival sube por la carretera del sur. Llegará en esta ronda.",
    "cut":"COMANDANCIA: Replegaos a la ribera occidental. El equipo del control oeste inutilizará el puente cuando quede libre.",
    "cut_done":"OPERACIONES: Puente inutilizado. El vado meridional tiene paso lento.",
    "win_hold":"El puente queda abierto. Tras el despliegue militar pasan las primeras ambulancias.",
    "win_cut":"El cruce queda inutilizado. Los convoyes deberán recorrer la ribera y buscar el vado."
}

static func terrain() -> Array:
    return [
        ["forest","plain","mountain","forest","water","plain","forest","mountain","plain","plain"],
        ["forest","plain","plain","forest","water","plain","forest","plain","plain","forest"],
        ["plain","road","road","road","water","forest","plain","plain","forest","plain"],
        ["road","road","road","road","road","road","road","forest","plain","plain"],
        ["plain","plain","plain","forest","water","plain","plain","forest","plain","plain"],
        ["forest","plain","plain","forest","plain","forest","plain","road","road","road"],
        ["plain","forest","plain","forest","water","forest","plain","forest","plain","plain"],
        ["forest","plain","forest","mountain","water","plain","forest","plain","forest","plain"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var units: Array = Logistics.equip_army([
        Roles.make_unit(APC,0,Vector2i(1,3),"apc"),
        Roles.make_unit(GUARD,0,Vector2i(1,2),"line"),
        Roles.make_unit(SCOUT,0,Vector2i(2,3),"scout"),
        Roles.make_unit("N",1,Vector2i(8,3),"line"),
        Roles.make_unit("P",1,Vector2i(9,5),"piercer")
    ])
    return {"field":{"units":Turns.begin_turn(units,0),"terrain":terrain(),"faction":0},
        "history":[],"cargo":[],"status":"active","turn":1,"failure":"","decision":"",
        "events_seen":[],"delivered":false,"bridge_intact":true,"ownership":{CONTROL:1}}

static func reachable(state: Dictionary, id: String) -> Dictionary:
    if state["status"] != "active":
        return {}
    return Field.reachable(state["field"],id,0,state["field"]["terrain"])

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func unload_order(cell: Vector2i) -> String:
    return "unload:%d:%d" % [cell.x,cell.y]

static func _position(parts: PackedStringArray, offset: int) -> Vector2i:
    return Vector2i(parts[offset].to_int(),parts[offset+1].to_int())

static func _event(state: Dictionary, id: String) -> void:
    if not id in state["events_seen"]:
        state["events_seen"].append(id)

static func _move(state: Dictionary, command: String, parts: PackedStringArray) -> bool:
    var destination: Vector2i = _position(parts,2)
    if command != move_order(parts[1],destination):
        return false
    var field: Dictionary = state["field"]
    var result: Dictionary = Move.move(field["units"],parts[1],destination,0,field["terrain"])
    if not result["valid"]:
        return false
    field["units"] = result["units"]
    return true

static func _embark(state: Dictionary, id: String) -> bool:
    if not Transport.embark(state["field"],state["cargo"],APC,id,2):
        return false
    _event(state,"embark")
    return true

static func _unload(state: Dictionary, destination: Vector2i) -> bool:
    if not Transport.unload(state["field"],state["cargo"],APC,destination):
        return false
    _event(state,"unload")
    if destination.x > Maps.at(state,BRIDGE).x and not state["delivered"]:
        state["delivered"] = true
        _event(state,"choose")
    return true

static func _cut_bridge(state: Dictionary, id: String) -> bool:
    if state["decision"] != "cut" or not state["bridge_intact"]:
        return false
    var field: Dictionary = state["field"]
    var actor: Dictionary = Field.unit(field,id)
    if not Turns.can_act(actor,0) or actor["pos"] != Maps.at(state,WEST):
        return false
    for item in field["units"]:
        if item["hp"] > 0 and (item["pos"] == Maps.at(state,BRIDGE) or (item["faction"] == 0 and item["pos"].x > Maps.at(state,BRIDGE).x)):
            return false
    state["bridge_intact"] = false
    field["terrain"][Maps.at(state,BRIDGE).y][Maps.at(state,BRIDGE).x] = "water"
    field["units"] = Turns.mark_acted(field["units"],id,0)["units"]
    _event(state,"cut_done")
    return true

static func _resolve(state: Dictionary, ended: bool) -> void:
    var field: Dictionary = state["field"]
    if Field.unit(field,APC)["hp"] <= 0:
        state["status"] = "lost"
        state["failure"] = "transport"
    elif state["cargo"].is_empty() and not [GUARD,SCOUT].any(func(id): return Field.unit(field,id).get("hp",0) > 0):
        state["status"] = "lost"
        state["failure"] = "infantry"
    elif ended and ((state["decision"] == "hold" and state["ownership"][Maps.at(state,CONTROL)] == 0 and _arrived(state)) or not state["bridge_intact"]):
        state["status"] = "won"
        _event(state,"win_hold" if state["bridge_intact"] else "win_cut")
    elif ended and state["turn"] == Level.limit(state,LIMIT,CHAPTER):
        state["status"] = "lost"
        state["failure"] = "deadline"
    elif ended:
        state["turn"] += 1
        if state["turn"] == ARRIVAL and Maps.reinforced(state):
            _event(state,"armor")

static func _end_round(state: Dictionary) -> void:
    var field: Dictionary = state["field"]
    Field.occupy(field,state["ownership"],0)
    field["units"] = Turns.begin_turn(field["units"],1)
    for id in Maps.present(state,RIVALS):
        if id == ARMOR and state["turn"] < ARRIVAL:
            continue
        # The guard takes the post back if it is left empty.
        var goal: Vector2i = CONTROL if id == "N" and Maps.reinforced(state) else RIVALS[id]
        Field.approach(field,id,1,Maps.at(state,goal))
        # Nobody fires at the ambulance.
        for target in Field.targets(field,id,Maps.present(state,[APC,GUARD,SCOUT,LAUNCHER])):
            if Field.fire(field,id,target,1):
                break
    Field.occupy(field,state["ownership"],1)
    field["units"] = Turns.begin_turn(field["units"],0)

# To keep the bridge is to let the first ambulance reach the town.
static func _arrived(state: Dictionary) -> bool:
    return not Maps.reinforced(state) or Field.unit(state["field"],AMBULANCE)["pos"] == Maps.at(state,TOWN)

static func markers(state: Dictionary) -> Dictionary:
    return {Maps.at(state,TOWN):"PUEBLO"} if Maps.reinforced(state) and state["decision"] != "cut" else {}

static func choice_pending(state: Dictionary) -> bool:
    return state["delivered"] and state["decision"].is_empty()

static func act(state: Dictionary, command: String) -> Dictionary:
    var denied := {"valid":false,"state":state}
    if state.get("status") != "active":
        return denied
    var next: Dictionary = state.duplicate(true)
    var parts := command.split(":")
    var ended: bool = command == "end"
    if choice_pending(state):
        if command not in ["hold","cut"]:
            return denied
        next["decision"] = command
        _event(next,"open" if command == "hold" and Maps.reinforced(state) else command)
    elif ended:
        _end_round(next)
    elif parts.size() == 4 and parts[0] == "move" and parts[1] in PLAYERS:
        if not _move(next,command,parts):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in PLAYERS and RIVALS.has(parts[2]):
        if not Field.fire(next["field"],parts[1],parts[2],0):
            return denied
    elif parts.size() == 2 and parts[0] == "embark" and parts[1] in [GUARD,SCOUT]:
        if not _embark(next,parts[1]):
            return denied
    elif parts.size() == 3 and parts[0] == "unload":
        var destination: Vector2i = _position(parts,1)
        if command != unload_order(destination) or not _unload(next,destination):
            return denied
    elif parts.size() == 2 and parts[0] == "cut_bridge" and parts[1] in [GUARD,SCOUT]:
        if not _cut_bridge(next,parts[1]):
            return denied
    else:
        return denied
    _resolve(next,ended)
    next["history"].append(command)
    return {"valid":true,"state":next}

static func progress_text(state: Dictionary) -> String:
    if state["decision"] == "hold" and Maps.reinforced(state):
        return "Ronda %d/%d · Control %s · Ambulancia %s" % [state["turn"],Level.limit(state,LIMIT,CHAPTER),
            "aliado" if state["ownership"][Maps.at(state,CONTROL)] == 0 else "rival","en el pueblo" if _arrived(state) else "en camino"]
    return "Ronda %d/%d · Transporte %d/2 a bordo" % [state["turn"],Level.limit(state,LIMIT,CHAPTER),state["cargo"].size()]

static func available_unlocks(state: Dictionary) -> Array:
    return ["G07"] if state.get("status") == "won" and not encode(state).is_empty() else []

static func narrative_flags(state: Dictionary) -> Array:
    if available_unlocks(state).is_empty():
        return []
    return ["c11_puente_conservado"] if state["bridge_intact"] else ["c11_puente_inutilizado"]

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
