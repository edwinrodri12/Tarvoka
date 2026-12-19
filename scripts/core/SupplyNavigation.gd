extends RefCounted
class_name TarvokaSupplyNavigation

const Rules = preload("res://scripts/core/Rules.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Weather = preload("res://scripts/core/Weather.gd")

# Conservative route-to-base planner. Uses observed terrain, own installations
# and visible/known cells only. It never reads hidden enemy units or map tiles.
# No teleportation: the resulting destination is always one legal move away.
# Y-first, then faction-relative X: identical priorities on mirrored maps.
static func _prefer_route_tie(cell: Vector2i, current: Vector2i, side: int) -> bool:
    if current.x < 0:
        return true
    if cell.y != current.y:
        return cell.y < current.y
    return cell.x < current.x if side == 0 else cell.x > current.x

static func _prefer_delivery_tie(cell: Vector2i, staging: Vector2i, recipient: Vector2i, previous: Vector2i, previous_staging: Vector2i, previous_recipient: Vector2i, recipient_domain: String, previous_domain: String, side: int) -> bool:
    if cell != previous:
        return _prefer_route_tie(cell,previous,side)
    if staging != previous_staging:
        return _prefer_route_tie(staging,previous_staging,side)
    if recipient != previous_recipient:
        return _prefer_route_tie(recipient,previous_recipient,side)
    # A landing-capable aircraft may share the surface recipient cell.
    # Only for identical geometry and cost, prefer the surface recipient.
    return recipient_domain == Domains.GROUND and previous_domain == Domains.AIR

static func plan(state: Dictionary, observed: Dictionary, unit: Dictionary) -> Dictionary:
    var none := {"valid":false}
    var faction: int = int(state.get("faction", -1))
    if faction not in [0,1] or not observed.get("economy") is Dictionary:
        return none
    if not bool(observed["economy"].get("modern", false)):
        return none
    if not unit.has("ammo") or not Turns.can_move(unit, faction):
        return none
    var role: String = str(unit.get("role", ""))
    if Logistics.fuel_capacity(role) > 0 and not unit.has("fuel"):
        return none
    if role in ["fpv", "loitering", "usv"]:
        return none # These are expendable missiles, not returnable aircraft.
    var domain: String = Domains.domain(unit)
    var fuel_cap: int = Logistics.fuel_capacity(role)
    var current_fuel: int = int(unit.get("fuel", 0))
    var ammo_cap: int = Logistics.ammo_capacity(role)
    var ammo_low: bool = ammo_cap > 0 and int(unit["ammo"]) <= 1
    var fuel_low: bool = fuel_cap > 0 and current_fuel <= maxi(4, int(fuel_cap / 3))
    var cargo_low: bool = role == "logistics" and (int(unit.get("supply_ammo", Logistics.TRUCK_AMMO_CAP)) <= 3 or int(unit.get("supply_fuel", Logistics.TRUCK_FUEL_CAP)) <= 5)
    if not ammo_low and not fuel_low and not cargo_low:
        return none
    if int(observed["economy"]["credits"][faction]) < Logistics.MIN_SERVICE_PRICE:
        return none # Bases do not dispense free supplies.
    var origin: Vector2i = unit["pos"]
    var fog: bool = Visibility.enabled(state)
    var sight: Dictionary = Visibility.sight_snapshot(state,faction) if fog else {"visible":{},"explored":{}}
    var known: Dictionary = sight["explored"]
    var visible: Dictionary = sight["visible"]
    var blocked: Array[Vector2i] = []
    var transit_only: Array[Vector2i] = []
    var other_observer := false
    for other in observed["units"]:
        if not other is Dictionary or int(other.get("hp",0)) <= 0:
            continue
        if str(other.get("id","")) == str(unit.get("id","")):
            continue
        if int(other.get("faction",-1)) == faction:
            other_observer = true
        if Domains.layer(other) == Domains.layer(unit):
            if int(other.get("faction",-1)) == faction:
                transit_only.append(other["pos"])
            else:
                blocked.append(other["pos"])
    # A friendly recon camp is also a possible independent sight source.
    # Do not assume future visibility assistance when the craft is alone.
    for camp in observed.get("camps",[]):
        if camp is Dictionary and camp.get("kind") == "reconocimiento" and int(camp.get("owner",-1)) == faction and int(camp.get("hp",0)) > 0:
            other_observer = true
            break
    var isolated_fog: bool = fog and not other_observer
    var own_sight: int = clampi(int(unit.get("vision",Visibility.DEFAULT_VISION)),1,Visibility.MAX_VISION)
    var move_budget: int = Logistics.movement_budget(unit)
    if move_budget <= 0:
        return none
    var destinations: Dictionary = Rules.reachable(origin, move_budget, observed["terrain"], blocked, domain, Logistics.road_fast(unit), transit_only, Weather.from_state(observed), Weather.traction(unit))
    var best := none
    var best_distance := 1000000
    var best_target := Vector2i(-1,-1)
    for site in observed["economy"]["sites"]:
        if not site is Dictionary or int(site.get("owner", -1)) != faction:
            continue
        if not _compatible(domain, str(site.get("kind", ""))):
            continue
        var target: Vector2i = site["pos"]
        if target == origin or target in blocked or target in transit_only:
            continue
        var dist: Dictionary = _distance_to_target(observed["terrain"], target, blocked, domain, known, fog, Weather.from_state(observed), Weather.traction(unit), Logistics.road_fast(unit))
        if not dist.has(origin):
            continue
        var total: int = int(dist[origin])
        # Lower bound: the route must fit even before accounting for
        # upkeep. Reserve actual intermediate-turn costs per candidate.
        if fuel_cap > 0 and total > current_fuel:
            continue
        if total > best_distance:
            continue
        var candidate := Vector2i(-1,-1)
        var remainder := 1000000
        for cell in destinations:
            if cell == origin or not dist.has(cell):
                continue
            if fog and not visible.has(cell):
                continue
            var left: int = int(dist[cell])
            var spent: int = int(destinations[cell])
            # At the destination service site there is no upkeep. Each
            # remaining travel turn requires one intermediate end-turn
            # charge, including the end of THIS candidate leg. A fog-
            # limited first leg may be shorter than the nominal allowance.
            var reserve: int = 0
            if domain in [Domains.AIR, Domains.NAVAL] and left > 0:
                var future_turns: int = ceili(float(left) / maxf(1.0,float(unit.get("move_points",1))))
                if isolated_fog:
                    # Sight constrains endpoint displacement, not path cost:
                    # a winding channel can spend four movement points while
                    # remaining inside a radius-three diamond. Combine two
                    # lower bounds rather than treating path cost as distance.
                    # Since #1857 F2 the owned target site is itself a sight
                    # source, so the final leg may end on it from anywhere
                    # within one move; only the approach is sight-limited.
                    var displacement: int = absi(target.x-cell.x)+absi(target.y-cell.y)
                    var approach: int = maxi(0,displacement-maxi(1,int(unit.get("move_points",1))))
                    future_turns = maxi(future_turns,1+ceili(float(approach)/float(own_sight)))
                reserve = future_turns * (2 if role == "submarine" else 1)
            if left >= total or (fuel_cap > 0 and spent + left + reserve > current_fuel):
                continue
            if left < remainder or (left == remainder and _prefer_route_tie(cell,candidate,faction)):
                remainder = left
                candidate = cell
        if candidate.x >= 0 and (total < best_distance or _prefer_route_tie(target,best_target,faction)):
            best_target = target
            best = {"valid":true, "destination":candidate, "site":target, "total_cost":total, "remaining_cost":remainder}
            best_distance = total
    return best

# Dispatch a field truck to a needy allied ground or landing-capable air
# unit, rather than forcing it to travel to a distant installation.
# Both actions use real turns and finite cargo.
# The truck stops in a free adjacent tile and can then deliver prepaid cargo.
static func plan_truck_delivery(state: Dictionary, observed: Dictionary, truck: Dictionary) -> Dictionary:
    var none := {"valid":false}
    var side: int = int(state.get("faction", -1))
    if side not in [0,1] or not observed.get("economy") is Dictionary or not bool(observed["economy"].get("modern", false)):
        return none
    if str(truck.get("role","")) != "logistics" or not Turns.can_move(truck, side):
        return none
    # Match Logistics.quote and SupplyStrategy.assess: an equipped old
    # truck with no cargo fields has the historical default stock.
    # An unequipped or partially corrupted truck cannot deliver.
    if not truck.has("ammo") or not Logistics.valid_unit(truck) or bool(truck.get("supply_used",false)):
        return none
    var ammo_stock: int = int(truck.get("supply_ammo", Logistics.TRUCK_AMMO_CAP))
    var fuel_stock: int = int(truck.get("supply_fuel", Logistics.TRUCK_FUEL_CAP))
    if ammo_stock <= 0 and fuel_stock <= 0:
        return none
    var truck_fuel: int = int(truck.get("fuel", 0))
    var usable_fuel: int = truck_fuel - 2 # Do not strand a supply vehicle.
    if usable_fuel <= 0:
        return none
    var fog: bool = Visibility.enabled(state)
    var sight: Dictionary = Visibility.sight_snapshot(state,side) if fog else {"visible":{},"explored":{}}
    var known: Dictionary = sight["explored"]
    var visible: Dictionary = sight["visible"]
    var origin: Vector2i = truck["pos"]
    var blocked: Array[Vector2i] = []
    var transit_only: Array[Vector2i] = []
    for occupant in observed["units"]:
        if not occupant is Dictionary or int(occupant.get("hp",0)) <= 0 or str(occupant.get("id","")) == str(truck.get("id","")):
            continue
        if Domains.layer(occupant) == Domains.layer(truck):
            if int(occupant.get("faction",-1)) == side:
                transit_only.append(occupant["pos"])
            else:
                blocked.append(occupant["pos"])
    var reach: Dictionary = Rules.reachable(origin, mini(Logistics.movement_budget(truck), usable_fuel), observed["terrain"], blocked, Domains.GROUND, Logistics.road_fast(truck), transit_only, Weather.from_state(observed), Weather.traction(truck))
    var best := none
    var best_cost := 1000000
    var best_destination := Vector2i(-1,-1)
    var best_staging := Vector2i(-1,-1)
    var best_recipient := Vector2i(-1,-1)
    var best_recipient_domain := ""
    for recipient in observed["units"]:
        if not recipient is Dictionary or str(recipient.get("id","")) == str(truck.get("id","")) or int(recipient.get("hp",0)) <= 0:
            continue
        if int(recipient.get("faction",-1)) != side or bool(recipient.get("acted",true)):
            continue
        if Domains.domain(recipient) != Domains.GROUND and not (Domains.domain(recipient) == Domains.AIR and Logistics.field_air_service_allowed(observed, recipient)):
            continue
        if not recipient.has("ammo") or str(recipient.get("role","")) == "logistics":
            continue
        var role: String = str(recipient.get("role",""))
        var needs_ammo: bool = ammo_stock > 0 and Logistics.ammo_capacity(role) > 0 and int(recipient["ammo"]) <= 1
        var needs_fuel: bool = fuel_stock > 0 and Logistics.fuel_capacity(role) > 0 and int(recipient["fuel"]) <= 2
        if not needs_ammo and not needs_fuel:
            continue
        var needy: Vector2i = recipient["pos"]
        if absi(needy.x-origin.x) + absi(needy.y-origin.y) <= 1:
            continue # Let the regular direct resupply action handle adjacent allies.
        # Ground and landing-capable air units occupy different layers.
        # If every adjacent staging option fails, the truck may legally
        # stop underneath the aircraft, including after friendly transit.
        # Preserve the existing adjacent preference when it is feasible.
        var approaches: Array[Vector2i] = []
        approaches.assign(Rules.DIRECTIONS)
        if Domains.domain(recipient) == Domains.AIR:
            approaches.append(Vector2i.ZERO)
        var adjacent_plan_found := false
        for direction in approaches:
            if direction == Vector2i.ZERO and adjacent_plan_found:
                continue
            var staging: Vector2i = needy + direction
            if not Rules.inside(staging,state["terrain"]) or staging in blocked or staging in transit_only or staging == origin:
                continue
            if fog and not known.has(staging):
                continue
            var distances: Dictionary = _distance_to_target(observed["terrain"], staging, blocked, Domains.GROUND, known, fog, Weather.from_state(observed), Weather.traction(truck), Logistics.road_fast(truck))
            if not distances.has(origin):
                continue
            var whole: int = int(distances[origin])
            if whole > usable_fuel:
                continue
            # A more expensive adjacent route can still be feasible. Do not
            # let a different recipient's current best cost unlock the shared
            # cell fallback; that would make the result depend on roster order.
            if whole > best_cost and (direction == Vector2i.ZERO or adjacent_plan_found or Domains.domain(recipient) != Domains.AIR):
                continue
            var next_cell := Vector2i(-1,-1)
            var remaining := 1000000
            for cell in reach:
                if cell == origin or not distances.has(cell) or (fog and not visible.has(cell)):
                    continue
                var left: int = int(distances[cell])
                var spent: int = int(reach[cell])
                if left >= whole or spent + left > usable_fuel:
                    continue
                if left < remaining or (left == remaining and _prefer_route_tie(cell,next_cell,side)):
                    remaining = left
                    next_cell = cell
            if next_cell.x >= 0 and direction != Vector2i.ZERO:
                adjacent_plan_found = true
            if next_cell.x >= 0 and whole <= best_cost and (whole < best_cost or _prefer_delivery_tie(next_cell,staging,needy,best_destination,best_staging,best_recipient,Domains.domain(recipient),best_recipient_domain,side)):
                best_cost = whole
                best_destination = next_cell
                best_staging = staging
                best_recipient = needy
                best_recipient_domain = Domains.domain(recipient)
                best = {"valid":true, "destination":next_cell, "recipient_id":str(recipient["id"]), "total_cost":whole, "remaining_cost":remaining}
    return best

static func _compatible(domain: String, kind: String) -> bool:
    if domain == Domains.GROUND:
        return kind in ["factory", "armor_plant", "artillery_depot"]
    if domain == Domains.AIR:
        return kind in ["airbase", "drone_center"]
    return domain == Domains.NAVAL and kind == "shipyard"

static func _distance_to_target(terrain: Array, target: Vector2i, blocked: Array[Vector2i], domain: String, known: Dictionary, fog: bool, weather: String = "clear", traction: String = "foot", motorized: bool = false) -> Dictionary:
    var distances := {}
    var dims: Vector2i = Rules.map_size(terrain)
    if target.x < 0 or target.y < 0 or target.x >= dims.x or target.y >= dims.y:
        return distances
    var blockers: Dictionary = {}
    for cell in blocked:
        blockers[cell] = true
    if blockers.has(target) or (fog and not known.has(target)):
        return distances
    # Five terrain kinds, same unit and weather throughout this search.
    # Cache the rule results locally; never reuse across observations.
    var entry_costs: Dictionary = {}
    for kind in Rules.TERRAIN_COST:
        entry_costs[kind] = Rules.entry_cost_half(kind,domain,motorized,weather,traction)
    distances[target] = 0
    var frontier: Array[Vector2i] = [target]
    var cursor := 0
    while cursor < frontier.size():
        var cell: Vector2i = frontier[cursor]
        cursor += 1
        # Reverse graph: moving from a neighbor into cell costs cell's terrain.
        var entry: int = int(entry_costs.get(str(terrain[cell.y][cell.x]),-1))
        if entry < 0:
            continue
        for direction in Rules.DIRECTIONS:
            var previous: Vector2i = cell + direction
            if previous.x < 0 or previous.y < 0 or previous.x >= dims.x or previous.y >= dims.y or blockers.has(previous) or (fog and not known.has(previous)):
                continue
            if int(entry_costs.get(str(terrain[previous.y][previous.x]),-1)) < 0:
                continue
            var distance: int = int(distances[cell]) + entry
            if distances.has(previous) and int(distances[previous]) <= distance:
                continue
            distances[previous] = distance
            frontier.append(previous)
    # Costs were accumulated at half-point precision (including icy roads).
    for cell in distances:
        distances[cell] = ceili(float(distances[cell]) / 2.0)
    return distances
