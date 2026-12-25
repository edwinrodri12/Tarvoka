extends RefCounted
class_name TarvokaCampaignLogisticsMission

# C06 uses the real movement, combat and finite truck inventory. The two
# stationary allied repair transports are mission recipients, not unlocks.
# Their supplies were loaded before deployment; no base purchase or refill
# is exposed. Optional escort rearming may exhaust the delivery reserve.
const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Combat = preload("res://scripts/core/BattleActions.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Tape = preload("res://scripts/core/ActionTape.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Progression = preload("res://scripts/core/CampaignProgression.gd")

const VERSION := 1
const CHAPTER := "C06"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const TURN_LIMIT := 16
const BASE := Vector2i(1,4)
const TRUCK := "C06_T"
const HOSTILE := "C06_H"
const HOSTILE_POS := Vector2i(6,4)
const RECIPIENTS := ["C06_A","C06_B"]
const GUARDS := ["C06_G1","C06_G2"]
const SITES := {"C06_A":Vector2i(4,2),"C06_B":Vector2i(8,5)}
const NEEDS := {"C06_A":{"ammo":2,"fuel":6},"C06_B":{"ammo":3,"fuel":6}}
const START_FUEL := 26
const START_CARGO_AMMO := 7
const START_CARGO_FUEL := 12
const ROSTER := {"C06_T":"logistics","C06_G1":"line","C06_G2":"line","C06_A":"apc","C06_B":"apc","C06_H":"line"}
const EVENTS := {
    "first":"Primera entrega confirmada. El certificado de mantenimiento tiene una fecha irregular.",
    "copied":"Certificado duplicado. Se consumió la acción del camión; el registro queda preservado.",
    "priority":"Prioridad a la segunda entrega. El expediente seguirá incompleto.",
    "second":"Segundo equipo abastecido. Reserva combustible y regresa a la base.",
    "warning":"Cinco turnos antes del cierre del corredor de suministro.",
    "success":"Ambos equipos recibieron sus reservas. El vehículo logístico ha vuelto a la base."
}

static func terrain() -> Array:
    var map: Array = Scenarios.terrain(0)
    for x in range(1,9):
        map[4][x] = "road"
    for x in [3,5,7]:
        map[1][x] = "forest"
        map[6][x] = "forest"
    return map

static func _initial_army() -> Array:
    var army: Array = Logistics.equip_army([
        Roles.make_unit(TRUCK,0,BASE,"logistics"),
        Roles.make_unit(GUARDS[0],0,Vector2i(2,4),"line"),
        Roles.make_unit(GUARDS[1],0,Vector2i(1,5),"line"),
        Roles.make_unit(RECIPIENTS[0],0,SITES[RECIPIENTS[0]],"apc"),
        Roles.make_unit(RECIPIENTS[1],0,SITES[RECIPIENTS[1]],"apc"),
        Roles.make_unit(HOSTILE,1,HOSTILE_POS,"line")
    ])
    army[0]["fuel"] = START_FUEL
    army[0]["supply_ammo"] = START_CARGO_AMMO
    army[0]["supply_fuel"] = START_CARGO_FUEL
    for i in range(2):
        army[3+i]["ammo"] -= NEEDS[RECIPIENTS[i]]["ammo"]
        army[3+i]["fuel"] -= NEEDS[RECIPIENTS[i]]["fuel"]
    return Turns.begin_turn(army,0)

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var state := {"version":VERSION,"id":CHAPTER,"turn":1,"status":"active","failure":"",
        "delivered":[],"decision":"","diverted_ammo":0,"events_seen":[],
        "field":{"units":_initial_army(),"terrain":terrain(),"faction":0}}
    return state if valid(state) else {}

static func _denied(state: Dictionary) -> Dictionary:
    return {"valid":false,"state":state.duplicate(true),"events":[]}

static func _unit(state: Dictionary,id: String) -> Dictionary:
    for unit in state["field"]["units"]:
        if unit["id"] == id:
            return unit
    return {}

static func _event(state: Dictionary,id: String,fresh: Array) -> void:
    if not id in state["events_seen"]:
        state["events_seen"].append(id)
        fresh.append({"id":id,"text":EVENTS[id]})

static func _distance(a: Vector2i,b: Vector2i) -> int:
    return absi(a.x-b.x)+absi(a.y-b.y)

static func _remaining(state: Dictionary) -> Dictionary:
    var need := {"ammo":0,"fuel":0}
    for id in RECIPIENTS:
        if not id in state["delivered"]:
            need["ammo"] += NEEDS[id]["ammo"]
            need["fuel"] += NEEDS[id]["fuel"]
    return need

# Use the authoritative logistics API with a zero-credit, no-service-site
# adapter. The only possible source is the real, finite field truck.
static func _service_state(state: Dictionary) -> Dictionary:
    return {"units":state["field"]["units"],"terrain":state["field"]["terrain"],
        "faction":0,"winner":-1,"economy":{"modern":true,"credits":[0,0],"sites":[]}}

static func _failure(state: Dictionary) -> String:
    var truck: Dictionary = _unit(state,TRUCK)
    if truck["hp"] <= 0:
        return "truck_lost"
    for id in RECIPIENTS:
        if _unit(state,id)["hp"] <= 0 and not id in state["delivered"]:
            return "team_lost"
    var need: Dictionary = _remaining(state)
    if truck["supply_ammo"] < need["ammo"] or truck["supply_fuel"] < need["fuel"]:
        return "insufficient_supplies"
    if truck["fuel"] == 0 and (truck["pos"] != Maps.at(state,BASE) or state["delivered"].size() != 2):
        return "stranded"
    return ""

static func _resolve(state: Dictionary,fresh: Array) -> void:
    var reason: String = _failure(state)
    if not reason.is_empty():
        state["status"] = "failed"
        state["failure"] = reason
    elif state["delivered"].size() == 2 and _unit(state,TRUCK)["pos"] == Maps.at(state,BASE):
        state["status"] = "completed"
        _event(state,"success",fresh)

static func move(state: Dictionary,id: String,destination: Vector2i) -> Dictionary:
    if not valid(state) or state["status"] != "active" or (id != TRUCK and not id in GUARDS):
        return _denied(state)
    var order: Dictionary = Move.move(state["field"]["units"],id,destination,0,state["field"]["terrain"])
    if not order["valid"]:
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    next["field"]["units"] = order["units"]
    var fresh: Array = []
    _resolve(next,fresh)
    return {"valid":true,"state":next,"events":fresh,"cost":order["cost"]}

static func supply_quote(state: Dictionary,id: String) -> Dictionary:
    if not valid(state) or state["status"] != "active":
        return {}
    if id in RECIPIENTS:
        if id in state["delivered"] or (id == RECIPIENTS[1] and (state["delivered"] != [RECIPIENTS[0]] or state["decision"].is_empty())):
            return {}
    elif not id in GUARDS:
        return {}
    var quote: Dictionary = Logistics.quote(_service_state(state),id)
    if not quote.get("valid",false) or quote["source_kind"] != "truck" or quote["source_id"] != TRUCK or quote["cost"] != 0:
        return {}
    if id in RECIPIENTS and (quote["ammo"] != NEEDS[id]["ammo"] or quote["fuel"] != NEEDS[id]["fuel"]):
        return {}
    return quote.duplicate(true)

static func supply(state: Dictionary,id: String) -> Dictionary:
    var quote: Dictionary = supply_quote(state,id)
    if quote.is_empty():
        return _denied(state)
    var result: Dictionary = Logistics.resupply(_service_state(state),id)
    if not result.get("valid",false) or result["source_id"] != TRUCK:
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    next["field"]["units"] = result["state"]["units"]
    var fresh: Array = []
    if id in RECIPIENTS:
        next["delivered"].append(id)
        _event(next,"first" if id == RECIPIENTS[0] else "second",fresh)
    else:
        next["diverted_ammo"] += result["ammo"]
    _resolve(next,fresh)
    return {"valid":true,"state":next,"events":fresh,"ammo":result["ammo"],"fuel":result["fuel"],"cost":result["cost"]}

static func decide(state: Dictionary,choice: String) -> Dictionary:
    if not valid(state) or state["status"] != "active" or state["delivered"] != [RECIPIENTS[0]] or not state["decision"].is_empty() or choice not in ["copied","priority"]:
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    if choice == "copied":
        var truck: Dictionary = _unit(next,TRUCK)
        if not Turns.can_act(truck,0) or _distance(truck["pos"],Maps.at(state,SITES)[RECIPIENTS[0]]) != 1:
            return _denied(state)
        truck["acted"] = true
        truck["moved"] = true
    next["decision"] = choice
    var fresh: Array = []
    _event(next,choice,fresh)
    return {"valid":true,"state":next,"events":fresh}

static func attack(state: Dictionary,id: String,target: String) -> Dictionary:
    if not valid(state) or state["status"] != "active" or not id in GUARDS or target != HOSTILE:
        return _denied(state)
    var result: Dictionary = Combat.attack(state["field"]["units"],id,target,0,true,Rules.map_size(state["field"]["terrain"]),state["field"]["terrain"])
    if not result["valid"]:
        return _denied(state)
    if Tape.listening():
        Tape.fired(state["field"]["units"],result,id,target)
    var next: Dictionary = state.duplicate(true)
    next["field"]["units"] = result["units"]
    var fresh: Array = []
    _resolve(next,fresh)
    return {"valid":true,"state":next,"events":fresh,"damage":result["damage"],"counter_damage":result["counter_damage"]}

static func end_turn(state: Dictionary) -> Dictionary:
    if not _valid(state,true) or state["status"] != "active":
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    var fresh: Array = []
    _resolve(next,fresh)
    if next["status"] != "active":
        return {"valid":true,"state":next,"events":fresh}
    if next["turn"] == Level.limit(state,TURN_LIMIT,CHAPTER):
        next["status"] = "failed"
        next["failure"] = "timeout"
    else:
        # Visible fixed hostile position: a normal attack only if an enemy
        # unit ends within actual range. No hidden scripted damage.
        next["field"]["units"] = Turns.begin_turn(next["field"]["units"],1)
        for target in [TRUCK,GUARDS[0],GUARDS[1],RECIPIENTS[0],RECIPIENTS[1]]:
            var hit: Dictionary = Combat.attack(next["field"]["units"],HOSTILE,target,1,true,Rules.map_size(state["field"]["terrain"]),next["field"]["terrain"])
            if hit["valid"]:
                if Tape.listening():
                    Tape.fired(next["field"]["units"],hit,HOSTILE,target)
                next["field"]["units"] = hit["units"]
                fresh.append({"id":"enemy_attack","text":"El puesto rival atacó una unidad dentro de su alcance.","target":target,"damage":hit["damage"],"counter_damage":hit["counter_damage"]})
                break
        next["turn"] += 1
        next["field"]["units"] = Turns.begin_turn(next["field"]["units"],0)
        if next["turn"] == Level.limit(state,TURN_LIMIT,CHAPTER)-4:
            _event(next,"warning",fresh)
        _resolve(next,fresh)
    return {"valid":true,"state":next,"events":fresh}

# Lower bound to base, excluding movable friendly blockers. Integer
# rounding per turn may increase actual fuel use; never promise a return.
static func return_fuel_lower_bound(state: Dictionary) -> int:
    if not valid(state):
        return -1
    var truck: Dictionary = _unit(state,TRUCK)
    if truck["pos"] == Maps.at(state,BASE):
        return 0
    var blocked: Array[Vector2i] = []
    if _unit(state,HOSTILE)["hp"] > 0:
        blocked.append(Maps.at(state,HOSTILE_POS))
    var route: Dictionary = Rules.reachable(truck["pos"],Logistics.fuel_capacity("logistics"),state["field"]["terrain"],
        blocked,"ground",true,[],"clear",Weather.traction(truck))
    return int(route.get(Maps.at(state,BASE),-1))

static func available_unlocks(state: Dictionary) -> Array:
    return Progression.introductions(6)["families"] if valid(state) and state["status"] == "completed" else []

static func narrative_flags(state: Dictionary) -> Array:
    if not valid(state) or state["status"] != "completed":
        return []
    return ["c06_entregas_completadas","c06_documentos_duplicados"] if state["decision"] == "copied" else ["c06_entregas_completadas"]

static func observed(state: Dictionary) -> Dictionary:
    if not valid(state):
        return {}
    var field: Dictionary = state["field"].duplicate(true)
    for unit in field["units"]:
        if unit["faction"] == 1:
            unit.erase("ammo")
            unit.erase("reacted")
    return {"field":field,"base":Maps.at(state,BASE),"sites":Maps.at(state,SITES).duplicate(),"delivered":state["delivered"].duplicate(),
        "decision":state["decision"],"diverted_ammo":state["diverted_ammo"],"remaining":_remaining(state),
        "return_fuel_min":return_fuel_lower_bound(state),"turn":state["turn"],"limit":Level.limit(state,TURN_LIMIT,CHAPTER),
        "status":state["status"],"failure":state["failure"],"events_seen":state["events_seen"].duplicate()}

static func _field_wire(field: Dictionary) -> String:
    var detached: Dictionary = field.duplicate(true)
    detached["winner"] = Turns.winner(detached["units"])
    return Codec.encode(detached)

static func valid(state: Dictionary) -> bool:
    return _valid(state,false)

static func _valid(state: Dictionary,allow_loss: bool) -> bool:
    if not Level.fits(state,10) or state.get("id") != CHAPTER or not state.get("version") is int or state["version"] != VERSION:
        return false
    if not state.get("turn") is int or state["turn"] < 1 or state["turn"] > Level.limit(state,TURN_LIMIT,CHAPTER):
        return false
    if state.get("status") not in ["active","completed","failed"] or not state.get("failure") is String:
        return false
    if not state.get("delivered") is Array or state["delivered"] not in [[],[RECIPIENTS[0]],RECIPIENTS.duplicate()]:
        return false
    if state.get("decision") not in ["","copied","priority"] or not state.get("diverted_ammo") is int or state["diverted_ammo"] < 0 or state["diverted_ammo"] > START_CARGO_AMMO:
        return false
    if (state["delivered"].is_empty() and not state["decision"].is_empty()) or (state["delivered"].size() == 2 and state["decision"].is_empty()):
        return false
    if not state.get("events_seen") is Array or not state.get("field") is Dictionary:
        return false
    var field: Dictionary = state["field"]
    if field.size() != 3 or field.get("faction") != 0 or field.get("terrain") != Maps.expected(CHAPTER,state,terrain()) or not field.get("units") is Array or field["units"].size() != ROSTER.size():
        return false
    var seen := {}
    for unit in field["units"]:
        if not unit is Dictionary or not unit.get("id") is String or not ROSTER.has(unit["id"]) or seen.has(unit["id"]):
            return false
        var id: String = unit["id"]
        seen[id] = true
        var side: int = 1 if id == HOSTILE else 0
        if unit.get("role") != ROSTER[id] or unit.get("faction") != side or not unit.get("pos") is Vector2i or not unit.get("hp") is int or not unit.get("acted") is bool:
            return false
        var canonical: Dictionary = Roles.make_unit(id,side,unit["pos"],ROSTER[id])
        Level.arm(canonical,Level.of(state),CHAPTER)
        Logistics.equip(canonical)
        if unit["hp"] < 0 or unit["hp"] > canonical["hp"] or not unit.has("ammo") or not Logistics.valid_unit(unit):
            return false
        canonical["hp"] = unit["hp"]
        canonical["ammo"] = unit["ammo"]
        canonical["acted"] = unit["acted"]
        for key in ["fuel","supply_ammo","supply_fuel","supply_used","moved","reacted"]:
            if unit.has(key):
                if key in ["supply_used","moved","reacted"] and not unit[key] is bool:
                    return false
                canonical[key] = unit[key]
        if canonical != unit:
            return false
        if id == TRUCK:
            if not unit.has("supply_ammo") or unit["fuel"] > START_FUEL:
                return false
        elif id in RECIPIENTS:
            if unit["pos"] != Maps.at(state,SITES)[id]:
                return false
            var need: Dictionary = NEEDS[id]
            if unit["ammo"] != Logistics.ammo_capacity("apc")-(0 if id in state["delivered"] else need["ammo"]):
                return false
            if unit["fuel"] != Logistics.fuel_capacity("apc")-(0 if id in state["delivered"] else need["fuel"]):
                return false
        elif id == HOSTILE and (unit["pos"] != Maps.at(state,HOSTILE_POS) or unit.get("moved",false)):
            return false
    if _field_wire(field).is_empty():
        return false
    var truck: Dictionary = _unit(state,TRUCK)
    var remaining: Dictionary = _remaining(state)
    if truck["supply_ammo"] != START_CARGO_AMMO-(5-remaining["ammo"])-state["diverted_ammo"] or truck["supply_fuel"] != START_CARGO_FUEL-(12-remaining["fuel"]):
        return false
    var events: Array = []
    if RECIPIENTS[0] in state["delivered"]:
        events.append("first")
    if not state["decision"].is_empty():
        events.append(state["decision"])
    if RECIPIENTS[1] in state["delivered"]:
        events.append("second")
    var ordered: Array = state["events_seen"].duplicate()
    if state["turn"] >= Level.limit(state,TURN_LIMIT,CHAPTER)-4:
        if ordered.count("warning") != 1:
            return false
        ordered.erase("warning")
    if state["status"] == "completed":
        events.append("success")
    if ordered != events:
        return false
    var reason: String = _failure(state)
    var arrived: bool = state["delivered"].size() == 2 and truck["pos"] == Maps.at(state,BASE)
    match state["status"]:
        "active":
            return not arrived and state["failure"].is_empty() and (reason.is_empty() or allow_loss)
        "completed":
            return arrived and reason.is_empty() and state["failure"].is_empty() and state["events_seen"].back() == "success"
        "failed":
            return (not reason.is_empty() and state["failure"] == reason) or (reason.is_empty() and not arrived and state["failure"] == "timeout" and state["turn"] == Level.limit(state,TURN_LIMIT,CHAPTER))
    return false

static func encode(state: Dictionary) -> String:
    if not valid(state):
        return ""
    var metadata: Dictionary = state.duplicate(true)
    metadata.erase("field")
    return JSON.stringify({"logistics_mission":metadata,"field":JSON.parse_string(_field_wire(state["field"]))})

static func decode(raw: String) -> Dictionary:
    if raw.is_empty() or raw.to_utf8_buffer().size() > 262144:
        return {}
    var parser := JSON.new()
    if parser.parse(raw) != OK or not parser.data is Dictionary:
        return {}
    var data: Dictionary = parser.data
    if data.size() != 2 or not data.get("logistics_mission") is Dictionary or not data.get("field") is Dictionary:
        return {}
    var state: Dictionary = data["logistics_mission"].duplicate(true)
    for key in ["version","turn","diverted_ammo"]:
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
