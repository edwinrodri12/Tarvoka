extends SceneTree

const Relays = preload("res://scripts/core/RelayControl.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")

func _initialize() -> void:
    for scenario in range(3):
        var terrain: Array = Scenarios.terrain(scenario)
        var control: Dictionary = Relays.create(terrain, 5)
        assert(Relays.valid(control, terrain))
        assert(control["nodes"].size() == 2)
        assert(control["nodes"][0]["pos"] == Vector2i(4,2))
        assert(control["nodes"][1]["pos"] == Vector2i(5,5))
        assert(control["nodes"][0]["owner"] == -1)
        assert(control["scores"] == [0, 0])
        assert(Relays.score_winner(control) == -1)
    var terrain: Array = Scenarios.terrain(0)
    var units := [
        {"id":"A","faction":0,"hp":10,"pos":Vector2i(4,2),"acted":false},
        {"id":"X","faction":1,"hp":10,"pos":Vector2i(8,2),"acted":false}
    ]
    var initial: Dictionary = {
        "units": units, "terrain": terrain, "faction": 0,
        "winner": -1, "control": Relays.create(terrain, 5)
    }
    var untouched: Dictionary = initial.duplicate(true)
    var captured: Dictionary = Relays.finish_turn(initial)
    assert(captured["control"]["nodes"][0]["owner"] == 0)
    assert(captured["control"]["nodes"][1]["owner"] == -1)
    assert(captured["control"]["scores"] == [1,0])
    assert(captured["control"]["turns"] == 1)
    assert(initial == untouched) # No mutation.

    # Occupying a control point is not enough: scoring is at turn end only.
    var moved: Dictionary = initial.duplicate(true)
    moved["units"][0]["pos"] = Vector2i(3,2)
    assert(moved["control"]["nodes"][0]["owner"] == -1)
    assert(Relays.finish_turn(moved)["control"]["scores"] == [0,0])

    # Enemy can flip a relay only by occupying it at the end of ITS turn.
    var takeover: Dictionary = captured.duplicate(true)
    takeover["units"][0]["pos"] = Vector2i(3,2)
    takeover["units"][1]["pos"] = Vector2i(4,2)
    takeover["faction"] = 1
    assert(takeover["control"]["nodes"][0]["owner"] == 0)
    var flipped: Dictionary = Relays.finish_turn(takeover)
    assert(flipped["control"]["nodes"][0]["owner"] == 1)
    assert(flipped["control"]["scores"] == [1,1])

    # Owning a relay produces a signal point on later completed turns even
    # if its former garrison has left. Ownership persists until recapture.
    var hold: Dictionary = captured.duplicate(true)
    hold["units"][0]["pos"] = Vector2i(1,1)
    for i in range(4):
        hold = Relays.finish_turn(hold)
    assert(hold["control"]["scores"] == [5,0])
    assert(hold["winner"] == 0)
    assert(Relays.score_winner(hold["control"]) == 0)
    assert(initial["control"]["scores"] == [0,0])

    # Strict validation: no water nodes, duplicate cells, invalid factions,
    # score above threshold, negative scores or unreachable target.
    var bad: Dictionary = Relays.create(terrain)
    bad["nodes"][1]["pos"] = bad["nodes"][0]["pos"]
    assert(not Relays.valid(bad, terrain))
    bad = Relays.create(terrain)
    bad["nodes"][0]["owner"] = 2
    assert(not Relays.valid(bad, terrain))
    bad = Relays.create(terrain)
    bad["scores"][0] = 99
    assert(not Relays.valid(bad, terrain))
    bad = Relays.create(terrain)
    bad["target"] = 1
    assert(not Relays.valid(bad, terrain))
    bad = Relays.create(terrain)
    var water: Array = terrain.duplicate(true)
    water[2][4] = "water"
    assert(not Relays.valid(bad, water))
    assert(Relays.create(water).is_empty())

    # Legacy non-control games must be untouched by the optional module.
    var legacy: Dictionary = initial.duplicate(true)
    legacy.erase("control")
    assert(Relays.finish_turn(legacy) == legacy)
    print("PASS relay rules: symmetric nodes, delayed capture, turn scoring, recapture, immutable and validated")
    _check_indexed_capture()
    quit(0)

