extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Boundary = preload("res://scripts/core/CampaignFireBoundary.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C22"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const LIMIT := 8
const NORTH := Vector2i(4,2)
const SOUTH := Vector2i(4,6)
const GATE := Vector2i(3,4)
const DRONE := "D"
const DELEGATE := "R"
const ALLIES := ["G1","G2",DELEGATE,DRONE]
const RIVALS := {"N":NORTH,"S":SOUTH}
const PROTECTED := [Vector2i(4,3),Vector2i(5,3),Vector2i(6,3),Vector2i(4,4),Vector2i(5,4),Vector2i(6,4),
    Vector2i(4,5),Vector2i(5,5),Vector2i(6,5)]
const EVENTS := {
    "airstrike":"ENLACE: La incursión fuera de las murallas retrasará la respuesta del consejo una ronda. El FPV se consumió.",
    "negotiation":"CONSEJO: Abriremos una salida civil mientras no se disparen las armas. Mantened las posiciones exteriores.",
    "win":"El consejo entrega los puestos militares. La ciudad conserva los servicios civiles y abre sus puertas."
}

static func terrain() -> Array:
    return [
        ["forest","plain","forest","mountain","forest","plain","forest","plain","forest","forest"],
        ["plain","plain","plain","forest","road","plain","plain","forest","plain","plain"],
        ["road","road","road","road","forest","road","road","road","road","road"],
        ["plain","plain","plain","road","road","road","road","forest","plain","forest"],
        ["road","road","road","road","road","road","road","road","road","road"],
        ["forest","plain","plain","road","road","road","road","forest","plain","plain"],
        ["road","road","road","road","forest","road","road","road","road","road"],
        ["forest","mountain","forest","plain","forest","plain","forest","plain","forest","forest"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var units: Array = Logistics.equip_army([
        Roles.make_unit("G1",0,Vector2i(2,2),"line"),
        Roles.make_unit("G2",0,Vector2i(2,6),"line"),
        Roles.make_unit(DELEGATE,0,Vector2i(1,4),"scout"),
        Roles.make_unit(DRONE,0,Vector2i(2,3),"fpv"),
        Roles.make_unit("N",1,Vector2i(6,2),"line"),
        Roles.make_unit("S",1,Vector2i(6,6),"scout")
    ])
    return {"field":{"units":Turns.begin_turn(units,0),"terrain":terrain(),"faction":0},
        "history":[],"status":"active","turn":1,"failure":"","shot":false,"parley":false,"waiting":0,
        "events_seen":[],"ownership":{NORTH:1,SOUTH:1}}

static func choice_pending(_state: Dictionary) -> bool:
    return false

static func reachable(state: Dictionary, id: String) -> Dictionary:
    return Field.reachable(state["field"],id,0,state["field"]["terrain"]) if state["status"] == "active" else {}

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func _move(state: Dictionary, order: String, parts: PackedStringArray) -> bool:
    var cell := Vector2i(parts[2].to_int(),parts[3].to_int())
    if order != move_order(parts[1],cell):
        return false
    var field: Dictionary = state["field"]
    var result: Dictionary = Move.move(field["units"],parts[1],cell,0,field["terrain"])
    if not result["valid"]:
        return false
    field["units"] = result["units"]
    return true

static func _fire(state: Dictionary, from: String, target: String, side: int) -> bool:
    var field: Dictionary = state["field"]
    var source: Dictionary = Field.unit(field,from)
    var defender: Dictionary = Field.unit(field,target)
    if state["parley"] or Boundary.crosses(Maps.at(state,PROTECTED),source["pos"],defender["pos"]):
        return false
    if not Field.fire(field,from,target,side):
        return false
    if from == DRONE:
        state["shot"] = true
        state["events_seen"].append("airstrike")
    return true

static func _negotiate(state: Dictionary) -> bool:
    var field: Dictionary = state["field"]
    var envoy: Dictionary = Field.unit(field,DELEGATE)
    if state["parley"] or state["ownership"].values().count(0) != 2 or not Turns.can_act(envoy,0) or envoy["pos"] != Maps.at(state,GATE):
        return false
    field["units"] = Turns.mark_acted(field["units"],DELEGATE,0)["units"]
    state["parley"] = true
    state["waiting"] = 2 if state["shot"] else 1
    state["events_seen"].append("negotiation")
    return true

static func _end(state: Dictionary) -> void:
    var field: Dictionary = state["field"]
    Field.occupy(field,state["ownership"],0)
    field["units"] = Turns.begin_turn(field["units"],1)
    for id in RIVALS:
        Field.approach(field,id,1,Maps.at(state,RIVALS)[id])
        for target in Field.targets(field,id,ALLIES):
            if _fire(state,id,target,1):
                break
    Field.occupy(field,state["ownership"],1)
    field["units"] = Turns.begin_turn(field["units"],0)
    if state["parley"] and state["ownership"].values().count(0) == 2:
        state["waiting"] -= 1
        if state["waiting"] == 0:
            state["status"] = "won"
            state["events_seen"].append("win")
            return
    if state["turn"] == Level.limit(state,LIMIT,CHAPTER):
        state["status"] = "lost"
        state["failure"] = "deadline"
    else:
        state["turn"] += 1

static func act(state: Dictionary, order: String) -> Dictionary:
    var denied := {"valid":false,"state":state}
    if state.get("status") != "active":
        return denied
    var parts := order.split(":")
    var next: Dictionary = state.duplicate(true)
    if order == "end":
        _end(next)
    elif order == "negotiate":
        if not _negotiate(next):
            return denied
    elif parts.size() == 4 and parts[0] == "move" and parts[1] in ALLIES:
        if not _move(next,order,parts):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in ALLIES and RIVALS.has(parts[2]):
        if not _fire(next,parts[1],parts[2],0):
            return denied
    else:
        return denied
    if next["status"] == "active" and Field.unit(next["field"],DELEGATE)["hp"] <= 0:
        next["status"] = "lost"
        next["failure"] = "delegate"
    next["history"].append(order)
    return {"valid":true,"state":next}

static func progress_text(state: Dictionary) -> String:
    var line: String = "Ronda %d/%d · Puestos %d/2" % [state["turn"],Level.limit(state,LIMIT,CHAPTER),state["ownership"].values().count(0)]
    if state["parley"]:
        line += "\nRespuesta en la próxima ronda segura." if state["waiting"] == 1 else "\nRespuesta en %d rondas seguras." % state["waiting"]
    return line

static func completed(state: Dictionary) -> bool:
    return state.get("status") == "won" and not encode(state).is_empty()

static func narrative_record(state: Dictionary) -> Dictionary:
    if not completed(state):
        return {}
    var flags := ["c22_rendicion_negociada","c22_servicios_preservados"]
    if state["shot"]:
        flags.append("c22_fpv_empleado")
    return {"flags":flags,"decision":{"fpv_used":state["shot"]}}

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
