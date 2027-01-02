extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Transport = preload("res://scripts/core/CampaignTransport.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C12"
const LIMIT := 6
const GOAL := 5
const PUMP := Vector2i(3,2)
const FARM := Vector2i(3,5)
const TOWN := Vector2i(1,4)
const IFV := "V"
const INFANTRY := ["G1","G2","R"]
const RIVALS := {"N":PUMP,"S":FARM,"P":FARM}
const EVENTS := {
    "bridge":"CONSEJO DEL VALLE: El puente quedó abierto. Han llegado dos cargas de reserva.",
    "ford":"CONSEJO DEL VALLE: El puente está inutilizado. Para mantener los envíos, pedid al pueblo dos cargas de reserva.",
    "town":"CONSEJO DEL VALLE: Las familias ceden sus reservas. Devuélvanles agua y alimentos.",
    "shortage":"RADIO: Sin reserva para este envío. El valle deberá esperar una ronda más.",
    "win":"Los convoyes entregan agua y alimentos. Las granjas y la estación de bombeo siguen funcionando."
}

static func terrain() -> Array:
    return [
        ["forest","forest","plain","plain","forest","water","forest","plain","mountain","mountain"],
        ["forest","plain","plain","forest","plain","water","forest","plain","plain","forest"],
        ["road","road","road","forest","road","road","road","road","plain","forest"],
        ["forest","plain","plain","plain","forest","water","plain","plain","forest","plain"],
        ["road","road","road","road","road","water","plain","plain","plain","plain"],
        ["plain","plain","road","forest","road","road","road","road","road","road"],
        ["forest","plain","plain","plain","forest","water","plain","plain","forest","plain"],
        ["forest","forest","mountain","plain","forest","water","mountain","plain","forest","plain"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var units: Array = Logistics.equip_army([
        Roles.make_unit("G1",0,PUMP,"line"),
        Roles.make_unit("G2",0,FARM,"line"),
        Roles.make_unit("R",0,Vector2i(1,3),"scout"),
        Roles.make_unit(IFV,0,Vector2i(3,4),"ifv"),
        Roles.make_unit("N",1,Vector2i(8,2),"line"),
        Roles.make_unit("S",1,Vector2i(8,5),"line"),
        Roles.make_unit("P",1,Vector2i(9,5),"piercer")
    ])
    return {"field":{"units":Turns.begin_turn(units,0),"terrain":terrain(),"faction":0},
        "history":[],"status":"setup","turn":1,"failure":"","route":"","events_seen":[],
        "cargo":[],"reserves":0,"town_aid":false,"water":0,"food":0,"ownership":{PUMP:0,FARM:0}}

static func begin(bridge_intact: bool) -> Dictionary:
    return act(start(),"bridge" if bridge_intact else "ford")["state"]

static func reachable(state: Dictionary, id: String) -> Dictionary:
    return Field.reachable(state["field"],id,0,state["field"]["terrain"]) if state["status"] == "active" else {}

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func unload_order(cell: Vector2i) -> String:
    return "unload:%d:%d" % [cell.x,cell.y]

static func choice_pending(_state: Dictionary) -> bool:
    return false

static func _move(state: Dictionary, parts: PackedStringArray, command: String) -> bool:
    var cell := Vector2i(parts[2].to_int(),parts[3].to_int())
    if command != move_order(parts[1],cell):
        return false
    var field: Dictionary = state["field"]
    var result: Dictionary = Move.move(field["units"],parts[1],cell,0,field["terrain"])
    if not result["valid"]:
        return false
    field["units"] = result["units"]
    return true

static func _town(state: Dictionary, id: String) -> bool:
    var field: Dictionary = state["field"]
    var actor: Dictionary = Field.unit(field,id)
    if state["town_aid"] or not Turns.can_act(actor,0) or actor["pos"] != Maps.at(state,TOWN):
        return false
    field["units"] = Turns.mark_acted(field["units"],id,0)["units"]
    state["town_aid"] = true
    state["reserves"] += 2
    state["events_seen"].append("town")
    return true

static func _ship(state: Dictionary) -> void:
    if state["turn"] in [3,5]:
        if state["reserves"] == 0:
            if not "shortage" in state["events_seen"]:
                state["events_seen"].append("shortage")
            return
        state["reserves"] -= 1
    if state["ownership"][Maps.at(state,PUMP)] == 0:
        state["water"] += 1
    if state["ownership"][Maps.at(state,FARM)] == 0:
        state["food"] += 1

static func _end(state: Dictionary) -> void:
    var field: Dictionary = state["field"]
    Field.occupy(field,state["ownership"],0)
    field["units"] = Turns.begin_turn(field["units"],1)
    for enemy in RIVALS:
        Field.approach(field,enemy,1,Maps.at(state,RIVALS)[enemy])
        for target in Field.targets(field,enemy,[IFV]+INFANTRY):
            if Field.fire(field,enemy,target,1):
                break
    Field.occupy(field,state["ownership"],1)
    field["units"] = Turns.begin_turn(field["units"],0)
    if Field.unit(field,IFV)["hp"] <= 0:
        state["cargo"].clear()
    if state["ownership"][Maps.at(state,PUMP)] == 1 and state["ownership"][Maps.at(state,FARM)] == 1:
        state["status"] = "lost"
        state["failure"] = "sites"
        return
    _ship(state)
    if state["turn"] == LIMIT:
        if state["water"] >= GOAL and state["food"] >= GOAL and state["ownership"][Maps.at(state,PUMP)] == 0 and state["ownership"][Maps.at(state,FARM)] == 0:
            state["status"] = "won"
            state["events_seen"].append("win")
        else:
            state["status"] = "lost"
            state["failure"] = "shipments"
    else:
        state["turn"] += 1

static func act(state: Dictionary, command: String) -> Dictionary:
    var denied := {"valid":false,"state":state}
    var next: Dictionary = state.duplicate(true)
    if state.get("status") == "setup" and command in ["bridge","ford"]:
        next["status"] = "active"
        next["route"] = command
        next["reserves"] = 2 if command == "bridge" else 0
        next["events_seen"].append(command)
        next["history"].append(command)
        return {"valid":true,"state":next}
    if state.get("status") != "active":
        return denied
    var parts := command.split(":")
    if command == "end":
        _end(next)
    elif parts.size() == 4 and parts[0] == "move" and parts[1] in [IFV]+INFANTRY:
        if not _move(next,parts,command):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in [IFV]+INFANTRY and RIVALS.has(parts[2]):
        if not Field.fire(next["field"],parts[1],parts[2],0):
            return denied
        if Field.unit(next["field"],IFV)["hp"] <= 0:
            next["cargo"].clear()
    elif parts.size() == 2 and parts[0] == "embark" and parts[1] in INFANTRY:
        if not Transport.embark(next["field"],next["cargo"],IFV,parts[1],1):
            return denied
    elif parts.size() == 3 and parts[0] == "unload":
        var cell := Vector2i(parts[1].to_int(),parts[2].to_int())
        if command != unload_order(cell) or not Transport.unload(next["field"],next["cargo"],IFV,cell):
            return denied
    elif parts.size() == 2 and parts[0] == "town" and parts[1] in INFANTRY:
        if not _town(next,parts[1]):
            return denied
    else:
        return denied
    next["history"].append(command)
    return {"valid":true,"state":next}

static func progress_text(state: Dictionary) -> String:
    return "Ronda %d/%d · Agua %d/%d · Alimentos %d/%d\nReservas %d · VCI %d/1 a bordo" % [
        state["turn"],LIMIT,state["water"],GOAL,state["food"],GOAL,state["reserves"],state["cargo"].size()]

static func earned_profiles(state: Dictionary) -> Array:
    return ["G08"] if state.get("status") == "won" and not encode(state).is_empty() else []

static func narrative_flags(state: Dictionary) -> Array:
    if earned_profiles(state).is_empty():
        return []
    var flags := ["c12_abastecimiento_entregado"]
    if not state["town_aid"]:
        flags.append("c12_reservas_civiles_intactas")
    return flags

static func encode(state: Dictionary) -> String:
    if state.get("status") == "setup":
        return ""
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    var state: Dictionary = Checkpoint.decode(CHAPTER,wire,start,act)
    return {} if state.get("status") == "setup" else state
