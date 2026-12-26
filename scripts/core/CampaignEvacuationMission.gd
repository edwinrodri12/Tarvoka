extends RefCounted
class_name TarvokaCampaignEvacuationMission

# C05 introduces the existing urban infantry profile, not a new family.
# A visible scripted military advance creates pressure without civilian
# targets, surprise reinforcements, or changes to global combat rules.
const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Civil = preload("res://scripts/core/CampaignCivilianEscort.gd")
const Progression = preload("res://scripts/core/CampaignProgression.gd")

const VERSION := 1
const CHAPTER := "C05"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const TURN_LIMIT := 12
const EXIT := Vector2i(1,4)
const POSTS := {"north":Vector2i(4,2),"south":Vector2i(4,6)}
const START_GROUPS := [Vector2i(3,3),Vector2i(3,5)]
const ROAD := [Vector2i(2,4),Vector2i(3,4)]
const BLOCKED := [Vector2i(4,4)]
const ROSTER := {"C05_N":"line","C05_S":"assault","C05_G":"line","C05_R":"scout","C05_H":"line","V1":"apc"}
const RIVAL := "C05_H"
const EVENTS := {
    "north":"Paso norte asegurado.",
    "south":"Paso sur asegurado.",
    "road":"Mantén infantería en ambos pasos para conservar el camino. La otra ruta sigue disponible si se pierde la carretera.",
    "forest":"Ruta forestal seleccionada: mayor coste de movimiento, menor exposición al camino principal.",
    "pause":"El enlace rival confirma una pausa de un turno en su avance, tal como se anunció.",
    "road_lost":"No se sostuvieron ambos pasos. La carretera se cierra; las rutas forestales siguen disponibles.",
    "first":"Primer grupo de evacuados a salvo.",
    "second":"Segundo grupo de evacuados a salvo.",
    "warning":"Cinco turnos antes del cierre del corredor.",
    "success":"Evacuación completa. La ayuda que llegue al hospital dependerá de si conservamos la carretera."
}

static func terrain() -> Array:
    var map: Array = Scenarios.terrain(0)
    for cell in ROAD:
        map[cell.y][cell.x] = "road"
    for cell in [Vector2i(1,3),Vector2i(1,5),Vector2i(4,1),Vector2i(4,7)]:
        map[cell.y][cell.x] = "forest"
    return map

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var map: Array = terrain()
    var army: Array = [
        Roles.make_unit("C05_N",0,Vector2i(5,2),"line"),
        Roles.make_unit("C05_S",0,Vector2i(5,6),"assault"),
        Roles.make_unit("C05_G",0,Vector2i(2,3),"line"),
        Roles.make_unit("C05_R",0,Vector2i(2,5),"scout"),
        Roles.make_unit(RIVAL,1,Vector2i(8,4),"line")
    ]
    var state := {"version":VERSION,"id":CHAPTER,"turn":1,"status":"active","failure":"",
        "captured":[],"route":"","road_lost":false,"pause_turn":0,"enemy_steps":0,
        "groups":Civil.start(START_GROUPS[0],START_GROUPS[1],EXIT,map),"events_seen":[],
        "field":{"units":Turns.begin_turn(army,0),"terrain":map,"faction":0}}
    return state if valid(state) else {}

static func _denied(state: Dictionary) -> Dictionary:
    return {"valid":false,"state":state.duplicate(true),"events":[]}

static func _index(state: Dictionary,id: String) -> int:
    var army: Array = state["field"]["units"]
    for i in range(army.size()):
        if army[i]["id"] == id:
            return i
    return -1

static func _event(state: Dictionary,id: String,fresh: Array) -> void:
    if not id in state["events_seen"]:
        state["events_seen"].append(id)
        fresh.append({"id":id,"text":EVENTS[id]})

static func _living(state: Dictionary) -> int:
    var count := 0
    for unit in state["field"]["units"]:
        if unit["faction"] == 0 and unit["hp"] > 0:
            count += 1
    return count

static func _held(state: Dictionary,site: String) -> bool:
    for unit in state["field"]["units"]:
        if unit["faction"] == 0 and unit["hp"] > 0 and unit["role"] in ["line","assault","scout"] and unit["pos"] == Maps.at(state,POSTS)[site]:
            return true
    return false

static func _both_held(state: Dictionary) -> bool:
    return _held(state,"north") and _held(state,"south")

# A closure never strands a group or unit on the cell it already occupies.
# Unoccupied road cells close immediately; vacated cells close on next order.
static func obstructions(state: Dictionary) -> Array[Vector2i]:
    var result: Array[Vector2i] = [Maps.at(state,BLOCKED)[0]]
    if state["route"] != "forest" and not state["road_lost"]:
        return result
    var occupied: Array[Vector2i] = Civil.active_cells(state["groups"],Maps.at(state,EXIT),state["field"]["terrain"])
    for unit in state["field"]["units"]:
        if unit["hp"] > 0:
            occupied.append(unit["pos"])
    for cell in Maps.at(state,ROAD):
        if not cell in occupied:
            result.append(cell)
    return result

