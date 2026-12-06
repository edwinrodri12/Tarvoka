extends SceneTree

const V = preload("res://scripts/core/Visibility.gd")
const Ref = preload("res://tests/fixtures/ReferenceVisibilityDiamond.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")

# Explicit lifecycle checks, independent of randomized parity measurements.
func _edge_contracts() -> void:
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    var state: Dictionary = {
        "terrain": terrain, "fog_enabled": true,
        "units": [
            {"id":"observer","faction":0,"hp":100,"pos":Vector2i(0,0),"vision":0},
            {"id":"enemy","faction":1,"hp":100,"pos":Vector2i(3,0),"vision":1,"ammo":7}
        ],
        "explored":{"0":[Vector2i(9,7)],"1":[]},
        "contacts":{"0":{"enemy":Vector2i(3,0),"disproved":Vector2i(1,0)},"1":{}}
    }
    var snapshot: Dictionary = state.duplicate(true)
    var visible: Dictionary = V.visible_cells(state,0)
    assert(visible.size() == 3 and visible.has(Vector2i(0,0)) and visible.has(Vector2i(1,0)) and visible.has(Vector2i(0,1)))
    assert(visible.keys() == Ref.visible_cells(state,0).keys())
    assert(V.visible_cells(state,-1).is_empty())
    assert(V.visible_cells(state,2).is_empty())
    assert(Observation.for_faction(state,-1).is_empty())
    var hidden: Dictionary = Observation.for_faction(state,0)
    assert(hidden["units"].size() == 1 and not hidden.has("contacts") and not hidden.has("explored"))
    assert(hidden["terrain"][7][9] == "plain" and hidden["terrain"][7][8] == "water")
    var tracked: Dictionary = V.update_exploration(state)
    assert(tracked == Ref.update_exploration(state) and state == snapshot)
    assert(tracked["contacts"]["0"] == {"enemy":Vector2i(3,0)})
    assert(V.last_known_contacts(tracked,0) == {"enemy":Vector2i(3,0)})
    tracked["units"][0]["pos"] = Vector2i(2,0)
    tracked = V.update_exploration(tracked)
    assert(tracked["contacts"]["0"]["enemy"] == Vector2i(3,0))
    assert(V.last_known_contacts(tracked,0).is_empty())
    var seen: Dictionary = Observation.for_faction(tracked,0)
    assert(seen["units"].size() == 2 and not seen["units"][1].has("ammo"))
    tracked["units"][1]["pos"] = Vector2i(5,0)
    tracked = V.update_exploration(tracked)
    assert(not tracked["contacts"]["0"].has("enemy"))
    assert(V.explored_cells(tracked,0).has(Vector2i(9,7)))
    tracked["units"][0]["hp"] = 0
    assert(V.visible_cells(tracked,0).is_empty())
    tracked["fog_enabled"] = false
    assert(V.visible_cells(tracked,0).size() == 80)
    assert(V.last_known_contacts(tracked,0).is_empty())
    assert(V.observed_state(tracked,0) == tracked)
    assert(V.visible_cells({"terrain":[["plain"]],"units":[],"fog_enabled":true},0).is_empty())
    assert(state == snapshot)
    print("PASS fog lifecycle contract: corner clamp, stale and disproved contacts, reacquisition, privacy, dead observer and legacy sight")

func _initialize() -> void:
    _edge_contracts()
    _malformed_sight_identity()
    var checks := 0
    var cells := 0
    var rng := RandomNumberGenerator.new()
    rng.seed = 123891
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var before: Array[int] = []
        var after: Array[int] = []
        var separate_sight: Array[float] = []
        var paired_sight: Array[float] = []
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
                        var both: Dictionary = {}
                        var separate: Dictionary = {}
                        var separate_ticks := 0
                        var paired_ticks := 0
                        for arm in ([0,1,1,0] if checks%2 == 0 else [1,0,0,1]):
                            var started: int = Time.get_ticks_usec()
                            if arm == 0:
                                separate = {"explored":V.explored_cells(sample,side),"visible":V.visible_cells(sample,side)}
                                separate_ticks += Time.get_ticks_usec()-started
                            else:
                                both = V.sight_snapshot(sample,side)
                                paired_ticks += Time.get_ticks_usec()-started
                        separate_sight.append(separate_ticks/2.0)
                        paired_sight.append(paired_ticks/2.0)
                        assert(both == separate)
                        assert(both["visible"] == bv and both["visible"].keys() == bv.keys())
                        var old_explored: Dictionary = V.explored_cells(sample,side)
                        assert(both["explored"] == old_explored and both["explored"].keys() == old_explored.keys())
                        both["explored"].clear()
                        assert(both["visible"] == bv)
                        both["visible"][Vector2i(-1,-1)] = true
                        assert(both["explored"].is_empty() and sample == snapshot)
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
        assert(separate_sight.size() == 72 and paired_sight.size() == 72)
        separate_sight.sort()
        paired_sight.sort()
        print("SUPPLY_SIGHT_AB " + JSON.stringify({"map":"%dx%d" % [dims.x,dims.y],"samples":72,"order":"ABBA/BAAB",
            "separate_median_us":(separate_sight[35]+separate_sight[36])/2.0,
            "paired_median_us":(paired_sight[35]+paired_sight[36])/2.0,
            "separate_p95_us":separate_sight[68],"paired_p95_us":paired_sight[68]}))
        before.sort()
        after.sort()
        print("FOG_DIAMOND_AB " + JSON.stringify({"map":"%dx%d" % [dims.x,dims.y],"samples":72,
            "baseline_median_us":(before[35]+before[36])/2.0,"optimized_median_us":(after[35]+after[36])/2.0,
            "baseline_p95_us":before[68],"optimized_p95_us":after[68]}))
    assert(checks == 216)
    print("PASS fog diamond parity: %d exact snapshots and %d visible entries, detached projections" % [checks,cells])
    _paired_sight_edge_cases()
    print("PASS single-traversal sight: 216 exact paired projections, 12 edge cases and detached visibility maps")
    quit(0)

