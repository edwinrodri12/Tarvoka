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
    _branch(42,Routes.ROUTES[42].slice(0,-1)+["factory"],"factory")
    _branch(45,Routes.ROUTES[45].slice(0,-1)+["retain"],"retain")
    _branch(46,["cover","move:U:6:3","attack:U:P","move:I:3:3","task:west","end","move:I:5:3","end","move:I:7:3","task:east"],"cover")
    _branch(47,["move:R:4:3","task:radio","move:A:4:2","attack:A:S","end","move:R:7:3","task:cancel"],"")
    _branch(36,["secure","move:H:6:3","task:technician","end","move:H:6:5","task:families","end",
        "move:H:2:4","task:shelter","end","task:yard"],"secure")
    for decision in ["keep","delay"]:
        var path: Array = Routes.ROUTES[40].duplicate()
        path[-1] = decision
        _branch(40,path,decision)
    print("PASS campaign operations: tactical routes, defeats, replay and immutable state")
    quit()

func _branch(number: int, path: Array, choice: String) -> void:
    var op := Catalog.mission(number)
    var state: Dictionary = op.begin({})
    for command in path:
        var result: Dictionary = op.act(state,command)
        assert(result["valid"],command)
        state = result["state"]
    assert(op.completed(state) and op.narrative_record(state)["decision"]["choice"] == choice)