static func _routing(state: Dictionary) -> Array:
    var map: Array = state["field"]["terrain"].duplicate(true)
    var blocked: Array[Vector2i] = obstructions(state)
    blocked.append_array(Civil.active_cells(state["groups"],Maps.at(state,EXIT),map))
    for cell in blocked:
        map[cell.y][cell.x] = "water"
    return map

static func move(state: Dictionary,id: String,destination: Vector2i) -> Dictionary:
    if not valid(state) or state["status"] != "active":
        return _denied(state)
    var action: Dictionary = Move.move(state["field"]["units"],id,destination,0,_routing(state))
    if not action.get("valid",false):
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    next["field"]["units"] = action["units"]
    return {"valid":true,"state":next,"events":[],"cost":action["cost"]}

static func capture(state: Dictionary,id: String,site: String) -> Dictionary:
    if not valid(state) or state["status"] != "active" or not POSTS.has(site) or site in state["captured"]:
        return _denied(state)
    var index: int = _index(state,id)
    if index < 0:
        return _denied(state)
    var unit: Dictionary = state["field"]["units"][index]
    if unit["role"] not in ["line","assault","scout"] or unit["pos"] != Maps.at(state,POSTS)[site] or not Turns.can_act(unit,0):
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    next["captured"].append(site)
    next["field"]["units"][index]["acted"] = true
    next["field"]["units"][index]["moved"] = true
    var fresh: Array = []
    _event(next,site,fresh)
    return {"valid":true,"state":next,"events":fresh}

# The announced pause occurs on the next completed player turn, regardless
# of route selection. This is a visible scenario rule, not altered AI stats.
static func choose_route(state: Dictionary,route: String) -> Dictionary:
    if not valid(state) or state["status"] != "active" or state["captured"].size() != 2 or not state["route"].is_empty() or route not in ["road","forest"]:
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    next["route"] = route
    var fresh: Array = []
    _event(next,route,fresh)
    if route == "road" and not _both_held(next):
        next["road_lost"] = true
        _event(next,"road_lost",fresh)
    return {"valid":true,"state":next,"events":fresh}

static func escort_quote(state: Dictionary,group: String,id: String) -> Dictionary:
    if not valid(state) or state["status"] != "active" or state["route"].is_empty():
        return {}
    return Civil.quote(state["groups"],group,state["field"]["units"],id,0,Maps.at(state,EXIT),state["field"]["terrain"],obstructions(state))

static func escort(state: Dictionary,group: String,id: String,destination: Vector2i) -> Dictionary:
    if not escort_quote(state,group,id).has(destination):
        return _denied(state)
    var result: Dictionary = Civil.advance(state["groups"],group,state["field"]["units"],id,0,destination,Maps.at(state,EXIT),state["field"]["terrain"],obstructions(state))
    if not result["valid"]:
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    next["groups"] = result["groups"]
    next["field"]["units"] = result["units"]
    var fresh: Array = []
    if destination == Maps.at(state,EXIT):
        _event(next,"first" if group == Civil.IDS[0] else "second",fresh)
    if Civil.evacuated_count(next["groups"],Maps.at(state,EXIT),next["field"]["terrain"]) == 2:
        if next["route"] == "road" and not _both_held(next) and not next["road_lost"]:
            next["road_lost"] = true
            _event(next,"road_lost",fresh)
        next["status"] = "completed"
        _event(next,"success",fresh)
    return {"valid":true,"state":next,"events":fresh,"cost":result["cost"]}

static func end_turn(state: Dictionary) -> Dictionary:
    if not _valid(state,true) or state["status"] != "active":
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    var fresh: Array = []
    if _living(next) == 0:
        next["status"] = "failed"
        next["failure"] = "lost_forces"
    elif next["turn"] == Level.limit(state,TURN_LIMIT,CHAPTER):
        next["status"] = "failed"
        next["failure"] = "timeout"
    else:
        if next["route"] == "road" and not next["road_lost"] and not _both_held(next):
            next["road_lost"] = true
            _event(next,"road_lost",fresh)
        next["field"]["units"] = Turns.begin_turn(next["field"]["units"],1)
        if not next["route"].is_empty() and next["pause_turn"] == 0:
            next["pause_turn"] = next["turn"]
            _event(next,"pause",fresh)
        elif next["enemy_steps"] < 3:
            var target: Vector2i = Maps.at(next,Vector2i(7-int(next["enemy_steps"]),4))
            var action: Dictionary = Move.move(next["field"]["units"],RIVAL,target,1,_routing(next))
            if action.get("valid",false):
                next["field"]["units"] = action["units"]
                next["enemy_steps"] += 1
        next["turn"] += 1
        next["field"]["units"] = Turns.begin_turn(next["field"]["units"],0)
        next["groups"] = Civil.begin_turn(next["groups"],Maps.at(state,EXIT),next["field"]["terrain"])
        if next["turn"] == Level.limit(state,TURN_LIMIT,CHAPTER)-4:
            _event(next,"warning",fresh)
    return {"valid":true,"state":next,"events":fresh}

