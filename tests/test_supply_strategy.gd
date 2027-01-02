extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Strategy = preload("res://scripts/core/SupplyStrategy.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Navigation = preload("res://scripts/core/SupplyNavigation.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")

func _initialize() -> void:
    var tank: Dictionary = Roles.make_unit("T",0,Vector2i(1,1),"tank")
    var enemy: Dictionary = Roles.make_unit("E",1,Vector2i(9,7),"line")
    var state: Dictionary = Session.start([tank,enemy],Scenarios.terrain(0),0,false,false,true,true)
    # The truck leaves the workshop at (0,1): keep the tank a short trip away.
    state["units"][0]["pos"] = Vector2i(1,3)
    state["units"][0]["fuel"] = 0
    state["units"][0]["ammo"] = 0
    var before: Dictionary = state.duplicate(true)
    var pressure: Dictionary = Strategy.assess(Visibility.observed_state(state,0),0)
    assert(pressure["ground_critical"] == 1 and pressure["air_sea_critical"] == 0)
    assert(pressure["need_truck"] and pressure["reserve"] == Strategy.REARM_RESERVE)
    assert(Strategy.can_spend_on_recruitment(state,0,"logistics",300,pressure))
    var first: Dictionary = AI.step(state)
    assert(first["valid"] and first["action"] == "produce" and first["role"] == "logistics")
    assert(first["cost"] == 300 and first["reason"] == "modern_reinforce")
    assert(state == before)
    var built: Dictionary = first["state"]
    assert(built["economy"]["credits"][0] == 2200)
    assert(built["units"].back()["role"] == "logistics")
    assert(built["units"].back()["supply_ammo"] == Logistics.TRUCK_AMMO_CAP)
    assert(Codec.decode(Codec.encode(built)) == built)

    # A purchase consumes the factory action; the truck takes its next
    # faction turn to reach the stalled armor and delivers with no double fee.
    var enemy_phase: Dictionary = Session.end_turn(built)
    assert(enemy_phase["valid"])
    var own_phase: Dictionary = Session.end_turn(enemy_phase["state"])
    assert(own_phase["valid"] and own_phase["state"]["faction"] == 0)
    var return_state: Dictionary = own_phase["state"]
    var dispatch: Dictionary = AI.step(return_state)
    assert(dispatch["valid"] and dispatch["action"] == "move" and dispatch["reason"] == "field_supply")
    assert(dispatch["unit_id"] == str(built["units"].back()["id"]))
    # Two staging cells are equally close to the workshop (0,1): (1,2) and
    # (0,3), both two plain movement points. The Y-first tie selects (1,2).
    assert(dispatch["destination"] == Vector2i(1,2))
    var planned: Dictionary = Navigation.plan_truck_delivery(return_state,Visibility.observed_state(return_state,0),return_state["units"].back())
    assert(planned["valid"] and planned["destination"] == Vector2i(1,2))
    assert(planned["recipient_id"] == "T" and planned["total_cost"] == 2 and planned["remaining_cost"] == 0)
    var replay: Dictionary = Session.move(return_state,dispatch["unit_id"],Vector2i(1,2))
    assert(replay["valid"] and replay["state"] == dispatch["state"])
    # Session exposes persistent state, not the internal MoveActions cost.
    assert(return_state["units"].back()["fuel"]-replay["state"]["units"].back()["fuel"] == 2)
    var supplied: Dictionary = AI.step(dispatch["state"])
    assert(supplied["valid"] and supplied["action"] == "resupply" and supplied["cost"] == 0)
    assert(supplied["unit_id"] == "T" and supplied["source_kind"] == "truck")
    assert(supplied["state"]["units"][0]["fuel"] == Logistics.fuel_capacity("tank"))
    assert(supplied["state"]["units"][0]["ammo"] == Logistics.ammo_capacity("tank"))
    assert(supplied["state"]["economy"]["credits"][0] == dispatch["state"]["economy"]["credits"][0])
    assert(Codec.decode(Codec.encode(supplied["state"])) == supplied["state"])

    # Preserve a real emergency budget if too poor to purchase a rescue.
    var poor: Dictionary = state.duplicate(true)
    poor["economy"]["credits"][0] = 210
    var poor_strategy: Dictionary = Strategy.assess(Visibility.observed_state(poor,0),0)
    assert(not Strategy.can_spend_on_recruitment(poor,0,"scout",150,poor_strategy))
    assert(not Strategy.can_spend_on_recruitment(poor,0,"logistics",300,poor_strategy))
    var affordable: Dictionary = state.duplicate(true)
    affordable["economy"]["credits"][0] = 320
    assert(Strategy.can_spend_on_recruitment(affordable,0,"logistics",300,poor_strategy))
    assert(not Strategy.can_spend_on_recruitment(affordable,0,"scout",250,poor_strategy))
    var low_money: Dictionary = AI.step(poor)
    assert(not low_money.get("valid",false) or low_money.get("action","") != "produce")

    # Healthy units do not reserve cash or trigger gratuitous supply trucks.
    var healthy: Dictionary = Session.start([tank,enemy],Scenarios.terrain(0),0,false,false,true,true)
    var calm: Dictionary = Strategy.assess(Visibility.observed_state(healthy,0),0)
    assert(calm["reserve"] == 0 and not calm["need_truck"])
    assert(Strategy.can_spend_on_recruitment(healthy,0,"scout",150,calm))

    # Enemy details that are invisible under fog cannot change supply policy.
    var mist: Dictionary = Session.start([tank,enemy],Scenarios.terrain(0),0,true,false,true,true)
    mist["units"][0]["fuel"] = 0
    var masked: Dictionary = mist.duplicate(true)
    masked["units"][1]["pos"] = Vector2i(8,7)
    masked["units"][1]["hp"] = 1
    assert(not Visibility.is_unit_visible(mist,0,"E"))
    assert(not Visibility.is_unit_visible(masked,0,"E"))
    assert(Strategy.assess(Visibility.observed_state(mist,0),0) == Strategy.assess(Visibility.observed_state(masked,0),0))

    # A real scenario may include a damaged field truck: do not spawn
    # another solely because its cargo has temporarily emptied.
    var existing: Dictionary = Session.start([tank,Roles.make_unit("L",0,Vector2i(1,2),"logistics"),enemy],Scenarios.terrain(0),0,false,false,true,true)
    existing["units"][0]["fuel"] = 0
    existing["units"][1]["supply_ammo"] = 0
    existing["units"][1]["supply_fuel"] = 0
    var depot_pressure: Dictionary = Strategy.assess(Visibility.observed_state(existing,0),0)
    assert(depot_pressure["empty_trucks"] == 1)
    assert(depot_pressure["trucks"] == 1 and not depot_pressure["need_truck"])

    _check_integrated_supply_cycle()
    _check_mirrored_route_ties()
    _check_shared_air_approach()
    _check_competing_air_approach_order()
    _check_deterministic_recovery_recipient()
    _check_expendable_reserve()
    print("PASS supply strategy: critical demand, first truck, remote delivery, no double spending, reserve, fog and healthy isolation")
    quit(0)

# Exercise real production, finite transfers and paid return-to-depot on the
# same saved battle. Each transaction must survive JSON reload unchanged.
func _check_integrated_supply_cycle() -> void:
    var checked := 0
    var deliveries := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var map: Array = []
        for y in range(dims.y):
            var row: Array = []
            row.resize(dims.x)
            row.fill("plain")
            map.append(row)
        for side in [0,1]:
            var edge: int = 0 if side == 0 else dims.x-1
            var forward := Vector2i.RIGHT if side == 0 else Vector2i.LEFT
            var factory := Vector2i(edge,Scenarios.scale_y(1,dims)) # Workshop of the land vehicles.
            var staging: Vector2i = factory+forward
            for fog in [false,true]:
                for weather in ["clear","snow"]:
                    var dead: Dictionary = Roles.make_unit("N1",side,factory,"line")
                    dead["hp"] = 0
                    var state: Dictionary = Session.start([
                        Roles.make_unit("A",side,staging+forward,"tank"),
                        Roles.make_unit("B",side,staging+Vector2i.UP,"tank"),
                        Roles.make_unit("C",side,staging+Vector2i.DOWN,"tank"),
                        dead,
                        Roles.make_unit("E",1-side,Vector2i(dims.x-1-edge,dims.y-1),"line")
                    ],map,side,fog,false,true,true,false,weather)
                    for i in range(3):
                        state["units"][i]["ammo"] = 0
                        state["units"][i]["fuel"] = 0
                    state = _supply_roundtrip(state)
                    var original: Dictionary = state.duplicate(true)
                    assert(Economy.can_purchase(state,factory,"logistics"))
                    var built: Dictionary = Session.purchase(state,factory,"logistics")
                    assert(built["valid"] and built["unit_id"] == "N2" and state == original)
                    assert(built["state"]["economy"]["next_unit"] == 3)
                    assert(built["state"]["economy"]["credits"][side] == original["economy"]["credits"][side]-built["cost"])
                    assert(not Session.purchase(built["state"],factory,"logistics")["valid"])
                    state = _supply_next_phase(_supply_roundtrip(built["state"]),side)
                    var moved: Dictionary = Session.move(state,"N2",staging)
                    assert(moved["valid"])
                    state = _supply_roundtrip(moved["state"])
                    for i in range(3):
                        var target: String = state["units"][i]["id"]
                        var frozen: Dictionary = state.duplicate(true)
                        var truck: Dictionary = state["units"].back()
                        var quote: Dictionary = Logistics.quote(state,target)
                        assert(quote["valid"] and quote["source_id"] == "N2" and quote["cost"] == 0)
                        var supplied: Dictionary = Session.resupply(state,target)
                        assert(supplied["valid"] and state == frozen)
                        var next: Dictionary = supplied["state"]
                        var source: Dictionary = next["units"].back()
                        assert(next["economy"]["credits"] == frozen["economy"]["credits"])
                        assert(source["supply_ammo"]+supplied["ammo"] == truck["supply_ammo"])
                        assert(source["supply_fuel"]+supplied["fuel"] == truck["supply_fuel"])
                        assert(next["units"][i]["ammo"] == supplied["ammo"])
                        assert(next["units"][i]["fuel"] == supplied["fuel"])
                        assert(source["supply_used"] and source["acted"])
                        state = _supply_roundtrip(next)
                        if i < 2:
                            assert(not Session.resupply(state,state["units"][i+1]["id"])["valid"])
                        state = _supply_next_phase(state,side)
                        deliveries += 1
                    assert(state["units"].back()["supply_fuel"] == 0)
                    assert(state["units"].back()["supply_ammo"] == 1)
                    var retreat: Dictionary = Navigation.plan(state,Visibility.observed_state(state,side),state["units"].back())
                    assert(retreat["valid"] and retreat["destination"] == factory and retreat["site"] == factory)
                    var returned: Dictionary = Session.move(state,"N2",retreat["destination"])
                    assert(returned["valid"])
                    state = _supply_roundtrip(returned["state"])
                    var before_service: Dictionary = state.duplicate(true)
                    var paid: Dictionary = Session.resupply(state,"N2")
                    assert(paid["valid"] and paid["source_kind"] == "base")
                    var price: int = (paid["ammo"]+paid["cargo_ammo"])*Logistics.AMMO_PRICE+(paid["fuel"]+paid["cargo_fuel"])*Logistics.FUEL_PRICE
                    assert(paid["cost"] == price and state == before_service)
                    assert(paid["state"]["economy"]["credits"][side] == before_service["economy"]["credits"][side]-price)
                    var loaded: Dictionary = _supply_roundtrip(paid["state"])
                    assert(loaded["units"].back()["supply_ammo"] == Logistics.TRUCK_AMMO_CAP)
                    assert(loaded["units"].back()["supply_fuel"] == Logistics.TRUCK_FUEL_CAP)
                    assert(loaded["units"].back()["fuel"] == Logistics.fuel_capacity("logistics"))
                    assert(not Session.resupply(loaded,"N2")["valid"])
                    checked += 1
    assert(checked == 24 and deliveries == 72)
    print("PASS integrated supply cycle: 24 purchases, 72 finite deliveries, 24 paid depot returns")

func _supply_roundtrip(state: Dictionary) -> Dictionary:
    var loaded: Dictionary = Codec.decode(Codec.encode(state))
    assert(loaded == state)
    return loaded

func _supply_next_phase(state: Dictionary, side: int) -> Dictionary:
    var other: Dictionary = Session.end_turn(state)
    assert(other["valid"] and other["state"]["faction"] == 1-side)
    var own: Dictionary = Session.end_turn(_supply_roundtrip(other["state"]))
    assert(own["valid"] and own["state"]["faction"] == side)
    return _supply_roundtrip(own["state"])

# Independent recipient/staging/base ties on exact mirrored geometry.
# Reversing input order cannot alter a plan of equal-cost candidates.
func _local_cell(local: Vector2i, side: int, width: int) -> Vector2i:
    return local if side == 0 else Vector2i(width-1-local.x,local.y)

func _check_mirrored_route_ties() -> void:
    var checked := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        for fog in [false,true]:
            for weather in ["clear","snow"]:
                for kind in ["recipients","staging","bases","layered"]:
                    var expected: Dictionary = {}
                    for side in [0,1]:
                        var map: Array = []
                        for y in range(dims.y):
                            var row: Array = []
                            row.resize(dims.x)
                            row.fill("plain")
                            map.append(row)
                        var origin := Vector2i(4,1) if kind == "staging" else Vector2i(4,4)
                        if kind == "staging":
                            var wall: Vector2i = _local_cell(Vector2i(4,3),side,dims.x)
                            map[wall.y][wall.x] = "water"
                        var role: String = "tank" if kind == "bases" else "logistics"
                        var army: Array = [
                            Roles.make_unit("L",side,_local_cell(origin,side,dims.x),role),
                            Roles.make_unit("E",1-side,_local_cell(Vector2i(8,dims.y-1),side,dims.x),"line")
                        ]
                        if kind == "recipients":
                            army.append(Roles.make_unit("A",side,_local_cell(Vector2i(2,4),side,dims.x),"line"))
                            army.append(Roles.make_unit("B",side,_local_cell(Vector2i(6,4),side,dims.x),"line"))
                        elif kind == "staging":
                            army.append(Roles.make_unit("A",side,_local_cell(Vector2i(4,4),side,dims.x),"line"))
                        elif kind == "layered":
                            army.append(Roles.make_unit("A",side,_local_cell(Vector2i(2,4),side,dims.x),"line"))
                            army.append(Roles.make_unit("H",side,_local_cell(Vector2i(2,4),side,dims.x),"attack_heli"))
                        var state: Dictionary = Session.start(army,map,side,fog,false,true,true,false,weather)
                        if kind == "bases":
                            state["units"][0]["ammo"] = 0
                            state["economy"]["sites"] = [
                                {"pos":_local_cell(Vector2i(2,4),side,dims.x),"kind":"armor_plant","owner":side,"produced_turn":-1},
                                {"pos":_local_cell(Vector2i(6,4),side,dims.x),"kind":"armor_plant","owner":side,"produced_turn":-1}
                            ]
                        else:
                            for i in range(2,state["units"].size()):
                                state["units"][i]["ammo"] = 0
                        if fog:
                            var memory: Array[Vector2i] = []
                            for y in range(dims.y):
                                for x in range(dims.x):
                                    memory.append(Vector2i(x,y))
                            state["explored"][str(side)] = memory
                            state = Visibility.update_exploration(state)
                        state = _supply_roundtrip(state)
                        var frozen: Dictionary = state.duplicate(true)
                        var observed: Dictionary = Visibility.observed_state(state,side)
                        var actor: Dictionary = state["units"][0]
                        var plan: Dictionary = Navigation.plan(state,observed,actor) if kind == "bases" else Navigation.plan_truck_delivery(state,observed,actor)
                        assert(plan["valid"],kind)
                        var reordered: Dictionary = state.duplicate(true)
                        reordered["units"].reverse()
                        reordered["economy"]["sites"].reverse()
                        var alternative: Dictionary = Navigation.plan(reordered,Visibility.observed_state(reordered,side),actor) if kind == "bases" else Navigation.plan_truck_delivery(reordered,Visibility.observed_state(reordered,side),actor)
                        assert(alternative == plan,kind)
                        var local: Dictionary = plan.duplicate(true)
                        local["destination"] = _local_cell(plan["destination"],side,dims.x)
                        if kind == "bases":
                            local["site"] = _local_cell(plan["site"],side,dims.x)
                            assert(local["site"] == Vector2i(2,4))
                        else:
                            assert(plan["recipient_id"] == "A")
                            if kind in ["recipients","layered"]:
                                assert(local["destination"] == Vector2i(3,4))
                        if side == 0:
                            expected = local
                        else:
                            assert(local == expected,kind)
                        var move: Dictionary = Session.move(state,"L",plan["destination"])
                        assert(move["valid"] and state == frozen)
                        _supply_roundtrip(move["state"])
                        checked += 1
    assert(checked == 96)
    print("PASS mirrored logistics ties: 96 legal plans, 48 mirrored pairs, 96 input-order invariances including layered recipients")

# A landing-capable aircraft may be surrounded by allied surface units.
# They permit transit but not endpoints; the aircraft cell is a legal
# endpoint for the truck on a different layer, and quote already allows it.
func _check_shared_air_approach() -> void:
    var checked := 0
    var denied := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        for side in [0,1]:
            var dx: int = 1 if side == 0 else -1
            var landing := Vector2i(4 if side == 0 else dims.x-5,3)
            var origin := landing-Vector2i(2*dx,0)
            var map: Array = []
            for y in range(dims.y):
                var row: Array = []
                row.resize(dims.x)
                row.fill("road" if y == landing.y else "plain")
                map.append(row)
            for fog in [false,true]:
                for weather in ["clear","snow"]:
                    for role in ["attack_heli","transport_heli","uav_recon"]:
                        var army: Array = [
                            Roles.make_unit("L",side,origin,"logistics"),
                            Roles.make_unit("H",side,landing,role),
                            Roles.make_unit("E",1-side,Vector2i(dims.x/2,dims.y-1),"line"),
                        ]
                        var serial := 0
                        for delta in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
                            army.append(Roles.make_unit("G"+str(serial),side,landing+delta,"line"))
                            serial += 1
                        var state: Dictionary = Session.start(army,map,side,fog,false,true,true,false,weather)
                        state["units"][1]["fuel"] = 0
                        state["economy"]["credits"][side] = 0
                        state = _supply_roundtrip(state)
                        var frozen: Dictionary = state.duplicate(true)
                        var truck: Dictionary = state["units"][0]
                        var expected: int = 3 if weather == "snow" else 1
                        var plan: Dictionary = Navigation.plan_truck_delivery(state,Visibility.observed_state(state,side),truck)
                        assert(plan["valid"] and plan["recipient_id"] == "H" and plan["destination"] == landing)
                        assert(plan["total_cost"] == expected and plan["remaining_cost"] == 0)
                        assert(not Logistics.quote(state,"H")["valid"])
                        var moved: Dictionary = Session.move(state,"L",landing)
                        assert(moved["valid"] and state == frozen)
                        var arrived: Dictionary = _supply_roundtrip(moved["state"])
                        assert(arrived["units"][0]["pos"] == arrived["units"][1]["pos"])
                        assert(truck["fuel"]-arrived["units"][0]["fuel"] == expected)
                        var quote: Dictionary = Logistics.quote(arrived,"H")
                        assert(quote["valid"] and quote["source_id"] == "L" and quote["cost"] == 0)
                        var delivered: Dictionary = Session.resupply(arrived,"H")
                        assert(delivered["valid"] and delivered["source_kind"] == "truck")
                        var after: Dictionary = _supply_roundtrip(delivered["state"])
                        assert(after["units"][1]["fuel"] == Logistics.fuel_capacity(role))
                        assert(after["units"][0]["supply_fuel"] == truck["supply_fuel"]-after["units"][1]["fuel"])
                        assert(after["units"][0]["supply_used"] and after["economy"]["credits"][side] == 0)
                        checked += 1
                        # Opening an adjacent legal endpoint preserves the
                        # pre-existing cheaper staging behavior.
                        var open: Dictionary = state.duplicate(true)
                        for unit in open["units"]:
                            if unit["pos"] == landing-Vector2i(dx,0) and unit["id"] != "H":
                                unit["hp"] = 0
                        open = Visibility.update_exploration(open) if fog else open
                        var adjacent: Dictionary = Navigation.plan_truck_delivery(open,Visibility.observed_state(open,side),open["units"][0])
                        assert(adjacent["valid"] and adjacent["destination"] == landing-Vector2i(dx,0))
                        # Reject a busy surface cell, an aircraft prohibited
                        # from field landing, and a forest landing site.
                        for kind in ["surface","fighter","forest"]:
                            var bad: Dictionary = state.duplicate(true)
                            match kind:
                                "surface": bad["units"].append(Roles.make_unit("B",side,landing,"line"))
                                "fighter":
                                    bad["units"][1] = Roles.make_unit("H",side,landing,"fighter")
                                    Logistics.equip(bad["units"][1])
                                    bad["units"][1]["fuel"] = 0
                                "forest": bad["terrain"][landing.y][landing.x] = "forest"
                            var unchanged: Dictionary = bad.duplicate(true)
                            assert(not Navigation.plan_truck_delivery(bad,Visibility.observed_state(bad,side),bad["units"][0])["valid"],kind)
                            assert(bad == unchanged)
                            denied += 1
    assert(checked == 72 and denied == 216)
    print("PASS shared-cell air service: 72 legal deliveries, 72 adjacent preferences, 216 invalid approaches denied")

# The shared cell is cheaper than the only free adjacent aircraft endpoint.
# A different recipient has an equally cheap but lower-priority endpoint.
# Global cost pruning must not turn a feasible adjacent route into a
# shared-cell fallback when that other recipient is visited first.
func _check_competing_air_approach_order() -> void:
    var checked := 0
    var ai_cycles := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var map: Array = []
        for y in range(dims.y):
            var row: Array = []
            row.resize(dims.x)
            row.fill("plain")
            map.append(row)
        for side in [0,1]:
            var dx: int = 1 if side == 0 else -1
            var origin := Vector2i(2 if side == 0 else dims.x-3,3)
            var landing := origin+Vector2i(2*dx,0)
            var ground_target := origin+Vector2i(0,3)
            var ground_stage := origin+Vector2i(0,2)
            var open_stage := landing+Vector2i(dx,0)
            for fog in [false,true]:
                for weather in ["clear","rain","snow"]:
                    for role in ["attack_heli","transport_heli","uav_recon"]:
                        var army: Array = [
                            Roles.make_unit("L",side,origin,"logistics"),
                            Roles.make_unit("H",side,landing,role),
                            Roles.make_unit("T",side,ground_target,"tank"),
                            Roles.make_unit("G1",side,landing-Vector2i(dx,0),"line"),
                            Roles.make_unit("G2",side,landing+Vector2i.UP,"line"),
                            Roles.make_unit("G3",side,landing+Vector2i.DOWN,"line"),
                            Roles.make_unit("E",1-side,Vector2i(dims.x-1 if side == 0 else 0,0),"line"),
                        ]
                        var state: Dictionary = Session.start(army,map,side,fog,false,true,true,false,weather)
                        state["units"][1]["fuel"] = 0
                        state["units"][2]["fuel"] = 0
                        state["economy"]["credits"][side] = 0
                        # Keep the blockers available for transit but out of
                        # any unrelated AI action; the two recipients need fuel.
                        for i in range(3,6):
                            state["units"][i]["acted"] = true
                        state = _supply_roundtrip(state)
                        var truck: Dictionary = state["units"][0]
                        var expected_cost: int = 2 if weather == "clear" else 4
                        for sealed in [false,true]:
                            var layout: Dictionary = state.duplicate(true)
                            if sealed:
                                var guard: Dictionary = Roles.make_unit("G4",side,open_stage,"line")
                                Logistics.equip(guard)
                                guard["acted"] = true
                                layout["units"].append(guard)
                                if fog:
                                    layout = Visibility.update_exploration(layout)
                            layout = _supply_roundtrip(layout)
                            var target_id: String = "H" if sealed else "T"
                            var destination: Vector2i = landing if sealed else ground_stage
                            var expected: Dictionary = {
                                "valid":true,"destination":destination,
                                "recipient_id":target_id,"total_cost":expected_cost,"remaining_cost":0
                            }
                            for reversed in [false,true]:
                                var ordered: Dictionary = layout.duplicate(true)
                                if reversed:
                                    ordered["units"].reverse()
                                var frozen: Dictionary = ordered.duplicate(true)
                                var planned: Dictionary = Navigation.plan_truck_delivery(ordered,Visibility.observed_state(ordered,side),truck)
                                assert(planned == expected, str([dims,side,fog,weather,role,sealed,reversed,planned]))
                                assert(ordered == frozen)
                                checked += 1
                            # Exercise the actual AI dispatch and real prepaid
                            # transaction, not just the pure planner's output.
                            var untouched: Dictionary = layout.duplicate(true)
                            var dispatch: Dictionary = AI.step(layout)
                            assert(dispatch.get("valid",false) and dispatch.get("action") == "move" and dispatch.get("reason") == "field_supply")
                            assert(dispatch.get("unit_id") == "L" and dispatch.get("recipient_id") == target_id and dispatch.get("destination") == destination)
                            assert(layout == untouched)
                            var replay: Dictionary = Session.move(layout,"L",destination)
                            assert(replay["valid"] and replay["state"] == dispatch["state"])
                            var arrived: Dictionary = _supply_roundtrip(replay["state"])
                            var quote: Dictionary = Logistics.quote(arrived,target_id)
                            assert(quote["valid"] and quote["source_id"] == "L" and quote["cost"] == 0)
                            var supplied: Dictionary = AI.step(arrived)
                            assert(supplied.get("valid",false) and supplied.get("action") == "resupply" and supplied.get("unit_id") == target_id and supplied.get("cost") == 0)
                            var delivered: Dictionary = _supply_roundtrip(supplied["state"])
                            var receiver: Dictionary = delivered["units"][1 if sealed else 2]
                            assert(receiver["fuel"] == Logistics.fuel_capacity(role if sealed else "tank"))
                            assert(delivered["units"][0]["fuel"] == truck["fuel"]-expected_cost)
                            assert(delivered["units"][0]["supply_fuel"] == truck["supply_fuel"]-receiver["fuel"])
                            assert(delivered["units"][0]["supply_used"] and delivered["economy"]["credits"][side] == 0)
                            ai_cycles += 1
    assert(checked == 432 and ai_cycles == 216)
    print("PASS competing field-air supply: 432 order-invariant plans and 216 real AI dispatch/resupply cycles")

# Recovery scores still determine priority. Equal scores use a symmetric
# spatial order and ground-first only when both recipients share a cell.
func _check_deterministic_recovery_recipient() -> void:
    var checked := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var map: Array = []
        for y in range(dims.y):
            var row: Array = []
            row.resize(dims.x)
            row.fill("plain")
            map.append(row)
        for side in [0,1]:
            var dx: int = 1 if side == 0 else -1
            var origin := Vector2i(3 if side == 0 else dims.x-4,3)
            for fog in [false,true]:
                for role in ["line","tank","attack_heli","layered"]:
                    var layouts: Array = [[Vector2i.UP,Vector2i.DOWN],[Vector2i(-dx,0),Vector2i(dx,0)]]
                    if role == "layered":
                        layouts = [[Vector2i.UP,Vector2i.UP]]
                    for layout in layouts:
                        for mode in ["equal","priority","unavailable"]:
                            var first_role: String = "tank" if role == "layered" else role
                            var second_role: String = "attack_heli" if role == "layered" else role
                            var state: Dictionary = Session.start([
                                Roles.make_unit("Z",side,origin+layout[0],first_role),
                                Roles.make_unit("A",side,origin+layout[1],second_role),
                                Roles.make_unit("L",side,origin,"logistics"),
                                Roles.make_unit("E",1-side,Vector2i(dims.x-1 if side == 0 else 0,dims.y-1),"line")
                            ],map,side,fog,false,true,true)
                            for i in [0,1]:
                                state["units"][i]["ammo"] = 0
                                if state["units"][i].has("fuel"):
                                    state["units"][i]["fuel"] = 0
                            if role == "layered":
                                # Equal ammunition and equal missing fuel, but
                                # both craft can still move; score is identical.
                                state["units"][0]["fuel"] = Logistics.fuel_capacity("tank")-28
                                state["units"][1]["fuel"] = Logistics.fuel_capacity("attack_heli")-28
                            if mode == "priority":
                                state["units"][0]["ammo"] = 1
                            elif mode == "unavailable":
                                state["units"][0]["acted"] = true
                            state["economy"]["credits"][side] = 0
                            state = _supply_roundtrip(state)
                            var expected: String = "Z" if mode == "equal" else "A"
                            var expected_role: String = first_role if expected == "Z" else second_role
                            for reversed in [false,true]:
                                var ordered: Dictionary = state.duplicate(true)
                                if reversed:
                                    ordered["units"].reverse()
                                var frozen: Dictionary = ordered.duplicate(true)
                                var best: Dictionary = Strategy.best_resupply(ordered,Visibility.observed_state(ordered,side),side)
                                assert(best.get("valid",false) and best.get("unit_id") == expected and best.get("cost") == 0,str([dims,side,fog,role,layout,mode,reversed,best]))
                                var action: Dictionary = AI.step(ordered)
                                assert(action.get("valid",false) and action.get("action") == "resupply" and action.get("unit_id") == expected)
                                var replay: Dictionary = Session.resupply(ordered,expected)
                                assert(replay["valid"] and replay["state"] == action["state"] and replay["cost"] == 0)
                                assert(ordered == frozen)
                                var next: Dictionary = _supply_roundtrip(action["state"])
                                assert(next["economy"]["credits"][side] == 0)
                                for i in range(ordered["units"].size()):
                                    var before: Dictionary = ordered["units"][i]
                                    var after: Dictionary = next["units"][i]
                                    if before["id"] == expected:
                                        assert(after["ammo"] == Logistics.ammo_capacity(expected_role))
                                        assert(int(after.get("fuel",0)) == Logistics.fuel_capacity(expected_role))
                                        assert(after["acted"] and after["moved"])
                                    elif before["id"] == "L":
                                        assert(after["supply_used"] and after["acted"] and after["moved"])
                                        assert(after["supply_ammo"] == before["supply_ammo"]-replay["ammo"])
                                        assert(after["supply_fuel"] == before["supply_fuel"]-replay["fuel"])
                                    else:
                                        assert(after == before)
                                checked += 1
    assert(checked == 504)
    print("PASS deterministic AI recovery: 504 legal transactions, symmetric priorities, layered ties and save parity")

# The AI deliberately never returns one-shot craft to rearm. Their one-shot
# magazines must not reserve treasury funds at full stock (or after a loss).
# A real recoverable shortage in the same army still protects its budget.
func _check_expendable_reserve() -> void:
    var checked := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        for side in [0,1]:
            var pos := Vector2i(3 if side == 0 else dims.x-4,3)
            for role in ["fpv","loitering","usv"]:
                var map: Array = []
                for y in range(dims.y):
                    var row: Array = []
                    row.resize(dims.x)
                    row.fill("plain")
                    map.append(row)
                if role == "usv":
                    map[pos.y][pos.x] = "water"
                for fog in [false,true]:
                    for mode in ["full","ammo","fuel","both"]:
                        var state: Dictionary = Session.start([
                            Roles.make_unit("D",side,pos,role),
                            Roles.make_unit("E",1-side,Vector2i(dims.x-1 if side == 0 else 0,dims.y-1),"line")
                        ],map,side,fog,false,true,true)
                        if mode in ["ammo","both"]:
                            state["units"][0]["ammo"] = 0
                        if mode in ["fuel","both"]:
                            state["units"][0]["fuel"] = 0
                        var budget: int = Economy.cost("line")
                        state["economy"]["credits"][side] = budget
                        state = _supply_roundtrip(state)
                        var frozen: Dictionary = state.duplicate(true)
                        var known: Dictionary = Visibility.observed_state(state,side)
                        var report: Dictionary = Strategy.assess(known,side)
                        assert(report["air_sea_critical"] == 0 and report["ground_critical"] == 0)
                        assert(report["reserve"] == 0 and not report["need_truck"])
                        assert(report["friendly_combat"] == 1 and report["ready_combat"] == 0)
                        assert(not Strategy.best_resupply(state,known,side)["valid"])
                        assert(Strategy.can_spend_on_recruitment(state,side,"line",budget,report))
                        assert(state == frozen)
                        # Force the real AI onto recruitment after its combat
                        # unit has already spent its action this phase.
                        var acted: Dictionary = state.duplicate(true)
                        acted["units"][0]["acted"] = true
                        acted["units"][0]["moved"] = true
                        var untouched: Dictionary = acted.duplicate(true)
                        var action: Dictionary = AI.step(acted)
                        assert(action.get("valid",false) and action.get("action") == "produce" and action.get("role") == "line",str([dims,side,role,fog,mode,action]))
                        assert(action["cost"] == budget and action["state"]["economy"]["credits"][side] == 0)
                        assert(acted == untouched)
                        var produced: Dictionary = _supply_roundtrip(action["state"])
                        assert(produced["units"].size() == acted["units"].size()+1)
                        # A genuine shortage remains eligible for the exact
                        # same reserve; ignore only the expendable platform.
                        var mixed: Dictionary = state.duplicate(true)
                        var tank: Dictionary = Roles.make_unit("T",side,pos+Vector2i.DOWN,"tank")
                        Logistics.equip(tank)
                        tank["fuel"] = 0
                        mixed["units"].append(tank)
                        if fog:
                            mixed = Visibility.update_exploration(mixed)
                        mixed = _supply_roundtrip(mixed)
                        var mixed_report: Dictionary = Strategy.assess(Visibility.observed_state(mixed,side),side)
                        assert(mixed_report["ground_critical"] == 1 and mixed_report["air_sea_critical"] == 0)
                        assert(mixed_report["reserve"] == Strategy.REARM_RESERVE and mixed_report["need_truck"])
                        assert(not Strategy.can_spend_on_recruitment(mixed,side,"line",budget,mixed_report))
                        checked += 1
    assert(checked == 144)
    print("PASS expendable AI reserve: 144 legal purchases, no fictitious refill reserve, real shortages preserved")
