extends SceneTree

const Authority = preload("res://scripts/online/MatchAuthorityV1.gd")
const Maps = preload("res://scripts/community/CommunityMapV1.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Vision = preload("res://scripts/core/Visibility.gd")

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
    _check_paid_orders()
    print("PASS online workshop: map edits, JSON, authority, fog, revision, resume")
    quit(0)

func _parity(state: Dictionary, kind: String, args: Dictionary, expected: Dictionary) -> void:
    assert(expected["valid"])
    var host := Authority.new()
    assert(host.restore(Codec.encode(state)))
    assert(host.submit(state["faction"],order(0,kind,args))["ok"])
    assert(host.checkpoint()["revision"]==1)
    assert(host.checkpoint()["snapshot"]==Codec.encode(expected["state"]))

func _check_paid_orders() -> void:
    var terrain: Array = Maps.blank(Vector2i(10,8))["terrain"]
    for side in [0,1]:
        for fog in [false,true]:
            var x: int = 0 if side==0 else 9
            var factory := Vector2i(x,3)
            var state: Dictionary = Session.start([
                Roles.make_unit("tank",side,Vector2i(x,1),"tank"),
                Roles.make_unit("enemy",1-side,Vector2i(5,5),"line"),
                Roles.make_unit("air",side,Vector2i(4,2),"fighter")
            ],terrain,side,fog,true,true,true)
            state["units"][0]["ammo"]-=1
            state["units"][0]["fuel"]-=2
            _parity(state,"purchase",{"role":"line","x":factory.x,"y":factory.y},
                Session.purchase(state,factory,"line"))
            _parity(state,"resupply",{"unit":"tank"},Session.resupply(state,"tank"))
    var camp_state: Dictionary = Session.start([
        Roles.make_unit("eng",0,Vector2i(3,2),"engineer"),
        Roles.make_unit("foe",1,Vector2i(4,2),"tank"),
        Roles.make_unit("guard",0,Vector2i(1,6),"line")
    ],terrain,0,true,false,true,true)
    # Explicit scenario fixture only, not an approved global price.
    var config: Dictionary = Session.configure_camps(camp_state,{"construction":{
        "defensivo":{"cost":80,"hp":5},"reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":5},"medico":{"cost":60,"hp":5}},
        "medical":{"medical_hp":2,"medical_cost":40}})
    assert(config["valid"])
    camp_state = config["state"]
    _parity(camp_state,"deploy_camp",{"unit":"eng","kind":"defensivo"},
        Session.deploy_camp(camp_state,"eng","defensivo"))
    var attack_state: Dictionary = Session.start([
        Roles.make_unit("guard",0,Vector2i(3,2),"line"),
        Roles.make_unit("foe",1,Vector2i(4,2),"engineer"),
        Roles.make_unit("other",1,Vector2i(8,7),"line")
    ],terrain,0,true,false,true,true)
    attack_state["camps"]=[{"kind":"defensivo","pos":Vector2i(4,2),"owner":1,"hp":7,"max_hp":7,"vision":0}]
    attack_state=Vision.update_exploration(attack_state)
    _parity(attack_state,"attack_camp",{"attacker":"guard","x":4,"y":2},
        Session.attack_camp(attack_state,"guard",Vector2i(4,2)))
