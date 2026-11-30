extends "res://tests/test_core_ai_relay_urgency_league.gd"

# Production generator and normal AI; no experimental map substitution.
# Two independent seeds per template/size, mirrored initiative and fog.
func _run() -> void:
    var template: int = int(OS.get_environment("TARVOKA_SEED_TEMPLATE"))
    assert(template in [0,1,2,3])
    var size_name: String = OS.get_environment("TARVOKA_SEED_SIZE")
    var sizes := {"compact":Vector2i(10,8),"medium":Vector2i(24,18),"large":Vector2i(40,30)}
    assert(sizes.has(size_name))
    var dims: Vector2i = sizes[size_name]
    var totals := {"first_win":0,"second_win":0,"censored":0}
    var pair_totals := {"starter":0,"responder":0,"fixed_faction":0,"censored":0}
    var fingerprints: Dictionary = {}
    var games := 0
    for seed_base in [74220,38564]:
        var seed: int = seed_base+template
        assert(Scenarios.seeded_template(seed) == template)
        var terrain: Array = Scenarios.seeded_terrain(seed,dims)
        assert(Rules.valid_terrain(terrain))
        assert(terrain == Scenarios.seeded_terrain(seed,dims))
        for y in range(dims.y):
            for x in range(dims.x):
                assert(terrain[y][x] == terrain[y][dims.x-1-x])
        var fingerprint: String = JSON.stringify(terrain).sha256_text()
        fingerprints[fingerprint] = true
        var controls := {"dims":dims,"seed":seed,"weather":"clear","balanced":true,
            "phase_limit":60,"relay_urgency":false}
        for fog in [false,true]:
            var pair: Array = []
            for first in [0,1]:
                var result: Dictionary = _play(0,fog,first,0,controls)
                assert(result["urgent_relays"] == [0,0])
                assert(result["opening_trace"][0]["orders"] <= 3)
                result["template"] = template
                result["size_name"] = size_name
                result["terrain_sha256"] = fingerprint
                var winner: int = result["winner"]
                var outcome: String = "censored" if winner == -1 else ("first_win" if winner == first else "second_win")
                result["initiative_outcome"] = outcome
                totals[outcome] += 1
                pair.append(result)
                games += 1
                print("AI_SEED_CORPUS " + JSON.stringify(result))
            var first_winner: int = pair[0]["winner"]
            var second_winner: int = pair[1]["winner"]
            if first_winner == -1 or second_winner == -1:
                pair_totals["censored"] += 1
            elif first_winner == second_winner:
                pair_totals["fixed_faction"] += 1
            elif first_winner == 0:
                pair_totals["starter"] += 1
            else:
                pair_totals["responder"] += 1
    assert(games == 8 and fingerprints.size() == 2)
    print("AI_SEED_CORPUS_TOTAL " + JSON.stringify({"template":template,"size":size_name,
        "games":totals,"initiative_pairs":pair_totals,"distinct_maps":fingerprints.size()}))
    print("PASS seeded map corpus: eight normal-vs-normal battles, symmetric deterministic maps, legal replay and save parity")
    quit(0)
