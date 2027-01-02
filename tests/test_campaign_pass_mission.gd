extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Pass = preload("res://scripts/core/CampaignPassMission.gd")
const OPENING := ["move:B:4:5","move:G2:4:4","end","move:G2:4:3","attack:B:R2","end"]
const DEFENSE := ["attack:G2:R1","attack:G1:R1","attack:B:R2","end","attack:G2:R3","attack:G1:R4","end","move:G2:4:4","end"]

func _step(state: Dictionary, order: String) -> Dictionary:
    var original: Dictionary = state.duplicate(true)
    var result: Dictionary = Pass.act(state,order)
    assert(state == original)
    assert(result["valid"],"Unusable order: "+order+" / "+str(state["history"]))
    return result["state"]

func _apply(state: Dictionary, orders: Array) -> Dictionary:
    for order in orders:
        state = _step(state,order)
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var opening: Dictionary = _apply(Pass.start(),OPENING)
    assert(opening["turn"] == 3 and opening["events_seen"] == ["orders"])
    assert(not Pass.act(opening,"end")["valid"])
    var hold: Dictionary = _step(opening,"hold")
    assert(not Pass.act(hold,"advance")["valid"])
    hold = _apply(hold,DEFENSE)
    assert(not Pass.reachable(hold,"G2").has(Pass.VALLEY))
    assert(not Pass.act(hold,"move:G2:6:4")["valid"])
    var victory: Dictionary = _apply(hold,["end","end"])
    assert(victory["status"] == "won" and Pass.narrative_flags(victory) == ["c08_orden_contestada"])
    assert(Pass.available_unlocks(victory) == ["G06"] and Pass.decode(Pass.encode(victory)) == victory)
    var advance: Dictionary = _apply(_step(opening,"advance"),DEFENSE)
    advance = _apply(advance,["move:G2:6:4","end","end"])
    assert(advance["status"] == "won" and Pass.narrative_flags(advance) == ["c08_orden_ejecutada"])
    assert("pivot" in advance["events_seen"] and Pass.decode(Pass.encode(advance)) == advance)
    var with_no_coverage: Dictionary = _apply(Pass.start(),["end","end","hold","end","end","end"])
    assert(with_no_coverage["status"] == "lost" and with_no_coverage["failure"] == "passes")
    assert(Pass.available_unlocks(with_no_coverage).is_empty())
    var blocked: Dictionary = _apply(hold,["move:G2:1:4","end","move:G2:0:4","end"])
    assert(blocked["status"] == "lost" and blocked["failure"] == "deadline")
    var forged: Dictionary = victory.duplicate(true)
    forged["order"] = "advance"
    assert(Pass.encode(forged).is_empty())
    print("PASS C08 pass: both orders, armored defense, infantry ownership, withdrawal, defeats and checkpoint replay")
    quit()
