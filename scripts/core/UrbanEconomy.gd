extends RefCounted
class_name TarvokaUrbanEconomy

const Rules = preload("res://scripts/core/Rules.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Progression = preload("res://scripts/core/FacilityProgression.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")

# Optional, fully deterministic city-and-production economy. Not a
# timer, random drop, monetization system or external online service.
const START_CREDITS := 300
const MODERN_START_CREDITS := 2500
const MODERN_CITY_INCOME := 250 # The first of Progression.CITY_INCOME.
const CITY_INCOME := 100
const CONQUEST_CITY_INCOME := 125 # Earlier Conquest saves keep their income.
const DISTRICT_CITY_INCOME := 80
const DISTRICT_PROFILE := "districts_v2"
const PROFILE_FIELD := "conquest_profile"
const DISTRICT_MAX_SITES := 18
# Conquest on any map (23-dic): same income and rules, more sites on bigger
# maps (ConquestLayout). The 10x8 pilot keeps its own identifier and limit.
const TOWNS_PROFILE := "towns_v3"
const TOWNS_MAX_SITES := 128
const CONQUEST_FIELD := "conquest_opening"
const MAX_CREDITS := 100000
const MAX_SITES := 16
# The complete army on a map with two seas has a shipyard per side on each:
# only that second pair may go over the limit.
const SECOND_SEA_SITES := 2
static var MODERN_PRODUCERS := ["factory","armor_plant","artillery_depot","drone_center","airbase","shipyard"]
const MAX_UNITS := 256
const COSTS := {
    "line": 200,
    "scout": 150,
    "bulwark": 350,
    "piercer": 300,
    "artillery": 400
}

# Four towns (one held by each side, two contested) and two workshops,
# all mirrored and walkable across the game's three current terrain maps.
# "moved" are the posts that do not stand in their usual cell on this map
# (Scenarios.moved_posts).
static func create(terrain: Array, modern_mode: bool = false, moved: Dictionary = {}) -> Dictionary:
    var sites: Array = [
        {"kind":"city", "pos":Vector2i(2,1), "owner":0},
        {"kind":"city", "pos":Vector2i(7,1), "owner":1},
        {"kind":"city", "pos":Vector2i(3,4), "owner":-1},
        {"kind":"city", "pos":Vector2i(6,4), "owner":-1},
        {"kind":"factory", "pos":Vector2i(0,3), "owner":0, "produced_turn":-1},
        {"kind":"factory", "pos":Vector2i(9,3), "owner":1, "produced_turn":-1}
    ]
    var grid_size: Vector2i = Rules.map_size(terrain)
    if not Rules.valid_terrain(terrain):
        return {}
    if grid_size != Vector2i(10,8):
        for site in sites:
            var old: Vector2i = site["pos"]
            site["pos"] = Vector2i(Scenarios.scale_x(old.x,grid_size), Scenarios.scale_y(old.y,grid_size))
    for site in sites:
        site["pos"] = moved.get(site["pos"],site["pos"])
    var money: int = MODERN_START_CREDITS if modern_mode else START_CREDITS
    var economy := {"credits":[money, money], "turn":0, "next_unit":1, "sites":sites}
    if modern_mode:
        economy["modern"] = true
        # Five pairs of specialist facilities complete the 32-unit catalog.
        for kind in ["armor_plant","artillery_depot","drone_center","airbase"]:
            var row: int = {"armor_plant":1,"artillery_depot":5,"drone_center":2,"airbase":6}[kind]
            for faction in [0,1]:
                var x: int = 0 if faction == 0 else grid_size.x-1
                sites.append({"kind":kind, "pos":Vector2i(x,Scenarios.scale_y(row,grid_size)), "owner":faction, "produced_turn":-1})
        # Docks must be ON navigable water. Conventional maps with no sea
        # keep all other facilities but cannot manufacture ships.
        var left := Vector2i(-1,-1)
        var right := Vector2i(-1,-1)
        if str(terrain[0][0]) == "water" and str(terrain[0][grid_size.x-1]) == "water":
            left = Vector2i(0,0)
            right = Vector2i(grid_size.x-1,0)
        else:
            var bridge_row: int = Scenarios.scale_y(3,grid_size)
            var west: int = int(grid_size.x/2)-1
            var east: int = int(grid_size.x/2)
            if str(terrain[bridge_row][west]) == "water" and str(terrain[bridge_row][east]) == "water":
                left = Vector2i(west,bridge_row)
                right = Vector2i(east,bridge_row)
        if left.x >= 0:
            sites.append({"kind":"shipyard", "pos":left, "owner":0, "produced_turn":-1})
            sites.append({"kind":"shipyard", "pos":right, "owner":1, "produced_turn":-1})
    return economy if valid(economy, terrain) else {}

static func cost(role: String) -> int:
    return int(COSTS[role]) if COSTS.has(role) else Arsenal.price(role)

static func city_income(economy: Dictionary, site: Dictionary = {}) -> int:
    if is_district_economy(economy):
        if Progression.enabled(economy) and Progression.valid_site(economy,site):
            return Progression.TOWN_INCOME[Progression.tier(site)]
        return DISTRICT_CITY_INCOME
    if not economy.get("modern") is bool or not economy.modern:
        return CITY_INCOME
    if economy.get(CONQUEST_FIELD) is bool and economy[CONQUEST_FIELD]:
        return CONQUEST_CITY_INCOME
    if Progression.enabled(economy) and Progression.valid_site(economy,site):
        return Progression.CITY_INCOME[Progression.tier(site)]
    return MODERN_CITY_INCOME

static func valid_city_income(value: Variant) -> bool:
    return value is int and (value in [CITY_INCOME,CONQUEST_CITY_INCOME,DISTRICT_CITY_INCOME] or value in Progression.CITY_INCOME or value in Progression.TOWN_INCOME)

static func income_for(economy: Dictionary, faction: int) -> int:
    if faction not in [0, 1]:
        return 0
    var income := 0
    var command: int = Commands.in_hand(economy,faction)
    for site in economy.get("sites", []):
        if site is Dictionary and site.get("kind") == "city" and int(site.get("owner", -1)) == faction and Commands.same(economy,site,command):
            income += city_income(economy,site)
    return income

static func is_district_economy(economy: Dictionary) -> bool:
    var modern: Variant = economy.get("modern",false)
    var conquest: Variant = economy.get(CONQUEST_FIELD,false)
    var profile: Variant = economy.get(PROFILE_FIELD,"")
    return modern is bool and modern and conquest is bool and conquest and profile is String and profile in [DISTRICT_PROFILE,TOWNS_PROFILE]

static func site_limit(economy: Dictionary) -> int:
    if not is_district_economy(economy):
        var yards: int = economy["sites"].filter(func(site): return site is Dictionary and str(site.get("kind","")) == "shipyard").size()
        return MAX_SITES+clampi(yards-2,0,SECOND_SEA_SITES)
    return TOWNS_MAX_SITES if economy[PROFILE_FIELD] == TOWNS_PROFILE else DISTRICT_MAX_SITES

static func can_capture(unit: Dictionary) -> bool:
    # Scouts and guards must commit to a tile until end of turn; armored
    # platforms and ranged weapons cannot capture urban installations.
    return int(unit.get("hp", 0)) > 0 and Domains.domain(unit) == Domains.GROUND and str(unit.get("role", "")) in Roles.CAPTURERS

# Edwin (21-dic): conquest takes points instead of one turn. Every
# installation has CAPTURE_POINTS; at the end of its side's turn an infantry
# unit standing on it removes up to CAPTURE_STRENGTH points, scaled by its
# remaining health (full health: two turns; damaged: longer). The progress
# belongs to that unit: if it leaves or dies, the count starts again.
const CAPTURE_POINTS := 20
const CAPTURE_STRENGTH := 10

static func capture_strength(unit: Dictionary) -> int:
    var role: String = str(unit.get("role", ""))
    var profile: Dictionary = Roles.PROFILES.get(role, {}) if Roles.PROFILES.has(role) else Arsenal.profile(role)
    var hp: int = maxi(int(unit.get("hp", 0)), 0)
    var top: int = maxi(int(profile.get("hp", 0)), maxi(hp, 1))
    return clampi(ceili(float(CAPTURE_STRENGTH) * float(hp) / float(top)), 1, CAPTURE_STRENGTH)

# Public progress of a site for presentation: points left after the last
# completed turn (CAPTURE_POINTS when nothing started) and by whom.
static func capture_left(site: Dictionary, side: int, unit_id: String) -> int:
    var progress: Variant = site.get("capture")
    if progress is Dictionary and int(progress.get("side", -1)) == side and str(progress.get("unit", "")) == unit_id:
        return int(progress.get("left", CAPTURE_POINTS))
    return CAPTURE_POINTS

static func finish_turn(state: Dictionary) -> Dictionary:
    return finish_turn_owned(state.duplicate(true))

# Internal session fast path. The caller already owns all nested fields.
static func finish_turn_owned(next: Dictionary, completed: Variant = null) -> Dictionary:
    if not next.has("economy") or not valid(next["economy"], next.get("terrain", [])):
        return next
    var side: int = int(next.get("faction", -1))
    if side not in [0, 1]:
        return next
    # A unit may capture at most one position; index the eligible positions
    # once instead of traversing the whole army for every installation.
    var capture_cells: Dictionary = {}
    var other_positions: Array = []
    var capturers: Dictionary = {}
    for unit in next.get("units", []):
        if not unit is Dictionary or not can_capture(unit):
            continue
        capturers[str(unit.get("id", ""))] = unit
        # Each command only advances its own conquests, once per round.
        if int(unit.get("faction", -1)) != side or not Commands.same(next["economy"],unit,Commands.active(next["economy"])):
            continue
        var pos: Variant = unit.get("pos")
        if pos is Vector2i:
            if not capture_cells.has(pos):
                capture_cells[pos] = unit
        else:
            # The lightweight helper historically compared Variant positions.
            # Preserve that fallback without affecting authoritative boards.
            other_positions.append(unit)
    # A shore party holds its pier during the opponent's turn as well.
    # A hostile ship or a higher-priority direct capture breaks that hold.
    var piers: Array = [coastal_capture_cells(next,0),coastal_capture_cells(next,1)]
    for site in next["economy"]["sites"]:
        # Progress belongs to one unit: it resets when that unit left, died
        # or the site already belongs to the capturing side.
        if site.has("capture"):
            var progress: Dictionary = site["capture"]
            var keeper: Dictionary = capturers.get(str(progress["unit"]), {})
            if not _holds_capture(site,keeper,piers[progress.side]):
                site.erase("capture")
        var holder: Dictionary = capture_cells.get(piers[side].get(site.pos,site.pos), {})
        if holder.is_empty():
            for unit in other_positions:
                if unit.get("pos") == site["pos"]:
                    holder = unit
                    break
        if holder.is_empty() or int(site["owner"]) == side:
            continue
        var left: int = CAPTURE_POINTS
        if site.has("capture") and str(site["capture"]["unit"]) == str(holder.get("id", "")):
            left = int(site["capture"]["left"])
        left -= capture_strength(holder)
        if left <= 0:
            _claim(site,side)
            if Commands.present(next["economy"]):
                site[Commands.TAG] = Commands.active(next["economy"])
            site.erase("capture")
            if completed is Dictionary:
                completed[site.pos]=holder
        else:
            site["capture"] = {"side": side, "left": left, "unit": str(holder.get("id", ""))}
    # Turns count completed phases, not arbitrary production requests.
    next["economy"]["turn"] = int(next["economy"]["turn"]) + 1
    return next

static func _holds_capture(site:Dictionary, keeper:Dictionary, piers:Dictionary)->bool:
    return not keeper.is_empty() and keeper.faction==site.capture.side and site.owner!=keeper.faction \
        and keeper.pos==piers.get(site.pos,site.pos) and can_capture(keeper)

# Called on an already detached board. A save or an observation made
# between orders must not retain credit after a departure, death or blockade.
static func prune_captures_owned(state:Dictionary)->void:
    var piers:Dictionary={}
    for site in state.economy.sites:
        if not site.has("capture"):
            continue
        var side:int=site.capture.side
        if site.kind=="shipyard" and not piers.has(side):
            piers[side]=coastal_capture_cells(state,side)
        var keeper:Dictionary={}
        for unit in state.units:
            if unit.id==site.capture.unit:
                keeper=unit
                break
        if not _holds_capture(site,keeper,piers.get(side,{})):
            site.erase("capture")

static func _claim(site: Dictionary, faction: int) -> void:
    if site["owner"] != faction:
        site.erase(Progression.TIER)
        if site["kind"] == "city":
            site.erase("produced_turn")
        site["owner"] = faction

# A ground capturer cannot stand in a naval yard on water. One unopposed
# adjacent land tile serves as the access pier. Existing direct captures
# take priority; each infantry and each yard are assigned at most once.
static func coastal_capture_cells(state: Dictionary, side: int) -> Dictionary:
    var result: Dictionary = {}
    if side not in [0,1]:
        return result
    var terrain: Array = state.get("terrain",[])
    var sites: Array = state.get("economy",{}).get("sites",[])
    var priority: Dictionary = {}
    var yards: Dictionary = {}
    for site in sites:
        if not site is Dictionary or not site.get("pos") is Vector2i:
            continue
        var cell: Vector2i = site["pos"]
        if not Rules.inside(cell,terrain) or int(site.get("owner",side))==side:
            continue
        priority[cell] = true
        if site.get("kind")=="shipyard" and terrain[cell.y][cell.x]=="water":
            yards[cell] = true
    if yards.is_empty():
        return result
    for unit in state.get("units",[]):
        if unit is Dictionary and unit.get("pos") is Vector2i and yards.has(unit["pos"]) and int(unit.get("faction",side))!=side and int(unit.get("hp",0))>0 and Domains.domain(unit)==Domains.NAVAL:
            yards.erase(unit["pos"])
    for unit in state.get("units",[]):
        if not unit is Dictionary or int(unit.get("faction",-1))!=side or not unit.get("pos") is Vector2i or not can_capture(unit):
            continue
        var land: Vector2i = unit["pos"]
        if priority.has(land) or not Rules.inside(land,terrain) or Rules.movement_cost_for(terrain[land.y][land.x],Domains.GROUND)<0:
            continue
        for offset in [Vector2i.UP,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.DOWN]:
            var yard: Vector2i = land+offset
            if yards.has(yard):
                result[yard] = land
                yards.erase(yard)
                break
    return result

# Income is credited exactly ONCE when a side begins its next turn.
# Initial starting credits are defined by create; no first-turn windfall.
static func begin_turn(state: Dictionary) -> Dictionary:
    return begin_turn_owned(state.duplicate(true))

# Internal phase fast path: no alias to the caller's previous snapshot.
static func begin_turn_owned(next: Dictionary) -> Dictionary:
    if not next.has("economy"):
        return next
    var side: int = int(next.get("faction", -1))
    if side not in [0, 1]:
        return next
    var income: int = income_for(next["economy"], side)
    next["economy"]["credits"][side] = mini(MAX_CREDITS, int(next["economy"]["credits"][side]) + income)
    return next

# A legacy factory can still build ALL five original roles. A modern
# economy divides the 32 classes into domain-specific installations.
static func producer_for(role: String, modern: bool = false) -> String:
    if not modern:
        return "factory" if COSTS.has(role) else ""
    if Arsenal.valid(role):
        return Arsenal.site(role)
    match role:
        "line", "scout", "bulwark", "piercer":
            return "factory"
        "artillery":
            return "artillery_depot"
    return ""

static func site_at(economy: Dictionary, position: Vector2i) -> Dictionary:
    for site in economy.get("sites", []):
        if site is Dictionary and site.get("pos") == position:
            return site
    return {}

# Pure eligibility: the displayed UI price must have the SAME legal result
# as the authoritative state transition. Production consumes one factory
# phase and spawns the unit on its appropriate surface/air plane.
static func can_purchase(state: Dictionary, factory_pos: Vector2i, role: String) -> bool:
    return _purchase_serial(state,factory_pos,role) >= 1

# One authority for availability and the actual ID allocation. A successful
# quote must not create an unsavable army or promise an exhausted serial.
static func _purchase_serial(state: Dictionary, factory_pos: Vector2i, role: String) -> int:
    if cost(role) <= 0:
        return -1
    var site: Dictionary = _purchase_site_context(state,factory_pos)
    if site.is_empty():
        return -1
    var layer: String = _purchase_role_layer(state,factory_pos,site,role)
    if layer.is_empty():
        return -1
    var roster: Dictionary = _purchase_roster_context(state,factory_pos,layer)
    return int(roster.get("serial",-1))

# Read-only existential quote, used by the HUD. Reuse authoritative checks
# inside this synchronous call only; never accept a caller-provided context.
# A later transaction still validates the actual current state independently.
static func can_purchase_any(state: Dictionary, factory_pos: Vector2i, roles: Array) -> bool:
    if roles.is_empty():
        return false
    var site: Dictionary = _purchase_site_context(state,factory_pos)
    if site.is_empty():
        return false
    var roster: Dictionary = {}
    var checked_roster := false
    for value in roles:
        if not value is String:
            continue
        var layer: String = _purchase_role_layer(state,factory_pos,site,value)
        if layer.is_empty():
            continue
        if not checked_roster:
            roster = _purchase_roster_context(state,factory_pos)
            checked_roster = true
            if roster.is_empty():
                return false
        if not roster["occupied"].has(layer):
            return true
    return false

static func _purchase_site_context(state: Dictionary, factory_pos: Vector2i) -> Dictionary:
    if not state.get("economy") is Dictionary or not state.get("terrain") is Array or not state.get("units") is Array:
        return {}
    if not state.get("faction") is int or not state.get("winner") is int:
        return {}
    var faction: int = state["faction"]
    if faction not in [0,1] or state["winner"] != -1 or not Rules.inside(factory_pos,state["terrain"]):
        return {}
    if state["units"].size() >= MAX_UNITS or not valid(state["economy"],state["terrain"]):
        return {}
    var site: Dictionary = site_at(state["economy"],factory_pos)
    if site.is_empty() or site["kind"] == "city":
        return {}
    if int(site["owner"]) != faction or int(site["produced_turn"]) == int(state["economy"]["turn"]):
        return {}
    if not Commands.same(state["economy"],site,Commands.active(state["economy"])):
        return {} # An ally builds in its own installations.
    return site

static func _purchase_role_layer(state: Dictionary, factory_pos: Vector2i, site: Dictionary, role: String) -> String:
    var price: int = cost(role)
    var faction: int = state["faction"]
    if price <= 0 or int(state["economy"]["credits"][faction]) < price:
        return ""
    var modern: bool = bool(state["economy"].get("modern",false))
    var producer: String = producer_for(role,modern)
    if modern and role in Roles.RETIRED:
        return ""
    if producer.is_empty() or str(site["kind"]) != producer or not Progression.allows(state["economy"],site,role):
        return ""
    var probe: Dictionary = Roles.make_unit("PROBE",faction,factory_pos,role)
    if probe.is_empty():
        return ""
    if Rules.movement_cost_for(str(state["terrain"][factory_pos.y][factory_pos.x]),Domains.domain(probe)) < 0:
        return ""
    return Domains.layer(probe)

static func _purchase_roster_context(state: Dictionary, factory_pos: Vector2i, stop_layer: String = "") -> Dictionary:
    var existing: Dictionary = {}
    var occupied: Dictionary = {}
    var bounds := Rect2i(Vector2i.ZERO,Rules.map_size(state["terrain"]))
    for unit in state["units"]:
        if not unit is Dictionary:
            return {}
        var uid: Variant = unit.get("id",null)
        if not uid is String or uid.is_empty() or uid.length() > 64 or existing.has(uid):
            return {}
        # Keep the exact typed roster authority, including dead ID reservations.
        if not unit.get("hp") is int or unit["hp"] < 0 or unit["hp"] > 10000:
            return {}
        if not unit.get("faction") is int or unit["faction"] not in [0,1]:
            return {}
        if not unit.get("pos") is Vector2i or not bounds.has_point(unit["pos"]):
            return {}
        if unit.has("domain") and not Domains.valid_domain(unit["domain"]):
            return {}
        existing[uid] = true
        if unit["hp"] > 0 and unit["pos"] == factory_pos:
            var layer: String = Domains.layer(unit)
            if layer == stop_layer:
                return {}
            occupied[layer] = true
    var serial: int = int(state["economy"]["next_unit"])
    while serial < 99999 and existing.has("N%d" % serial):
        serial += 1
    return {"serial":serial,"occupied":occupied} if serial < 99999 else {}

static func purchase(state: Dictionary, factory_pos: Vector2i, role: String) -> Dictionary:
    var serial: int = _purchase_serial(state,factory_pos,role)
    if serial < 1:
        return {"valid":false, "state":state.duplicate(true)}
    # Every later rejection occurs before any state mutation. Reuse the
    # detached snapshot instead of allocating a second whole battle.
    var next: Dictionary = state.duplicate(true)
    var denied := {"valid":false, "state":next}
    var side: int = int(next["faction"])
    var money: int = int(next["economy"]["credits"][side])
    var price: int = cost(role)
    var selected: Dictionary = site_at(next["economy"], factory_pos)
    if selected.is_empty():
        return denied
    var id := "N%d" % serial
    var fresh: Dictionary = Roles.make_unit(id, side, factory_pos, role)
    if fresh.is_empty():
        return denied
    if bool(next["economy"].get("modern", false)):
        Logistics.equip(fresh)
    fresh["acted"] = true
    fresh["moved"] = true
    if Commands.present(next["economy"]):
        fresh[Commands.TAG] = Commands.active(next["economy"])
    next["units"].append(fresh)
    next["economy"]["credits"][side] = money - price
    next["economy"]["next_unit"] = serial + 1
    selected["produced_turn"] = int(next["economy"]["turn"])
    if selected.kind=="shipyard":
        selected.erase("capture") # The newly launched ship blocks the pier.
    return {"valid":true, "state":next, "cost":price, "unit_id":id, "role":role}

# In-progress capture: the side that is not the owner, the points still to
# remove (at least one was removed, at least one remains) and its unit.
static func valid_capture(progress: Variant, owner: int) -> bool:
    if not progress is Dictionary or progress.size() != 3:
        return false
    if not progress.get("side") is int or progress["side"] not in [0, 1] or progress["side"] == owner:
        return false
    if not progress.get("left") is int or progress["left"] < 1 or progress["left"] >= CAPTURE_POINTS:
        return false
    return progress.get("unit") is String and not str(progress["unit"]).is_empty() and str(progress["unit"]).length() <= 64

static func valid(economy: Dictionary, terrain: Array) -> bool:
    if not Rules.valid_terrain(terrain) or not economy.get("credits") is Array or economy["credits"].size() != 2:
        return false
    for credit in economy["credits"]:
        if not credit is int or credit < 0 or credit > MAX_CREDITS:
            return false
    if not economy.get("turn") is int or economy["turn"] < 0 or economy["turn"] > 100000:
        return false
    if not economy.get("next_unit") is int or economy["next_unit"] < 1 or economy["next_unit"] > 100000:
        return false
    if not economy.get("sites") is Array or economy["sites"].is_empty() or economy["sites"].size() > site_limit(economy):
        return false
    if economy.has("modern") and not economy["modern"] is bool:
        return false
    var modern: bool = bool(economy.get("modern", false))
    if economy.has(Progression.ENABLED) and ((economy.has(CONQUEST_FIELD) and not is_district_economy(economy)) or not modern or not Progression.enabled(economy)):
        return false
    if economy.has(CONQUEST_FIELD) and (not modern or not economy[CONQUEST_FIELD] is bool or not economy[CONQUEST_FIELD]):
        return false
    if economy.has(PROFILE_FIELD) and not is_district_economy(economy):
        return false
    var unique: Dictionary = {}
    var factories := [0, 0]
    for site in economy["sites"]:
        if not site is Dictionary or not site.get("pos") is Vector2i:
            return false
        var cell: Vector2i = site["pos"]
        if not Rules.inside(cell,terrain) or unique.has(cell):
            return false
        unique[cell] = true
        if not site.get("kind") is String:
            return false
        var kind: String = site["kind"]
        if kind != "city" and kind != "factory" and (not modern or kind not in MODERN_PRODUCERS):
            return false
        var tile: String = str(terrain[cell.y][cell.x])
        if kind == "shipyard":
            if tile != "water":
                return false
        elif Rules.movement_cost(tile) < 0:
            return false
        if not site.get("owner") is int or site["owner"] not in [-1, 0, 1]:
            return false
        if not Progression.valid_site(economy,site):
            return false
        if site.has("capital") and (kind != "city" or not site["capital"] is bool):
            return false
        if site.has("capture") and not valid_capture(site["capture"], int(site["owner"])):
            return false
        if kind != "city":
            if not site.get("produced_turn") is int or site["produced_turn"] < -1 or site["produced_turn"] > economy["turn"]:
                return false
            if site["owner"] in [0,1]:
                factories[int(site["owner"])] += 1
        elif site.has(Progression.TIER):
            # A city never produces, but upgrading consumes its slot just
            # like a factory. Keep the marker across same-turn save/load.
            if not site.get("produced_turn") is int or site["produced_turn"] < 0 or site["produced_turn"] > economy["turn"]:
                return false
        elif site.has("produced_turn"):
            return false
    # Several commands only play on the maps with home cities.
    if economy.has(Commands.FIELD):
        return is_district_economy(economy) and economy[PROFILE_FIELD] == TOWNS_PROFILE and Commands.valid(economy,MAX_CREDITS)
    return true
