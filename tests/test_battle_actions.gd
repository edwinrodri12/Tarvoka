extends SceneTree
const Battle = preload("res://scripts/core/BattleActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")

func _initialize() -> void:
    var units := [
        {"id": "a", "faction": 0, "hp": 10, "attack": 6, "defense": 1, "pos": Vector2i(1, 1), "acted": false},
        {"id": "b", "faction": 1, "hp": 5, "attack": 4, "defense": 1, "pos": Vector2i(2, 1), "acted": false}
    ]
    var hit: Dictionary = Battle.attack(units, "a", "b", 0)
    assert(hit["valid"])
    assert(hit["damage"] == 5)
    assert(hit["units"][1]["hp"] == 0)
    assert(hit["units"][0]["acted"])
    assert(hit["winner"] == 0)
    assert(units[1]["hp"] == 5)
    assert(not Battle.attack(hit["units"], "a", "b", 0)["valid"])
    assert(not Battle.attack(units, "a", "a", 0)["valid"])
    assert(not Battle.attack(units, "a", "missing", 0)["valid"])
    assert(not Battle.attack(units, "b", "a", 0)["valid"])
    var far: Array = units.duplicate(true)
    far[1]["pos"] = Vector2i(9, 7)
    assert(not Battle.attack(far, "a", "b", 0)["valid"])
    var duplicate: Array = units.duplicate(true)
    duplicate.append({"id": "a", "faction": 1, "hp": 10, "pos": Vector2i(5, 5)})
    var rejected: Dictionary = Battle.attack(duplicate, "a", "b", 0)
    assert(not rejected["valid"])
    assert(rejected["units"] == duplicate)
    assert(duplicate[1]["hp"] == 5)
    var missing_id: Array = units.duplicate(true)
    missing_id.append({"faction": 1, "hp": 10})
    assert(not Battle.attack(missing_id, "a", "b", 0)["valid"])
    for positions in [[Vector2i(-1, 1), Vector2i(0, 1)], [Vector2i(9, 7), Vector2i(10, 7)], [Vector2i(1, -1), Vector2i(1, 0)], [Vector2i(1, 7), Vector2i(1, 8)]]:
        var off_board: Array = units.duplicate(true)
        off_board[0]["pos"] = positions[0]
        off_board[1]["pos"] = positions[1]
        var invalid: Dictionary = Battle.attack(off_board, "a", "b", 0)
        assert(not invalid["valid"])
        assert(invalid["units"] == off_board)
    _check_attack_index_parity()
    print("PASS: battle attack integration")
    quit(0)

