extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Civil = preload("res://scripts/core/CampaignCivilianEscort.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const EXIT := Vector2i(1,4)
const BLOCKED: Array[Vector2i] = [Vector2i(4,4)]
var comparisons := 0
var legal := 0

func _verify(groups: Array,army: Array,map: Array) -> void:
    var saved: Array = groups.duplicate(true)
    var old_army: Array = army.duplicate(true)
    for group_id in [Civil.IDS[0],Civil.IDS[1],"MISSING"]:
        for id in ["G1","G2","ENEMY","MISSING"]:
            var preview: Dictionary = Civil.quote(groups,group_id,army,id,0,EXIT,map,BLOCKED)
            for y in range(8):
                for x in range(10):
                    var cell := Vector2i(x,y)
                    var result: Dictionary = Civil.advance(groups,group_id,army,id,0,cell,EXIT,map,BLOCKED)
                    assert(result["valid"] == preview.has(cell))
                    if result["valid"]:
                        assert(result["cost"] == preview[cell] and Civil.valid(result["groups"],EXIT,map))
                        legal += 1
                    else:
                        assert(result["groups"] == groups and result["units"] == army and result["cost"] == 0)
                    result["groups"][0]["id"] = "mutated"
                    result["units"][0]["hp"] = 0
                    assert(groups == saved and army == old_army)
                    comparisons += 1

func _escort(groups: Array,army: Array,group_id: String,id: String,to: Vector2i,map: Array) -> Dictionary:
    var result: Dictionary = Civil.advance(groups,group_id,army,id,0,to,EXIT,map,BLOCKED)
    assert(result["valid"],"Escort %s via %s to %s" % [group_id,id,to])
    return result

func _move(army: Array,groups: Array,id: String,to: Vector2i,map: Array) -> Array:
    var routing: Array = map.duplicate(true)
    for cell in Civil.active_cells(groups,EXIT,map):
        routing[cell.y][cell.x] = "water"
    for cell in BLOCKED:
        routing[cell.y][cell.x] = "water"
    var action: Dictionary = Move.move(army,id,to,0,routing)
    assert(action["valid"],"Relocation %s to %s" % [id,to])
    return action["units"]

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var map: Array = Scenarios.terrain(0)
    var groups: Array = Civil.start(Vector2i(3,3),Vector2i(3,5),EXIT,map)
    var army: Array = [
        Roles.make_unit("G1",0,Vector2i(2,3),"line"),
        Roles.make_unit("G2",0,Vector2i(2,5),"scout"),
        Roles.make_unit("ENEMY",1,Vector2i(8,4),"line")
    ]
    assert(Civil.valid(groups,EXIT,map) and Civil.evacuated_count(groups,EXIT,map) == 0)
    assert(Civil.start(Vector2i(3,3),Vector2i(3,3),EXIT,map).is_empty())
    assert(Civil.start(EXIT,Vector2i(3,5),EXIT,map).is_empty())
    _verify(groups,army,map)
    var collision: Array = groups.duplicate(true)
    collision[1]["pos"] = collision[0]["pos"]
    assert(not Civil.valid(collision,EXIT,map) and Civil.begin_turn(collision,EXIT,map).is_empty())
    var false_arrival: Array = groups.duplicate(true)
    false_arrival[0]["arrived"] = true
    assert(not Civil.valid(false_arrival,EXIT,map))
    var overlapping: Array = army.duplicate(true)
    overlapping[0]["pos"] = groups[1]["pos"]
    assert(Civil.quote(groups,Civil.IDS[0],overlapping,"G1",0,EXIT,map,BLOCKED).is_empty())
    # A single escort adjacent to both groups still has only one action.
    var shared: Array = Civil.start(Vector2i(3,3),Vector2i(1,3),EXIT,map)
    assert(not Civil.quote(shared,Civil.IDS[1],army,"G1",0,EXIT,map,BLOCKED).is_empty())
    var spent: Dictionary = _escort(shared,army,Civil.IDS[0],"G1",Vector2i(3,4),map)
    assert(Civil.quote(spent["groups"],Civil.IDS[1],spent["units"],"G1",0,EXIT,map,BLOCKED).is_empty())
    # Two groups may each move in one turn using different escorts.
    var first: Dictionary = _escort(groups,army,Civil.IDS[0],"G1",Vector2i(2,4),map)
    groups = first["groups"]
    army = first["units"]
    assert(not Civil.quote(groups,Civil.IDS[1],army,"G2",0,EXIT,map,BLOCKED).has(Vector2i(2,4)))
    var second: Dictionary = _escort(groups,army,Civil.IDS[1],"G2",Vector2i(3,4),map)
    groups = second["groups"]
    army = second["units"]
    _verify(groups,army,map)
    groups = Civil.begin_turn(groups,EXIT,map)
    army = Turns.begin_turn(army,0)
    # Group one reaches the shared exit. Its completed marker no longer
    # blocks group two, which follows through the vacated corridor.
    var arrived: Dictionary = _escort(groups,army,Civil.IDS[0],"G1",EXIT,map)
    groups = arrived["groups"]
    army = arrived["units"]
    assert(Civil.evacuated_count(groups,EXIT,map) == 1 and Civil.active_cells(groups,EXIT,map) == [Vector2i(3,4)])
    army = _move(army,groups,"G2",Vector2i(3,5),map)
    second = _escort(groups,army,Civil.IDS[1],"G2",Vector2i(2,4),map)
    groups = second["groups"]
    army = second["units"]
    _verify(groups,army,map)
    groups = Civil.begin_turn(groups,EXIT,map)
    army = Turns.begin_turn(army,0)
    army = _move(army,groups,"G2",Vector2i(2,5),map)
    second = _escort(groups,army,Civil.IDS[1],"G2",EXIT,map)
    groups = second["groups"]
    army = second["units"]
    assert(Civil.valid(groups,EXIT,map) and Civil.evacuated_count(groups,EXIT,map) == 2)
    assert(Civil.active_cells(groups,EXIT,map).is_empty() and Civil.begin_turn(groups,EXIT,map) == groups)
    assert(groups[0]["pos"] == EXIT and groups[1]["pos"] == EXIT)
    _verify(groups,army,map)
    assert(comparisons == 3840 and legal > 0)
    print("PASS C05 civilian escort: %d exact comparisons, %d legal orders, two independent groups, no shared-action abuse and same-exit evacuation" % [comparisons,legal])
    quit(0)
