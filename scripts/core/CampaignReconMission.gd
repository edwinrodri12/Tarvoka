extends RefCounted
class_name TarvokaCampaignReconMission

# C02 is a peaceful recon field, NOT a skirmish with fake hostile soldiers.
# Movement and sight reuse the authoritative core. Mission completion is
# confirmation + explicit extraction; no elimination winner is consulted.
const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")

const VERSION := 1
const CHAPTER := "C02"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const TURN_LIMIT := 10
const EXTRACTION := Vector2i(1,4)
const REPEATERS := {"R1":Vector2i(5,1),"R2":Vector2i(7,5)}
# Prototype observation markers, never units, blockers or attack targets.
const NEUTRAL := {"N1":Vector2i(5,0),"N2":Vector2i(9,5)}
const ROSTER := {"C02_S1":"scout","C02_S2":"scout","C02_G1":"line","V1":"uav_recon"}
const READERS := ["scout","uav_recon"]
const EVENTS := {
    "contact":"Contactos en el corredor. No hay confirmación de hostilidad.",
    "records":"Dos minutos sin registro central. Conserva ambas copias.",
    "extraction":"Nudo Siete solicita técnicos: inestabilidad en alimentación secundaria."
}

static func start(edition: int = Maps.edition) -> Dictionary:
    var state: Dictionary = Maps.expand(CHAPTER,_opening(),edition)
    # What the scouts see first depends on the map.
    _observe(state)
    return state if valid(state) else {}

static func _opening() -> Dictionary:
    var units: Array = [
        Roles.make_unit("C02_S1",0,Vector2i(1,3),"scout"),
        Roles.make_unit("C02_S2",0,Vector2i(1,5),"scout"),
        Roles.make_unit("C02_G1",0,Vector2i(2,4),"line")
    ]
    var field: Dictionary = Visibility.update_exploration({
        "units":Turns.begin_turn(units,0),"terrain":Scenarios.terrain(1),
        "faction":0,"fog_enabled":true
    })
    var state := {"version":VERSION,"id":CHAPTER,"turn":1,"status":"active",
        "failure":"","confirmed":[],"seen_neutral":[],"events_seen":[],"field":field}
    _observe(state)
    return state if valid(state) else {}

static func _scout_count(field: Dictionary) -> int:
    var count := 0
    for unit in field.get("units",[]):
        if unit is Dictionary and unit.get("role") == "scout" and unit.get("faction") == 0 and int(unit.get("hp",0)) > 0:
            count += 1
    return count

# The drone reads a repeater as well as a scout does. It is not a scout: it
# carries nobody out and the mission does not outlive the team on foot.
static func _scout_at(field: Dictionary, position: Vector2i, radius: int, roles: Array = ["scout"]) -> bool:
    for unit in field.get("units",[]):
        if not unit is Dictionary or unit.get("role") not in roles or unit.get("faction") != 0 or int(unit.get("hp",0)) <= 0:
            continue
        var cell: Vector2i = unit["pos"]
        if absi(cell.x-position.x)+absi(cell.y-position.y) <= radius:
            return true
    return false

static func _event(state: Dictionary, id: String, fresh: Array) -> void:
    if not id in state["events_seen"]:
        state["events_seen"].append(id)
        fresh.append({"id":id,"text":EVENTS[id]})

static func _observe(state: Dictionary) -> Array:
    var fresh: Array = []
    var sight: Dictionary = Visibility.visible_cells(state["field"],0)
    for id in NEUTRAL:
        if sight.has(Maps.at(state,NEUTRAL)[id]) and not id in state["seen_neutral"]:
            state["seen_neutral"].append(id)
    if not state["seen_neutral"].is_empty():
        _event(state,"contact",fresh)
    for id in REPEATERS:
        if not id in state["confirmed"] and sight.has(Maps.at(state,REPEATERS)[id]) and _scout_at(state["field"],Maps.at(state,REPEATERS)[id],1,READERS):
            state["confirmed"].append(id)
    if state["confirmed"].size() == REPEATERS.size():
        _event(state,"records",fresh)
    return fresh

static func _denied(state: Dictionary) -> Dictionary:
    return {"valid":false,"state":state.duplicate(true),"events":[]}

