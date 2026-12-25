extends RefCounted
class_name TarvokaCampaignRescueMission

# C03 is a noncombat emergency scenario. The two rubble cells are physically
# blocked for movement, not just decorative. No enemy army or elimination
# victory, no invented tech bonuses, no damage hidden behind the turn timer.
const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const VERSION := 1
const CHAPTER := "C03"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const TURN_LIMIT := 12
const SUBSTATION := Vector2i(4,3)
const HOSPITAL := Vector2i(6,5)
const EVACUATION := Vector2i(8,5)
const ARCHIVE := Vector2i(6,1)
const RUBBLE := [Vector2i(5,3),Vector2i(5,4)]
const ROSTER := {"C03_E1":"engineer","C03_E2":"engineer","C03_G1":"line","C03_G2":"line","V1":"transport_heli"}
const EVENTS := {
    "first_repair":"Potencia auxiliar recuperada. Prioridad absoluta al hospital.",
    "hospital":"Conexión hospitalaria restablecida. Verifica la salida.",
    "warning":"Cinco turnos antes del cierre de emergencia.",
    "archive":"Registros locales preservados. Aún no explican la causa del incidente.",
    "evacuation":"El hospital vuelve a recibir energía y el corredor está abierto."
}

static func terrain() -> Array:
    var map: Array = Scenarios.terrain(0)
    for x in range(10):
        map[3][x] = "road"
        map[5][x] = "road"
    for y in range(1,6):
        map[y][4] = "road"
        map[y][6] = "road"
    return map

# The existing ground rules understand impassable water. This private
# scenario adapter uses that sentinel only for routing; no water is stored
# in the public industrial map or rendered as water by a future C03 UI.
static func _routing_terrain(state: Dictionary) -> Array:
    var map: Array = state["field"]["terrain"].duplicate(true)
    for cell in Maps.at(state,RUBBLE):
        map[cell.y][cell.x] = "water"
    return map

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var army: Array = [
        Roles.make_unit("C03_E1",0,Vector2i(1,3),"engineer"),
        Roles.make_unit("C03_E2",0,Vector2i(2,5),"engineer"),
        Roles.make_unit("C03_G1",0,Vector2i(1,5),"line"),
        Roles.make_unit("C03_G2",0,Vector2i(2,2),"line")
    ]
    var state := {"version":VERSION,"id":CHAPTER,"turn":1,"status":"active",
        "failure":"","repaired":[],"archive_recovered":false,"events_seen":[],
        "field":{"units":Turns.begin_turn(army,0),"terrain":terrain(),"faction":0}}
    return state if valid(state) else {}

static func _denied(state: Dictionary) -> Dictionary:
    return {"valid":false,"state":state.duplicate(true),"events":[]}

static func _find(state: Dictionary, id: String) -> int:
    var units: Array = state["field"]["units"]
    for i in range(units.size()):
        if units[i]["id"] == id:
            return i
    return -1

static func _engineers(field: Dictionary) -> int:
    var count := 0
    for unit in field["units"]:
        if unit["role"] == "engineer" and int(unit["hp"]) > 0:
            count += 1
    return count

static func _event(state: Dictionary, id: String, fresh: Array) -> void:
    if not id in state["events_seen"]:
        state["events_seen"].append(id)
        fresh.append({"id":id,"text":EVENTS[id]})

static func _spend_action(unit: Dictionary) -> void:
    unit["acted"] = true
    unit["moved"] = true

static func move(state: Dictionary, id: String, destination: Vector2i) -> Dictionary:
    if not valid(state) or state["status"] != "active" or destination in Maps.at(state,RUBBLE):
        return _denied(state)
    var action: Dictionary = Move.move(state["field"]["units"],id,destination,0,_routing_terrain(state))
    if not action.get("valid",false):
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    next["field"]["units"] = action["units"]
    return {"valid":true,"state":next,"events":[],"cost":action["cost"]}

