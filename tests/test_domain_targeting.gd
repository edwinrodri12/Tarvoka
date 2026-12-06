extends SceneTree

const Domains = preload("res://scripts/core/Domains.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")

func _initialize() -> void:
    assert(Domains.valid_domain("ground"))
    assert(Domains.valid_domain("air"))
    assert(Domains.valid_domain("naval"))
    assert(not Domains.valid_domain("space"))
    assert(Domains.valid_targets(["air", "ground"]))
    assert(Domains.valid_targets([]))
    assert(not Domains.valid_targets(["air", "air"]))
    assert(not Domains.valid_targets(["space"]))
    assert(not Domains.valid_targets("all"))
    assert(not Domains.valid_targets(["ground", "air", "naval", "space"]))

    var soldier: Dictionary = Roles.make_unit("A", 0, Vector2i(1,1), "line")
    var rival: Dictionary = Roles.make_unit("X", 1, Vector2i(2,1), "line")
    var plane: Dictionary = rival.duplicate(true)
    plane["domain"] = "air"
    var ship: Dictionary = rival.duplicate(true)
    ship["domain"] = "naval"
    assert(Turns.in_attack_range(soldier,rival))
    assert(not Turns.in_attack_range(soldier,plane))
    assert(not Turns.in_attack_range(soldier,ship))
    assert(Domains.can_attack(soldier,rival))
    assert(not Domains.can_attack(soldier,plane))
    var aa: Dictionary = soldier.duplicate(true)
    aa["target_domains"] = ["air"]
    assert(not Turns.in_attack_range(aa,rival))
    assert(Turns.in_attack_range(aa,plane))
    assert(not Turns.in_attack_range(aa,ship))
    var multi: Dictionary = soldier.duplicate(true)
    multi["target_domains"] = ["ground","air"]
    assert(Turns.in_attack_range(multi,rival))
    assert(Turns.in_attack_range(multi,plane))
    assert(not Turns.in_attack_range(multi,ship))
    var antisub: Dictionary = soldier.duplicate(true)
    antisub["target_domains"] = ["naval"]
    assert(Turns.in_attack_range(antisub,ship))
    assert(not Turns.in_attack_range(antisub,plane))

    var state: Dictionary = Session.start([soldier, plane], Scenarios.terrain(0))
    var snapshot: Dictionary = state.duplicate(true)
    assert(not Session.attack(state,"A","X")["valid"])
    assert(Hints.for_unit(state,"A")["attacks"].is_empty())
    assert(not AI.step(state).get("action","") == "attack")
    assert(state == snapshot)

    var air_defense: Dictionary = Session.start([aa,plane],Scenarios.terrain(0))
    var preview: Dictionary = Hints.for_unit(air_defense,"A")
    assert(preview["attacks"].has(Vector2i(2,1)))
    assert(air_defense == Codec.decode(Codec.encode(air_defense)))
    var result: Dictionary = Session.attack(air_defense,"A","X")
    assert(result["valid"])
    assert(result["state"]["units"][1]["hp"] < plane["hp"])
    assert(Codec.decode(Codec.encode(result["state"])) == result["state"])
    assert(not Session.attack(result["state"],"A","X")["valid"])
    var ai_action: Dictionary = AI.step(air_defense)
    assert(ai_action["valid"] and ai_action["action"] == "attack")
    assert(ai_action["state"]["units"][1]["hp"] == result["state"]["units"][1]["hp"])
    assert(air_defense["units"][1]["hp"] == plane["hp"])

    # Existing version 1 saves remain EXACTLY unchanged when fields are absent.
    var legacy: Dictionary = Session.start([soldier,rival],Scenarios.terrain(0))
    var raw: String = Codec.encode(legacy)
    assert(not raw.is_empty())
    assert(not raw.contains("domain"))
    assert(Codec.decode(raw) == legacy)

    # Both JSON ingestion and export reject malformed/falsified domain claims.
    for malicious in [
        {"domain":"space"},
        {"domain":7},
        {"target_domains":["space"]},
        {"target_domains":["air","air"]},
        {"target_domains":"air"},
        {"target_domains":[42]}
    ]:
        var invalid: Dictionary = air_defense.duplicate(true)
        invalid["units"][0].merge(malicious,true)
        assert(Codec.encode(invalid).is_empty())
        var forged: Dictionary = JSON.parse_string(Codec.encode(air_defense))
        for key in malicious:
            forged["units"][0][key] = malicious[key]
        assert(Codec.decode(JSON.stringify(forged)).is_empty())
    print("PASS domain target legality: ground/air/naval, anti-air, previews, AI, strict JSON, legacy saves")
    _check_target_mask_parity()
    quit(0)

