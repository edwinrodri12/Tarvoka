extends SceneTree

const Battle = preload("res://scripts/core/BattleActions.gd")
const Ref = preload("res://tests/fixtures/ReferenceCombatCopies.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Electronic = preload("res://scripts/core/ElectronicWarfare.gd") # Newer than the reference.
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")

func _initialize() -> void:
    var roster: Array = []
    roster.append_array(Roles.ORDER)
    roster.append_array(Arsenal.ORDER)
    assert(roster.size() == 36)
    var before: Array[float] = []
    var after: Array[float] = []
    var valid_before: Array[float] = []
    var valid_after: Array[float] = []
    var invalid_before: Array[float] = []
    var invalid_after: Array[float] = []
    var comparisons := 0
    var actions := 0
    var valid_actions := 0
    for attacker_role in roster:
        for defender_role in roster:
            for variant in range(3):
                var side: int = variant%2
                var attacker: Dictionary = Roles.make_unit("A",side,Vector2i(1,3),attacker_role)
                var distance: int = maxi(1,int(attacker.get("attack_min_range",1))) if variant != 2 else 8
                var defender: Dictionary = Roles.make_unit("D",1-side,Vector2i(1+distance,3),defender_role)
                attacker["ammo"] = 0 if variant == 2 else 2
                defender["ammo"] = 0 if variant == 1 else 2
                defender["reacted"] = variant == 1
                attacker["probe"] = {"nested":[1,2]}
                defender["probe"] = {"nested":[3,4]}
                var terrain: Array = []
                for y in range(8):
                    var row: Array = []
                    for x in range(10):
                        row.append("forest" if variant == 1 else ("mountain" if variant == 2 else "plain"))
                    terrain.append(row)
                var economy := {"sites":[{"kind":"city","pos":defender["pos"],"owner":1-side}]}
                var support: Dictionary = Roles.make_unit("S",side,Vector2i(2+distance,3),"line")
                var units: Array = [attacker,defender,support]
                var snapshot: Array = units.duplicate(true)
                var terrain_snapshot: Array = terrain.duplicate(true)
                var economy_snapshot: Dictionary = economy.duplicate(true)
                var expected: Dictionary
                var actual: Dictionary
                var old_ticks := 0
                var new_ticks := 0
                # ABBA (or BAAB) for EVERY fixture: both implementations
                # receive the same warm/cold positions in the pair.
                for arm in ([0,1,1,0] if actions%2 == 0 else [1,0,0,1]):
                    var t: int = Time.get_ticks_usec()
                    if arm == 0:
                        expected = Ref.public_preview_exchange(attacker,defender,terrain,economy,units)
                        old_ticks += Time.get_ticks_usec()-t
                    else:
                        actual = Battle.public_preview_exchange(attacker,defender,terrain,economy,units)
                        new_ticks += Time.get_ticks_usec()-t
                var old_sample: float = old_ticks/2.0
                var new_sample: float = new_ticks/2.0
                before.append(old_sample)
                after.append(new_sample)
                if actual["valid"]:
                    valid_before.append(old_sample)
                    valid_after.append(new_sample)
                else:
                    invalid_before.append(old_sample)
                    invalid_after.append(new_sample)
                if variant != 2 and Electronic.jammed(attacker,units):
                    var cut: Dictionary = Battle.attack(units,"A","D",side,true,Vector2i(10,8),terrain,economy)
                    assert(not actual["valid"] and not cut["valid"] and units == snapshot)
                    comparisons += 2
                    actions += 1
                    continue
                assert(actual == expected)
                assert(Battle.preview_exchange(attacker,defender,variant != 2,terrain,economy,units) == Ref.preview_exchange(attacker,defender,variant != 2,terrain,economy,units))
                comparisons += 2
                var old_attack: Dictionary = Ref.attack(units,"A","D",side,variant != 2,Vector2i(10,8),terrain,economy)
                var new_attack: Dictionary = Battle.attack(units,"A","D",side,variant != 2,Vector2i(10,8),terrain,economy)
                assert(old_attack == new_attack)
                valid_actions += int(new_attack["valid"])
                actions += 1
                new_attack["units"][0]["probe"]["nested"].append(99)
                new_attack["units"][1]["probe"]["nested"].append(88)
                assert(units == snapshot and terrain == terrain_snapshot and economy == economy_snapshot)
                assert(old_attack["units"][0]["probe"]["nested"] == [1,2])
    _invalid_contract()
    assert(comparisons == 7776 and actions == 3888 and valid_actions > 0 and valid_actions < actions)
    assert(before.size() == 3888 and after.size() == 3888)
    assert(valid_before.size() > 0 and invalid_before.size() > 0)
    assert(valid_before.size()+invalid_before.size() == 3888)
    var metrics: Dictionary = _metrics(before,after)
    metrics["order"] = "ABBA/BAAB"
    metrics["valid"] = _metrics(valid_before,valid_after)
    metrics["invalid"] = _metrics(invalid_before,invalid_after)
    print("COMBAT_COPY_AB " + JSON.stringify(metrics))
    print("PASS combat copy parity: %d previews, %d attacks, %d legal attacks" % [comparisons,actions,valid_actions])
    quit(0)

func _metrics(a: Array[float], b: Array[float]) -> Dictionary:
    assert(a.size() == b.size() and not a.is_empty())
    a.sort()
    b.sort()
    var low: int = (a.size()-1)/2
    var high: int = a.size()/2
    var p95: int = ceili(a.size()*0.95)-1
    return {"samples":a.size(),"baseline_median_us":(a[low]+a[high])/2.0,
        "optimized_median_us":(b[low]+b[high])/2.0,
        "baseline_p95_us":a[p95],"optimized_p95_us":b[p95]}

func _invalid_contract() -> void:
    var a: Dictionary = Roles.make_unit("A",0,Vector2i(2,2),"line")
    var d: Dictionary = Roles.make_unit("D",1,Vector2i(3,2),"line")
    a["probe"] = {"nested":[1]}
    var cases: Array = [[a,d,a.duplicate(true)],[a,d,7],[a,d]]
    for army in cases:
        var before: Array = army.duplicate(true)
        var result: Dictionary = Battle.attack(army,"missing","D",0)
        assert(not result["valid"] and result == Ref.attack(army,"missing","D",0))
        result["units"][0]["probe"]["nested"].append(2)
        assert(army == before)
    print("PASS combat invalid action detachment")
