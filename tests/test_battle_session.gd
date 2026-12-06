extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Relays = preload("res://scripts/core/RelayControl.gd")
const Camps = preload("res://scripts/core/CampTactics.gd")
const CampServices = preload("res://scripts/core/CampServices.gd")

func _initialize() -> void:
    var terrain := []
    for y in range(8):
        var row := []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    var units := [
        {"id": "red", "faction": 0, "hp": 10, "pos": Vector2i(1, 1), "move_points": 3, "attack": 10, "defense": 0, "cover": 0, "acted": true},
        {"id": "blue", "faction": 1, "hp": 3, "pos": Vector2i(3, 1), "move_points": 3, "attack": 2, "defense": 0, "cover": 0, "acted": true}
    ]
    var state: Dictionary = Session.start(units, terrain)
    assert(not state["units"][0]["acted"])
    assert(units[0]["acted"]) # start must not mutate input
    # Invalid initial faction falls back to a playable faction 0.
    var invalid_start: Dictionary = Session.start(units, terrain, 99)
    assert(invalid_start["faction"] == 0)
    assert(not invalid_start["units"][0]["acted"])
    assert(invalid_start["units"][1]["acted"])
    var moved: Dictionary = Session.move(state, "red", Vector2i(2, 1))
    assert(moved["valid"])
    assert(moved["state"]["units"][0]["pos"] == Vector2i(2, 1))
    assert(state["units"][0]["pos"] == Vector2i(1, 1))
    assert(moved["state"]["units"][0]["moved"] and not moved["state"]["units"][0]["acted"])
    assert(not Session.move(moved["state"], "red", Vector2i(2, 2))["valid"])
    var immediate: Dictionary = Session.attack(moved["state"], "red", "blue")
    assert(immediate["valid"] and immediate["state"]["winner"] == 0)
    assert(immediate["state"]["units"][0]["acted"])
    assert(not Session.attack(immediate["state"], "red", "blue")["valid"])
    var next: Dictionary = Session.end_turn(moved["state"])
    assert(next["valid"] and next["state"]["faction"] == 1)
    assert(not Session.move(next["state"], "red", Vector2i(2, 2))["valid"])
    var back: Dictionary = Session.end_turn(next["state"])
    var won: Dictionary = Session.attack(back["state"], "red", "blue")
    assert(won["valid"] and won["state"]["winner"] == 0)
    assert(not Session.end_turn(won["state"])["valid"])
    assert(not Session.attack(won["state"], "red", "blue")["valid"])
    _check_layered_weather_save()
    _check_ordinary_turn_authority(terrain)
    _check_ordinary_attack_authority(terrain)
    _check_ordinary_move_authority(terrain)
    _check_paid_action_authority(terrain)
    _check_owned_phase_snapshots()
    _check_combined_maritime_phases()
    print("PASS battle session: move, turn ownership, attack, victory, immutability, faction fallback")
    quit(0)