static func available_unlocks(_state: Dictionary) -> Array:
    return [] # G02 is a profile of G01, never an extra family.

static func earned_profiles(state: Dictionary) -> Array:
    return Progression.introductions(5)["profiles"] if valid(state) and state["status"] == "completed" else []

static func narrative_flags(state: Dictionary) -> Array:
    if not valid(state) or state["status"] != "completed":
        return []
    return ["c05_evacuacion_completa","c05_corredor_conservado"] if state["route"] == "road" and not state["road_lost"] else ["c05_evacuacion_completa"]

static func observed(state: Dictionary) -> Dictionary:
    if not valid(state):
        return {}
    return {"field":state["field"].duplicate(true),"groups":state["groups"].duplicate(true),"captured":state["captured"].duplicate(),
        "sites":Maps.at(state,POSTS).duplicate(),"exit":Maps.at(state,EXIT),"obstructions":obstructions(state),"route":state["route"],"road_lost":state["road_lost"],
        "held":{"north":_held(state,"north"),"south":_held(state,"south")},"pause_pending":not state["route"].is_empty() and state["pause_turn"] == 0,
        "turn":state["turn"],"limit":Level.limit(state,TURN_LIMIT,CHAPTER),"status":state["status"],"failure":state["failure"],"events_seen":state["events_seen"].duplicate()}

static func _field_wire(field: Dictionary) -> String:
    var detached: Dictionary = field.duplicate(true)
    detached["winner"] = Turns.winner(detached["units"])
    return Codec.encode(detached)

static func valid(state: Dictionary) -> bool:
    return _valid(state,false)

