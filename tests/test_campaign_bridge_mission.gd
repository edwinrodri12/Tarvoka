extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Bridge = preload("res://scripts/core/CampaignBridgeMission.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")

func _apply(state: Dictionary, orders: Array) -> Dictionary:
    for order in orders:
        var before: Dictionary = state.duplicate(true)
        var result: Dictionary = Bridge.act(state,order)
        assert(state == before and result["valid"],order)
        state = result["state"]
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var fresh: Dictionary = Bridge.start()
    assert(not Bridge.act(fresh,"cut_bridge:R")["valid"])
    assert(not Bridge.act(fresh,"unload:2:3")["valid"])
    var loaded: Dictionary = _apply(fresh,["embark:G","embark:R"])
    assert(loaded["cargo"].size() == 2)
    assert(Field.unit(loaded["field"],"G").is_empty() and Field.unit(loaded["field"],"R").is_empty())
    assert(not Bridge.act(loaded,"move:R:3:3")["valid"])
    var ford: Dictionary = _apply(loaded,["move:A:4:3"])
    assert(Field.unit(ford["field"],"A")["fuel"] < Field.unit(loaded["field"],"A")["fuel"])
    assert(not Bridge.act(ford,"unload:4:2")["valid"])
    var pending: Dictionary = _apply(ford,["unload:5:3"])
    assert(Bridge.choice_pending(pending) and pending["ownership"][Bridge.CONTROL] == 1)
    assert(not Bridge.act(pending,"end")["valid"])
    var hold: Dictionary = _apply(pending,["hold","end"])
    assert(hold["status"] == "won" and Bridge.available_unlocks(hold) == ["G07"])
    assert(Bridge.narrative_flags(hold) == ["c11_puente_conservado"])
    var cut: Dictionary = _apply(fresh,["embark:G","move:A:4:3","unload:5:3","cut","move:R:3:3","end"])
    assert(not Bridge.act(cut,"cut_bridge:R")["valid"])
    cut = _apply(cut,["move:G:2:3","move:A:1:3","cut_bridge:R","end"])
    assert(cut["status"] == "won" and Bridge.narrative_flags(cut) == ["c11_puente_inutilizado"])
    assert(cut["field"]["terrain"][3][4] == "water")
    assert(Bridge.decode(Bridge.encode(pending)) == pending and Bridge.decode(Bridge.encode(cut)) == cut)
    print("PASS C11 bridge: two passengers, fuel, verified unloading, both bridge outcomes and replay")
    quit()