# Frozen immediate predecessor; only function name and Battle helper qualifications changed.
func _attack_reference(units: Array, attacker_id: String, defender_id: String, faction: int, allow_counter: bool = true, grid_size: Vector2i = Vector2i(10,8), terrain: Array = [], economy: Dictionary = {}, camps: Array = []) -> Dictionary:
    var result: Array = units.duplicate(true)
    # All invalid exits precede mutation, so the initial detached army
    # copy can be returned without copying the entire input a second time.
    # Reject ambiguous identifiers before resolving any combat action.
    var seen_ids := {}
    for unit in result:
        if not (unit is Dictionary):
            return {"valid": false, "units": result}
        var uid = unit.get("id", null)
        if not (uid is String) or uid.is_empty() or seen_ids.has(uid):
            return {"valid": false, "units": result}
        seen_ids[uid] = true
    var attacker_index := -1
    var defender_index := -1
    for i in range(result.size()):
        var unit = result[i]
        if not (unit is Dictionary):
            continue
        if str(unit.get("id", "")) == attacker_id:
            attacker_index = i
        if str(unit.get("id", "")) == defender_id:
            defender_index = i
    if attacker_index < 0 or defender_index < 0 or attacker_index == defender_index:
        return {"valid": false, "units": result}
    var attacker: Dictionary = result[attacker_index]
    var defender: Dictionary = result[defender_index]
    if not Turns.can_act(attacker, faction) or not Logistics.can_fire(attacker) or int(defender.get("hp", 0)) <= 0:
        return {"valid": false, "units": result}
    if int(defender.get("faction", -1)) == faction:
        return {"valid": false, "units": result}
    var a_pos = attacker.get("pos", Vector2i(-999, -999))
    var d_pos = defender.get("pos", Vector2i(-999, -999))
    if not (a_pos is Vector2i) or not (d_pos is Vector2i):
        return {"valid": false, "units": result}
    # Reject off-board combat even when two invalid coordinates are adjacent.
    if not Battle._inside_board(a_pos,grid_size) or not Battle._inside_board(d_pos,grid_size):
        return {"valid": false, "units": result}
    if not Turns.in_attack_range(attacker, defender):
        return {"valid": false, "units": result}
    var exchange: Dictionary = Battle.preview_exchange(attacker, defender, allow_counter, terrain, economy, result, camps)
    if not bool(exchange["valid"]):
        return {"valid": false, "units": result}
    defender["hp"] = int(exchange["defender_hp"])
    attacker["hp"] = int(exchange["attacker_hp"])
    Logistics.consume_attack(attacker)
    if bool(exchange["counter_spent"]):
        Logistics.consume_attack(defender)
        defender["reacted"] = true
    attacker["acted"] = true
    var consumed: bool = str(attacker.get("role", "")) in Battle.ONE_WAY_ROLES
    if consumed:
        # An executed one-way attack removes its own platform even if the
        # target survives. Dead units keep their ID for old save compatibility.
        attacker["hp"] = 0
    return {
        "valid": true, "units": result, "damage": int(exchange["damage"]),
        "counter_damage": int(exchange["counter_damage"]),
        "counter_spent": bool(exchange["counter_spent"]),
        "terrain_attack_bonus":int(exchange["terrain_attack_bonus"]),
        "terrain_defense_cover":int(exchange["terrain_defense_cover"]),
        "flanked":bool(exchange["flanked"]),
        "consumed_unit_id": attacker_id if consumed else "",
        "winner": Turns.winner(result)
    }

func _fixture(dims:Vector2i,side:int,profile:String,placement:String)->Array:
    var origin:=Vector2i(2 if side==0 else dims.x-3,2)
    var enemy:=origin+(Vector2i.RIGHT if side==0 else Vector2i.LEFT)
    var a:Dictionary
    var b:Dictionary
    if profile=="legacy":
        a={"id":"a","faction":side,"hp":10,"attack":6,"defense":1,"pos":origin,"acted":false}
        b={"id":"b","faction":1-side,"hp":10,"attack":4,"defense":1,"pos":enemy,"acted":false}
    else:
        a=Roles.make_unit("a",side,origin,"tank" if profile=="ground" else "fighter")
        b=Roles.make_unit("b",1-side,enemy,"line" if profile=="ground" else "fighter")
    a["extension"]={"nested":[{"value":"a"}]}
    b["extension"]={"nested":[{"value":"b"}]}
    var count:int=48 if dims.x==10 else (128 if dims.x==24 else 256)
    var army:Array=[]
    for y in range(dims.y):
        for x in range(dims.x):
            var cell:=Vector2i(x,y)
            if cell in [origin,enemy] or army.size()>=count-2:
                continue
            var id:int=army.size()
            var unit:Dictionary={"id":"filler-%d"%id,"faction":id%2,"hp":10,"attack":2,
                "defense":1,"pos":cell,"acted":false,"extension":{"nested":[{"value":id}]}}
            army.append(unit)
        if army.size()>=count-2:
            break
    var at:int=0 if placement=="front" else (army.size()/2 if placement=="middle" else army.size())
    army.insert(at,a)
    army.insert(at+1,b)
    assert(army.size()==count)
    return army

func _unit(army:Array,id:String)->Dictionary:
    for unit in army:
        if unit is Dictionary and unit.get("id")==id:
            return unit
    return {}

