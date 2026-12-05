extends SceneTree

const Terrain = preload("res://scripts/core/TerrainTactics.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

static func _grid(size: Vector2i) -> Array:
    var output: Array = []
    for y in range(size.y):
        var row: Array = []
        for x in range(size.x):
            row.append("plain")
        output.append(row)
    return output

func _initialize() -> void:
    for size in [Vector2i(24,18),Vector2i(40,30)]:
        var arena: Array = _grid(size)
        var attacker_cell: Vector2i = Vector2i(size.x-4,size.y-4)
        var target_cell: Vector2i = attacker_cell+Vector2i.RIGHT
        arena[attacker_cell.y][attacker_cell.x] = "mountain"
        arena[target_cell.y][target_cell.x] = "forest"
        var friendly: Dictionary = Roles.make_unit("A",0,attacker_cell,"tank")
        var hostile: Dictionary = Roles.make_unit("B",1,target_cell,"tank")
        var initial: Dictionary = Session.start([friendly,hostile],arena,0,false,false,false,false)
        assert(Rules.valid_terrain(arena))
        assert(Terrain.tile_at(arena,attacker_cell) == "mountain")
        assert(Terrain.tile_at(arena,target_cell) == "forest")
        assert(Terrain.tile_at(arena,Vector2i(-1,0)).is_empty())
        assert(Terrain.tile_at(arena,Vector2i(size.x,size.y-1)).is_empty())
        var effects: Dictionary = Terrain.modifiers(friendly,hostile,arena,{},initial["units"])
        assert(int(effects["attack_bonus"]) == 1)
        assert(int(effects["defense_cover"]) == 1)
        assert(int(effects["height_delta"]) == 1)
        var actual: Dictionary = Session.attack(initial,"A","B")
        assert(actual.get("valid",false))
        assert(int(actual["terrain_attack_bonus"]) == 1)
        assert(int(actual["terrain_defense_cover"]) == 1)
        assert(int(actual["damage"]) > 0)
        assert(initial["units"][1]["hp"] == hostile["hp"])
        # Relocate the mountain disadvantage to the defender.
        var reverse: Dictionary = Terrain.modifiers(hostile,friendly,arena,{},initial["units"])
        assert(int(reverse["attack_bonus"]) == -1)
        assert(int(reverse["defense_cover"]) == 2)
    _check_safe_lookup()
    print("PASS full-map terrain tactics: 24x18 and 40x30 mountain, forest, uphill, counter-position and actual combat")
    quit(0)

# Regression recovered from #598; current tile_at already implements the fix.
static func _bad_maps() -> void:
    # Legacy Rules.inside(empty terrain) explicitly assumes a 10x8
    # movement grid. It may return true for (2,2) even without any rows.
    # Tile lookup must NOT turn that implicit movement convention into
    # an out-of-bounds Array access in combat previews.
    var absent: Array = []
    assert(Rules.inside(Vector2i(2,2),absent))
    assert(Terrain.tile_at(absent,Vector2i(2,2)) == "")
    assert(Terrain.tile_at(absent,Vector2i(0,0)) == "")
    assert(Terrain.tile_at(absent,Vector2i(-1,0)) == "")
    assert(Terrain.tile_at(absent,Vector2i(0,-1)) == "")

    var ragged: Array = [
        ["forest","plain","road"],["mountain"],[],
        ["water","plain"]]
    var unchanged: Array = ragged.duplicate(true)
    assert(Terrain.tile_at(ragged,Vector2i(0,0)) == "forest")
    assert(Terrain.tile_at(ragged,Vector2i(2,0)) == "road")
    assert(Terrain.tile_at(ragged,Vector2i(0,1)) == "mountain")
    assert(Terrain.tile_at(ragged,Vector2i(1,1)) == "")
    assert(Terrain.tile_at(ragged,Vector2i(0,2)) == "")
    assert(Terrain.tile_at(ragged,Vector2i(0,3)) == "water")
    assert(Terrain.tile_at(ragged,Vector2i(0,4)) == "")
    assert(Terrain.tile_at(ragged,Vector2i(3,3)) == "")
    assert(ragged == unchanged)

    var malformed: Array = [["plain"],42,{},null,["road"]]
    assert(Terrain.tile_at(malformed,Vector2i(0,0)) == "plain")
    assert(Terrain.tile_at(malformed,Vector2i(0,1)) == "")
    assert(Terrain.tile_at(malformed,Vector2i(0,2)) == "")
    assert(Terrain.tile_at(malformed,Vector2i(0,3)) == "")
    assert(Terrain.tile_at(malformed,Vector2i(0,4)) == "road")

static func _valid_map(width: int, height: int, seed: int) -> int:
    var size := Vector2i(width,height)
    var terrain: Array = Scenarios.seeded_terrain(seed,size)
    assert(Rules.valid_terrain(terrain))
    var original: Array = terrain.duplicate(true)
    var verified := 0
    for y in range(height):
        for x in range(width):
            var cell := Vector2i(x,y)
            assert(Terrain.tile_at(terrain,cell) == str(terrain[y][x]))
            verified += 1
    for outside in [Vector2i(-1,0),Vector2i(0,-1),
            Vector2i(width,0),Vector2i(0,height),
            Vector2i(width,height)]:
        assert(Terrain.tile_at(terrain,outside) == "")
    assert(original == terrain)
    return verified

func _check_safe_lookup() -> void:
    _bad_maps()
    var checked := _valid_map(10,8,634)
    checked += _valid_map(24,18,635)
    checked += _valid_map(40,30,636)
    assert(checked == 1712)
    print("PASS terrain safe lookup: 1712 valid cells, absent and malformed rows, immutable inputs")
