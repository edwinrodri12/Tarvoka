extends SceneTree

const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")

func _initialize() -> void:
    var compared := 0
    var legal := 0
    var denied := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var valid_before: Array[float] = []
        var valid_after: Array[float] = []
        var invalid_before: Array[float] = []
        var invalid_after: Array[float] = []
        var terrain: Array = Scenarios.terrain(3,dims)
        for side in [0,1]:
            for fog in [false,true]:
                for modern in [false,true]:
                    var roster: Array = Roles.ORDER.duplicate()
                    if modern:
                        roster.append_array(Arsenal.ORDER)
                    var army: Array = Roles.modern_armies(true)
                    for unit in army:
                        var pos: Vector2i = unit["pos"]
                        unit["pos"] = Vector2i(Scenarios.scale_x(pos.x,dims),Scenarios.scale_y(pos.y,dims))
                    var base_state: Dictionary = Session.start(army,terrain,side,fog,true,true,modern,false)
                    assert(base_state.has("economy"))
                    base_state["economy"]["credits"][side] = Economy.MAX_CREDITS
                    for role in roster:
                        var kind: String = Economy.producer_for(role,modern)
                        var factory := Vector2i(-1,-1)
                        for site in base_state["economy"]["sites"]:
                            if site["kind"] == kind and int(site["owner"]) == side:
                                factory = site["pos"]
                                break
                        assert(factory.x >= 0)
                        for variant in range(8):
                            var state: Dictionary = base_state.duplicate(true)
                            var selected: Dictionary = Economy.site_at(state["economy"],factory)
                            match variant:
                                1:
                                    state["economy"]["credits"][side] = 0
                                2:
                                    state["units"].append(Roles.make_unit("BLOCK",side,factory,role))
                                3:
                                    selected["produced_turn"] = state["economy"]["turn"]
                                4:
                                    state["economy"]["next_unit"] = 99999
                                5:
                                    state["units"][0]["id"] = "N1"
                                6:
                                    selected["owner"] = 1-side
                                7:
                                    state.erase("economy")
                            state["units"][0]["probe"] = {"nested":[1,2]}
                            var immutable: Dictionary = state.duplicate(true)
                            var old: Dictionary = {}
                            var candidate: Dictionary = {}
                            var old_ticks := 0
                            var new_ticks := 0
                            for arm in ([0,1,1,0] if compared%2 == 0 else [1,0,0,1]):
                                var started: int = Time.get_ticks_usec()
                                if arm == 0:
                                    old = reference_purchase(state,factory,role)
                                    old_ticks += Time.get_ticks_usec()-started
                                else:
                                    candidate = Economy.purchase(state,factory,role)
                                    new_ticks += Time.get_ticks_usec()-started
                            assert(old == candidate and state == immutable)
                            var expect_valid: bool = variant in [0,5]
                            assert(candidate["valid"] == expect_valid)
                            if expect_valid:
                                assert(candidate["unit_id"] == ("N2" if variant == 5 else "N1"))
                                assert(candidate["state"]["units"].size() == state["units"].size()+1)
                                assert(candidate["state"]["economy"]["credits"][side] == state["economy"]["credits"][side]-Economy.cost(role))
                                assert(Economy.site_at(candidate["state"]["economy"],factory)["produced_turn"] == state["economy"]["turn"])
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
                            assert(state == immutable and old["state"]["units"][0]["probe"]["nested"] == [1,2])
                            compared += 1
        assert(valid_before.size() == 296 and invalid_before.size() == 888)
        print("PURCHASE_SNAPSHOT_AB " + JSON.stringify({"map":"%dx%d" % [dims.x,dims.y],
            "valid":_metrics(valid_before,valid_after),"invalid":_metrics(invalid_before,invalid_after),"order":"ABBA/BAAB"}))
    assert(compared == 3552 and legal == 888 and denied == 2664)
    print("PASS purchase snapshot parity: %d exact comparisons, %d legal purchases, %d detached denials" % [compared,legal,denied])
    quit(0)

func _metrics(a: Array[float],b: Array[float]) -> Dictionary:
    assert(a.size() == b.size() and not a.is_empty())
    a.sort()
    b.sort()
    var low: int = (a.size()-1)/2
    var high: int = a.size()/2
    var p95: int = ceili(a.size()*0.95)-1
    return {"samples":a.size(),"baseline_median_us":(a[low]+a[high])/2.0,"optimized_median_us":(b[low]+b[high])/2.0,
        "baseline_p95_us":a[p95],"optimized_p95_us":b[p95]}

# Frozen exact parent purchase function addc0841436bd957009d7639744d6f73be12df62.
static func reference_purchase(state: Dictionary, factory_pos: Vector2i, role: String) -> Dictionary:
    var denied := {"valid":false, "state":state.duplicate(true)}
    if not Economy.can_purchase(state, factory_pos, role):
        return denied
    var next: Dictionary = state.duplicate(true)
    var side: int = int(next["faction"])
    var money: int = int(next["economy"]["credits"][side])
    var price: int = Economy.cost(role)
    var selected: Dictionary = Economy.site_at(next["economy"], factory_pos)
    if selected.is_empty():
        return denied
    var serial: int = int(next["economy"]["next_unit"])
    var existing: Dictionary = {}
    for unit in next["units"]:
        existing[str(unit["id"])] = true
    var id := "N%d" % serial
    while existing.has(id) and serial < 99999:
        serial += 1
        id = "N%d" % serial
    if existing.has(id) or serial >= 99999:
        return denied
    var fresh: Dictionary = Roles.make_unit(id, side, factory_pos, role)
    if fresh.is_empty():
        return denied
    if bool(next["economy"].get("modern", false)):
        Logistics.equip(fresh)
    fresh["acted"] = true
    fresh["moved"] = true
    next["units"].append(fresh)
    next["economy"]["credits"][side] = money - price
    next["economy"]["next_unit"] = serial + 1
    selected["produced_turn"] = int(next["economy"]["turn"])
    return {"valid":true, "state":next, "cost":price, "unit_id":id, "role":role}

