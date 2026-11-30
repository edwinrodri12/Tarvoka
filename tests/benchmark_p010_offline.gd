extends SceneTree

const Roles = preload("res://scripts/core/UnitRoles.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Save = preload("res://scripts/core/SaveCodec.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

func _initialize() -> void:
    call_deferred("_run")

func _sample(seed_state: Dictionary) -> Dictionary:
    var state: Dictionary = seed_state.duplicate(true)
    var bound: int = state["units"].size() * 2 + state.get("economy",{}).get("sites",[]).size()
    var times: Array[int] = []
    var actions: int = 0
    var elapsed: int = 0
    for index in range(bound):
        if int(state.get("winner",-1)) != -1:
            break
        var immutable: Dictionary = state.duplicate(true)
        var started: int = Time.get_ticks_usec()
        var result: Dictionary = AI.step(state)
        var duration: int = Time.get_ticks_usec() - started
        assert(state == immutable)
        times.append(duration)
        elapsed += duration
        if not result.get("valid",false):
            break
        state = result["state"]
        actions += 1
    if int(state.get("winner",-1)) == -1:
        var end_started: int = Time.get_ticks_usec()
        var ended: Dictionary = Session.end_turn(state)
        elapsed += Time.get_ticks_usec() - end_started
        assert(ended.get("valid",false))
        state = ended["state"]
    assert(actions <= bound)
    var saved: String = Save.encode(state)
    assert(not saved.is_empty() and Save.decode(saved) == state)
    times.sort()
    var p95: int = times[clampi(int(ceil(times.size()*0.95))-1,0,times.size()-1)] if not times.is_empty() else 0
    return {"state":state,"actions":actions,"step_calls":times.size(),
        "phase_cpu_us":elapsed,"p95_step_us":p95,
        "max_step_us":times.back() if not times.is_empty() else 0,
        "save_bytes":saved.to_utf8_buffer().size(),"state_sha256":saved.sha256_text()}

# Same seeded modern match as TouchBoard.new_game, without loading UI scripts.
# Verified against the real board by the phase adapter regression suite.
static func build_fixture(dimensions: Vector2i, fog: bool) -> Dictionary:
    var units: Array = Roles.modern_armies(true)
    if dimensions != Vector2i(10,8):
        for unit in units:
            var old: Vector2i = unit["pos"]
            unit["pos"] = Vector2i(Scenarios.scale_x(old.x,dimensions),Scenarios.scale_y(old.y,dimensions))
    var state: Dictionary = Session.start(units,Scenarios.seeded_terrain(14321,dimensions),1,fog,true,true,true,true,"clear",false)
    state["map_seed"] = 14321
    return state

func _run() -> void:
    for dimensions in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        for fog in [false,true]:
            var original: Dictionary = build_fixture(dimensions,fog)
            var frozen: Dictionary = original.duplicate(true)
            var reference: Dictionary = {}
            for repetition in range(3):
                var sample: Dictionary = _sample(original)
                if repetition == 0:
                    reference = sample["state"]
                else:
                    assert(sample["state"] == reference)
                assert(original == frozen)
                sample.erase("state")
                sample["map"] = "%dx%d" % [dimensions.x,dimensions.y]
                sample["fog"] = fog
                sample["seed"] = 14321
                sample["repetition"] = repetition + 1
                sample["static_memory_bytes"] = Performance.get_monitor(Performance.MEMORY_STATIC)
                print("P010_METRIC " + JSON.stringify(sample))
    print("PASS P0-10 offline deterministic AI benchmark: 18 samples")
    quit(0)
