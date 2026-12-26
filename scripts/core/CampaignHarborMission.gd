extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Combat = preload("res://scripts/core/BattleActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")
const Tape = preload("res://scripts/core/ActionTape.gd")

const CHAPTER := "C07"
const PORT := Vector2i(1,4)
const BREACH := Vector2i(2,3)
const Level = preload("res://scripts/core/CampaignLevel.gd")
const LIMIT := 12
const PATROLS := ["P1","P2"]
const CUTTER := "C"
const COURSE: Array[Vector2i] = [
    Vector2i(7,5),Vector2i(6,5),Vector2i(5,5),Vector2i(4,5),
    Vector2i(3,5),Vector2i(3,4),Vector2i(2,4),PORT
]
const CUTTER_COURSE: Array[Vector2i] = [
    Vector2i(8,2),Vector2i(7,2),Vector2i(6,2),Vector2i(5,2),
    Vector2i(4,2),Vector2i(3,2),Vector2i(3,3),BREACH
]
const EVENTS := {
    "relief":"CAPITANÍA: El manifiesto coincide. Llevan alimentos y medicinas. ¿Segunda inspección o entrada bajo escolta?",
    "cutter":"CAPITANÍA: El contacto lleva armamento declarado por su propia tripulación. Interceptadlo antes de la bocana.",
    "rigorous":"COMANDANCIA: Que otra patrulla confirme la carga. Luego el carguero puede entrar por su cuenta.",
    "escort":"COMANDANCIA: Queda autorizado bajo custodia. Mantened una patrulla junto al carguero.",
    "cleared":"CAPITANÍA: Inspección confirmada. El carguero seguirá el canal señalado.",
    "intercepted":"CAPITANÍA: El contacto ha apagado motores entre las dos patrullas.",
    "disabled":"CAPITANÍA: La embarcación armada ya no puede llegar al puerto.",
    "dock":"CAPITANÍA: Las medicinas están en el muelle.",
    "win":"El puerto vuelve a recibir ayuda. La prensa extranjera llama bloqueo a la inspección."
}

