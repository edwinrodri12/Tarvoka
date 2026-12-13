extends SceneTree

const Authority = preload("res://scripts/online/MatchAuthorityV1.gd")
const Maps = preload("res://scripts/online/CommunityMapV1.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Session = preload("res://scripts/core/BattleSession.gd")

func order(revision: int, kind: String, args: Dictionary = {}) -> String:
    return JSON.stringify({"version": 1, "revision": revision, "kind": kind, "args": args})

func _initialize() -> void:
    var map := Maps.blank(Vector2i(10, 8))
    assert(Maps.validate(map))
    var edited := Maps.paint(map, Vector2i(2, 2), "forest")
    assert(not edited.is_empty() and map["terrain"][2][2] == "plain")
    assert(edited["terrain"][2][2] == "forest")
    assert(Maps.paint(map, Vector2i.ZERO, "water").is_empty())
    assert(Maps.paint(map, Vector2i(-1, 0), "road").is_empty())
    assert(Maps.paint(map, Vector2i(2, 2), "unknown").is_empty())
    assert(Maps.blank(Vector2i(1000, 1000)).is_empty())
    assert(Maps.decode(Maps.encode(edited)) == edited)
    assert(Maps.decode("[]").is_empty())
    assert(Maps.decode(" ".repeat(Maps.MAX_BYTES+1)).is_empty())
    for size in [Vector2i(24,18), Vector2i(40,30)]:
        assert(Maps.decode(Maps.encode(Maps.blank(size))) == Maps.blank(size))
    var bad := map.duplicate(true)
    bad["units"][0]["attack"] = 999
    assert(not Maps.validate(bad))
    bad = map.duplicate(true)
    bad["units"][0]["x"] = 0.5
    assert(not Maps.validate(bad))
    bad = map.duplicate(true)
    bad["units"][0]["x"] = 4294967296
    assert(not Maps.validate(bad))
    bad = map.duplicate(true)
    bad["units"][1]["x"] = 0
    bad["units"][1]["y"] = 0
    assert(not Maps.validate(bad))
    bad = map.duplicate(true)
    bad["units"][1]["seat"] = 0
    assert(not Maps.validate(bad))
    bad = map.duplicate(true)
    bad["player_count"] = 8
    assert(not Maps.validate(bad))
    var state := Maps.start_battle(edited)
    assert(not state.is_empty())
    var initial := Codec.encode(state)
    var host := Authority.new()
    assert(not host.restore("{}"))
    assert(host.restore(initial))
    assert(not host.restore(initial))
    assert(host.view_for(0)["units"].size() == 1)
    assert(host.view_for(1)["units"].size() == 1)
    assert(host.view_for(0)["units"][0]["id"] == "map_0")
    assert(host.view_for(1)["units"][0]["id"] == "map_1")
    assert(host.view_for(2).is_empty())
    var checkpoint := host.checkpoint()
    var cases: Array = [
        [1, order(0, "end_turn")],
        [0, order(1, "end_turn")],
        [0, order(0, "attack", {"attacker":"map_0","defender":"map_1"})],
        [0, order(0, "move", {"unit":"map_1","x":8,"y":7})],
        [0, order(0, "move", {"unit":"map_0","x":4294967296,"y":0})],
        [0, order(0, "move", {"unit":"map_0","x":0.5,"y":0})],
        [0, order(0, "end_turn", {"seat":1})],
        [0, '{"version":1,"revision":0,"kind":"end_turn","args":{},"seat":0}'],
        [0, " ".repeat(Authority.MAX_ORDER_BYTES+1)],
        [0, order(0, "purchase", {"role":"line","x":1,"y":0})],
        [0, order(0, "purchase", {"role":"line","x":-1,"y":0})],
        [0, order(0, "resupply", {"unit":"map_1"})],
        [0, order(0, "deploy_camp", {"unit":"map_0","kind":"medico","profile":{"cost":0}})],
        [0, order(0, "attack_camp", {"attacker":"map_0","x":9,"y":7})],
        [0, "[]"],
        [0, "{malformed"]
    ]
    for item in cases:
        var rejected: Dictionary = host.submit(item[0], item[1])
        assert(not rejected["ok"] and not rejected.has("state"))
        assert(host.checkpoint() == checkpoint)
    var move := order(0, "move", {"unit":"map_0","x":1,"y":0})
    var expected: Dictionary = Session.move(state,"map_0",Vector2i(1,0))
    assert(expected["valid"])
    assert(host.submit(0,move)["ok"])
    assert(host.checkpoint()["snapshot"] == Codec.encode(expected["state"]))
    assert(not host.submit(0,move)["ok"])
    assert(host.submit(0,order(1,"end_turn"))["ok"])
    var saved := host.checkpoint()
    var resumed := Authority.new()
    assert(resumed.restore(saved["snapshot"],saved["revision"]))
    assert(resumed.checkpoint() == saved)
    assert(resumed.view_for(1) == host.view_for(1))
    assert(resumed.submit(1,order(2,"end_turn"))["ok"])
    assert(not resumed.submit(1,order(3,"end_turn"))["ok"])
    # Return values cannot mutate host state.
    var view := resumed.view_for(0)
    view["units"][0]["hp"] = -999
    assert(resumed.view_for(0)["units"][0]["hp"] > 0)
    print("PASS online workshop: map edits, JSON, authority, fog, revision, resume")
    quit(0)
