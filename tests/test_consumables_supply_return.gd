extends SceneTree

const Roles = preload("res://scripts/core/UnitRoles.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Navigation = preload("res://scripts/core/SupplyNavigation.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Turns = preload("res://scripts/core/Turns.gd")

func _initialize() -> void:
    var plain: Array = Scenarios.terrain(0)
    var marine: Array = Scenarios.terrain(2)
    for role in ["fpv", "loitering", "usv"]:
        var naval: bool = role == "usv"
        var origin := Vector2i(4,3) if naval else Vector2i(1,2)
        var target := Vector2i(5,3) if naval else Vector2i(2,2)
        var drone: Dictionary = Roles.make_unit("A",0,origin,role)
        var enemy: Dictionary = Roles.make_unit("X",1,target,"frigate" if naval else "tank")
        var terrain: Array = marine if naval else plain
        var state: Dictionary = Session.start([drone,enemy],terrain,0,false,false,true,true)
        var before: Dictionary = state.duplicate(true)
        assert(Hints.for_unit(state,"A")["attacks"].has(target))
        var strike: Dictionary = Session.attack(state,"A","X")
        assert(strike["valid"] and str(strike.get("consumed_unit_id", "")) == "A")
        assert(int(strike["state"]["units"][0]["hp"]) == 0)
        assert(int(strike["state"]["units"][1]["hp"]) < int(before["units"][1]["hp"]))
        assert(int(strike["state"]["units"][1]["hp"]) > 0)
        assert(strike["state"]["winner"] == 1) # No other friendly units survive.
        assert(Codec.decode(Codec.encode(strike["state"])) == strike["state"])
        assert(state == before)
        # With no purchase available the scripted sacrifice remains legal.
        var broke: Dictionary = state.duplicate(true)
        broke["economy"]["credits"][0] = 0
        var computer: Dictionary = AI.step(broke)
        assert(computer["valid"] and computer["action"] == "attack")
        assert(str(computer.get("consumed_unit_id", "")) == "A")
        assert(computer["state"]["units"][0]["hp"] == 0)
        assert(computer["state"]["winner"] == 1)
        _check_last_platform(drone, enemy, terrain)
        assert(not Session.attack(strike["state"],"A","X")["valid"])
        var invalid: Dictionary = Session.start([drone,enemy],terrain,1,false,false,true,true)
        assert(not Session.attack(invalid,"A","X")["valid"])
        assert(invalid["units"][0]["hp"] == before["units"][0]["hp"])

    # Reusable armed drones do not vanish; ammunition is still expended.
    var ucav: Dictionary = Roles.make_unit("A",0,Vector2i(1,2),"ucav")
    var rival: Dictionary = Roles.make_unit("X",1,Vector2i(2,2),"tank")
    var reusable: Dictionary = Session.start([ucav,rival],plain,0,false,false,true,true)
    var shot: Dictionary = Session.attack(reusable,"A","X")
    assert(shot["valid"] and not shot.has("consumed_unit_id"))
    assert(int(shot["state"]["units"][0]["hp"]) == int(reusable["units"][0]["hp"]))
    assert(int(shot["state"]["units"][0]["ammo"]) == Logistics.ammo_capacity("ucav") - 1)

    # Returning is based on entire path fuel, not just this turn's move points.
    var tank: Dictionary = Roles.make_unit("T",0,Vector2i(6,1),"tank")
    rival = Roles.make_unit("X",1,Vector2i(8,4),"line")
    var field: Dictionary = Session.start([tank,rival],plain,0,false,false,true,true)
    field["units"][0]["ammo"] = 0
    field["units"][0]["fuel"] = 7
    var old: Dictionary = field.duplicate(true)
    var action: Dictionary = AI.step(field)
    assert(action["valid"] and action["action"] == "move" and action["reason"] == "resupply_return")
    assert(action["destination"] == Vector2i(2,1))
    assert(int(action["state"]["units"][0]["fuel"]) == 3)
    assert(field == old)
    var next_turn: Dictionary = action["state"].duplicate(true)
    next_turn["units"] = Turns.begin_turn(next_turn["units"],0)
    var final_leg: Dictionary = AI.step(next_turn)
    assert(final_leg["valid"] and final_leg["reason"] == "resupply_return")
    assert(final_leg["destination"] == Vector2i(0,1))
    var ready: Dictionary = final_leg["state"].duplicate(true)
    ready["units"] = Turns.begin_turn(ready["units"],0)
    var reloaded: Dictionary = AI.step(ready)
    assert(reloaded["valid"] and reloaded["action"] == "resupply")
    assert(reloaded["state"]["units"][0]["ammo"] > 0)
    assert(Codec.decode(Codec.encode(reloaded["state"])) == reloaded["state"])

    var impossible: Dictionary = field.duplicate(true)
    impossible["units"][0]["fuel"] = 2
    assert(not Navigation.plan(impossible,Visibility.observed_state(impossible,0),impossible["units"][0])["valid"])
    impossible["economy"]["credits"][0] = 0
    assert(not Navigation.plan(impossible,Visibility.observed_state(impossible,0),impossible["units"][0])["valid"])

    # Air routes may only use explored cells; the AI cannot inspect invisible
    # enemy positions/health to change an otherwise identical retreat decision.
    var flyer: Dictionary = Roles.make_unit("H",0,Vector2i(4,6),"fighter")
    rival = Roles.make_unit("X",1,Vector2i(8,1),"line")
    var fog: Dictionary = Session.start([flyer,rival],plain,0,true,false,true,true)
    fog["units"][0]["fuel"] = 5
    fog["units"][0]["ammo"] = 0
    var first: Dictionary = AI.step(fog)
    assert(first["valid"] and first.get("reason", "") == "resupply_return")
    assert(first["destination"] == Vector2i(0,6))
    var masked: Dictionary = fog.duplicate(true)
    masked["units"][1]["pos"] = Vector2i(7,0)
    masked["units"][1]["hp"] = 1
    var altered: Dictionary = AI.step(masked)
    assert(altered.get("reason","") == "resupply_return")
    assert(altered["destination"] == first["destination"])

    _check_submarine_return_reserve()
    _check_long_submarine_return()
    _check_legacy_truck_dispatch()
    print("PASS one-use drones and supply return: three expendables, reusable UCAV, two-leg routing, fuel reserve and fog")
    quit(0)

# A submarine pays two fuel points per intermediate own end-turn, not
# at the friendly shipyard. The fog-limited first leg changes that count.
func _check_submarine_return_reserve() -> void:
    var map: Array = []
    for y in range(8):
        var row: Array = []
        row.resize(10)
        row.fill("water" if y == 0 else "plain")
        map.append(row)
    var checked := 0
    for side in [0,1]:
        for fog in [false,true]:
            for distance in [6,8]:
                var port := Vector2i(0 if side == 0 else 9,0)
                var direction: int = 1 if side == 0 else -1
                var origin := port+Vector2i(direction*distance,0)
                var army: Array = [
                    Roles.make_unit("S",side,origin,"submarine"),
                    Roles.make_unit("E",1-side,Vector2i(5,7),"line")
                ]
                var state: Dictionary = Session.start(army,map,side,fog,false,true,true)
                # Previously surveyed sea lanes may be navigated, but each
                # committed movement endpoint must still be currently visible.
                if fog:
                    var explored: Array[Vector2i] = []
                    for x in range(10):
                        explored.append(Vector2i(x,0))
                    state["explored"][str(side)] = explored
                    state = Visibility.update_exploration(state)
                var legs: int = 3 if fog and distance == 8 else 2
                var exact_fuel: int = distance+2*(legs-1)
                state["units"][0]["ammo"] = 0
                state["units"][0]["fuel"] = exact_fuel
                var short: Dictionary = state.duplicate(true)
                short["units"][0]["fuel"] -= 1
                assert(not Navigation.plan(short,Visibility.observed_state(short,side),short["units"][0])["valid"])
                var original: Dictionary = state.duplicate(true)
                var sailed := 0
                while state["units"][0]["pos"] != port and sailed < 4:
                    var before: Dictionary = state.duplicate(true)
                    var plan: Dictionary = Navigation.plan(state,Visibility.observed_state(state,side),state["units"][0])
                    assert(plan["valid"] and plan["site"] == port)
                    var move: Dictionary = Session.move(state,"S",plan["destination"])
                    assert(move["valid"] and state == before)
                    state = Codec.decode(Codec.encode(move["state"]))
                    assert(state == move["state"])
                    sailed += 1
                    if state["units"][0]["pos"] != port:
                        var fuel: int = state["units"][0]["fuel"]
                        var reply: Dictionary = Session.end_turn(state)
                        assert(reply["valid"] and reply["state"]["units"][0]["fuel"] == fuel-2)
                        var ready: Dictionary = Session.end_turn(reply["state"])
                        assert(ready["valid"] and ready["state"]["faction"] == side)
                        state = ready["state"]
                assert(sailed == legs and state["units"][0]["pos"] == port)
                assert(state["units"][0]["fuel"] == 0 and state["units"][0]["hp"] == original["units"][0]["hp"])
                var service: Dictionary = Session.resupply(state,"S")
                assert(service["valid"] and service["source_kind"] == "base" and service["state"]["units"][0]["fuel"] > 0)
                assert(Codec.decode(Codec.encode(service["state"])) == service["state"])
                checked += 1
    assert(checked == 8)
    print("PASS submarine return reserve: 8 exact-budget routes and 8 insufficient-fuel rejections")

# Legacy equipped trucks have the same dispatch eligibility as a modern
# full truck. They materialize the finite cargo only on actual delivery.
func _check_legacy_truck_dispatch() -> void:
    var map: Array = []
    for y in range(8):
        var row: Array = []
        row.resize(10)
        row.fill("plain")
        map.append(row)
    var checked := 0
    for side in [0,1]:
        var x: int = 1 if side == 0 else 8
        var dx: int = 1 if side == 0 else -1
        for fog in [false,true]:
            for weather in ["clear","snow"]:
                var state: Dictionary = Session.start([
                    Roles.make_unit("T",side,Vector2i(x+3*dx,3),"tank"),
                    Roles.make_unit("L",side,Vector2i(x,3),"logistics"),
                    Roles.make_unit("E",1-side,Vector2i(9-x,7),"line")
                ],map,side,fog,false,true,true,false,weather)
                state["units"][0]["ammo"] = 0
                state["units"][0]["fuel"] = 0
                var normal: Dictionary = state.duplicate(true)
                for key in ["supply_ammo","supply_fuel","supply_used"]:
                    state["units"][1].erase(key)
                state = Codec.decode(Codec.encode(state))
                assert(not state.is_empty())
                var before: Dictionary = state.duplicate(true)
                var observed: Dictionary = Visibility.observed_state(state,side)
                var expected: Dictionary = Navigation.plan_truck_delivery(normal,Visibility.observed_state(normal,side),normal["units"][1])
                var planned: Dictionary = Navigation.plan_truck_delivery(state,observed,state["units"][1])
                assert(planned["valid"] and planned == expected and planned["recipient_id"] == "T")
                assert(state == before)
                var dispatch: Dictionary = AI.step(state)
                assert(dispatch["valid"] and dispatch["action"] == "move" and dispatch["reason"] == "field_supply")
                assert(dispatch["unit_id"] == "L" and dispatch["destination"] == planned["destination"])
                var moved: Dictionary = Codec.decode(Codec.encode(dispatch["state"]))
                assert(moved == dispatch["state"] and not moved["units"][1].has("supply_ammo"))
                var supplied: Dictionary = Session.resupply(moved,"T")
                assert(supplied["valid"] and supplied["source_id"] == "L" and supplied["cost"] == 0)
                assert(supplied["state"]["units"][1]["supply_ammo"]+supplied["ammo"] == Logistics.TRUCK_AMMO_CAP)
                assert(supplied["state"]["units"][1]["supply_fuel"]+supplied["fuel"] == Logistics.TRUCK_FUEL_CAP)
                assert(Codec.decode(Codec.encode(supplied["state"])) == supplied["state"])
                for variant in ["unequipped","partial","used"]:
                    var bad: Dictionary = state.duplicate(true)
                    match variant:
                        "unequipped":
                            bad["units"][1].erase("ammo")
                            bad["units"][1].erase("fuel")
                        "partial":
                            bad["units"][1]["supply_ammo"] = 5
                        "used":
                            bad["units"][1]["supply_ammo"] = 5
                            bad["units"][1]["supply_fuel"] = 20
                            bad["units"][1]["supply_used"] = true
                    var frozen: Dictionary = bad.duplicate(true)
                    assert(not Navigation.plan_truck_delivery(bad,Visibility.observed_state(bad,side),bad["units"][1])["valid"])
                    assert(bad == frozen)
                checked += 1
    assert(checked == 8)
    print("PASS legacy truck dispatch: 8 equivalent routes and deliveries, 24 rejected sources")

# A lone submarine on a surveyed sea lane can spend at most its sight
# radius of displacement per fog-limited turn. Allied observers restore
# the ordinary four-cell movement allowance when they cover the lane.
func _check_long_submarine_return() -> void:
    var checked := 0
    for dims in [Vector2i(24,18),Vector2i(40,30)]:
        var map: Array = []
        for y in range(dims.y):
            var row: Array = []
            row.resize(dims.x)
            row.fill("water" if y == 0 else "plain")
            map.append(row)
        for side in [0,1]:
            var direction: int = 1 if side == 0 else -1
            var port := Vector2i(0 if side == 0 else dims.x-1,0)
            for variant in [[13,false,false],[16,false,false],[13,true,false],[16,true,false],[13,true,true]]:
                var distance: int = variant[0]
                var fog: bool = variant[1]
                var supported: bool = variant[2]
                var origin := port+Vector2i(direction*distance,0)
                var army: Array = [
                    Roles.make_unit("S",side,origin,"submarine"),
                    Roles.make_unit("E",1-side,Vector2i(dims.x/2,dims.y-1),"line")
                ]
                if supported:
                    var observer: Dictionary = Roles.make_unit("O",side,port+Vector2i(direction*6,1),"line")
                    observer["vision"] = 8
                    army.append(observer)
                var state: Dictionary = Session.start(army,map,side,fog,false,true,true)
                assert(state.has("economy"))
                if fog:
                    var explored: Array[Vector2i] = []
                    for x in range(dims.x):
                        explored.append(Vector2i(x,0))
                    state["explored"][str(side)] = explored
                    state = Visibility.update_exploration(state)
                # Alone in fog each leg ends inside the submarine's own sight
                # (3); since #1857 F2 the owned port is a sight source too, so
                # the final leg reaches it from anywhere within one move (4).
                var legs: int = 1+ceili(float(maxi(0,distance-4))/3.0) if fog and not supported else ceili(float(distance)/4.0)
                var exact_fuel: int = distance+2*(legs-1)
                state["units"][0]["ammo"] = 0
                state["units"][0]["fuel"] = exact_fuel
                var insufficient: Dictionary = state.duplicate(true)
                insufficient["units"][0]["fuel"] -= 1
                assert(not Navigation.plan(insufficient,Visibility.observed_state(insufficient,side),insufficient["units"][0])["valid"])
                var original_hp: int = state["units"][0]["hp"]
                for leg in range(legs):
                    var frozen: Dictionary = state.duplicate(true)
                    var plan: Dictionary = Navigation.plan(state,Visibility.observed_state(state,side),state["units"][0])
                    assert(plan["valid"] and plan["site"] == port)
                    var move: Dictionary = Session.move(state,"S",plan["destination"])
                    assert(move["valid"] and state == frozen)
                    state = Codec.decode(Codec.encode(move["state"]))
                    assert(state == move["state"])
                    if leg < legs-1:
                        assert(state["units"][0]["pos"] != port)
                        var remaining: int = state["units"][0]["fuel"]
                        var other: Dictionary = Session.end_turn(state)
                        assert(other["valid"] and other["state"]["units"][0]["fuel"] == remaining-2)
                        var own: Dictionary = Session.end_turn(other["state"])
                        assert(own["valid"] and own["state"]["faction"] == side)
                        state = Codec.decode(Codec.encode(own["state"]))
                        assert(state == own["state"])
                assert(state["units"][0]["pos"] == port and state["units"][0]["fuel"] == 0)
                assert(state["units"][0]["hp"] == original_hp)
                var service: Dictionary = Session.resupply(state,"S")
                assert(service["valid"] and service["source_kind"] == "base")
                assert(Codec.decode(Codec.encode(service["state"])) == service["state"])
                checked += 1
    assert(checked == 20)
    print("PASS long submarine return: 20 exact routes and 20 insufficient-fuel rejections, including allied sight")


# Buying a real reserve first keeps the last one-way attacker from forfeiting
# the match. A newly produced unit has already acted but still counts as alive.
func _check_last_platform(drone: Dictionary, enemy: Dictionary, terrain: Array) -> void:
    for side in [0,1]:
        for fog in [false,true]:
            for lethal in [false,true]:
                var army := [drone.duplicate(true),enemy.duplicate(true),
                    Roles.make_unit("dead",side,Vector2i(1,1),"line")]
                army[0]["faction"] = side
                army[1]["faction"] = 1-side
                army[2]["hp"] = 0
                if lethal:
                    army[1]["hp"] = 1
                var state := Session.start(army,terrain,side,fog,false,true,true)
                var before := state.duplicate(true)
                var purchase := AI.step(state)
                assert(purchase.get("action") == "produce")
                assert(purchase["state"] == Session.purchase(state,purchase["factory"],purchase["role"])["state"])
                assert(purchase["state"]["units"].back()["acted"])
                assert(state == before)
                var resumed := Codec.decode(Codec.encode(purchase["state"]))
                assert(resumed == purchase["state"])
                var strike := AI.step(resumed)
                assert(strike.get("consumed_unit_id") == "A")
                assert(strike["state"] == Session.attack(resumed,"A","X")["state"])
                assert(strike["state"]["winner"] == (side if lethal else -1))
                if lethal:
                    # Manual mutual elimination is unchanged. The AI avoids
                    # leaving an empty board with no winner and no survivors.
                    var unsupported := Session.start(army,terrain,side,fog)
                    var mutual := Session.attack(unsupported,"A","X")
                    assert(mutual["valid"] and mutual["state"]["winner"] == -1)
                    assert(Turns.winner(mutual["state"]["units"]) == -1)
                    assert(not AI.step(unsupported)["valid"])
                var limited := Session.start(army,terrain,side,fog,false,true,true,true)
                var opening := AI.step(limited)
                assert(opening.get("action") == "produce")
                assert(not AI.step(opening["state"])["valid"])