static func move(state: Dictionary, unit_id: String, destination: Vector2i) -> Dictionary:
    if not valid(state) or state["status"] != "active":
        return _denied(state)
    var field: Dictionary = state["field"]
    if not Visibility.visible_cells(field,0).has(destination):
        return _denied(state)
    var action: Dictionary = Move.move(field["units"],unit_id,destination,0,field["terrain"])
    if not action.get("valid",false):
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    next["field"]["units"] = action["units"]
    next["field"] = Visibility.update_exploration(next["field"])
    var fresh: Array = _observe(next)
    return {"valid":true,"state":next,"events":fresh,"cost":action["cost"]}

static func end_turn(state: Dictionary) -> Dictionary:
    # The relaxed validation is only for evaluating authoritative scout loss;
    # it does not allow saving an unresolved active checkpoint.
    if not _valid(state,true) or state["status"] != "active":
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    var fresh: Array = _observe(next)
    if _scout_count(next["field"]) == 0:
        next["status"] = "failed"
        next["failure"] = "lost_scouts"
    elif int(next["turn"]) == Level.limit(state,TURN_LIMIT,CHAPTER):
        next["status"] = "failed"
        next["failure"] = "timeout"
    else:
        next["turn"] = int(next["turn"])+1
        next["field"]["units"] = Turns.begin_turn(next["field"]["units"],0)
        next["field"] = Visibility.update_exploration(next["field"])
    return {"valid":true,"state":next,"events":fresh}

static func extract(state: Dictionary) -> Dictionary:
    if not valid(state) or state["status"] != "active" or state["confirmed"].size() != REPEATERS.size() or not _scout_at(state["field"],Maps.at(state,EXTRACTION),0):
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    next["status"] = "completed"
    var fresh: Array = []
    _event(next,"extraction",fresh)
    return {"valid":true,"state":next,"events":fresh}

static func available_unlocks(state: Dictionary) -> Array:
    return ["G03"] if valid(state) and state["status"] == "completed" else []

# Safe presentation snapshot: neutral observations never enter battle units.
# Unexplored terrain is masked by the same projection as the live core.
static func observed(state: Dictionary) -> Dictionary:
    if not valid(state):
        return {}
    var field: Dictionary = state["field"]
    var sight: Dictionary = Visibility.visible_cells(field,0)
    var explored: Dictionary = Visibility.explored_cells(field,0)
    var contacts: Array = []
    for id in NEUTRAL:
        if id in state["seen_neutral"]:
            contacts.append({"id":id,"pos":Maps.at(state,NEUTRAL)[id],"visible":sight.has(Maps.at(state,NEUTRAL)[id]),"hostile":false,"targetable":false})
    return {"field":Visibility.observed_state(field,0),"visible":sight.keys(),
        "explored":explored.keys(),"neutral":contacts,"repeaters":Maps.at(state,REPEATERS).duplicate(),
        "extraction":Maps.at(state,EXTRACTION),"confirmed":state["confirmed"].duplicate(),
        "turn":state["turn"],"limit":Level.limit(state,TURN_LIMIT,CHAPTER),"status":state["status"],
        "failure":state["failure"],"events_seen":state["events_seen"].duplicate(),
        "can_extract":state["status"] == "active" and state["confirmed"].size() == REPEATERS.size() and _scout_at(field,Maps.at(state,EXTRACTION),0)}

# Adapter solely for the existing v1 wire codec: it requires a derived
# elimination winner. This transient field never exists in the mission
# state, observation, objective resolution or UI.
static func _field_wire(field: Dictionary) -> String:
    var detached: Dictionary = field.duplicate(true)
    detached["winner"] = Turns.winner(detached["units"])
    return Codec.encode(detached)

static func _unique_allowed(values: Variant, allowed: Array) -> bool:
    if not values is Array or values.size() > allowed.size():
        return false
    var seen := {}
    for value in values:
        if not value is String or not value in allowed or seen.has(value):
            return false
        seen[value] = true
    return true

static func valid(state: Dictionary) -> bool:
    return _valid(state,false)

