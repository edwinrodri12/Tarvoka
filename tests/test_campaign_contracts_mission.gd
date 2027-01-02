extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Contracts = preload("res://scripts/core/CampaignContractsMission.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")
const FIRST := ["listen:north","move:G:6:3","escort:R:7:4","end"]
const PROTECTED := ["jam:north","move:G:5:3","move:R:7:5","escort:R:6:4","end"]
const DETECTED := ["move:G:5:3","move:R:7:5","escort:R:6:4","end"]
const REST := ["move:E:6:5","jam:south","move:G:4:4","move:R:6:3","escort:R:5:4","end",
    "move:G:4:5","move:R:5:3","escort:R:4:4","end","escort:G:3:4","end","move:G:3:5","escort:G:2:4",
    "end","move:G:2:5","escort:G:1:4"]

func _apply(state: Dictionary, orders: Array) -> Dictionary:
    for order in orders:
        var before: Dictionary = state.duplicate(true)
        var action: Dictionary = Contracts.act(state,order)
        assert(state == before and action["valid"],order)
        state = action["state"]
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var initial: Dictionary = Contracts.start()
    assert(not Contracts.act(initial,"listen:south")["valid"])
    var first: Dictionary = _apply(initial,FIRST)
    assert(not Contracts.act(first,"listen:north")["valid"])
    var protected: Dictionary = _apply(first,PROTECTED)
    var detected: Dictionary = _apply(first,DETECTED)
    assert(protected["alarm"].is_empty() and detected["alarm"] == "north")
    assert(Field.unit(protected["field"],"X")["pos"] != Field.unit(detected["field"],"X")["pos"])
    var delivery: Dictionary = _apply(protected,REST)
    assert(Contracts.choice_pending(delivery) and delivery["charge"] == 0)
    assert(not Contracts.act(delivery,"end")["valid"])
    var public: Dictionary = _apply(delivery,["publish"])
    var sealed: Dictionary = _apply(delivery,["reserve"])
    assert(Contracts.completed(public) and Contracts.completed(sealed))
    assert(Contracts.decode(Contracts.encode(public)) == public)
    assert("c21_contratos_publicados" in Contracts.narrative_record(public)["flags"])
    assert(not Contracts.narrative_record(sealed)["flags"].has("c21_contratos_publicados"))
    print("PASS C21 contracts: finite electronics, protected and detected escort, delivery and two evidence outcomes")
    quit()
