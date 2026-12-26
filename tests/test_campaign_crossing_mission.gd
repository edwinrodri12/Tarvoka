extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Crossing = preload("res://scripts/core/CampaignCrossingMission.gd")
const SILENT := ["move:R:6:2","move:G:6:5","move:T:5:5","end","move:R:6:3","end","end"]
const ARMED := ["move:R:6:2","move:G:6:5","move:P:2:2","move:T:5:5","end","move:G:6:3","move:R:6:4",
    "move:P:5:2","end","move:P:7:2","attack:P:B","attack:G:B","attack:R:L","end"]

func _apply(orders: Array) -> Dictionary:
    var state: Dictionary = Crossing.start()
    for order in orders:
        var before: Dictionary = state.duplicate(true)
        var result: Dictionary = Crossing.act(state,order)
        assert(state == before and result["valid"],order)
        state = result["state"]
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var first: Dictionary = Crossing.start()
    assert(not Crossing.act(first,"attack:R:B")["valid"])
    assert(not Crossing.act(first,"move:R:4:3")["valid"])
    var waiting: Dictionary = _apply(SILENT.slice(0,SILENT.size()-1))
    assert(waiting["held"] == 1 and not Crossing.completed(waiting))
    var silent: Dictionary = _apply(SILENT)
    assert(Crossing.completed(silent))
    assert(Crossing.narrative_flags(silent) == ["c10_paso_controlado","c10_puente_intacto"])
    assert(silent["events_seen"].has("elsewhere") and not silent["events_seen"].has("shot"))
    var without_transport: Dictionary = _apply(["move:R:6:2","end","move:R:6:3","end","end","end","end","end","end","end"])
    assert(without_transport["failure"] == "deadline" and not Crossing.completed(without_transport))
    var armed: Dictionary = _apply(ARMED)
    assert(Crossing.completed(armed))
    assert(armed["events_seen"].has("shot") and not armed["events_seen"].has("elsewhere"))
    assert("c10_disparo_sector" in Crossing.narrative_flags(armed))
    assert(Crossing.decode(Crossing.encode(silent)) == silent and Crossing.decode(Crossing.encode(armed)) == armed)
    var forged: Dictionary = silent.duplicate(true)
    forged["local_shot"] = true
    assert(Crossing.encode(forged).is_empty())
    print("PASS C10 crossing: both routes, full-round control, transport requirement and actual first-shot narrative")
    quit()
