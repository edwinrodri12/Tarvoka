extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Escort = preload("res://scripts/core/CampaignEscort.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C14"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const LIMIT := 9
const DEPOT := Vector2i(4,3)
const CREW := Vector2i(4,4)
const EXIT := Vector2i(0,4)
const PLAYERS := ["G","R","B"]
const ENEMIES := {"N":DEPOT,"P":Vector2i(5,5),"S":Vector2i(6,2)}
const EVENTS := {
    "batch":"SUPERVISIÓN: El primer lote está listo. Falta mantener encendida la nave.",
    "crew":"CONTROL: El segundo lote libera a la cuadrilla. Escoltadla hacia la salida oeste.",
    "spg":"TALLER: La artillería está en posición para la próxima ronda. Tiene alcance largo pero no dispara en contacto.",
    "evacuated":"CONTROL: La cuadrilla está fuera de la zona industrial.",
    "win":"El último lote salió de la nave. Las máquinas se apagan después de evacuar a la cuadrilla."
}

static func terrain() -> Array:
    return [
        ["mountain","forest","plain","plain","forest","water","forest","plain","plain","forest"],
        ["forest","plain","plain","plain","road","water","plain","forest","plain","forest"],
        ["forest","plain","plain","plain","road","road","forest","road","road","plain"],
        ["plain","plain","road","road","road","road","road","plain","plain","plain"],
        ["road","road","road","road","road","plain","forest","plain","plain","forest"],
        ["forest","plain","plain","forest","plain","road","road","road","road","plain"],
        ["forest","plain","forest","plain","plain","water","plain","forest","plain","plain"],
        ["mountain","forest","plain","forest","plain","water","forest","plain","forest","mountain"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var map: Array = terrain()
    var units: Array = Logistics.equip_army([
        Roles.make_unit("G",0,Vector2i(4,5),"line"),
        Roles.make_unit("R",0,Vector2i(3,3),"scout"),
        Roles.make_unit("B",0,Vector2i(5,5),"bulwark"),
        Roles.make_unit("N",1,Vector2i(8,3),"line"),
        Roles.make_unit("P",1,Vector2i(8,5),"piercer"),
        Roles.make_unit("S",1,Vector2i(9,2),"scout")
    ])
    var economy := {"credits":[Economy.cost("spg"),0],"turn":0,"next_unit":1,"modern":true,
        "sites":[{"kind":"artillery_depot","pos":DEPOT,"owner":0,"produced_turn":-1}]}
    return {"field":{"units":Turns.begin_turn(units,0),"terrain":map,"faction":0,"winner":-1,"economy":economy},
        "crew":Escort.start("crew",CREW,EXIT,map),"turn":1,"history":[],"status":"active","failure":"",
        "produced":0,"artillery":"","events_seen":[],"ownership":{DEPOT:0}}

static func _player_units(state: Dictionary) -> Array:
    return PLAYERS if state["artillery"].is_empty() else PLAYERS+[state["artillery"]]

static func _routing(state: Dictionary) -> Array:
    var map: Array = state["field"]["terrain"].duplicate(true)
    if not state["crew"]["arrived"]:
        var cell: Vector2i = state["crew"]["pos"]
        map[cell.y][cell.x] = "water"
    return map

static func reachable(state: Dictionary, id: String) -> Dictionary:
    return Field.reachable(state["field"],id,0,_routing(state)) if state["status"] == "active" else {}

static func choice_pending(_state: Dictionary) -> bool:
    return false

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func escort_order(id: String, cell: Vector2i) -> String:
    return "escort:%s:%d:%d" % [id,cell.x,cell.y]

static func _event(state: Dictionary, id: String) -> void:
    if not id in state["events_seen"]:
        state["events_seen"].append(id)

static func _buy(state: Dictionary) -> bool:
    if state["produced"] < 2 or not state["artillery"].is_empty():
        return false
    var result: Dictionary = Economy.purchase(state["field"],Maps.at(state,DEPOT),"spg")
    if not result["valid"]:
        return false
    state["field"] = result["state"]
    state["artillery"] = result["unit_id"]
    _event(state,"spg")
    return true

static func _escort(state: Dictionary, id: String, destination: Vector2i) -> bool:
    if state["produced"] < 2:
        return false
    var field: Dictionary = state["field"]
    var result: Dictionary = Escort.advance(state["crew"],field["units"],id,0,destination,Maps.at(state,EXIT),field["terrain"])
    if not result["valid"]:
        return false
    state["crew"] = result["convoy"]
    field["units"] = result["units"]
    if state["crew"]["arrived"]:
        _event(state,"evacuated")
    return true

static func _end(state: Dictionary) -> void:
    var field: Dictionary = state["field"]
    Field.occupy(field,state["ownership"],0)
    field["units"] = Turns.begin_turn(field["units"],1)
    # Civilian marker reserves a surface cell during the hostile movement phase.
    var real_terrain: Array = field["terrain"]
    var routing: Array = _routing(state)
    for enemy in ENEMIES:
        field["terrain"] = routing
        Field.approach(field,enemy,1,Maps.at(state,ENEMIES)[enemy])
        field["terrain"] = real_terrain
        for target in Field.targets(field,enemy,_player_units(state)):
            if Field.fire(field,enemy,target,1):
                break
    Field.occupy(field,state["ownership"],1)
    field["units"] = Turns.begin_turn(field["units"],0)
    field["economy"]["turn"] += 1
    state["crew"] = Escort.begin_turn(state["crew"])
    if state["ownership"][Maps.at(state,DEPOT)] == 1:
        state["status"] = "lost"
        state["failure"] = "depot"
        return
    state["produced"] = mini(3,state["produced"]+1)
    if state["produced"] == 1:
        _event(state,"batch")
    elif state["produced"] == 2:
        _event(state,"crew")

static func _resolve(state: Dictionary, ended: bool) -> void:
    if state["status"] != "active":
        return
    if not state["crew"]["arrived"] and ["G","R"].all(func(id): return Field.unit(state["field"],id)["hp"] <= 0):
        state["status"] = "lost"
        state["failure"] = "crew"
    elif state["produced"] == 3 and state["crew"]["arrived"] and not state["artillery"].is_empty():
        state["status"] = "won"
        _event(state,"win")
    elif ended and state["turn"] == Level.limit(state,LIMIT,CHAPTER):
        state["status"] = "lost"
        state["failure"] = "deadline"
    elif ended:
        state["turn"] += 1

static func act(state: Dictionary, command: String) -> Dictionary:
    var denied := {"valid":false,"state":state}
    if state.get("status") != "active":
        return denied
    var next: Dictionary = state.duplicate(true)
    var parts := command.split(":")
    var ended: bool = command == "end"
    if ended:
        _end(next)
    elif command == "fabricate":
        if not _buy(next):
            return denied
    elif parts.size() == 4 and parts[1] in _player_units(state):
        var cell := Vector2i(parts[2].to_int(),parts[3].to_int())
        if command == move_order(parts[1],cell):
            var result: Dictionary = Move.move(next["field"]["units"],parts[1],cell,0,_routing(next))
            if not result["valid"]:
                return denied
            next["field"]["units"] = result["units"]
        elif command != escort_order(parts[1],cell) or not parts[1] in ["G","R"] or not _escort(next,parts[1],cell):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in _player_units(state) and ENEMIES.has(parts[2]):
        if not Field.fire(next["field"],parts[1],parts[2],0):
            return denied
    else:
        return denied
    _resolve(next,ended)
    next["history"].append(command)
    return {"valid":true,"state":next}

static func progress_text(state: Dictionary) -> String:
    var crew: String = "evacuada" if state["crew"]["arrived"] else ("en ruta" if state["produced"] >= 2 else "en la nave")
    return "Ronda %d/%d · Producción %d/3 · Cuadrilla %s" % [state["turn"],Level.limit(state,LIMIT,CHAPTER),state["produced"],crew]

static func completed(state: Dictionary) -> bool:
    return state.get("status") == "won" and not encode(state).is_empty()

static func narrative_record(state: Dictionary) -> Dictionary:
    if not completed(state):
        return {}
    return {"flags":["c14_produccion_completa","c14_cuadrilla_evacuada"],"decision":{}}

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
