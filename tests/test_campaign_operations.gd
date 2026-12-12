extends SceneTree

const Catalog = preload("res://scripts/core/CampaignScenarioCatalog.gd")
const Routes = preload("res://tests/campaign_operation_routes.gd")
const Rules = preload("res://scripts/core/Rules.gd")

func _initialize() -> void:
    var records := {}
    for number in range(30,Catalog.LAST_CHAPTER+1):
        var op := Catalog.mission(number)
        var state: Dictionary = op.begin(records)
        assert(Rules.valid_terrain(state["field"]["terrain"]),op.CHAPTER)
        assert(not op.act(state,"move:invalid:1:2")["valid"])
        for order in Routes.ROUTES[number]:
            var before := state.duplicate(true)
            var result: Dictionary = op.act(state,order)
            if not result["valid"]:
                push_error("%s %s R%d %s %s" % [op.CHAPTER,order,state["turn"],state["failure"],state["field"]["units"]])
                quit(1)
                return
            assert(state == before)
            state = result["state"]
        assert(op.completed(state),op.CHAPTER)
        assert(op.decode(op.encode(state)) == state)
        var altered := state.duplicate(true)
        altered["turn"] += 1
        assert(op.encode(altered).is_empty())
        var idle: Dictionary = op.begin(records)
        for round_index in range(op.spec["limit"]+1):
            if idle["status"] != "active":
                break
            var order: String = op.spec["choices"].keys()[0] if op.choice_pending(idle) else "end"
            idle = op.act(idle,order)["state"]
        assert(idle["status"] == "lost" and not op.completed(idle),op.CHAPTER)
        records[number] = op.narrative_record(state)
        print("%s victory R%d / defeat %s" % [op.CHAPTER,state["turn"],idle["failure"]])
    print("PASS campaign operations: tactical routes, defeats, replay and immutable state")
    quit()
