extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Influence = preload("res://scripts/core/AIInfluence.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

func _unit(id: String, side: int, pos: Vector2i, hp: int, power: int) -> Dictionary:
    return {"id":id,"faction":side,"pos":pos,"hp":hp,"attack":power,
        "defense":0,"cover":0,"move_points":3,"acted":false}

func _initialize() -> void:
    for side in [0,1]:
        for fog in [false,true]:
            var tile := Vector2i(3,3) if side == 0 else Vector2i(6,3)
            var army := [_unit("a",side,tile,10,5),
                _unit("x",1-side,tile+Vector2i.UP,8,1000),
                _unit("y",1-side,tile+Vector2i.DOWN,3,4)]
            # Valid legacy attack values can exceed any fixed score bonus.
            # The threatening but nonlethal target must not mask a real kill.
            var state := Session.start(army,Scenarios.terrain(0),side,fog)
            var before := state.duplicate(true)
            var chosen := AI.step(state)
            assert(chosen.get("defender_id") == "y")
            assert(chosen["state"] == Session.attack(state,"a","y")["state"])
            assert(state == before)

            army.pop_back()
            army[0]["hp"] = 4
            army[1]["attack"] = 5
            state = Session.start(army,Scenarios.terrain(0),1-side,fog,false,true,true)
            var rules := {"construction":{"defensivo":{"cost":80,"hp":7},
                "reconocimiento":{"cost":70,"hp":5,"vision":2},
                "suministros":{"cost":90,"hp":6},"medico":{"cost":60,"hp":5}},
                "medical":{"medical_hp":2,"medical_cost":40}}
            state = Session.configure_camps(state,rules)["state"]
            for protected in [false,true]:
                if protected:
                    state["camps"] = [{"kind":"defensivo","owner":side,"pos":tile,"hp":7,"max_hp":7,"vision":0}]
                before = state.duplicate(true)
                var strike := Session.attack(state,"x","a")
                assert(strike["valid"] and (strike["state"]["units"][0]["hp"] > 0) == protected)
                var risk := Influence.for_faction(state,"a",tile,side)
                assert(risk["potential_damage"] == strike["damage"])
                assert(risk["single_lethal"] == (not protected))
                assert(risk["combined_lethal"] == (not protected))
                var redacted := Observation.for_faction(state,side)
                assert(Influence.assess(redacted,redacted["units"][0],tile) == risk)
                assert(state == before)
    print("PASS public AI exchanges: 4 lethal priorities and 8 cover forecasts match Session")
    quit(0)
