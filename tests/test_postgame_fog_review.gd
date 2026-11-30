extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Review = preload("res://scripts/ui/BattleReviewVisibility.gd")
const Mini = preload("res://scripts/ui/BattleMinimap.gd")
const Sites = preload("res://scripts/ui/SiteOverlayData.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Results = preload("res://scripts/ui/ResultsData.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

func _unit(id: String,side: int,pos: Vector2i,hp: int,attack: int) -> Dictionary:
    return {"id":id,"faction":side,"pos":pos,"hp":hp,"attack":attack,
        "defense":0,"cover":0,"move_points":3,"vision":1,"acted":false}

func _assert_review(state: Dictionary, winner: int) -> void:
    assert(state["winner"] == winner and Review.finished(state))
    assert(Visibility.enabled(state) and not Review.fog_active(state))
    var snapshot: Dictionary = state.duplicate(true)
    var encoded: String = Codec.encode(state)
    assert(not encoded.is_empty())
    var observed_before: Dictionary = Visibility.observed_state(state,0)
    for viewer in [0,1]:
        var data: Dictionary = Mini.safe_snapshot(state,viewer,true)
        for tile in data["tiles"]:
            assert(tile["visible"] and tile["explored"] and tile["kind"] != "unknown")
        var living := 0
        for unit in state["units"]:
            if int(unit["hp"]) > 0:
                living += 1
        assert(data["units"].size() == living)
        assert(data["alerts"].is_empty())
        if state.has("economy"):
            var sites: Array = Sites.snapshots(state,viewer)
            assert(sites.size() == state["economy"]["sites"].size())
            for item in sites:
                assert(item["owner_known"] and not item["capture_pending"])
                assert(item["status"] in ["city","wait"])
        if state.has("control"):
            assert(data["nodes"].size() == state["control"]["nodes"].size())
    assert(Results.report(state)["valid"])
    assert(not AI.step(state)["valid"])
    assert(Hints.for_unit(state,"A")["moves"].is_empty())
    assert(not Session.end_turn(state)["valid"])
    assert(Visibility.observed_state(state,0) == observed_before)
    assert(state == snapshot and Codec.encode(state) == encoded)
    assert(Codec.decode(encoded) == state)

func _initialize() -> void:
    var terrain: Array = Scenarios.terrain(0)
    # Elimination of the last player unit. A distant survivor was never seen.
    var units: Array = [_unit("A",0,Vector2i(1,2),1,1),
        _unit("X",1,Vector2i(2,2),10,8),_unit("Y",1,Vector2i(8,6),10,3)]
    var active: Dictionary = Session.start(units,terrain,1,true,false,true)
    assert(Review.fog_active(active))
    assert(not Visibility.is_unit_visible(active,0,"Y"))
    var mini: Dictionary = Mini.safe_snapshot(active,0,true)
    assert(mini["units"].size() == 2)
    assert(mini["tiles"].any(func(tile): return tile["kind"] == "unknown"))
    assert(Sites.snapshots(active,0).size() < active["economy"]["sites"].size())
    var kill: Dictionary = Session.attack(active,"X","A")
    assert(kill.get("valid",false))
    _assert_review(kill["state"],1)
    # Relay victory for either side with both armies still alive. Use a
    # legal pre-score state, then the real turn transition decides winner.
    for side in [0,1]:
        var relay_units: Array = [_unit("A",0,Vector2i(1,2),10,3),
            _unit("X",1,Vector2i(8,6),10,3)]
        var relay: Dictionary = Session.start(relay_units,terrain,side,true,true,true)
        relay["control"]["scores"][side] = relay["control"]["target"]-1
        relay["control"]["nodes"][0]["owner"] = side
        assert(Review.fog_active(relay))
        var ended: Dictionary = Session.end_turn(relay)
        assert(ended.get("valid",false))
        _assert_review(ended["state"],side)
        assert(Results.report(ended["state"])["relay_victory"])
    # Reopening an earlier active save never retains terminal visibility.
    assert(Review.fog_active(active))
    assert(Mini.safe_snapshot(active,0,true) == mini)
    assert(not Review.finished({"winner":2}))
    print("PASS postgame fog review: elimination, both relay winners, active privacy, immutable saves and no postgame orders")
    quit(0)
