extends SceneTree

const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Progress = preload("res://scripts/core/FacilityProgression.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    for side in [0,1]:
        for fog in [false,true]:
            _verify(side,fog)
    print("PASS facility progression: mirrored levels I–III, exact costs, queue, capture/recapture, codec, invalid saves and legacy")
    quit(0)

func _verify(side: int, fog: bool) -> void:
    var terrain: Array = Scenarios.terrain(0)
    var army: Array = Roles.modern_armies(true)
    var depot := Vector2i(0 if side == 0 else 9,5)
    var rival := Vector2i(9-depot.x,5)
    var legacy: Dictionary = Session.start(army,terrain,side,fog,false,true,true,true)
    var start: Dictionary = Session.start(army,terrain,side,fog,false,true,true,true,"clear",false,true)
    assert(Codec.decode(Codec.encode(legacy)) == legacy and Codec.decode(Codec.encode(start)) == start)
    assert(Economy.can_purchase(legacy,depot,"mlrs") and not Session.upgrade_facility(legacy,depot)["valid"])
    assert(Economy.can_purchase(start,depot,"artillery"))
    assert(not Economy.can_purchase_any(start,depot,["spg","sam","mlrs"]))
    assert(not Session.purchase(start,depot,"mlrs")["valid"])
    assert(not Session.upgrade_facility(start,rival)["valid"])
    assert(not Session.upgrade_facility(start,Vector2i(3,4))["valid"])
    var poor: Dictionary = start.duplicate(true)
    poor["economy"]["credits"][side] = 549
    var reject: Dictionary = Session.upgrade_facility(poor,depot)
    assert(not reject["valid"] and reject["state"] == poor)
    var occupied_queue: Dictionary = Session.purchase(start,depot,"artillery")
    assert(occupied_queue["valid"] and not Session.upgrade_facility(occupied_queue["state"],depot)["valid"])
    var limited: Dictionary = start.duplicate(true)
    limited["opening"]["used"] = limited["opening"]["limit"]
    assert(not Session.upgrade_facility(limited,depot)["valid"])
    var result: Dictionary = Session.upgrade_facility(start,depot)
    assert(result["valid"] and result["cost"] == 550 and result["tier"] == "II")
    var state: Dictionary = result["state"]
    assert(state["economy"]["credits"][side] == 1950 and start["economy"]["credits"][side] == 2500)
    assert(Opening.remaining(state) == Opening.remaining(start)-1)
    assert(Codec.decode(Codec.encode(state)) == state)
    assert(not Session.purchase(state,depot,"spg")["valid"] and not Session.upgrade_facility(state,depot)["valid"])
    state = _pass(_pass(state))
    assert(Economy.can_purchase_any(state,depot,["spg","sam"]) and not Economy.can_purchase(state,depot,"mlrs"))
    var self_buy: Dictionary = Session.purchase(state,depot,"sam")
    assert(self_buy["valid"] and not Session.upgrade_facility(self_buy["state"],depot)["valid"])
    var before: int = state["economy"]["credits"][side]
    result = Session.upgrade_facility(state,depot)
    assert(result["valid"] and result["cost"] == 950 and result["tier"] == "III")
    state = result["state"]
    assert(state["economy"]["credits"][side] == before-950)
    assert(not Economy.can_purchase(state,depot,"mlrs"))
    state = _pass(_pass(state))
    assert(Economy.can_purchase(state,depot,"mlrs"))
    assert(not Session.upgrade_facility(state,depot)["valid"])
    assert(Session.purchase(state,depot,"mlrs")["valid"])
    assert(Codec.decode(Codec.encode(state)) == state)
    var own_sight: Dictionary = Visibility.observed_state(state,side)
    var enemy_sight: Dictionary = Visibility.observed_state(state,1-side)
    assert(Economy.site_at(own_sight["economy"],depot)[Progress.TIER] == "III")
    assert(Economy.site_at(enemy_sight["economy"],depot).has(Progress.TIER) != fog)
    assert(Economy.site_at(state["economy"],depot)[Progress.TIER] == "III")
    for bogus in [1,[],{},true,"I","IV"]:
        var invalid: Dictionary = state.duplicate(true)
        Economy.site_at(invalid["economy"],depot)[Progress.TIER] = bogus
        assert(Codec.encode(invalid).is_empty())
    var missing_policy: Dictionary = state.duplicate(true)
    missing_policy["economy"].erase(Progress.ENABLED)
    assert(Codec.encode(missing_policy).is_empty())
    var invalid_owner: Dictionary = state.duplicate(true)
    Economy.site_at(invalid_owner["economy"],depot)["owner"] = -1
    assert(Codec.encode(invalid_owner).is_empty())

    # Scripted position, actual end-turn capture. The next owner inherits
    # the base at I, and recapturing cannot revive the old tier.
    var enemy_turn: Dictionary = _pass(state)
    for unit in enemy_turn["units"]:
        if unit["faction"] == 1-side and unit["role"] == "line":
            unit["pos"] = depot
            break
    var partial: Dictionary = _pass(enemy_turn)
    assert(Economy.site_at(partial.economy,depot)[Progress.TIER]=="III")
    var captured: Dictionary = _pass(_pass(partial))
    assert(Economy.site_at(captured["economy"],depot)["owner"] == 1-side)
    assert(not Economy.site_at(captured["economy"],depot).has(Progress.TIER))
    assert(Codec.decode(Codec.encode(captured)) == captured)
    for unit in captured["units"]:
        if unit["faction"] == 1-side and unit["pos"] == depot:
            unit["pos"] = Vector2i(1 if side==0 else 8,6)
        elif unit["faction"] == side and unit["role"] == "line":
            unit["pos"] = depot
    var taken_back: Dictionary = _pass(captured)
    var again: Dictionary = _pass(_pass(_pass(taken_back)))
    assert(Economy.site_at(again["economy"],depot)["owner"] == side)
    assert(not Economy.can_purchase(again,depot,"mlrs"))
    assert(not Economy.site_at(again["economy"],depot).has(Progress.TIER))

func _pass(state: Dictionary) -> Dictionary:
    var result: Dictionary = Session.end_turn(state)
    assert(result["valid"])
    return result["state"]
