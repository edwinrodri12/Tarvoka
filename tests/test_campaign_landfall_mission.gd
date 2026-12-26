extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Sea = preload("res://scripts/core/CampaignLandfallMission.gd")
const BOARDING := ["embark:G","move:R:1:4","embark:R"]
const NORTH := ["move:P1:6:2","move:P2:6:5","move:D:3:2","end",
    "attack:P1:C","move:P2:5:1","attack:P2:C","move:D:5:2","end","move:D:7:2","unload:8:2",
    "end","move:D:7:5","unload:8:5","move:G:8:3","attack:G:N","end","move:R:8:4","end"]
const SOUTH := ["move:P1:4:5","move:P2:6:6","move:D:3:5","end",
    "attack:P1:C","move:P2:5:6","attack:P2:C","move:D:6:5","end","move:D:7:5","unload:8:5",
    "end","move:D:7:2","unload:8:2","attack:G:N","end","move:G:8:4","end"]

func _apply(state: Dictionary, orders: Array) -> Dictionary:
    for order in orders:
        var before: Dictionary = state.duplicate(true)
        var result: Dictionary = Sea.act(state,order)
        assert(state == before and result["valid"],order)
        state = result["state"]
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var fresh: Dictionary = Sea.start()
    assert(not Sea.act(fresh,"move:D:1:3")["valid"])
    assert(not Sea.act(fresh,"move:G:3:4")["valid"])
    assert(not Sea.act(fresh,"attack:P1:N")["valid"])
    var loaded: Dictionary = _apply(fresh,BOARDING)
    assert(loaded["cargo"].size() == 2)
    assert(not Sea.act(loaded,"unload:2:5")["valid"])
    var north: Dictionary = _apply(loaded,NORTH)
    var south: Dictionary = _apply(loaded,SOUTH)
    for completed in [north,south]:
        assert(Sea.completed(completed) and completed["ownership"][Sea.PORT] == 0)
        assert(Sea.narrative_record(completed)["decision"] == {"escorts_survived":true})
        assert(Sea.decode(Sea.encode(completed)) == completed)
    var late: Dictionary = _apply(loaded,["end","end","end","end","end","end","end","end","end","end"])
    assert(late["status"] == "lost" and late["failure"] == "deadline")
    print("PASS C15 landing: northern and southern channels, naval escort, two squads and infantry-only port control")
    quit()
