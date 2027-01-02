extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Mission = preload("res://scripts/core/CampaignMissingConvoyMission.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const WINNING := [
    "move:P:5:5","move:C:6:12","move:R:5:11","end",
    "move:P:6:4","scan:west","move:C:9:13","move:R:6:13","end",
    "move:P:10:4","supply:P","move:C:12:12","move:R:9:13","end",
    "move:P:13:6","move:C:15:11","move:R:12:13","end",
    "move:P:14:10","scan:east","move:C:17:9","attack:C:E","move:R:15:13","end",
    "move:P:14:9","scan:manifest","move:R:18:13","end",
    "move:R:19:12","recover","end","move:R:21:13","deliver"
]

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var state := Mission.start()
    var initial_view := Mission.observed(state)
    assert(initial_view["field"]["units"].size() == 3)
    assert(not Mission.discovered_markers(state).has(Mission.DISTRESS))
    assert(not Mission.act(state,"attack:C:E")["valid"])
    assert(not Mission.act(state,"recover")["valid"])
    for order in WINNING:
        var result := Mission.act(state,order)
        if not result["valid"]:
            push_error("%s denied at round %s. Ships: %s" % [order,state["turn"],state["field"]["units"]])
            quit(1)
            return
        state = result["state"]
        if order == "move:P:6:4":
            assert(Mission.discovered_markers(state).has(Mission.TRACKS["west"]))
        if order == "supply:P":
            assert(state["field"]["economy"]["credits"][0] == 0 and not Mission.act(state,"supply:P")["valid"])
    assert(Mission.completed(state))
    assert(Mission.decode(Mission.encode(state)) == state)
    assert(Mission.narrative_record(state)["decision"] == {"manifest":true,"resupplied":true})
    var idle := Mission.start()
    for round_index in range(Mission.LIMIT):
        idle = Mission.act(idle,"end")["state"]
    assert(idle["status"] == "lost")
    print("PASS C27 sea search: fog, finite shipyard service, raider, manifest and survivor delivery")
    quit()
