extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Retreat = preload("res://scripts/core/CampaignRearGuardMission.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")

func _apply(orders: Array) -> Dictionary:
    var state: Dictionary = Retreat.start()
    for order in orders:
        var before: Dictionary = state.duplicate(true)
        var action: Dictionary = Retreat.act(state,order)
        assert(action["valid"] and state == before,order)
        state = action["state"]
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    assert(not Retreat.act(Retreat.start(),"withdraw:R")["valid"])
    var rescued: Dictionary = _apply(["escort:G:5:4","end","move:S:3:4","attack:S:A","move:G:5:5","escort:G:4:4","end",
        "move:S:2:4","attack:S:A","move:G:4:5","escort:G:3:4","end","move:S:2:3","move:G:3:5",
        "escort:G:2:4","end","move:G:2:5","escort:G:1:4","withdraw:G"])
    assert(rescued["status"] == "won" and Retreat.completed(rescued) and rescued["crew"]["arrived"])
    assert(Field.unit(rescued["field"],"A")["hp"] == 0 and "air" in rescued["events_seen"])
    var lost: Dictionary = _apply(["move:R:4:5","end","move:R:2:5","end","withdraw:R"])
    assert(lost["status"] == "lost" and lost["failure"] == "withdrawn" and Retreat.completed(lost))
    assert(Retreat.decode(Retreat.encode(lost)) == lost)
    assert(Retreat.narrative_record(lost)["decision"] == {"tactical_result":"lost","rear_guard_saved":false})
    var late: Dictionary = Retreat.start()
    while late["status"] == "active":
        late = Retreat.act(late,"end")["state"]
    assert(late["status"] == "lost" and Retreat.completed(late))
    print("PASS C24 rear guard: SAM coverage, rescued withdrawal, voluntary defeat and persisted continuation")
    quit()