static func _valid(state: Dictionary, allow_unresolved_loss: bool) -> bool:
    if not Level.fits(state,9) or state.get("id") != CHAPTER or not state.get("version") is int or state["version"] != VERSION:
        return false
    if not state.get("turn") is int or int(state["turn"]) < 1 or int(state["turn"]) > Level.limit(state,TURN_LIMIT,CHAPTER):
        return false
    if state.get("status") not in ["active","completed","failed"] or not state.get("failure") is String:
        return false
    if not _unique_allowed(state.get("confirmed"),REPEATERS.keys()) or not _unique_allowed(state.get("seen_neutral"),NEUTRAL.keys()) or not _unique_allowed(state.get("events_seen"),EVENTS.keys()):
        return false
    if not state.get("field") is Dictionary:
        return false
    var field: Dictionary = state["field"]
    if field.size() != 6 or field.has("winner") or field.get("faction") != 0 or field.get("fog_enabled") != true:
        return false
    if field.get("terrain") != Maps.expected(CHAPTER,state,Scenarios.terrain(1)) or not field.get("units") is Array or field["units"].size() != Maps.present(state,ROSTER).size():
        return false
    if not field.get("explored") is Dictionary or not field.get("contacts") is Dictionary or field["contacts"] != {"0":{},"1":{}}:
        return false
    var ids := {}
    for unit in field["units"]:
        if not unit is Dictionary or not unit.get("id") is String or not ROSTER.has(unit["id"]) or ids.has(unit["id"]):
            return false
        ids[unit["id"]] = true
        if unit.get("role") != ROSTER[unit["id"]] or unit.get("faction") != 0 or unit.get("acted") != false or not unit.get("pos") is Vector2i:
            return false
        var canonical: Dictionary = Roles.make_unit(unit["id"],0,unit["pos"],unit["role"])
        if not unit.get("hp") is int or unit["hp"] < 0 or unit["hp"] > canonical["hp"]:
            return false
        canonical["hp"] = unit["hp"]
        if unit.has("moved"):
            if not unit["moved"] is bool:
                return false
            canonical["moved"] = unit["moved"]
        if canonical != unit:
            return false
    if _field_wire(field).is_empty():
        return false
    var known: Dictionary = Visibility.explored_cells(field,0)
    var sight: Dictionary = Visibility.visible_cells(field,0)
    for id in NEUTRAL:
        if sight.has(Maps.at(state,NEUTRAL)[id]) and not id in state["seen_neutral"]:
            return false
    for id in REPEATERS:
        if sight.has(Maps.at(state,REPEATERS)[id]) and _scout_at(field,Maps.at(state,REPEATERS)[id],1,READERS) and not id in state["confirmed"]:
            return false
    for id in state["confirmed"]:
        if not known.has(Maps.at(state,REPEATERS)[id]):
            return false
    for id in state["seen_neutral"]:
        if not known.has(Maps.at(state,NEUTRAL)[id]):
            return false
    if ("contact" in state["events_seen"]) != (not state["seen_neutral"].is_empty()):
        return false
    if ("records" in state["events_seen"]) != (state["confirmed"].size() == REPEATERS.size()):
        return false
    if ("extraction" in state["events_seen"]) != (state["status"] == "completed"):
        return false
    var living: int = _scout_count(field)
    match state["status"]:
        "active":
            return state["failure"].is_empty() and (living > 0 or allow_unresolved_loss)
        "completed":
            return state["failure"].is_empty() and state["confirmed"].size() == REPEATERS.size() and _scout_at(field,Maps.at(state,EXTRACTION),0)
        "failed":
            return (state["failure"] == "lost_scouts" and living == 0) or (state["failure"] == "timeout" and state["turn"] == Level.limit(state,TURN_LIMIT,CHAPTER) and living > 0)
    return false

static func encode(state: Dictionary) -> String:
    if not valid(state):
        return ""
    var metadata: Dictionary = state.duplicate(true)
    metadata.erase("field")
    return JSON.stringify({"recon":metadata,"field":JSON.parse_string(_field_wire(state["field"]))})

static func decode(raw: String) -> Dictionary:
    if raw.is_empty() or raw.to_utf8_buffer().size() > 262144:
        return {}
    var parser := JSON.new()
    if parser.parse(raw) != OK or not parser.data is Dictionary:
        return {}
    var data: Dictionary = parser.data
    if data.size() != 2 or not data.get("recon") is Dictionary or not data.get("field") is Dictionary:
        return {}
    var state: Dictionary = data["recon"].duplicate(true)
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
