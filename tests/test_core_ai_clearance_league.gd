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

func _play(map_id: int, fog: bool, first: int, adapted: int) -> Dictionary:
    # Identical initial resources and army in each policy-swapped pair.
    var economy: bool = true
    var state: Dictionary = Session.start(_army(),Scenarios.terrain(map_id),first,fog,economy,economy,true)
    var phases := 0
    var actions := 0
    var retreats := [0,0]
    var attacks := [0,0]
    var idle_phases := 0
    var cpu_us := [0,0]
    var stop := "phase_cap"
    var plans := [{},{}]
    var coordinated_moves := 0
    var risk_moves := 0
    var lethal_exposures := 0
    var coordinated_attacks := 0
    var purchases := [0,0]
    var spend := [0,0]
    var composition_reasons: Dictionary = {}
    var clearances := [0,0]
    for phase in range(40):
        if int(state["winner"]) != -1:
            break
        var side: int = int(state["faction"])
        var budget: int = state["units"].size()*2 + state.get("economy",{}).get("sites",[]).size()
        var count := 0
        for step in range(budget):
            var immutable: Dictionary = state.duplicate(true)
            var started: int = Time.get_ticks_usec()
            var action: Dictionary = AI.step(state,{"adaptive_composition":true,"clear_production":side == adapted})
            cpu_us[side] += Time.get_ticks_usec()-started
            assert(state == immutable)
            if not action.get("valid",false):
                break
            _replay(state,action)
            if action.get("reason","") == "production_clearance":
                assert(side == adapted)
                clearances[side] += 1
            if action["action"] == "produce":
                purchases[side] += 1
                spend[side] += int(action["cost"])
                if side == adapted:
                    var reason: String = str(action.get("reason",""))
                    composition_reasons[reason] = int(composition_reasons.get(reason,0))+1
            if action.get("reason","") == "coordinated_fire":
                assert(side == adapted)
                coordinated_attacks += 1
            if action.has("tactical_risk"):
                assert(side == adapted)
                risk_moves += 1
                if action["tactical_risk"].get("combined_lethal",false):
                    lethal_exposures += 1
            if action.has("objective_plan"):
                assert(side == adapted)
                plans[side] = action["objective_plan"]
                var targets: Array = plans[side].values()
                assert(targets.size() <= 3)
                for target in targets:
                    assert(targets.count(target) == 1)
                coordinated_moves += 1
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
    var winner: int = int(state["winner"])
    if winner != -1:
        stop = "victory"
    var saved: String = Save.encode(state)
    assert(not saved.is_empty() and Save.decode(saved) == state)
    return {"map":map_id,"fog":fog,"first":first,"adapted_side":adapted,
        "winner":winner,"outcome":"censored" if winner == -1 else ("adapted_win" if winner == adapted else "baseline_win"),
        "stop":stop,"phases":phases,"actions":actions,"retreats":retreats,
        "attacks":attacks,"cpu_us":cpu_us,"risk_moves":risk_moves,"purchases":purchases,"spend":spend,"composition_reasons":composition_reasons,"clearances":clearances}

func _run() -> void:
    var totals := {"adapted_win":0,"baseline_win":0,"censored":0}
    var matches := 0
    for map_id in range(3):
        for fog in [false,true]:
            for first in [0,1]:
                for adapted in [0,1]:
                    var result: Dictionary = _play(map_id,fog,first,adapted)
                    totals[result["outcome"]] += 1
                    matches += 1
                    print("AI_CLEARANCE_LEAGUE " + JSON.stringify(result))
    assert(matches == 24)
    print("AI_LEAGUE_TOTAL " + JSON.stringify(totals))
    print("PASS real BasicAI clearance league: 24 policy-swapped battles, authoritative replay and save parity")
    quit(0)
