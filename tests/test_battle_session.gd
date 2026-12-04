extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")

func _initialize() -> void:
    var terrain := []
    for y in range(8):
        var row := []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    var units := [
        {"id": "red", "faction": 0, "hp": 10, "pos": Vector2i(1, 1), "move_points": 3, "attack": 10, "defense": 0, "cover": 0, "acted": true},
        {"id": "blue", "faction": 1, "hp": 3, "pos": Vector2i(3, 1), "move_points": 3, "attack": 2, "defense": 0, "cover": 0, "acted": true}
    ]
    var state: Dictionary = Session.start(units, terrain)
    assert(not state["units"][0]["acted"])
    assert(units[0]["acted"]) # start must not mutate input
    # Invalid initial faction falls back to a playable faction 0.
    var invalid_start: Dictionary = Session.start(units, terrain, 99)
    assert(invalid_start["faction"] == 0)
    assert(not invalid_start["units"][0]["acted"])
    assert(invalid_start["units"][1]["acted"])
    var moved: Dictionary = Session.move(state, "red", Vector2i(2, 1))
    assert(moved["valid"])
    assert(moved["state"]["units"][0]["pos"] == Vector2i(2, 1))
    assert(state["units"][0]["pos"] == Vector2i(1, 1))
    assert(moved["state"]["units"][0]["moved"] and not moved["state"]["units"][0]["acted"])
    assert(not Session.move(moved["state"], "red", Vector2i(2, 2))["valid"])
    var immediate: Dictionary = Session.attack(moved["state"], "red", "blue")
    assert(immediate["valid"] and immediate["state"]["winner"] == 0)
    assert(immediate["state"]["units"][0]["acted"])
    assert(not Session.attack(immediate["state"], "red", "blue")["valid"])
    var next: Dictionary = Session.end_turn(moved["state"])
    assert(next["valid"] and next["state"]["faction"] == 1)
    assert(not Session.move(next["state"], "red", Vector2i(2, 2))["valid"])
    var back: Dictionary = Session.end_turn(next["state"])
    var won: Dictionary = Session.attack(back["state"], "red", "blue")
    assert(won["valid"] and won["state"]["winner"] == 0)
    assert(not Session.end_turn(won["state"])["valid"])
    assert(not Session.attack(won["state"], "red", "blue")["valid"])
    _check_layered_weather_save()
    print("PASS battle session: move, turn ownership, attack, victory, immutability, faction fallback")
    quit(0)

# Integration coverage: official unit profiles and persistent stock,
# exact HUD/action parity on a narrow corridor, with a real weather cycle.
func _check_layered_weather_save() -> void:
    var corridor: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("road" if y == 3 else "water")
        corridor.append(row)
    for weather in ["clear","rain","snow"]:
        var army: Array = [
            Roles.make_unit("APC",0,Vector2i(1,3),"apc"),
            Roles.make_unit("ALLY",0,Vector2i(2,3),"line"),
            Roles.make_unit("AIR",1,Vector2i(4,3),"uav_recon"),
            Roles.make_unit("ENEMY",1,Vector2i(7,3),"line")
        ]
        army = Logistics.equip_army(army)
        var expected_cost: int = 5 if weather == "snow" else 2
        army[0]["fuel"] = expected_cost
        var start: Dictionary = Session.start(army,corridor,0,false,false,false,false,false,weather,true)
        assert(Codec.decode(Codec.encode(start)) == start)
        var snapshot: Dictionary = start.duplicate(true)
        var hints: Dictionary = Hints.for_unit(start,"APC")["moves"]
        assert(hints.get(Vector2i(4,3),-1) == expected_cost)
        assert(not hints.has(Vector2i(2,3)))
        assert(not hints.has(Vector2i(7,3)))
        for y in range(8):
            for x in range(10):
                var cell := Vector2i(x,y)
                var result: Dictionary = Session.move(start,"APC",cell)
                assert(result["valid"] == hints.has(cell))
                if result["valid"]:
                    assert(result["state"]["units"][0]["fuel"] == expected_cost - int(hints[cell]))
        assert(start == snapshot)
        var moved: Dictionary = Session.move(start,"APC",Vector2i(4,3))
        assert(moved["valid"])
        var persisted: Dictionary = moved["state"]
        assert(persisted["units"][0]["fuel"] == 0)
        assert(persisted["units"][0]["pos"] == persisted["units"][2]["pos"])
        assert(persisted["units"][0]["moved"] and not persisted["units"][0]["acted"])
        assert(persisted["units"][2] == snapshot["units"][2])
        assert(Codec.decode(Codec.encode(persisted)) == persisted)
        assert(Hints.for_unit(persisted,"APC")["moves"].is_empty())
        var depleted: Dictionary = start.duplicate(true)
        depleted["units"][0]["fuel"] = expected_cost - 1
        assert(not Hints.for_unit(depleted,"APC")["moves"].has(Vector2i(4,3)))
        assert(not Session.move(depleted,"APC",Vector2i(4,3))["valid"])
        # Save/reload after both factions complete a turn. A ground vehicle
        # stays out of fuel, whereas the enemy aircraft pays turn upkeep.
        var enemy_turn: Dictionary = Session.end_turn(persisted)
        assert(enemy_turn["valid"] and enemy_turn["state"]["faction"] == 1)
        var our_turn: Dictionary = Session.end_turn(enemy_turn["state"])
        assert(our_turn["valid"] and our_turn["state"]["faction"] == 0)
        var resumed: Dictionary = Codec.decode(Codec.encode(our_turn["state"]))
        assert(resumed == our_turn["state"])
        assert(resumed["weather"] == weather and resumed["weather_cycle"]["remaining"] == 2)
        assert(resumed["units"][0]["fuel"] == 0 and not resumed["units"][0]["moved"])
        assert(resumed["units"][2]["fuel"] == snapshot["units"][2]["fuel"] - 1)
        assert(Hints.for_unit(resumed,"APC")["moves"].is_empty())
