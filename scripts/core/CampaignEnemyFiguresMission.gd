extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C29"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const LIMIT := 8
const SERVER := Vector2i(7,3)
const WITNESSES := Vector2i(7,6)
const ARCHIVE := Vector2i(8,2)
const DRONE := "U"
const SCOUT := "R"
const GUARD := "G"
const ALLIES := [DRONE,SCOUT,GUARD]
const EVENTS := {
    "correlated":"ANÁLISIS: El registro de Ámbar incluye el mismo sello horario. Podemos contrastarlo con el servidor.",
    "unlinked":"ANÁLISIS: La subestación quedó alimentada, pero no tenemos un registro del repetidor para cotejar las horas.",
    "server":"SERVIDOR: Los convoyes que nuestro informe llamaba militares llevaban equipos civiles y suministros de emergencia.",
    "witnesses":"TESTIGOS: Vimos el inventario antes de que cambiara de clasificación. Daremos fe de los originales.",
    "audit":"ANÁLISIS: Conservamos también la copia anterior a la reclasificación.",
    "win":"El Sindicato certifica el testimonio y conserva las cifras originales. Su parte de guerra tendrá que rectificarse."
}

static func terrain() -> Array:
    return [
        ["forest","forest","forest","mountain","forest","plain","forest","forest","mountain","forest"],
        ["plain","road","road","plain","forest","road","road","road","forest","forest"],
        ["forest","plain","road","road","road","road","road","road","road","plain"],
        ["plain","road","road","road","road","road","road","road","road","road"],
        ["forest","plain","road","road","road","road","road","road","forest","plain"],
        ["mountain","forest","plain","forest","road","road","road","road","road","road"],
        ["forest","plain","forest","forest","plain","road","road","road","road","road"],
        ["mountain","forest","plain","mountain","forest","plain","forest","forest","road","plain"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var units: Array = Logistics.equip_army([
        Roles.make_unit(DRONE,0,Vector2i(3,3),"ucav"),
        Roles.make_unit(SCOUT,0,Vector2i(3,4),"scout"),
        Roles.make_unit(GUARD,0,Vector2i(6,5),"line"),
        Roles.make_unit("T",1,SERVER,"line"),
        Roles.make_unit("N",1,Vector2i(9,6),"scout")
    ])
    units[0]["ammo"] = 2
    units[0]["fuel"] = 17
    units[3]["hp"] = 4
    units[4]["hp"] = 5
    return {"field":{"units":Turns.begin_turn(units,0),"terrain":terrain(),"faction":0,"winner":-1,
        "economy":{"modern":true,"sites":[],"credits":[0,0]}},
        "turn":1,"history":[],"status":"active","failure":"","dataset":"","audit":false,
        "server":false,"witnesses":false,"events_seen":[]}

static func begin(has_record: bool) -> Dictionary:
    return act(start(),"correlated" if has_record else "unlinked")["state"]

static func choice_pending(_state: Dictionary) -> bool:
    return false

static func reachable(state: Dictionary, id: String) -> Dictionary:
    if state["status"] != "active":
        return {}
    var cells: Dictionary = Field.reachable(state["field"],id,0,state["field"]["terrain"])
    if id != DRONE:
        cells.erase(Maps.at(state,WITNESSES))
    return cells

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func _move(state: Dictionary, order: String, parts: PackedStringArray) -> bool:
    var cell := Vector2i(parts[2].to_int(),parts[3].to_int())
    if order != move_order(parts[1],cell) or not reachable(state,parts[1]).has(cell):
        return false
    var field: Dictionary = state["field"]
    var result: Dictionary = Move.move(field["units"],parts[1],cell,0,field["terrain"])
    if not result["valid"]:
        return false
    field["units"] = result["units"]
    return true

static func _document(state: Dictionary, order: String) -> bool:
    var field: Dictionary = state["field"]
    var team: String = GUARD if order == "witnesses" else SCOUT
    var actor: Dictionary = Field.unit(field,team)
    if state[order] or not Turns.can_act(actor,0):
        return false
    if order == "witnesses":
        var threat: Dictionary = Field.unit(field,"N")
        if Field.distance(actor["pos"],Maps.at(state,WITNESSES)) != 1 or (threat["hp"] > 0 and Field.distance(threat["pos"],Maps.at(state,WITNESSES)) <= 1):
            return false
    elif order == "server":
        if actor["pos"] != Maps.at(state,SERVER) or state["turn"] >= 5:
            return false
    elif not state["server"] or actor["pos"] != Maps.at(state,ARCHIVE):
        return false
    field["units"] = Turns.mark_acted(field["units"],team,0)["units"]
    state[order] = true
    state["events_seen"].append(order)
    return true

static func _round(state: Dictionary) -> void:
    var field: Dictionary = Logistics.apply_turn_upkeep(state["field"])
    state["field"] = field
    field["units"] = Turns.begin_turn(field["units"],1)
    var threat: Dictionary = Field.unit(field,"N")
    if threat["hp"] > 0:
        if threat["pos"] == Maps.at(state,Vector2i(8,6)) and not state["witnesses"]:
            state["status"] = "lost"
            state["failure"] = "witnesses"
            return
        if not state["witnesses"]:
            var step: Dictionary = Move.move(field["units"],"N",Maps.at(state,Vector2i(8,6)),1,field["terrain"])
            if step["valid"]:
                field["units"] = step["units"]
        Field.fire(field,"N",GUARD,1)
    Field.fire(field,"T",SCOUT,1)
    field["units"] = Turns.begin_turn(field["units"],0)
    if not state["server"] and state["turn"] == 4:
        state["failure"] = "purge"
    elif Field.unit(field,SCOUT)["hp"] <= 0 and not state["server"]:
        state["failure"] = "scout"
    elif Field.unit(field,GUARD)["hp"] <= 0 and not state["witnesses"]:
        state["failure"] = "guard"
    elif state["turn"] == Level.limit(state,LIMIT,CHAPTER):
        state["failure"] = "deadline"
    else:
        state["turn"] += 1
    if not state["failure"].is_empty():
        state["status"] = "lost"

static func act(state: Dictionary, order: String) -> Dictionary:
    var denied := {"valid":false,"state":state}
    if state.get("status") != "active":
        return denied
    var next: Dictionary = state.duplicate(true)
    var parts := order.split(":")
    if state["dataset"].is_empty():
        if not order in ["correlated","unlinked"]:
            return denied
        next["dataset"] = order
        next["events_seen"].append(order)
    elif order == "end":
        _round(next)
    elif parts.size() == 2 and parts[0] in ["scan","contact"] and order in ["scan:server","scan:audit","contact:witnesses"]:
        if not _document(next,parts[1]):
            return denied
    elif order == "extract":
        if not state["server"] or not state["witnesses"]:
            return denied
        next["status"] = "won"
        next["events_seen"].append("win")
    elif parts.size() == 4 and parts[0] == "move" and parts[1] in ALLIES:
        if not _move(next,order,parts):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in ALLIES and parts[2] in ["T","N"]:
        if not Field.fire(next["field"],parts[1],parts[2],0):
            return denied
    else:
        return denied
    next["history"].append(order)
    return {"valid":true,"state":next}

static func progress_text(state: Dictionary) -> String:
    var drone: Dictionary = Field.unit(state["field"],DRONE)
    return "Ronda %d/%d · Dron: %d disparos · %d combustible\nServidor %s · Testigos %s" % [
        state["turn"],Level.limit(state,LIMIT,CHAPTER),drone["ammo"],drone["fuel"],"copiado" if state["server"] else "por copiar",
        "protegidos" if state["witnesses"] else "sin proteger"]

static func completed(state: Dictionary) -> bool:
    return state.get("status") == "won" and not encode(state).is_empty()

static func narrative_record(state: Dictionary) -> Dictionary:
    if not completed(state):
        return {}
    return {"flags":["c29_cifras_certificadas"],"decision":{"original_backup":state["audit"],"ambers_log":state["dataset"] == "correlated"}}

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act,true)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act,true)
