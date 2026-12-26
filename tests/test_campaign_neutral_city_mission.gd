extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const City = preload("res://scripts/core/CampaignNeutralCityMission.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const COURSE := ["move:B:5:2","move:A:4:2","move:G1:5:1","move:G2:5:6","end",
    "move:B:6:2","move:G1:6:0","attack:B:N","attack:G1:N","attack:G2:S","end",
    "attack:A:D","move:G2:6:5","attack:G2:P","end"]

func _apply(orders: Array) -> Dictionary:
    var state: Dictionary = City.start()
    for order in orders:
        var original: Dictionary = state.duplicate(true)
        var result: Dictionary = City.act(state,order)
        assert(result["valid"] and state == original,order)
        state = result["state"]
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var danger: Dictionary = _apply(["move:A:4:3","end","end"])
    var field: Dictionary = danger["field"].duplicate(true)
    assert(Field.fire(field,"A","D",0))
    assert(not City.act(danger,"attack:A:D")["valid"] and City.coverage(danger,"A",Vector2i(-1,-1)).is_empty())
    var defeat: Dictionary = _apply(["end","end","end"])
    assert(defeat["status"] == "lost" and defeat["failure"] == "city")
    var arrival: Dictionary = _apply(COURSE.slice(0,5))
    assert(not City.act(arrival,"attack:A:N")["valid"])
    var secured: Dictionary = _apply(COURSE)
    assert(City.completed(secured) and City.decode(City.encode(secured)) == secured)
    assert(secured["ownership"].values().count(0) == 2)
    assert(City.narrative_record(secured)["flags"] == ["c18_ciudad_neutral_preservada","c18_perimetro_respetado"])
    print("PASS C18 neutral city: protected fire, air-only G13, two posts, intact city and drone-breach defeat")
    quit()
