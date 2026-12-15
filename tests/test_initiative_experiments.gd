extends "res://tests/test_economy_self_play.gd"

# Keep the old 48-game regression intact. These are research-only fixtures.
const CANDIDATES := {
    "baseline":{},
    "round_scoring":{"round_scoring":true},
    "opening_3":{"opening":true},
    "opening_3_round":{"opening":true,"round_scoring":true},
    "opening_3_reply_100":{"opening":true,"reply_credit":100},
    "opening_3_reply_200":{"opening":true,"reply_credit":200},
    "elimination":{"relay":false},
    "reply_100":{"reply_credit":100},
    "reply_200":{"reply_credit":200},
    "opening_1":{"opening":true,"opening_limit":1},
    "opening_2":{"opening":true,"opening_limit":2},
    "combined":{"opening":true,"opening_limit":2,"round_scoring":true,"reply_credit":100},
    "urgency_both":{"policy":"both"},
    "urgency_first":{"policy":"first"},
    "urgency_second":{"policy":"second"},
    "modern_external_3":{"external_first_cap":3},
    "modern_external_4":{"external_first_cap":4},
    "modern_external_5":{"external_first_cap":5},
    "modern_external_6":{"external_first_cap":6},
    "modern_reply_3":{"opening":true,"external_reply_cap":3},
    "modern_reply_4":{"opening":true,"external_reply_cap":4},
    "modern_reply_5":{"opening":true,"external_reply_cap":5},
    "modern_live_urgency":{"opening":true,"policy":"both"}
}
# Separate calibration and held-out terrain. Seeds fixed before any results.
const Domains = preload("res://scripts/core/Domains.gd")
const COHORTS := {
    "fixed":[0,1,2],
    "calibration":[104,201,306,403],
    "holdout":[1104,2201,3306,4403]
}

func _initialize() -> void:
    var candidate: String = OS.get_environment("TARVOKA_BALANCE_CANDIDATE")
    var cohort: String = OS.get_environment("TARVOKA_BALANCE_COHORT")
    var source: String = OS.get_environment("TARVOKA_QA_SOURCE")
    var ruleset: String = OS.get_environment("TARVOKA_BALANCE_RULESET")
    assert(ruleset in ["classic","modern"])
    assert(CANDIDATES.has(candidate) and COHORTS.has(cohort) and source.length() == 40)
    assert(not candidate.begins_with("modern_") or ruleset == "modern")
    var controls: Dictionary = CANDIDATES[candidate].duplicate(true)
    controls["phase_limit"] = 60
    var games := 0
    var scenarios: Array = COHORTS[cohort].duplicate()
    if ruleset == "modern" and cohort == "fixed":
        scenarios.append(3)
    var shard: String = OS.get_environment("TARVOKA_BALANCE_SCENARIO")
    if not shard.is_empty():
        assert(shard.is_valid_int() and int(shard) in scenarios)
        scenarios = [int(shard)]
    for scenario in scenarios:
        var seed: int = 0 if cohort == "fixed" else int(scenario)
        var map_id: int = int(scenario) if seed == 0 else Scenarios.seeded_template(seed)
        controls["seed"] = seed
        for fog in [false,true]:
            for first in [0,1]:
                var result: Dictionary = _modern_battle(map_id,first,fog,controls) if ruleset == "modern" else _battle(map_id,first,fog,true,controls)
                var winner: int = result["winner"]
                assert(winner in [-1,0,1])
                assert(result["initial_sha256"].length() == 64 and result["final_sha256"].length() == 64)
                if controls.get("opening",false):
                    assert(result["first_orders"] <= int(controls.get("opening_limit",3)))
                if not controls.get("relay",true):
                    assert(result["scores"].is_empty() and result["stop"] != "relay")
                result["ruleset"] = ruleset
                result["candidate"] = candidate
                result["cohort"] = cohort
                result["source"] = source
                result["map"] = map_id
                result["seed"] = seed
                result["fog"] = fog
                result["first"] = first
                result["outcome"] = "censored" if winner == -1 else ("first_win" if winner == first else "second_win")
                print("BALANCE_GAME " + JSON.stringify(result))
                games += 1
    assert(games == scenarios.size()*4)
    print("PASS paired initiative experiments")
    quit(0)

