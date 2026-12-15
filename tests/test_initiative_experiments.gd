extends "res://tests/test_economy_self_play.gd"

# Keep the old 48-game regression intact. These are research-only fixtures.
const CANDIDATES := {
    "baseline":{},
    "round_scoring":{"round_scoring":true},
    "opening_3":{"opening":true},
    "elimination":{"relay":false},
    "reply_100":{"reply_credit":100},
    "reply_200":{"reply_credit":200},
    "opening_1":{"opening":true,"opening_limit":1},
    "opening_2":{"opening":true,"opening_limit":2},
    "combined":{"opening":true,"opening_limit":2,"round_scoring":true,"reply_credit":100},
    "urgency_both":{"policy":"both"},
    "urgency_first":{"policy":"first"},
    "urgency_second":{"policy":"second"}
}
# Separate calibration and held-out terrain. Seeds fixed before any results.
const COHORTS := {
    "fixed":[0,1,2],
    "calibration":[101,202,305,406],
    "holdout":[1101,2202,3305,4406]
}

func _initialize() -> void:
    var candidate: String = OS.get_environment("TARVOKA_BALANCE_CANDIDATE")
    var cohort: String = OS.get_environment("TARVOKA_BALANCE_COHORT")
    var source: String = OS.get_environment("TARVOKA_QA_SOURCE")
    assert(CANDIDATES.has(candidate) and COHORTS.has(cohort) and source.length() == 40)
    var controls: Dictionary = CANDIDATES[candidate].duplicate(true)
    controls["phase_limit"] = 60
    var games := 0
    for scenario in COHORTS[cohort]:
        var seed: int = 0 if cohort == "fixed" else int(scenario)
        var map_id: int = int(scenario) if seed == 0 else Scenarios.seeded_template(seed)
        controls["seed"] = seed
        for fog in [false,true]:
            for first in [0,1]:
                var result: Dictionary = _battle(map_id,first,fog,true,controls)
                var winner: int = result["winner"]
                assert(winner in [-1,0,1])
                assert(result["initial_sha256"].length() == 64 and result["final_sha256"].length() == 64)
                if controls.get("opening",false):
                    assert(result["first_orders"] <= int(controls.get("opening_limit",3)))
                if not controls.get("relay",true):
                    assert(result["scores"].is_empty() and result["stop"] != "relay")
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
    assert(games == COHORTS[cohort].size()*4)
    print("PASS paired initiative experiments")
    quit(0)
