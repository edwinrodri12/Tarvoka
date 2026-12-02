extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")

func _signature(order: Dictionary) -> Array:
    return [order.get("valid",false),order.get("action",""),order.get("reason",""),
        order.get("unit_id",""),order.get("destination",Vector2i(-1,-1)),
        order.get("attacker_id",""),order.get("defender_id",""),order.get("target_id","")]

func _initialize() -> void:
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    for side in [0,1]:
        var start := Vector2i(2,3) if side == 0 else Vector2i(7,3)
        var forward := Vector2i.RIGHT if side == 0 else Vector2i.LEFT
        var remote := Vector2i(9,7) if side == 0 else Vector2i(0,7)
        for fog in [false,true]:
            var army: Array = [Roles.make_unit("A",side,start,"tank"),
                Roles.make_unit("X",1-side,start+forward,"tank"),
                Roles.make_unit("L",1-side,start+forward+Vector2i.DOWN,"logistics"),
                Roles.make_unit("Y",1-side,remote,"line")]
            army[0]["vision"] = 3
            var armed: Dictionary = Session.start(Logistics.equip_army(army),terrain,side,fog)
            assert(Visibility.is_unit_visible(armed,side,"X") and Visibility.is_unit_visible(armed,side,"L"))
            var dry: Dictionary = armed.duplicate(true)
            dry["units"][1]["ammo"] = 0
            dry["units"][1]["fuel"] = 0
            dry["units"][1]["reacted"] = true
            dry["units"][2]["fuel"] = 0
            dry["units"][2]["supply_ammo"] = 0
            dry["units"][2]["supply_fuel"] = 0
            dry["units"][2]["supply_used"] = true
            var snapshot: Dictionary = dry.duplicate(true)
            var a: Dictionary = Observation.for_faction(armed,side)
            var b: Dictionary = Observation.for_faction(dry,side)
            assert(a == b)
            assert(b["units"][0] == dry["units"][0])
            assert(b["units"][0].has("ammo") and b["units"][0].has("fuel"))
            var visible_count := 0
            for unit in b["units"]:
                if int(unit["faction"]) != side:
                    visible_count += 1
                    for key in Observation.PRIVATE_STOCK:
                        assert(not unit.has(key))
            assert(visible_count == (2 if fog else 3))
            assert(_signature(AI.step(dry)) == _signature(AI.step(armed)))
            # Planning does not invent ammunition: the real resolver still
            # distinguishes a capable counterattack from an exhausted one.
            var real_armed: Dictionary = Session.attack(armed,"A","X")
            var real_dry: Dictionary = Session.attack(dry,"A","X")
            assert(real_armed.get("valid",false) and real_dry.get("valid",false))
            assert(real_armed["counter_damage"] > 0 and real_dry["counter_damage"] == 0)
            assert(real_armed["damage"] == real_dry["damage"])
            assert(dry == snapshot and Codec.decode(Codec.encode(dry)) == dry)
            # Own empty stock remains a real constraint rather than being masked.
            var own_dry: Dictionary = armed.duplicate(true)
            own_dry["units"][0]["ammo"] = 0
            assert(Observation.for_faction(own_dry,side)["units"][0]["ammo"] == 0)
            assert(not Session.attack(own_dry,"A","X")["valid"])
    assert(Observation.for_faction({},-1).is_empty())
    print("PASS AI observation stock boundary: mirrored fog/clear, own stock intact, actual counterattack and save unchanged")
    quit(0)
