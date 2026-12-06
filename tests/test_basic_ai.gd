extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")

func _initialize() -> void:
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    var units := [
        {"id":"ally","faction":0,"hp":10,"pos":Vector2i(1,1),"move_points":3,"attack":10,"defense":0,"cover":0,"acted":false},
        {"id":"enemy","faction":1,"hp":3,"pos":Vector2i(2,1),"move_points":3,"attack":4,"defense":0,"cover":0,"acted":false}
    ]
    var state: Dictionary = Session.start(units, terrain)
    var attacked: Dictionary = AI.step(state)
    assert(attacked["valid"] and attacked["action"] == "attack")
    assert(attacked["state"]["winner"] == 0)
    assert(state["units"][1]["hp"] == 3) # Input is immutable.
    assert(not AI.step(attacked["state"])["valid"]) # Finished game.
    # Adversarial: the first enemy by ID is healthy; prefer the lethal hit.
    var choice_units := [
        {"id":"ally","faction":0,"hp":10,"pos":Vector2i(1,1),"move_points":3,"attack":5,"defense":0,"cover":0,"acted":false},
        {"id":"a_healthy","faction":1,"hp":10,"pos":Vector2i(0,1),"move_points":3,"attack":4,"defense":0,"cover":0,"acted":false},
        {"id":"z_wounded","faction":1,"hp":3,"pos":Vector2i(2,1),"move_points":3,"attack":4,"defense":0,"cover":0,"acted":false}
    ]
    var choice_state: Dictionary = Session.start(choice_units, terrain)
    var choice: Dictionary = AI.step(choice_state)
    assert(choice["valid"] and choice["action"] == "attack")
    assert(choice["state"]["units"][2]["hp"] == 0)
    assert(choice["state"]["units"][1]["hp"] == 10)
    assert(choice_state["units"][2]["hp"] == 3)
    var repeat_choice: Dictionary = AI.step(choice_state)
    assert(repeat_choice["state"] == choice["state"]) # Deterministic on identical input.
    units[1]["pos"] = Vector2i(8, 1)
    state = Session.start(units, terrain)
    var moved: Dictionary = AI.step(state)
    assert(moved["valid"] and moved["action"] == "move")
    assert(moved["destination"] == Vector2i(4,1))
    assert(moved["state"]["units"][0]["moved"] and not moved["state"]["units"][0]["acted"])
    assert(not AI.step(moved["state"])["valid"]) # Movement spent, no attack in range.
    assert(state["units"][0]["pos"] == Vector2i(1,1))
    # Impassable water wall: AI must never propose an illegal shortcut.
    var divided: Array = terrain.duplicate(true)
    for y in range(8):
        divided[y][5] = "water"
    var unreachable: Dictionary = Session.start(units, divided)
    var legal: Dictionary = AI.step(unreachable)
    assert(legal["valid"] and legal["action"] == "move")
    assert(legal["destination"].x < 5)
    assert(unreachable["units"][0]["pos"] == Vector2i(1,1))
    var invalid: Dictionary = AI.step({})
    assert(not invalid["valid"] and invalid["action"] == "none")
    _check_midturn_replay(terrain)
    _check_invalid_board_preflight(terrain)
    _check_observed_roster_preflight(terrain)
    print("PASS basic AI: adjacent attack, win, deterministic move, spent unit, immutability")
    quit(0)

# Reloading in the middle of an AI turn must not reset orders, resources,
# private vision or climate. Compare the entire authoritative result,
# not merely the chosen action name.
func _check_midturn_replay(terrain: Array) -> void:
    var map: Array = terrain.duplicate(true)
    for x in range(10):
        map[3][x] = "road"
    map[2][4] = "forest"
    map[2][5] = "forest"
    var checked := 0
    var actions := 0
    var scenarios := 0
    for side in [0,1]:
        for fog in [false,true]:
            for weather in ["clear","snow"]:
                var army: Array = [
                    Roles.make_unit("A",0,Vector2i(2,3),"tank"),
                    Roles.make_unit("B",0,Vector2i(2,4),"line"),
                    Roles.make_unit("X",1,Vector2i(7,3),"tank"),
                    Roles.make_unit("Y",1,Vector2i(7,4),"line")
                ]
                army = Logistics.equip_army(army)
                var state: Dictionary = Session.start(army,map,side,fog,false,false,false,false,weather,true)
                for phase in range(4):
                    if state["winner"] != -1:
                        break
                    var idle := false
                    for i in range(9):
                        var frozen: Dictionary = state.duplicate(true)
                        var loaded: Dictionary = Codec.decode(Codec.encode(state))
                        assert(loaded == state)
                        var direct: Dictionary = AI.step(state)
                        var replay: Dictionary = AI.step(loaded)
                        assert(direct == replay and state == frozen and loaded == frozen)
                        checked += 1
                        if not direct["valid"]:
                            assert(direct["state"] == frozen)
                            idle = true
                            break
                        assert(direct["state"] != frozen)
                        state = direct["state"]
                        actions += 1
                        if state["winner"] != -1:
                            break
                    assert(idle or state["winner"] != -1)
                    if state["winner"] != -1:
                        assert(not AI.step(Codec.decode(Codec.encode(state)))["valid"])
                        break
                    var before_end: Dictionary = state.duplicate(true)
                    var ended: Dictionary = Session.end_turn(state)
                    var replay_end: Dictionary = Session.end_turn(Codec.decode(Codec.encode(state)))
                    assert(ended["valid"] and ended == replay_end and state == before_end)
                    state = ended["state"]
                    assert(Codec.decode(Codec.encode(state)) == state)
                scenarios += 1
    assert(scenarios == 8 and actions > 0 and checked >= scenarios)
    print("PASS AI midturn replay: %d scenarios, %d decisions, %d committed actions" % [scenarios,checked,actions])

