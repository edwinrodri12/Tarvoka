extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Night = preload("res://scripts/core/CampaignNightShiftMission.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const DEFENSE := ["move:B:5:3","move:G:5:4","end","attack:B:N","end","fabricate","escort:G:3:4",
    "attack:B:N","end","attack:N1:P","escort:R:2:4","end","move:R:2:3","escort:R:1:4",
    "end","move:R:1:3","escort:R:0:4"]

func _apply(state: Dictionary, orders: Array) -> Dictionary:
    for order in orders:
        var before: Dictionary = state.duplicate(true)
        var result: Dictionary = Night.act(state,order)
        assert(state == before and result["valid"],order)
        state = result["state"]
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var start: Dictionary = Night.start()
    assert(not Night.act(start,"fabricate")["valid"])
    assert(not Night.act(start,"escort:G:3:4")["valid"])
    assert(not Night.act(start,"move:G:4:4")["valid"])
    var partial: Dictionary = _apply(start,DEFENSE.slice(0,7))
    assert(partial["produced"] == 2 and partial["crew"]["pos"] == Vector2i(3,4))
    assert(Field.unit(partial["field"],"N1")["role"] == "spg")
    assert(partial["field"]["economy"]["credits"][0] == 0)
    assert(not Night.act(partial,"escort:R:2:4")["valid"])
    var final: Dictionary = _apply(partial,DEFENSE.slice(7))
    assert(Night.completed(final) and Night.decode(Night.encode(final)) == final)
    assert(final["crew"]["arrived"] and final["produced"] == 3)
    assert(Night.narrative_record(final)["flags"] == ["c14_produccion_completa","c14_cuadrilla_evacuada"])
    var abandoned: Dictionary = _apply(start,["end","end"])
    assert(abandoned["status"] == "lost" and abandoned["failure"] == "depot")
    print("PASS C14 night shift: factory defense, paid G10, indirect combat, civilian escort and facility defeat")
    quit()
