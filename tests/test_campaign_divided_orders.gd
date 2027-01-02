extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Mission = preload("res://scripts/core/CampaignDividedOrdersMission.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const GRID := ["grid","move:G:2:2","move:E:3:3","shield","end","attack:G:N","shield","end","shield","end"]
const RELAY := ["relay","move:E:6:5","move:R:7:5","jam","scan","end","move:R:7:2","jam","end","move:R:8:1","extract"]

func _walk(orders: Array) -> Dictionary:
    var state := Mission.start()
    for order in orders:
        var result := Mission.act(state,order)
        if not result["valid"]:
            push_error("%s at round %s. Units %s" % [order,state["turn"],state["field"]["units"]])
            return {}
        state = result["state"]
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var first := Mission.start()
    assert(not Mission.act(first,"end")["valid"])
    var shield := _walk(GRID)
    assert(Mission.completed(shield) and shield["integrity"] == 3 and shield["charge"] == 0)
    assert(Mission.narrative_record(shield)["decision"] == {"infrastructure":"grid","electronic_branch":"protection"})
    var jam := _walk(RELAY)
    assert(Mission.completed(jam) and jam["recovered"] and jam["charge"] == 1)
    assert(Mission.decode(Mission.encode(jam)) == jam)
    var lost := _walk(["grid","end","end","end"])
    assert(lost["status"] == "lost" and lost["failure"] == "grid")
    assert(not Mission.act(Mission.act(first,"relay")["state"],"shield")["valid"])
    print("PASS C28 divided orders: grid defense, relay extraction, finite electronics and infrastructure loss")
    quit()
