extends RefCounted
class_name TarvokaVisibility

const Rules = preload("res://scripts/core/Rules.gd")
const Camps = preload("res://scripts/core/CampTactics.gd")
const DEFAULT_VISION := 3
const MAX_VISION := 8

# Fog is opt-in; all legacy games remain completely visible.
static func enabled(state: Dictionary) -> bool:
    return state.get("fog_enabled", false) == true

# Sight first uses a Manhattan radius, then a deterministic grid ray.
# Mountains block sight *behind* them, but their own tile is visible.
# Forests affect movement, not occlusion yet; both factions use equal rules.
static func visible_cells(state: Dictionary, faction: int) -> Dictionary:
    var visible: Dictionary = {}
    if faction not in [0, 1] or not state.get("units") is Array:
        return visible
    var terrain: Array = state.get("terrain", []) if state.get("terrain") is Array else []
    if not Rules.valid_terrain(terrain):
        return visible
    var dimensions: Vector2i = Rules.map_size(terrain)
    if not enabled(state):
        for y in range(dimensions.y):
            for x in range(dimensions.x):
                visible[Vector2i(x, y)] = true
        return visible
    for unit in state["units"]:
        if not unit is Dictionary or int(unit.get("hp", 0)) <= 0 or int(unit.get("faction", -1)) != faction:
            continue
        var center = unit.get("pos", null)
        if not center is Vector2i or not Rules.inside(center, terrain):
            continue
        var radius: int = clampi(int(unit.get("vision", DEFAULT_VISION)), 1, MAX_VISION)
        for y in range(maxi(0, center.y - radius), mini(dimensions.y - 1, center.y + radius) + 1):
            # Enumerate only the Manhattan diamond, in the same row-major
            # order. Preserve the exact symmetric line-of-sight predicate.
            var span: int = radius - absi(y-center.y)
            for x in range(maxi(0, center.x - span), mini(dimensions.x - 1, center.x + span) + 1):
                var cell := Vector2i(x, y)
                if not visible.has(cell) and _clear_los(terrain, center, cell):
                    visible[cell] = true
    # Recon camps use exactly the optimized unit sight predicate, without
    # needing a unit on the tile; only the owning faction receives vision.
    var camps:Variant=state.get("camps",[])
    if not camps is Array or camps.is_empty():
        return visible
    # Configured recon sources must match their scenario-owned profiles.
    # Validate the tiny table once, without reading hidden objectives.
    var profiles:Dictionary={}
    if state.has(Camps.RULES_FIELD):
        if not Camps.valid_rules(state[Camps.RULES_FIELD]):
            return visible
        profiles=state[Camps.RULES_FIELD]["construction"]
    for camp in camps:
        if not camp is Dictionary or not camp.get("kind") is String or camp["kind"]!="reconocimiento":
            continue
        if not _valid_camp_entry(camp,terrain,profiles) or camp["owner"]!=faction:
            continue
        var center:Vector2i=camp["pos"]
        var radius:int=camp["vision"]
        for y in range(maxi(0,center.y-radius),mini(dimensions.y-1,center.y+radius)+1):
            var span: int=radius-absi(y-center.y)
            for x in range(maxi(0,center.x-span),mini(dimensions.x-1,center.x+span)+1):
                var cell:=Vector2i(x,y)
                if not visible.has(cell) and _clear_los(terrain,center,cell):
                    visible[cell]=true
    return visible

# Local structural contract for sight and observation. Do not scan the
# whole map a second time or validate masked enemy economy/ownership.
static func _valid_camp_entry(camp:Variant,terrain:Array,profiles:Dictionary={}) -> bool:
    if not camp is Dictionary or camp.size()!=6 or not camp.get("kind") is String or camp["kind"] not in Camps.KINDS:
        return false
    if not camp.get("owner") is int or camp["owner"] not in [0,1]:
        return false
    if not camp.get("hp") is int or not camp.get("max_hp") is int or camp["hp"]<=0 or camp["hp"]>camp["max_hp"] or camp["max_hp"]>Camps.MAX_HP:
        return false
    if not camp.get("pos") is Vector2i or terrain.is_empty():
        return false
    var center:Vector2i=camp["pos"]
    if not Rules.inside(center,terrain) or not terrain[center.y] is Array or center.x>=terrain[center.y].size():
        return false
    var tile:Variant=terrain[center.y][center.x]
    if not tile is String or Rules.movement_cost(tile)<0 or not camp.get("vision") is int:
        return false
    if not profiles.is_empty():
        var profile:Dictionary=profiles[camp["kind"]]
        if camp["max_hp"]!=profile["hp"] or camp["vision"]!=profile.get("vision",0):
            return false
    return camp["vision"]>=1 and camp["vision"]<=MAX_VISION if camp["kind"]=="reconocimiento" else camp["vision"]==0