# Integration coverage: official unit profiles and persistent stock,
# exact HUD/action parity on a narrow corridor, with a real weather cycle.
func _check_layered_weather_save() -> void:
    var corridor: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("road" if y == 3 else "water")
        corridor.append(row)
    for weather in ["clear","rain","snow"]:
        var army: Array = [
            Roles.make_unit("APC",0,Vector2i(1,3),"apc"),
            Roles.make_unit("ALLY",0,Vector2i(2,3),"line"),
            Roles.make_unit("AIR",1,Vector2i(4,3),"uav_recon"),
            Roles.make_unit("ENEMY",1,Vector2i(7,3),"line")
        ]
        army = Logistics.equip_army(army)
        var expected_cost: int = 5 if weather == "snow" else 2
        army[0]["fuel"] = expected_cost
        var start: Dictionary = Session.start(army,corridor,0,false,false,false,false,false,weather,true)
        assert(Codec.decode(Codec.encode(start)) == start)
        var snapshot: Dictionary = start.duplicate(true)
        var hints: Dictionary = Hints.for_unit(start,"APC")["moves"]
        assert(hints.get(Vector2i(4,3),-1) == expected_cost)
        assert(not hints.has(Vector2i(2,3)))
        assert(not hints.has(Vector2i(7,3)))
        for y in range(8):
            for x in range(10):
                var cell := Vector2i(x,y)
                var result: Dictionary = Session.move(start,"APC",cell)
                assert(result["valid"] == hints.has(cell))
                if result["valid"]:
                    assert(result["state"]["units"][0]["fuel"] == expected_cost - int(hints[cell]))
        assert(start == snapshot)
        var moved: Dictionary = Session.move(start,"APC",Vector2i(4,3))
        assert(moved["valid"])
        var persisted: Dictionary = moved["state"]
        assert(persisted["units"][0]["fuel"] == 0)
        assert(persisted["units"][0]["pos"] == persisted["units"][2]["pos"])
        assert(persisted["units"][0]["moved"] and not persisted["units"][0]["acted"])
        assert(persisted["units"][2] == snapshot["units"][2])
        assert(Codec.decode(Codec.encode(persisted)) == persisted)
        assert(Hints.for_unit(persisted,"APC")["moves"].is_empty())
        var depleted: Dictionary = start.duplicate(true)
        depleted["units"][0]["fuel"] = expected_cost - 1
        assert(not Hints.for_unit(depleted,"APC")["moves"].has(Vector2i(4,3)))
        assert(not Session.move(depleted,"APC",Vector2i(4,3))["valid"])
        # Save/reload after both factions complete a turn. A ground vehicle
        # stays out of fuel, whereas the enemy aircraft pays turn upkeep.
        var enemy_turn: Dictionary = Session.end_turn(persisted)
        assert(enemy_turn["valid"] and enemy_turn["state"]["faction"] == 1)
        var our_turn: Dictionary = Session.end_turn(enemy_turn["state"])
        assert(our_turn["valid"] and our_turn["state"]["faction"] == 0)
        var resumed: Dictionary = Codec.decode(Codec.encode(our_turn["state"]))
        assert(resumed == our_turn["state"])
        assert(resumed["weather"] == weather and resumed["weather_cycle"]["remaining"] == 2)
        assert(resumed["units"][0]["fuel"] == 0 and not resumed["units"][0]["moved"])
        assert(resumed["units"][2]["fuel"] == snapshot["units"][2]["fuel"] - 1)
        assert(Hints.for_unit(resumed,"APC")["moves"].is_empty())

# No camp policy is required to reject malformed persistent state.
# In particular, never consume an aircraft's fuel before a denial.
func _check_ordinary_turn_authority(terrain:Array)->void:
    for side in [0,1]:
        for fog in [false,true]:
            var state:Dictionary=Session.start([
                Roles.make_unit("own",side,Vector2i(3,2),"line"),
                Roles.make_unit("enemy",1-side,Vector2i(4,2),"line"),
                Roles.make_unit("air",side,Vector2i(5,2),"fighter")
            ],terrain,side,fog,true,true,true,false,"clear",true)
            var expected:Dictionary=state.duplicate(true)
            var ended:Dictionary=Session.end_turn(state)
            assert(ended["valid"] and ended["state"]["faction"]==1-side)
            assert(Codec.decode(Codec.encode(ended["state"]))==ended["state"])
            assert(state==expected)
            var phases:Array=[["faction",float(side)],["faction",str(side)],
                ["faction",null],["winner","-1"],["winner",-1.0],["winner",null]]
            for spec in phases:
                var bad:Dictionary=state.duplicate(true)
                bad[spec[0]]=spec[1]
                var before:Dictionary=bad.duplicate(true)
                assert(Codec.encode(bad).is_empty())
                for denied in [Session.move(bad,"own",Vector2i(3,3)),
                    Session.attack(bad,"own","enemy"),
                    Session.purchase(bad,Vector2i(0,0),"line"),
                    Session.resupply(bad,"air"),Session.end_turn(bad)]:
                    assert(not denied["valid"] and denied["state"]==before and bad==before)
                    denied["state"]["units"][0]["hp"]=0
                    assert(bad==before)
            var cases:Array=[]
            for system in ["economy","control","camps"]:
                for value in [null,42]:
                    var bad:Dictionary=state.duplicate(true)
                    bad[system]=value
                    cases.append(bad)
            for spec in [["role","unknown"],["domain","ground"],["target_domains",["ground"]],
                ["fuel",-1],["acted",0],["attack_range",9],["cover",null],
                ["pos",Vector2i(-1,0)],["id","own"]]:
                var bad:Dictionary=state.duplicate(true)
                bad["units"][2][spec[0]]=spec[1]
                cases.append(bad)
            var collision:Dictionary=state.duplicate(true)
            collision["units"][1]["pos"]=collision["units"][0]["pos"]
            cases.append(collision)
            var bad_credits:Dictionary=state.duplicate(true)
            bad_credits["economy"]["credits"]=[0]
            cases.append(bad_credits)
            var bad_scores:Dictionary=state.duplicate(true)
            bad_scores["control"]["scores"]=[0]
            cases.append(bad_scores)
            for bad in cases:
                var before:Dictionary=bad.duplicate(true)
                assert(Codec.encode(bad).is_empty())
                var denied:Dictionary=Session.end_turn(bad)
                assert(not denied["valid"] and denied["state"]==before and bad==before)
                denied["state"]["units"][2]["hp"]=0
                assert(bad==before)
            var legacy:Dictionary=state.duplicate(true)
            legacy.erase("economy")
            legacy.erase("control")
            for key in ["role","ammo","fuel","vision","attack_range","attack_min_range","moved","reacted"]:
                legacy["units"][1].erase(key)
            assert(Codec.decode(Codec.encode(legacy))==legacy)
            assert(Session.end_turn(legacy)["valid"])
            assert(state==expected)
    print("PASS ordinary turn authority: 120 malformed phase actions and 72 invalid turn states, legacy and fog parity")