# Repairs are local scenario operations, not a free global G05 technology.
# Occupy the node and spend the unit's remaining action (move + action is legal).
static func repair_site(state: Dictionary, id: String, site: String) -> Dictionary:
    if not valid(state) or state["status"] != "active":
        return _denied(state)
    var position: Vector2i
    match site:
        "substation":
            position = Maps.at(state,SUBSTATION)
            if not state["repaired"].is_empty():
                return _denied(state)
        "hospital":
            position = Maps.at(state,HOSPITAL)
            if state["repaired"] != ["substation"]:
                return _denied(state)
        _:
            return _denied(state)
    var index: int = _find(state,id)
    if index < 0:
        return _denied(state)
    var unit: Dictionary = state["field"]["units"][index]
    if unit["role"] != "engineer" or unit["pos"] != position or not Turns.can_act(unit,0):
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    next["repaired"].append(site)
    _spend_action(next["field"]["units"][index])
    var fresh: Array = []
    _event(next,"first_repair" if site == "substation" else "hospital",fresh)
    return {"valid":true,"state":next,"events":fresh}

static func recover_archive(state: Dictionary, id: String) -> Dictionary:
    if not valid(state) or state["status"] != "active" or state["archive_recovered"]:
        return _denied(state)
    var index: int = _find(state,id)
    if index < 0:
        return _denied(state)
    var unit: Dictionary = state["field"]["units"][index]
    if unit["pos"] != Maps.at(state,ARCHIVE) or not Turns.can_act(unit,0):
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    next["archive_recovered"] = true
    _spend_action(next["field"]["units"][index])
    var fresh: Array = []
    _event(next,"archive",fresh)
    return {"valid":true,"state":next,"events":fresh}

static func verify_evacuation(state: Dictionary, id: String) -> Dictionary:
    if not valid(state) or state["status"] != "active" or state["repaired"] != ["substation","hospital"]:
        return _denied(state)
    var index: int = _find(state,id)
    if index < 0:
        return _denied(state)
    var unit: Dictionary = state["field"]["units"][index]
    if unit["pos"] != Maps.at(state,EVACUATION) or not Turns.can_act(unit,0):
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    _spend_action(next["field"]["units"][index])
    next["status"] = "completed"
    var fresh: Array = []
    _event(next,"evacuation",fresh)
    return {"valid":true,"state":next,"events":fresh}

static func end_turn(state: Dictionary) -> Dictionary:
    if not _valid(state,true) or state["status"] != "active":
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    var fresh: Array = []
    if _engineers(next["field"]) == 0:
        next["status"] = "failed"
        next["failure"] = "lost_engineers"
    elif int(next["turn"]) == Level.limit(state,TURN_LIMIT,CHAPTER):
        next["status"] = "failed"
        next["failure"] = "timeout"
    else:
        next["turn"] = int(next["turn"])+1
        next["field"]["units"] = Turns.begin_turn(next["field"]["units"],0)
        if next["turn"] == Level.limit(state,TURN_LIMIT,CHAPTER)-4:
            _event(next,"warning",fresh)
    return {"valid":true,"state":next,"events":fresh}

static func available_unlocks(state: Dictionary) -> Array:
    return ["G05"] if valid(state) and state["status"] == "completed" else []

static func narrative_flags(state: Dictionary) -> Array:
    if not valid(state) or state["status"] != "completed":
        return []
    var flags := ["c03_hospital_operativo","c03_ruta_evacuacion_abierta"]
    if state["archive_recovered"]:
        flags.append("c03_archivo_salvado")
    return flags

