extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Ridge = preload("res://scripts/core/CampaignRidgeMission.gd")
const FIELD_ORDERS := ["attack:L:E2","end","attack:G2:E3","attack:B:E2","end",
    "attack:L:E4","attack:G1:E1","attack:B:E2","end","attack:G1:E1","end","end","end"]

func _apply(orders: Array) -> Dictionary:
    var state: Dictionary = Ridge.start()
    for order in orders:
        var old: Dictionary = state.duplicate(true)
        var result: Dictionary = Ridge.act(state,order)
        assert(state == old and result["valid"],order)
        state = result["state"]
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var first: Dictionary = Ridge.start()
    var range_view: Dictionary = Ridge.coverage(first,"L",Vector2i(-1,-1))
    assert(range_view.has(Vector2i(7,4)) and not range_view.has(Vector2i(4,4)))
    assert(not Ridge.act(first,"attack:L:E1")["valid"])
    var victory: Dictionary = _apply(FIELD_ORDERS)
    assert(Ridge.completed(victory) and Ridge.decode(Ridge.encode(victory)) == victory)
    assert(victory["ownership"].values().count(0) == 3)
    assert("c16_contraataque_g12" in Ridge.narrative_record(victory)["flags"])
    var retreat: Dictionary = _apply(["move:G1:2:1","move:G2:2:7","end","end","end"])
    assert(retreat["status"] == "lost" and retreat["failure"] == "collapse")
    print("PASS C16 ridges: three sites, rocket minimum and maximum range, counterattack and collapse defeat")
    quit()
