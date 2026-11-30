extends "res://tests/test_core_ai_relay_urgency_league.gd"

const Profiles = preload("res://scripts/core/AIDifficultyCandidates.gd")

func _run() -> void:
    var comparison: String = OS.get_environment("TARVOKA_LADDER_PAIR")
    var fixture: String = OS.get_environment("TARVOKA_LADDER_FIXTURE")
    var profiles: Dictionary = {"cautious_normal":["cautious","normal"],
        "normal_direct":["normal","direct"],"direct_relay":["direct","direct_relay"]}
    var fixtures: Dictionary = {
        "compact":{"dims":Vector2i(10,8),"seed":17009},
        "medium":{"dims":Vector2i(24,18),"seed":17010},
        "large":{"dims":Vector2i(40,30),"seed":17011}}
    assert(profiles.has(comparison) and fixtures.has(fixture))
    assert(Profiles.options("normal").is_empty() and not Profiles.known("unknown"))
    assert(Profiles.options("unknown").is_empty())
    var pair_ids: Array = profiles[comparison]
    for id in pair_ids:
        assert(Profiles.known(id))
        var copy: Dictionary = Profiles.options(id)
        copy["tamper"] = true
        assert(not Profiles.options(id).has("tamper"))
    var controls: Dictionary = fixtures[fixture].duplicate(true)
    controls.merge({"weather":"clear","balanced":true,"phase_limit":60,
        "policy_options":[Profiles.options(pair_ids[0]),Profiles.options(pair_ids[1])]})
    var totals := {"adapted_win":0,"baseline_win":0,"censored":0}
    var pairs := {"sweep_adapted":0,"sweep_baseline":0,"split":0,"censored":0}
    var games := 0
    for fog in [false,true]:
        for first in [0,1]:
            var pair: Array = []
            for adapted in [0,1]:
                var result: Dictionary = _play(0,fog,first,adapted,controls)
                assert(not result["opening_trace"].is_empty())
                assert(result["opening_trace"][0]["orders"] <= 3)
                result["lower_candidate"] = pair_ids[0]
                result["upper_candidate"] = pair_ids[1]
                result["fixture"] = fixture
                totals[result["outcome"]] += 1
                pair.append(result)
                games += 1
                print("AI_LADDER " + JSON.stringify(result))
            assert(pair[0]["initial_sha256"] == pair[1]["initial_sha256"])
            if pair[0]["outcome"] == "censored" or pair[1]["outcome"] == "censored":
                pairs["censored"] += 1
            elif pair[0]["outcome"] == pair[1]["outcome"]:
                pairs["sweep_adapted" if pair[0]["outcome"] == "adapted_win" else "sweep_baseline"] += 1
            else:
                pairs["split"] += 1
    assert(games == 8)
    print("AI_LADDER_TOTAL " + JSON.stringify({"pair":comparison,"fixture":fixture,"games":totals,"pairs":pairs}))
    print("PASS candidate ladder: 8 paired legal matches, identical initial resources, save parity")
    quit(0)