# Modern roster and its existing four-relay round scoring. Same experiment
# protocol; the credit grant scales by the normal city income (2.5x).
static func _modern_battle(map_id: int, first: int, fog: bool, controls: Dictionary) -> Dictionary:
    var seed: int = int(controls.get("seed",0))
    var terrain: Array = Scenarios.seeded_terrain(seed) if seed > 0 else Scenarios.terrain(map_id)
    var relay_mode: bool = bool(controls.get("relay",true))
    var opening: bool = bool(controls.get("opening",false))
    var state: Dictionary = Session.start(Roles.modern_armies(true),terrain,first,fog,relay_mode,true,true,opening)
    assert(not state.get("economy",{}).is_empty())
    assert(not relay_mode or state.has("control"))
    if opening:
        state["opening"]["limit"] = int(controls.get("opening_limit",3))
    var bonus: int = roundi(float(controls.get("reply_credit",0))*2.5)
    state["economy"]["credits"][1-first] += bonus
    assert(Economy.valid(state["economy"],terrain))
    var initial: String = Codec.encode(state)
    assert(not initial.is_empty() and Codec.decode(initial) == state)
    var action_counts := {"move":0,"attack":0,"produce":0,"resupply":0}
    var purchased_roles: Dictionary = {}
    var domains: Dictionary = {}
    var timings: Array[int] = []
    var first_round: Dictionary = {}
    var first_orders := 0
    var reply_orders := 0
    var first_cap: int = int(controls.get("external_first_cap",0))
    var reply_cap: int = int(controls.get("external_reply_cap",0))
    assert(first_cap in [0,3,4,5,6] and reply_cap in [0,3,4,5])
    assert(first_cap == 0 or not opening)
    assert(reply_cap == 0 or opening)
    var phases := 0
    var idle := 0
    var captures := 0
    var spent := 0
    var restored := 0
    var stop := "phase_cap"
    var policy: String = str(controls.get("policy","baseline"))
    for phase in range(int(controls.get("phase_limit",60))):
        if int(state["winner"]) != -1:
            break
        var side: int = int(state["faction"])
        var options: Dictionary = {"relay_urgency":true} if policy == "both" or (policy == "first" and side == first) or (policy == "second" and side != first) else {}
        var budget: int = state["units"].size()*2 + state["economy"]["sites"].size()
        var made := 0
        for action_index in range(budget+1):
            # QA-only early end of phase; Session and saved rules remain
            # untouched. AI does NOT see the external budget, so compare
            # external_3 with native opening_3 before interpreting results.
            if (phase == 0 and first_cap > 0 and made >= first_cap) or (phase == 1 and reply_cap > 0 and made >= reply_cap):
                break
            var frozen: Dictionary = state.duplicate(true)
            var visible: Dictionary = Visibility.visible_cells(state,side) if fog else {}
            var started: int = Time.get_ticks_usec()
            var choice: Dictionary = AI.step(state,options)
            timings.append(Time.get_ticks_usec()-started)
            assert(state == frozen)
            if not choice.get("valid",false):
                break
            var action: String = str(choice["action"])
            assert(action_counts.has(action))
            var replay: Dictionary = {}
            match action:
                "move":
                    assert(not fog or visible.has(choice["destination"]))
                    replay = Session.move(state,str(choice["unit_id"]),choice["destination"])
                "attack":
                    assert(not fog or Visibility.is_unit_visible(state,side,str(choice["defender_id"])))
                    replay = Session.attack(state,str(choice["attacker_id"]),str(choice["defender_id"]))
                "produce":
                    var role: String = str(choice["role"])
                    replay = Session.purchase(state,choice["factory"],role)
                    purchased_roles[role] = int(purchased_roles.get(role,0))+1
                    spent += Economy.cost(role)
                "resupply":
                    replay = Session.resupply(state,str(choice["unit_id"]))
                    spent += int(choice["cost"])
            assert(replay.get("valid",false) and replay["state"] == choice["state"])
            var next: Dictionary = choice["state"]
            assert(int(next["faction"]) == side and Economy.valid(next["economy"],terrain))
            assert(next["economy"]["credits"][1-side] == state["economy"]["credits"][1-side])
            assert(next["economy"]["turn"] == state["economy"]["turn"])
            var encoded: String = Codec.encode(next)
            assert(not encoded.is_empty() and Codec.decode(encoded) == next)
            if restored == 0 and action == "produce" and int(next["winner"]) == -1:
                assert(AI.step(Codec.decode(encoded),options) == AI.step(next,options))
                restored += 1
            action_counts[action] += 1
            made += 1
            assert(made <= budget)
            if phase == 0:
                first_orders += 1
            elif phase == 1:
                reply_orders += 1
            state = next
            for unit in state["units"]:
                if int(unit["hp"]) > 0:
                    var domain: String = Domains.domain(unit)
                    domains[domain] = true
            if int(state["winner"]) != -1:
                break
        if int(state["winner"]) != -1:
            break
        idle = idle+1 if made == 0 else 0
        if idle >= 5:
            stop = "idle"
            break
        var ended: Dictionary = Session.end_turn(state)
        assert(ended.get("valid",false))
        var next: Dictionary = ended["state"]
        assert(Economy.valid(next["economy"],terrain))
        for i in range(state["economy"]["sites"].size()):
            if next["economy"]["sites"][i]["owner"] != state["economy"]["sites"][i]["owner"]:
                captures += 1
        if int(next["winner"]) == -1:
            var responder: int = 1-side
            assert(next["faction"] == responder)
            assert(next["economy"]["credits"][responder] == mini(Economy.MAX_CREDITS,int(state["economy"]["credits"][responder])+Economy.income_for(next["economy"],responder)))
        var encoded: String = Codec.encode(next)
        assert(not encoded.is_empty() and Codec.decode(encoded) == next)
        state = next
        phases += 1
        if phase == 1:
            first_round = _initiative_snapshot(state)
    var final: String = Codec.encode(state)
    assert(not final.is_empty() and Codec.decode(final) == state)
    var winner: int = int(state["winner"])
    if winner != -1:
        stop = "relay" if state.has("control") and Relays.score_winner(state["control"]) == winner else "elimination"
    assert(first_cap == 0 or first_orders <= first_cap)
    assert(reply_cap == 0 or reply_orders <= reply_cap)
    timings.sort()
    var p95: int = timings[clampi(ceili(timings.size()*0.95)-1,0,timings.size()-1)] if not timings.is_empty() else 0
    return {"winner":winner,"turns":phases,"stop":stop,"first_orders":first_orders,"reply_orders":reply_orders,"purchases":action_counts["produce"],"captured":captures,"spent":spent,"replayed":action_counts["move"]+action_counts["attack"]+action_counts["produce"]+action_counts["resupply"],"restored":restored,"scores":state.get("control",{}).get("scores",[]),"initial_sha256":initial.sha256_text(),"final_sha256":final.sha256_text(),"first_round":first_round,"final_snapshot":_initiative_snapshot(state),"decision_count":timings.size(),"decision_p95_us":p95,"action_counts":action_counts,"purchased_roles":purchased_roles,"domains":domains.keys()}