# Exact prior validation and membership contract, including Variant types.
func _reference_targets(value: Variant) -> bool:
    if not value is Array or value.size() > Domains.TYPES.size():
        return false
    var seen: Dictionary = {}
    for target in value:
        if not Domains.valid_domain(target) or seen.has(target):
            return false
        seen[target] = true
    return true

func _reference_can_attack(attacker: Dictionary, defender: Dictionary) -> bool:
    var source: String = Domains.domain(attacker)
    var destination: String = Domains.domain(defender)
    if source.is_empty() or destination.is_empty():
        return false
    var allowed: Variant = attacker.get("target_domains",[Domains.GROUND])
    return _reference_targets(allowed) and destination in allowed

func _check_target_mask_parity() -> void:
    var pool: Array = ["ground","air","naval","space",null,42,StringName("air"),true]
    var profiles: Array = [{},{"domain":"ground"},{"domain":"air"},{"domain":"naval"},{"domain":"space"},{"domain":null},{"domain":StringName("air")}]
    var lists: Array = []
    for length in range(5):
        var combinations := 1
        for i in range(length):
            combinations *= pool.size()
        for code in range(combinations):
            var value: Array = []
            var cursor: int = code
            for i in range(length):
                value.append(pool[cursor%pool.size()])
                cursor /= pool.size()
            lists.append(value)
    lists.append_array([null,"air",42,true,{},PackedStringArray(["air"])])
    var compared := 0
    for value in lists:
        assert(Domains.valid_targets(value) == _reference_targets(value))
        for src in profiles:
            var attacker: Dictionary = src.duplicate()
            attacker["target_domains"] = value
            for defender in profiles:
                assert(Domains.can_attack(attacker,defender) == _reference_can_attack(attacker,defender))
                compared += 1
    for attacker in profiles:
        for defender in profiles:
            assert(Domains.can_attack(attacker,defender) == _reference_can_attack(attacker,defender))
            compared += 1
    assert(lists.size() == 4687 and compared == 229712)
    # Benchmark only valid lists representative of gameplay. Alternate
    # ABBA/BAAB on the same data and verify each arm's result count.
    var attackers: Array = []
    for value in lists:
        if not _reference_targets(value):
            continue
        for src in profiles.slice(0,4):
            var attacker: Dictionary = src.duplicate()
            attacker["target_domains"] = value
            attackers.append(attacker)
    var before: Array[float] = []
    var after: Array[float] = []
    for sample in range(32):
        var ticks := [0,0]
        var hits := [0,0]
        for arm in ([0,1,1,0] if sample%2 == 0 else [1,0,0,1]):
            var started: int = Time.get_ticks_usec()
            for repeat in range(12):
                for attacker in attackers:
                    for defender in profiles.slice(0,4):
                        if (_reference_can_attack(attacker,defender) if arm == 0 else Domains.can_attack(attacker,defender)):
                            hits[arm] += 1
            ticks[arm] += Time.get_ticks_usec()-started
        assert(hits[0] == hits[1])
        before.append(ticks[0]/2.0)
        after.append(ticks[1]/2.0)
    before.sort()
    after.sort()
    print("DOMAIN_TARGET_AB " + JSON.stringify({"samples":32,"checks_per_arm":attackers.size()*4*12,
        "baseline_median_us":(before[15]+before[16])/2.0,"mask_median_us":(after[15]+after[16])/2.0,
        "baseline_p95_us":before[30],"mask_p95_us":after[30]}))
    print("PASS domain target mask: 4687 target values, 229712 exact attack decisions, legacy and malformed parity")