# A single mission-owned preview matches the exact movement parameters and
# physical rubble used by move(). UI does not invent paths or action rules.
static func reachable(state: Dictionary, id: String) -> Dictionary:
    if not valid(state) or state["status"] != "active":
        return {}
    var index: int = _find(state,id)
    if index < 0:
        return {}
    var units: Array = state["field"]["units"]
    var unit: Dictionary = units[index]
    if not Turns.can_move(unit,0):
        return {}
    var transit: Array[Vector2i] = []
    for other in units:
        if other["id"] != id and int(other["hp"]) > 0:
            transit.append(other["pos"])
    var blocked: Array[Vector2i] = []
    var route: Dictionary = Rules.reachable(unit["pos"],Logistics.movement_budget(unit),
        _routing_terrain(state),blocked,Domains.domain(unit),Logistics.road_fast(unit),
        transit,"clear",Weather.traction(unit))
    route.erase(unit["pos"])
    # The helicopter goes over the rubble; nobody stops on it.
    for cell in Maps.at(state,RUBBLE):
        route.erase(cell)
    return route

# At most one site operation is available for a selected unit. It is
# deliberately a preview of the same authoritative commands, not a second
# independent eligibility implementation.
static func site_action(state: Dictionary, id: String) -> String:
    if not valid(state) or state["status"] != "active":
        return ""
    var index: int = _find(state,id)
    if index < 0:
        return ""
    var unit: Dictionary = state["field"]["units"][index]
    if not Turns.can_act(unit,0):
        return ""
    match unit["pos"]-Maps.origin(state):
        SUBSTATION:
            return "substation" if repair_site(state,id,"substation")["valid"] else ""
        HOSPITAL:
            return "hospital" if repair_site(state,id,"hospital")["valid"] else ""
        ARCHIVE:
            return "archive" if recover_archive(state,id)["valid"] else ""
        EVACUATION:
            return "evacuation" if verify_evacuation(state,id)["valid"] else ""
    return ""

static func perform_site_action(state: Dictionary, id: String, action: String) -> Dictionary:
    match action:
        "substation","hospital":
            return repair_site(state,id,action)
        "archive":
            return recover_archive(state,id)
        "evacuation":
            return verify_evacuation(state,id)
    return _denied(state)

static func observed(state: Dictionary) -> Dictionary:
    if not valid(state):
        return {}
    return {"field":state["field"].duplicate(true),"turn":state["turn"],"limit":Level.limit(state,TURN_LIMIT,CHAPTER),
        "status":state["status"],"failure":state["failure"],"repaired":state["repaired"].duplicate(),
        "archive_recovered":state["archive_recovered"],"events_seen":state["events_seen"].duplicate(),
        "sites":{"substation":Maps.at(state,SUBSTATION),"hospital":Maps.at(state,HOSPITAL),"archive":Maps.at(state,ARCHIVE),"evacuation":Maps.at(state,EVACUATION)},
        "rubble":Maps.at(state,RUBBLE).duplicate()}

# Reuse the existing wire validator for position/stats and strip its
# transient elimination winner; the mission owns victory independently.
static func _field_wire(field: Dictionary) -> String:
    var detached: Dictionary = field.duplicate(true)
    detached["winner"] = Turns.winner(detached["units"])
    return Codec.encode(detached)

static func valid(state: Dictionary) -> bool:
    return _valid(state,false)

