extends "res://tests/test_core_ai_relay_urgency_league.gd"

const Opening = preload("res://scripts/core/OpeningBalance.gd")

# Exact terrain digests from 36-map certificate run 46600609296, job
# 142480595879, commit 83ca5c30941f5c8e40c4c47259492211fdaf3b88.
# Independent quartet (96000..96003); do not pool with earlier cap sweeps.
const CERTIFIED_TERRAIN := {
    "10x8/96000": "402f9ab9773ac9dca27d0dc03ebba03e865af69f5860987e96668e3f7834692b",
    "10x8/96001": "4d633a003ded2840415ccb8d9eab4cff7ae1a13132326e684a0a406d654c4896",
    "10x8/96002": "96cff1477fab211554a90b3e0b65da981c1487276315977faddf8be9df20835c",
    "10x8/96003": "db1a8f5c358580ed8bda6cded47c69f58f540e77089cf11c672400eb00801759",
    "24x18/96000": "ba9d02bbba8583fd143cb436078d52a14c8f4e6161aff00c7bfd990fcaecc1bf",
    "24x18/96001": "89012890f54c7425490e97f277f7cee01a18e6cbfcafde7b6312d8c5848d6e11",
    "24x18/96002": "03da4505ca2d4266ca8133e11495997bdd4ee6184bb34ed8df53241e840ee341",
    "24x18/96003": "c1c7a765b7cbb91ffabecc096814533f84a2925d572cde256b159d43ab306c52",
    "40x30/96000": "945b2adeccb9d6722a0ba98a8450022620ffe2b2e669b24ca8afb5f153dbe392",
    "40x30/96001": "5960ab9bf4a9a1e079050ca69a5c3ec7d783340809ab6925ce676758051c7545",
    "40x30/96002": "af1ff46ffe661f09c7fb73042efab4b5110057e3938eaf4c2703d7e8f8930d8f",
    "40x30/96003": "5796d8787f5f800797c570cbd4b37ffa93fd56fb05b62ac39c856460ba924f9d"
}
const SIZES := {"compact":Vector2i(10,8),"medium":Vector2i(24,18),"large":Vector2i(40,30)}
const CLIMATES := ["rain","snow","clear","rain"]

func _run() -> void:
    var fixture: String = OS.get_environment("TARVOKA_CERTIFIED_SIZE")
    assert(SIZES.has(fixture))
    var dims: Vector2i = SIZES[fixture]
    var map_label: String = "%dx%d" % [dims.x,dims.y]
    assert(Opening.MAX_FIRST_ORDERS == 3 and Opening.MAX_VALID_LIMIT == 3)
    var total := {"starter":0,"responder":0,"censored":0}
    var games := 0
    for template in range(4):
        var seed: int = 96000+template
        var terrain: Array = Scenarios.seeded_terrain(seed,dims)
        var terrain_hash: String = JSON.stringify(terrain).sha256_text()
        assert(Scenarios.seeded_template(seed) == template)
        assert(terrain_hash == CERTIFIED_TERRAIN[map_label+"/"+str(seed)])
        var controls := {"dims":dims,"seed":seed,"weather":CLIMATES[template],
            "balanced":true,"phase_limit":60,"relay_urgency":false}
        for fog in [false,true]:
            for first in [0,1]:
                var result: Dictionary = _play(0,fog,first,0,controls)
                assert(result["urgent_relays"] == [0,0])
                assert(not result["opening_trace"].is_empty())
                assert(result["opening_trace"][0]["side"] == first and result["opening_trace"][0]["orders"] <= 3)
                var winner: int = result["winner"]
                assert(winner in [-1,0,1])
                var outcome: String = "censored" if winner == -1 else ("starter" if winner == first else "responder")
                total[outcome] += 1
                result["fixture"] = fixture
                result["template"] = template
                result["terrain_sha256"] = terrain_hash
                result["initiative_outcome"] = outcome
                print("AI_CERTIFIED_MAP " + JSON.stringify(result))
                games += 1
    assert(games == 16)
    print("AI_CERTIFIED_MAP_TOTAL " + JSON.stringify({"fixture":fixture,"games":total}))
    print("PASS certified map league: 16 legal normal-vs-normal games with save parity")
    quit(0)
