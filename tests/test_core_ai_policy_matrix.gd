extends "res://tests/test_core_ai_composition_league.gd"

const Profiles = preload("res://scripts/core/AIPolicyProfiles.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")

func _play_profile(profile: String, fixture: String, fog: bool, first: int, adapted: int, controls: Dictionary = {}) -> Dictionary:
    var dims := Vector2i(10,8)
    var seed := 14321
    var weather := "clear"
    var dynamic := false
    match fixture:
        "medium":
            dims = Vector2i(24,18)
            seed = 27
            weather = "rain"
            dynamic = true
        "large":
            dims = Vector2i(40,30)
            seed = 917
            weather = "snow"
        "compact":
            pass
        _:
            assert(false,"Unknown fixture")
    # Optional one-factor controls for a separate holdout suite. The original
    # nine matrix jobs retain their exact fixtures and phase limits.
    dims = controls.get("dims",dims)
    seed = int(controls.get("seed",seed))
    weather = str(controls.get("weather",weather))
    dynamic = bool(controls.get("dynamic",dynamic))
    var relay_mode: bool = bool(controls.get("relay",true))
    var phase_limit: int = int(controls.get("phase_limit",30))
    assert(phase_limit >= 1 and phase_limit <= 60)
    var terrain: Array = Scenarios.seeded_terrain(seed,dims)
    assert(Rules.valid_terrain(terrain))
    var units: Array = Roles.modern_armies(true)
    for unit in units:
        var old: Vector2i = unit["pos"]
        unit["pos"] = Vector2i(Scenarios.scale_x(old.x,dims),Scenarios.scale_y(old.y,dims))
    var state: Dictionary = Session.start(units,terrain,first,fog,relay_mode,true,true,true,weather,dynamic)
    assert(state.has("control") == relay_mode)
    state["map_seed"] = seed
    var initial: String = Save.encode(state)
    assert(not initial.is_empty())
    var plans := [{},{}]
    var metrics := {"actions":[0,0],"attacks":[0,0],"purchases":[0,0],"spend":[0,0],"retreats":[0,0],"coordinated_fire":[0,0],"coordinated_moves":[0,0],"risk_moves":[0,0],"cpu_us":[0,0],"max_step_us":[0,0]}
    var phases := 0
    var idle_phases := 0
    var stop := "phase_cap"
    for phase in range(phase_limit):
        if int(state["winner"]) != -1:
            break
        var side: int = int(state["faction"])
        var bound: int = state["units"].size()*2 + state["economy"]["sites"].size()
        var count := 0
        for index in range(bound):
            var before: Dictionary = state.duplicate(true)
            var opts: Dictionary = Profiles.options(profile,plans[side]) if side == adapted else {}
            var started: int = Time.get_ticks_usec()
            var action: Dictionary = AI.step(state,opts)
            var duration: int = Time.get_ticks_usec()-started
            metrics["cpu_us"][side] += duration
            metrics["max_step_us"][side] = maxi(metrics["max_step_us"][side],duration)
            assert(state == before)
            if not action.get("valid",false):
                break
            _replay(state,action)
            count += 1
            metrics["actions"][side] += 1
            if action["action"] == "attack":
                metrics["attacks"][side] += 1
            if action["action"] == "produce":
                metrics["purchases"][side] += 1
                metrics["spend"][side] += int(action["cost"])
            if action.get("reason","") == "retreat":
                metrics["retreats"][side] += 1
            if action.get("reason","") == "coordinated_fire":
                assert(side == adapted)
                metrics["coordinated_fire"][side] += 1
            if action.has("tactical_risk"):
                assert(side == adapted)
                metrics["risk_moves"][side] += 1
            if action.has("objective_plan"):
                assert(side == adapted)
                plans[side] = action["objective_plan"]
                var targets: Array = plans[side].values()
                assert(targets.size() <= 3)
                for target in targets:
                    assert(targets.count(target) == 1)
                metrics["coordinated_moves"][side] += 1
            state = action["state"]
            if int(state["winner"]) != -1:
                break
        phases += 1
        if int(state["winner"]) != -1:
            break
        idle_phases = idle_phases+1 if count == 0 else 0
        if idle_phases >= 4:
            stop = "idle"
            break
        var ended: Dictionary = Session.end_turn(state)
        assert(ended.get("valid",false))
        state = ended["state"]
    var saved: String = Save.encode(state)
    assert(not saved.is_empty() and Save.decode(saved) == state)
    var winner: int = int(state["winner"])
    if winner != -1:
        stop = "victory"
    return {"profile":profile,"fixture":fixture,"map":"%dx%d" % [dims.x,dims.y],
        "seed":seed,"weather":weather,"dynamic_weather":dynamic,"relay":relay_mode,"phase_limit":phase_limit,"fog":fog,"first":first,"adapted_side":adapted,
        "initial_sha256":initial.sha256_text(),"winner":winner,"phases":phases,"stop":stop,
        "outcome":"censored" if winner == -1 else ("adapted_win" if winner == adapted else "baseline_win"),
        "final_sha256":saved.sha256_text(),"metrics":metrics}

func _run() -> void:
    var profile: String = OS.get_environment("TARVOKA_AI_PROFILE")
    var fixture: String = OS.get_environment("TARVOKA_AI_FIXTURE")
    assert(profile in Profiles.CANDIDATES and fixture in ["compact","medium","large"])
    assert(Profiles.options("unknown").is_empty() and Profiles.options("baseline").is_empty())
    var plan := {"A":Vector2i(1,2)}
    var options: Dictionary = Profiles.options("combined",plan)
    options["objective_plan"]["A"] = Vector2i(3,4)
    assert(plan["A"] == Vector2i(1,2))
    var totals := {"adapted_win":0,"baseline_win":0,"censored":0}
    var matches := 0
    for fog in [false,true]:
        for first in [0,1]:
            var initial_digest := ""
            for adapted in [0,1]:
                var result: Dictionary = _play_profile(profile,fixture,fog,first,adapted)
                if adapted == 0:
                    initial_digest = result["initial_sha256"]
                else:
                    assert(result["initial_sha256"] == initial_digest)
                totals[result["outcome"]] += 1
                matches += 1
                print("AI_MATRIX " + JSON.stringify(result))
    assert(matches == 8)
    print("AI_MATRIX_TOTAL " + JSON.stringify(totals))
    print("PASS P1 policy matrix: 8 paired games per fixture/profile; exact initial-state parity and authoritative orders")
    quit(0)