# Godot-grid Bresenham: a mountain on an intermediate tile blocks sight.
# Starting or ending ON the mountain is allowed; the feature is symmetrical.
# Diagonal corner occlusion can be refined in a later design pass.
static func _clear_los(terrain: Array, source: Vector2i, destination: Vector2i) -> bool:
    # Bresenham tie-breaks may choose different intermediate cells in reverse.
    # Require both directions to be unobstructed for fair, symmetric vision.
    return _clear_los_one_way(terrain, source, destination) and _clear_los_one_way(terrain, destination, source)

static func _clear_los_one_way(terrain: Array, source: Vector2i, destination: Vector2i) -> bool:
    var x := source.x
    var y := source.y
    var dx := absi(destination.x - source.x)
    var dy := absi(destination.y - source.y)
    var step_x := 1 if source.x < destination.x else -1
    var step_y := 1 if source.y < destination.y else -1
    var error := dx - dy
    while x != destination.x or y != destination.y:
        var double_error := 2 * error
        if double_error > -dy:
            error -= dy
            x += step_x
        if double_error < dx:
            error += dx
            y += step_y
        var current := Vector2i(x, y)
        if current == destination:
            break
        if not Rules.inside(current,terrain) or str(terrain[y][x]) == "mountain":
            return false
    return true

static func explored_cells(state: Dictionary, faction: int) -> Dictionary:
    return _merge_explored(state,faction,visible_cells(state,faction))

# Caller supplies a fresh sight snapshot from the same immutable state.
# This helper mutates only the provided local dictionary.
static func _merge_explored(state: Dictionary, faction: int, visible: Dictionary) -> Dictionary:
    if not enabled(state) or faction not in [0, 1]:
        return visible
    var explored = state.get("explored", {})
    if not explored is Dictionary:
        return visible
    var saved = explored.get(str(faction), [])
    if not saved is Array:
        return visible
    for cell in saved:
        if cell is Vector2i and Rules.inside(cell,state.get("terrain",[])):
            visible[cell] = true
    return visible

static func is_unit_visible(state: Dictionary, faction: int, unit_id: String) -> bool:
    if faction not in [0, 1]:
        return false
    if not state.get("units") is Array:
        return false
    for unit in state["units"]:
        if not unit is Dictionary or str(unit.get("id", "")) != unit_id or int(unit.get("hp", 0)) <= 0:
            continue
        if int(unit.get("faction", -1)) == faction:
            return true
        return visible_cells(state, faction).has(unit.get("pos", null))
    return false

# Authoritative, immutable snapshot of what each team has ever explored.
# Persist only when fog is enabled, preserving the exact old save structure.
static func update_exploration(state: Dictionary) -> Dictionary:
    var result: Dictionary = state.duplicate(true)
    if not enabled(result):
        return result
    var explored = result.get("explored", {})
    if not explored is Dictionary:
        explored = {}
    var next_explored: Dictionary = {}
    var visibility_by_side: Dictionary = {}
    for faction in [0, 1]:
        var existing: Dictionary = {}
        var old = explored.get(str(faction), [])
        if old is Array:
            for cell in old:
                if cell is Vector2i and Rules.inside(cell,result.get("terrain",[])):
                    existing[cell] = true
        var currently: Dictionary = visible_cells(result, faction)
        visibility_by_side[faction] = currently
        for cell in currently:
            existing[cell] = true
        var ordered: Array[Vector2i] = []
        var dimensions: Vector2i = Rules.map_size(result.get("terrain",[]))
        for y in range(dimensions.y):
            for x in range(dimensions.x):
                var cell := Vector2i(x, y)
                if existing.has(cell):
                    ordered.append(cell)
        next_explored[str(faction)] = ordered
    result["explored"] = next_explored

    # Last-seen intelligence is faction-private. The record is ONLY the last
    # observed position, never a live pointer, HP or a targetable unit.
    var previous_contacts = result.get("contacts", {})
    var next_contacts: Dictionary = {}
    for faction in [0, 1]:
        # Exploration did not change units or terrain, so sight is unchanged.
        var currently: Dictionary = visibility_by_side[faction]
        var remembered: Dictionary = {}
        var old_side = previous_contacts.get(str(faction), {}) if previous_contacts is Dictionary else {}
        if old_side is Dictionary:
            for enemy_id in old_side:
                var old_pos = old_side[enemy_id]
                # If the old location is now visible and empty, the sighting
                # has been disproven; otherwise preserve it as uncertain.
                if old_pos is Vector2i and Rules.inside(old_pos,result.get("terrain",[])) and not currently.has(old_pos):
                    remembered[str(enemy_id)] = old_pos
        for unit in result.get("units", []):
            if not unit is Dictionary or int(unit.get("hp", 0)) <= 0:
                continue
            if int(unit.get("faction", -1)) == faction:
                continue
            var position = unit.get("pos", null)
            if position is Vector2i and currently.has(position):
                remembered[str(unit["id"])] = position
        next_contacts[str(faction)] = remembered
    result["contacts"] = next_contacts
    return result

