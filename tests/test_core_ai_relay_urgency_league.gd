extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Save = preload("res://scripts/core/SaveCodec.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")

func _initialize() -> void:
    call_deferred("_run")

func _army() -> Array:
    return Roles.modern_armies(true)

func _replay(before: Dictionary, action: Dictionary) -> void:
    var expected: Dictionary = {}
    match str(action["action"]):
        "move":
            expected = Session.move(before,str(action["unit_id"]),action["destination"])
        "attack":
            assert(not Visibility.enabled(before) or Visibility.is_unit_visible(before,int(before["faction"]),str(action["defender_id"])))
            expected = Session.attack(before,str(action["attacker_id"]),str(action["defender_id"]))
        "produce":
            expected = Session.purchase(before,action["factory"],str(action["role"]))
        "resupply":
            expected = Session.resupply(before,str(action["unit_id"]))
        _:
            assert(false,"Unrecognized order")
    assert(expected.get("valid",false))
    assert(expected["state"] == action["state"],"AI order differs from authoritative engine")

func _play(map_id: int, fog: bool, first: int, adapted: int, controls: Dictionary = {}) -> Dictionary:
    # Identical initial resources and army in each policy-swapped pair.
    var dims: Vector2i = controls.get("dims",Vector2i(10,8))
    var seed: int = int(controls.get("seed",0))
    var weather: String = str(controls.get("weather","clear"))
    var terrain: Array = Scenarios.seeded_terrain(seed,dims) if seed > 0 else Scenarios.terrain(map_id,dims)
    assert(Rules.valid_terrain(terrain))
    var army: Array = _army()
    for unit in army:
        var pos: Vector2i = unit["pos"]
        unit["pos"] = Vector2i(Scenarios.scale_x(pos.x,dims),Scenarios.scale_y(pos.y,dims))
    var state: Dictionary = Session.start(army,terrain,first,fog,true,true,true,bool(controls.get("balanced",false)),weather)
    assert(state.has("economy") and state.has("control"))
    if seed > 0:
        state["map_seed"] = seed
    var initial: String = Save.encode(state)
    assert(not initial.is_empty())
    var opening_trace: Array = []
    var phases := 0
    var actions := 0
    var retreats := [0,0]
    var attacks := [0,0]
    var idle_phases := 0
    var cpu_us := [0,0]
    var stop := "phase_cap"
    var max_step_us := [0,0]
    var purchases := [0,0]
    var spend := [0,0]
    var urgent_relays := [0,0]
    # Optional research telemetry, without changing historical fixture output.
    var research: String = str(controls.get("experimental_policy",""))
    var policy_sides: Array = controls.get("policy_sides",[])
    assert(research in ["","adaptive_production"])
    assert(research.is_empty() or not bool(controls.get("relay_urgency",true)))
    var counters := [0,0]
    var reasons: Array = [{},{}]
    var recruited: Array = [{},{}]
    var services := [0,0]
    var decisions := [0,0]
    for phase in range(int(controls.get("phase_limit",40))):
        if int(state["winner"]) != -1:
            break
        var side: int = int(state["faction"])
        var budget: int = state["units"].size()*2 + state.get("economy",{}).get("sites",[]).size()
        var count := 0
        for step in range(budget):
            var immutable: Dictionary = state.duplicate(true)
            var started: int = Time.get_ticks_usec()
            var options := {"relay_urgency":bool(controls.get("relay_urgency",true)) and side == adapted}
            if not research.is_empty():
                options[research] = side in policy_sides
                decisions[side] += 1
            var action: Dictionary = AI.step(state,options)
            var duration: int = Time.get_ticks_usec()-started
            cpu_us[side] += duration
            max_step_us[side] = maxi(max_step_us[side],duration)
            assert(state == immutable)
            if not action.get("valid",false):
                break
            _replay(state,action)
            if not research.is_empty():
                var reason: String = str(action.get("reason",action["action"]))
                reasons[side][reason] = int(reasons[side].get(reason,0))+1
                if reason == "domain_counter":
                    assert(side in policy_sides and action["action"] == "produce")
                    counters[side] += 1
                if action["action"] == "produce":
                    var role: String = str(action["role"])
                    recruited[side][role] = int(recruited[side].get(role,0))+1
                elif action["action"] == "resupply":
                    services[side] += 1
                var serialized: String = Save.encode(action["state"])
                assert(not serialized.is_empty() and Save.decode(serialized) == action["state"])
            if action.get("reason","") == "urgent_relay":
                assert(side == adapted)
                urgent_relays[side] += 1
            if action["action"] == "produce":
                purchases[side] += 1
                spend[side] += int(action["cost"])
            state = action["state"]
            count += 1
            actions += 1
            if action.get("reason","") == "retreat":
                retreats[side] += 1
            if action["action"] == "attack":
                attacks[side] += 1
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
        if phases <= 4:
            var hp := [0,0]
            var live := [0,0]
            var cities := [0,0]
            var producers := [0,0]
            for unit in state["units"]:
                if int(unit["hp"]) > 0:
                    hp[int(unit["faction"])] += int(unit["hp"])
                    live[int(unit["faction"])] += 1
            for site in state["economy"]["sites"]:
                var owner: int = site["owner"]
                if owner in [0,1]:
                    if site["kind"] == "city":
                        cities[owner] += 1
                    else:
                        producers[owner] += 1
            opening_trace.append({"phase":phases,"side":side,"orders":count,"hp":hp,"live":live,"cities":cities,"producers":producers,"credits":state["economy"]["credits"].duplicate(),"scores":state["control"]["scores"].duplicate(),"purchases":purchases.duplicate()})
    var winner: int = int(state["winner"])
    if winner != -1:
        stop = "victory"
    var saved: String = Save.encode(state)
    assert(not saved.is_empty() and Save.decode(saved) == state)
    var result := {"map":map_id,"dims":"%dx%d" % [dims.x,dims.y],"seed":seed,"weather":weather,"fog":fog,"first":first,"adapted_side":adapted,
        "initial_sha256":initial.sha256_text(),"final_sha256":saved.sha256_text(),
        "winner":winner,"outcome":"censored" if winner == -1 else ("adapted_win" if winner == adapted else "baseline_win"),
        "stop":stop,"phases":phases,"actions":actions,"retreats":retreats,
        "attacks":attacks,"cpu_us":cpu_us,"max_step_us":max_step_us,"purchases":purchases,"spend":spend,"urgent_relays":urgent_relays,"opening_trace":opening_trace}
    if not research.is_empty():
        result["policy"] = research
        result["policy_sides"] = policy_sides.duplicate()
        result["counter_purchases"] = counters
        result["reason_counts"] = reasons
        result["purchased_roles"] = recruited
        result["services"] = services
        result["decision_counts"] = decisions
    return result

