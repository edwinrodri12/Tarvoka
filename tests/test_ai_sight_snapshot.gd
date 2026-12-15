extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Observe = preload("res://scripts/core/AIObservation.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Vision = preload("res://scripts/core/Visibility.gd")

func _initialize() -> void:
    assert(Observe.snapshot({},-1) == {"knowledge":{},"sight":{}})
    var checked := 0
    for size in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        for side in [0,1]:
            for fog in [true,false]:
                var start := Vector2i(1,3) if side == 0 else Vector2i(size.x-2,3)
                var forward := Vector2i.RIGHT if side == 0 else Vector2i.LEFT
                var units := [Roles.make_unit("own",side,start,"line"),
                    Roles.make_unit("other",1-side,start+4*forward,"line")]
                units[0]["vision"] = 2
                units[1]["ammo"] = 0
                var state := Session.start(units,Scenarios.terrain(0,size),side,fog)
                var frozen := state.duplicate(true)
                var first := Observe.snapshot(state,side)
                assert(first["knowledge"] == Observe.for_faction(state,side))
                if fog:
                    assert(first["sight"]["visible"] == Vision.visible_cells(state,side))
                    assert(first["knowledge"]["units"].size() == 1)
                    first["sight"]["visible"].clear()
                else:
                    assert(first["sight"].is_empty())
                first["knowledge"]["units"][0]["moved"] = true
                assert(state == frozen)
                var plan := AI.step(state)
                assert(plan["valid"] and plan["action"] == "move")
                assert(plan["state"] == Session.move(state,"own",plan["destination"])["state"])
                assert(not plan["state"].has("sight") and not plan["state"].has("knowledge"))

                var moved := Session.move(state,"own",start+2*forward)
                assert(moved["valid"])
                var after: Dictionary = moved["state"]
                var second := Observe.snapshot(after,side)
                assert(second["knowledge"] == Observe.for_faction(after,side))
                assert(second["knowledge"]["units"].size() == 2)
                assert(not second["knowledge"]["units"][1].has("ammo"))
                if fog:
                    assert(second["sight"]["visible"] == Vision.visible_cells(after,side))
                    assert(second["sight"]["visible"].has(units[1]["pos"]))
                    var opponent := Observe.snapshot(after,1-side)
                    assert(opponent["sight"]["visible"] == Vision.visible_cells(after,1-side))
                else:
                    assert(second["sight"].is_empty())
                assert(AI.step(state) == plan and state == frozen)
                checked += 1
    assert(checked == 12)
    print("PASS AI sight: 12 fresh decisions and post-move projections, both sides, no private stock or stale cells")
    quit(0)
