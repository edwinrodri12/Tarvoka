extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")

static func _without_identity(result: Dictionary) -> Dictionary:
    var normalized: Dictionary = result.duplicate(true)
    normalized["state"].erase("visual_factions")
    return normalized

func _initialize() -> void:
    assert(Style.FACTIONS.size() == 8)
    var cases := 0
    for map_id in [0,3]:
        for first in [0,1]:
            for fog in [false,true]:
                var state: Dictionary = Session.start(Roles.modern_armies(true),Scenarios.terrain(map_id),first,fog,true,true,true,true)
                var normal_order: Dictionary = AI.step(state)
                assert(normal_order.get("valid",false))
                var normal_end: Dictionary = Session.end_turn(normal_order["state"])
                assert(normal_end.get("valid",false))
                for blue in Style.FACTIONS:
                    for red in Style.FACTIONS:
                        if blue["key"] == red["key"]:
                            continue
                        var identity := {"0":str(blue["key"]),"1":str(red["key"])}
                        assert(Identity.is_valid(identity))
                        var themed: Dictionary = state.duplicate(true)
                        themed["visual_factions"] = identity
                        var frozen: Dictionary = themed.duplicate(true)
                        var encoded: String = Codec.encode(themed)
                        assert(not encoded.is_empty() and Codec.decode(encoded) == themed)
                        var themed_order: Dictionary = AI.step(themed)
                        assert(themed == frozen and themed_order.get("valid",false))
                        assert(themed_order["state"]["visual_factions"] == identity)
                        assert(_without_identity(themed_order) == normal_order)
                        var themed_end: Dictionary = Session.end_turn(themed_order["state"])
                        assert(themed_end.get("valid",false) and themed_end["state"]["visual_factions"] == identity)
                        assert(_without_identity(themed_end) == normal_end)
                        assert(Codec.decode(Codec.encode(themed_end["state"])) == themed_end["state"])
                        cases += 1
    assert(cases == 448)
    print("PASS faction competitive neutrality: 448 ordered identity cases preserve AI action, turn, economy and saves")
    quit(0)
