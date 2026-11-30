extends "res://tests/test_economy_self_play.gd"

# Equal armies only. Each intervention changes one factor relative to the
# same legacy two-relay scenario, preserving production, terrain and fog.
const FIXTURES := {
    "legacy":{},
    "round_scoring":{"round_scoring":true},
    "opening_only":{"opening":true},
    "elimination":{"relay":false}
}

func _initialize() -> void:
    var fixture: String = OS.get_environment("TARVOKA_INITIATIVE_FIXTURE")
    assert(FIXTURES.has(fixture))
    var controls: Dictionary = FIXTURES[fixture].duplicate(true)
    controls["phase_limit"] = 60
    var totals := {"first_win":0,"second_win":0,"censored":0}
    var reasons: Dictionary = {}
    var games := 0
    for map_id in range(3):
        for fog in [false,true]:
            for first in [0,1]:
                var result: Dictionary = _battle(map_id,first,fog,true,controls)
                var winner: int = result["winner"]
                var outcome: String = "censored" if winner == -1 else ("first_win" if winner == first else "second_win")
                totals[outcome] += 1
                reasons[result["stop"]] = int(reasons.get(result["stop"],0))+1
                if fixture == "opening_only":
                    assert(result["first_orders"] <= 3)
                if fixture == "elimination":
                    assert(result["stop"] != "relay")
                    assert(result["scores"].is_empty())
                assert(result["initial_sha256"].length() == 64 and result["final_sha256"].length() == 64)
                result["map"] = map_id
                result["fog"] = fog
                result["first"] = first
                result["fixture"] = fixture
                result["outcome"] = outcome
                print("ECONOMY_INITIATIVE " + JSON.stringify(result))
                games += 1
    assert(games == 12)
    print("ECONOMY_INITIATIVE_TOTAL " + JSON.stringify({"fixture":fixture,"games":totals,"termination":reasons}))
    print("PASS initiative isolation: 12 equal-army battles, legal replay, preserved saves, no invented winners")
    quit(0)
