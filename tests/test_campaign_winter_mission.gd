extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Winter = preload("res://scripts/core/CampaignWinterMission.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")

func _apply(state: Dictionary, orders: Array) -> Dictionary:
    for order in orders:
        var before: Dictionary = state.duplicate(true)
        var action: Dictionary = Winter.act(state,order)
        assert(action["valid"] and state == before,order)
        state = action["state"]
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var start: Dictionary = Winter.start()
    assert(not Winter.act(start,"end")["valid"])
    var rail: Dictionary = _apply(start,["rail","move:R:7:5","escort:R:6:4"])
    assert(not Winter.act(rail,"escort:R:5:4")["valid"])
    rail = _apply(rail,["end"])
    for x in range(6,1,-1):
        rail = _apply(rail,["move:R:%d:5" % x,"escort:R:%d:4" % (x-1)])
        if rail["status"] == "active":
            rail = _apply(rail,["end"])
    assert(Winter.completed(rail) and rail["step"] == 6)
    var forest: Dictionary = _apply(start,["forest","escort:R:7:5","end","move:R:7:4","escort:R:6:5","end",
        "move:R:6:4","escort:R:6:6","end","move:R:6:5","escort:R:5:6","end"])
    for x in range(5,1,-1):
        forest = _apply(forest,["move:R:%d:5" % x,"escort:R:%d:6" % (x-1)])
        if forest["status"] == "active":
            forest = _apply(forest,["end"])
    assert(Winter.completed(forest) and forest["step"] == 8 and rail["turn"] < forest["turn"])
    assert(Winter.narrative_record(forest)["decision"]["route"] == "forest")
    assert(Winter.decode(Winter.encode(rail)) == rail and Winter.decode(Winter.encode(forest)) == forest)
    var refuel: Dictionary = _apply(start,["rail","move:T:9:5"])
    assert(Field.unit(refuel["field"],"T")["fuel"] < Field.unit(start["field"],"T")["fuel"])
    var supplied: Dictionary = _apply(start,["rail","move:G:6:2","attack:G:E","move:R:7:5","move:T:8:3","end","move:G:7:3","supply:G"])
    assert(Field.unit(supplied["field"],"T")["supply_ammo"] < 12 and "supply" in supplied["events_seen"])
    var late: Dictionary = _apply(start,["forest"])
    while late["status"] == "active":
        late = _apply(late,["end"])
    assert(late["failure"] == "deadline")
    print("PASS C19 winter: rail and forest deliveries, single escorted step, snow fuel and missed deadline")
    quit()
