extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")

func _signature(order: Dictionary) -> Array:
    return [order.get("valid",false),order.get("action",""),order.get("reason",""),order.get("unit_id",""),order.get("destination",Vector2i(-1,-1)),order.get("attacker_id",""),order.get("defender_id","")]

func _initialize() -> void:
    for side in [0,1]:
        var mirror: bool = side == 1
        var ally_cell := Vector2i(7,3) if mirror else Vector2i(2,3)
        var foe_cell := Vector2i(4,3) if mirror else Vector2i(5,3)
        var risk_cell := Vector2i(5,3) if mirror else Vector2i(4,3)
        var safe_cell := Vector2i(6,2) if mirror else Vector2i(3,2)
        var hidden_cell := Vector2i(1,7) if mirror else Vector2i(8,7)
        var army: Array = [Roles.make_unit("A",side,ally_cell,"line"),
            Roles.make_unit("X",1-side,foe_cell,"line"),
            Roles.make_unit("Y",1-side,hidden_cell,"line")]
        Logistics.equip(army[1])
        var state: Dictionary = Session.start(army,Scenarios.terrain(0),side,true)
        var before: Dictionary = state.duplicate(true)
        var known: Dictionary = Observation.for_faction(state,side)
        var ally: Dictionary = {}
        for unit in known["units"]:
            if unit["id"] == "A":
                ally = unit
        assert(not ally.is_empty())
        var candidates: Array = []
        AI._remember_guarded_candidate(candidates,ally,risk_cell,1000,side)
        AI._remember_guarded_candidate(candidates,ally,safe_cell,950,side)
        assert(candidates[0]["cell"] == risk_cell)
        assert(AI._guarded_advance_choice(known,candidates,side)["cell"] == safe_cell)
        assert(not AI._guarded_advance_choice(known,[candidates[0]],side).is_empty())
        for i in range(50):
            AI._remember_guarded_candidate(candidates,ally,risk_cell,-100-i,side)
        assert(candidates.size() == AI.GUARDED_ADVANCE_LIMIT)
        assert(candidates[0]["score"] == 1000)
        assert(AI.step(state,{"guarded_advance":false}) == AI.step(state))
        var action: Dictionary = AI.step(state,{"guarded_advance":true})
        assert(state == before)
        assert(action.get("valid",false) and action["action"] == "move")
        var replay: Dictionary = Session.move(state,str(action["unit_id"]),action["destination"])
        assert(replay.get("valid",false) and replay["state"] == action["state"])
        assert(Codec.decode(Codec.encode(action["state"])) == action["state"])
        # Private ammo/readiness and a distant unseen unit cannot rank a
        # different candidate. Compare decisions, not full hidden state.
        var changed: Dictionary = state.duplicate(true)
        changed["units"][1]["ammo"] = 0
        changed["units"][1]["reacted"] = true
        changed["units"][2]["pos"] = Vector2i(hidden_cell.x,6)
        assert(Observation.for_faction(changed,side) == known)
        assert(_signature(AI.step(changed,{"guarded_advance":true})) == _signature(action))
    print("PASS guarded advance: bounded public-risk ranking, mirrored legal replay, fog privacy and unchanged default")
    quit(0)
