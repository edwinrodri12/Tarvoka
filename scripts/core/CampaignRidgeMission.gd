extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C16"
const LIMIT := 6
const NORTH := Vector2i(3,2)
const CENTER := Vector2i(4,4)
const SOUTH := Vector2i(3,6)
const ROCKETS := "L"
const PLAYERS := ["G1","G2","R","B",ROCKETS]
const ENEMIES := {"E1":NORTH,"E2":CENTER,"E3":SOUTH,"E4":CENTER}
const EVENTS := {
    "alert":"OBSERVACIÓN: El Rompedor se incorpora en la segunda ronda. Proteged los blindados y respetad la distancia mínima del lanzacohetes.",
    "counter":"OBSERVACIÓN: Impacto confirmado. Cubrid el avance mientras quede munición.",
    "win":"Los tres accesos siguen en manos de Ámbar. Se ha abierto el camino de los convoyes de montaña."
}

static func terrain() -> Array:
    return [
        ["mountain","forest","mountain","mountain","mountain","water","mountain","mountain","forest","forest"],
        ["forest","plain","plain","forest","forest","water","forest","plain","plain","forest"],
        ["road","road","road","forest","road","road","road","forest","plain","plain"],
        ["mountain","plain","forest","mountain","plain","water","plain","forest","plain","forest"],
        ["road","road","road","road","forest","road","road","road","road","road"],
        ["forest","plain","plain","forest","forest","water","plain","forest","plain","forest"],
        ["road","road","road","forest","road","road","road","road","plain","plain"],
        ["forest","mountain","forest","plain","mountain","water","mountain","forest","forest","mountain"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var units: Array = Logistics.equip_army([
        Roles.make_unit("G1",0,NORTH,"line"),
        Roles.make_unit("G2",0,SOUTH,"line"),
        Roles.make_unit("R",0,Vector2i(3,4),"scout"),
        Roles.make_unit("B",0,CENTER,"bulwark"),
        Roles.make_unit(ROCKETS,0,Vector2i(2,4),"mlrs"),
        Roles.make_unit("E1",1,Vector2i(8,2),"line"),
        Roles.make_unit("E2",1,Vector2i(7,4),"bulwark"),
        Roles.make_unit("E3",1,Vector2i(8,6),"scout"),
        Roles.make_unit("E4",1,Vector2i(9,4),"piercer")
    ])
    return {"field":{"units":Turns.begin_turn(units,0),"terrain":terrain(),"faction":0},
        "history":[],"status":"active","turn":1,"failure":"","counterfire":false,
        "events_seen":["alert"],"ownership":{NORTH:0,CENTER:0,SOUTH:0}}

static func choice_pending(_state: Dictionary) -> bool:
    return false

static func reachable(state: Dictionary, id: String) -> Dictionary:
    return Field.reachable(state["field"],id,0,state["field"]["terrain"]) if state["status"] == "active" else {}

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func coverage(state: Dictionary, id: String, pending: Vector2i) -> Dictionary:
    if id != ROCKETS:
        return {}
    var actor: Dictionary = Field.unit(state["field"],id)
    if not Turns.can_act(actor,0) or not Logistics.can_fire(actor):
        return {}
    var origin: Vector2i = pending if reachable(state,id).has(pending) else actor["pos"]
    var cells := {}
    var map: Array = state["field"]["terrain"]
    for y in range(map.size()):
        for x in range(map[y].size()):
            var cell := Vector2i(x,y)
            var gap: int = Field.distance(origin,cell)
            if gap >= actor["attack_min_range"] and gap <= actor["attack_range"]:
                cells[cell] = true
    return cells

static func _end(state: Dictionary) -> void:
    var field: Dictionary = state["field"]
    Field.occupy(field,state["ownership"],0)
    field["units"] = Turns.begin_turn(field["units"],1)
    for enemy in ENEMIES:
        if enemy == "E4" and state["turn"] == 1:
            continue
        Field.approach(field,enemy,1,Maps.at(state,ENEMIES)[enemy])
        for target in Field.targets(field,enemy,PLAYERS):
            if Field.fire(field,enemy,target,1):
                break
    Field.occupy(field,state["ownership"],1)
    field["units"] = Turns.begin_turn(field["units"],0)

static func _resolve(state: Dictionary, ended: bool) -> void:
    var ownership: Array = state["ownership"].values()
    if ownership.count(1) >= 2:
        state["status"] = "lost"
        state["failure"] = "collapse"
    elif PLAYERS.all(func(id): return Field.unit(state["field"],id)["hp"] <= 0):
        state["status"] = "lost"
        state["failure"] = "army"
    elif ended and state["turn"] == LIMIT:
        if ownership.count(0) == 3:
            state["status"] = "won"
            state["events_seen"].append("win")
        else:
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
    var field: Dictionary = next["field"]
    var ended: bool = order == "end"
    if ended:
        _end(next)
    elif parts.size() == 4 and parts[0] == "move" and parts[1] in PLAYERS:
        var cell := Vector2i(parts[2].to_int(),parts[3].to_int())
        if order != move_order(parts[1],cell):
            return denied
        var result: Dictionary = Move.move(field["units"],parts[1],cell,0,field["terrain"])
        if not result["valid"]:
            return denied
        field["units"] = result["units"]
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in PLAYERS and ENEMIES.has(parts[2]):
        if not Field.fire(field,parts[1],parts[2],0):
            return denied
        if parts[1] == ROCKETS and not next["counterfire"]:
            next["counterfire"] = true
            next["events_seen"].append("counter")
    else:
        return denied
    _resolve(next,ended)
    next["history"].append(order)
    return {"valid":true,"state":next}

static func progress_text(state: Dictionary) -> String:
    var held: int = state["ownership"].values().count(0)
    return "Ronda %d/%d · Accesos %d/3" % [state["turn"],LIMIT,held]

static func completed(state: Dictionary) -> bool:
    return state.get("status") == "won" and not encode(state).is_empty()

static func narrative_record(state: Dictionary) -> Dictionary:
    if not completed(state):
        return {}
    var flags := ["c16_tres_accesos_controlados"]
    if state["counterfire"]:
        flags.append("c16_contraataque_g12")
    return {"flags":flags,"decision":{}}

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
