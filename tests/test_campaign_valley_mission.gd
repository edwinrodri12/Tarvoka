extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Valley = preload("res://scripts/core/CampaignValleyMission.gd")
const DEFENSE := ["move:V:4:5","end","attack:V:S","end","attack:V:S","attack:G1:N","end",
    "attack:G1:N","end","attack:G2:P","end","end"]

func _apply(state: Dictionary, orders: Array) -> Dictionary:
    for order in orders:
        var before: Dictionary = state.duplicate(true)
        var result: Dictionary = Valley.act(state,order)
        assert(state == before and result["valid"],order)
        state = result["state"]
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var bridge: Dictionary = Valley.begin(true)
    var ford: Dictionary = Valley.begin(false)
    assert(bridge["reserves"] == 2 and ford["reserves"] == 0)
    assert(Valley.decode(Valley.encode(ford)) == ford)
    assert(not Valley.act(bridge,"ford")["valid"])
    assert(not Valley.act(ford,"town:R")["valid"])
    var riding: Dictionary = _apply(bridge,["embark:G2","move:R:2:4"])
    assert(not Valley.act(riding,"embark:R")["valid"])
    riding = _apply(riding,["unload:4:4"])
    assert(riding["cargo"].is_empty())
    var untouched: Dictionary = _apply(bridge,DEFENSE)
    assert(untouched["status"] == "won" and Valley.earned_profiles(untouched) == ["G08"])
    assert("c12_reservas_civiles_intactas" in Valley.narrative_flags(untouched))
    var insufficient: Dictionary = _apply(ford,DEFENSE)
    assert(insufficient["status"] == "lost" and insufficient["failure"] == "shipments")
    assert(insufficient["water"] == 4 and insufficient["food"] == 4)
    var aided: Dictionary = _apply(ford,["move:R:1:4","town:R"])
    assert(not Valley.act(aided,"town:R")["valid"])
    aided = _apply(aided,DEFENSE)
    assert(aided["status"] == "won" and aided["town_aid"] and Valley.earned_profiles(aided) == ["G08"])
    assert(Valley.decode(Valley.encode(aided)) == aided)
    print("PASS C12 valley: both inherited routes, one-seat VCI, civilian reserves, shipment failure and G08 profile")
    quit()