func _run() -> void:
    var fixture: String = OS.get_environment("TARVOKA_RELAY_FIXTURE")
    var controls: Dictionary = {}
    var maps: Array = [0,1,2]
    match fixture:
        "", "original":
            pass
        "compact_new":
            maps = [0]
            controls = {"dims":Vector2i(10,8),"seed":48271,"weather":"clear","balanced":true,"phase_limit":60}
        "medium_new":
            maps = [0]
            controls = {"dims":Vector2i(24,18),"seed":91357,"weather":"rain","balanced":true,"phase_limit":60}
        "large_new":
            maps = [0]
            controls = {"dims":Vector2i(40,30),"seed":71839,"weather":"snow","balanced":true,"phase_limit":60}
        _:
            assert(false,"Unknown fixture")
    var totals := {"adapted_win":0,"baseline_win":0,"censored":0}
    var pairs := {"sweep_adapted":0,"sweep_baseline":0,"split":0,"censored":0}
    var matches := 0
    for map_id in maps:
        for fog in [false,true]:
            for first in [0,1]:
                var pair: Array = []
                for adapted in [0,1]:
                    var result: Dictionary = _play(map_id,fog,first,adapted,controls)
                    result["fixture"] = fixture
                    totals[result["outcome"]] += 1
                    pair.append(result)
                    matches += 1
                    print("AI_RELAY_CANDIDATE " + JSON.stringify(result))
                assert(pair[0]["initial_sha256"] == pair[1]["initial_sha256"])
                if pair[0]["outcome"] == "censored" or pair[1]["outcome"] == "censored":
                    pairs["censored"] += 1
                elif pair[0]["outcome"] == pair[1]["outcome"]:
                    pairs["sweep_adapted" if pair[0]["outcome"] == "adapted_win" else "sweep_baseline"] += 1
                else:
                    pairs["split"] += 1
    assert(matches == maps.size()*8)
    print("AI_RELAY_CANDIDATE_TOTAL " + JSON.stringify({"fixture":fixture,"games":totals,"pairs":pairs}))
    print("PASS isolated relay candidate: %d paired games, authoritative replay and save parity" % matches)
    quit(0)
