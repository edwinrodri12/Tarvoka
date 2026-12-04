extends SceneTree
const Move = preload("res://scripts/core/MoveActions.gd")

func _initialize() -> void:
    var terrain := []
    for y in range(8):
        var row := []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    terrain[1][2] = "forest"
    var units := [
        {"id": "a", "faction": 0, "hp": 10, "pos": Vector2i(1, 1), "move_points": 3, "acted": false},
        {"id": "b", "faction": 1, "hp": 10, "pos": Vector2i(4, 1), "move_points": 3, "acted": false}
    ]
    var moved: Dictionary = Move.move(units, "a", Vector2i(2, 1), 0, terrain)
    assert(moved["valid"])
    assert(moved["cost"] == 2)
    assert(moved["units"][0]["pos"] == Vector2i(2, 1))
    assert(moved["units"][0]["moved"] and not moved["units"][0]["acted"])
    assert(units[0]["pos"] == Vector2i(1, 1))
    assert(not units[0]["acted"])
    assert(not Move.move(moved["units"], "a", Vector2i(3, 1), 0, terrain)["valid"])
    assert(not Move.move(units, "a", Vector2i(4, 1), 0, terrain)["valid"])
    assert(not Move.move(units, "a", Vector2i(9, 7), 0, terrain)["valid"])
    assert(not Move.move(units, "a", Vector2i(-1, 1), 0, terrain)["valid"])
    assert(not Move.move(units, "a", Vector2i(2, 1), 1, terrain)["valid"])
    assert(not Move.move(units, "a", Vector2i(1, 1), 0, terrain)["valid"])
    var duplicate: Array = units.duplicate(true)
    duplicate.append(units[0].duplicate(true))
    assert(not Move.move(duplicate, "a", Vector2i(2, 1), 0, terrain)["valid"])
    var blocked: Array = units.duplicate(true)
    blocked[1]["pos"] = Vector2i(2, 1)
    assert(not Move.move(blocked, "a", Vector2i(2, 1), 0, terrain)["valid"])
    # Narrow one-tile corridor: mixed friendly ground units permit passage,
    # but cannot be destinations; enemy positions remain impassable.
    var corridor: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("road" if y == 3 else "water")
        corridor.append(row)
    var column: Array = [
        {"id":"T","faction":0,"hp":10,"pos":Vector2i(1,3),"move_points":4,"acted":false,"domain":"ground"},
        {"id":"A","faction":0,"hp":10,"pos":Vector2i(2,3),"move_points":3,"acted":false,"domain":"ground"},
        {"id":"B","faction":0,"hp":10,"pos":Vector2i(3,3),"move_points":3,"acted":false,"domain":"ground"},
        {"id":"X","faction":1,"hp":10,"pos":Vector2i(6,3),"move_points":3,"acted":false,"domain":"ground"}
    ]
    var through: Dictionary = Move.move(column,"T",Vector2i(4,3),0,corridor)
    assert(through["valid"] and through["cost"] == 3)
    assert(through["units"][0]["pos"] == Vector2i(4,3))
    assert(not Move.move(column,"T",Vector2i(2,3),0,corridor)["valid"])
    assert(not Move.move(column,"T",Vector2i(3,3),0,corridor)["valid"])
    assert(not Move.move(column,"T",Vector2i(7,3),0,corridor)["valid"])
    assert(column[0]["pos"] == Vector2i(1,3))
    # Motorized roads cost half a movement point per cell, rounded once
    # for the entire route. A different occupancy layer cannot block it.
    var mixed: Array = column.duplicate(true)
    mixed[0]["role"] = "tank"
    mixed[0]["ammo"] = 5
    mixed[0]["fuel"] = 2
    mixed.append({"id":"H","faction":1,"hp":10,"pos":Vector2i(4,3),"move_points":4,"acted":false,"domain":"air"})
    var snapshot: Array = mixed.duplicate(true)
    var layered: Dictionary = Move.move(mixed,"T",Vector2i(4,3),0,corridor)
    assert(layered["valid"] and layered["cost"] == 2)
    assert(layered["units"][0]["fuel"] == 0 and layered["units"][0]["ammo"] == 5)
    assert(layered["units"][0]["moved"] and not layered["units"][0]["acted"])
    assert(layered["units"][4] == snapshot[4] and mixed == snapshot)
    mixed[0]["fuel"] = 1
    var low_fuel: Array = mixed.duplicate(true)
    var denied: Dictionary = Move.move(mixed,"T",Vector2i(4,3),0,corridor)
    assert(not denied["valid"] and denied["units"] == low_fuel and mixed == low_fuel)
    # Returned failure snapshots must not alias the caller.
    denied["units"][0]["fuel"] = 99
    assert(mixed == low_fuel)
    # A same-layer enemy blocks transit; a defeated enemy does not.
    mixed[0]["fuel"] = 10
    mixed[3]["pos"] = Vector2i(4,3)
    var blocked_snapshot: Array = mixed.duplicate(true)
    assert(not Move.move(mixed,"T",Vector2i(5,3),0,corridor)["valid"])
    assert(mixed == blocked_snapshot)
    mixed[3]["hp"] = 0
    var past_wreck: Dictionary = Move.move(mixed,"T",Vector2i(5,3),0,corridor)
    assert(past_wreck["valid"] and past_wreck["cost"] == 2)
    assert(past_wreck["units"][0]["fuel"] == 8)
    # Ordinary terrain consumes whole points instead of the road bonus.
    var plain_corridor: Array = corridor.duplicate(true)
    for x in range(10):
        plain_corridor[3][x] = "plain"
    mixed[0]["fuel"] = 3
    var plain_move: Dictionary = Move.move(mixed,"T",Vector2i(4,3),0,plain_corridor)
    assert(plain_move["valid"] and plain_move["cost"] == 3)
    assert(plain_move["units"][0]["fuel"] == 0)
    mixed[0]["fuel"] = 2
    assert(not Move.move(mixed,"T",Vector2i(4,3),0,plain_corridor)["valid"])
    # Aircraft may share surface endpoints, never living air endpoints.
    var air_column: Array = [
        {"id":"F","faction":0,"hp":10,"pos":Vector2i(1,3),"move_points":4,"acted":false,"domain":"air","role":"fighter","ammo":5,"fuel":3},
        {"id":"AH","faction":0,"hp":10,"pos":Vector2i(2,3),"move_points":3,"acted":false,"domain":"air"},
        {"id":"ET","faction":1,"hp":10,"pos":Vector2i(4,3),"move_points":3,"acted":false,"domain":"ground"}
    ]
    var air_snapshot: Array = air_column.duplicate(true)
    var flight: Dictionary = Move.move(air_column,"F",Vector2i(4,3),0,corridor)
    assert(flight["valid"] and flight["cost"] == 3)
    assert(flight["units"][0]["fuel"] == 0 and air_column == air_snapshot)
    assert(not Move.move(air_column,"F",Vector2i(2,3),0,corridor)["valid"])
    air_column.append({"id":"EH","faction":1,"hp":10,"pos":Vector2i(4,3),"move_points":3,"acted":false,"domain":"air"})
    assert(not Move.move(air_column,"F",Vector2i(4,3),0,corridor)["valid"])
    print("PASS: movement action integration, transit, layered occupancy and fuel")
    quit(0)
