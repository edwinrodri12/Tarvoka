extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Mission = preload("res://scripts/core/CampaignHumanitarianMission.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const FIRST := ["contact:west","escort:G:3:4","end","move:R:5:3","contact:east"]
const MIDDLE := ["move:G:3:5","escort:G:4:4","end","move:G:4:3","escort:G:5:4","end","escort:R:6:4","end"]
const DIRECT := ["move:G:6:3","escort:G:7:4","end","move:G:7:3","escort:G:8:4","end","move:G:8:3","escort:G:9:4"]
const DRAIN := ["move:G:6:3","escort:G:6:5","end","move:G:6:4","escort:G:6:6","end","move:G:6:5","escort:G:7:6","end",
    "move:G:7:5","escort:G:8:6","end","move:G:8:5","escort:G:9:6","end","move:G:8:6","escort:G:9:5","end",
    "move:G:8:5","escort:G:9:4"]

func _walk(orders: Array) -> Dictionary:
    var state := Mission.start()
    for order in orders:
        var result: Dictionary = Mission.act(state,order)
        if not result["valid"]:
            push_error("%s denied at turn %s with convoy %s and escort %s" %
                [order,state["turn"],state["convoy"]["pos"],Field.unit(state["field"],"G")["pos"]])
            return {}
        state = result["state"]
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var initial := Mission.start()
    assert(not Mission.act(initial,"attack:D:B")["valid"])
    assert(not Mission.act(initial,"escort:G:3:4")["valid"])
    var truce := _walk(FIRST+["truce"]+MIDDLE+DIRECT)
    assert(Mission.completed(truce) and truce["east_open"])
    assert(Field.unit(truce["field"],"D")["hp"] > 0)
    assert(Mission.decode(Mission.encode(truce)) == truce)
    var strike := _walk(FIRST+["strike","move:D:6:3","attack:D:B"]+MIDDLE+DRAIN)
    assert(Mission.completed(strike) and strike["decision"] == "strike" and not strike["east_open"])
    assert(Field.unit(strike["field"],"D")["hp"] == 0)
    var late := _walk(["end","end","end","end","end","end","end","end","end","end","end","end"])
    assert(late["status"] == "lost" and late["failure"] == "deadline")
    print("PASS C26 humanitarian corridor: truce and drainage routes, A03 cost, families and deadline")
    quit()
