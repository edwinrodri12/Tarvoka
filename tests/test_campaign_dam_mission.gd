extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Dam = preload("res://scripts/core/CampaignDamMission.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const CONTACT := ["move:R:2:6","contact"]
const AIRLIFT := ["move:A:7:4","end","attack:G:N","move:A:7:3","embark:T1","embark:T2","end","attack:G:N"]
const RETURN := ["move:A:2:4","end","move:A:2:5","unload:1:5","end","unload:3:5"]

func _apply(state: Dictionary, orders: Array) -> Dictionary:
    for order in orders:
        var before: Dictionary = state.duplicate(true)
        var action: Dictionary = Dam.act(state,order)
        assert(action["valid"] and state == before,order)
        state = action["state"]
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var start: Dictionary = Dam.start()
    assert(not Dam.act(start,"embark:T1")["valid"])
    assert(not Dam.act(start,"refuel")["valid"])
    var meeting: Dictionary = _apply(start,CONTACT)
    assert(Dam.choice_pending(meeting) and not Dam.act(meeting,"end")["valid"])
    var reserve: Dictionary = _apply(meeting,["reserve"]+AIRLIFT)
    assert(reserve["cargo"].size() == 2 and not Dam.act(reserve,"refuel")["valid"])
    reserve = _apply(reserve,RETURN)
    assert(Dam.completed(reserve) and Field.unit(reserve["field"],Dam.HELO)["fuel"] == 1)
    assert(Dam.narrative_record(reserve)["decision"] == {"solar_agreement":false,"water_reserves":4})
    var traded: Dictionary = _apply(meeting,["trade"]+AIRLIFT)
    var stocked: Dictionary = _apply(traded,["refuel","end"])
    assert(Field.unit(stocked["field"],Dam.HELO)["fuel"] > Field.unit(traded["field"],Dam.HELO)["fuel"])
    assert(stocked["water"] == 2 and stocked["field"]["economy"]["credits"][0] < 100)
    stocked = _apply(stocked,RETURN)
    assert(Dam.completed(stocked) and Dam.decode(Dam.encode(stocked)) == stocked)
    assert(Dam.narrative_record(stocked)["decision"] == {"solar_agreement":true,"water_reserves":2})
    var breached: Dictionary = _apply(start,["move:G:3:3","end","end"])
    assert(breached["status"] == "lost" and breached["failure"] == "dam")
    print("PASS C23 dam: water-for-fuel trade, tight reserve flight, two technicians and intact dam")
    quit()
