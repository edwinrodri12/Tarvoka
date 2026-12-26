extends SceneTree

const Move = preload("res://scripts/core/MoveActions.gd")
const Ref = preload("res://tests/fixtures/ReferenceMoveSnapshots.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Weather = preload("res://scripts/core/Weather.gd")

# Different army densities stress the layered occupancy check without
# placing an unrelated blocker inside the controlled route under test.
func _army(terrain: Array, dims: Vector2i, role: String, side: int) -> Array:
    var mover: Dictionary = Roles.make_unit("M",side,Vector2i.ZERO,role)
    var edge: int = 1 if side == 0 else dims.x-2
    mover["pos"] = Vector2i(edge,0 if Domains.domain(mover) == "naval" else 2)
    mover["probe"] = {"nested":[1,2]}
    var army: Array = [mover]
    var target: int = 16 if dims.x == 10 else (48 if dims.x == 24 else 128)
    for y in range(4,dims.y-1):
        for x in range(dims.x):
            if army.size() >= target:
                break
            if terrain[y][x] == "water":
                continue
            var id: int = army.size()
            army.append(Roles.make_unit("F%d" % id,id%2,Vector2i(x,y),"line"))
        if army.size() >= target:
            break
    assert(army.size() == target)
    return Logistics.equip_army(army)

func _metrics(a: Array[float], b: Array[float]) -> Dictionary:
    assert(a.size() == b.size() and not a.is_empty())
    a.sort()
    b.sort()
    var lo: int = (a.size()-1)/2
    var hi: int = a.size()/2
    var p95: int = ceili(a.size()*0.95)-1
    return {"samples":a.size(),"baseline_median_us":(a[lo]+a[hi])/2.0,"optimized_median_us":(b[lo]+b[hi])/2.0,
        "baseline_p95_us":a[p95],"optimized_p95_us":b[p95]}

func _initialize() -> void:
    var checked := 0
    var legal := 0
    var denied := 0
    var roles: Array = Roles.ORDER.duplicate()
    roles.append_array(Arsenal.ORDER)
    assert(roles.size() == 36)
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var terrain: Array = Scenarios.terrain(3,dims)
        var terrain_before: Array = terrain.duplicate(true)
        var valid_before: Array[float] = []
        var valid_after: Array[float] = []
        var invalid_before: Array[float] = []
        var invalid_after: Array[float] = []
        for role in roles:
            for side in [0,1]:
                var base: Array = _army(terrain,dims,role,side)
                var origin: Vector2i = base[0]["pos"]
                var forward := Vector2i.RIGHT if side == 0 else Vector2i.LEFT
                var layer: String = Domains.layer(base[0])
                for climate in Weather.TYPES:
                    for variant in range(20):
                        var army: Array = base.duplicate(true)
                        var destination: Vector2i = origin+forward
                        var id := "M"
                        var faction: int = side
                        var weather: String = climate
                        match variant:
                            1:
                                army[0]["moved"] = true
                            2:
                                army[0]["acted"] = true
                            3,4,5:
                                var blocker: Dictionary = Roles.make_unit("BLOCK",1-side if variant == 3 else side,destination,role)
                                if variant == 5:
                                    blocker["hp"] = 0
                                army.append(blocker)
                            6:
                                army.append(Roles.make_unit("OTHER_LAYER",1-side,destination,"line" if layer == "air" else "fighter"))
                            7:
                                if army[0].has("fuel"):
                                    army[0]["fuel"] = 0
                                else:
                                    army[0]["move_points"] = 0
                            8:
                                destination = origin
                            9:
                                id = "MISSING"
                            10:
                                id = ""
                            11:
                                destination = Vector2i(-1,0)
                            12:
                                army[1]["id"] = "M"
                            13:
                                army[1]["domain"] = "invalid"
                            14:
                                army[2]["pos"] = army[1]["pos"]
                            15:
                                army.append(123)
                            16:
                                faction = 1-side
                            17:
                                weather = "invalid"
                            18:
                                army.append(Roles.make_unit("ALLY_TRANSIT",side,destination,role))
                                destination += forward
                            19:
                                destination = Vector2i(dims.x-1-origin.x,dims.y-1)
                        var frozen: Array = army.duplicate(true)
                        var old: Dictionary = {}
                        var candidate: Dictionary = {}
                        var old_ticks := 0
                        var new_ticks := 0
                        for arm in ([0,1,1,0] if checked%2 == 0 else [1,0,0,1]):
                            var started: int = Time.get_ticks_usec()
                            if arm == 0:
                                old = Ref.move(army,id,destination,faction,terrain,weather)
                                old_ticks += Time.get_ticks_usec()-started
                            else:
                                candidate = Move.move(army,id,destination,faction,terrain,weather)
                                new_ticks += Time.get_ticks_usec()-started
                        assert(candidate == old and army == frozen and terrain == terrain_before,
                            "Move parity: %s %s %s %d" % [dims,role,climate,variant])
                        if variant in [0,5,6]:
                            assert(candidate["valid"],"Expected legal single-cell movement: %s %s" % [role,climate])
                        elif variant != 18:
                            assert(not candidate["valid"],"Expected rejected movement: %s %d" % [role,variant])
                        if candidate["valid"]:
                            var mover: Dictionary = candidate["units"][0]
                            assert(mover["pos"] == destination and mover["moved"] and not mover["acted"])
                            assert(int(candidate["cost"]) > 0)
                            if mover.has("fuel"):
                                assert(mover["fuel"] == maxi(0,int(army[0]["fuel"])-int(candidate["cost"])))
                            for i in range(1,army.size()):
                                assert(candidate["units"][i] == army[i])
                            legal += 1
                            valid_before.append(old_ticks/2.0)
                            valid_after.append(new_ticks/2.0)
                        else:
                            assert(candidate["units"] == army)
                            denied += 1
                            invalid_before.append(old_ticks/2.0)
                            invalid_after.append(new_ticks/2.0)
                        candidate["units"][0]["probe"]["nested"].append(99)
                        assert(army == frozen and old["units"][0]["probe"]["nested"] == [1,2])
                        checked += 1
        assert(valid_before.size()+invalid_before.size() == 4320)
        print("MOVE_SNAPSHOT_AB " + JSON.stringify({"map":"%dx%d" % [dims.x,dims.y],
            "army":16 if dims.x == 10 else (48 if dims.x == 24 else 128),"order":"ABBA/BAAB",
            "valid":_metrics(valid_before,valid_after),"invalid":_metrics(invalid_before,invalid_after)}))
    assert(checked == 12960 and legal >= 1944 and denied >= 10368 and checked == legal+denied)
    print("PASS movement snapshot parity: %d exact comparisons, %d legal, %d detached denials" % [checked,legal,denied])
    quit(0)
