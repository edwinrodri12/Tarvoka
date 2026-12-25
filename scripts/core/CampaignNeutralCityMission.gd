extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Boundary = preload("res://scripts/core/CampaignFireBoundary.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")

const CHAPTER := "C18"
const Level = preload("res://scripts/core/CampaignLevel.gd")
const LIMIT := 8
const NORTH := Vector2i(5,1)
const SOUTH := Vector2i(5,6)
const AIR_DEFENSE := "A"
const DRONE := "D"
const CITY := [Vector2i(4,3),Vector2i(5,3),Vector2i(4,4),Vector2i(5,4)]
const PATROL: Array[Vector2i] = [Vector2i(8,0),Vector2i(7,1),Vector2i(6,2),Vector2i(5,3)]
# Since the third edition (CampaignMaps) another drone comes the other way
# round. It is one step further at the end of each round.
const SECOND := "W1"
const SECOND_PATROL: Array[Vector2i] = [Vector2i(12,8),Vector2i(10,8),Vector2i(8,7),Vector2i(7,6),Vector2i(6,5),Vector2i(5,4)]
const ALLIES := ["G1","G2","B",AIR_DEFENSE]
const TARGETS := ["N","S","P",DRONE,SECOND]
const EVENTS := {
    "warning":"ENLACE CIVIL: Esa franja sigue siendo neutral. Ninguna patrulla tiene autorización para abrir fuego dentro de la ciudad ni a través de ella.",
    "intercept":"CONTROL AÉREO: Dron interceptado antes de que cruzara el perímetro.",
    "second":"CONTROL AÉREO: Un dron menos. Queda otro en el aire y también va hacia la ciudad.",
    "win":"Los dos puestos quedan asegurados. El municipio conserva su propia autoridad."
}

static func terrain() -> Array:
    return [
        ["forest","forest","plain","mountain","forest","plain","forest","plain","plain","forest"],
        ["road","road","road","road","road","road","forest","road","road","road"],
        ["plain","plain","road","forest","plain","plain","road","plain","forest","plain"],
        ["forest","plain","road","road","road","road","road","road","plain","forest"],
        ["forest","plain","road","road","road","road","road","road","plain","forest"],
        ["plain","plain","road","forest","plain","plain","road","plain","forest","plain"],
        ["road","road","road","road","road","road","forest","road","road","road"],
        ["forest","mountain","plain","forest","plain","forest","plain","forest","plain","forest"]
    ]

static func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

static func _opening() -> Dictionary:
    var units: Array = Logistics.equip_army([
        Roles.make_unit("G1",0,Vector2i(3,1),"line"),
        Roles.make_unit("G2",0,Vector2i(3,6),"line"),
        Roles.make_unit("B",0,Vector2i(4,2),"bulwark"),
        Roles.make_unit(AIR_DEFENSE,0,Vector2i(2,2),"mobile_aa"),
        Roles.make_unit("N",1,Vector2i(7,1),"line"),
        Roles.make_unit("S",1,Vector2i(7,6),"scout"),
        Roles.make_unit("P",1,Vector2i(8,5),"piercer"),
        Roles.make_unit(DRONE,1,PATROL[0],"fpv")
    ])
    return {"field":{"units":Turns.begin_turn(units,0),"terrain":terrain(),"faction":0},
        "history":[],"status":"active","turn":1,"failure":"","d_step":0,
        "entered_city":false,"events_seen":["warning"],"ownership":{NORTH:1,SOUTH:1}}

static func choice_pending(_state: Dictionary) -> bool:
    return false

static func reachable(state: Dictionary, id: String) -> Dictionary:
    return Field.reachable(state["field"],id,0,state["field"]["terrain"]) if state["status"] == "active" else {}

static func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

# The protected urban rectangle remains neutral after both sides move. Limit
# authorized fire by cell geometry before consulting standard combat rules.
static func _protected_exchange(field: Dictionary, source: String, target: String) -> bool:
    var attacker: Dictionary = Field.unit(field,source)
    var defender: Dictionary = Field.unit(field,target)
    if attacker.is_empty() or defender.is_empty():
        return true
    return Boundary.crosses(Maps.at(field,CITY),attacker["pos"],defender["pos"])

static func _fire(state: Dictionary, source: String, target: String, side: int) -> bool:
    if _protected_exchange(state["field"],source,target):
        return false
    if not Field.fire(state["field"],source,target,side):
        return false
    if target in [DRONE,SECOND] and Field.unit(state["field"],target)["hp"] <= 0:
        state["events_seen"].append("intercept" if _sky_clear(state) else "second")
    return true

static func _move(state: Dictionary, order: String, parts: PackedStringArray) -> bool:
    var cell := Vector2i(parts[2].to_int(),parts[3].to_int())
    if order != move_order(parts[1],cell):
        return false
    var field: Dictionary = state["field"]
    var result: Dictionary = Move.move(field["units"],parts[1],cell,0,field["terrain"])
    if not result["valid"]:
        return false
    field["units"] = result["units"]
    if cell in Maps.at(state,CITY):
        state["entered_city"] = true
    return true

