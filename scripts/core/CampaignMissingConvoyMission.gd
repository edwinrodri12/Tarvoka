extends RefCounted

const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C27"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const LIMIT := 13
const SEARCH := "P"
const ESCORT := "C"
const RESCUE := "R"
const RAIDER := "E"
const TEAMS := [SEARCH,ESCORT,RESCUE]
const STATION := Vector2i(10,4)
const HARBOR := Vector2i(21,13)
const TRACKS := {"west":Vector2i(7,4),"east":Vector2i(15,10)}
const MANIFEST := Vector2i(15,9)
const DISTRESS := Vector2i(19,11)
const EVENTS := {
    "west":"PATRULLERO: Primera boya de la ruta. Su reloj señala que los mercantes giraron al este antes de perder contacto.",
    "east":"PATRULLERO: La segunda baliza repite una señal de socorro al sureste. Ya podemos fijar la posición.",
    "manifest":"PATRULLERO: Recuperamos el manifiesto. La carga de ambos mercantes eran equipos civiles de bombeo.",
    "supply":"ESTACIÓN: Carga entregada. La estación comparte una única cuenta de servicio sin reposición.",
    "rescue":"RESCATE: La tripulación está a bordo. La capitanía espera en el puerto del sureste.",
    "win":"Las tripulaciones llegan a puerto. La ruta del convoy se vuelve a dibujar con sus testimonios."
}

static func terrain() -> Array:
    var map: Array = []
    for y in range(18):
        var row: Array = []
        for x in range(24):
            var reef := (x >= 8 and x <= 10 and y >= 6 and y <= 12) or (x >= 14 and x <= 16 and y >= 4 and y <= 7)
            var coastal := x == 0 or (x == 1 and y < 6) or x >= 22
            row.append("mountain" if reef else ("plain" if coastal else "water"))
        map.append(row)
    return map

# This map was already large: it has a single edition.
static func start(_edition: int = 1) -> Dictionary:
    var units: Array = Logistics.equip_army([
        Roles.make_unit(SEARCH,0,Vector2i(3,8),"patrol"),
        Roles.make_unit(ESCORT,0,Vector2i(4,10),"corvette"),
        Roles.make_unit(RESCUE,0,Vector2i(3,10),"landing_ship"),
        Roles.make_unit(RAIDER,1,Vector2i(17,8),"missile_boat")
    ])
    units[0]["fuel"] = 13
    units[1]["fuel"] = 34
    units[2]["fuel"] = 32
    units[3]["hp"] = 5
    var field := Visibility.update_exploration({
        "units":Turns.begin_turn(units,0),"terrain":terrain(),"faction":0,"fog_enabled":true,
        "economy":{"modern":true,"credits":[108,0],"sites":[{"kind":"shipyard","owner":0,"pos":STATION}]}
    })
    return {"field":field,"history":[],"status":"active","failure":"","turn":1,
        "tracks":[],"manifest":false,"survivors":false,"events_seen":[]}

static func choice_pending(_state: Dictionary) -> bool:
    return false

static func observed(state: Dictionary) -> Dictionary:
    var field: Dictionary = state["field"]
    var sight: Dictionary = Visibility.sight_snapshot(field,0)
    return {"field":Visibility.observed_state(field,0),"visible":sight["visible"],"explored":sight["explored"],
        "tracks":state["tracks"],"manifest":state["manifest"],"survivors":state["survivors"]}

static func discovered_markers(view: Dictionary) -> Dictionary:
    var cells: Dictionary = Visibility.explored_cells(view["field"],0)
    var result := {}
    if not "west" in view["tracks"] and cells.has(TRACKS["west"]):
        result[TRACKS["west"]] = "BALIZA"
    if "west" in view["tracks"] and not "east" in view["tracks"] and cells.has(TRACKS["east"]):
        result[TRACKS["east"]] = "RASTRO"
    if "east" in view["tracks"]:
        if not view["manifest"] and cells.has(MANIFEST):
            result[MANIFEST] = "MANIFIESTO"
        if not view["survivors"]:
            result[DISTRESS] = "NÁUFRAGOS"
    return result

static func reachable(state: Dictionary, id: String) -> Dictionary:
    if state.get("status") != "active":
        return {}
    var field: Dictionary = Visibility.observed_state(state["field"],0)
    var cells: Dictionary = Field.reachable(field,id,0,field["terrain"])
    var visible: Dictionary = Visibility.visible_cells(state["field"],0)
    for cell in cells.keys():
        if not visible.has(cell):
            cells.erase(cell)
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
    state["field"] = Visibility.update_exploration_owned(field)
    return true

