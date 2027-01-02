extends RefCounted

# Opt-in skirmish opening. The fixed compact scenarios keep their balanced
# layout; every other map gets its towns from ConquestLayout. No change to
# campaign, shared map codes, standard deployment, or classic save fields.
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Layout = preload("res://scripts/core/ConquestLayout.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const ROSTER_ID := 3
const START_CREDITS := 400

static func available(scenario: int, dimensions: Vector2i) -> bool:
    return compact(scenario,dimensions) or ((scenario >= 0 and scenario < Scenarios.LABELS.size() or Scenarios.uses_seed(scenario)) and not Layout.plan(dimensions).is_empty())

static func compact(scenario: int, dimensions: Vector2i) -> bool:
    return scenario >= 0 and scenario < Scenarios.LABELS.size() and dimensions == Vector2i(10,8)

# The seed also moves the towns on the maps where everything is random.
static func town_seed(scenario: int, map_seed: int) -> int:
    return map_seed if scenario == Scenarios.WORLD_SCENARIO_ID else 0

# Opening army and ledger for the chosen map; both empty when unsupported.
# "without" are the kinds of building this match leaves out.
static func deploy(scenario: int, terrain: Array, seed: int = 0, without: Array = []) -> Dictionary:
    if compact(scenario,Rules.map_size(terrain)):
        var fixed: Dictionary = economy(terrain)
        if not fixed.is_empty():
            fixed["sites"] = fixed["sites"].filter(func(site): return site["kind"] not in without)
        return {"units":units(),"economy":fixed}
    var ledger: Dictionary = towns(terrain,seed,without)
    return {"units":[] if ledger.is_empty() else town_units(terrain,seed),"economy":ledger}

# Commands per side of a format: [1,2] for one against two.
static func homes(format: String) -> Array:
    var sides: Array = Commands.FORMATS.get(format,{}).get("sides",[0,1])
    return [sides.count(0),sides.count(1)]

# Identifier of the size (Rules.SIZES) that suits how many are fighting.
static func best_size(format: String) -> int:
    var total: int = homes(format)[0]+homes(format)[1]
    return 1 if total < 4 else (4 if total == 4 else (2 if total < 7 else 5))

# Several commands need room for their home cities: medium maps take two per
# side and the largest ones four.
static func available_format(format: String, dimensions: Vector2i) -> bool:
    return format.is_empty() or (Commands.FORMATS.has(format) and Layout.fits(dimensions,homes(format)))

# Same result as deploy() for a match of several commands.
static func deploy_format(format: String, terrain: Array, all_human: bool = false, seed: int = 0, without: Array = []) -> Dictionary:
    var empty := {"units":[],"economy":{}}
    var dims: Vector2i = Rules.map_size(terrain)
    if format.is_empty() or not Rules.valid_terrain(terrain) or not available_format(format,dims):
        return empty
    var sides: Array = Commands.FORMATS[format]["sides"]
    var plan: Dictionary = Layout.deployment(terrain,homes(format),seed,without,Commands.FORMATS[format].get("free",false))
    if plan["sites"].is_empty():
        return empty
    var seats: Array = [[],[]]
    var treasuries: Array = []
    var troops: Array = []
    for command in range(sides.size()):
        var side: int = sides[command]
        var seat: int = seats[side].size()
        seats[side].append(command)
        treasuries.append(int(Layout.start_plan(dims,sides.count(side),sides.count(1-side))["credits"]))
        for cell in plan["armies"][side][seat]:
            var unit: Dictionary = Roles.make_unit("P%d_%d_%d" % [side,cell.x,cell.y],side,cell,"line")
            unit[Commands.TAG] = command
            troops.append(unit)
    for site in plan["sites"]:
        if site.has("seat"):
            site[Commands.TAG] = seats[site["owner"]][site["seat"]]
            site.erase("seat")
    var ledger := {"credits":[0,0],"turn":0,"next_unit":1,"sites":plan["sites"],"modern":true,
        Economy.CONQUEST_FIELD:true,Economy.PROFILE_FIELD:Economy.TOWNS_PROFILE}
    Commands.enroll(ledger,format,treasuries,all_human)
    if Commands.everyone_alone(ledger):
        Commands.look_owned({"units":troops,"economy":ledger,"terrain":terrain,"winner":-1},0)
    return {"units":troops,"economy":ledger} if Economy.valid(ledger,terrain) else empty

static func towns(terrain: Array, seed: int = 0, without: Array = []) -> Dictionary:
    var plan: Dictionary = Layout.plan(Rules.map_size(terrain))
    if plan.is_empty() or not Rules.valid_terrain(terrain):
        return {}
    var result := {"credits":[plan["credits"],plan["credits"]],"turn":0,"next_unit":1,
        "sites":Layout.deployment(terrain,[1,1],seed,without)["sites"],"modern":true,
        Economy.CONQUEST_FIELD:true,Economy.PROFILE_FIELD:Economy.TOWNS_PROFILE}
    return result if Economy.valid(result,terrain) else {}

static func town_units(terrain: Array, seed: int = 0) -> Array:
    var result: Array = []
    var armies: Array = Layout.deployment(terrain,[1,1],seed)["armies"]
    for faction in [0,1]:
        for i in range(armies[0][0].size()):
            var cell: Vector2i = armies[0][0][i]
            result.append(Roles.make_unit("P%d_%d_%d" % [faction,cell.x,cell.y],faction,armies[faction][0][i],"line"))
    return result

static func city_count(scenario: int, dimensions: Vector2i) -> int:
    return 12 if compact(scenario,dimensions) else 2*int(Layout.plan(dimensions).get("cities",0))

static func infantry_count(scenario: int, dimensions: Vector2i) -> int:
    return 2 if compact(scenario,dimensions) else int(Layout.plan(dimensions).get("infantry",0))

static func credits(scenario: int, dimensions: Vector2i) -> int:
    return START_CREDITS if compact(scenario,dimensions) else int(Layout.plan(dimensions).get("credits",0))

static func units() -> Array:
    var result: Array = []
    for faction in [0,1]:
        for y in [2,4]:
            result.append(Roles.make_unit("P%d_%d" % [faction,y],faction,Vector2i(1 if faction == 0 else 8,y),"line"))
    return result

static func economy(terrain: Array) -> Dictionary:
    if Rules.map_size(terrain) != Vector2i(10,8):
        return {}
    var result: Dictionary = Economy.create(terrain,true)
    if result.is_empty():
        return {}
    result["credits"] = [START_CREDITS,START_CREDITS]
    result[Economy.CONQUEST_FIELD] = true
    result[Economy.PROFILE_FIELD] = Economy.DISTRICT_PROFILE
    result["sites"] = result["sites"].filter(func(site): return site["kind"] == "factory")
    # Each capital pairs its city with an adjacent factory. Surrounding
    # neutral suburbs supply income; a central pair rewards expansion.
    _pair(result,Vector2i(1,3),"city",true)
    for cell in [Vector2i(2,3),Vector2i(3,1),Vector2i(3,4),Vector2i(3,6),Vector2i(4,5)]:
        _pair(result,cell,"city")
    _pair(result,Vector2i(3,2),"artillery_depot")
    _pair(result,Vector2i(3,5),"armor_plant")
    return result if Economy.valid(result,terrain) else {}

static func _pair(economy_data: Dictionary, cell: Vector2i, kind: String, home: bool = false) -> void:
    for side in [0,1]:
        var x: int = cell.x if side == 0 else 9-cell.x
        var site := {"kind":kind,"pos":Vector2i(x,cell.y),"owner":side if home else -1}
        if kind != "city":
            site["produced_turn"] = -1
        economy_data["sites"].append(site)
