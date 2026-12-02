extends SceneTree

const Strategy = preload("res://scripts/core/SupplyStrategy.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

func _initialize() -> void:
    var checked := 0
    var services := 0
    var bases := 0
    var trucks := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var before_us: Array[int] = []
        var after_us: Array[int] = []
        var terrain: Array = []
        for y in range(dims.y):
            var row: Array = []
            for x in range(dims.x):
                row.append("plain")
            terrain.append(row)
        for side in [0,1]:
            var edge: int = 0 if side == 0 else dims.x-1
            var forward := Vector2i.RIGHT if side == 0 else Vector2i.LEFT
            var plant := Vector2i(edge,Scenarios.scale_y(1,dims))
            var airbase := Vector2i(edge,Scenarios.scale_y(6,dims))
            var factory := Vector2i(edge,Scenarios.scale_y(3,dims))
            var far := Vector2i(dims.x-1-edge,dims.y-1)
            for fog in [false,true]:
                for credits in [0,48,2500]:
                    for variant in range(4):
                        var army: Array = [Roles.make_unit("T",side,plant,"tank"),
                            Roles.make_unit("S",side,factory+forward,"line"),
                            Roles.make_unit("L",side,factory,"logistics"),
                            Roles.make_unit("F",side,airbase,"fighter"),
                            Roles.make_unit("X",1-side,far,"tank")]
                        var state: Dictionary = Session.start(army,terrain,side,fog,false,true,true)
                        assert(state.has("economy"))
                        state["economy"]["credits"][side] = credits
                        if variant == 1:
                            state["units"][1]["ammo"] = 0
                        elif variant == 2:
                            state["units"][0]["fuel"] = 0
                            state["units"][0]["ammo"] = 0
                            state["units"][3]["ammo"] = 0
                        elif variant == 3:
                            state["units"][2]["supply_ammo"] = 0
                            state["units"][2]["supply_fuel"] = 0
                            state["units"][1]["ammo"] = 0
                        var knowledge: Dictionary = Observation.for_faction(state,side)
                        var original: Dictionary = state.duplicate(true)
                        var known: Dictionary = knowledge.duplicate(true)
                        var expected: Dictionary
                        var actual: Dictionary
                        var started: int = Time.get_ticks_usec()
                        if checked % 2 == 0:
                            expected = reference_resupply(state,knowledge,side)
                            before_us.append(Time.get_ticks_usec()-started)
                            started = Time.get_ticks_usec()
                            actual = Strategy.best_resupply(state,knowledge,side)
                            after_us.append(Time.get_ticks_usec()-started)
                        else:
                            actual = Strategy.best_resupply(state,knowledge,side)
                            after_us.append(Time.get_ticks_usec()-started)
                            started = Time.get_ticks_usec()
                            expected = reference_resupply(state,knowledge,side)
                            before_us.append(Time.get_ticks_usec()-started)
                        assert(actual == expected,"Resupply selector differs from frozen reference")
                        assert(state == original and knowledge == known)
                        if actual.get("valid",false):
                            services += 1
                            bases += int(actual["source_kind"] == "base")
                            trucks += int(actual["source_kind"] == "truck")
                            assert(Session.resupply(state,actual["unit_id"]).get("valid",false))
                        if variant == 0:
                            assert(not actual.get("valid",false))
                        checked += 1
        assert(before_us.size() == 48 and after_us.size() == 48)
        before_us.sort()
        after_us.sort()
        print("P010_SUPPLY_QUOTE_AB " + JSON.stringify({"map":"%dx%d" % [dims.x,dims.y],"samples":48,
            "baseline_median_us":(before_us[23]+before_us[24])/2.0,
            "optimized_median_us":(after_us[23]+after_us[24])/2.0,
            "baseline_p95_us":before_us[45],"optimized_p95_us":after_us[45]}))
    assert(checked == 144 and services > 0 and services < checked and bases > 0 and trucks > 0)
    print("PASS P0-10 supply quote parity: %d exact comparisons, %d legal services (%d base, %d truck)" % [checked,services,bases,trucks])
    quit(0)

# Frozen reference from main 7718f3fe1e17c45a90d17ce86881de69f1aec230.
static func reference_resupply(state: Dictionary, knowledge: Dictionary, side: int) -> Dictionary:
    var none := {"valid":false}
    if side not in [0, 1] or not state.get("economy") is Dictionary or not bool(state["economy"].get("modern", false)):
        return none
    var best: Dictionary = none
    var best_score := -9999999
    for unit in knowledge.get("units", []):
        if not unit is Dictionary or int(unit.get("faction",-1)) != side or int(unit.get("hp",0)) <= 0:
            continue
        if bool(unit.get("acted", true)) or not unit.has("ammo"):
            continue
        var role: String = str(unit.get("role", ""))
        if Logistics.fuel_capacity(role) > 0 and not unit.has("fuel"):
            continue
        if role in ["fpv", "loitering", "usv"]:
            continue # Disposable drones should not return to rearm.
        var quote: Dictionary = Logistics.quote(state, str(unit["id"]))
        if not quote.get("valid", false):
            continue
        var ammo_max: int = Logistics.ammo_capacity(role)
        var fuel_max: int = Logistics.fuel_capacity(role)
        var ammo: int = int(unit["ammo"])
        var fuel: int = int(unit.get("fuel", 0))
        var missing_ammo: int = maxi(0, ammo_max - ammo)
        var missing_fuel: int = maxi(0, fuel_max - fuel)
        var load_needed: bool = role == "logistics" and (
            int(unit.get("supply_ammo", Logistics.TRUCK_AMMO_CAP)) <= 3
            or int(unit.get("supply_fuel", Logistics.TRUCK_FUEL_CAP)) <= 5
        )
        var immobilized: bool = fuel_max > 0 and fuel == 0
        var disarmed: bool = ammo_max > 0 and ammo == 0
        var depleted: bool = immobilized or disarmed or load_needed
        var ammo_priority: bool = ammo_max > 0 and ammo <= maxi(1, ammo_max / 2)
        var fuel_priority: bool = fuel_max > 0 and fuel <= maxi(3, fuel_max / 3)
        if not depleted and not ammo_priority and not fuel_priority:
            continue
        var value_recovered: int = int(quote.get("ammo",0)) * Logistics.AMMO_PRICE + int(quote.get("fuel",0)) * Logistics.FUEL_PRICE
        value_recovered += int(quote.get("cargo_ammo",0)) * Logistics.AMMO_PRICE + int(quote.get("cargo_fuel",0)) * Logistics.FUEL_PRICE
        if value_recovered <= 0:
            continue
        var price: int = Economy.cost(role)
        var paid: int = int(quote.get("cost",0))
        if not depleted and paid >= maxi(24, price / 2):
            continue
        var score: int = value_recovered * 2 - paid
        if immobilized:
            score += 2000
        if disarmed:
            score += 1500
        if load_needed:
            score += 1100
        if not depleted:
            score += 120
        if str(quote.get("source_kind","")) == "truck":
            score += 200
        if score > best_score:
            best_score = score
            best = {"valid":true, "unit_id":str(unit["id"]), "score":score, "cost":paid,
                "source_kind":str(quote.get("source_kind","")), "reason":"critical" if depleted else "efficient"}
    return best
