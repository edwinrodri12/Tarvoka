extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Mission = preload("res://scripts/core/CampaignAirCorridorMission.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var state := Mission.begin(false)
    for order in [
        "move:H:4:4","attack:H:Q","end",
        "move:H:2:4","supply:H","move:A:5:2","attack:A:N1","end",
        "move:H:4:4","attack:H:Q","move:A:2:2","supply:A","end",
        "move:A:3:4","end","move:A:3:5","attack:A:N2","end"
    ]:
        var result := Mission.act(state,order)
        if not result["valid"]:
            push_error("Invalid order %s from %s" % [order,state])
            quit(1)
            return
        state = result["state"]
    assert(Mission.completed(state), str(state))
    assert(state["supplied"] == ["H","A"])
    assert(Field.unit(state["field"],"T")["supply_ammo"] == 0)
    assert(Mission.decode(Mission.encode(state)) == state)
    assert(Mission.narrative_record(state)["decision"]["support"] == "standard")
    var rescued := Mission.begin(true)
    assert(Field.unit(rescued["field"],"T")["supply_fuel"] == 10)
    assert(not Mission.act(rescued,"standard")["valid"])
    for round_index in range(4):
        rescued = Mission.act(rescued,"end")["state"]
    assert(rescued["failure"] == "breach")
    assert(not Mission.completed(rescued))
    print("PASS test_campaign_air_corridor")
    quit()
