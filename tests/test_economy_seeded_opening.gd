extends "res://tests/test_economy_self_play.gd"

# Actual 10x8 experimental roster preset, with the same three-order cap
# TouchBoard sets. Reverse the opener on the identical terrain for each pair.
func _initialize() -> void:
    var capped := OS.get_environment("TARVOKA_SEEDED_FIXTURE") != "legacy"
    var totals := {"first":0,"second":0,"unfinished":0,"relay":0,"elimination":0,"actions":0}
    var patterns := {}
    var hashes := {}
    var count := 0
    for seed_value in range(426008,426024):
        var map_id := Scenarios.seeded_template(seed_value)
        var digest := JSON.stringify(Scenarios.seeded_terrain(seed_value)).sha256_text()
        assert(not hashes.has(digest))
        hashes[digest] = true
        for fog in [false,true]:
            var pair := ""
            for first in [0,1]:
                var result := _battle(map_id,first,fog,true,{"opening":capped,"phase_limit":60,"seed":seed_value})
                assert((not capped or result.first_orders<=3) and result.scores.size()==2)
                assert(result.replayed>=result.purchases and result.final_sha256.length()==64)
                var outcome := "unfinished" if result.winner==-1 else ("first" if result.winner==first else "second")
                totals[outcome]+=1
                if outcome!="unfinished":
                    totals[result.stop]+=1
                totals.actions+=result.replayed
                count+=1
                pair+=str(result.winner)
                result.merge({"capped":capped,"seed":seed_value,"map":map_id,"fog":fog,"opener":first,"outcome":outcome})
                print("SEEDED_OPENING "+JSON.stringify(result))
            patterns[pair]=int(patterns.get(pair,0))+1
    assert(count==64 and totals.first+totals.second+totals.unfinished==count)
    print("SEEDED_TOTAL "+JSON.stringify({"capped":capped,"results":totals,"paired_winners":patterns}))
    print("PASS seeded economy: 16 terrains, 4 templates, both openers and visibility modes, legal replay and final saves")
    quit(0)