static func _valid(state: Dictionary, allow_loss: bool) -> bool:
    if not Level.fits(state,9) or state.get("id") != CHAPTER or not state.get("version") is int or state["version"] != VERSION:
        return false
    if not state.get("turn") is int or state["turn"] < 1 or state["turn"] > Level.limit(state,TURN_LIMIT,CHAPTER):
        return false
    if state.get("status") not in ["active","completed","failed"] or not state.get("failure") is String:
        return false
    if not state.get("repaired") is Array or state["repaired"] not in [[],["substation"],["substation","hospital"]]:
        return false
    if not state.get("archive_recovered") is bool or not state.get("events_seen") is Array or not state.get("field") is Dictionary:
        return false
    var field: Dictionary = state["field"]
    if field.size() != 3 or field.get("faction") != 0 or field.get("terrain") != Maps.expected(CHAPTER,state,terrain()) or not field.get("units") is Array or field["units"].size() != Maps.present(state,ROSTER).size():
        return false
    var ids := {}
    var exit_verified := false
    for unit in field["units"]:
        if not unit is Dictionary or not unit.get("id") is String or not ROSTER.has(unit["id"]) or ids.has(unit["id"]):
            return false
        ids[unit["id"]] = true
        if unit.get("role") != ROSTER[unit["id"]] or unit.get("faction") != 0 or not unit.get("pos") is Vector2i or unit["pos"] in Maps.at(state,RUBBLE):
            return false
        var canonical: Dictionary = Roles.make_unit(unit["id"],0,unit["pos"],unit["role"])
        if not unit.get("hp") is int or unit["hp"] < 0 or unit["hp"] > canonical["hp"] or not unit.get("acted") is bool:
            return false
        canonical["hp"] = unit["hp"]
        canonical["acted"] = unit["acted"]
        if unit.has("moved"):
            if not unit["moved"] is bool:
                return false
            canonical["moved"] = unit["moved"]
        if unit["acted"] and not unit.get("moved",false):
            return false
        if canonical != unit:
            return false
        if unit["pos"] == Maps.at(state,EVACUATION) and unit["hp"] > 0 and unit["acted"]:
            exit_verified = true
    if _field_wire(field).is_empty():
        return false
    var expected_events: Array = []
    if "substation" in state["repaired"]:
        expected_events.append("first_repair")
    if "hospital" in state["repaired"]:
        expected_events.append("hospital")
    if state["archive_recovered"]:
        expected_events.append("archive")
    if state["turn"] >= Level.limit(state,TURN_LIMIT,CHAPTER)-4:
        expected_events.append("warning")
    if state["status"] == "completed":
        expected_events.append("evacuation")
    if state["events_seen"].size() != expected_events.size():
        return false
    var seen := {}
    for event in state["events_seen"]:
        if not event is String or not event in expected_events or seen.has(event):
            return false
        seen[event] = true
    if "hospital" in seen and state["events_seen"].find("hospital") < state["events_seen"].find("first_repair"):
        return false
    if "evacuation" in seen and state["events_seen"].back() != "evacuation":
        return false
    var living: int = _engineers(field)
    match state["status"]:
        "active":
            return state["failure"].is_empty() and (living > 0 or allow_loss)
        "completed":
            return living > 0 and state["failure"].is_empty() and state["repaired"] == ["substation","hospital"] and exit_verified
        "failed":
            return (state["failure"] == "lost_engineers" and living == 0) or (state["failure"] == "timeout" and living > 0 and state["turn"] == Level.limit(state,TURN_LIMIT,CHAPTER))
    return false

static func encode(state: Dictionary) -> String:
    if not valid(state):
        return ""
    var metadata: Dictionary = state.duplicate(true)
    metadata.erase("field")
    return JSON.stringify({"rescue":metadata,"field":JSON.parse_string(_field_wire(state["field"]))})

static func decode(raw: String) -> Dictionary:
    if raw.is_empty() or raw.to_utf8_buffer().size() > 262144:
        return {}
    var parser := JSON.new()
    if parser.parse(raw) != OK or not parser.data is Dictionary:
        return {}
    var data: Dictionary = parser.data
    if data.size() != 2 or not data.get("rescue") is Dictionary or not data.get("field") is Dictionary:
        return {}
    var state: Dictionary = data["rescue"].duplicate(true)
    for key in ["version","turn"]:
        var value: Variant = state.get(key)
        if not (value is int or value is float) or not is_finite(float(value)) or float(value) != float(int(value)):
            return {}
        state[key] = int(value)
    var field: Dictionary = Codec.decode(JSON.stringify(data["field"]))
    if field.is_empty():
        return {}
    field.erase("winner")
    state["field"] = field
    return state if valid(state) else {}
