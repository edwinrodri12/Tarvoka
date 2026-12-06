extends SceneTree

const Turns = preload("res://scripts/core/Turns.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")

func _initialize() -> void:
    var units := [
        {"id": "a", "faction": 0, "hp": 10, "acted": true},
        {"id": "b", "faction": 1, "hp": 10, "acted": true},
        {"id": "dead", "faction": 0, "hp": 0, "acted": true}
    ]
    var started: Array = Turns.begin_turn(units, 0)
    assert(started[0]["acted"] == false)
    assert(started[1]["acted"] == true)
    assert(started[2]["acted"] == true)
    assert(units[0]["acted"] == true) # No mutation of input.
    assert(Turns.can_act(started[0], 0))
    assert(not Turns.can_act(started[0], 1))
    var moved: Dictionary = Turns.mark_acted(started, "a", 0)
    assert(moved["valid"])
    assert(moved["units"][0]["acted"])
    assert(not started[0]["acted"])
    assert(not Turns.mark_acted(moved["units"], "a", 0)["valid"])
    assert(not Turns.mark_acted(started, "b", 0)["valid"])
    assert(not Turns.mark_acted(started, "missing", 0)["valid"])
    assert(Turns.winner(started) == -1)
    assert(Turns.winner([started[0], started[2]]) == 0)
    assert(Turns.winner([]) == -1)
    print("PASS: turn bookkeeping")
    _check_attack_range_parity()
    quit(0)

# Frozen order: domain authority before Manhattan distance.
func _reference_attack_range(attacker: Dictionary, defender: Dictionary) -> bool:
    var origin = attacker.get("pos", null)
    var target = defender.get("pos", null)
    if not origin is Vector2i or not target is Vector2i:
        return false
    var low: int = int(attacker.get("attack_min_range", 1))
    var high: int = int(attacker.get("attack_range", 1))
    if low < 1 or high < low or high > 8:
        return false
    if not Domains.can_attack(attacker, defender):
        return false
    var distance: int = absi(origin.x - target.x) + absi(origin.y - target.y)
    return distance >= low and distance <= high

func _check_attack_range_parity() -> void:
    var checked := 0
    var pair_count := 0
    # Exercise all distance boundaries, including malformed optional
    # domain fields, legacy absence, invalid intervals and bad positions.
    for origin in [Vector2i.ZERO,Vector2i(3,4),null]:
        for dx in range(-9,10):
            for dy in [-9,-4,-1,0,1,4,9]:
                for interval in [[1,1],[1,8],[3,6],[0,1],[4,2],[1,9]]:
                    for target in [[],["ground"],["air","naval"],["ground","ground"],["space"],"all",null]:
                        var attacker: Dictionary = {"pos":origin,"attack_min_range":interval[0],"attack_range":interval[1]}
                        if target != null:
                            attacker["target_domains"] = target
                        for domain in ["ground","air","naval","space",null]:
                            var defender: Dictionary = {"pos":Vector2i(dx,dy)}
                            if domain != null:
                                defender["domain"] = domain
                            assert(Turns.in_attack_range(attacker,defender) == _reference_attack_range(attacker,defender))
                            checked += 1
    assert(checked == 83790)
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var units: Array = []
        var count: int = 48 if dims.x == 10 else (128 if dims.x == 24 else 256)
        var roles: Array = ["line","scout","artillery","tank","attack_heli","submarine"]
        for i in range(count):
            var pos := Vector2i((i*7)%dims.x, int(i*13/dims.x)%dims.y)
            units.append(Roles.make_unit("R%d"%i,i%2,pos,roles[i%roles.size()]))
        var pairs: Array = []
        for i in range(0,count,2):
            for j in range(1,count,2):
                var attacker: Dictionary = units[i]
                var defender: Dictionary = units[j]
                assert(Turns.in_attack_range(attacker,defender) == _reference_attack_range(attacker,defender))
                pairs.append([attacker,defender])
        pair_count += pairs.size()
        var baseline: Array[float] = []
        var optimized: Array[float] = []
        for sample in range(8):
            var sums := [0,0]
            var ticks := [0,0]
            for arm in ([0,1,1,0] if sample%2 == 0 else [1,0,0,1]):
                var started: int = Time.get_ticks_usec()
                var legal := 0
                for pair in pairs:
                    if (_reference_attack_range(pair[0],pair[1]) if arm == 0 else Turns.in_attack_range(pair[0],pair[1])):
                        legal += 1
                ticks[arm] += Time.get_ticks_usec()-started
                sums[arm] += legal
            assert(sums[0] == sums[1])
            baseline.append(ticks[0]/2.0)
            optimized.append(ticks[1]/2.0)
        baseline.sort()
        optimized.sort()
        print("ATTACK_RANGE_AB " + JSON.stringify({"map":"%dx%d"%[dims.x,dims.y],"samples":8,"pairs":pairs.size(),
            "baseline_median_us":(baseline[3]+baseline[4])/2.0,"optimized_median_us":(optimized[3]+optimized[4])/2.0,
            "baseline_p95_us":baseline[7],"optimized_p95_us":optimized[7]}))
    assert(pair_count == 21056)
    print("PASS distance-first attack range: 83790 boundary cases, 21056 exact roster pairs, domain parity")
