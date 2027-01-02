extends RefCounted
class_name TarvokaVisibility

const Rules = preload("res://scripts/core/Rules.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const Progression = preload("res://scripts/core/FacilityProgression.gd")
const Camps = preload("res://scripts/core/CampTactics.gd")
const Electronic = preload("res://scripts/core/ElectronicWarfare.gd")
# Under fog a submarine stays hidden on a tile in sight until somebody is
# next to it or a ship with sonar is this near.
const SONAR := {"frigate":4,"destroyer":3,"corvette":2,"patrol":2,"submarine":2}
const DEFAULT_VISION := 3
const MAX_VISION := 8

# Fog is opt-in; all legacy games remain completely visible.
static func enabled(state: Dictionary) -> bool:
    return state.get("fog_enabled", false) == true

static func submerged(state: Dictionary, observer: int, unit: Dictionary) -> bool:
    if not is_same(unit.get("role"),"submarine") or unit["faction"] == observer or not enabled(state):
        return false
    for other in state["units"]:
        if _valid_sight_record(other) and other["faction"] == observer and other["hp"] > 0:
            var gap: Vector2i = (other["pos"]-unit["pos"]).abs()
            if gap.x+gap.y <= SONAR.get(other.get("role",""),1):
                return false
    return true

# Whether this side knows about a unit, given the cells in its sight.
static func sees(state: Dictionary, observer: int, visible: Dictionary, unit: Dictionary) -> bool:
    return unit["faction"] == observer or (visible.has(unit["pos"]) and not submerged(state,observer,unit))

# Sight/contact identity is a minimal public contract, not a full save.
# Legacy integer vision still clamps to the existing 1..8 interval.
# Never coerce a malformed faction, HP or radius into a new scout.
static func _valid_sight_record(unit:Variant)->bool:
    return unit is Dictionary and unit.get("id") is String and not unit["id"].is_empty() and unit["id"].length()<=64 and unit.get("faction") is int and unit["faction"] in [0,1] and unit.get("hp") is int and unit["hp"]>=0 and unit.get("pos") is Vector2i and unit.get("vision",DEFAULT_VISION) is int

# Sight first uses a Manhattan radius, then a deterministic grid ray.
# Mountains block sight *behind* them, but their own tile is visible.
# Forests affect movement, not occlusion yet; both factions use equal rules.
static func visible_cells(state: Dictionary, faction: int) -> Dictionary:
    var visible: Dictionary = {}
    if faction not in [0, 1] or not state.get("units") is Array:
        return visible
    var terrain: Array = state.get("terrain", []) if state.get("terrain") is Array else []
    var land: Array = Rules.field(terrain)
    if land.is_empty():
        return visible
    var dimensions: Vector2i = Rules.map_size(terrain)
    if not enabled(state):
        for y in range(dimensions.y):
            for x in range(dimensions.x):
                visible[Vector2i(x, y)] = true
        return visible
    # Everything that watches for this side, in order: column, row and reach.
    var watchers := PackedInt32Array()
    for unit in state["units"]:
        if not _valid_sight_record(unit) or unit["hp"]<=0 or unit["faction"]!=faction:
            continue
        var center:Vector2i=unit["pos"]
        if not Rules.inside(center,terrain):
            continue
        watchers.append(center.x)
        watchers.append(center.y)
        watchers.append(clampi(unit.get("vision",DEFAULT_VISION),1,MAX_VISION))
    # F2: owned economic sites (cities, factories, ports...) grant local
    # sight to their CURRENT owner, even without a garrison. Neutral and
    # malformed entries grant nothing. Relays and camps are separate systems.
    if SITE_VISION_RADIUS > 0:
        for center in owned_site_cells(state, faction, terrain):
            watchers.append(center.x)
            watchers.append(center.y)
            watchers.append(SITE_VISION_RADIUS)
    # Recon camps use exactly the optimized unit sight predicate, without
    # needing a unit on the tile; only the owning faction receives vision.
    var camps:Variant=state.get("camps",[])
    if camps is Array and not camps.is_empty():
        # Public entries have legal profiles and unambiguous coordinates.
        for camp in Camps.public_entries(state):
            if camp["kind"]!="reconocimiento" or camp["owner"]!=faction:
                continue
            watchers.append(camp["pos"].x)
            watchers.append(camp["pos"].y)
            watchers.append(int(camp["vision"]))
    return _sight(watchers, land, dimensions)

# The last sights worked out: what was watching, over which land, and the cells.
# Preparing and confirming one order asks for the same sight a dozen times. The
# thread of the computer asks too, so the list is replaced and never changed.
const SIGHTS := 8
static var _sights: Array = []
static var _sights_lock := Mutex.new()

static func _sight(watchers: PackedInt32Array, land: Array, dimensions: Vector2i) -> Dictionary:
    _sights_lock.lock()
    var known: Array = _sights
    _sights_lock.unlock()
    for one: Array in known:
        if is_same(one[1],land) and one[0] == watchers:
            return one[2].duplicate()
    var visible: Dictionary = {}
    for i in range(0,watchers.size(),3):
        _add_sight(visible, land, dimensions, Vector2i(watchers[i],watchers[i+1]), watchers[i+2])
    var mine: Array = [watchers,land,visible.duplicate()]
    _sights_lock.lock()
    _sights = [mine]+_sights.slice(0,SIGHTS-1)
    _sights_lock.unlock()
    return visible

# Provisional F2 radius (Manhattan, includes the site tile). Balance may
# change it or differentiate by site kind; 0 disables building sight.
const SITE_VISION_RADIUS := 1

# Cells of well-formed economy sites currently owned by `faction`.
# Never trusts malformed coordinates/owners and never reads other systems.
static func owned_site_cells(state: Dictionary, faction: int, terrain: Array) -> Array[Vector2i]:
    var cells: Array[Vector2i] = []
    var economy: Variant = state.get("economy")
    if not economy is Dictionary or not economy.get("sites") is Array:
        return cells
    for site in economy["sites"]:
        if not site is Dictionary or not site.get("pos") is Vector2i or not site.get("owner") is int or not site.get("kind") is String:
            continue
        if site["owner"] != faction or not Rules.inside(site["pos"], terrain):
            continue
        cells.append(site["pos"])
    return cells

# The cells between a source and each cell of its diamond depend only on the
# offset. They are worked out once, when the script loads, and never change:
# DIAMONDS[radius] lists offsets in row-major order, each with its ray.
static var DIAMONDS: Array = _diamonds()

static func _diamonds() -> Array:
    var all: Array = []
    for radius in range(MAX_VISION+1):
        var offsets: Array = []
        for y in range(-radius,radius+1):
            var span: int = radius-absi(y)
            for x in range(-span,span+1):
                var offset := Vector2i(x,y)
                var ray: Dictionary = {}
                _trace(Vector2i.ZERO,offset,ray)
                _trace(offset,Vector2i.ZERO,ray)
                offsets.append([offset,ray.keys()])
        all.append(offsets)
    # Never make_read_only() here: in Godot 4.3 two threads cannot read such a
    # list at once (test_shared_tables).
    return all

# Intermediate cells of the same walk _clear_los_one_way checks.
static func _trace(source: Vector2i, destination: Vector2i, cells: Dictionary) -> void:
    var at := source
    var dx := absi(destination.x-source.x)
    var dy := absi(destination.y-source.y)
    var error := dx-dy
    while at != destination:
        var double_error := 2*error
        if double_error > -dy:
            error -= dy
            at.x += 1 if source.x < destination.x else -1
        if double_error < dx:
            error += dx
            at.y += 1 if source.y < destination.y else -1
        if at != destination:
            cells[at] = true

# Shared Manhattan diamond + symmetric line of sight used by every source.
# The board is already validated, and a ray never leaves the rectangle
# between its two ends, so its cells are always on the map.
static func _add_sight(visible: Dictionary, terrain: Array, dimensions: Vector2i, center: Vector2i, radius: int) -> void:
    if radius <= 0 or not Rules.inside(center, terrain):
        return
    var bounds := Rect2i(Vector2i.ZERO,dimensions)
    for entry in DIAMONDS[mini(radius,MAX_VISION)]:
        var cell: Vector2i = center+entry[0]
        if visible.has(cell) or not bounds.has_point(cell):
            continue
        var clear := true
        for step in entry[1]:
            if terrain[center.y+step.y][center.x+step.x] == "mountain":
                clear = false
                break
        if clear:
            visible[cell] = true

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

# Nonempty sight has already passed the full terrain validator. Only
# ambiguous zero-sight states need a second check; empty terrain must not
# fall back to Rules.inside's legacy default board dimensions.
static func _usable_sight_board(state:Dictionary,visible:Dictionary)->bool:
    return state.get("terrain") is Array and (not visible.is_empty() or Rules.valid_terrain(state["terrain"]))

# Explored map for a sight dictionary already computed from this state.
static func explored_from(state: Dictionary, faction: int, visible: Dictionary) -> Dictionary:
    return _merge_explored(state,faction,visible.duplicate())

static func explored_cells(state: Dictionary, faction: int) -> Dictionary:
    return _merge_explored(state,faction,visible_cells(state,faction))

# A planner that needs current and historical sight can share one LOS
# traversal. The maps remain independent: explored cells must never become
# visible simply because the caller asks for both in the same operation.
static func sight_snapshot(state: Dictionary, faction: int) -> Dictionary:
    var visible: Dictionary = visible_cells(state,faction)
    return {"visible":visible,"explored":_merge_explored(state,faction,visible.duplicate())}

# Caller supplies a fresh sight snapshot from the same immutable state.
# This helper mutates only the provided local dictionary.
static func _merge_explored(state: Dictionary, faction: int, visible: Dictionary) -> Dictionary:
    if not enabled(state) or faction not in [0, 1]:
        return visible
    if not _usable_sight_board(state,visible):
        return {}
    var explored = state.get("explored", {})
    if not explored is Dictionary:
        return visible
    var saved = explored.get(str(faction), [])
    if not saved is Array:
        return visible
    var terrain: Array = state["terrain"]
    var board := Rect2i(Vector2i.ZERO,Vector2i(Rules.WIDTH,Rules.HEIGHT) if terrain.is_empty() else Rules.map_size(terrain))
    for cell in saved:
        if cell is Vector2i and board.has_point(cell):
            visible[cell] = true
    return visible

static func is_unit_visible(state: Dictionary, faction: int, unit_id: String) -> bool:
    if faction not in [0, 1]:
        return false
    if not state.get("units") is Array:
        return false
    for unit in state["units"]:
        if not _valid_sight_record(unit) or unit["id"]!=unit_id or unit["hp"]<=0:
            continue
        if unit["faction"]==faction:
            return state.get("terrain") is Array and Rules.valid_terrain(state["terrain"]) and Rules.inside(unit["pos"],state["terrain"])
        return visible_cells(state,faction).has(unit["pos"]) and not submerged(state,faction,unit)
    return false

# Authoritative, immutable snapshot of what each team has ever explored.
# Persist only when fog is enabled, preserving the exact old save structure.
static func update_exploration(state: Dictionary) -> Dictionary:
    return update_exploration_owned(state.duplicate(true))

# Exclusively owned phase state; public update_exploration stays pure.
static func update_exploration_owned(result: Dictionary) -> Dictionary:
    if not enabled(result):
        return result
    # Collect both already-validated sight snapshots before reading any
    # saved coordinates. A malformed board cannot acquire or keep intel.
    var visibility_by_side:Dictionary={0:visible_cells(result,0),1:visible_cells(result,1)}
    if not _usable_sight_board(result,visibility_by_side[0]) and not _usable_sight_board(result,visibility_by_side[1]):
        result["explored"]={"0":[],"1":[]}
        result["contacts"]={"0":{},"1":{}}
        return result
    var dimensions: Vector2i = Rules.map_size(result.get("terrain",[]))
    var explored = result.get("explored", {})
    if not explored is Dictionary:
        explored = {}
    var next_explored: Dictionary = {}
    for faction in [0, 1]:
        var existing: Dictionary = {}
        var old = explored.get(str(faction), [])
        if old is Array:
            for cell in old:
                if cell is Vector2i and cell.x>=0 and cell.y>=0 and cell.x<dimensions.x and cell.y<dimensions.y:
                    existing[cell] = true
        var currently: Dictionary = visibility_by_side[faction]
        for cell in currently:
            existing[cell] = true
        var ordered: Array[Vector2i] = []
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
                if old_pos is Vector2i and old_pos.x>=0 and old_pos.y>=0 and old_pos.x<dimensions.x and old_pos.y<dimensions.y and not currently.has(old_pos):
                    remembered[str(enemy_id)] = old_pos
        next_contacts[str(faction)] = remembered
    # One unit scan serves both observers. Each observer still receives
    # sightings in roster order after its own stale records.
    for unit in result.get("units", []):
        if not _valid_sight_record(unit) or unit["hp"]<=0:
            continue
        var observer:int=1-unit["faction"]
        var position:Vector2i=unit["pos"]
        if visibility_by_side[observer].has(position) and not submerged(result,observer,unit):
            next_contacts[str(observer)][unit["id"]]=position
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
    if not _usable_sight_board(state,currently):
        return result
    for enemy_id in side:
        var pos = side[enemy_id]
        if pos is Vector2i and Rules.inside(pos,state.get("terrain",[])) and not currently.has(pos):
            result[str(enemy_id)] = pos
    return result

# Projection accepts old states that omit the optional systems. A present
# system must have safe collection shapes before reading or masking it.
# Do not inspect hidden ownership/treasury values to decide a legal order.
static func _projectable_collections(state:Dictionary)->bool:
    if state.has("economy"):
        var economy:Variant=state["economy"]
        if not economy is Dictionary or not economy.get("credits") is Array or economy["credits"].size()!=2 or not economy.get("sites") is Array:
            return false
        for credit in economy["credits"]:
            if not credit is int:
                return false
        for site in economy["sites"]:
            if not site is Dictionary or not site.get("pos") is Vector2i or not site.get("kind") is String or not site.get("owner") is int:
                return false
            if site.has("produced_turn") and not site["produced_turn"] is int:
                return false
        for field in ["turn","next_unit"]:
            if economy.has(field) and not economy[field] is int:
                return false
        if economy.has("modern") and not economy["modern"] is bool:
            return false
    if state.has("control"):
        var control:Variant=state["control"]
        if not control is Dictionary or not control.get("nodes") is Array:
            return false
        for node in control["nodes"]:
            if not node is Dictionary or not node.get("pos") is Vector2i or not node.get("owner") is int:
                return false
        if control.has("scores"):
            if not control["scores"] is Array or control["scores"].size()!=2:
                return false
            for score in control["scores"]:
                if not score is int:
                    return false
        for field in ["target","turns"]:
            if control.has(field) and not control[field] is int:
                return false
    return true

# A faction must not receive hidden unit locations through AI observation.
# Terrain is public for the prototype; enemy positions outside vision are not.
# Optional output for callers that also need the exact current sight.
# This is never a supplied cache: always clear it before validation and
# compute the visibility from the authoritative state within this call.
# With fog disabled, consumers retain their existing empty-mask convention.
static func observed_state(state: Dictionary, faction: int, sight_out: Variant = null) -> Dictionary:
    if sight_out is Dictionary:
        sight_out.clear()
    if faction not in [0, 1] or not state.get("units") is Array or not _projectable_collections(state):
        return {}
    var observed:Dictionary={}
    if not enabled(state):
        observed=state.duplicate(true)
        if observed.has("camps"):
            observed["camps"]=Camps.public_entries(observed)
        return observed
    # Fog projection never returns either history or unseen enemies.
    # Replace the roster before deep copying and keep top-level order;
    # every retained collection is still exclusively owned by the result.
    observed=state.duplicate(false)
    observed["units"]=[]
    observed.erase("explored")
    observed.erase("contacts")
    observed=observed.duplicate(true)
    if observed.has("camps"):
        observed["camps"]=Camps.public_entries(observed)
    var visible:=visible_cells(state,faction)
    if sight_out is Dictionary:
        sight_out["visible"]=visible
    var units:Array=[]
    for unit in state["units"]:
        if not _valid_sight_record(unit):
            continue
        if unit["faction"]==faction or (unit["hp"]>0 and visible.has(unit["pos"]) and not submerged(state,faction,unit)):
            var projected:Dictionary=unit.duplicate(true)
            if unit.faction!=faction:
                projected.erase("xp_sources")
                projected.erase("volley_spent")
                projected.erase("cargo") # Nobody sees inside a transport.
            elif Electronic.jammed(unit,state["units"]):
                projected["jammed"] = true # Known even if the jammer is not.
            units.append(projected)
    observed["units"]=units
    if observed.has("camps"):
        var known_camps: Array=[]
        for camp in observed["camps"]:
            if camp["owner"]==faction or visible.has(camp["pos"]):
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
        if Commands.present(observed["economy"]):
            for command in range(Commands.count(observed["economy"])):
                if Commands.side_of(observed["economy"],command) != faction:
                    observed["economy"][Commands.FIELD]["credits"][command] = -1
            if Commands.everyone_alone(observed["economy"]):
                # What the others know, and their fights out of sight.
                observed["economy"][Commands.FIELD][Commands.MEMORY] = []
                observed["economy"][Commands.FIELD][Commands.SIEGES] = []
        for site in observed["economy"].get("sites", []):
            # A visible shipyard does not necessarily reveal the adjacent
            # shore party. Never expose its identity via capture metadata.
            if site is Dictionary and site.has("capture"):
                var progress:Variant=site.capture
                if not progress is Dictionary or not units.any(func(u): return u.hp>0 and u.id==progress.get("unit")):
                    site.erase("capture")
            if site is Dictionary and not visible.has(site.get("pos", null)):
                # Capture progress outside sight would reveal a hidden unit.
                site.erase("capture")
                # A faction always knows the facilities it currently owns,
                # but cannot know remote enemy captures or installations
                # it has never observed. Don't mask one's own workshops.
                if int(site.get("owner", -1)) != faction:
                    site["owner"] = -2
                    site.erase(Commands.TAG)
                    site.erase(Progression.TIER)
                    # Every producer (including specialist plants and docks)
                    # carries private production cadence, not only factories.
                    if site.kind == "city":
                        site.erase("produced_turn")
                    elif site.has("produced_turn"):
                        site["produced_turn"] = -1
    # Unexplored topology is not public knowledge in fog mode. Present it to
    # the planner as unknown/impassable, never as its actual forest/road/water.
    # The authoritative state still owns true movement validation.
    # A malformed board grants no sight. Do not index its irregular rows
    # or preserve stale explored tiles; return a non-playable projection.
    # A nonempty sight result already proves the authoritative map valid.
    if not _usable_sight_board(observed,visible):
        observed["terrain"]=[]
        if observed.has("camps"):
            observed["camps"]=[]
        observed.erase("explored")
        observed.erase("contacts")
        return observed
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
