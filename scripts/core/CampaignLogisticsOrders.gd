extends RefCounted
class_name TarvokaCampaignLogisticsOrders

const M = preload("res://scripts/core/CampaignLogisticsMission.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Combat = preload("res://scripts/core/BattleActions.gd")

static func _own(view: Dictionary,id: String) -> Dictionary:
    for unit in view["field"]["units"]:
        if unit["id"] == id and unit["faction"] == 0:
            return unit
    return {}

static func movement(state: Dictionary,id: String) -> Dictionary:
    var view: Dictionary = M.observed(state)
    if view.is_empty() or view["status"] != "active" or (id != M.TRUCK and not id in M.GUARDS):
        return {}
    var unit: Dictionary = _own(view,id)
    if unit.is_empty() or not Turns.can_move(unit,0):
        return {}
    var blocked: Array[Vector2i] = []
    var transit: Array[Vector2i] = []
    for other in view["field"]["units"]:
        if other["id"] == id or other["hp"] <= 0:
            continue
        if other["faction"] == 0:
            transit.append(other["pos"])
        else:
            blocked.append(other["pos"])
    var route: Dictionary = Rules.reachable(unit["pos"],Logistics.movement_budget(unit),view["field"]["terrain"],
        blocked,Domains.domain(unit),Logistics.road_fast(unit),transit,"clear",Weather.traction(unit))
    route.erase(unit["pos"])
    return route

# The preview is derived from the real finite transfer, not a separate
# inventory estimate. Warn before optional escort rearming uses reserves.
static func supplies(state: Dictionary) -> Dictionary:
    if not M.valid(state) or state["status"] != "active":
        return {}
    var result := {}
    for id in M.RECIPIENTS+M.GUARDS:
        var quote: Dictionary = M.supply_quote(state,id)
        if not quote.is_empty():
            var truck: Dictionary = M._unit(state,M.TRUCK)
            var required: Dictionary = M._remaining(state)
            var spare: int = truck["supply_ammo"]-required["ammo"]
            result[id] = {"ammo":quote["ammo"],"fuel":quote["fuel"],"cost":quote["cost"],
                "risks_delivery":id in M.GUARDS and quote["ammo"] > spare}
    return result

static func decisions(state: Dictionary) -> Array:
    var choices: Array = []
    for choice in ["copied","priority"]:
        if M.decide(state,choice)["valid"]:
            choices.append(choice)
    return choices

static func attack_preview(state: Dictionary,id: String) -> Dictionary:
    var view: Dictionary = M.observed(state)
    if view.is_empty() or view["status"] != "active" or not id in M.GUARDS:
        return {}
    var attacker: Dictionary = _own(view,id)
    if attacker.is_empty() or not Turns.can_act(attacker,0) or not Logistics.can_fire(attacker):
        return {}
    var target: Dictionary = {}
    for unit in view["field"]["units"]:
        if unit["id"] == M.HOSTILE and unit["hp"] > 0:
            target = unit
            break
    if target.is_empty():
        return {}
    var exchange: Dictionary = Combat.public_preview_exchange(attacker,target,view["field"]["terrain"],{},view["field"]["units"])
    if not exchange["valid"]:
        return {}
    return {"target":M.HOSTILE,"damage":exchange["damage"],"max_counter":exchange["counter_damage"]}

static func fuel_advice(state: Dictionary,destination: Vector2i) -> Dictionary:
    var view: Dictionary = M.observed(state)
    if view.is_empty() or view["status"] != "active":
        return {}
    var routes: Dictionary = movement(state,M.TRUCK)
    if not routes.has(destination):
        return {}
    var truck: Dictionary = _own(view,M.TRUCK)
    var blocked: Array[Vector2i] = []
    var threat: bool = false
    for enemy in view["field"]["units"]:
        if enemy["faction"] == 1 and enemy["hp"] > 0:
            blocked.append(enemy["pos"])
            var distance: int = absi(enemy["pos"].x-destination.x)+absi(enemy["pos"].y-destination.y)
            threat = distance >= enemy["attack_min_range"] and distance <= enemy["attack_range"]
    var return_routes: Dictionary = Rules.reachable(destination,Logistics.fuel_capacity("logistics"),view["field"]["terrain"],
        blocked,"ground",true,[],"clear",Weather.traction(truck))
    var lower_bound: int = int(return_routes.get(M.BASE,-1))
    var fuel_after: int = truck["fuel"]-routes[destination]
    return {"cost":routes[destination],"fuel_after":fuel_after,"return_min":lower_bound,
        "below_return_min":lower_bound < 0 or fuel_after < lower_bound,"in_hostile_range":threat}
