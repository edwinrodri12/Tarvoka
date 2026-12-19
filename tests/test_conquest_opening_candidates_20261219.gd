extends SceneTree

# Scope: scenario fixtures for comparative balance, not global rule changes.
const Session = preload("res://scripts/core/BattleSession.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const HALF_TURNS := 12
const LOW_INCOME := 125
const LOW_TREASURY := 400
const PROFILES := ["actual", "infantry", "cities_250", "cities", "strategic"]

var failures: int = 0

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    _probe_empty_start()
    for map_id in [0, 2, 3]:
        for fog in [false, true]:
            for profile in PROFILES:
                for first in [0, 1]:
                    var result: Dictionary = _game(map_id, fog, profile, first)
                    print("CONQUEST_MATCH " + JSON.stringify(result))
    if failures == 0:
        print("PASS conquest comparison: 60 matches; capture, income, purchases and save validation")
    quit(0 if failures == 0 else 1)

func _check(condition: bool, message: String) -> void:
    if not condition:
        failures += 1
        push_error(message)

func _probe_empty_start() -> void:
    var terrain: Array = Scenarios.terrain(0)
    var empty: Dictionary = Session.start([], terrain, 0, false, false, true, true, true)
    _check(Codec.encode(empty).is_empty(), "Zero-unit opening evidence changed: retest without fixture")
    var recruit: Dictionary = Session.purchase(empty,Vector2i(0,3),"line")
    _check(recruit["valid"] and Codec.encode(recruit["state"]).is_empty(),
        "First recruit can now save without opposing units: retest")
    var lone: Dictionary = Session.start([Roles.make_unit("A",0,Vector2i(1,1),"line")],terrain,0,false,false,true,true,true)
    _check(lone["winner"] == 0, "One-sided unit roster no longer awards automatic victory: retest")
    print("EMPTY_OPENING blocked: cannot save before or after the first recruit; one-sided roster wins immediately")

func _mirrored_pair(econ: Dictionary, cell: Vector2i, kind: String) -> void:
    for x in [cell.x, 9-cell.x]:
        var site := {"kind":kind, "pos":Vector2i(x,cell.y), "owner":-1}
        if kind != "city":
            site["produced_turn"] = -1
        econ["sites"].append(site)

func _game(map_id: int, fog: bool, profile: String, first: int) -> Dictionary:
    var terrain: Array = Scenarios.terrain(map_id)
    var units: Array = Roles.modern_armies(true)
    if profile != "actual":
        units = []
        for faction in [0,1]:
            for y in [2,4]:
                units.append(Roles.make_unit("P%d_%d" % [faction,y],faction,Vector2i(1 if faction == 0 else 8,y),"line"))
    var state: Dictionary = Session.start(units,terrain,first,fog,false,true,true,true)
    var econ: Dictionary = state["economy"]
    var cheap: bool = profile in ["cities","strategic"]
    if profile != "actual":
        econ["credits"] = [LOW_TREASURY, LOW_TREASURY]
    if profile != "actual":
        # Keep the validated 16-site limit, while reserving specialist
        # air and drone facilities for the established deployment profile.
        econ["sites"] = econ["sites"].filter(func(site): return site["kind"] not in ["airbase","drone_center"])
    if profile in ["cities_250","cities","strategic"]:
        # One owned + three neutral cities on each side. A team securing its
        # half receives 500/turn, same as a half secured on the default map.
        _mirrored_pair(econ,Vector2i(2,3),"city")
        _mirrored_pair(econ,Vector2i(3,6),"city")
    if profile == "strategic":
        # Keep infantry factories operational on both sides. Move armor/
        # artillery into neutral sites; don't add new site types or powers.
        econ["sites"] = econ["sites"].filter(func(site): return site["kind"] in ["city","factory"])
        _mirrored_pair(econ,Vector2i(3,2),"artillery_depot")
        _mirrored_pair(econ,Vector2i(3,5),"armor_plant")
    _check(Economy.valid(econ,terrain) and Codec.decode(Codec.encode(state)) == state, "Invalid initial fixture " + profile)
    var initial_sites: Dictionary = {}
    for site in econ["sites"]:
        initial_sites[site["pos"]] = site["owner"]
    var buys: Array = [0,0]
    var spent: Array = [0,0]
    var city_capture_actions: int = 0
    var strategic_captures: int = 0
    var strategic_purchases: int = 0
    var first_full_round_buy: Array = [0,0]
    var income_delta_at: Array = []
    var captured_unique: Dictionary = {}
    for half in range(HALF_TURNS):
        if state["winner"] != -1:
            break
        var side: int = state["faction"]
        for n in range(48):
            var step: Dictionary = AI.step(state)
            if not step.get("valid",false):
                break
            if step["action"] == "produce":
                var price: int = step["cost"]
                var site: Dictionary = Economy.site_at(state["economy"],step["factory"])
                var new_state: Dictionary = step["state"]
                _check(site["owner"] == side and new_state["economy"]["credits"][side] == state["economy"]["credits"][side] - price, "Production authority mismatch")
                buys[side] += 1
                spent[side] += price
                if half < 2:
                    first_full_round_buy[side] += 1
                if profile == "strategic" and site["kind"] != "factory":
                    strategic_purchases += 1
            state = step["state"]
            if state["winner"] != -1:
                break
        if state["winner"] != -1:
            break
        var ended: Dictionary = Session.end_turn(state)
        if not ended["valid"]:
            _check(false, "Failed handoff")
            break
        var next: Dictionary = ended["state"]
        if next["winner"] != -1:
            state = next
            break
        var next_side: int = next["faction"]
        for site in next["economy"]["sites"]:
            var prev: Dictionary = Economy.site_at(state["economy"],site["pos"])
            if prev["owner"] != site["owner"]:
                if site["kind"] == "city":
                    city_capture_actions += 1
                    if initial_sites[site["pos"]] == -1:
                        captured_unique[site["pos"]] = true
                elif site["kind"] != "factory":
                    strategic_captures += 1
        var before: int = state["economy"]["credits"][next_side]
        var count_next: int = _cities(next,next_side)
        _check(next["economy"]["credits"][next_side] == mini(Economy.MAX_CREDITS,before + count_next * Economy.MODERN_CITY_INCOME),"Income authority mismatch")
        # Fixture only: replace the engine's income receipt immediately,
        # while retaining the actual capture, purchasing, turns and AI.
        if cheap:
            next["economy"]["credits"][next_side] = mini(Economy.MAX_CREDITS,before + count_next * LOW_INCOME)
        state = next
        if half % 2 == 1:
            income_delta_at.append((_cities(state,first)-_cities(state,1-first)) * (LOW_INCOME if cheap else Economy.MODERN_CITY_INCOME))
    _check(Codec.decode(Codec.encode(state)) == state, "Invalid final save " + profile)
    var value: Array = state["economy"]["credits"].duplicate()
    for unit in state["units"]:
        if unit["hp"] > 0:
            value[unit["faction"]] += Economy.cost(unit["role"])
    return {"map":map_id, "fog":fog,"profile":profile,"first":first,"winner":state["winner"],
        "neutral_cities_taken":captured_unique.size(),"city_capture_actions":city_capture_actions,
        "strategic_captures":strategic_captures,"strategic_purchases":strategic_purchases,
        "opening_buys":first_full_round_buy[first],"response_buys":first_full_round_buy[1-first],
        "buy_total":buys[0]+buys[1],"spent_total":spent[0]+spent[1],
        "income_deltas_by_round":income_delta_at,"first_material_delta":value[first]-value[1-first]}

func _cities(state: Dictionary, side: int) -> int:
    var n: int = 0
    for site in state["economy"]["sites"]:
        n += int(site["kind"] == "city" and site["owner"] == side)
    return n