# Frozen prior nested capture and scoring implementation.
func _reference_relay_finish(state: Dictionary) -> Dictionary:
    var result: Dictionary = state.duplicate(true)
    if not result.has("control") or not result["control"] is Dictionary:
        return result
    var objectives: Dictionary = result["control"]
    if not Relays.valid(objectives, result.get("terrain", [])):
        return result
    var faction: int = int(result.get("faction", -1))
    if faction not in [0, 1]:
        return result
    for node in objectives["nodes"]:
        for unit in result.get("units", []):
            if unit is Dictionary and int(unit.get("hp", 0)) > 0 and int(unit.get("faction", -1)) == faction and Domains.domain(unit) == Domains.GROUND and unit.get("pos") == node["pos"]:
                node["owner"] = faction
                break
    objectives["turns"] = int(objectives["turns"]) + 1
    var cap: int = Relays.MAX_FAIR_SCORE if bool(objectives.get("fair_round",false)) else int(objectives["target"])
    if bool(objectives.get("round_scoring",false)):
        # Owner capture still happens on the correct side's end turn.
        # Signal is deposited only after BOTH players have completed a
        # full turn. Symmetric captures made in the same round score equally.
        if int(objectives["turns"]) % 2 == 0:
            for side in [0,1]:
                var owned := 0
                for node in objectives["nodes"]:
                    if int(node["owner"]) == side:
                        owned += 1
                objectives["scores"][side] = mini(cap,int(objectives["scores"][side]) + owned)
    else:
        # Legacy saved games and classic mode retain exact old rules.
        var owned := 0
        for node in objectives["nodes"]:
            if int(node["owner"]) == faction:
                owned += 1
        objectives["scores"][faction] = mini(cap,int(objectives["scores"][faction]) + owned)
    var earned_victory: int = Relays.score_winner(objectives)
    if earned_victory != -1:
        result["winner"] = earned_victory
    return result

func _check_indexed_capture() -> void:
    var checked := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var terrain: Array = []
        for y in range(dims.y):
            var row: Array = []
            row.resize(dims.x)
            row.fill("plain")
            terrain.append(row)
        var baseline: Array[float] = []
        var indexed: Array[float] = []
        for first in [0,1]:
            for fog in [false,true]:
                for mode in ["classic","legacy_fair","round"]:
                    for pattern in range(3):
                        for turn in [0,1]:
                            var side: int = first if turn == 0 else 1-first
                            var control: Dictionary = Relays.create(terrain,5,mode != "classic",first)
                            if mode == "legacy_fair":
                                control.erase("round_scoring")
                            control["turns"] = turn
                            control["scores"] = [4,4] if pattern == 1 else ([4,0] if pattern == 2 else [0,0])
                            var army: Array = []
                            var occupied: Dictionary = {}
                            for i in range(control["nodes"].size()):
                                var node: Dictionary = control["nodes"][i]
                                var pos: Vector2i = node["pos"]
                                node["owner"] = (i+pattern)%3-1
                                var role: String = "line" if pattern == 0 else ("attack_heli" if i%2 == 0 else "tank")
                                var unit: Dictionary = Roles.make_unit("R%d"%i,side if pattern != 2 else 1-side,pos,role)
                                if pattern == 1 and i == 1:
                                    unit["hp"] = 0
                                army.append(unit)
                                occupied[pos] = true
                            var count: int = 48 if dims.x == 10 else (128 if dims.x == 24 else 256)
                            for y in range(dims.y):
                                for x in range(dims.x):
                                    var pos := Vector2i(x,y)
                                    if army.size() >= count or occupied.has(pos):
                                        continue
                                    var id: int = army.size()
                                    army.append(Roles.make_unit("F%d"%id,id%2,pos,"line"))
                            assert(army.size() == count)
                            var initial: Dictionary = Session.start(army,terrain,side,fog,true,false,mode != "classic")
                            initial["control"] = control
                            for reversed in [false,true]:
                                var state: Dictionary = initial.duplicate(true)
                                if reversed:
                                    state["units"].reverse()
                                    state["control"]["nodes"].reverse()
                                var frozen: Dictionary = state.duplicate(true)
                                var expected: Dictionary = {}
                                var actual: Dictionary = {}
                                var before := 0
                                var after := 0
                                for arm in ([0,1,1,0] if checked%2 == 0 else [1,0,0,1]):
                                    var started: int = Time.get_ticks_usec()
                                    if arm == 0:
                                        expected = _reference_relay_finish(state)
                                        before += Time.get_ticks_usec()-started
                                    else:
                                        actual = Relays.finish_turn(state)
                                        after += Time.get_ticks_usec()-started
                                baseline.append(before/2.0)
                                indexed.append(after/2.0)
                                assert(actual == expected and state == frozen)
                                var phase: Dictionary = Session.end_turn(state)
                                assert(phase["valid"] and phase["state"]["control"] == expected["control"])
                                assert(phase["state"]["winner"] == expected["winner"])
                                assert(Codec.decode(Codec.encode(phase["state"])) == phase["state"])
                                actual["control"]["nodes"][0]["owner"] = 99
                                assert(state == frozen and expected["control"]["nodes"][0]["owner"] != 99)
                                checked += 1
        assert(baseline.size() == 144 and indexed.size() == 144)
        baseline.sort()
        indexed.sort()
        print("RELAY_CAPTURE_AB " + JSON.stringify({"map":"%dx%d"%[dims.x,dims.y],"samples":144,
            "baseline_median_us":(baseline[71]+baseline[72])/2.0,"indexed_median_us":(indexed[71]+indexed[72])/2.0,
            "baseline_p95_us":baseline[136],"indexed_p95_us":indexed[136]}))
    assert(checked == 432)
    print("PASS relay capture index: 432 exact phases, classic and fair scoring, victory and save parity")