static func _in_range(field: Dictionary, id: String, cell: Vector2i) -> bool:
    var ship: Dictionary = Field.unit(field,id)
    return Turns.can_act(ship,0) and Field.distance(ship["pos"],cell) <= 1 and Visibility.visible_cells(field,0).has(cell)

static func _scan(state: Dictionary, ref: String) -> bool:
    var field: Dictionary = state["field"]
    if ref == "manifest":
        if state["manifest"] or not "east" in state["tracks"] or not _in_range(field,SEARCH,MANIFEST):
            return false
        state["manifest"] = true
    else:
        if not TRACKS.has(ref) or ref in state["tracks"] or (ref == "east" and not "west" in state["tracks"]):
            return false
        if not _in_range(field,SEARCH,TRACKS[ref]):
            return false
        state["tracks"].append(ref)
    field["units"] = Turns.mark_acted(field["units"],SEARCH,0)["units"]
    state["events_seen"].append(ref)
    return true

static func _recover(state: Dictionary) -> bool:
    var field: Dictionary = state["field"]
    if state["survivors"] or not "east" in state["tracks"] or not _in_range(field,RESCUE,DISTRESS):
        return false
    field["units"] = Turns.mark_acted(field["units"],RESCUE,0)["units"]
    state["survivors"] = true
    state["events_seen"].append("rescue")
    return true

static func _round(state: Dictionary) -> void:
    var field: Dictionary = Logistics.apply_turn_upkeep(state["field"])
    field["units"] = Turns.begin_turn(field["units"],1)
    if state["turn"] >= 5:
        Field.approach(field,RAIDER,1,DISTRESS)
        for id in Field.targets(field,RAIDER,[RESCUE,SEARCH,ESCORT]):
            if Visibility.is_unit_visible(field,1,id) and Field.fire(field,RAIDER,id,1):
                break
    field["units"] = Turns.begin_turn(field["units"],0)
    state["field"] = Visibility.update_exploration_owned(field)
    if Field.unit(field,RESCUE)["hp"] <= 0:
        state["status"] = "lost"
        state["failure"] = "rescue"
    elif not "east" in state["tracks"] and Field.unit(field,SEARCH)["hp"] <= 0:
        state["status"] = "lost"
        state["failure"] = "search"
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
        _round(next)
    elif order == "recover":
        if not _recover(next):
            return denied
    elif order == "deliver":
        if not state["survivors"] or Field.unit(state["field"],RESCUE)["pos"] != HARBOR:
            return denied
        next["status"] = "won"
        next["events_seen"].append("win")
    elif parts.size() == 2 and parts[0] == "scan":
        if not _scan(next,parts[1]):
            return denied
    elif parts.size() == 2 and parts[0] == "supply" and parts[1] in TEAMS:
        var result: Dictionary = Logistics.resupply(next["field"],parts[1])
        if not result["valid"]:
            return denied
        next["field"] = result["state"]
        next["events_seen"].append("supply")
    elif parts.size() == 4 and parts[0] == "move" and parts[1] in TEAMS:
        if not _move(next,order,parts):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in [SEARCH,ESCORT] and parts[2] == RAIDER:
        if not Visibility.is_unit_visible(next["field"],0,RAIDER) or not Field.fire(next["field"],parts[1],RAIDER,0):
            return denied
    else:
        return denied
    next["history"].append(order)
    return {"valid":true,"state":next}

static func progress_text(state: Dictionary) -> String:
    var field: Dictionary = state["field"]
    return "Ronda %d/%d · Rastros %d/2 · Patrullero %d combustible\nEstación %d créditos · Tripulación %s" % [
        state["turn"],Level.limit(state,LIMIT,CHAPTER),state["tracks"].size(),Field.unit(field,SEARCH)["fuel"],field["economy"]["credits"][0],
        "a bordo" if state["survivors"] else "sin recoger"]

static func completed(state: Dictionary) -> bool:
    return state.get("status") == "won" and not encode(state).is_empty()

static func narrative_record(state: Dictionary) -> Dictionary:
    if not completed(state):
        return {}
    return {"flags":["c27_tripulaciones_a_salvo"],"decision":{"manifest":state["manifest"],"resupplied":"supply" in state["events_seen"]}}

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
