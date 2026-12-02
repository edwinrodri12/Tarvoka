extends SceneTree

const L = preload("res://scripts/core/Logistics.gd")
const Ref = preload("res://tests/fixtures/ReferenceLogisticsQuotes.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")

func _deplete(unit: Dictionary, variant: int) -> void:
    if variant in [1,3]:
        unit["ammo"] = 0
    elif variant == 2:
        unit["ammo"] = int(unit["ammo"])/2
    if unit.has("fuel"):
        if variant in [1,4]:
            unit["fuel"] = 0
        elif variant == 2:
            unit["fuel"] = int(unit["fuel"])/2
    if unit.has("supply_ammo"):
        if variant in [1,3]:
            unit["supply_ammo"] = 0
        elif variant == 2:
            unit["supply_ammo"] = int(unit["supply_ammo"])/2
        if variant in [1,4]:
            unit["supply_fuel"] = 0
        elif variant == 2:
            unit["supply_fuel"] = int(unit["supply_fuel"])/2

func _quote_sweep() -> void:
    var base_checks := 0
    var truck_checks := 0
    assert(L.CAPACITIES.size() == 32)
    for key in L.CAPACITIES:
        var role: String = str(key)
        var max_cost: int = L.ammo_capacity(role)*L.AMMO_PRICE + L.fuel_capacity(role)*L.FUEL_PRICE
        if role == "logistics":
            max_cost += L.TRUCK_AMMO_CAP*L.AMMO_PRICE + L.TRUCK_FUEL_CAP*L.FUEL_PRICE
        for variant in range(5):
            var unit: Dictionary = Roles.make_unit("P",0,Vector2i(1,1),role)
            assert(not unit.is_empty())
            L.equip(unit)
            _deplete(unit,variant)
            assert(L.valid_unit(unit))
            var frozen: Dictionary = unit.duplicate(true)
            # Every integer affordability boundary, including the minimum
            # service fee and all four cargo/ammunition/fuel priority bands.
            for credits in range(-1,max_cost+2):
                assert(Ref._calculate_quote(unit,credits,"base","",1000,1000) == L._calculate_quote(unit,credits,"base","",1000,1000))
                base_checks += 1
            assert(Ref._calculate_quote(unit,Economy.MAX_CREDITS,"base","",1000,1000) == L._calculate_quote(unit,Economy.MAX_CREDITS,"base","",1000,1000))
            base_checks += 1
            for stock in [[0,0],[1,1],[16,90],[0,90],[16,0]]:
                for credits in [0,19,20,2500]:
                    assert(Ref._calculate_quote(unit,credits,"truck","T",stock[0],stock[1]) == L._calculate_quote(unit,credits,"truck","T",stock[0],stock[1]))
                    truck_checks += 1
            assert(unit == frozen)
    assert(base_checks == 34960 and truck_checks == 3200)
    print("PASS logistics quote boundaries: %d base and %d truck comparisons" % [base_checks,truck_checks])

func _fixture(terrain: Array, dims: Vector2i, role: String, domain: String, side: int, fog: bool, field: bool) -> Dictionary:
    var edge: int = 0 if side == 0 else dims.x-1
    var forward := Vector2i.RIGHT if side == 0 else Vector2i.LEFT
    var row: int = 3 if domain == "ground" else (6 if domain == "air" else 0)
    var base_pos := Vector2i(edge,Scenarios.scale_y(row,dims))
    var pos: Vector2i = base_pos+forward if field else base_pos
    var truck_pos: Vector2i
    if domain == "naval":
        truck_pos = pos+Vector2i.DOWN
    else:
        truck_pos = base_pos if field else base_pos+forward
    var enemy_pos := Vector2i(dims.x-1-edge,Scenarios.scale_y(4,dims))
    var army: Array = [Roles.make_unit("R",side,pos,role),Roles.make_unit("T",side,truck_pos,"logistics"),Roles.make_unit("E",1-side,enemy_pos,"line")]
    var state: Dictionary = Session.start(army,terrain,side,fog,true,true,true,true)
    assert(state.has("economy") and state.has("control") and state.has("opening"))
    assert(state["units"][0]["id"] == "R" and state["units"][1]["id"] == "T")
    assert(Economy.site_at(state["economy"],base_pos)["kind"] == ("factory" if domain == "ground" else ("airbase" if domain == "air" else "shipyard")))
    if field:
        assert(Economy.site_at(state["economy"],pos).is_empty())
    state["units"][0]["probe"] = {"nested":[1,2]}
    return state

func _metrics(a: Array[float], b: Array[float]) -> Dictionary:
    assert(a.size() == b.size() and not a.is_empty())
    a.sort()
    b.sort()
    var lo: int = (a.size()-1)/2
    var hi: int = a.size()/2
    var p95: int = ceili(a.size()*0.95)-1
    return {"samples":a.size(),"baseline_median_us":(a[lo]+a[hi])/2.0,"optimized_median_us":(b[lo]+b[hi])/2.0,"baseline_p95_us":a[p95],"optimized_p95_us":b[p95]}

