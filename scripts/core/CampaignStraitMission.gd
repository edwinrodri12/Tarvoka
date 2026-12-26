extends RefCounted

const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Transport = preload("res://scripts/core/CampaignTransport.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C20"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const LIMIT := 12
const GRID := Vector2i(24,18)
const PORT := Vector2i(19,9)
const NORTH := Vector2i(19,8)
const SOUTH := Vector2i(19,12)
const SHIP := "D"
const CORVETTE := "C"
const MISSILE := "M"
const SQUADS := ["G","R"]
const FLEET := [SHIP,CORVETTE,MISSILE]
const HOSTILES := ["E","F","N"]
const EVENTS := {
    "landfall":"CABO ORIENTAL: Primera escuadra en tierra. Intentamos abrir el muelle.",
    "sector":"CABO ORIENTAL: Ambas escuadras están en la orilla. Asegurad el acceso del puerto.",
    "win":"El estrecho está abierto al tránsito militar. El combustible civil escasea: en el muelle aún esperan los barcos de alimentos."
}

static func terrain() -> Array:
    var map: Array = []
    for y in range(GRID.y):
        var row: Array = []
        for x in range(GRID.x):
            var island: bool = (x in [10,11,12] and y >= 6 and y <= 10) or (x in [16,17] and y in [2,3,4])
            var kind := "water"
            if island:
                kind = "mountain"
            elif x <= 4 or x >= 19:
                kind = "forest" if (x+y)%5 == 0 else "plain"
                if y in [8,9,12] or x in [2,21]:
                    kind = "road"
            row.append(kind)
        map.append(row)
    return map

# This map was already large: it has a single edition.
static func start(_edition: int = 1) -> Dictionary:
    var units: Array = Logistics.equip_army([
        Roles.make_unit(SHIP,0,Vector2i(5,12),"landing_ship"),
        Roles.make_unit(CORVETTE,0,Vector2i(6,11),"corvette"),
        Roles.make_unit(MISSILE,0,Vector2i(6,13),"missile_boat"),
        Roles.make_unit("E",1,Vector2i(15,12),"corvette"),
        Roles.make_unit("F",1,Vector2i(16,7),"missile_boat"),
        Roles.make_unit("N",1,PORT,"scout")
    ])
    units[0]["fuel"] = 28
    units[1]["fuel"] = 24
    units[2]["fuel"] = 19
    var cargo: Array = Logistics.equip_army([
        Roles.make_unit("G",0,Vector2i(4,12),"line"),Roles.make_unit("R",0,Vector2i(4,13),"scout")
    ])
    return {"field":{"units":Turns.begin_turn(units,0),"terrain":terrain(),"faction":0},
        "history":[],"status":"active","turn":1,"failure":"","cargo":cargo,"landings":[],"events_seen":[],
        "ownership":{PORT:1}}

static func choice_pending(_state: Dictionary) -> bool:
    return false

static func reachable(state: Dictionary, id: String) -> Dictionary:
    return Field.reachable(state["field"],id,0,state["field"]["terrain"]) if state["status"] == "active" else {}

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func unload_order(cell: Vector2i) -> String:
    return "unload:%d:%d" % [cell.x,cell.y]

static func _move(state: Dictionary, command: String, parts: PackedStringArray) -> bool:
    var cell := Vector2i(parts[2].to_int(),parts[3].to_int())
    if command != move_order(parts[1],cell):
        return false
    var field: Dictionary = state["field"]
    var result: Dictionary = Move.move(field["units"],parts[1],cell,0,field["terrain"])
    if not result["valid"]:
        return false
    field["units"] = result["units"]
    return true

static func _land(state: Dictionary, cell: Vector2i) -> bool:
    if cell not in [NORTH,SOUTH] or not Transport.unload(state["field"],state["cargo"],SHIP,cell):
        return false
    state["landings"].append(cell)
    state["events_seen"].append("landfall" if state["landings"].size() == 1 else "sector")
    return true

static func _round(state: Dictionary) -> void:
    var field: Dictionary = Logistics.apply_turn_upkeep(state["field"])
    state["field"] = field
    Field.occupy(field,state["ownership"],0)
    field["units"] = Turns.begin_turn(field["units"],1)
    var ship: Dictionary = Field.unit(field,SHIP)
    var pass_y: int = 5 if ship["pos"].y <= 8 else 12
    Field.approach(field,"E",1,Vector2i(11,pass_y))
    Field.approach(field,"F",1,Vector2i(17,8))
    for rival in ["E","F"]:
        for target in Field.targets(field,rival,FLEET):
            if Field.fire(field,rival,target,1):
                break
    for target in Field.targets(field,"N",SQUADS):
        if Field.fire(field,"N",target,1):
            break
    Field.occupy(field,state["ownership"],1)
    field["units"] = Turns.begin_turn(field["units"],0)

static func _resolve(state: Dictionary, ended: bool) -> void:
    var field: Dictionary = state["field"]
    if Field.unit(field,SHIP)["hp"] <= 0:
        state["status"] = "lost"
        state["failure"] = "ship"
        state["cargo"].clear()
    elif state["cargo"].is_empty() and SQUADS.all(func(id): return Field.unit(field,id)["hp"] <= 0):
        state["status"] = "lost"
        state["failure"] = "landing"
    elif ended and state["landings"].size() == 2 and state["ownership"][PORT] == 0:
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
    if ended:
        _round(next)
    elif parts.size() == 4 and parts[0] == "move" and parts[1] in FLEET+SQUADS:
        if not _move(next,command,parts):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in FLEET+SQUADS and parts[2] in HOSTILES:
        if not Field.fire(next["field"],parts[1],parts[2],0):
            return denied
    elif parts.size() == 3 and parts[0] == "unload":
        var cell := Vector2i(parts[1].to_int(),parts[2].to_int())
        if command != unload_order(cell) or not _land(next,cell):
            return denied
    else:
        return denied
    _resolve(next,ended)
    next["history"].append(command)
    return {"valid":true,"state":next}

static func progress_text(state: Dictionary) -> String:
    return "Ronda %d/%d · Escuadras en costa %d/2" % [state["turn"],Level.limit(state,LIMIT,CHAPTER),state["landings"].size()]

static func completed(state: Dictionary) -> bool:
    return state.get("status") == "won" and not encode(state).is_empty()

static func narrative_record(state: Dictionary) -> Dictionary:
    if not completed(state):
        return {}
    var field: Dictionary = state["field"]
    var escorted: bool = [CORVETTE,MISSILE].all(func(id): return Field.unit(field,id)["hp"] > 0)
    var flags := ["c20_estrecho_abierto","c20_crisis_abastecimiento"]
    if escorted:
        flags.append("c20_escolta_intacta")
    return {"flags":flags,"decision":{"escorts_survived":escorted}}

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
