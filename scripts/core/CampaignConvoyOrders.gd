extends RefCounted
class_name TarvokaCampaignConvoyOrders

const M = preload("res://scripts/core/CampaignConvoyMission.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Combat = preload("res://scripts/core/BattleActions.gd")

# UI-facing orders use the scenario's public projection. Every unknown or
# neutral contact occupies its actual known cell but can never be attacked.
static func _own(view: Dictionary,id: String) -> Dictionary:
    for unit in view["field"]["units"]:
        if unit["id"] == id and unit["faction"] == 0:
            return unit
    return {}

static func movement(state: Dictionary,id: String) -> Dictionary:
    var view: Dictionary = M.observed(state)
    if view.is_empty() or view["status"] != "active":
        return {}
    var unit: Dictionary = _own(view,id)
    if unit.is_empty() or not Turns.can_move(unit,0):
        return {}
    var terrain: Array = view["field"]["terrain"].duplicate(true)
    var blocked: Array[Vector2i] = []
    var transit: Array[Vector2i] = []
    for cell in view["obstructions"]:
        terrain[cell.y][cell.x] = "water"
    var convoy_pos: Vector2i = view["convoy"]["pos"]
    terrain[convoy_pos.y][convoy_pos.x] = "water"
    for contact in view["contacts"]:
        if contact["kind"] == "unknown":
            blocked.append(contact["pos"])
    for other in view["field"]["units"]:
        if other["id"] == id or other["hp"] <= 0:
            continue
        if other["faction"] == 0:
            transit.append(other["pos"])
        else:
            blocked.append(other["pos"])
    var route: Dictionary = Rules.reachable(unit["pos"],Logistics.movement_budget(unit),terrain,
        blocked,Domains.domain(unit),Logistics.road_fast(unit),transit,"clear",Weather.traction(unit))
    route.erase(unit["pos"])
    return route

static func inspections(state: Dictionary,id: String) -> Array:
    var result: Array = []
    for site in ["truck","last_signal","record","neutral"]:
        if M.inspect(state,id,site)["valid"]:
            result.append(site)
    return result

static func escort_moves(state: Dictionary,id: String) -> Dictionary:
    return M.escort_quote(state,id)

static func attack_preview(state: Dictionary,id: String) -> Dictionary:
    var view: Dictionary = M.observed(state)
    if view.is_empty() or view["status"] != "active":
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
    # The reaction is an upper bound, not a disclosure of enemy supply.
    return {"target":M.HOSTILE,"damage":exchange["damage"],"max_counter":exchange["counter_damage"]}
