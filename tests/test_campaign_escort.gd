extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Escort = preload("res://scripts/core/CampaignEscort.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const EXIT := Vector2i(1,4)
const BLOCKED: Array[Vector2i] = [Vector2i(5,4)]
var comparisons := 0

func _map(dims: Vector2i) -> Array:
    var terrain: Array = Scenarios.terrain(0,dims)
    terrain[4][6] = "forest"
    terrain[5][7] = "water"
    return terrain

func _army() -> Array:
    return [
        Roles.make_unit("P",0,Vector2i(7,3),"piercer"),
        Roles.make_unit("G",0,Vector2i(2,2),"line"),
        Roles.make_unit("X",1,Vector2i(6,5),"tank"),
        Roles.make_unit("AIR",0,Vector2i(7,4),"fighter")
    ]

func _verify(convoy: Dictionary, army: Array, terrain: Array) -> void:
    var frozen: Dictionary = convoy.duplicate(true)
    var original: Array = army.duplicate(true)
    var dims: Vector2i = Vector2i(terrain[0].size(),terrain.size())
    for id in ["P","G","X","AIR","MISSING"]:
        var legal: Dictionary = Escort.quote(convoy,army,id,0,EXIT,terrain,BLOCKED)
        for y in range(dims.y):
            for x in range(dims.x):
                var cell := Vector2i(x,y)
                var result: Dictionary = Escort.advance(convoy,army,id,0,cell,EXIT,terrain,BLOCKED)
                assert(result["valid"] == legal.has(cell))
                if result["valid"]:
                    assert(result["cost"] == legal[cell] and result["convoy"]["pos"] == cell)
                    assert(result["convoy"]["moved"] and result["convoy"]["arrived"] == (cell == EXIT))
                    for unit in result["units"]:
                        if unit["id"] == id:
                            assert(unit["acted"] and unit["moved"])
                else:
                    assert(result["convoy"] == convoy and result["units"] == army and result["cost"] == 0)
                result["convoy"]["id"] = "changed"
                result["units"][0]["hp"] = 0
                assert(convoy == frozen and army == original)
                comparisons += 1
        legal.clear()

func _relocate(army: Array, to: Vector2i, terrain: Array) -> Array:
    var result: Dictionary = Move.move(Turns.begin_turn(army,0),"P",to,0,terrain)
    assert(result["valid"],"Escort must move legally to %s" % to)
    return result["units"]

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var terrain: Array = _map(dims)
        var army: Array = _army()
        var convoy: Dictionary = Escort.start("CONVOY",Vector2i(7,4),EXIT,terrain)
        assert(Escort.valid(convoy,EXIT,terrain))
        var legal: Dictionary = Escort.quote(convoy,army,"P",0,EXIT,terrain,BLOCKED)
        assert(legal[Vector2i(6,4)] == 2)
        assert(not legal.has(Vector2i(7,3)) and not legal.has(Vector2i(7,5)) and not legal.has(Vector2i(5,4)))
        assert(Escort.quote(convoy,army,"P",1,EXIT,terrain,BLOCKED).is_empty())
        assert(Escort.quote(convoy,army,"AIR",0,EXIT,terrain,BLOCKED).is_empty())
        _verify(convoy,army,terrain)
        var invalid: Dictionary = convoy.duplicate(true)
        invalid["arrived"] = true
        assert(not Escort.valid(invalid,EXIT,terrain))
        invalid = convoy.duplicate(true)
        invalid["pos"] = Vector2i(7,5)
        assert(not Escort.valid(invalid,EXIT,terrain))
        var overlapping: Array = army.duplicate(true)
        overlapping[1]["pos"] = convoy["pos"]
        assert(Escort.quote(convoy,overlapping,"P",0,EXIT,terrain,BLOCKED).is_empty())
        var dead: Array = army.duplicate(true)
        dead[0]["hp"] = 0
        assert(Escort.quote(convoy,dead,"P",0,EXIT,terrain,BLOCKED).is_empty())
        var used: Array = army.duplicate(true)
        used[0]["acted"] = true
        assert(Escort.quote(convoy,used,"P",0,EXIT,terrain,BLOCKED).is_empty())
        var duplicate_ids: Array = army.duplicate(true)
        duplicate_ids[1]["id"] = "P"
        assert(Escort.quote(convoy,duplicate_ids,"P",0,EXIT,terrain,BLOCKED).is_empty())

    var terrain: Array = _map(Vector2i(10,8))
    var army: Array = _army()
    var convoy: Dictionary = Escort.start("CONVOY",Vector2i(7,4),EXIT,terrain)
    var route: Array = [
        [Vector2i(7,3),Vector2i(6,4)],
        [Vector2i(7,4),Vector2i(6,3)],
        [Vector2i(6,4),Vector2i(5,3)],
        [Vector2i(6,3),Vector2i(4,3)],
        [Vector2i(5,3),Vector2i(3,3)],
        [Vector2i(4,3),Vector2i(2,3)],
        [Vector2i(3,3),Vector2i(1,3)],
        [Vector2i(2,3),Vector2i(1,4)]
    ]
    for turn in range(route.size()):
        if turn > 0:
            convoy = Escort.begin_turn(convoy)
            army = _relocate(army,route[turn][0],terrain)
        var target: Vector2i = route[turn][1]
        var result: Dictionary = Escort.advance(convoy,army,"P",0,target,EXIT,terrain,BLOCKED)
        assert(result["valid"],"Failed escort route on turn %d" % (turn+1))
        convoy = result["convoy"]
        army = result["units"]
        assert(Escort.valid(convoy,EXIT,terrain))
        assert(Escort.quote(convoy,army,"P",0,EXIT,terrain,BLOCKED).is_empty())
        assert(convoy["arrived"] == (turn == route.size()-1))
    assert(convoy["pos"] == EXIT and convoy["arrived"])
    assert(Escort.begin_turn(convoy) == convoy)
    assert(not Escort.advance(convoy,Turns.begin_turn(army,0),"P",0,Vector2i(2,4),EXIT,terrain,BLOCKED)["valid"])
    assert(comparisons == 8560)
    print("PASS campaign escort primitive: %d exact previews, 8-turn detour, action cost, physical obstacles and detached state" % comparisons)
    quit(0)
