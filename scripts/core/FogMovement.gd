extends RefCounted
class_name TarvokaFogMovement

# F1 Â· Movement under fog of war.
#
# Two separate computations, never mixed:
#   1. public_moves(): the destinations a player may ORDER. Built only from
#      public knowledge of the acting faction: its own units, enemies inside
#      current sight, real terrain of explored cells and an optimistic,
#      terrain-independent estimate for unexplored cells. It never reads
#      hidden units or unexplored terrain, so two boards that differ only in
#      hidden information produce identical previews.
#   2. resolve(): the authoritative result, computed once with the real
#      board through MoveActions (same costs, fuel, domains and collisions
#      as without fog). A route through fog resolves along its public
#      plan, not a detour based on hidden information.
#
# When the real board cannot honour a publicly legal order (hidden occupant
# on the route or destination, unexplored terrain more expensive than the
# estimate), CONTACT_POLICY decides. This is the only place where that rule
# lives. It is PROVISIONAL pending design approval (see docs/F1_F2_NIEBLA.md):
#   "halt_on_route"  the unit advances along its planned public route and
#                    stops on the last cell it can legally reach before the
#                    obstruction, paying the real cost. Stays put (and spends
#                    its relocation) if no cell is reachable.
#   "hold_position"  the unit stays on its tile and spends its relocation.
# Both spend the move so a hidden tile can never be probed for free, both
# leave attacks subject to visibility, and neither stacks or passes through
# incompatible occupants.