# Ordinary combat and structural combat must preserve the same army and
# objective contracts. Validate before consuming ammunition or reacting.
func _check_ordinary_attack_authority(terrain:Array)->void:
    for side in [0,1]:
        for fog in [false,true]:
            var state:Dictionary=Session.start([
                Roles.make_unit("own",side,Vector2i(3,2),"line"),
                Roles.make_unit("enemy",1-side,Vector2i(4,2),"line"),
                Roles.make_unit("air",side,Vector2i(5,2),"fighter")
            ],terrain,side,fog,true,true,true)
            var before:Dictionary=state.duplicate(true)
            var legal:Dictionary=Session.attack(state,"own","enemy")
            assert(legal["valid"] and state==before)
            assert(Codec.decode(Codec.encode(legal["state"]))==legal["state"])
            assert(legal["state"]["units"][0]["ammo"]==state["units"][0]["ammo"]-1)
            assert(legal["state"]["units"][2]==state["units"][2])
            var cases:Array=[]
            for spec in [["role","unknown"],["domain","ground"],["target_domains",["ground"]],
                ["fuel",-1],["acted",0],["attack_range",9],["cover",null],
                ["pos",Vector2i(-1,0)],["id","own"],["reacted",1]]:
                var bad:Dictionary=state.duplicate(true)
                bad["units"][2][spec[0]]=spec[1]
                cases.append(bad)
            var collision:Dictionary=state.duplicate(true)
            collision["units"][1]["pos"]=collision["units"][0]["pos"]
            cases.append(collision)
            var bad_defender:Dictionary=state.duplicate(true)
            bad_defender["units"][1]["hp"]="100"
            cases.append(bad_defender)
            var bad_attacker:Dictionary=state.duplicate(true)
            bad_attacker["units"][0]["ammo"]=-1
            cases.append(bad_attacker)
            for key in ["economy","control"]:
                for value in [null,42]:
                    var bad:Dictionary=state.duplicate(true)
                    bad[key]=value
                    cases.append(bad)
            var bad_credits:Dictionary=state.duplicate(true)
            bad_credits["economy"]["credits"]=[0]
            cases.append(bad_credits)
            var bad_nodes:Dictionary=state.duplicate(true)
            bad_nodes["control"]["nodes"]=[42]
            cases.append(bad_nodes)
            assert(cases.size()==19)
            for bad in cases:
                var snapshot:Dictionary=bad.duplicate(true)
                assert(Codec.encode(bad).is_empty())
                var denied:Dictionary=Session.attack(bad,"own","enemy")
                assert(not denied["valid"] and denied["state"]==snapshot and bad==snapshot)
                denied["state"]["units"][0]["hp"]=0
                assert(bad==snapshot)
            # Preserve a roleless legacy third unit and the same exchange.
            var legacy:Dictionary=state.duplicate(true)
            for key in ["role","ammo","fuel","vision","attack_range","attack_min_range","moved","reacted"]:
                legacy["units"][2].erase(key)
            assert(Codec.decode(Codec.encode(legacy))==legacy)
            var replay:Dictionary=Session.attack(legacy,"own","enemy")
            assert(replay["valid"] and replay["damage"]==legal["damage"] and replay["counter_damage"]==legal["counter_damage"])
            assert(Codec.decode(Codec.encode(replay["state"]))==replay["state"])
            assert(state==before)
    print("PASS ordinary unit combat authority: 76 invalid armies/objectives, exact exchange and legacy parity")