func _initialize() -> void:
    _quote_sweep()
    var checked := 0
    var legal := 0
    var denied := 0
    var authoritative := 0
    var base_services := 0
    var truck_services := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var valid_before: Array[float] = []
        var valid_after: Array[float] = []
        var invalid_before: Array[float] = []
        var invalid_after: Array[float] = []
        var terrain: Array = Scenarios.terrain(3,dims)
        for side in [0,1]:
            for fog in [false,true]:
                for key in L.CAPACITIES:
                    var role: String = str(key)
                    var domain: String = str(Roles.make_unit("P",side,Vector2i.ZERO,role).get("domain","ground"))
                    var field_eligible: bool = domain == "ground" or role in ["attack_heli","transport_heli","uav_recon"]
                    var at_base: Dictionary = _fixture(terrain,dims,role,domain,side,fog,false)
                    var at_field: Dictionary = _fixture(terrain,dims,role,domain,side,fog,true)
                    for variant in range(11):
                        var state: Dictionary = (at_field if variant in [3,7] else at_base).duplicate(true)
                        var recipient: Dictionary = state["units"][0]
                        var truck: Dictionary = state["units"][1]
                        if variant != 0:
                            _deplete(recipient,1)
                        match variant:
                            2:
                                state["economy"]["credits"][side] = 19
                                truck["acted"] = true
                            3:
                                state["economy"]["credits"][side] = 0
                            4:
                                recipient["acted"] = true
                            5:
                                state["economy"]["credits"][side] = 20
                            7:
                                state["economy"]["credits"][side] = 0
                                truck["supply_ammo"] = 1
                                truck["supply_fuel"] = 1
                            8:
                                state.erase("economy")
                            9:
                                state["opening"]["used"] = state["opening"]["limit"]
                            10:
                                state["winner"] = side
                        var unit_id: String = "MISSING" if variant == 6 else "R"
                        var frozen: Dictionary = state.duplicate(true)
                        var expected_valid: bool = variant in [1,5,9] or (variant in [3,7] and field_eligible)
                        var expected_quote: Dictionary = Ref.quote(state,unit_id)
                        assert(expected_quote == L.quote(state,unit_id))
                        assert(expected_quote.get("valid",false) == expected_valid)
                        var old: Dictionary = {}
                        var candidate: Dictionary = {}
                        var old_ticks := 0
                        var new_ticks := 0
                        for arm in ([0,1,1,0] if checked%2 == 0 else [1,0,0,1]):
                            var began: int = Time.get_ticks_usec()
                            if arm == 0:
                                old = Ref.resupply(state,unit_id)
                                old_ticks += Time.get_ticks_usec()-began
                            else:
                                candidate = L.resupply(state,unit_id)
                                new_ticks += Time.get_ticks_usec()-began
                        assert(candidate == old and state == frozen)
                        assert(candidate["valid"] == expected_valid)
                        var expected_session: Dictionary = old.duplicate(true)
                        if variant == 9:
                            expected_session = {"valid":false,"state":state.duplicate(true)}
                        elif expected_valid:
                            Opening.record(expected_session["state"])
                        var session_result: Dictionary = Session.resupply(state,unit_id)
                        assert(session_result == expected_session and state == frozen)
                        authoritative += int(session_result["valid"])
                        if expected_valid:
                            assert(candidate["state"]["units"][0]["acted"] and candidate["state"]["units"][0]["moved"])
                            assert(candidate["state"]["economy"]["credits"][side] == state["economy"]["credits"][side]-candidate["cost"])
                            assert(candidate["state"]["economy"]["credits"][1-side] == state["economy"]["credits"][1-side])
                            base_services += int(candidate["source_kind"] == "base")
                            truck_services += int(candidate["source_kind"] == "truck")
                            if candidate["source_kind"] == "truck":
                                assert(candidate["cost"] == 0 and candidate["state"]["units"][1]["supply_used"])
                            valid_before.append(old_ticks/2.0)
                            valid_after.append(new_ticks/2.0)
                            legal += 1
                        else:
                            assert(candidate["state"] == state)
                            invalid_before.append(old_ticks/2.0)
                            invalid_after.append(new_ticks/2.0)
                            denied += 1
                        candidate["state"]["units"][0]["probe"]["nested"].append(99)
                        candidate["state"]["terrain"][0][0] = "mountain"
                        if candidate["state"].has("economy"):
                            candidate["state"]["economy"]["credits"][side] = -123
                        assert(state == frozen and old["state"]["units"][0]["probe"]["nested"] == [1,2])
                        checked += 1
        assert(valid_before.size() == 536 and invalid_before.size() == 872)
        print("LOGISTICS_SNAPSHOT_AB " + JSON.stringify({"map":"%dx%d" % [dims.x,dims.y],"order":"ABBA/BAAB",
            "valid":_metrics(valid_before,valid_after),"invalid":_metrics(invalid_before,invalid_after)}))
    assert(checked == 4224 and legal == 1608 and denied == 2616)
    assert(authoritative == 1224 and base_services == 1152 and truck_services == 456)
    print("PASS logistics resupply parity: %d exact snapshots, %d legal (%d base, %d truck), %d detached denials, %d authoritative services" % [checked,legal,base_services,truck_services,denied,authoritative])
    quit(0)
