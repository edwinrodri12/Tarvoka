extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Recon = preload("res://scripts/core/CampaignSignalMission.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const APPROACH := ["move:D:4:2","move:R:3:2","end","move:R:5:2","restore","move:D:7:2","scan:north","end"]
const WITHDRAW := ["move:D:7:4","scan:south","move:R:1:2","end","move:D:4:2","move:R:1:5","end",
    "move:D:1:2","extract"]

func _apply(state: Dictionary, orders: Array) -> Dictionary:
    for order in orders:
        var before: Dictionary = state.duplicate(true)
        var result: Dictionary = Recon.act(state,order)
        assert(state == before and result["valid"],order)
        state = result["state"]
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var initial: Dictionary = Recon.start()
    assert(Field.unit(Recon.observed(initial)["field"],Recon.AA).is_empty())
    assert(not Recon.discovered_markers(initial).has(Recon.FRAGMENTS["south"]))
    assert(not Recon.act(initial,"restore")["valid"] and not Recon.act(initial,"scan:north")["valid"])
    var approach: Dictionary = _apply(initial,APPROACH)
    assert(approach["restored"] and approach["fragments"] == ["north"])
    assert(Field.unit(approach["field"],Recon.DRONE)["fuel"] == 22)
    assert(not Recon.act(approach,"scan:north")["valid"])
    var complete: Dictionary = _apply(approach,WITHDRAW)
    assert(Recon.completed(complete) and Recon.decode(Recon.encode(complete)) == complete)
    assert(complete["fragments"] == ["north","south"] and Field.unit(complete["field"],Recon.DRONE)["fuel"] == 10)
    var exposed: Dictionary = _apply(approach,["move:D:8:1","end"])
    assert(exposed["status"] == "lost" and exposed["failure"] == "air")
    print("PASS C17 signals: no fog leakage, restored relay, two airborne records, fuel, safe return and air defeat")
    quit()