# Only return STALE sightings. Visible enemies are rendered as real units.
# A stale marker is informational and must never be used as an attack target.
static func last_known_contacts(state: Dictionary, faction: int) -> Dictionary:
    var result: Dictionary = {}
    if not enabled(state) or faction not in [0, 1]:
        return result
    var contacts = state.get("contacts", {})
    if not contacts is Dictionary:
        return result
    var side = contacts.get(str(faction), {})
    if not side is Dictionary:
        return result
    var currently: Dictionary = visible_cells(state, faction)
    for enemy_id in side:
        var pos = side[enemy_id]
        if pos is Vector2i and Rules.inside(pos,state.get("terrain",[])) and not currently.has(pos):
            result[str(enemy_id)] = pos
    return result

# A faction must not receive hidden unit locations through AI observation.
# Terrain is public for the prototype; enemy positions outside vision are not.
static func observed_state(state: Dictionary, faction: int) -> Dictionary:
    var observed: Dictionary = state.duplicate(true)
    if not enabled(state) or faction not in [0, 1] or not state.get("units") is Array:
        return observed
    var visible := visible_cells(state, faction)
    var units: Array = []
    # The projection already owns a deep copy of the entire unit array.
    # Retain only allowed entries from that copy, not live source units.
    for unit in observed["units"]:
        if not unit is Dictionary:
            continue
        if int(unit.get("faction", -1)) == faction or (int(unit.get("hp", 0)) > 0 and visible.has(unit.get("pos", null))):
            units.append(unit)
    observed["units"] = units
    if observed.has("camps"):
        var known_camps: Array=[]
        var has_profiles:bool=observed.has(Camps.RULES_FIELD)
        var profiles_valid:bool=not has_profiles or Camps.valid_rules(observed[Camps.RULES_FIELD])
        var profiles:Dictionary=observed[Camps.RULES_FIELD]["construction"] if has_profiles and profiles_valid else {}
        if profiles_valid and observed["camps"] is Array and observed.get("terrain") is Array:
            for camp in observed["camps"]:
                if _valid_camp_entry(camp,observed["terrain"],profiles) and (camp["owner"]==faction or visible.has(camp["pos"])):
                    known_camps.append(camp)
        observed["camps"]=known_camps
    # Relay locations are public mission objectives, but the CURRENT owner
    # of a relay outside sight is not. Mask it in the AI observation just
    # as the visible board renders it neutral when unseen.
    if observed.has("control"):
        for relay in observed["control"].get("nodes", []):
            if relay is Dictionary and not visible.has(relay.get("pos", null)):
                relay["owner"] = -2 # Observer-only sentinel; never saved.
    # Economy site locations are public objectives, but ownership changes
    # and the enemy treasury outside sight are NOT a source of omniscience.
    # Own sites/credits remain fully available to the AI for legal production.
    if observed.has("economy"):
        observed["economy"]["credits"][1-faction] = -1
        for site in observed["economy"].get("sites", []):
            if site is Dictionary and not visible.has(site.get("pos", null)):
                # A faction always knows the facilities it currently owns,
                # but cannot know remote enemy captures or installations
                # it has never observed. Don't mask one's own workshops.
                if int(site.get("owner", -1)) != faction:
                    site["owner"] = -2
                    # Every producer (including specialist plants and docks)
                    # carries private production cadence, not only factories.
                    if site.has("produced_turn"):
                        site["produced_turn"] = -1
    # Unexplored topology is not public knowledge in fog mode. Present it to
    # the planner as unknown/impassable, never as its actual forest/road/water.
    # The authoritative state still owns true movement validation.
    var known: Dictionary = _merge_explored(state,faction,visible.duplicate())
    # observed is already a deep copy of the authoritative terrain.
    var terrain: Array = observed["terrain"]
    var dimensions: Vector2i = Rules.map_size(terrain)
    for y in range(dimensions.y):
        for x in range(dimensions.x):
            if not known.has(Vector2i(x, y)):
                terrain[y][x] = "water"
    observed["terrain"] = terrain
    # Never send either side's exact contact history to the AI planner.
    # Planned P1 scouting may use *own* stale sightings only after tests.
    observed.erase("explored")
    observed.erase("contacts")
    return observed