# A move must preserve a portable army before fuel or exploration changes.
# Both sides, fog modes and all climates share the authoritative contract.
func _check_ordinary_move_authority(terrain:Array)->void:
    var checks:=0
    for side in [0,1]:
        for fog in [false,true]:
            for weather in ["clear","rain","snow"]:
                var state:Dictionary=Session.start([
                    Roles.make_unit("own",side,Vector2i(3,2),"tank"),
                    Roles.make_unit("enemy",1-side,Vector2i(7,5),"line"),
                    Roles.make_unit("air",side,Vector2i(4,2),"fighter")
                ],terrain,side,fog,true,true,true,false,weather)
                var snapshot:Dictionary=state.duplicate(true)
                var destination:=Vector2i(4,2)
                var hints:Dictionary=Hints.for_unit(state,"own")
                assert(hints["moves"].has(destination))
                var legal:Dictionary=Session.move(state,"own",destination)
                assert(legal["valid"] and state==snapshot)
                assert(legal["state"]["units"][0]["pos"]==destination)
                assert(legal["state"]["units"][0]["fuel"]==state["units"][0]["fuel"]-hints["moves"][destination])
                assert(legal["state"]["units"][2]==state["units"][2])
                assert(Codec.decode(Codec.encode(legal["state"]))==legal["state"])
                var cases:Array=[]
                for spec in [[0,"fuel",-1],[0,"moved",1],[0,"move_points",-1],
                    [1,"hp","10"],[1,"pos",Vector2i(-1,0)],[1,"id","own"],
                    [2,"domain","ground"],[2,"target_domains",["ground"]],
                    [2,"vision",0],[2,"role","unknown"],[2,"cover",null]]:
                    var bad:Dictionary=state.duplicate(true)
                    bad["units"][spec[0]][spec[1]]=spec[2]
                    cases.append(bad)
                var collision:Dictionary=state.duplicate(true)
                collision["units"][1]["pos"]=collision["units"][0]["pos"]
                cases.append(collision)
                for field in ["economy","control","camps","camp_rules"]:
                    var bad:Dictionary=state.duplicate(true)
                    bad[field]=42
                    cases.append(bad)
                var bad_credits:Dictionary=state.duplicate(true)
                bad_credits["economy"]["credits"]=[0]
                cases.append(bad_credits)
                var bad_scores:Dictionary=state.duplicate(true)
                bad_scores["control"]["scores"]=[0]
                cases.append(bad_scores)
                assert(cases.size()==18)
                for bad in cases:
                    var before:Dictionary=bad.duplicate(true)
                    assert(Codec.encode(bad).is_empty())
                    var denied:Dictionary=Session.move(bad,"own",destination)
                    assert(not denied["valid"] and denied["state"]==before and bad==before)
                    denied["state"]["units"][0]["hp"]=0
                    assert(bad==before)
                    checks+=1
                var legacy:Dictionary=state.duplicate(true)
                for key in ["role","ammo","fuel","vision","attack_range","attack_min_range","moved","reacted"]:
                    legacy["units"][1].erase(key)
                var replay:Dictionary=Session.move(legacy,"own",destination)
                assert(replay["valid"] and replay["state"]["units"][0]==legal["state"]["units"][0])
                assert(Codec.decode(Codec.encode(replay["state"]))==replay["state"])
                assert(state==snapshot)
    assert(checks==216)
    print("PASS ordinary movement authority: 216 invalid armies/objectives, three climates, layered destination and legacy parity")

