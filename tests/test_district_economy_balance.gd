extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Layout = preload("res://scripts/core/ConquestOpening.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const PROFILES := ["old", "district100", "district125", "district80", "district100_reply", "district90", "district110"]
const WHAT_IF := {"district100":100,"district125":125,"district90":90,"district100_reply":100,"district110":110}
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var count := 0
    var args := OS.get_cmdline_user_args()
    var half_turns := 2 * clampi(int(args[1]),6,40) if args.size() >= 2 else 20
    var profiles: Array = [args[2]] if args.size() >= 3 and args[2] in PROFILES else PROFILES
    for scenario in range(4):
        if not args.is_empty() and args[0] != "all" and scenario != int(args[0]):
            continue
        for fog in [false,true]:
            for first in [0,1]:
                for profile in profiles:
                    print("DISTRICT " + JSON.stringify(_match(scenario,fog,first,profile,half_turns)))
                    count += 1
    if failures == 0:
        print("PASS district balance: %d matches" % count)
    quit(0 if failures == 0 else 1)

func _check(condition: bool, explanation: String) -> void:
    if not condition:
        failures += 1
        push_error(explanation)

func _ledger(terrain: Array, profile: String) -> Dictionary:
    var state: Dictionary = Layout.economy(terrain)
    if profile != "old":
        return state
    # Recreate the earlier independently published eight-city pilot.
    state = Economy.create(terrain,true)
    state["credits"] = [400,400]
    state[Economy.CONQUEST_FIELD] = true
    state["sites"] = state["sites"].filter(func(site): return site["kind"] in ["city","factory"])
    Layout._pair(state,Vector2i(2,3),"city")
    Layout._pair(state,Vector2i(3,6),"city")
    Layout._pair(state,Vector2i(3,2),"artillery_depot")
    Layout._pair(state,Vector2i(3,5),"armor_plant")
    return state

func _match(scenario: int, fog: bool, first: int, profile: String, half_turns: int) -> Dictionary:
    var terrain: Array = Scenarios.terrain(scenario)
    var state: Dictionary = Session.start(Layout.units(),terrain,first,fog,false,true,true,true)
    state["economy"] = _ledger(terrain,profile)
    if profile == "district100_reply":
        state["opening"]["limit"] = 1
    _check(Codec.decode(Codec.encode(state)) == state,"initial save: "+profile)
    var ever_taken: Dictionary = {}
    var neutral: Dictionary = {}
    for site in state["economy"]["sites"]:
        if site["owner"] == -1 and site["kind"] == "city":
            neutral[site["pos"]] = true
    var first_buys := [0,0]
    var bought_special := 0
    var at_six := 0
    var completed := 0
    var normalized := 0
    for half in range(half_turns):
        if state["winner"] != -1:
            break
        var side: int = state["faction"]
        if half < 2 and profile != "old":
            _check(state["economy"]["credits"][side] == 400 and state["opening"]["limit"] == (1 if half == 0 and profile == "district100_reply" else 2),"Unequal first turn")
        for _order in range(48):
            var step: Dictionary = AI.step(state)
            if not step.get("valid",false):
                break
            if step["action"] == "produce":
                var site: Dictionary = Economy.site_at(state["economy"],step["factory"])
                _check(site["owner"] == side and step["state"]["economy"]["credits"][side] == state["economy"]["credits"][side]-step["cost"],"invalid debit")
                bought_special += int(site["kind"] != "factory")
                if half < 2:
                    first_buys[side] += 1
            state = step["state"]
            if state["winner"] != -1:
                break
        if state["winner"] != -1:
            break
        var finish: Dictionary = Session.end_turn(state)
        if not finish["valid"]:
            _check(false,"Invalid phase: "+profile)
            break
        var next: Dictionary = finish["state"]
        completed += 1
        var next_payment: int = 0
        if next["winner"] == -1:
            var other: int = next["faction"]
            var earnings: int = Economy.income_for(next["economy"],other)
            if profile != "old" and half == 0:
                earnings = 0
            var bank: int = state["economy"]["credits"][other]
            _check(next["economy"]["credits"][other] == mini(Economy.MAX_CREDITS,bank+earnings),"Invalid authoritative pay")
            # One controlled what-if: same real map/orders, change only pay.
            if WHAT_IF.has(profile):
                var paying_cities := floori(float(earnings)/float(Economy.DISTRICT_CITY_INCOME))
                next["economy"]["credits"][other] = mini(Economy.MAX_CREDITS,bank+paying_cities*int(WHAT_IF[profile]))
            next_payment = next["economy"]["credits"][other]-bank
        for site in next["economy"]["sites"]:
            if site["owner"] != -1 and neutral.has(site["pos"]):
                ever_taken[site["pos"]] = true
        state = next
        # Compare after both sides completed the same number of phases;
        # exclude advance payment to the side whose next turn just opened.
        normalized = _gap(state,first) - (next_payment if state["faction"] == first else -next_payment)
        if half == 11:
            at_six = normalized
    if completed < 12:
        at_six = _gap(state,first)
    _check(Codec.decode(Codec.encode(state)) == state,"final save: "+profile)
    return {"scenario":scenario,"fog":fog,"starter":first,"profile":profile,"winner":state["winner"],
        "rounds":completed/2.0,"neutral_cities_taken":ever_taken.size(),"specialist_purchases":bought_special,
        "opening_buys":[first_buys[first],first_buys[1-first]],"delta6":at_six,"delta_final":normalized}

func _gap(state: Dictionary, first: int) -> int:
    var assets: Array = state["economy"]["credits"].duplicate()
    for unit in state["units"]:
        if unit["hp"] > 0:
            assets[unit["faction"]] += Economy.cost(unit["role"])
    return assets[first]-assets[1-first]
