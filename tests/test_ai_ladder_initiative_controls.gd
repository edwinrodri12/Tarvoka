extends "res://tests/test_core_ai_relay_urgency_league.gd"

const Profiles = preload("res://scripts/core/AIDifficultyCandidates.gd")

# This experiment deliberately reuses #819's exact three map seeds.
# It fills missing matchups and isolates the existing opening constraint.
# No experimental rule changes or commercial difficulty activation.
func _run() -> void:
    var comparison: String = OS.get_environment("TARVOKA_CONTROL_PAIR")
    var fixture: String = OS.get_environment("TARVOKA_CONTROL_FIXTURE")
    var profiles: Dictionary = {
        "cautious_direct":["cautious","direct"],
        "cautious_relay":["cautious","direct_relay"],
        "normal_relay":["normal","direct_relay"]}
    var fixtures: Dictionary = {
        "compact":{"dims":Vector2i(10,8),"seed":17009},
        "medium":{"dims":Vector2i(24,18),"seed":17010},
        "large":{"dims":Vector2i(40,30),"seed":17011}}
    assert(fixtures.has(fixture))
    assert(comparison == "self_play" or profiles.has(comparison))
    var controls: Dictionary = fixtures[fixture].duplicate(true)
    controls.merge({"weather":"clear","balanced":true,"phase_limit":60})
    var count := 0
    if comparison == "self_play":
        for profile in ["normal","direct"]:
            assert(Profiles.known(profile))
            controls["policy_options"] = [Profiles.options(profile),Profiles.options(profile)]
            for balanced in [false,true]:
                controls["balanced"] = balanced
                for fog in [false,true]:
                    for first in [0,1]:
                        # Same policy on both sides; no duplicate policy swap.
                        var result: Dictionary = _play(0,fog,first,0,controls)
                        _record(result,fixture,comparison,profile,profile,balanced)
                        count += 1
        assert(count == 16)
    else:
        var pair_ids: Array = profiles[comparison]
        assert(Profiles.known(pair_ids[0]) and Profiles.known(pair_ids[1]))
        controls["policy_options"] = [Profiles.options(pair_ids[0]),Profiles.options(pair_ids[1])]
        for fog in [false,true]:
            for first in [0,1]:
                var hashes: Array = []
                for adapted in [0,1]:
                    var result: Dictionary = _play(0,fog,first,adapted,controls)
                    _record(result,fixture,comparison,pair_ids[0],pair_ids[1],true)
                    hashes.append(result["initial_sha256"])
                    count += 1
                assert(hashes[0] == hashes[1],"Policy swap altered initial state")
        assert(count == 8)
    print("PASS initiative controls: %d legal games with save parity" % count)
    quit(0)

func _record(result: Dictionary, fixture: String, comparison: String, lower: String, upper: String, balanced: bool) -> void:
    assert(result["winner"] in [-1,0,1])
    assert(not result["opening_trace"].is_empty())
    if balanced:
        assert(result["opening_trace"][0]["orders"] <= 3)
    assert(result["opening_trace"][0]["side"] == result["first"])
    assert((result["winner"] == -1) == (result["outcome"] == "censored"))
    result["fixture"] = fixture
    result["comparison"] = comparison
    result["lower_candidate"] = lower
    result["upper_candidate"] = upper
    result["balanced"] = balanced
    result["initiative_outcome"] = "censored" if result["winner"] == -1 else ("starter" if result["winner"] == result["first"] else "responder")
    print("AI_INITIATIVE_CONTROL " + JSON.stringify(result))
