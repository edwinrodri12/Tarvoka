extends RefCounted
class_name TarvokaCampaignEvacuationOrders

const M = preload("res://scripts/core/CampaignEvacuationMission.gd")
const Civil = preload("res://scripts/core/CampaignCivilianEscort.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Weather = preload("res://scripts/core/Weather.gd")

# The UI receives this detached, public route projection; it never draws
# a civilian marker as an army unit or makes a military attack available.
static func movement(state: Dictionary,id: String) -> Dictionary:
    var view: Dictionary = M.observed(state)
    if view.is_empty() or view["status"] != "active":
        return {}
    var unit: Dictionary = {}
    for candidate in view["field"]["units"]:
        if candidate["id"] == id and candidate["faction"] == 0:
            unit = candidate
            break
    if unit.is_empty() or not Turns.can_move(unit,0):
        return {}
    var terrain: Array = view["field"]["terrain"].duplicate(true)
    for cell in view["obstructions"]:
        terrain[cell.y][cell.x] = "water"
    for group in view["groups"]:
        if not group["arrived"]:
            var cell: Vector2i = group["pos"]
            terrain[cell.y][cell.x] = "water"
    var transit: Array[Vector2i] = []
    var blocked: Array[Vector2i] = []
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

static func capture_choices(state: Dictionary,id: String) -> Array:
    var choices: Array = []
    for site in ["north","south"]:
        if M.capture(state,id,site)["valid"]:
            choices.append(site)
    return choices

static func route_choices(state: Dictionary) -> Array:
    var choices: Array = []
    for route in ["road","forest"]:
        if M.choose_route(state,route)["valid"]:
            choices.append(route)
    return choices

static func escort_moves(state: Dictionary,group: String,id: String) -> Dictionary:
    return M.escort_quote(state,group,id)

static func escort_groups(state: Dictionary,id: String) -> Array:
    var groups: Array = []
    for group in Civil.IDS:
        if not escort_moves(state,group,id).is_empty():
            groups.append(group)
    return groups