# Both projections must refuse non-playable boards before tactical scoring,
# routing or production. An idle denial owns a detached copy of the input.
func _check_invalid_board_preflight(terrain:Array)->void:
    for side in [0,1]:
        for fog in [false,true]:
            var state:Dictionary=Session.start([
                Roles.make_unit("ally",side,Vector2i(3,2),"line"),
                Roles.make_unit("enemy",1-side,Vector2i(4,2),"line")
            ],terrain,side,fog,false,true,true)
            assert(AI.step(state)["valid"])
            var short_row:Array=terrain.duplicate(true)
            short_row[2].resize(3)
            var scalar_row:Array=terrain.duplicate(true)
            scalar_row[2]=42
            var invalid_tile:Array=terrain.duplicate(true)
            invalid_tile[2][3]="invalid"
            var unsupported:Array=terrain.duplicate(true)
            for row in unsupported:
                row.resize(9)
            var cases:Array=[]
            for board in [null,42,[],short_row,scalar_row,invalid_tile,unsupported]:
                var bad:Dictionary=state.duplicate(true)
                bad["terrain"]=board
                cases.append(bad)
            var missing:Dictionary=state.duplicate(true)
            missing.erase("terrain")
            cases.append(missing)
            for spec in [["faction",str(side)],["faction",float(side)],
                ["winner","-1"],["winner",-1.0],["faction",2]]:
                var bad:Dictionary=state.duplicate(true)
                bad[spec[0]]=spec[1]
                cases.append(bad)
            for bad in cases:
                var before:Dictionary=bad.duplicate(true)
                var denied:Dictionary=AI.step(bad)
                assert(not denied["valid"] and denied["action"]=="none")
                assert(denied["state"]==before and bad==before)
                denied["state"]["units"][0]["hp"]=0
                assert(bad==before)
            assert(AI.step(state)["valid"])
    print("PASS AI board preflight: 52 malformed boards/phases, both factions and fog modes, detached denial")

# Reject invalid tactical inputs before sorting, routing or numeric
# conversions. The projection masks enemy stock before field validation.
func _check_observed_roster_preflight(terrain:Array)->void:
    var checks:=0
    for side in [0,1]:
        for fog in [false,true]:
            var state:Dictionary=Session.start(Logistics.equip_army([
                Roles.make_unit("own",side,Vector2i(3,2),"tank"),
                Roles.make_unit("enemy",1-side,Vector2i(4,2),"line"),
                Roles.make_unit("air",side,Vector2i(3,2),"fighter")
            ]),terrain,side,fog,true,true,true)
            var snapshot:Dictionary=state.duplicate(true)
            var legal:Dictionary=AI.step(state)
            assert(legal["valid"] and Codec.decode(Codec.encode(legal["state"]))==legal["state"])
            var cases:Array=[]
            for spec in [[0,"ammo",[]],[0,"fuel",null],[0,"acted",0],
                [0,"move_points",{}],[0,"attack","4"],[0,"cover",null],
                [0,"role","unknown"],[0,"vision",0],
                [1,"attack",[]],[1,"defense",{}],[1,"attack_range",9],
                [1,"target_domains",["ground","ground"]],[1,"role","unknown"],
                [2,"domain","ground"],[2,"id","own"],[2,"reacted",1]]:
                var bad:Dictionary=state.duplicate(true)
                bad["units"][spec[0]][spec[1]]=spec[2]
                cases.append(bad)
            var collision:Dictionary=state.duplicate(true)
            collision["units"][1]["pos"]=collision["units"][0]["pos"]
            cases.append(collision)
            var excess:Dictionary=state.duplicate(true)
            for i in range(254):
                var dead:Dictionary=state["units"][0].duplicate(true)
                dead["hp"]=0
                dead["id"]="dead_%d"%i
                excess["units"].append(dead)
            cases.append(excess)
            assert(cases.size()==18)
            for bad in cases:
                var before:Dictionary=bad.duplicate(true)
                assert(Codec.encode(bad).is_empty())
                var denied:Dictionary=AI.step(bad)
                assert(not denied["valid"] and denied["action"]=="none")
                assert(denied["state"]==before and bad==before)
                denied["state"]["units"][0]["hp"]=0
                assert(bad==before)
                checks+=1
            # Enemy stock is removed even if its shape is malformed.
            # This is projection parity, not permission to execute an
            # action against an invalid authoritative save.
            var private_variant:Dictionary=state.duplicate(true)
            private_variant["units"][1]["ammo"]=[]
            private_variant["units"][1]["fuel"]={}
            private_variant["units"][1]["reacted"]=null
            assert(Observation.for_faction(private_variant,side)==Observation.for_faction(state,side))
            assert(AI.step(state)==legal and state==snapshot)
    assert(checks==72)
    print("PASS AI observed roster preflight: 72 invalid armies, layered occupancy and masked stock parity")
