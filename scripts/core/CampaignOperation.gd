extends RefCounted

# An operation owns its scenario definition. All mutable play data belongs
# to the checkpoint so simultaneous previews and replays never share a turn.
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Checkpoint = preload("res://scripts/core/CampaignReplayCheckpoint.gd")
const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Level = preload("res://scripts/core/CampaignLevel.gd")

var CHAPTER: String
var spec: Dictionary

func _init(number: int, definition: Dictionary) -> void:
    CHAPTER = "C%02d" % number
    spec = definition

func start(edition: int = Maps.edition) -> Dictionary:
    return Maps.expand(CHAPTER,_opening(),edition)

func _opening() -> Dictionary:
    var tiles := {".":"plain","f":"forest","=":"road","^":"mountain","~":"water"}
    var terrain: Array = []
    for line in spec["map"]:
        var row: Array = []
        for tile in line:
            row.append(tiles[tile])
        terrain.append(row)
    var units: Array = []
    for id in spec["units"]:
        var profile: Array = spec["units"][id]
        var actor := Roles.make_unit(id,int(id in spec["opponents"]),Vector2i(profile[1],profile[2]),profile[0])
        Logistics.equip(actor)
        if profile.size() > 3:
            actor.merge(profile[3],true)
        units.append(actor)
    var field := {"units":Turns.begin_turn(units,0),"terrain":terrain,"faction":0,"winner":-1,
        "economy":{"modern":true,"credits":[0,0],"sites":[]},"fog_enabled":spec.get("fog",false)}
    if field["fog_enabled"]:
        field = Visibility.update_exploration_owned(field)
    return {"field":field,"turn":1,"status":"active","failure":"","history":[],"events_seen":[],
        "done":[],"decision":"","context":"","counters":{}}

func begin(records: Dictionary) -> Dictionary:
    var state := start()
    if spec.has("context"):
        var initial: String = spec["context"].call(records)
        state = act(state,initial)["state"]
    return state

func observed(state: Dictionary) -> Dictionary:
    var field: Dictionary = state["field"]
    if not field["fog_enabled"]:
        return state
    var sight := Visibility.sight_snapshot(field,0)
    return {"field":Visibility.observed_state(field,0),"visible":sight["visible"],"explored":sight["explored"]}

func choice_pending(state: Dictionary) -> bool:
    return not spec.get("choices",{}).is_empty() and state["decision"].is_empty() and _met(state,spec.get("choose_after",[]))

func _met(state: Dictionary, tasks: Array) -> bool:
    for id in tasks:
        if not id in state["done"]:
            return false
    return true

# Reinforcements take part only in the editions that have them (CampaignMaps),
# and so do the tasks that are done by them or "with" them.
func _here(state: Dictionary, task: String) -> bool:
    var item: Dictionary = spec["tasks"][task]
    return Maps.present(state,[item.get("with",item["actor"])]).size() == 1

func required(state: Dictionary) -> Array:
    return spec["required"].filter(func(task): return _here(state,task))

func _mine(state: Dictionary, id: String) -> bool:
    return (id in spec["units"] or id in Maps.REINFORCEMENT_IDS) and not id in spec["opponents"] and Maps.present(state,[id]).size() == 1

func unit(state: Dictionary, id: String) -> Dictionary:
    return Field.unit(state["field"],id)

# The definitions name places of the first edition; see CampaignMaps.
func present(state: Dictionary, id: String, cell: Vector2i, radius := 0) -> bool:
    var actor := unit(state,id)
    return actor.get("hp",0) > 0 and Field.distance(actor["pos"],Maps.at(state,cell)) <= radius

func reachable(state: Dictionary, id: String) -> Dictionary:
    if state.get("status") != "active" or choice_pending(state) or not _mine(state,id) or id in spec.get("stationary",[]):
        return {}
    var field: Dictionary = state["field"]
    var moves := Field.reachable(field,id,0,field["terrain"])
    if field["fog_enabled"]:
        var visible := Visibility.visible_cells(field,0)
        for cell in moves.keys():
            if not visible.has(cell):
                moves.erase(cell)
    return moves

func move_order(id: String, cell: Vector2i) -> String:
    return "move:%s:%d:%d" % [id,cell.x,cell.y]

func _move(state: Dictionary, order: String, parts: PackedStringArray) -> bool:
    var dst := Vector2i(parts[2].to_int(),parts[3].to_int())
    if order != move_order(parts[1],dst) or not reachable(state,parts[1]).has(dst):
        return false
    var field: Dictionary = state["field"]
    var step := Move.move(field["units"],parts[1],dst,0,field["terrain"])
    if not step["valid"]:
        return false
    field["units"] = step["units"]
    return true

func _available(state: Dictionary, task: String) -> bool:
    var item: Dictionary = spec["tasks"][task]
    if task in state["done"] or not _here(state,task) or not _met(state,item.get("after",[])):
        return false
    if item.has("opening") and state["context"] != item["opening"]:
        return false
    if item.has("route") and state["decision"] != item["route"]:
        return false
    if item.get("hidden",false) and not Visibility.explored_cells(state["field"],0).has(Maps.at(state,item["cell"])):
        return false
    return true

