extends SceneTree

const V = preload("res://scripts/core/Visibility.gd")
const Ref = preload("res://tests/fixtures/ReferenceVisibilityDiamond.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")

func _initialize() -> void:
    var checks := 0
    var cells := 0
    var rng := RandomNumberGenerator.new()
    rng.seed = 123891
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var before: Array[int] = []
        var after: Array[int] = []
        for seed in range(6):
            var terrain: Array = []
            for y in range(dims.y):
                var row: Array = []
                for x in range(dims.x):
                    row.append("mountain" if rng.randi_range(0,4) == 0 else "plain")
                terrain.append(row)
            var army: Array = []
            for side in [0,1]:
                for n in range(6):
                    var pos := Vector2i(n+1 if side == 0 else dims.x-2-n,1 if side == 0 else dims.y-2)
                    terrain[pos.y][pos.x] = "plain"
                    var unit: Dictionary = Roles.make_unit("%d_%d" % [side,n],side,pos,"line")
                    unit["vision"] = 1+((n+seed)%8)
                    army.append(unit)
            for fog in [false,true]:
                var state: Dictionary = Session.start(army,terrain,0,fog,true,true,true,false)
                assert(state.has("control") and state.has("economy"))
                for variant in range(3):
                    var sample: Dictionary = state.duplicate(true)
                    if variant == 1:
                        sample["units"][0]["vision"] = 8
                        sample["units"][1]["hp"] = 0
                    elif variant == 2:
                        sample["units"][6]["vision"] = 1
                        sample["units"][7]["hp"] = 0
                    var snapshot: Dictionary = sample.duplicate(true)
                    for side in [0,1]:
                        var a: Dictionary
                        var b: Dictionary
                        var t: int = Time.get_ticks_usec()
                        if checks%2 == 0:
                            a = Ref.observed_state(sample,side)
                            before.append(Time.get_ticks_usec()-t)
                            t = Time.get_ticks_usec()
                            b = V.observed_state(sample,side)
                            after.append(Time.get_ticks_usec()-t)
                        else:
                            b = V.observed_state(sample,side)
                            after.append(Time.get_ticks_usec()-t)
                            t = Time.get_ticks_usec()
                            a = Ref.observed_state(sample,side)
                            before.append(Time.get_ticks_usec()-t)
                        assert(a == b)
                        var av: Dictionary = Ref.visible_cells(sample,side)
                        var bv: Dictionary = V.visible_cells(sample,side)
                        assert(av == bv and av.keys() == bv.keys())
                        assert(V.explored_cells(sample,side) == Ref.explored_cells(sample,side))
                        assert(V.last_known_contacts(sample,side) == Ref.last_known_contacts(sample,side))
                        var projected: Dictionary = Observation.for_faction(sample,side)
                        for unit in a["units"]:
                            if int(unit["faction"]) != side:
                                for key in Observation.PRIVATE_STOCK:
                                    unit.erase(key)
                        assert(projected == a)
                        # Mutate projection-owned nested containers and ensure
                        # no alias to authoritative state or another snapshot.
                        b["units"][0]["hp"] = -999
                        b["terrain"][0][0] = "water"
                        b["economy"]["credits"][side] = -999
                        b["control"]["nodes"][0]["owner"] = -999
                        assert(sample == snapshot and projected == a)
                        cells += bv.size()
                        checks += 1
                    assert(V.update_exploration(sample) == Ref.update_exploration(sample))
                    assert(sample == snapshot)
        assert(before.size() == 72 and after.size() == 72)
        before.sort()
        after.sort()
        print("FOG_DIAMOND_AB " + JSON.stringify({"map":"%dx%d" % [dims.x,dims.y],"samples":72,
            "baseline_median_us":(before[35]+before[36])/2.0,"optimized_median_us":(after[35]+after[36])/2.0,
            "baseline_p95_us":before[68],"optimized_p95_us":after[68]}))
    assert(checks == 216)
    print("PASS fog diamond parity: %d exact snapshots and %d visible entries, detached projections" % [checks,cells])
    quit(0)
