extends SceneTree

const Director = preload("res://scripts/core/AIObjectiveDirector.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Planner = preload("res://scripts/core/AIPhasePlanner.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")

func _choose(state: Dictionary, plan: Dictionary, enabled: bool) -> Dictionary:
    var side: int = int(state["faction"])
    var knowledge: Dictionary = Observation.for_faction(state,side)
    var friends: Array = []
    var occupied: Array[Vector2i] = []
    for unit in knowledge["units"]:
        if int(unit["hp"]) <= 0:
            continue
        occupied.append(unit["pos"])
        if int(unit["faction"]) == side and not bool(unit["acted"]):
            friends.append(unit)
    return AI._capture_urban_site(state,knowledge,friends,occupied,{"confirmed_objectives":enabled,"objective_plan":plan})

func _initialize() -> void:
    var checked := 0
    for side in [0,1]:
        for fog in [false,true]:
            var dx: int = 1 if side == 0 else -1
            var x: int = 1 if side == 0 else 8
            var a := Vector2i(x,2)
            var b := Vector2i(x,3)
            var goal_a := Vector2i(x+dx*4,2)
            var goal_b := Vector2i(x+dx*4,5)
            var terrain: Array = []
            for y in range(8):
                var row: Array = []
                for col in range(10):
                    row.append("plain")
                terrain.append(row)
            var units: Array = [Roles.make_unit("A",side,a,"line"),Roles.make_unit("B",side,b,"line"),
                Roles.make_unit("X",1-side,Vector2i(9 if side == 0 else 0,7),"line")]
            for i in range(2):
                units[i]["move_points"] = 1
                units[i]["vision"] = 8
            var state: Dictionary = Session.start(units,terrain,side,fog,false,true)
            state["economy"]["sites"] = [{"kind":"city","pos":goal_a,"owner":-1},{"kind":"city","pos":goal_b,"owner":-1}]
            assert(Economy.valid(state["economy"],terrain))
            var before: Dictionary = state.duplicate(true)
            var first: Dictionary = _choose(state,{},true)
            assert(first.get("valid",false) and first["unit_id"] == "A" and first["objective_target"] == goal_a)
            assert(first["destination"] != goal_a)
            var moved: Dictionary = first["state"]
            var plan: Dictionary = first["objective_plan"]
            var baseline: Dictionary = _choose(moved,{},false)
            var adapted: Dictionary = _choose(moved,plan,true)
            assert(baseline.get("valid",false) and adapted.get("valid",false))
            assert(adapted["unit_id"] == "B" and adapted["objective_target"] == goal_b)
            assert(adapted["objective_plan"].size() == 2)
            assert(adapted["state"] == Session.move(moved,"B",adapted["destination"])["state"])
            var unreserved: Dictionary = _choose(moved,{},true)
            assert(unreserved.get("valid",false) and unreserved["objective_target"] == goal_a)
            assert(state == before and plan.size() == 1)
            var planner = Planner.new()
            planner.begin(state,false)
            assert(planner.next_action(state) == AI.step(state))
            planner.begin(state,true)
            var order: Dictionary = planner.next_action(state)
            assert(order.get("valid",false) and not order.has("objective_plan") and not order.has("objective_target"))
            assert(planner.commitment_count() == 1)
            planner.reset()
            assert(planner.commitment_count() == 0 and not planner.next_action(state)["valid"])
            checked += 1
    print("PASS remote urban objective reservations: %d mirrored fog fixtures" % checked)
    quit(0)
