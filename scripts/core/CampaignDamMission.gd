extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Transport = preload("res://scripts/core/CampaignTransport.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C23"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const LIMIT := 9
const DAM := Vector2i(4,4)
const PAD := Vector2i(2,5)
const PICKUP := Vector2i(7,3)
const CONTACT := Vector2i(2,6)
const HELO := "A"
const SCOUT := "R"
const TECHS := ["T1","T2"]
const TROOPS := ["G",SCOUT,"B"]
const FOES := ["N","P"]
const EVENTS := {
    "contact":"SOLAR: Podemos acercar combustible a la zona de rescate. A cambio pedimos dos depósitos de agua potable.",
    "trade":"UNIÓN VERDE: Cerrado el acuerdo. La cuadrilla de Solar espera al helicóptero en la orilla oriental.",
    "reserve":"UNIÓN VERDE: Conservamos el agua. El vuelo de rescate deberá ajustarse a la reserva de a bordo.",
    "fuel":"SOLAR: La aeronave ha recibido combustible en la zona de rescate.",
    "first":"OPERACIONES: El primer técnico está en la orilla occidental.",
    "win":"Los técnicos pueden volver a operar las compuertas. La presa y su agua permanecen en manos del valle."
}

static func terrain() -> Array:
    return [
        ["forest","plain","forest","plain","water","water","forest","plain","forest","mountain"],
        ["plain","plain","plain","forest","water","water","plain","plain","road","plain"],
        ["road","road","plain","forest","water","water","plain","plain","road","plain"],
        ["forest","plain","plain","plain","water","water","road","plain","plain","forest"],
        ["road","road","road","road","forest","road","road","road","road","road"],
        ["plain","plain","plain","road","water","water","plain","forest","plain","plain"],
        ["forest","plain","road","plain","water","water","forest","plain","plain","forest"],
        ["mountain","forest","plain","forest","water","water","plain","forest","plain","mountain"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var units: Array = Logistics.equip_army([
        Roles.make_unit(HELO,0,PAD,"transport_heli"),
        Roles.make_unit("G",0,DAM,"line"),
        Roles.make_unit(SCOUT,0,Vector2i(3,5),"scout"),
        Roles.make_unit("B",0,Vector2i(3,4),"bulwark"),
        Roles.make_unit("T1",0,Vector2i(8,3),"engineer"),
        Roles.make_unit("T2",0,Vector2i(7,2),"engineer"),
        Roles.make_unit("N",1,Vector2i(7,4),"line"),
        Roles.make_unit("P",1,Vector2i(9,5),"piercer")
    ])
    units[0]["fuel"] = 18
    return {"field":{"units":Turns.begin_turn(units,0),"terrain":terrain(),"faction":0,"winner":-1,
        "economy":{"modern":true,"credits":[0,0],"sites":[{"kind":"airbase","pos":PAD,"owner":0,"produced_turn":-1}]}},
        "history":[],"status":"active","turn":1,"failure":"","cargo":[],"rescued":[],"water":4,
        "conversation":false,"deal":"","events_seen":[],"ownership":{DAM:0}}

static func choice_pending(state: Dictionary) -> bool:
    return state["conversation"] and state["deal"].is_empty()

static func reachable(state: Dictionary, id: String) -> Dictionary:
    return Field.reachable(state["field"],id,0,state["field"]["terrain"]) if state["status"] == "active" and id in TROOPS+[HELO] else {}

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func unload_order(cell: Vector2i) -> String:
    return "unload:%d:%d" % [cell.x,cell.y]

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

static func _contact(state: Dictionary) -> bool:
    var field: Dictionary = state["field"]
    var scout: Dictionary = Field.unit(field,SCOUT)
    if state["conversation"] or not Turns.can_act(scout,0) or scout["pos"] != Maps.at(state,CONTACT):
        return false
    field["units"] = Turns.mark_acted(field["units"],SCOUT,0)["units"]
    state["conversation"] = true
    state["events_seen"].append("contact")
    return true

static func _deal(state: Dictionary, decision: String) -> void:
    state["deal"] = decision
    if decision == "trade":
        state["water"] -= 2
        var economy: Dictionary = state["field"]["economy"]
        economy["credits"][0] = 100
        economy["sites"].append({"kind":"airbase","pos":Maps.at(state,PICKUP),"owner":0,"produced_turn":-1})
    state["events_seen"].append(decision)

static func _fuel(state: Dictionary) -> bool:
    var field: Dictionary = state["field"]
    if state["deal"] != "trade" or Field.unit(field,HELO)["pos"] != Maps.at(state,PICKUP):
        return false
    var result: Dictionary = Logistics.resupply(field,HELO)
    if not result.get("valid",false) or result.get("source_kind") != "base":
        return false
    state["field"] = result["state"]
    if not "fuel" in state["events_seen"]:
        state["events_seen"].append("fuel")
    return true

static func _unload(state: Dictionary, destination: Vector2i) -> bool:
    var field: Dictionary = state["field"]
    if Field.unit(field,HELO)["pos"] != Maps.at(state,PAD) or state["cargo"].is_empty() or destination.x >= Maps.at(state,DAM).x:
        return false
    var passenger: String = state["cargo"][0]["id"]
    if not Transport.unload(field,state["cargo"],HELO,destination):
        return false
    state["rescued"].append(passenger)
    if state["rescued"].size() == 1:
        state["events_seen"].append("first")
    return true

static func _round(state: Dictionary) -> void:
    var field: Dictionary = Logistics.apply_turn_upkeep(state["field"])
    state["field"] = field
    Field.occupy(field,state["ownership"],0)
    field["units"] = Turns.begin_turn(field["units"],1)
    for enemy in FOES:
        Field.approach(field,enemy,1,Maps.at(state,DAM))
        for target in Field.targets(field,enemy,TROOPS):
            if Field.fire(field,enemy,target,1):
                break
    Field.occupy(field,state["ownership"],1)
    field["units"] = Turns.begin_turn(field["units"],0)

static func _resolve(state: Dictionary, ended: bool) -> void:
    if Field.unit(state["field"],HELO)["hp"] <= 0:
        state["status"] = "lost"
        state["failure"] = "helo"
        state["cargo"].clear()
    elif state["ownership"][Maps.at(state,DAM)] == 1:
        state["status"] = "lost"
        state["failure"] = "dam"
    elif state["rescued"].size() == 2:
        state["status"] = "won"
        state["events_seen"].append("win")
    elif ended and state["turn"] == Level.limit(state,LIMIT,CHAPTER):
        state["status"] = "lost"
        state["failure"] = "deadline"
    elif ended:
        state["turn"] += 1

static func act(state: Dictionary, command: String) -> Dictionary:
    var denied := {"valid":false,"state":state}
    if state.get("status") != "active":
        return denied
    var parts := command.split(":")
    var next: Dictionary = state.duplicate(true)
    var ended: bool = command == "end"
    var field: Dictionary = next["field"]
    if choice_pending(state):
        if command not in ["trade","reserve"]:
            return denied
        _deal(next,command)
    elif ended:
        _round(next)
    elif command == "contact":
        if not _contact(next):
            return denied
    elif command == "refuel":
        if not _fuel(next):
            return denied
    elif parts.size() == 4 and parts[0] == "move" and parts[1] in TROOPS+[HELO]:
        if not _move(next,command,parts):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in TROOPS and parts[2] in FOES:
        if not Field.fire(field,parts[1],parts[2],0):
            return denied
    elif parts.size() == 2 and parts[0] == "embark" and parts[1] in TECHS:
        if Field.unit(field,HELO)["pos"] != Maps.at(state,PICKUP) or not Transport.embark(field,next["cargo"],HELO,parts[1],2):
            return denied
    elif parts.size() == 3 and parts[0] == "unload":
        var destination := Vector2i(parts[1].to_int(),parts[2].to_int())
        if command != unload_order(destination) or not _unload(next,destination):
            return denied
    else:
        return denied
    _resolve(next,ended)
    next["history"].append(command)
    return {"valid":true,"state":next}

static func progress_text(state: Dictionary) -> String:
    return "Ronda %d/%d · Técnicos %d/2 · Agua %d\nHelicóptero: %d de combustible" % [
        state["turn"],Level.limit(state,LIMIT,CHAPTER),state["rescued"].size(),state["water"],Field.unit(state["field"],HELO)["fuel"]]

static func completed(state: Dictionary) -> bool:
    return state.get("status") == "won" and not encode(state).is_empty()

static func narrative_record(state: Dictionary) -> Dictionary:
    if not completed(state):
        return {}
    var flags := ["c23_presa_defendida","c23_tecnicos_rescatados"]
    if state["deal"] == "trade":
        flags.append("c23_acuerdo_solar")
    return {"flags":flags,"decision":{"solar_agreement":state["deal"] == "trade","water_reserves":state["water"]}}

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