# Both paid actions must preserve the same portable state as movement and
# ordinary combat. Keep the actual price and supply source rules unchanged.
func _check_paid_action_authority(terrain:Array)->void:
    var checks:=0
    for side in [0,1]:
        for fog in [false,true]:
            var x:int=0 if side==0 else 9
            var factory:=Vector2i(x,3)
            var state:Dictionary=Session.start([
                Roles.make_unit("tank",side,Vector2i(x,1),"tank"),
                Roles.make_unit("enemy",1-side,Vector2i(5,5),"line"),
                Roles.make_unit("air",side,Vector2i(4,2),"fighter")
            ],terrain,side,fog,true,true,true)
            state["units"][0]["ammo"]-=1
            state["units"][0]["fuel"]-=2
            var snapshot:Dictionary=state.duplicate(true)
            assert(Codec.decode(Codec.encode(state))==state)
            assert(Economy.can_purchase(state,factory,"line"))
            var bought:Dictionary=Session.purchase(state,factory,"line")
            assert(bought["valid"] and bought["cost"]==Economy.cost("line"))
            assert(bought["state"]["economy"]["credits"][side]==state["economy"]["credits"][side]-bought["cost"])
            assert(bought["state"]["units"].size()==4 and bought["state"]["units"].back()["pos"]==factory)
            assert(Codec.decode(Codec.encode(bought["state"]))==bought["state"])
            var quote:Dictionary=Logistics.quote(state,"tank")
            assert(quote["valid"] and quote["cost"]==20 and quote["ammo"]==1 and quote["fuel"]==2)
            var supplied:Dictionary=Session.resupply(state,"tank")
            assert(supplied["valid"] and supplied["cost"]==quote["cost"])
            assert(supplied["state"]["economy"]["credits"][side]==state["economy"]["credits"][side]-20)
            assert(supplied["state"]["units"][0]["ammo"]==Logistics.ammo_capacity("tank"))
            assert(supplied["state"]["units"][0]["fuel"]==Logistics.fuel_capacity("tank"))
            assert(Codec.decode(Codec.encode(supplied["state"]))==supplied["state"])
            var cases:Array=[]
            for spec in [["role","unknown"],["domain","ground"],["target_domains",["ground"]],
                ["hp","10"],["fuel",-1],["acted",0],["cover",null],["vision",0],
                ["pos",Vector2i(-1,0)],["id","tank"]]:
                var bad:Dictionary=state.duplicate(true)
                bad["units"][2][spec[0]]=spec[1]
                cases.append(bad)
            var wrong_side:Dictionary=state.duplicate(true)
            wrong_side["units"][1]["faction"]=str(1-side)
            cases.append(wrong_side)
            var collision:Dictionary=state.duplicate(true)
            collision["units"][1]["pos"]=collision["units"][0]["pos"]
            cases.append(collision)
            var ledger:Dictionary=state.duplicate(true)
            ledger["economy"]["credits"][1-side]=-1
            cases.append(ledger)
            var scores:Dictionary=state.duplicate(true)
            scores["control"]["scores"]=[0]
            cases.append(scores)
            for key in ["camp_rules","camps"]:
                var bad:Dictionary=state.duplicate(true)
                bad[key]=42
                cases.append(bad)
            var modern:Dictionary=state.duplicate(true)
            modern["economy"]["modern"]=1
            cases.append(modern)
            var serial:Dictionary=state.duplicate(true)
            serial["economy"]["next_unit"]=0
            cases.append(serial)
            assert(cases.size()==18)
            for bad in cases:
                var before:Dictionary=bad.duplicate(true)
                assert(Codec.encode(bad).is_empty())
                for denied in [Session.purchase(bad,factory,"line"),Session.resupply(bad,"tank")]:
                    assert(not denied["valid"] and denied["state"]==before and bad==before)
                    denied["state"]["units"][0]["hp"]=0
                    assert(bad==before)
                    checks+=1
            var legacy:Dictionary=state.duplicate(true)
            for key in ["role","ammo","fuel","vision","attack_range","attack_min_range","moved","reacted"]:
                legacy["units"][1].erase(key)
            assert(Codec.decode(Codec.encode(legacy))==legacy)
            var legacy_buy:Dictionary=Session.purchase(legacy,factory,"line")
            var legacy_supply:Dictionary=Session.resupply(legacy,"tank")
            assert(legacy_buy["valid"] and legacy_buy["cost"]==bought["cost"])
            assert(legacy_supply["valid"] and legacy_supply["cost"]==supplied["cost"])
            assert(Codec.decode(Codec.encode(legacy_buy["state"]))==legacy_buy["state"])
            assert(Codec.decode(Codec.encode(legacy_supply["state"]))==legacy_supply["state"])
            assert(state==snapshot)
    assert(checks==144)
    print("PASS paid action authority: 144 invalid purchase/resupply orders, exact credits and legacy parity")