static func terrain() -> Array:
    return [
        ["mountain","forest","plain","water","water","water","water","water","water","water"],
        ["forest","plain","water","water","water","water","water","water","water","water"],
        ["road","plain","water","water","water","water","water","water","water","water"],
        ["road","water","water","water","water","plain","water","water","water","water"],
        ["road","water","water","water","water","plain","water","water","water","water"],
        ["plain","water","water","water","water","water","water","water","water","water"],
        ["forest","plain","water","water","water","water","water","water","water","water"],
        ["mountain","plain","plain","water","water","water","water","water","water","water"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var units: Array = Logistics.equip_army([
        Roles.make_unit(PATROLS[0],0,Vector2i(2,2),"patrol"),
        Roles.make_unit(PATROLS[1],0,Vector2i(3,5),"patrol"),
        Roles.make_unit(CUTTER,1,CUTTER_COURSE[0],"patrol")
    ])
    return {
        "field":{"units":Turns.begin_turn(units,0),"terrain":terrain(),"faction":0},
        "history":[],"turn":1,"status":"active","failure":"","events_seen":[],
        "inspector":"","confirmed":false,"method":"","cleared":false,
        "neutralized":"","convoy_step":0
    }

static func _distance(a: Vector2i, b: Vector2i) -> int:
    return absi(a.x-b.x)+absi(a.y-b.y)

static func _unit(state: Dictionary, id: String) -> Dictionary:
    for unit in state["field"]["units"]:
        if unit["id"] == id:
            return unit
    return {}

static func convoy_cell(state: Dictionary) -> Vector2i:
    return Maps.at(state,COURSE)[state["convoy_step"]]

static func _navigation_terrain(state: Dictionary) -> Array:
    var map: Array = state["field"]["terrain"].duplicate(true)
    if state["convoy_step"] < COURSE.size()-1:
        var cell := convoy_cell(state)
        map[cell.y][cell.x] = "plain"
    return map

static func reachable(state: Dictionary, id: String) -> Dictionary:
    var unit: Dictionary = _unit(state,id)
    if state["status"] != "active" or not id in PATROLS or not Turns.can_move(unit,0):
        return {}
    var blocked: Array[Vector2i] = []
    var friendly: Array[Vector2i] = []
    for other in state["field"]["units"]:
        if other["id"] == id or other["hp"] <= 0:
            continue
        if other["faction"] == 0:
            friendly.append(other["pos"])
        else:
            blocked.append(other["pos"])
    var result: Dictionary = Rules.reachable(unit["pos"],Logistics.movement_budget(unit),
        _navigation_terrain(state),blocked,"naval",false,friendly)
    result.erase(unit["pos"])
    return result

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func _event(state: Dictionary, event: String) -> void:
    if not event in state["events_seen"]:
        state["events_seen"].append(event)

static func _spend(state: Dictionary, id: String) -> bool:
    var action: Dictionary = Turns.mark_acted(state["field"]["units"],id,0)
    if not action["valid"]:
        return false
    state["field"]["units"] = action["units"]
    return true

static func _act_at_contact(state: Dictionary, id: String, contact: String) -> bool:
    var patrol: Dictionary = _unit(state,id)
    var cutter: Dictionary = _unit(state,CUTTER)
    var actor: Vector2i = patrol["pos"]
    match contact:
        "relief":
            if _distance(actor,convoy_cell(state)) != 1:
                return false
            if state["inspector"].is_empty() and _spend(state,id):
                state["inspector"] = id
                _event(state,"relief")
                return true
            if state["method"] == "rigorous" and not state["cleared"] and state["inspector"] != id and _spend(state,id):
                state["cleared"] = true
                _event(state,"cleared")
                return true
        "inspect":
            if not state["confirmed"] and cutter["hp"] > 0 and _distance(actor,cutter["pos"]) == 1 and _spend(state,id):
                state["confirmed"] = true
                _event(state,"cutter")
                return true
        "intercept":
            if not state["confirmed"] or not state["neutralized"].is_empty() or _distance(actor,cutter["pos"]) != 1:
                return false
            var partner: Dictionary = _unit(state,PATROLS[1] if id == PATROLS[0] else PATROLS[0])
            if partner["hp"] > 0 and _distance(partner["pos"],cutter["pos"]) == 1 and _spend(state,id):
                state["neutralized"] = "intercepted"
                cutter = _unit(state,CUTTER)
                cutter["hp"] = 0 # Remove the surrendered ship from combat; record the distinct outcome.
                _event(state,"intercepted")
                return true
        "attack":
            if not state["confirmed"] or not state["neutralized"].is_empty():
                return false
            var action: Dictionary = Combat.attack(state["field"]["units"],id,CUTTER,0,true,
                Rules.map_size(state["field"]["terrain"]),state["field"]["terrain"])
            if not action["valid"]:
                return false
            if Tape.listening():
                Tape.fired(state["field"]["units"],action,id,CUTTER)
            state["field"]["units"] = action["units"]
            if _unit(state,CUTTER)["hp"] <= 0:
                state["neutralized"] = "disabled"
                _event(state,"disabled")
            return true
    return false

static func _end_round(state: Dictionary) -> void:
    var field: Dictionary = state["field"]
    field["units"] = Turns.begin_turn(field["units"],1)
    var cutter: Dictionary = _unit(state,CUTTER)
    if cutter["hp"] > 0:
        var next_index: int = Maps.at(state,CUTTER_COURSE).find(cutter["pos"])+1
        if next_index < CUTTER_COURSE.size():
            var moved: Dictionary = Move.move(field["units"],CUTTER,Maps.at(state,CUTTER_COURSE)[next_index],1,_navigation_terrain(state))
            if moved["valid"]:
                field["units"] = moved["units"]
        for id in PATROLS:
            # The cutter attempts to reach the port first, then fires once;
            # the shared range, ammo and counterfire rules govern the exchange.
            var action: Dictionary = Combat.attack(field["units"],CUTTER,id,1,state["confirmed"],
                Rules.map_size(field["terrain"]),field["terrain"])
            if action["valid"]:
                if Tape.listening():
                    Tape.fired(field["units"],action,CUTTER,id)
                field["units"] = action["units"]
                if _unit(state,CUTTER)["hp"] <= 0:
                    state["neutralized"] = "disabled"
                    _event(state,"disabled")
                break
    if _unit(state,CUTTER)["hp"] > 0 and _unit(state,CUTTER)["pos"] == Maps.at(state,BREACH):
        state["failure"] = "port"
    else:
        _advance_relief(state)
    field["units"] = Turns.begin_turn(field["units"],0)

static func _advance_relief(state: Dictionary) -> void:
    if not state["cleared"] or state["convoy_step"] == COURSE.size()-1:
        return
    var escorted: bool = state["method"] == "escort"
    var origin := convoy_cell(state)
    for _step in range(2 if escorted else 1):
        var next_index: int = state["convoy_step"]+1
        var target: Vector2i = Maps.at(state,COURSE)[next_index]
        var covered := false
        for id in PATROLS:
            var patrol: Dictionary = _unit(state,id)
            if patrol["hp"] > 0 and _distance(patrol["pos"],origin) == 1 and _distance(patrol["pos"],target) <= 3:
                covered = true
        for unit in state["field"]["units"]:
            if unit["hp"] > 0 and unit["pos"] == target:
                return
        if escorted and not covered:
            return
        state["convoy_step"] = next_index
        if next_index == COURSE.size()-1:
            _event(state,"dock")
            return

static func _resolve(state: Dictionary, ended: bool) -> void:
    if state["failure"].is_empty() and _unit(state,PATROLS[0])["hp"] <= 0 and _unit(state,PATROLS[1])["hp"] <= 0:
        state["failure"] = "patrols"
    if not state["failure"].is_empty():
        state["status"] = "lost"
    elif not state["neutralized"].is_empty() and state["confirmed"] and state["convoy_step"] == COURSE.size()-1:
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
    var parts := command.split(":")
    var next: Dictionary = state.duplicate(true)
    var ended: bool = command == "end"
    if ended:
        _end_round(next)
    elif command in ["rigorous","escort"]:
        if state["inspector"].is_empty() or not state["method"].is_empty():
            return denied
        next["method"] = command
        next["cleared"] = command == "escort"
        _event(next,command)
    elif parts.size() == 4 and parts[0] == "move" and parts[1] in PATROLS:
        var cell := Vector2i(parts[2].to_int(),parts[3].to_int())
        if command != move_order(parts[1],cell):
            return denied
        var moved: Dictionary = Move.move(state["field"]["units"],parts[1],cell,0,_navigation_terrain(state))
        if not moved["valid"]:
            return denied
        next["field"]["units"] = moved["units"]
    elif parts.size() != 2 or not parts[1] in PATROLS or not _act_at_contact(next,parts[1],parts[0]):
        return denied
    _resolve(next,ended)
    next["history"].append(command)
    return {"valid":true,"state":next}

static func available_unlocks(state: Dictionary) -> Array:
    return ["M01"] if state.get("status") == "won" and not encode(state).is_empty() else []

static func narrative_flags(state: Dictionary) -> Array:
    if available_unlocks(state).is_empty():
        return []
    var flags := ["c07_convoy_humanitario","c07_puerto_controlado"]
    if state["neutralized"] == "intercepted":
        flags.append("c07_intercepcion_sin_fuego")
    return flags

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