static func _drone(state: Dictionary) -> bool:
    var field: Dictionary = state["field"]
    if Field.unit(field,DRONE)["hp"] <= 0:
        return true
    var step: int = state["d_step"]+1
    if step >= PATROL.size():
        return false
    var movement: Dictionary = Move.move(field["units"],DRONE,Maps.at(state,PATROL)[step],1,field["terrain"])
    if movement["valid"]:
        state["d_step"] = step
        field["units"] = movement["units"]
    return not Field.unit(field,DRONE)["pos"] in Maps.at(state,CITY)

static func _sky_clear(state: Dictionary) -> bool:
    return Maps.present(state,[DRONE,SECOND]).all(func(id): return Field.unit(state["field"],id)["hp"] <= 0)

static func _second_drone(state: Dictionary) -> bool:
    var field: Dictionary = state["field"]
    if not Maps.reinforced(state) or Field.unit(field,SECOND)["hp"] <= 0:
        return true
    var step: int = mini(state["turn"],SECOND_PATROL.size()-1)
    var movement: Dictionary = Move.move(field["units"],SECOND,Maps.at(state,SECOND_PATROL)[step],1,field["terrain"])
    if movement["valid"]:
        field["units"] = movement["units"]
    return not Field.unit(field,SECOND)["pos"] in Maps.at(state,CITY)

static func _round(state: Dictionary) -> void:
    var field: Dictionary = state["field"]
    Field.occupy(field,state["ownership"],0)
    field["units"] = Turns.begin_turn(field["units"],1)
    if not _drone(state) or not _second_drone(state):
        state["status"] = "lost"
        state["failure"] = "city"
        return
    for enemy in ["N","S","P"]:
        var goal: Vector2i = Maps.at(state,NORTH) if enemy == "N" else Maps.at(state,SOUTH)
        Field.approach(field,enemy,1,goal)
        for target in Field.targets(field,enemy,ALLIES):
            if _fire(state,enemy,target,1):
                break
    Field.occupy(field,state["ownership"],1)
    field["units"] = Turns.begin_turn(field["units"],0)
    if state["ownership"].values().count(0) == 2 and _sky_clear(state):
        state["status"] = "won"
        state["events_seen"].append("win")
    elif state["turn"] == Level.limit(state,LIMIT,CHAPTER):
        state["status"] = "lost"
        state["failure"] = "deadline"
    else:
        state["turn"] += 1

static func act(state: Dictionary, order: String) -> Dictionary:
    var denied := {"valid":false,"state":state}
    if state.get("status") != "active":
        return denied
    var parts := order.split(":")
    var next: Dictionary = state.duplicate(true)
    if order == "end":
        _round(next)
    elif parts.size() == 4 and parts[0] == "move" and parts[1] in ALLIES:
        if not _move(next,order,parts):
            return denied
    elif parts.size() == 3 and parts[0] == "attack" and parts[1] in ALLIES and parts[2] in TARGETS:
        if not _fire(next,parts[1],parts[2],0):
            return denied
    else:
        return denied
    if next["status"] == "active" and ["G1","G2"].all(func(id): return Field.unit(next["field"],id)["hp"] <= 0):
        next["status"] = "lost"
        next["failure"] = "infantry"
    next["history"].append(order)
    return {"valid":true,"state":next}

static func coverage(state: Dictionary, id: String, pending: Vector2i) -> Dictionary:
    if id != AIR_DEFENSE:
        return {}
    var actor: Dictionary = Field.unit(state["field"],id)
    if not Turns.can_act(actor,0) or not Logistics.can_fire(actor):
        return {}
    var origin: Vector2i = pending if reachable(state,id).has(pending) else actor["pos"]
    var result := {}
    var map: Array = state["field"]["terrain"]
    for y in range(map.size()):
        for x in range(map[y].size()):
            var cell := Vector2i(x,y)
            var range_to_cell: int = Field.distance(origin,cell)
            if range_to_cell >= actor["attack_min_range"] and range_to_cell <= actor["attack_range"] and not Boundary.crosses(Maps.at(state,CITY),origin,cell):
                result[cell] = true
    return result

static func progress_text(state: Dictionary) -> String:
    if Maps.reinforced(state):
        return "Ronda %d/%d · Puestos %d/2 · Drones %d/2" % [state["turn"],Level.limit(state,LIMIT,CHAPTER),state["ownership"].values().count(0),
            [DRONE,SECOND].filter(func(id): return Field.unit(state["field"],id)["hp"] <= 0).size()]
    return "Ronda %d/%d · Puestos %d/2" % [state["turn"],Level.limit(state,LIMIT,CHAPTER),state["ownership"].values().count(0)]

static func completed(state: Dictionary) -> bool:
    return state.get("status") == "won" and not encode(state).is_empty()

static func narrative_record(state: Dictionary) -> Dictionary:
    if not completed(state):
        return {}
    var flags := ["c18_ciudad_neutral_preservada"]
    if not state["entered_city"]:
        flags.append("c18_perimetro_respetado")
    return {"flags":flags,"decision":{"entered_city":state["entered_city"]}}

static func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act)

static func decode(wire: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,wire,start,act)
