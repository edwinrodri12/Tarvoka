extends SceneTree

const Battle = preload("res://scripts/core/BattleActions.gd")
const Ref = preload("res://tests/fixtures/ReferenceCombatCopies.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")

func _initialize() -> void:
    var roster: Array = []
    roster.append_array(Roles.ORDER)
    roster.append_array(Arsenal.ORDER)
    assert(roster.size() == 32)
    var before: Array[int] = []
    var after: Array[int] = []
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
                var t: int = Time.get_ticks_usec()
                if comparisons%2 == 0:
                    expected = Ref.public_preview_exchange(attacker,defender,terrain,economy,units)
                    before.append(Time.get_ticks_usec()-t)
                    t = Time.get_ticks_usec()
                    actual = Battle.public_preview_exchange(attacker,defender,terrain,economy,units)
                    after.append(Time.get_ticks_usec()-t)
                else:
                    actual = Battle.public_preview_exchange(attacker,defender,terrain,economy,units)
                    after.append(Time.get_ticks_usec()-t)
                    t = Time.get_ticks_usec()
                    expected = Ref.public_preview_exchange(attacker,defender,terrain,economy,units)
                    before.append(Time.get_ticks_usec()-t)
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
    assert(comparisons == 6144 and actions == 3072 and valid_actions > 0 and valid_actions < actions)
    assert(before.size() == 3072 and after.size() == 3072)
    before.sort()
    after.sort()
    print("COMBAT_COPY_AB " + JSON.stringify({"samples":3072,
        "baseline_median_us":(before[1535]+before[1536])/2.0,"optimized_median_us":(after[1535]+after[1536])/2.0,
        "baseline_p95_us":before[2918],"optimized_p95_us":after[2918]}))
    print("PASS combat copy parity: %d previews, %d attacks, %d legal attacks" % [comparisons,actions,valid_actions])
    quit(0)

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
