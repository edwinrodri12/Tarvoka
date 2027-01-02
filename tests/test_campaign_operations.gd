extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Journey = preload("res://tests/campaign_journey.gd")
const Catalog = preload("res://scripts/core/CampaignScenarioCatalog.gd")
const Routes = preload("res://tests/campaign_operation_routes.gd")
const Rules = preload("res://scripts/core/Rules.gd")

const Store = preload("res://scripts/core/CampaignScenarioStore.gd")

func _required_openings() -> void:
    for number in [25,29,30,41,49,50]:
        var rules := Catalog.mission(number)
        var wire := JSON.stringify({"chapter":rules.CHAPTER,"version":1,"orders":[]})
        assert(rules.decode(wire).is_empty())
        assert(rules.encode(rules.start()).is_empty())
        var playable: Dictionary = rules.begin(false) if number < 30 else rules.begin({})
        var storage := Store.new(number)
        var path := "user://tarvoka_campaign_c%02d_qa_opening_%d.json" % [number,OS.get_process_id()]
        assert(storage.save(playable,path))
        assert(storage.save(playable,path))
        var file := FileAccess.open(path,FileAccess.WRITE)
        file.store_string(wire)
        file.close()
        var report := storage.load_report(path)
        assert(report["recovered"] and report["state"] == playable)
        assert(not rules.progress_text(report["state"]).is_empty())
        for suffix in ["",".bak"]:
            assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix)) == OK)
    # A chapter without a context legitimately saves before the first order.
    var ordinary := Catalog.mission(31)
    assert(ordinary.decode(ordinary.encode(ordinary.start())) == ordinary.start())
    print("PASS C25/C29/C30/C41/C49/C50 opening recovery and C31 empty history")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    _required_openings()
    assert(Journey.First.available_unlocks(Journey.exercise()) == ["G01"])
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
    _alternative_ending(records,"iron")
    _alternative_ending(records,"borders")
    assert(records[50]["decision"]["opening"] == "armistice")
    print("PASS campaign operations: tactical routes, defeats, replay and immutable state")
    quit()

func _alternative_ending(base: Dictionary, ending: String) -> void:
    var records := base.duplicate(true)
    records.erase(49)
    records.erase(50)
    records[36] = _branch(36,["secure","move:H:6:3","task:technician","end","move:H:6:5","task:families","end",
        "move:H:2:4","task:shelter","end","task:yard"],"secure")
    records[40] = _branch(40,Routes.ROUTES[40].slice(0,-1)+["delay"],"delay")
    records[45] = _branch(45,Routes.ROUTES[45].slice(0,-1)+["retain"],"retain")
    var finale: Array = Routes.ROUTES[50].duplicate()
    var mandate := "joint"
    var coalition := "local"
    if ending == "iron":
        records[42] = _branch(42,Routes.ROUTES[42].slice(0,-1)+["factory"],"factory")
        records[46] = _branch(46,["cover","move:U:6:3","attack:U:P","move:I:3:3","task:west","end",
            "move:I:5:3","end","move:I:7:3","task:east"],"cover")
        mandate = "command"
        coalition = "force"
        finale[finale.find("move:I:3:3")] = "move:I:5:4"
        finale[finale.find("move:I:3:2")] = "move:I:7:4"
        finale[finale.find("task:commission")] = "task:control"
    else:
        finale[finale.find("move:I:3:3")] = "move:I:3:5"
        finale[finale.find("move:I:3:2")] = "move:I:2:6"
        finale[finale.find("task:commission")] = "task:partition"
    records[49] = _branch(49,Routes.ROUTES[49].slice(0,-1)+[mandate],mandate,records)
    assert(records[49]["decision"]["opening"] == coalition)
    records[50] = _branch(50,finale,"",records)
    assert(records[50]["decision"]["opening"] == ending)
    print("PASS C50 "+ending)

func _branch(number: int, path: Array, choice: String, records := {}) -> Dictionary:
    var op := Catalog.mission(number)
    var state: Dictionary = op.begin(records)
    for command in path:
        var result: Dictionary = op.act(state,command)
        assert(result["valid"],command)
        state = result["state"]
    assert(op.completed(state) and op.narrative_record(state)["decision"]["choice"] == choice)
    return op.narrative_record(state)