const Rules = preload("res://scripts/core/Rules.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const MoveActions = preload("res://scripts/core/MoveActions.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")

const POLICY_HALT := "halt_on_route"
const POLICY_HOLD := "hold_position"
const CONTACT_POLICY := POLICY_HALT
static var TERRAIN_KINDS := ["plain", "road", "forest", "mountain", "water"]

# Terrain kind used for every unexplored cell: the cheapest legal entry for
# this mover. Depends only on public unit properties and public weather, so
# it cannot leak the real hidden tile. Returns "" if the domain cannot move.
static func unknown_kind(domain: String, motorized: bool, weather: String, traction: String) -> String:
    var best := ""
    var best_cost := -1
    for kind in TERRAIN_KINDS:
        var cost: int = Rules.entry_cost_half(kind, domain, motorized and domain == Domains.GROUND, weather, traction)
        if cost < 0:
            continue
        if best_cost < 0 or cost < best_cost:
            best = kind
            best_cost = cost
    return best

# Terrain known to `faction`: real tiles where explored, estimate elsewhere.
static func public_terrain(terrain: Array, explored: Dictionary, placeholder: String) -> Array:
    var dims: Vector2i = Rules.map_size(terrain)
    var known: Array = []
    for y in range(dims.y):
        var row: Array = []
        row.resize(dims.x)
        for x in range(dims.x):
            row[x] = terrain[y][x] if explored.has(Vector2i(x, y)) else placeholder
        known.append(row)
    return known

# Public order field. `visible`/`explored` must come from the same state.
# Optional `parents` receives the planned public route links.
static func public_moves(state: Dictionary, unit: Dictionary, faction: int, visible: Dictionary, explored: Dictionary, parents: Variant = null) -> Dictionary:
    if parents is Dictionary:
        parents.clear()
    var terrain: Array = state["terrain"]
    var weather: String = Weather.from_state(state)
    var domain: String = Domains.domain(unit)
    var motorized: bool = Logistics.road_fast(unit)
    var traction: String = Weather.traction(unit)
    var placeholder := unknown_kind(domain, motorized, weather, traction)
    if placeholder.is_empty():
        return {}
    var known := public_terrain(terrain, explored, placeholder)
    var blockers: Array[Vector2i] = []
    var transit_only: Array[Vector2i] = []
    var layer: String = Domains.layer(unit)
    for other in state["units"]:
        if int(other.get("hp", 0)) <= 0 or str(other.get("id", "")) == str(unit["id"]) or Domains.layer(other) != layer:
            continue
        if int(other.get("faction", -1)) == faction:
            transit_only.append(other["pos"])
        elif visible.has(other["pos"]) and not Visibility.submerged(state,faction,other):
            blockers.append(other["pos"])
    var route_links: Variant = parents
    if domain==Domains.GROUND and not route_links is Dictionary:
        route_links = {}
    var moves: Dictionary = Rules.reachable(unit["pos"], Logistics.movement_budget(unit), known, blockers, domain, motorized, transit_only, weather, traction, route_links)
    moves.erase(unit["pos"])
    if domain == Domains.GROUND:
        _coastal_intents(moves,route_links,unit["pos"],known,explored,blockers)
    return moves

# A tap just into publicly charted water is a directional order, not a
# promise to occupy a sea tile. Expose it only if the approach is legal and
# straight; never inspect a hidden coast while constructing previews.
static func _coastal_intents(moves: Dictionary, parents: Variant, origin: Vector2i,
        known: Array, explored: Dictionary, blockers: Array[Vector2i]) -> void:
    for delta: Vector2i in Rules.DIRECTIONS:
        var previous: Vector2i = origin
        var next: Vector2i = origin+delta
        while Rules.inside(next,known):
            if next in blockers:
                break
            if known[next.y][next.x]=="water":
                if not explored.has(next) or not moves.has(previous):
                    break
                if parents is Dictionary:
                    # Normal path entries are not replaced. Only include
                    # coast directions the normal field already approaches
                    # along this same ray.
                    var planned := route(parents,origin,previous)
                    if planned.size()!=absi(previous.x-origin.x)+absi(previous.y-origin.y)+1:
                        break
                    parents[next] = previous
                moves[next] = moves[previous]
                break
            if not moves.has(next):
                break
            previous=next
            next+=delta


# Destinations whose planned public route touches a non-visible cell: the
# outcome may be interrupted by information the player does not have.
static func uncertain_cells(moves: Dictionary, parents: Dictionary, origin: Vector2i, visible: Dictionary) -> Dictionary:
    var result: Dictionary = {}
    for cell in moves:
        var cursor: Vector2i = cell
        var steps := 0
        while cursor != origin and steps <= parents.size():
            if not visible.has(cursor):
                result[cell] = true
                break
            if not parents.has(cursor):
                break
            cursor = parents[cursor]
            steps += 1
    return result

static func route(parents: Dictionary, origin: Vector2i, destination: Vector2i) -> Array[Vector2i]:
    var path: Array[Vector2i] = [destination]
    while path.back() != origin:
        if not parents.has(path.back()) or path.size() > parents.size() + 1:
            return []
        path.append(parents[path.back()])
    path.reverse()
    return path

# Authoritative resolution of a move order on a fog-enabled board.
# Returns the MoveActions schema plus "interrupted"/"requested" when the
# contact policy changed the outcome. Never mutates the input.
static func resolve(state: Dictionary, unit_id: String, destination: Vector2i, visible: Dictionary, explored: Dictionary) -> Dictionary:
    var units: Array = state["units"]
    var faction: int = int(state["faction"])
    var weather: String = Weather.from_state(state)
    var mover: Dictionary = {}
    for unit in units:
        if unit is Dictionary and str(unit.get("id", "")) == unit_id:
            mover = unit
            break
    if mover.is_empty() or int(mover.get("faction", -1)) != faction or not Turns.can_move(mover, faction):
        return {"valid": false, "units": units.duplicate(true)}
    var parents: Dictionary = {}
    var public_field := public_moves(state, mover, faction, visible, explored, parents)
    if not public_field.has(destination):
        # Publicly illegal: rejecting reveals nothing the player lacks.
        return {"valid": false, "units": units.duplicate(true)}
    var origin: Vector2i = mover["pos"]
    var planned := route(parents,origin,destination)
    var uncertain: bool = false
    for cell in planned:
        if cell!=origin and not visible.has(cell):
            uncertain = true
            break
    # A route entirely in sight already reflects real terrain and costs.
    # Unknown routes instead spend the movement of the chosen route, not
    # a second pathfinder's detour using undisclosed terrain. Also handle
    # a charted coastal approach, which cannot land on its final sea tile.
    if not uncertain:
        var real: Dictionary = MoveActions.move(units,unit_id,destination,faction,state["terrain"],weather)
        if real.get("valid",false):
            return real
    var outcome: Dictionary = {}
    if CONTACT_POLICY == POLICY_HALT and planned.size()>1:
        outcome = MoveActions.move(units,unit_id,destination,faction,state["terrain"],weather,planned)
    if outcome.get("valid",false) and not outcome.get("interrupted",false):
        outcome.erase("interrupted")
        return outcome
    if not outcome.get("valid",false):
        outcome = _hold(units,unit_id)
        if outcome.is_empty():
            return {"valid": false, "units": units.duplicate(true)}
    outcome["interrupted"] = true
    outcome["requested"] = destination
    return outcome

# Spend the relocation without moving or burning fuel.
static func _hold(units: Array, unit_id: String) -> Dictionary:
    var result: Array = units.duplicate(true)
    for unit in result:
        if unit is Dictionary and str(unit.get("id", "")) == unit_id:
            unit["moved"] = true
            return {"valid": true, "units": result, "cost": 0}
    return {}
