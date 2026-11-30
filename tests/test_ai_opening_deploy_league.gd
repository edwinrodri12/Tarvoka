extends "res://tests/test_core_ai_relay_urgency_league.gd"

# Fixed official three-order budget. Only the starting AI policy changes;
# the responder always retains the existing production policy.
func _run() -> void:
    var fixture: String = OS.get_environment("TARVOKA_DEPLOY_SIZE")
    var sizes: Dictionary = {"compact":Vector2i(10,8),"medium":Vector2i(24,18),"large":Vector2i(40,30)}
    assert(sizes.has(fixture))
    var dims: Vector2i = sizes[fixture]
    var totals: Dictionary = {}
    var transitions := {"starter_to_responder":0,"responder_to_starter":0,"same":0,"censored":0}
    var deployments := 0
    var matches := 0
    for template in range(4):
        var seed: int = 74300+template
        assert(Scenarios.seeded_template(seed) == template)
        for fog in [false,true]:
            for first in [0,1]:
                var pair: Array = []
                for enabled in [false,true]:
                    var controls := {"dims":dims,"seed":seed,"weather":"clear","balanced":true,
                        "phase_limit":60,"relay_urgency":false,"opening_deploy_first":enabled}
                    var result: Dictionary = _play(0,fog,first,first,controls)
                    assert(result["urgent_relays"] == [0,0])
                    assert(not result["opening_trace"].is_empty())
                    assert(result["opening_trace"][0]["orders"] <= 3)
                    assert(result["opening_deployments"] <= 3)
                    if not enabled:
                        assert(result["opening_deployments"] == 0)
                    var count: int = result["opening_deployments"]
                    deployments += count
                    var outcome: String = "censored" if result["winner"] == -1 else (
                        "starter" if result["winner"] == first else "responder")
                    var label: String = "deploy" if enabled else "baseline"
                    if not totals.has(label):
                        totals[label] = {"starter":0,"responder":0,"censored":0}
                    totals[label][outcome] += 1
                    result["policy"] = label
                    result["fixture"] = fixture
                    result["template"] = template
                    result["initiative_outcome"] = outcome
                    pair.append(result)
                    matches += 1
                    print("AI_OPENING_DEPLOY " + JSON.stringify(result))
                assert(pair[0]["initial_sha256"] == pair[1]["initial_sha256"])
                var before: String = pair[0]["initiative_outcome"]
                var after: String = pair[1]["initiative_outcome"]
                var transition: String = "censored" if "censored" in [before,after] else ("same" if before == after else before+"_to_"+after)
                transitions[transition] += 1
    assert(matches == 32)
    print("AI_OPENING_DEPLOY_TOTAL " + JSON.stringify({"fixture":fixture,"games":totals,"transitions":transitions,"deployments":deployments}))
    print("PASS opening deployment candidate: 32 matched games with authoritative replay and save parity")
    quit(0)
