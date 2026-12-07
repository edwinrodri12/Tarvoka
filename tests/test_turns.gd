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
    _check_turn_bookkeeping_parity()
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

# Frozen immediate predecessor; only function names and can_act qualification changed.
func _mark_acted_reference(units: Array, unit_id: String, faction: int) -> Dictionary:
    var result := units.duplicate(true)
    for unit in result:
        if unit is Dictionary and str(unit.get("id", "")) == unit_id:
            if not Turns.can_act(unit, faction):
                return {"valid": false, "units": units.duplicate(true)}
            unit["acted"] = true
            return {"valid": true, "units": result}
    return {"valid": false, "units": units.duplicate(true)}

func _winner_reference(units: Array) -> int:
    var alive := {}
    for unit in units:
        if unit is Dictionary and int(unit.get("hp", 0)) > 0:
            alive[int(unit.get("faction", -1))] = true
    if alive.size() == 1:
        return int(alive.keys()[0])
    return -1 # No winner yet, or no surviving units.

func _bookkeeping_fixture(count:int,mode:String)->Array:
    var army:Array=[]
    for i in range(count):
        var side:int=0
        var hp:int=10
        match mode:
            "alternating": side=i%2
            "late_opponent": side=1 if i==count-1 else 0
            "sole": side=2
            "dead": hp=0
            "legacy_negative": side=-2
            "negative_and_live": side=-1 if i==0 else 0
        army.append({"id":"u%d"%i,"faction":side,"hp":hp,"acted":i%3==0,
            "extension":{"array":[{"value":i},[1,2,3]]}})
    return army

func _check_turn_bookkeeping_parity()->void:
    var winners:=0
    var actions:=0
    var measured:=0
    var modes:Array=["alternating","late_opponent","sole","dead","legacy_negative","negative_and_live"]
    assert(Turns.winner([])==_winner_reference([]))
    for count in [48,128,256]:
        for mode in modes:
            var base:Array=_bookkeeping_fixture(count,mode)
            for variant in ["original","reverse","nondict","missing_faction","missing_hp","duplicate_id","legacy_id","empty"]:
                var army:Array=base.duplicate(true)
                match variant:
                    "reverse": army.reverse()
                    "nondict": army.append(null)
                    "missing_faction": army[count-1].erase("faction")
                    "missing_hp": army[0].erase("hp")
                    "duplicate_id": army[count-1]["id"]="u0"
                    "legacy_id": army[1]["id"]=123
                    "empty": army.clear()
                var before:Array=army.duplicate(true)
                assert(Turns.winner(army)==_winner_reference(army))
                assert(army==before)
                winners+=1
                for id in ["u0","u1","u%d"%(count-1),"123","missing",""]:
                    for faction in [-2,-1,0,1,2]:
                        var expected:Dictionary=_mark_acted_reference(army,id,faction)
                        var actual:Dictionary=Turns.mark_acted(army,id,faction)
                        assert(actual==expected and actual.keys()==expected.keys() and army==before)
                        var frozen_expected:Dictionary=expected.duplicate(true)
                        if not actual["units"].is_empty():
                            actual["units"][0]["extension"]["array"][0]["value"]="mutated"
                        assert(army==before and expected==frozen_expected)
                        actions+=1
        for mode in ["alternating","late_opponent","sole","dead","invalid_action"]:
            var army:Array=_bookkeeping_fixture(count,"alternating" if mode=="invalid_action" else mode)
            var before:Array=army.duplicate(true)
            var expected:Variant=_mark_acted_reference(army,"missing",0) if mode=="invalid_action" else _winner_reference(army)
            var reference:Array[float]=[]
            var optimized:Array[float]=[]
            var repeats:int=4 if mode=="invalid_action" else 32
            for sample in range(12):
                var ticks:=[0,0]
                for arm in ([0,1,1,0] if sample%2==0 else [1,0,0,1]):
                    var began:int=Time.get_ticks_usec()
                    for iteration in range(repeats):
                        var actual:Variant
                        if mode=="invalid_action":
                            actual=Turns.mark_acted(army,"missing",0) if arm==1 else _mark_acted_reference(army,"missing",0)
                        else:
                            actual=Turns.winner(army) if arm==1 else _winner_reference(army)
                        assert(actual==expected)
                    ticks[arm]+=Time.get_ticks_usec()-began
                reference.append(float(ticks[0])/(2.0*repeats))
                optimized.append(float(ticks[1])/(2.0*repeats))
                measured+=1
            reference.sort()
            optimized.sort()
            assert(army==before)
            print("TURN_BOOKKEEPING_AB "+JSON.stringify({"units":count,"mode":mode,"samples":12,"repeats":repeats,"order":"ABBA/BAAB",
                "reference_median_us":(reference[5]+reference[6])/2.0,"optimized_median_us":(optimized[5]+optimized[6])/2.0,
                "reference_p95_us":reference[11],"optimized_p95_us":optimized[11]}))
    assert(winners==144 and actions==4320 and measured==180)
    print("PASS turn bookkeeping optimized: 144 winner rosters, 4320 exact action decisions, deep isolation and 180 paired samples")
