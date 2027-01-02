extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Sea = preload("res://scripts/core/CampaignStraitMission.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const ATTACK := ["move:C:10:11","move:M:11:13","move:D:8:12","end","attack:M:E","attack:C:E","move:D:11:12","end",
    "move:C:14:11","move:M:16:13","move:D:14:12","end","move:C:17:10","attack:C:F","move:M:17:11",
    "attack:M:F","move:D:17:12","end","move:D:18:12","unload:19:12","end","move:G:19:10","attack:G:N",
    "move:D:18:9","end","move:D:18:8","unload:19:8","move:G:19:9","end"]

func _apply(state: Dictionary, orders: Array) -> Dictionary:
    for order in orders:
        var before: Dictionary = state.duplicate(true)
        var result: Dictionary = Sea.act(state,order)
        assert(result["valid"] and state == before,order)
        state = result["state"]
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var initial: Dictionary = Sea.start()
    assert(Rules.map_size(initial["field"]["terrain"]) == Vector2i(24,18))
    assert(not Sea.act(initial,"unload:4:12")["valid"])
    assert(Field.unit(initial["field"],Sea.CORVETTE)["attack_range"] == 2)
    assert(Field.unit(initial["field"],Sea.MISSILE)["attack_range"] == 3)
    assert(Field.unit(initial["field"],Sea.MISSILE)["hp"] < Field.unit(initial["field"],Sea.CORVETTE)["hp"])
    var won: Dictionary = _apply(initial,ATTACK)
    assert(Sea.completed(won) and Sea.decode(Sea.encode(won)) == won and won["ownership"][Sea.PORT] == 0)
    assert(Field.unit(won["field"],Sea.SHIP)["fuel"] < Field.unit(initial["field"],Sea.SHIP)["fuel"])
    assert(Sea.narrative_record(won)["flags"].has("c20_crisis_abastecimiento"))
    assert(Sea.narrative_record(won)["decision"]["escorts_survived"])
    var delayed: Dictionary = initial
    while delayed["status"] == "active":
        delayed = _apply(delayed,["end"])
    assert(delayed["status"] == "lost" and delayed["failure"] == "deadline")
    print("PASS C20 strait: 24x18, distinct escorts, coastal landing, fuel, port control, Act II outcome")
    quit()
