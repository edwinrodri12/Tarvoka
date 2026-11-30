extends SceneTree

const Planner = preload("res://scripts/core/AIPhasePlanner.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Save = preload("res://scripts/core/SaveCodec.gd")
const Store = preload("res://scripts/core/SaveStore.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Benchmark = preload("res://tests/benchmark_p010_offline.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

func _initialize() -> void:
    call_deferred("_run")

func _fixture(first: int, fog: bool) -> Dictionary:
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    var army: Array = [Roles.make_unit("H",0,Vector2i(0,0),"line"),
        Roles.make_unit("A",1,Vector2i(6,3),"line"),
        Roles.make_unit("B",1,Vector2i(6,5),"line")]
    var state: Dictionary = Session.start(army,terrain,first,fog,false,true)
    state["economy"]["sites"] = [
        {"kind":"city","pos":Vector2i(5,3),"owner":-1},
        {"kind":"city","pos":Vector2i(5,5),"owner":-1}]
    assert(Economy.valid(state["economy"],terrain))
    return state

func _verify_benchmark_fixture() -> void:
    var board = Board.new()
    board.ai_enabled = false
    board.autosave_enabled = false
    root.add_child(board)
    for dimensions in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        for fog in [false,true]:
            board.new_game(Scenarios.RANDOM_SCENARIO_ID,true,fog,true,true,true,true,1,14321,dimensions)
            var expected: Dictionary = Benchmark.build_fixture(dimensions,fog)
            assert(board.state == expected,"Benchmark fixture differs from actual match")
            assert(Save.encode(board.state) == Save.encode(expected))
    board.queue_free()
    print("PASS P0-10 fixture parity: six exact board states and saves")

func _run() -> void:
    _verify_benchmark_fixture()
    for fog in [false,true]:
        var state: Dictionary = _fixture(1,fog)
        var frozen: Dictionary = state.duplicate(true)
        var planner = Planner.new()
        planner.begin(state)
        assert(planner.next_action(state) == AI.step(state))
        planner.begin(state,true)
        var first: Dictionary = planner.next_action(state)
        assert(first.get("valid",false) and first["action"] == "move")
        assert(not first.has("objective_plan") and not first.has("objective_target"))
        assert(planner.commitment_count() == 1)
        var second: Dictionary = planner.next_action(first["state"])
        assert(second.get("valid",false) and second["action"] == "move")
        assert(first["unit_id"] != second["unit_id"])
        assert(planner.commitment_count() == 2)
        assert(state == frozen)
        var ended: Dictionary = Session.end_turn(second["state"])["state"]
        assert(not planner.next_action(ended)["valid"] and planner.commitment_count() == 0)
        planner.begin(state,true)
        assert(planner.next_action(state) == first)
        planner.reset()
        assert(not planner.next_action(state)["valid"])

        # Both presentation modes and start-of-phase recovery must execute
        # the identical actual orders using independently rebuilt memory.
        var fast = Board.new()
        var paced = Board.new()
        var recovered = Board.new()
        var checkpoint: String = "user://tarvoka_objective_phase_%s.json" % str(fog)
        for board in [fast,paced,recovered]:
            board.size = Vector2(800,640)
            root.add_child(board)
            board._ai_lab_confirmed_objectives = true
            board.autosave_enabled = false
        fast.state = _fixture(0,fog)
        paced.state = fast.state.duplicate(true)
        paced.autosave_path = checkpoint
        paced.autosave_enabled = true
        paced.set_ai_detailed(true)
        var fast_actions: Array = []
        var paced_actions: Array = []
        var recovered_actions: Array = []
        fast.tactical_action_committed.connect(func(facts: Dictionary): fast_actions.append(facts.duplicate(true)))
        paced.tactical_action_committed.connect(func(facts: Dictionary): paced_actions.append(facts.duplicate(true)))
        recovered.tactical_action_committed.connect(func(facts: Dictionary): recovered_actions.append(facts.duplicate(true)))
        fast.finish_turn()
        paced.finish_turn()
        assert(paced._ai_running)
        var phase_start: Dictionary = Store.load(checkpoint)
        assert(not phase_start.is_empty() and phase_start["faction"] == 1)
        paced._process(1.0)
        assert(Store.load(checkpoint) == phase_start)
        recovered.autosave_path = checkpoint
        assert(recovered.resume_autosave())
        for iteration in range(64):
            if not paced._ai_running:
                break
            paced._process(1.0)
        assert(not paced._ai_running)
        assert(fast_actions.size() == 2)
        assert(fast_actions == paced_actions and fast_actions == recovered_actions)
        assert(fast.state == paced.state and fast.state == recovered.state)
        for facts in fast_actions:
            assert(not facts["result"].has("objective_plan") and not facts["result"].has("objective_target"))
        assert(fast._ai_phase_planner.commitment_count() == 0)
        assert(paced._ai_phase_planner.commitment_count() == 0)
        assert(recovered._ai_phase_planner.commitment_count() == 0)
        assert(Save.decode(Save.encode(fast.state)) == fast.state)
        assert(not fast.state.has("objective_plan"))
        for board in [fast,paced,recovered]:
            board.queue_free()
        for suffix in ["",".bak",".tmp"]:
            if FileAccess.file_exists(checkpoint+suffix):
                DirAccess.remove_absolute(ProjectSettings.globalize_path(checkpoint+suffix))
    print("PASS objective phase adapter: default parity, private transient memory, fast/paced/checkpoint equivalence")
    quit(0)
