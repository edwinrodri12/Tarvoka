extends "res://tests/test_core_ai_relay_urgency_league.gd"

# Both sides use the stable AI. Match the map seeds and weather of the
# existing holdout, changing ONLY the existing initial deployment cap.
func _run() -> void:
    var fixture: String = OS.get_environment("TARVOKA_MODERN_OPENING_FIXTURE")
    var controls: Dictionary = {"relay_urgency":false,"phase_limit":60}
    match fixture:
        "compact":
            controls.merge({"dims":Vector2i(10,8),"seed":48271,"weather":"clear"})
        "medium":
            controls.merge({"dims":Vector2i(24,18),"seed":91357,"weather":"rain"})
        "large":
            controls.merge({"dims":Vector2i(40,30),"seed":71839,"weather":"snow"})
        _:
            assert(false,"Unknown fixture")
    var totals: Dictionary = {}
    var games := 0
    for balanced in [false,true]:
        controls["balanced"] = balanced
        var label := "limited" if balanced else "unlimited"
        var outcomes := {"first_win":0,"second_win":0,"censored":0}
        for fog in [false,true]:
            for first in [0,1]:
                var result: Dictionary = _play(0,fog,first,0,controls)
                var winner: int = result["winner"]
                var outcome := "censored" if winner == -1 else ("first_win" if winner == first else "second_win")
                outcomes[outcome] += 1
                assert(result["urgent_relays"] == [0,0])
                assert(not result["opening_trace"].is_empty())
                if balanced:
                    assert(result["opening_trace"][0]["orders"] <= 3)
                result["fixture"] = fixture
                result["opening"] = label
                result["initiative_outcome"] = outcome
                print("MODERN_OPENING " + JSON.stringify(result))
                games += 1
        totals[label] = outcomes
    assert(games == 8)
    print("MODERN_OPENING_TOTAL " + JSON.stringify({"fixture":fixture,"games":totals}))
    print("PASS modern opening isolation: 8 baseline-only battles; no policy or rule changes")
    quit(0)
