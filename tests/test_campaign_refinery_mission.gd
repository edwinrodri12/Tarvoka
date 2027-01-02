extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Refinery = preload("res://scripts/core/CampaignRefineryMission.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")

func _apply(state: Dictionary, orders: Array) -> Dictionary:
    for order in orders:
        var before: Dictionary = state.duplicate(true)
        var result: Dictionary = Refinery.act(state,order)
        assert(state == before and result["valid"],order)
        state = result["state"]
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var fresh: Dictionary = Refinery.start()
    assert(not Refinery.act(fresh,"aa:R")["valid"])
    assert(not Refinery.act(fresh,"supply:N1")["valid"])
    var build: Dictionary = _apply(fresh,["fabricate"])
    assert(build["field"]["economy"]["credits"][0] == 0)
    assert(Field.unit(build["field"],"N1")["fuel"] == Refinery.TANK_FUEL)
    assert(not Refinery.act(build,"fabricate")["valid"] and not Refinery.act(build,"move:N1:3:4")["valid"])
    var outpost: Dictionary = _apply(build,["move:R:3:2","move:G:5:4","aa:R","end"])
    var dry: Dictionary = _apply(outpost,["move:N1:6:4","attack:N1:N","end","move:N1:7:3","attack:N1:N","move:G:6:4","end","end"])
    assert(dry["status"] == "won" and Field.unit(dry["field"],"N1")["fuel"] < Refinery.TANK_FUEL)
    var stocked: Dictionary = _apply(outpost,["supply:N1"])
    assert(Field.unit(stocked["field"],"N1")["fuel"] == Refinery.TANK_FUEL+8)
    assert(Field.unit(stocked["field"],"C")["supply_fuel"] == 0 and not Refinery.act(stocked,"supply:N1")["valid"])
    stocked = _apply(stocked,["end","move:N1:6:4","attack:N1:N","end","move:N1:7:3","attack:N1:N","move:G:6:4","end"])
    assert(stocked["status"] == "won" and Refinery.earned_profiles(stocked) == ["G09"])
    assert("intercept" in stocked["events_seen"] and Refinery.decode(Refinery.encode(stocked)) == stocked)
    var failure: Dictionary = _apply(fresh,["end","end","end","end","end"])
    assert(failure["status"] == "lost" and failure["failure"] == "refinery")
    print("PASS C13 refinery: paid manufacturing, finite fuel, field supply, air intercept, capture and destruction defeat")
    quit()
