extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Mission = preload("res://scripts/core/CampaignEnemyFiguresMission.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const ROUTE := ["move:U:6:3","attack:U:T","move:R:6:4","move:G:6:6","contact:witnesses","end",
    "move:U:8:5","attack:U:N","move:R:7:3","scan:server","end","move:R:8:2","scan:audit","extract"]

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var state := Mission.begin(true)
    assert(not Mission.act(state,"extract")["valid"])
    for order in ROUTE:
        var result := Mission.act(state,order)
        assert(result["valid"],order)
        state = result["state"]
    assert(Mission.completed(state) and Mission.decode(Mission.encode(state)) == state)
    var drone := Field.unit(state["field"],"U")
    assert(drone["hp"] > 0 and drone["ammo"] == 0)
    assert(Mission.narrative_record(state)["decision"] == {"original_backup":true,"ambers_log":true})
    var lost := Mission.begin(false)
    for index in range(2):
        lost = Mission.act(lost,"end")["state"]
    assert(lost["failure"] == "witnesses" and not Mission.completed(lost))
    var purge := Mission.begin(false)
    for order in ["move:G:6:6","contact:witnesses","end","end","end","end"]:
        purge = Mission.act(purge,order)["state"]
    assert(purge["failure"] == "purge")
    print("PASS C29 figures: two A04 sorties, backup, witnesses and purge")
    quit()
