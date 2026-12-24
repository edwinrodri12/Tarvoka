extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Depot = preload("res://scripts/core/CampaignDepotMission.gd")
const Fields = preload("res://scripts/core/CampaignGroundField.gd")
const WITHDRAW := ["move:G:3:4","move:L:0:4","end","withdraw","end","move:R:3:3","end","end","end","move:B:3:4","end"]
const DEFEND := ["move:G:3:4","end","defend","end","attack:B:T","end","attack:B:T","end","attack:G:E","attack:R:E","attack:L:E","end","end"]

func _apply(orders: Array) -> Dictionary:
    var state: Dictionary = Depot.start()
    for order in orders:
        var before: Dictionary = state.duplicate(true)
        var result: Dictionary = Depot.act(state,order)
        assert(state == before and result["valid"],"Invalid action: "+order)
        state = result["state"]
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var state: Dictionary = Depot.start()
    var area: Dictionary = Depot.range_overlay(state,Depot.LAUNCHER,Vector2i(-1,-1))
    assert(area.has(Vector2i(4,4)) and not area.has(Vector2i(3,4)))
    var preview: Dictionary = Depot.range_overlay(state,Depot.LAUNCHER,Vector2i(3,4))
    assert(preview.has(Vector2i(5,4)) and not preview.has(Vector2i(4,4)))
    assert(not Depot.act(state,"attack:L:T")["valid"])
    var radio: Dictionary = _apply(["end"])
    assert(Depot.choice_pending(radio) and not Depot.act(radio,"end")["valid"])
    var retreat: Dictionary = _apply(WITHDRAW)
    assert(retreat["status"] == "won" and Fields.unit(retreat["field"],Depot.LAUNCHER)["pos"] == Depot.EXIT)
    assert(Depot.narrative_flags(retreat) == ["c09_deposito_defendido"])
    var defense: Dictionary = _apply(DEFEND)
    assert(defense["status"] == "won" and Depot.available_unlocks(defense) == ["G11"])
    assert(Depot.narrative_flags(defense) == ["c09_deposito_defendido","c09_fuego_preventivo"])
    assert(Depot.decode(Depot.encode(retreat)) == retreat and Depot.decode(Depot.encode(defense)) == defense)
    var abandoned := _apply(["move:G:3:4","move:L:0:4","end","withdraw","end","end","end","end","end"])
    assert(abandoned["status"] == "lost" and abandoned["failure"] == "depot")
    var delayed := _apply(["move:G:3:4","move:L:1:4","end","withdraw","end","move:R:3:3","end","end","end","move:B:3:4","end"])
    assert(delayed["status"] == "lost" and delayed["failure"] == "retreat")
    print("PASS C09 depot: direct and indirect ranges, both orders, convoy safety, withdrawal, defeat and G11 evidence")
    quit()
