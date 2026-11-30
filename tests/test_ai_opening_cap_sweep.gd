extends "res://tests/test_core_ai_relay_urgency_league.gd"

const Opening = preload("res://scripts/core/OpeningBalance.gd")

# Lab-only: the workflow varies exactly two opening constants in its
# disposable checkout. Production rules and saved games remain unchanged.
func _run() -> void:
    var label: String = OS.get_environment("TARVOKA_SWEEP_CAP")
    var fixture: String = OS.get_environment("TARVOKA_SWEEP_SIZE")
    var sizes: Dictionary = {"compact":Vector2i(10,8),"medium":Vector2i(24,18),"large":Vector2i(40,30)}
    assert(label in ["3","4","5","6","unlimited"])
    assert(sizes.has(fixture))
    var cap: int = 3 if label == "unlimited" else int(label)
    assert(Opening.MAX_FIRST_ORDERS == cap and Opening.MAX_VALID_LIMIT == cap)
    var dims: Vector2i = sizes[fixture]
    var totals := {"starter":0,"responder":0,"censored":0}
    var games := 0
    for template in range(4):
        var seed: int = 74220+template
        assert(Scenarios.seeded_template(seed) == template)
        var terrain: Array = Scenarios.seeded_terrain(seed,dims)
        assert(Rules.valid_terrain(terrain))
        var hash: String = JSON.stringify(terrain).sha256_text()
        var controls := {"dims":dims,"seed":seed,"weather":"clear","balanced":label != "unlimited",
            "phase_limit":60,"relay_urgency":false}
        for fog in [false,true]:
            for first in [0,1]:
                # The normal roster has six active units per faction.
                var deployment: Dictionary = Opening.create(_army(),first)
                assert(deployment["limit"] == cap)
                var result: Dictionary = _play(0,fog,first,0,controls)
                assert(result["urgent_relays"] == [0,0])
                assert(not result["opening_trace"].is_empty())
                assert(result["opening_trace"][0]["side"] == first)
                if label != "unlimited":
                    assert(result["opening_trace"][0]["orders"] <= cap)
                var winner: int = result["winner"]
                assert(winner in [-1,0,1])
                var outcome: String = "censored" if winner == -1 else ("starter" if winner == first else "responder")
                totals[outcome] += 1
                result["cap"] = label
                result["fixture"] = fixture
                result["template"] = template
                result["terrain_sha256"] = hash
                result["initiative_outcome"] = outcome
                print("AI_OPENING_SWEEP " + JSON.stringify(result))
                games += 1
    assert(games == 16)
    print("AI_OPENING_SWEEP_TOTAL " + JSON.stringify({"cap":label,"fixture":fixture,"games":totals}))
    print("PASS opening cap sweep: 16 legal baseline games with save parity")
    quit(0)