func markers(state: Dictionary) -> Dictionary:
    var shown := {}
    for task in spec["tasks"]:
        if _available(state,task):
            var item: Dictionary = spec["tasks"][task]
            shown[Maps.at(state,item["cell"])] = item["label"]
    return shown

func support(state: Dictionary, selected: String, cell: Vector2i) -> String:
    for task in spec["tasks"]:
        var item: Dictionary = spec["tasks"][task]
        if Maps.at(state,item["cell"]) == cell and item["actor"] == selected and _available(state,task):
            return "task:"+task
    return ""

func _perform(state: Dictionary, task: String) -> bool:
    if not task in spec["tasks"] or not _available(state,task):
        return false
    var item: Dictionary = spec["tasks"][task]
    var id: String = item["actor"]
    var actor := unit(state,id)
    if not Turns.can_act(actor,0) or not present(state,id,item["cell"],item.get("radius",0)):
        return false
    if item.has("condition") and not item["condition"].call(self,state):
        return false
    if item.has("effect") and not item["effect"].call(self,state):
        return false
    state["field"]["units"] = Turns.mark_acted(state["field"]["units"],id,0)["units"]
    state["done"].append(task)
    state["events_seen"].append(task)
    return true

func lose(state: Dictionary, reason: String) -> void:
    state["status"] = "lost"
    state["failure"] = reason

func _round(state: Dictionary) -> void:
    var field: Dictionary = Logistics.apply_turn_upkeep(state["field"])
    state["field"] = field
    field["units"] = Turns.begin_turn(field["units"],1)
    for id in Maps.present(state,spec["opponents"]):
        var plan: Dictionary = spec["opponents"][id]
        if state["turn"] < plan.get("from",1) or unit(state,id)["hp"] <= 0:
            continue
        if plan.has("halt") and plan["halt"].call(self,state):
            continue
        if plan.has("goal"):
            Field.approach(field,id,1,Maps.at(state,plan["goal"]))
        for target in Field.targets(field,id,plan["targets"]):
            if Visibility.is_unit_visible(field,1,target) and Field.fire(field,id,target,1):
                break
    field["units"] = Turns.begin_turn(field["units"],0)
    if spec.has("round"):
        spec["round"].call(self,state)
    if state["status"] == "active":
        if state["turn"] >= Level.limit(state,spec["limit"],CHAPTER):
            lose(state,"deadline")
        else:
            state["turn"] += 1

func _execute(state: Dictionary, order: String) -> bool:
    var parts := order.split(":")
    if spec.has("context") and state["context"].is_empty():
        if not order in spec["openings"]:
            return false
        state["context"] = order
        state["events_seen"].append(order)
        if spec.has("deploy"):
            spec["deploy"].call(self,state)
    elif choice_pending(state):
        if not order in spec["choices"]:
            return false
        state["decision"] = order
        state["events_seen"].append(order)
    elif order == "end":
        _round(state)
    elif parts.size() == 4 and parts[0] == "move":
        return _move(state,order,parts)
    elif parts.size() == 2 and parts[0] == "task":
        return _perform(state,parts[1])
    elif parts.size() == 3 and parts[0] == "attack" and _mine(state,parts[1]) and parts[2] in Maps.present(state,spec["opponents"]):
        if not Visibility.is_unit_visible(state["field"],0,parts[2]):
            return false
        if spec.has("restrict") and not spec["restrict"].call(self,state,parts[1],parts[2]):
            return false
        return Field.fire(state["field"],parts[1],parts[2],0)
    else:
        return false
    return true

func act(state: Dictionary, order: String) -> Dictionary:
    var denied := {"valid":false,"state":state}
    if state.get("status") != "active":
        return denied
    var next: Dictionary = state.duplicate(true)
    if not _execute(next,order):
        return denied
    if next["field"]["fog_enabled"]:
        next["field"] = Visibility.update_exploration_owned(next["field"])
    if next["status"] == "active":
        for id in spec["essential"]:
            if unit(next,id)["hp"] <= 0:
                lose(next,"team")
                break
    if next["status"] == "active" and not choice_pending(next) and _met(next,required(next)):
        if not spec.has("victory") or spec["victory"].call(self,next):
            next["status"] = "won"
    next["history"].append(order)
    return {"valid":true,"state":next}

func progress_text(state: Dictionary) -> String:
    var pending := PackedStringArray()
    for task in required(state):
        if not task in state["done"]:
            pending.append(spec["tasks"][task]["label"])
    var line := "Ronda %d/%d · %s" % [state["turn"],Level.limit(state,spec["limit"],CHAPTER),", ".join(pending)]
    if spec.has("progress"):
        line += "\n"+str(spec["progress"].call(self,state))
    return line

func completed(state: Dictionary) -> bool:
    return state.get("status") == "won" and not encode(state).is_empty()

func narrative_record(state: Dictionary) -> Dictionary:
    if not completed(state):
        return {}
    return {"flags":[CHAPTER.to_lower()+"_resuelto"],"decision":{"choice":state["decision"],
        "results":state["done"].duplicate(),"opening":state["context"]}}

func encode(state: Dictionary) -> String:
    return Checkpoint.encode(CHAPTER,state,start,act,spec.has("context"))

func decode(raw: String) -> Dictionary:
    return Checkpoint.decode(CHAPTER,raw,start,act,spec.has("context"))