static func _valid(state: Dictionary,allow_loss: bool) -> bool:
    if not Level.fits(state,13) or state.get("id") != CHAPTER or not state.get("version") is int or state["version"] != VERSION:
        return false
    if not state.get("turn") is int or state["turn"] < 1 or state["turn"] > Level.limit(state,TURN_LIMIT,CHAPTER):
        return false
    if state.get("status") not in ["active","completed","failed"] or not state.get("failure") is String:
        return false
    if not state.get("captured") is Array or state["captured"].size() > 2 or state.get("route") not in ["","road","forest"]:
        return false
    if not state.get("road_lost") is bool or not state.get("pause_turn") is int or not state.get("enemy_steps") is int:
        return false
    if state["pause_turn"] < 0 or state["pause_turn"] >= state["turn"] or state["enemy_steps"] < 0 or state["enemy_steps"] > mini(3,state["turn"]-1-int(state["pause_turn"] > 0)):
        return false
    if not state.get("groups") is Array or not state.get("events_seen") is Array or not state.get("field") is Dictionary:
        return false
    var field: Dictionary = state["field"]
    if field.size() != 3 or field.get("faction") != 0 or field.get("terrain") != Maps.expected(CHAPTER,state,terrain()) or not field.get("units") is Array or field["units"].size() != Maps.present(state,ROSTER).size():
        return false
    if not Civil.valid(state["groups"],Maps.at(state,EXIT),field["terrain"]):
        return false
    var captured := {}
    for site in state["captured"]:
        if not site is String or not POSTS.has(site) or captured.has(site):
            return false
        captured[site] = true
    if not state["route"].is_empty() and captured.size() != 2:
        return false
    if state["road_lost"] and state["route"] != "road":
        return false
    if state["route"].is_empty():
        if state["pause_turn"] != 0 or state["road_lost"]:
            return false
        for i in range(2):
            if state["groups"][i]["pos"] != Maps.at(state,START_GROUPS)[i] or state["groups"][i]["moved"]:
                return false
    var active: Array[Vector2i] = Civil.active_cells(state["groups"],Maps.at(state,EXIT),field["terrain"])
    if Maps.at(state,BLOCKED)[0] in active:
        return false
    var seen := {}
    for unit in field["units"]:
        if not unit is Dictionary or not unit.get("id") is String or not ROSTER.has(unit["id"]) or seen.has(unit["id"]):
            return false
        var id: String = unit["id"]
        seen[id] = true
        var side: int = 1 if id == RIVAL else 0
        if unit.get("role") != ROSTER[id] or unit.get("faction") != side or not unit.get("pos") is Vector2i or not unit.get("hp") is int or not unit.get("acted") is bool:
            return false
        if unit["pos"] in Maps.at(state,BLOCKED) or (unit["hp"] > 0 and unit["pos"] in active):
            return false
        var canonical: Dictionary = Roles.make_unit(id,side,unit["pos"],ROSTER[id])
        Level.arm(canonical,Level.of(state),CHAPTER)
        if unit["hp"] < 0 or unit["hp"] > canonical["hp"]:
            return false
        canonical["hp"] = unit["hp"]
        canonical["acted"] = unit["acted"]
        if unit.has("moved"):
            if not unit["moved"] is bool:
                return false
            canonical["moved"] = unit["moved"]
        if canonical != unit or (unit["acted"] and not unit.get("moved",false)):
            return false
        if id == RIVAL and (unit["pos"] != Maps.at(state,Vector2i(8-int(state["enemy_steps"]),4)) or unit["hp"] != int(Roles.PROFILES["line"]["hp"]) or unit["acted"]):
            return false
    if _field_wire(field).is_empty():
        return false
    var expected: Array = state["captured"].duplicate()
    if not state["route"].is_empty():
        expected.append(state["route"])
    if state["pause_turn"] > 0:
        expected.append("pause")
    if state["road_lost"]:
        expected.append("road_lost")
    if state["groups"][0]["arrived"]:
        expected.append("first")
    if state["groups"][1]["arrived"]:
        expected.append("second")
    if state["turn"] >= Level.limit(state,TURN_LIMIT,CHAPTER)-4:
        expected.append("warning")
    if state["status"] == "completed":
        expected.append("success")
    if state["events_seen"].size() != expected.size():
        return false
    var events := {}
    for event in state["events_seen"]:
        if not event is String or not event in expected or events.has(event):
            return false
        events[event] = true
    if not state["route"].is_empty():
        var at: int = state["events_seen"].find(state["route"])
        for before in ["north","south"]:
            if state["events_seen"].find(before) >= at:
                return false
        for after in ["pause","road_lost","first","second"]:
            if events.has(after) and state["events_seen"].find(after) <= at:
                return false
    var count: int = Civil.evacuated_count(state["groups"],Maps.at(state,EXIT),field["terrain"])
    var living: int = _living(state)
    match state["status"]:
        "active":
            return count < 2 and state["failure"].is_empty() and (living > 0 or allow_loss)
        "completed":
            return count == 2 and living > 0 and captured.size() == 2 and not state["route"].is_empty() and state["failure"].is_empty() and state["events_seen"].back() == "success" and (state["route"] != "road" or state["road_lost"] or _both_held(state))
        "failed":
            return count < 2 and ((state["failure"] == "lost_forces" and living == 0) or (state["failure"] == "timeout" and living > 0 and state["turn"] == Level.limit(state,TURN_LIMIT,CHAPTER)))
    return false

static func encode(state: Dictionary) -> String:
    if not valid(state):
        return ""
    var metadata: Dictionary = state.duplicate(true)
    metadata.erase("field")
    for group in metadata["groups"]:
        var pos: Vector2i = group["pos"]
        group["pos"] = [pos.x,pos.y]
    return JSON.stringify({"evacuation":metadata,"field":JSON.parse_string(_field_wire(state["field"]))})

static func _whole(value: Variant) -> bool:
    return (value is int or value is float) and is_finite(float(value)) and float(value) == float(int(value))

static func decode(raw: String) -> Dictionary:
    if raw.is_empty() or raw.to_utf8_buffer().size() > 262144:
        return {}
    var parser := JSON.new()
    if parser.parse(raw) != OK or not parser.data is Dictionary:
        return {}
    var data: Dictionary = parser.data
    if data.size() != 2 or not data.get("evacuation") is Dictionary or not data.get("field") is Dictionary:
        return {}
    var state: Dictionary = data["evacuation"].duplicate(true)
    for key in ["version","turn","pause_turn","enemy_steps"]:
        if not _whole(state.get(key)):
            return {}
        state[key] = int(state[key])
    if not state.get("groups") is Array or state["groups"].size() != 2:
        return {}
    for group in state["groups"]:
        if not group is Dictionary or not group.get("pos") is Array:
            return {}
        var pos: Array = group["pos"]
        if pos.size() != 2 or not _whole(pos[0]) or not _whole(pos[1]) or pos[0] < 0 or pos[0] >= Maps.SIZE.x or pos[1] < 0 or pos[1] >= Maps.SIZE.y:
            return {}
        group["pos"] = Vector2i(int(pos[0]),int(pos[1]))
    var field: Dictionary = Codec.decode(JSON.stringify(data["field"]))
    if field.is_empty():
        return {}
    field.erase("winner")
    state["field"] = field
    return state if valid(state) else {}
