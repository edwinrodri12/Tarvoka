extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C28"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const LIMIT := 9
const GRID := Vector2i(2,2)
const RELAY := Vector2i(7,5)
const EXIT := Vector2i(8,1)
const JAMMER := Vector2i(8,5)
const EW := "E"
const ALLIES := [EW,"G","R"]
const EVENTS := {
    "grid":"MANDO NORTE: Retengan la subestación. El mando oriental retira el acceso al repetidor.",
    "relay":"MANDO ESTE: Mantengan el enlace y saquen su registro. El mando norte ya está cerrando la subestación.",
    "shield":"INTERFERENCIA: Protección activa hasta que termine la respuesta enemiga.",
    "jam":"INTERFERENCIA: Canal de puntería interferido durante esta ronda.",
    "recovered":"EXPLORACIÓN: El registro confirma que las dos órdenes se emitieron a la misma hora.",
    "grid_win":"La subestación vuelve a alimentar el valle. El repetidor oriental cae y ambas comandancias pierden su canal común.",
    "relay_win":"El registro sale por la ruta oriental. Desde el valle informan que la subestación quedó desconectada."
}

static func terrain() -> Array:
    return [
        ["forest","plain","plain","forest","mountain","mountain","forest","plain","forest","mountain"],
        ["plain","road","road","plain","mountain","forest","plain","plain","road","forest"],
        ["road","road","road","road","road","road","road","road","road","plain"],
        ["forest","plain","road","road","plain","mountain","plain","forest","plain","plain"],
        ["plain","road","road","road","road","road","road","road","plain","forest"],
        ["forest","plain","forest","mountain","plain","road","road","road","road","road"],
        ["mountain","forest","mountain","forest","mountain","plain","forest","road","road","road"],
        ["forest","plain","forest","mountain","forest","plain","plain","forest","plain","forest"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var units: Array = Logistics.equip_army([
        Roles.make_unit(EW,0,Vector2i(4,4),"ew"),
        Roles.make_unit("G",0,Vector2i(2,4),"line"),
        Roles.make_unit("R",0,Vector2i(6,4),"scout"),
        Roles.make_unit("N",1,Vector2i(1,0),"line"),
        Roles.make_unit("S",1,Vector2i(8,7),"line")
    ])
    units[3]["hp"] = 7
    return {"field":{"units":Turns.begin_turn(units,0),"terrain":terrain(),"faction":0,"winner":-1},
        "turn":1,"history":[],"status":"active","failure":"","decision":"","events_seen":[],
        "charge":3,"electronic":"","integrity":3,"stable":0,"recovered":false}

static func choice_pending(state: Dictionary) -> bool:
    return state["decision"].is_empty()

static func reachable(state: Dictionary, id: String) -> Dictionary:
    if state["status"] != "active" or choice_pending(state):
        return {}
    return Field.reachable(state["field"],id,0,state["field"]["terrain"])

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func _move(state: Dictionary, order: String, parts: PackedStringArray) -> bool:
    var cell := Vector2i(parts[2].to_int(),parts[3].to_int())
    if order != move_order(parts[1],cell):
        return false
    var field: Dictionary = state["field"]
    var moved: Dictionary = Move.move(field["units"],parts[1],cell,0,field["terrain"])
    if not moved["valid"]:
        return false
    field["units"] = moved["units"]
    return true

static func _electronics(state: Dictionary, order: String) -> bool:
    var protection: bool = order == "shield"
    if state["charge"] == 0 or (state["decision"] == "grid") != protection:
        return false
    var field: Dictionary = state["field"]
    var operator: Dictionary = Field.unit(field,EW)
    if not Turns.can_act(operator,0) or Field.distance(operator["pos"],Maps.at(state,GRID) if protection else Maps.at(state,JAMMER)) > 2:
        return false
    field["units"] = Turns.mark_acted(field["units"],EW,0)["units"]
    state["charge"] -= 1
    state["electronic"] = order
    state["events_seen"].append(order)
    return true

static func _holds(field: Dictionary, ids: Array, cell: Vector2i) -> bool:
    return ids.any(func(id): return Field.unit(field,id)["hp"] > 0 and Field.unit(field,id)["pos"] == cell)

static func _recover(state: Dictionary) -> bool:
    var field: Dictionary = state["field"]
    if state["decision"] != "relay" or state["recovered"] or state["electronic"] != "jam":
        return false
    if not _holds(field,["R"],Maps.at(state,RELAY)) or not Turns.can_act(Field.unit(field,"R"),0):
        return false
    field["units"] = Turns.mark_acted(field["units"],"R",0)["units"]
    state["recovered"] = true
    state["events_seen"].append("recovered")
    return true

static func _win(state: Dictionary) -> void:
    state["status"] = "won"
    state["events_seen"].append(state["decision"]+"_win")

static func _round(state: Dictionary) -> void:
    var field: Dictionary = state["field"]
    field["units"] = Turns.begin_turn(field["units"],1)
    if state["decision"] == "grid":
        Field.approach(field,"N",1,Maps.at(state,GRID))
        for id in Field.targets(field,"N",["G","R",EW]):
            if Field.fire(field,"N",id,1):
                break
        if state["electronic"] == "shield" and _holds(field,["G","R"],Maps.at(state,GRID)):
            state["stable"] += 1
            if state["stable"] == 3:
                _win(state)
                return
        else:
            state["integrity"] -= 1
            if state["integrity"] == 0:
                state["status"] = "lost"
                state["failure"] = "grid"
                return
    elif state["electronic"] != "jam":
        Field.approach(field,"S",1,Maps.at(state,EXIT) if state["recovered"] else Maps.at(state,RELAY))
        for id in Field.targets(field,"S",["R",EW,"G"]):
            if Field.fire(field,"S",id,1):
                break
    if state["decision"] == "relay" and Field.unit(field,"R")["hp"] <= 0:
        state["status"] = "lost"
        state["failure"] = "scout"
        return
    state["electronic"] = ""
    field["units"] = Turns.begin_turn(field["units"],0)
    if state["turn"] == Level.limit(state,LIMIT,CHAPTER):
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
    if choice_pending(state):
        if not order in ["grid","relay"]:
            return denied
        next["decision"] = order
        next["events_seen"].append(order)
    elif order == "end":
        _round(next)
    elif order in ["shield","jam"]:
        if not _electronics(next,order):
            return denied
    elif order == "scan":
        if not _recover(next):
            return denied
    elif order == "extract":
        if not state["recovered"] or not _holds(state["field"],["R"],Maps.at(state,EXIT)):
            return denied
        _win(next)
    elif parts.size() == 4 and parts[0] == "move" and parts[1] in ALLIES:
        if not _move(next,order,parts):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in ["G","R"] and parts[2] in ["N","S"]:
        if not Field.fire(next["field"],parts[1],parts[2],0):
            return denied
    else:
        return denied
    next["history"].append(order)
    return {"valid":true,"state":next}

static func progress_text(state: Dictionary) -> String:
    var mission := "Selecciona una orden"
    if state["decision"] == "grid":
        mission = "Estabilidad %d/3 · Integridad %d/3" % [state["stable"],state["integrity"]]
    elif state["decision"] == "relay":
        mission = "Registro recuperado" if state["recovered"] else "Registro por recuperar"
    return "Ronda %d/%d · Interferencia: %d cargas\n%s" % [state["turn"],Level.limit(state,LIMIT,CHAPTER),state["charge"],mission]

static func completed(state: Dictionary) -> bool:
    return state.get("status") == "won" and not encode(state).is_empty()

static func narrative_record(state: Dictionary) -> Dictionary:
    if not completed(state):
        return {}
    var objective: String = state["decision"]
    return {"flags":["c28_"+objective+"_preservado"],"decision":{"infrastructure":objective,"electronic_branch":"protection" if objective == "grid" else "interference"}}

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
