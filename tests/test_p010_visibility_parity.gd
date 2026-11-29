extends SceneTree

const V = preload("res://scripts/core/Visibility.gd")
const Reference = preload("res://tests/fixtures/P010ReferenceVisibility.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Save = preload("res://scripts/core/SaveCodec.gd")

func _initialize() -> void:
    call_deferred("_run")

func _compare(state: Dictionary) -> void:
    var snapshot: Dictionary = state.duplicate(true)
    for faction in [0,1]:
        assert(V.visible_cells(state,faction) == Reference.visible_cells(state,faction))
        assert(V.visible_cells(state,faction).keys() == Reference.visible_cells(state,faction).keys())
        assert(V.explored_cells(state,faction) == Reference.explored_cells(state,faction))
        assert(V.last_known_contacts(state,faction) == Reference.last_known_contacts(state,faction))
        assert(V.observed_state(state,faction) == Reference.observed_state(state,faction))
    var current: Dictionary = V.update_exploration(state)
    var prior: Dictionary = Reference.update_exploration(state)
    assert(current == prior)
    assert(Save.encode(current) == Save.encode(prior))
    assert(state == snapshot)

func _run() -> void:
    var board = Board.new()
    board.ai_enabled = false
    board.autosave_enabled = false
    root.add_child(board)
    var comparisons := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        for seed in [14321,27,917]:
            for fog in [false,true]:
                board.new_game(Scenarios.RANDOM_SCENARIO_ID,true,fog,true,true,true,true,0,seed,dims)
                var state: Dictionary = board.state.duplicate(true)
                _compare(state)
                comparisons += 1
                var next: Dictionary = Session.end_turn(state)
                assert(next.get("valid",false))
                _compare(next["state"])
                comparisons += 1
                # Simulate overlapping vision and a destroyed observer to
                # catch accidental reuse of a previous phase's sight map.
                var moved: Dictionary = next["state"].duplicate(true)
                if fog and moved["units"].size() >= 2:
                    moved["units"][0]["vision"] = 8
                    moved["units"][1]["vision"] = 1
                    moved["units"][1]["hp"] = 0
                _compare(moved)
                comparisons += 1
    assert(comparisons == 54)
    board.queue_free()
    await process_frame
    print("PASS P0-10 visibility parity: 54 snapshots, exact observations, exploration and contacts")
    quit(0)
