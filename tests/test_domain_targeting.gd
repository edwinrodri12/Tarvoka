extends SceneTree

const Domains = preload("res://scripts/core/Domains.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Roster = preload("res://scripts/core/UnitRosterContract.gd")
const Rules = preload("res://scripts/core/Rules.gd")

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
    _check_exhaustive_target_parity()
    _check_roster_board_parity()
    quit(0)

# Independent reference for the registered domain and membership contract.
# Retain the validated cases without adopting the slower experimental mask.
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

func _check_exhaustive_target_parity() -> void:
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
    print("PASS exhaustive domain targeting: 4687 target values, 229712 exact attack decisions, legacy and malformed parity")

# Frozen full-board authority; validation cannot stop at the selected ID.
func _reference_roster_scan(units:Array,terrain:Array,unit_id:String)->Dictionary:
    if units.size()>Roster.MAX_UNITS or terrain.is_empty():
        return {}
    var selected:Dictionary={}
    var ids:Dictionary={}
    var occupied:Dictionary={}
    for unit in units:
        if not unit is Dictionary or not Roster.valid_fields(unit) or ids.has(unit["id"]):
            return {}
        ids[unit["id"]]=true
        var pos:Vector2i=unit["pos"]
        if not Rules.inside(pos,terrain) or not terrain[pos.y] is Array or pos.x>=terrain[pos.y].size():
            return {}
        if unit["hp"]>0:
            var key:=Vector3i(pos.x,pos.y,1 if Domains.layer(unit)==Domains.AIR else 0)
            if occupied.has(key) or not terrain[pos.y][pos.x] is String or Rules.movement_cost_for(terrain[pos.y][pos.x],Domains.domain(unit))<0:
                return {}
            occupied[key]=true
        if unit["id"]==unit_id:
            selected=unit
    return {"valid":true,"unit":selected}

func _check_roster_board_parity() -> void:
    var checked := 0
    var rejected := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var terrain: Array = []
        for y in range(dims.y):
            var row: Array = []
            row.resize(dims.x)
            row.fill("water" if y == 0 else "plain")
            terrain.append(row)
        var before: Array[float] = []
        var after: Array[float] = []
        for side in [0,1]:
            for reverse in [false,true]:
                for layered in [false,true]:
                    var army: Array = []
                    var desired: int = 48 if dims.x == 10 else (128 if dims.x == 24 else 256)
                    for y in range(dims.y):
                        for x in range(dims.x):
                            if army.size() >= desired:
                                continue
                            var id: int = army.size()
                            var role: String = "submarine" if y == 0 else ["line","scout","tank","attack_heli"][id%4]
                            army.append(Roles.make_unit("R%d"%id,(id+side)%2,Vector2i(x,y),role))
                    if layered:
                        # A ship and an aircraft may occupy the same water tile.
                        army[-1] = Roles.make_unit(army[-1]["id"],side,army[0]["pos"],"attack_heli")
                    if reverse:
                        army.reverse()
                    var frozen: Array = army.duplicate(true)
                    var selected_id: String = army[0]["id"]
                    var expected: Dictionary = {}
                    var actual: Dictionary = {}
                    var ticks := [0,0]
                    for arm in ([0,1,1,0] if checked%2 == 0 else [1,0,0,1]):
                        var started: int = Time.get_ticks_usec()
                        for repeat in range(8):
                            if arm == 0:
                                expected = _reference_roster_scan(army,terrain,selected_id)
                            else:
                                actual = Roster._scan_board(army,terrain,selected_id)
                        ticks[arm] += Time.get_ticks_usec()-started
                    before.append(ticks[0]/2.0)
                    after.append(ticks[1]/2.0)
                    assert(actual == expected and actual.get("valid",false) and army == frozen)
                    assert(Roster.find_unit_on_board(army,terrain,selected_id) == army[0])
                    assert(Roster.find_unit_on_board(army,terrain,"missing").is_empty())
                    assert(Roster.valid_army_on_board(army,terrain))
                    for defect in ["id","position","domain","stock","layer","row","first_row","tile"]:
                        var bad: Array = army.duplicate(true)
                        var map: Array = terrain.duplicate(true)
                        match defect:
                            "id":
                                bad[-1]["id"] = selected_id
                            "position":
                                bad[-1]["pos"] = Vector2i(dims.x,0)
                            "domain":
                                bad[-1]["domain"] = "space"
                            "stock":
                                bad[-1]["fuel"] = -1
                            "layer":
                                var pos: Vector2i = bad[0]["pos"]
                                bad[-1] = bad[0].duplicate(true)
                                bad[-1]["id"] = "collision"
                                bad[-1]["pos"] = pos
                            "row":
                                var pos: Vector2i = bad[-1]["pos"]
                                map[pos.y] = []
                            "first_row":
                                map[0] = null
                            "tile":
                                var pos: Vector2i = bad[-1]["pos"]
                                map[pos.y][pos.x] = null
                        assert(_reference_roster_scan(bad,map,selected_id).is_empty())
                        assert(Roster.find_unit_on_board(bad,map,selected_id).is_empty())
                        assert(not Roster.valid_army_on_board(bad,map))
                        rejected += 1
                    assert(army == frozen)
                    checked += 1
        assert(before.size() == 8 and after.size() == 8)
        before.sort()
        after.sort()
        print("ROSTER_BOARD_AB " + JSON.stringify({"map":"%dx%d"%[dims.x,dims.y],"samples":8,"scans_per_arm":8,
            "baseline_median_us":(before[3]+before[4])/2.0,"indexed_median_us":(after[3]+after[4])/2.0,
            "baseline_p95_us":before[7],"indexed_p95_us":after[7]}))
    # The historical empty-army contract does not validate unused rows.
    assert(Roster.valid_army_on_board([], [null]) == _reference_roster_scan([], [null], "").get("valid",false))
    assert(not Roster.valid_army_on_board([], []))
    assert(checked == 24 and rejected == 192)
    print("PASS roster board dimensions: 24 exact armies, 192 late denials, layered occupancy and legacy rows")
