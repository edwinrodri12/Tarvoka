extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Escort = preload("res://scripts/core/CampaignEscort.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C26"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const LIMIT := 12
const WEST := Vector2i(3,3)
const EAST := Vector2i(6,3)
const EAST_GATE := Vector2i(7,4)
const SOUTH_GATE := Vector2i(6,6)
const EXIT := Vector2i(9,4)
const SCOUT := "R"
const DRONE := "D"
const BLOCKADE := "B"
const ESCORTS := [SCOUT,"G"]
const WEST_POST := "W"
const DRAIN := [Vector2i(6,5),SOUTH_GATE,Vector2i(7,6),Vector2i(8,6),Vector2i(9,6),Vector2i(9,5)]
const EVENTS := {
    "west":"GUARDIA DEL OESTE: Abriremos nuestra barrera para los dos autobuses. Si hay un ataque en la calzada, cerraremos el paso principal al este.",
    "identified":"EXPLORACIÓN: La barrera oriental es militar y está aislada. Podemos esperar el alto el fuego o usar la munición merodeadora y desviar el convoy por el drenaje.",
    "truce":"ENLACE: La batería aún no se ha retirado. La confirmación llegará al terminar la ronda.",
    "open":"GUARDIA DEL ESTE: Alto el fuego confirmado. La calzada está abierta.",
    "strike":"CONTROL: Impacto confirmado. La calzada oriental queda cerrada. El puesto occidental desplegará a su patrulla. Orienta los autobuses hacia DRENAJE.",
    "win":"Al otro lado, el personal sanitario recibe a las familias. En el registro constan sus nombres, no sus banderas."
}

static func terrain() -> Array:
    return [
        ["mountain","forest","forest","mountain","plain","forest","forest","forest","mountain","forest"],
        ["forest","plain","forest","forest","plain","plain","plain","plain","forest","plain"],
        ["forest","plain","plain","road","road","road","road","road","plain","plain"],
        ["forest","plain","road","road","plain","road","road","plain","forest","road"],
        ["plain","road","road","road","road","road","road","road","road","road"],
        ["forest","plain","road","forest","mountain","mountain","road","mountain","mountain","road"],
        ["mountain","forest","road","forest","mountain","forest","road","road","road","road"],
        ["forest","forest","plain","mountain","forest","forest","forest","forest","forest","forest"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var map := terrain()
    var army: Array = Logistics.equip_army([
        Roles.make_unit(SCOUT,0,Vector2i(2,3),"scout"),
        Roles.make_unit("G",0,Vector2i(2,5),"line"),
        Roles.make_unit(DRONE,0,Vector2i(4,2),"loitering"),
        Roles.make_unit(BLOCKADE,1,EAST_GATE,"tank"),
        Roles.make_unit(WEST_POST,1,Vector2i(4,1),"line")
    ])
    army[3]["hp"] = 4
    return {"field":{"units":Turns.begin_turn(army,0),"terrain":map,"faction":0,"winner":-1,
        "economy":{"modern":true,"credits":[0,0],"sites":[]}},
        "turn":1,"history":[],"status":"active","failure":"","events_seen":[],
        "convoy":Escort.start("families",Vector2i(2,4),EXIT,map),
        "west":false,"identified":false,"decision":"","east_open":false}

static func choice_pending(state: Dictionary) -> bool:
    return state["identified"] and state["decision"].is_empty()

static func reachable(state: Dictionary, id: String) -> Dictionary:
    if state["status"] != "active" or choice_pending(state):
        return {}
    var cells: Dictionary = Field.reachable(state["field"],id,0,state["field"]["terrain"])
    if id in ESCORTS:
        cells.erase(state["convoy"]["pos"])
    return cells

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func escort_order(id: String, cell: Vector2i) -> String:
    return "escort:%s:%d:%d" % [id,cell.x,cell.y]

static func _move(state: Dictionary, order: String, parts: PackedStringArray) -> bool:
    var dst := Vector2i(parts[2].to_int(),parts[3].to_int())
    var id: String = parts[1]
    if order != move_order(id,dst) or not reachable(state,id).has(dst):
        return false
    var field: Dictionary = state["field"]
    var result: Dictionary = Move.move(field["units"],id,dst,0,field["terrain"])
    if not result["valid"]:
        return false
    field["units"] = result["units"]
    return true

# In places of the first edition.
static func _on_route(cell: Vector2i) -> bool:
    return (cell.y == 4 and cell.x >= 2 and cell.x <= 9) or cell in DRAIN

static func _convoy_terrain(field: Dictionary) -> Array:
    var map: Array = field["terrain"]
    var route: Array = map.duplicate(true)
    for y in range(route.size()):
        for x in range(route[y].size()):
            if not _on_route(Vector2i(x,y)-Maps.origin(field)):
                route[y][x] = "water"
    # Keep the original terrain under ground units so the shared escort
    # validator can account for all current occupancies.
    for unit in field["units"]:
        if unit["hp"] > 0 and unit.get("domain","ground") == "ground":
            var cell: Vector2i = unit["pos"]
            route[cell.y][cell.x] = map[cell.y][cell.x]
    return route

static func _escort(state: Dictionary, order: String, parts: PackedStringArray) -> bool:
    var dst := Vector2i(parts[2].to_int(),parts[3].to_int())
    if order != escort_order(parts[1],dst) or not state["west"] or not _on_route(dst-Maps.origin(state)):
        return false
    var field: Dictionary = state["field"]
    var closed: Array[Vector2i] = []
    if not state["east_open"]:
        if Field.unit(field,BLOCKADE)["hp"] <= 0:
            closed.append(Maps.at(state,EAST_GATE))
        if state["decision"] != "strike" or Field.unit(field,BLOCKADE)["hp"] > 0:
            closed.append(Maps.at(state,SOUTH_GATE))
    var result: Dictionary = Escort.advance(state["convoy"],field["units"],parts[1],0,dst,Maps.at(state,EXIT),_convoy_terrain(field),closed)
    if not result["valid"]:
        return false
    state["convoy"] = result["convoy"]
    field["units"] = result["units"]
    return true

static func _contact(state: Dictionary, order: String) -> bool:
    var scout: Dictionary = Field.unit(state["field"],SCOUT)
    var west: bool = order == "contact:west"
    if not Turns.can_act(scout,0) or Field.distance(scout["pos"],Maps.at(state,WEST) if west else Maps.at(state,EAST)) > 1:
        return false
    if west and state["west"] or not west and (not state["west"] or state["identified"]):
        return false
    scout["acted"] = true
    scout["moved"] = true
    state["west" if west else "identified"] = true
    state["events_seen"].append("west" if west else "identified")
    return true

static func _round(state: Dictionary) -> void:
    var field: Dictionary = state["field"]
    field["units"] = Turns.begin_turn(field["units"],1)
    if state["decision"] == "truce" and not state["east_open"]:
        for refuge in [Maps.at(state,Vector2i(7,2)),Maps.at(state,Vector2i(8,3)),Maps.at(state,Vector2i(7,3))]:
            var result: Dictionary = Move.move(field["units"],BLOCKADE,refuge,1,field["terrain"])
            if result["valid"]:
                field["units"] = result["units"]
                state["east_open"] = true
                state["events_seen"].append("open")
                break
    if "strike" in state["events_seen"]:
        Field.approach(field,WEST_POST,1,Maps.at(state,Vector2i(3,2)))
        if not Field.fire(field,WEST_POST,SCOUT,1,false):
            Field.fire(field,WEST_POST,"G",1,false)
    if ESCORTS.all(func(id): return Field.unit(field,id)["hp"] <= 0):
        state["status"] = "lost"
        state["failure"] = "escorts"
        return
    if state["turn"] == Level.limit(state,LIMIT,CHAPTER):
        state["status"] = "lost"
        state["failure"] = "deadline"
        return
    state["convoy"] = Escort.begin_turn(state["convoy"])
    state["field"]["units"] = Turns.begin_turn(state["field"]["units"],0)
    state["turn"] += 1

static func act(state: Dictionary, order: String) -> Dictionary:
    var denied := {"valid":false,"state":state}
    if state.get("status") != "active":
        return denied
    var next: Dictionary = state.duplicate(true)
    var parts := order.split(":")
    if choice_pending(state):
        if not order in ["truce","strike"]:
            return denied
        next["decision"] = order
        if order == "truce":
            next["events_seen"].append("truce")
    elif order == "end":
        _round(next)
    elif order in ["contact:west","contact:east"]:
        if not _contact(next,order):
            return denied
    elif parts.size() == 4 and parts[0] == "move" and parts[1] in [SCOUT,"G",DRONE]:
        if not _move(next,order,parts):
            return denied
    elif parts.size() == 4 and parts[0] == "escort" and parts[1] in ESCORTS:
        if not _escort(next,order,parts):
            return denied
    elif order == "attack:D:B" and state["decision"] == "strike" and Field.distance(state["convoy"]["pos"],Maps.at(state,EAST_GATE)) > 1:
        if not Field.fire(next["field"],DRONE,BLOCKADE,0):
            return denied
        next["events_seen"].append("strike")
    else:
        return denied
    if next["convoy"]["arrived"] and (next["east_open"] or next["decision"] == "strike" and Field.unit(next["field"],BLOCKADE)["hp"] <= 0):
        next["status"] = "won"
        next["events_seen"].append("win")
    next["history"].append(order)
    return {"valid":true,"state":next}

static func markers(state: Dictionary) -> Dictionary:
    return {state["convoy"]["pos"]:"FAMILIAS"} if not state["convoy"]["arrived"] else {}

static func progress_text(state: Dictionary) -> String:
    var west := "abierto" if state["west"] else "pendiente"
    var route := "calzada" if state["east_open"] else ("drenaje" if "strike" in state["events_seen"] else "pendiente")
    return "Ronda %d/%d · Paso oeste %s · Salida %s" % [state["turn"],Level.limit(state,LIMIT,CHAPTER),west,route]

static func completed(state: Dictionary) -> bool:
    return state.get("status") == "won" and not encode(state).is_empty()

static func narrative_record(state: Dictionary) -> Dictionary:
    if not completed(state):
        return {}
    return {"flags":["c26_familias_a_salvo"],"decision":{"corridor":state["decision"],"ceasefire":state["east_open"]}}

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