# Frozen previous orchestration, including the independent public copy APIs.
func _reference_end_turn(state: Dictionary, camp_service_policy: Dictionary = {}, frozen_upkeep: bool = false) -> Dictionary:
    # Configured camp phases and explicit legacy service requests are
    # atomic: validate before any upkeep or end-turn side effect.
    if state.has(Camps.RULES_FIELD):
        if not Camps.valid_rules(state[Camps.RULES_FIELD]):
            return {"valid":false,"state":state.duplicate(true)}
        var authoritative: Dictionary=state[Camps.RULES_FIELD]["medical"]
        if not camp_service_policy.is_empty() and camp_service_policy!=authoritative:
            return {"valid":false,"state":state.duplicate(true)}
        camp_service_policy=authoritative
    if state.has(Camps.RULES_FIELD) or (state.has("camps") and CampServices.valid_policy(camp_service_policy)):
        if not CampServices.valid_turn_authority(state,camp_service_policy):
            return {"valid":false,"state":state.duplicate(true)}
        if state.has("control") and (not state["control"] is Dictionary or not Relays.valid(state["control"],state["terrain"])):
            return {"valid":false,"state":state.duplicate(true)}
    elif not Session._valid_action_authority(state):
        return {"valid":false,"state":state.duplicate(true)}
    var next: Dictionary = _frozen_combined_upkeep(state) if frozen_upkeep else Logistics.apply_turn_upkeep(state)
    if next.has("camps") and CampServices.valid_policy(camp_service_policy):
        next=CampServices.apply_end_turn(next,camp_service_policy)
    # Fuel attrition can destroy the last platform of a faction.
    next["winner"] = Turns.winner(next["units"])
    if int(next["winner"]) != -1:
        next.erase("opening")
        if Visibility.enabled(next):
            next = Visibility.update_exploration(next)
        return {"valid": true, "state": next}
    if next.has("economy"):
        next = Economy.finish_turn(next)
    if next.has("control"):
        next = Relays.finish_turn(next)
        # A relay-score victory stops the match at the end of the scoring
        # faction's turn; never grant the loser a bonus reply turn.
        if int(next.get("winner", -1)) != -1:
            return {"valid": true, "state": next}
    # The responder and every later phase can order freely.
    next.erase("opening")
    next["faction"] = 1 - int(state["faction"])
    # One deterministic half-turn elapsed; both factions see exactly the
    # same forecast and new climate before their first action.
    next = Weather.advance_after_turn(next)
    # Continue with the post-upkeep army, never restore the pre-consumption array.
    next["units"] = Turns.begin_turn(next["units"], next["faction"])
    if next.has("economy"):
        next = Economy.begin_turn(next)
    if Visibility.enabled(next):
        next = Visibility.update_exploration(next)
    return {"valid": true, "state": next}

