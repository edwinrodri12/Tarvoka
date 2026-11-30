extends "res://tests/test_core_ai_policy_matrix.gd"

# Same initial armies, resources and opening limits. Change one factor
# against the medium/clear/relay control at a time; separate seed holdout.
const FIXTURES := {
    "medium_control":{},
    "seed_holdout":{"seed":91357},
    "compact_size":{"dims":Vector2i(10,8)},
    "large_size":{"dims":Vector2i(40,30)},
    "rain_only":{"weather":"rain"},
    "snow_only":{"weather":"snow"},
    "elimination_only":{"relay":false},
    "baseline_control":{}
}

func _run() -> void:
    var fixture: String = OS.get_environment("TARVOKA_AI_HOLDOUT")
    assert(FIXTURES.has(fixture))
    var controls := {"dims":Vector2i(24,18),"seed":48271,"weather":"clear",
        "dynamic":false,"relay":true,"phase_limit":60}
    controls.merge(FIXTURES[fixture],true)
    var profile: String = "baseline" if fixture == "baseline_control" else "composition"
    var totals := {"adapted_win":0,"baseline_win":0,"censored":0}
    var pair_totals := {"sweep_adapted":0,"sweep_baseline":0,"split":0,"censored":0}
    var matches := 0
    for fog in [false,true]:
        for first in [0,1]:
            var pair: Array = []
            for adapted in [0,1]:
                var result: Dictionary = _play_profile(profile,"medium",fog,first,adapted,controls)
                result["fixture"] = fixture
                pair.append(result)
                totals[result["outcome"]] += 1
                matches += 1
                print("AI_HOLDOUT " + JSON.stringify(result))
            assert(pair[0]["initial_sha256"] == pair[1]["initial_sha256"])
            if profile == "baseline":
                assert(pair[0]["final_sha256"] == pair[1]["final_sha256"])
                assert(pair[0]["winner"] == pair[1]["winner"])
                assert(pair[0]["phases"] == pair[1]["phases"])
            var category := "split"
            if pair[0]["outcome"] == "censored" or pair[1]["outcome"] == "censored":
                category = "censored"
            elif pair[0]["outcome"] == "adapted_win" and pair[1]["outcome"] == "adapted_win":
                category = "sweep_adapted"
            elif pair[0]["outcome"] == "baseline_win" and pair[1]["outcome"] == "baseline_win":
                category = "sweep_baseline"
            pair_totals[category] += 1
    assert(matches == 8)
    print("AI_HOLDOUT_TOTAL " + JSON.stringify({"fixture":fixture,"games":totals,"pairs":pair_totals}))
    print("PASS AI controlled holdout: eight games; exact initial parity, authoritative replay, saved-state parity")
    quit(0)