func _check_attack_index_parity()->void:
    var checked:=0
    var samples:=0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var terrain:Array=[]
        for y in range(dims.y):
            var row:Array=[]
            row.resize(dims.x)
            row.fill("plain")
            terrain.append(row)
        for side in [0,1]:
            for profile in ["legacy","ground","air"]:
                for placement in ["front","middle","late"]:
                    var base:Array=_fixture(dims,side,profile,placement)
                    for counter in [false,true]:
                        for variant in ["normal","missing_attacker","missing_defender","self","wrong_side",
                                "duplicate_tail","non_dictionary_tail","empty_id_tail","nonstring_tail",
                                "offboard","far","acted","dead","empty_ammo"]:
                            var army:Array=base.duplicate(true)
                            var a_id:="a"
                            var b_id:="b"
                            var faction:int=side
                            var a:Dictionary=_unit(army,"a")
                            var b:Dictionary=_unit(army,"b")
                            match variant:
                                "missing_attacker": a_id="absent"
                                "missing_defender": b_id="absent"
                                "self": b_id="a"
                                "wrong_side": faction=1-side
                                "duplicate_tail": army.append({"id":"a","hp":10})
                                "non_dictionary_tail": army.append(null)
                                "empty_id_tail": army.append({"id":"","hp":10})
                                "nonstring_tail": army.append({"id":123,"hp":10})
                                "offboard": b["pos"]=Vector2i(-1,0)
                                "far": b["pos"]=Vector2i(dims.x-1 if side==0 else 0,dims.y-1)
                                "acted": a["acted"]=true
                                "dead": b["hp"]=0
                                "empty_ammo": a["ammo"]=0
                            var before:Array=army.duplicate(true)
                            var expected:Dictionary=_attack_reference(army,a_id,b_id,faction,counter,dims,terrain)
                            var actual:Dictionary=Battle.attack(army,a_id,b_id,faction,counter,dims,terrain)
                            assert(actual==expected and actual.keys()==expected.keys() and army==before)
                            if variant=="normal":
                                assert(actual["valid"],profile)
                            elif variant!="empty_ammo":
                                assert(not actual["valid"],variant)
                            # Both valid and invalid results must retain their own nested data.
                            var expected_before:Dictionary=expected.duplicate(true)
                            var detached:Dictionary=_unit(actual["units"],"b")
                            detached["extension"]["nested"][0]["value"]="changed"
                            assert(army==before and expected==expected_before)
                            checked+=1
        for placement in ["front","middle","late"]:
            var army:Array=_fixture(dims,0,"legacy",placement)
            var before:Array=army.duplicate(true)
            var expected:Dictionary=_attack_reference(army,"a","b",0,true,dims,terrain)
            assert(expected["valid"])
            var reference:Array[float]=[]
            var indexed:Array[float]=[]
            for sample in range(12):
                var ticks:=[0,0]
                for arm in ([0,1,1,0] if sample%2==0 else [1,0,0,1]):
                    var began:int=Time.get_ticks_usec()
                    var actual:Dictionary=Battle.attack(army,"a","b",0,true,dims,terrain) if arm==1 else _attack_reference(army,"a","b",0,true,dims,terrain)
                    ticks[arm]+=Time.get_ticks_usec()-began
                    assert(actual==expected)
                reference.append(ticks[0]/2.0)
                indexed.append(ticks[1]/2.0)
                samples+=1
            reference.sort()
            indexed.sort()
            assert(army==before)
            print("ATTACK_INDEX_AB "+JSON.stringify({"map":"%dx%d"%[dims.x,dims.y],"placement":placement,
                "units":army.size(),"samples":12,"order":"ABBA/BAAB",
                "reference_median_us":(reference[5]+reference[6])/2.0,
                "indexed_median_us":(indexed[5]+indexed[6])/2.0,
                "reference_p95_us":reference[11],"indexed_p95_us":indexed[11]}))
    assert(checked==1512 and samples==108)
    print("PASS attack roster index: 1512 exact exchanges and denials, nested result isolation and 108 paired samples")
