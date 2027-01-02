extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const City = preload("res://scripts/core/CampaignSurrenderMission.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const POSITIONS := ["move:G1:4:2","move:G2:4:6","move:R:3:4","end"]

func _apply(state: Dictionary, orders: Array) -> Dictionary:
    for order in orders:
        var before: Dictionary = state.duplicate(true)
        var action: Dictionary = City.act(state,order)
        assert(action["valid"] and state == before,order)
        state = action["state"]
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var fresh: Dictionary = City.start()
    assert(not City.act(fresh,"negotiate")["valid"])
    var protected: Dictionary = _apply(fresh,["move:D:6:3"])
    assert(not City.act(protected,"attack:D:N")["valid"])
    var peace: Dictionary = _apply(fresh,POSITIONS+["negotiate"])
    assert(peace["waiting"] == 1 and not City.act(peace,"attack:G1:N")["valid"])
    peace = _apply(peace,["end"])
    assert(City.completed(peace) and not City.narrative_record(peace)["decision"]["fpv_used"])
    var shot: Dictionary = _apply(fresh,["move:D:5:2","attack:D:N"])
    assert(Field.unit(shot["field"],City.DRONE)["hp"] == 0)
    var warning: Dictionary = _apply(shot,POSITIONS+["negotiate","end"])
    assert(warning["status"] == "active" and warning["waiting"] == 1)
    var victory: Dictionary = _apply(warning,["end"])
    assert(City.completed(victory) and City.decode(City.encode(victory)) == victory)
    assert(City.narrative_record(victory)["decision"]["fpv_used"])
    var late: Dictionary = fresh
    while late["status"] == "active":
        late = _apply(late,["end"])
    assert(late["status"] == "lost" and late["failure"] == "deadline")
    print("PASS C22 surrender: protected city, single-use FPV, negotiated ceasefire, extra wait and defeat")
    quit()