func _check_owned_phase_snapshots() -> void:
    var checked := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var terrain: Array = []
        for y in range(dims.y):
            var row: Array = []
            row.resize(dims.x)
            row.fill("plain")
            terrain.append(row)
        var before: Array[float] = []
        var after: Array[float] = []
        for side in [0,1]:
            for fog in [false,true]:
                for mode in ["classic","urban","modern"]:
                    var modern: bool = mode == "modern"
                    var army: Array = []
                    var desired: int = 48 if dims.x == 10 else (128 if dims.x == 24 else 256)
                    for y in range(dims.y):
                        for x in range(dims.x):
                            if army.size() >= desired:
                                continue
                            var id: int = army.size()
                            var role: String = ["line","scout","tank","attack_heli","logistics"][id%5] if modern else ["line","scout","artillery"][id%3]
                            army.append(Roles.make_unit("P%d"%id,id%2,Vector2i(x,y),role))
                    assert(army.size() == desired)
                    for relay in [false,true]:
                        for dynamic in [false,true]:
                            var state: Dictionary = Session.start(army,terrain,side,fog,relay,mode != "classic",modern,false,"rain",dynamic)
                            if dynamic:
                                state["weather_cycle"]["remaining"] = 1
                            for unit in state["units"]:
                                unit["acted"] = true
                                unit["moved"] = true
                                if unit.has("supply_used"):
                                    unit["supply_used"] = true
                                if unit.has("fuel") and unit.get("domain","ground") == "air":
                                    unit["fuel"] = 1
                            for step in range(2):
                                var frozen: Dictionary = state.duplicate(true)
                                var expected: Dictionary = {}
                                var actual: Dictionary = {}
                                var old_us := 0
                                var new_us := 0
                                for arm in ([0,1,1,0] if checked%2 == 0 else [1,0,0,1]):
                                    var started: int = Time.get_ticks_usec()
                                    if arm == 0:
                                        expected = _reference_end_turn(state)
                                        old_us += Time.get_ticks_usec()-started
                                    else:
                                        actual = Session.end_turn(state)
                                        new_us += Time.get_ticks_usec()-started
                                before.append(old_us/2.0)
                                after.append(new_us/2.0)
                                assert(actual == expected and actual["valid"] and state == frozen)
                                assert(Codec.decode(Codec.encode(actual["state"])) == actual["state"])
                                var independent: Dictionary = actual["state"].duplicate(true)
                                actual["state"]["terrain"][0][0] = "water"
                                actual["state"]["units"][0]["hp"] = 9999
                                if actual["state"].has("economy"):
                                    actual["state"]["economy"]["credits"][0] = -99
                                if actual["state"].has("weather_cycle"):
                                    actual["state"]["weather_cycle"]["remaining"] = 99
                                if actual["state"].has("control"):
                                    actual["state"]["control"]["nodes"][0]["owner"] = 99
                                assert(state == frozen and expected["state"] == independent)
                                # Public copy APIs remain detached, including
                                # their nested unit, economy and climate fields.
                                var reset: Array = Turns.begin_turn(state["units"],1-side)
                                reset[0]["hp"] = 7777
                                var income: Dictionary = Economy.begin_turn(state)
                                income["terrain"][0][0] = "water"
                                if dynamic:
                                    var climate: Dictionary = Weather.advance_after_turn(state)
                                    climate["weather_cycle"]["remaining"] = 99
                                assert(state == frozen)
                                state = independent
                                checked += 1
        assert(before.size() == 96 and after.size() == 96)
        before.sort()
        after.sort()
        print("OWNED_PHASE_AB " + JSON.stringify({"map":"%dx%d"%[dims.x,dims.y],"samples":96,
            "baseline_median_us":(before[47]+before[48])/2.0,"owned_median_us":(after[47]+after[48])/2.0,
            "baseline_p95_us":before[91],"owned_p95_us":after[91]}))
    assert(checked == 288)
    print("PASS owned end-phase snapshots: 288 exact transitions, public copy contracts and save isolation")

# Exact pre-index maintenance, for cumulative A/B against the previous
# phase orchestration. The existing owned-state benchmark stays isolated.
func _frozen_combined_upkeep(state: Dictionary) -> Dictionary:
    var result: Dictionary = state.duplicate(true)
    var side: int = int(result.get("faction", -1))
    if side not in [0, 1]:
        return result
    for unit in result.get("units", []):
        if not unit is Dictionary or int(unit.get("faction", -1)) != side or int(unit.get("hp", 0)) <= 0 or not unit.has("fuel"):
            continue
        var domain: String = str(unit.get("domain", "ground"))
        if domain not in ["air", "naval"] or _frozen_combined_shelter(result, unit):
            continue
        var consumption: int = 2 if str(unit.get("role", "")) == "submarine" else 1
        if int(unit["fuel"]) > 0:
            unit["fuel"] = maxi(0, int(unit["fuel"]) - consumption)
        else:
            unit["hp"] = maxi(0, int(unit["hp"]) - Logistics.STRANDING_DAMAGE)
    return result

func _frozen_combined_shelter(state: Dictionary, unit: Dictionary) -> bool:
    if not state.get("economy") is Dictionary:
        return false
    var domain: String = str(unit.get("domain", "ground"))
    for site in state["economy"].get("sites", []):
        if not site is Dictionary or int(site.get("owner", -1)) != int(unit.get("faction", -1)) or site.get("pos") != unit.get("pos"):
            continue
        if domain == "air" and str(site.get("kind", "")) in ["airbase", "drone_center"]:
            return true
        if domain == "naval" and str(site.get("kind", "")) == "shipyard":
            return true
    return false

