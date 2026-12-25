extends RefCounted
class_name TarvokaCampaignConvoyMission

# C04: recover missing rescuers rather than win an elimination battle.
# Confirm the hostile armored contact before any combat. The neutral
# checkpoint is never an army unit or a target. All combat/movement/ammo
# use the normal engine; the convoy has its own scenario-only escort rule.
const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Combat = preload("res://scripts/core/BattleActions.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Escort = preload("res://scripts/core/CampaignEscort.gd")
const Tape = preload("res://scripts/core/ActionTape.gd")

const VERSION := 1
const CHAPTER := "C04"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const TURN_LIMIT := 14
const EXIT := Vector2i(1,4)
const CONVOY_START := Vector2i(7,4)
const CONTACTS := {"truck":Vector2i(3,3),"last_signal":Vector2i(6,3)}
const NEUTRAL_POST := Vector2i(4,5)
const HOSTILE := "C04_H1"
const ROSTER := {"C04_P1":"piercer","C04_G1":"line","C04_G2":"line","C04_H1":"bulwark","V1":"ifv"}
const OBSTRUCTIONS: Array[Vector2i] = [Vector2i(5,4),NEUTRAL_POST]
const EVENTS := {
    "truck":"Sin señales de emboscada. El camión no llevaba munición.",
    "last_signal":"El convoy fue desviado por el apagón. Un escolta disparó por temor; el blindado armado bloquea el corredor.",
    "record":"Registros recuperados. Escolta a los rescatistas hacia el oeste.",
    "neutral":"El puesto de seguridad sigue intacto. Sus datos contradicen la hipótesis de una emboscada.",
    "armor":"El blindado identificado ha dejado de bloquear el paso.",
    "extraction":"Convoy a salvo. La evidencia todavía no permite atribuir el ataque."
}

static func terrain() -> Array:
    var map: Array = Scenarios.terrain(0)
    map[4][6] = "forest"
    map[5][7] = "water"
    return map

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var map: Array = terrain()
    var units: Array = Logistics.equip_army([
        Roles.make_unit("C04_P1",0,Vector2i(1,3),"piercer"),
        Roles.make_unit("C04_G1",0,Vector2i(1,5),"line"),
        Roles.make_unit("C04_G2",0,Vector2i(2,2),"line"),
        Roles.make_unit(HOSTILE,1,Vector2i(6,5),"bulwark")
    ])
    var state := {"version":VERSION,"id":CHAPTER,"turn":1,"status":"active","failure":"",
        "inspected":[],"record":false,"post_logged":false,"events_seen":[],
        "convoy":Escort.start("C04_CONVOY",CONVOY_START,EXIT,map),
        "field":{"units":Turns.begin_turn(units,0),"terrain":map,"faction":0}}
    return state if valid(state) else {}

static func _distance(a: Vector2i,b: Vector2i) -> int:
    return absi(a.x-b.x)+absi(a.y-b.y)

static func _index(state: Dictionary,id: String) -> int:
    var units: Array = state["field"]["units"]
    for i in range(units.size()):
        if units[i]["id"] == id:
            return i
    return -1

static func _denied(state: Dictionary) -> Dictionary:
    return {"valid":false,"state":state.duplicate(true),"events":[]}

static func _event(state: Dictionary,id: String,fresh: Array) -> void:
    if not id in state["events_seen"]:
        state["events_seen"].append(id)
        fresh.append({"id":id,"text":EVENTS[id]})

static func _spend(unit: Dictionary) -> void:
    unit["acted"] = true
    unit["moved"] = true

static func _living(state: Dictionary) -> int:
    var count := 0
    for unit in state["field"]["units"]:
        if unit["faction"] == 0 and unit["hp"] > 0:
            count += 1
    return count

static func _routing(state: Dictionary) -> Array:
    var map: Array = state["field"]["terrain"].duplicate(true)
    for cell in Maps.at(state,OBSTRUCTIONS):
        map[cell.y][cell.x] = "water"
    var convoy_pos: Vector2i = state["convoy"]["pos"]
    map[convoy_pos.y][convoy_pos.x] = "water"
    return map

static func move(state: Dictionary,id: String,destination: Vector2i) -> Dictionary:
    if not valid(state) or state["status"] != "active":
        return _denied(state)
    if destination in Maps.at(state,OBSTRUCTIONS) or destination == state["convoy"]["pos"]:
        return _denied(state)
    var action: Dictionary = Move.move(state["field"]["units"],id,destination,0,_routing(state))
    if not action.get("valid",false):
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    next["field"]["units"] = action["units"]
    return {"valid":true,"state":next,"events":[],"cost":action["cost"]}

static func inspect(state: Dictionary,id: String,site: String) -> Dictionary:
    if not valid(state) or state["status"] != "active":
        return _denied(state)
    var index: int = _index(state,id)
    if index < 0:
        return _denied(state)
    var unit: Dictionary = state["field"]["units"][index]
    if not Turns.can_act(unit,0):
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    var event := ""
    if CONTACTS.has(site):
        if site in state["inspected"] or unit["pos"] != Maps.at(state,CONTACTS)[site]:
            return _denied(state)
        next["inspected"].append(site)
        event = site
    elif site == "record":
        if state["record"] or state["inspected"].size() != 2 or _distance(unit["pos"],state["convoy"]["pos"]) != 1:
            return _denied(state)
        next["record"] = true
        event = "record"
    elif site == "neutral":
        if state["post_logged"] or _distance(unit["pos"],Maps.at(state,NEUTRAL_POST)) != 1:
            return _denied(state)
        next["post_logged"] = true
        event = "neutral"
    else:
        return _denied(state)
    _spend(next["field"]["units"][index])
    var fresh: Array = []
    _event(next,event,fresh)
    return {"valid":true,"state":next,"events":fresh}

static func attack(state: Dictionary,id: String,target: String) -> Dictionary:
    if not valid(state) or state["status"] != "active" or target != HOSTILE or not "last_signal" in state["inspected"]:
        return _denied(state)
    var action: Dictionary = Combat.attack(state["field"]["units"],id,target,0,true,Rules.map_size(state["field"]["terrain"]),state["field"]["terrain"])
    if not action.get("valid",false):
        return _denied(state)
    if Tape.listening():
        Tape.fired(state["field"]["units"],action,id,target)
    var next: Dictionary = state.duplicate(true)
    next["field"]["units"] = action["units"]
    var fresh: Array = []
    if next["field"]["units"][_index(next,HOSTILE)]["hp"] == 0:
        _event(next,"armor",fresh)
    if _living(next) == 0:
        next["status"] = "failed"
        next["failure"] = "lost_escorts"
    return {"valid":true,"state":next,"events":fresh,"damage":action["damage"],"counter_damage":action["counter_damage"]}

static func escort_quote(state: Dictionary,id: String) -> Dictionary:
    if not valid(state) or state["status"] != "active" or not state["record"]:
        return {}
    return Escort.quote(state["convoy"],state["field"]["units"],id,0,Maps.at(state,EXIT),state["field"]["terrain"],Maps.at(state,OBSTRUCTIONS))

static func escort(state: Dictionary,id: String,destination: Vector2i) -> Dictionary:
    if not escort_quote(state,id).has(destination):
        return _denied(state)
    var result: Dictionary = Escort.advance(state["convoy"],state["field"]["units"],id,0,destination,Maps.at(state,EXIT),state["field"]["terrain"],Maps.at(state,OBSTRUCTIONS))
    if not result["valid"]:
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    next["convoy"] = result["convoy"]
    next["field"]["units"] = result["units"]
    var fresh: Array = []
    if next["convoy"]["arrived"]:
        next["status"] = "completed"
        _event(next,"extraction",fresh)
    return {"valid":true,"state":next,"events":fresh,"cost":result["cost"]}

static func end_turn(state: Dictionary) -> Dictionary:
    if not _valid(state,true) or state["status"] != "active":
        return _denied(state)
    var next: Dictionary = state.duplicate(true)
    if _living(next) == 0:
        next["status"] = "failed"
        next["failure"] = "lost_escorts"
    elif next["turn"] == Level.limit(state,TURN_LIMIT,CHAPTER):
        next["status"] = "failed"
        next["failure"] = "timeout"
    else:
        next["turn"] += 1
        # The identified armored contact remains stationary. It can return
        # fire once per player turn, using its own finite ammunition.
        next["field"]["units"] = Turns.begin_turn(Turns.begin_turn(next["field"]["units"],1),0)
        next["convoy"] = Escort.begin_turn(next["convoy"])
    return {"valid":true,"state":next,"events":[]}

static func available_unlocks(state: Dictionary) -> Array:
    return ["G04"] if valid(state) and state["status"] == "completed" else []

static func narrative_flags(state: Dictionary) -> Array:
    if not valid(state) or state["status"] != "completed":
        return []
    return ["c04_convoy_registrado","c04_puesto_intacto"] if state["post_logged"] else ["c04_convoy_registrado"]

static func observed(state: Dictionary) -> Dictionary:
    if not valid(state):
        return {}
    var field: Dictionary = state["field"].duplicate(true)
    # Full terrain is the public briefing map; before inspection the armored
    # contact is a non-targetable unknown marker. Never expose private ammo.
    var contacts: Array = []
    var units: Array = []
    for unit in field["units"]:
        if unit["id"] == HOSTILE:
            if unit["hp"] <= 0:
                continue
            if not "last_signal" in state["inspected"]:
                contacts.append({"pos":unit["pos"],"kind":"unknown","targetable":false})
                continue
            unit.erase("ammo")
            unit.erase("reacted")
        units.append(unit)
    field["units"] = units
    contacts.append({"pos":Maps.at(state,NEUTRAL_POST),"kind":"neutral","targetable":false})
    return {"field":field,"contacts":contacts,"convoy":state["convoy"].duplicate(true),
        "obstructions":Maps.at(state,OBSTRUCTIONS).duplicate(),"sites":Maps.at(state,CONTACTS).duplicate(),"exit":Maps.at(state,EXIT),
        "turn":state["turn"],"limit":Level.limit(state,TURN_LIMIT,CHAPTER),"status":state["status"],"failure":state["failure"],
        "inspected":state["inspected"].duplicate(),"record":state["record"],
        "post_logged":state["post_logged"],"events_seen":state["events_seen"].duplicate()}

static func _field_wire(field: Dictionary) -> String:
    var copy: Dictionary = field.duplicate(true)
    copy["winner"] = Turns.winner(copy["units"])
    return Codec.encode(copy)

static func valid(state: Dictionary) -> bool:
    return _valid(state,false)

static func _valid(state: Dictionary,allow_loss: bool) -> bool:
    if not Level.fits(state,11) or state.get("id") != CHAPTER or not state.get("version") is int or state["version"] != VERSION:
        return false
    if not state.get("turn") is int or state["turn"] < 1 or state["turn"] > Level.limit(state,TURN_LIMIT,CHAPTER):
        return false
    if state.get("status") not in ["active","completed","failed"] or not state.get("failure") is String:
        return false
    if not state.get("inspected") is Array or state["inspected"].size() > 2 or not state.get("record") is bool or not state.get("post_logged") is bool:
        return false
    if not state.get("events_seen") is Array or not state.get("field") is Dictionary or not state.get("convoy") is Dictionary:
        return false
    var known := {}
    for site in state["inspected"]:
        if not site is String or not CONTACTS.has(site) or known.has(site):
            return false
        known[site] = true
    var field: Dictionary = state["field"]
    if field.size() != 3 or field.get("faction") != 0 or field.get("terrain") != Maps.expected(CHAPTER,state,terrain()) or not field.get("units") is Array or field["units"].size() != Maps.present(state,ROSTER).size():
        return false
    var convoy: Dictionary = state["convoy"]
    if not Escort.valid(convoy,Maps.at(state,EXIT),field["terrain"]) or convoy["id"] != "C04_CONVOY" or convoy["pos"] in Maps.at(state,OBSTRUCTIONS):
        return false
    if state["record"] and known.size() != 2:
        return false
    if not state["record"] and (convoy["pos"] != Maps.at(state,CONVOY_START) or convoy["moved"]):
        return false
    var seen := {}
    var hostile_dead := false
    for unit in field["units"]:
        if not unit is Dictionary or not unit.get("id") is String or not ROSTER.has(unit["id"]) or seen.has(unit["id"]):
            return false
        var id: String = unit["id"]
        seen[id] = true
        var side: int = 1 if id == HOSTILE else 0
        if unit.get("role") != ROSTER[id] or unit.get("faction") != side or not unit.get("pos") is Vector2i or not unit.get("hp") is int or not unit.get("acted") is bool:
            return false
        if unit["pos"] in Maps.at(state,OBSTRUCTIONS) or (unit["hp"] > 0 and unit["pos"] == convoy["pos"]):
            return false
        var canonical: Dictionary = Roles.make_unit(id,side,unit["pos"],ROSTER[id])
        Level.arm(canonical,Level.of(state),CHAPTER)
        Logistics.equip(canonical)
        if unit["hp"] < 0 or unit["hp"] > canonical["hp"] or not unit.has("ammo") or not Logistics.valid_unit(unit):
            return false
        canonical["hp"] = unit["hp"]
        canonical["ammo"] = unit["ammo"]
        canonical["acted"] = unit["acted"]
        for key in ["moved","reacted"]:
            if unit.has(key):
                if not unit[key] is bool:
                    return false
                canonical[key] = unit[key]
        if canonical != unit:
            return false
        if id == HOSTILE:
            if unit["pos"] != Maps.at(state,Vector2i(6,5)) or unit["acted"] or unit.get("moved",false):
                return false
            hostile_dead = unit["hp"] == 0
            if not known.has("last_signal") and (unit["hp"] != Roles.PROFILES["bulwark"]["hp"] or unit.get("reacted",false) or unit["ammo"] != Logistics.ammo_capacity("bulwark")):
                return false
    if _field_wire(field).is_empty():
        return false
    var expected: Array = state["inspected"].duplicate()
    if state["record"]:
        expected.append("record")
    if state["post_logged"]:
        expected.append("neutral")
    if hostile_dead:
        expected.append("armor")
    if convoy["arrived"]:
        expected.append("extraction")
    if state["events_seen"].size() != expected.size():
        return false
    var unique := {}
    for event in state["events_seen"]:
        if not event is String or not event in expected or unique.has(event):
            return false
        unique[event] = true
    if "record" in unique:
        for site in CONTACTS:
            if state["events_seen"].find(site) > state["events_seen"].find("record"):
                return false
    if "armor" in unique and state["events_seen"].find("armor") < state["events_seen"].find("last_signal"):
        return false
    var living: int = _living(state)
    match state["status"]:
        "active":
            return not convoy["arrived"] and state["failure"].is_empty() and (living > 0 or allow_loss)
        "completed":
            return living > 0 and state["record"] and convoy["arrived"] and state["failure"].is_empty() and state["events_seen"].back() == "extraction"
        "failed":
            return not convoy["arrived"] and ((state["failure"] == "lost_escorts" and living == 0) or (state["failure"] == "timeout" and living > 0 and state["turn"] == Level.limit(state,TURN_LIMIT,CHAPTER)))
    return false

static func encode(state: Dictionary) -> String:
    if not valid(state):
        return ""
    var meta: Dictionary = state.duplicate(true)
    meta.erase("field")
    var pos: Vector2i = meta["convoy"]["pos"]
    meta["convoy"]["pos"] = [pos.x,pos.y]
    return JSON.stringify({"convoy_mission":meta,"field":JSON.parse_string(_field_wire(state["field"]))})

static func _whole(value: Variant) -> bool:
    return (value is int or value is float) and is_finite(float(value)) and float(value) == float(int(value))

static func decode(raw: String) -> Dictionary:
    if raw.is_empty() or raw.to_utf8_buffer().size() > 262144:
        return {}
    var parser := JSON.new()
    if parser.parse(raw) != OK or not parser.data is Dictionary:
        return {}
    var data: Dictionary = parser.data
    if data.size() != 2 or not data.get("convoy_mission") is Dictionary or not data.get("field") is Dictionary:
        return {}
    var state: Dictionary = data["convoy_mission"].duplicate(true)
    for key in ["version","turn"]:
        if not _whole(state.get(key)):
            return {}
        state[key] = int(state[key])
    if not state.get("convoy") is Dictionary or not state["convoy"].get("pos") is Array:
        return {}
    var pos: Array = state["convoy"]["pos"]
    if pos.size() != 2 or not _whole(pos[0]) or not _whole(pos[1]):
        return {}
    if pos[0] < 0 or pos[0] >= Maps.SIZE.x or pos[1] < 0 or pos[1] >= Maps.SIZE.y:
        return {}
    state["convoy"]["pos"] = Vector2i(int(pos[0]),int(pos[1]))
    var field: Dictionary = Codec.decode(JSON.stringify(data["field"]))
    if field.is_empty():
        return {}
    field.erase("winner")
    state["field"] = field
    return state if valid(state) else {}