# Public sight must never be created by type coercion or invalid identity.
# Reject only the invalid record; unrelated legal observers retain sight.
func _malformed_sight_identity()->void:
    var terrain:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    var checks:=0
    for side in [0,1]:
        var state:Dictionary={"terrain":terrain,"fog_enabled":true,
            "units":[{"id":"scout","faction":side,"hp":100,"pos":Vector2i(1,1),"vision":3},
                {"id":"enemy","faction":1-side,"hp":100,"pos":Vector2i(2,1),"vision":3},
                {"id":"reserve","faction":side,"hp":100,"pos":Vector2i(8,6),"vision":1}]}
        var baseline:Dictionary=state.duplicate(true)
        var without:Dictionary=state.duplicate(true)
        without["units"].remove_at(0)
        var expected:Dictionary=V.visible_cells(without,side)
        assert(V.is_unit_visible(state,side,"enemy"))
        assert(not V.is_unit_visible(without,side,"enemy"))
        var specs:Array=[["faction",str(side)],["faction",float(side)],["faction",null],
            ["hp","100"],["hp",100.0],["hp",[]],["hp",-1],
            ["vision","8"],["vision",null],["vision",{}],
            ["id",null],["id",""],["id",123],["pos",[1,1]]]
        for spec in specs:
            var bad:Dictionary=state.duplicate(true)
            bad["units"][0][spec[0]]=spec[1]
            var snapshot:Dictionary=bad.duplicate(true)
            assert(V.visible_cells(bad,side)==expected)
            assert(not V.is_unit_visible(bad,side,"scout"))
            assert(not V.is_unit_visible(bad,side,"enemy"))
            assert(V.observed_state(bad,side)["units"]==[bad["units"][2]])
            var updated:Dictionary=V.update_exploration(bad)
            assert(not updated["contacts"][str(side)].has("enemy"))
            assert(not updated["contacts"][str(1-side)].has("scout"))
            assert(bad==snapshot)
            checks+=1
        for spec in [["hp","100"],["faction",str(1-side)],["id",123],["vision",[]]]:
            var bad:Dictionary=state.duplicate(true)
            bad["units"][1][spec[0]]=spec[1]
            assert(V.visible_cells(bad,side)==V.visible_cells(state,side))
            assert(not V.is_unit_visible(bad,side,"enemy"))
            assert(V.observed_state(bad,side)["units"]==[bad["units"][0],bad["units"][2]])
            assert(V.update_exploration(bad)["contacts"][str(side)].is_empty())
            checks+=1
        var broken:Dictionary=state.duplicate(true)
        broken["terrain"]=[]
        assert(not V.is_unit_visible(broken,side,"scout"))
        var legacy:Dictionary=state.duplicate(true)
        legacy["units"][0].erase("vision")
        assert(V.visible_cells(legacy,side)==V.visible_cells(state,side))
        assert(state==baseline)
    assert(checks==36)
    print("PASS fog sight identity: 36 malformed scouts/contacts, independent sight and legacy radius")

# Preserve existing behavior even when a viewer is invalid or has no sight.
func _paired_sight_edge_cases() -> void:
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        row.resize(10)
        row.fill("plain")
        terrain.append(row)
    var sample: Dictionary = {"terrain":terrain,"fog_enabled":true,
        "units":[{"id":"A","faction":0,"hp":1,"pos":Vector2i(0,0),"vision":1}],
        "explored":{"0":[Vector2i(9,7)],"1":[Vector2i(8,7)]}}
    var checked := 0
    for mode in ["normal","broken","clear"]:
        var state: Dictionary = sample.duplicate(true)
        if mode == "broken":
            state["terrain"] = []
        elif mode == "clear":
            state["fog_enabled"] = false
        var frozen: Dictionary = state.duplicate(true)
        for side in [-1,0,1,2]:
            var expected_visible: Dictionary = V.visible_cells(state,side)
            var expected_explored: Dictionary = V.explored_cells(state,side)
            var pair: Dictionary = V.sight_snapshot(state,side)
            assert(pair["visible"] == expected_visible and pair["explored"] == expected_explored)
            pair["visible"].clear()
            assert(pair["explored"] == expected_explored)
            pair["explored"][Vector2i(-1,-1)] = true
            assert(pair["visible"].is_empty() and state == frozen)
            checked += 1
    assert(checked == 12)