func _check_combined_maritime_phases() -> void:
    var checked := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var terrain: Array = []
        for y in range(dims.y):
            var row: Array = []
            row.resize(dims.x)
            row.fill("water" if y == 0 or y == dims.y-1 else "plain")
            terrain.append(row)
        var economy: Dictionary = Economy.create(terrain,true)
        assert(economy["sites"].size() == 16)
        var baseline: Array[float] = []
        var optimized: Array[float] = []
        for side in [0,1]:
            for fog in [false,true]:
                var army: Array = []
                var occupied: Dictionary = {}
                for i in range(economy["sites"].size()):
                    var site: Dictionary = economy["sites"][i]
                    var pos: Vector2i = site["pos"]
                    var kind: String = site["kind"]
                    if kind not in ["airbase","drone_center","shipyard"]:
                        continue
                    var role: String = "submarine" if kind == "shipyard" else ("attack_heli" if kind == "airbase" else "uav_recon")
                    army.append(Roles.make_unit("S%d"%i,side,pos,role))
                    occupied[pos] = true
                var desired: int = 48 if dims.x == 10 else (128 if dims.x == 24 else 256)
                for y in range(dims.y):
                    for x in range(dims.x):
                        var pos := Vector2i(x,y)
                        if army.size() >= desired or occupied.has(pos):
                            continue
                        var id: int = army.size()
                        var role: String = ("submarine" if id%2 == 0 else "frigate") if terrain[y][x] == "water" else ["line","tank","attack_heli","logistics"][id%4]
                        army.append(Roles.make_unit("F%d"%id,id%2,pos,role))
                assert(army.size() == desired)
                for ownership in ["friendly","enemy","neutral"]:
                    for dynamic in [false,true]:
                        var state: Dictionary = Session.start(army,terrain,side,fog,true,true,true,false,"rain",dynamic)
                        assert(state["economy"]["sites"].size() == 16 and state["winner"] == -1)
                        if dynamic:
                            state["weather_cycle"]["remaining"] = 1
                        for site in state["economy"]["sites"]:
                            if site["kind"] in ["airbase","drone_center","shipyard"]:
                                site["owner"] = side if ownership == "friendly" else (1-side if ownership == "enemy" else -1)
                        for i in range(state["units"].size()):
                            var unit: Dictionary = state["units"][i]
                            unit["acted"] = true
                            unit["moved"] = true
                            if unit.get("domain","ground") in ["air","naval"]:
                                unit["fuel"] = i%3
                                if str(unit["id"]).begins_with("S") and unit["fuel"] == 0:
                                    unit["hp"] = 1
                        for phase in range(2):
                            var frozen: Dictionary = state.duplicate(true)
                            var expected: Dictionary = {}
                            var actual: Dictionary = {}
                            var ticks := [0,0]
                            for arm in ([0,1,1,0] if checked%2 == 0 else [1,0,0,1]):
                                var started: int = Time.get_ticks_usec()
                                if arm == 0:
                                    expected = _reference_end_turn(state,{},true)
                                else:
                                    actual = Session.end_turn(state)
                                ticks[arm] += Time.get_ticks_usec()-started
                            baseline.append(ticks[0]/2.0)
                            optimized.append(ticks[1]/2.0)
                            assert(actual == expected and actual["valid"] and state == frozen)
                            assert(Codec.decode(Codec.encode(actual["state"])) == actual["state"])
                            var next: Dictionary = actual["state"].duplicate(true)
                            actual["state"]["economy"]["credits"][0] = -1
                            actual["state"]["units"][0]["hp"] = 9999
                            actual["state"]["control"]["nodes"][0]["owner"] = 99
                            assert(state == frozen and expected["state"] == next)
                            state = next
                            checked += 1
        assert(baseline.size() == 48 and optimized.size() == 48)
        baseline.sort()
        optimized.sort()
        print("COMBINED_PHASE_AB " + JSON.stringify({"map":"%dx%d"%[dims.x,dims.y],"samples":48,
            "baseline_median_us":(baseline[23]+baseline[24])/2.0,"combined_median_us":(optimized[23]+optimized[24])/2.0,
            "baseline_p95_us":baseline[45],"combined_p95_us":optimized[45]}))
    assert(checked == 144)
    print("PASS combined maritime phases: 144 exact transitions, indexed upkeep and owned snapshots, save isolation")
