extends "res://tests/test_core_ai_relay_urgency_league.gd"

# Separate research corpus, NOT the reserved initiative holdout.
const SIZES := {"compact":Vector2i(10,8),"medium":Vector2i(24,18),"large":Vector2i(40,30)}
const SEEDS := [28120,28121,28122,28123]
const WEATHER := ["clear","rain","snow","clear"]
const ARMS := ["baseline","starter","responder","both"]

func _run() -> void:
    var fixture: String = OS.get_environment("TARVOKA_ADAPTIVE_SIZE")
    assert(SIZES.has(fixture))
    var dims: Vector2i = SIZES[fixture]
    var source: String = OS.get_environment("TARVOKA_QA_SOURCE")
    assert(source.length() == 40)
    var totals: Dictionary = {}
    for arm in ARMS:
        totals[arm] = {"first":0,"second":0,"censored":0,"counter_orders":0,"changed_games":0}
    var games := 0
    var templates: Array = [0,1,2,3]
    var shard: String = OS.get_environment("TARVOKA_ADAPTIVE_TEMPLATE")
    if not shard.is_empty():
        assert(shard.is_valid_int() and int(shard) in templates)
        templates = [int(shard)]
    for template in templates:
        var seed: int = SEEDS[template]
        var terrain: Array = Scenarios.seeded_terrain(seed,dims)
        var digest: String = JSON.stringify(terrain).sha256_text()
        assert(Rules.valid_terrain(terrain) and Scenarios.seeded_template(seed)==template)
        for fog in [false,true]:
            for first in [0,1]:
                var baseline: Dictionary = {}
                for arm in ARMS:
                    var sides: Array = []
                    match arm:
                        "starter":
                            sides = [first]
                        "responder":
                            sides = [1-first]
                        "both":
                            sides = [0,1]
                    var controls := {"dims":dims,"seed":seed,"weather":WEATHER[template],
                        "balanced":true,"phase_limit":60,"relay_urgency":false,
                        "experimental_policy":"adaptive_production","policy_sides":sides}
                    var result: Dictionary = _play(template,fog,first,-1,controls)
                    assert(result["urgent_relays"] == [0,0])
                    assert(not result["opening_trace"].is_empty())
                    assert(result["opening_trace"][0]["side"]==first and result["opening_trace"][0]["orders"]<=3)
                    for side in [0,1]:
                        if not side in sides:
                            assert(result["counter_purchases"][side]==0)
                        var count := 0
                        for role in result["purchased_roles"][side]:
                            count += int(result["purchased_roles"][side][role])
                        assert(count==result["purchases"][side])
                        assert(result["counter_purchases"][side]<=count)
                    if arm=="baseline":
                        baseline = result
                    else:
                        assert(result["initial_sha256"]==baseline["initial_sha256"])
                        # The experimental branch changes only the selected
                        # purchase. If none were emitted, every state should
                        # be identical to its baseline control.
                        if result["counter_purchases"]==[0,0]:
                            assert(result["final_sha256"]==baseline["final_sha256"])
                    var winner: int = result["winner"]
                    var outcome: String = "censored" if winner==-1 else ("first" if winner==first else "second")
                    totals[arm][outcome]+=1
                    totals[arm]["counter_orders"]+=int(result["counter_purchases"][0])+int(result["counter_purchases"][1])
                    var changed: bool = result["final_sha256"]!=baseline["final_sha256"]
                    if changed:
                        totals[arm]["changed_games"]+=1
                    result["fixture"]=fixture
                    result["template"]=template
                    result["source"]=source
                    result["terrain_sha256"]=digest
                    result["arm"]=arm
                    result["initiative_outcome"]=outcome
                    result["changed_from_baseline"]=changed
                    print("AI_ADAPTIVE_GAME "+JSON.stringify(result))
                    games+=1
    assert(games==16*templates.size())
    for arm in ARMS:
        assert(totals[arm]["first"]+totals[arm]["second"]+totals[arm]["censored"]==4*templates.size())
    print("AI_ADAPTIVE_TOTAL "+JSON.stringify({"source":source,"fixture":fixture,"templates":templates,"games":games,"arms":totals}))
    print("PASS adaptive crossplay: paired modern games, legal replay, per-order save parity and activation telemetry")
    quit(0)
