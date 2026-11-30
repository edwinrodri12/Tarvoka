extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")

func _initialize() -> void:
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    var checked := 0
    for side in [0,1]:
        for fog in [false,true]:
            for modern in [false,true]:
                var origin := Vector2i(2,2) if side == 0 else Vector2i(7,5)
                var far := Vector2i(9,7) if side == 0 else Vector2i(0,0)
                # No capture-capable infantry, immediate fight or supply
                # obligation: the choice really is purchase versus deployment.
                var army: Array = [Roles.make_unit("A",side,origin,"bulwark"),
                    Roles.make_unit("X",1-side,far,"line")]
                var state: Dictionary = Session.start(army,terrain,side,fog,true,true,modern,true)
                assert(Opening.remaining(state) == 1)
                var frozen: Dictionary = state.duplicate(true)
                var control: Dictionary = AI.step(state)
                assert(control.get("valid",false) and control["action"] == "produce")
                assert(AI.step(state,{"opening_deploy_first":false}) == control)
                var adapted: Dictionary = AI.step(state,{"opening_deploy_first":true})
                assert(adapted.get("valid",false) and adapted["reason"] == "opening_deploy")
                assert(adapted["unit_id"] == "A")
                assert(adapted["state"] == Session.move(state,"A",adapted["destination"])["state"])
                assert(adapted["state"]["economy"]["credits"] == state["economy"]["credits"])
                assert(Opening.remaining(adapted["state"]) == 0)
                assert(not AI.step(adapted["state"],{"opening_deploy_first":true})["valid"])
                assert(state == frozen)
                # No cap means no experimental activation, even when
                # explicitly requested. Later turns follow the same rule.
                var unrestricted: Dictionary = Session.start(army,terrain,side,fog,true,true,modern,false)
                assert(AI.step(unrestricted,{"opening_deploy_first":true}) == AI.step(unrestricted))
                var ended: Dictionary = Session.end_turn(adapted["state"])["state"]
                assert(Opening.remaining(ended) == -1)
                assert(AI.step(ended,{"opening_deploy_first":true}) == AI.step(ended))
                # With no relay mode, legal recruitment is still available.
                var no_relays: Dictionary = Session.start(army,terrain,side,fog,false,true,modern,true)
                var fallback: Dictionary = AI.step(no_relays,{"opening_deploy_first":true})
                assert(fallback.get("valid",false) and fallback["action"] == "produce")
                assert(fallback == AI.step(no_relays))
                checked += 1
    assert(checked == 8)
    print("PASS opening deployment contract: 8 mirrored fog/economy fixtures")
    quit(0)
