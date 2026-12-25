extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C10"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const LIMIT := 8
const POST := Vector2i(6,3)
const BRIDGE := Vector2i(4,5)
const SUPPORT := Vector2i(5,5)
const TRUCK := "T"
const PLAYERS := ["G","R","P",TRUCK,"V1"]
const RIVALS := {"B":Vector2i(7,3),"L":Vector2i(7,4),"N":POST,"W1":Vector2i(7,2)}
const EVENTS := {
    "channel":"NORTE: Identifíquense. No hay autorización para cruzar.\nESCARLATA: Solicito apertura del corredor humanitario.",
    "shot":"OFICIAL: El mundo se enterará de quién disparó.\nESCARLATA: Asegúrate de que también sepa por qué.",
    "bridge":"OPERACIONES: El puente quedó dañado. Todavía puede cruzarse, pero el paso es más lento.",
    "capture":"Puesto ocupado. Mantén una unidad capaz de capturar durante la respuesta rival.",
    "elsewhere":"OFICIAL: El primer disparo fue en otro sector.\nESCARLATA: Entonces al menos no empezó aquí.",
    "epilogue":"Meridian falla en los ocho territorios. Orden Ónix y Sindicato Violeta conservan una prueba incompleta de Nudo Siete."
}

static func terrain() -> Array:
    return [
        ["forest","plain","forest","mountain","water","mountain","plain","plain","plain","forest"],
        ["forest","plain","plain","forest","water","forest","plain","road","plain","plain"],
        ["road","road","road","road","road","road","road","road","road","plain"],
        ["plain","plain","plain","forest","water","plain","plain","plain","forest","forest"],
        ["forest","plain","plain","forest","water","plain","forest","plain","plain","plain"],
        ["road","road","road","road","road","road","road","road","road","road"],
        ["forest","plain","forest","plain","water","plain","forest","plain","plain","plain"],
        ["mountain","forest","plain","plain","water","plain","plain","forest","plain","plain"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var units: Array = Logistics.equip_army([
        Roles.make_unit("G",0,Vector2i(3,5),"line"),
        Roles.make_unit("R",0,Vector2i(2,2),"scout"),
        Roles.make_unit("P",0,Vector2i(2,5),"piercer"),
        Roles.make_unit(TRUCK,0,Vector2i(1,5),"logistics"),
        Roles.make_unit("B",1,Vector2i(7,3),"bulwark"),
        Roles.make_unit("L",1,Vector2i(8,2),"artillery"),
        Roles.make_unit("N",1,Vector2i(9,6),"line")
    ])
    return {"field":{"units":Turns.begin_turn(units,0),"terrain":terrain(),"faction":0},
        "history":[],"status":"active","turn":1,"failure":"","held":0,
        "events_seen":["channel"],"local_shot":false,"bridge_intact":true,"ownership":{POST:1}}

static func choice_pending(_state: Dictionary) -> bool:
    return false

static func reachable(state: Dictionary, id: String) -> Dictionary:
    return Field.reachable(state["field"],id,0,state["field"]["terrain"]) if state["status"] == "active" else {}

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

static func _move(state: Dictionary, parts: PackedStringArray, order: String) -> bool:
    var destination := Vector2i(parts[2].to_int(),parts[3].to_int())
    if order != move_order(parts[1],destination):
        return false
    var field: Dictionary = state["field"]
    var result: Dictionary = Move.move(field["units"],parts[1],destination,0,field["terrain"])
    if not result["valid"]:
        return false
    field["units"] = result["units"]
    return true

static func _fire(state: Dictionary, source: String, target: String, side: int) -> bool:
    var field: Dictionary = state["field"]
    var target_cell: Vector2i = Field.unit(field,target)["pos"]
    if not Field.fire(field,source,target,side):
        return false
    if not state["local_shot"]:
        state["local_shot"] = true
        state["events_seen"].append("shot")
    if state["bridge_intact"] and target_cell == Maps.at(state,BRIDGE):
        state["bridge_intact"] = false
        field["terrain"][Maps.at(state,BRIDGE).y][Maps.at(state,BRIDGE).x] = "plain"
        state["events_seen"].append("bridge")
    return true

static func _transport_ready(field: Dictionary) -> bool:
    var truck: Dictionary = Field.unit(field,TRUCK)
    return truck["hp"] > 0 and truck["pos"] == Maps.at(field,SUPPORT)

static func _resolve_loss(state: Dictionary) -> void:
    var field: Dictionary = state["field"]
    if Field.unit(field,TRUCK)["hp"] <= 0:
        state["status"] = "lost"
        state["failure"] = "transport"
    elif not Maps.present(state,PLAYERS).any(func(id): return Economy.can_capture(Field.unit(field,id))):
        state["status"] = "lost"
        state["failure"] = "infantry"

static func _end_round(state: Dictionary) -> void:
    var field: Dictionary = state["field"]
    Field.occupy(field,state["ownership"],0)
    if state["ownership"][Maps.at(state,POST)] == 0 and not "capture" in state["events_seen"]:
        state["events_seen"].append("capture")
    field["units"] = Turns.begin_turn(field["units"],1)
    for id in Maps.present(state,RIVALS):
        var goal: Vector2i = Maps.at(state,RIVALS)[id]
        if id == "N" and state["turn"] == 1:
            goal = Maps.at(state,Vector2i(8,6))
        Field.approach(field,id,1,goal)
        if state["local_shot"]:
            for target in Field.targets(field,id,Maps.present(state,PLAYERS)):
                if _fire(state,id,target,1):
                    break
    Field.occupy(field,state["ownership"],1)
    field["units"] = Turns.begin_turn(field["units"],0)
    _resolve_loss(state)
    if state["status"] == "lost":
        return
    var occupying: bool = field["units"].any(func(item): return item["faction"] == 0 and item["pos"] == Maps.at(state,POST) and Economy.can_capture(item))
    if state["ownership"][Maps.at(state,POST)] == 0 and occupying:
        state["held"] += 1
    else:
        state["held"] = 0
    if state["held"] >= 2 and _transport_ready(field):
        state["status"] = "won"
        if not state["local_shot"]:
            state["events_seen"].append("elsewhere")
        state["events_seen"].append("epilogue")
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
        _end_round(next)
    elif parts.size() == 4 and parts[0] == "move" and parts[1] in PLAYERS:
        if not _move(next,parts,order):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in PLAYERS and RIVALS.has(parts[2]):
        if not _fire(next,parts[1],parts[2],0):
            return denied
        _resolve_loss(next)
    else:
        return denied
    next["history"].append(order)
    return {"valid":true,"state":next}

static func progress_text(state: Dictionary) -> String:
    var logistics: String = "en apoyo" if _transport_ready(state["field"]) else "en tránsito"
    return "Ronda %d/%d · Control %d/2 · Transporte %s" % [state["turn"],Level.limit(state,LIMIT,CHAPTER),mini(2,state["held"]),logistics]

static func completed(state: Dictionary) -> bool:
    return state.get("status") == "won" and not encode(state).is_empty()

static func narrative_flags(state: Dictionary) -> Array:
    if not completed(state):
        return []
    var flags := ["c10_paso_controlado"]
    if state["local_shot"]:
        flags.append("c10_disparo_sector")
    if state["bridge_intact"]:
        flags.append("c10_puente_intacto")
    return flags

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
