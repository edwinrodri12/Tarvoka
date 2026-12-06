extends SceneTree

const Vision = preload("res://scripts/core/Visibility.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const SaveStore = preload("res://scripts/core/SaveStore.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Relays = preload("res://scripts/core/RelayControl.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Camps = preload("res://scripts/core/CampTactics.gd")
const CampServices = preload("res://scripts/core/CampServices.gd")

func _initialize() -> void:
    var map: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        map.append(row)
    var troops := [
        {"id":"A","faction":0,"hp":10,"pos":Vector2i(1,2),"move_points":3,"attack":5,"defense":0,"cover":0,"acted":false},
        {"id":"B","faction":0,"hp":10,"pos":Vector2i(1,5),"move_points":3,"attack":5,"defense":0,"cover":0,"acted":false},
        {"id":"X","faction":1,"hp":8,"pos":Vector2i(8,2),"move_points":3,"attack":4,"defense":0,"cover":0,"acted":false},
        {"id":"Y","faction":1,"hp":8,"pos":Vector2i(8,5),"move_points":3,"attack":4,"defense":0,"cover":0,"acted":false}
    ]
    var legacy: Dictionary = Session.start(troops, map)
    assert(not Vision.enabled(legacy))
    assert(Vision.visible_cells(legacy, 0).size() == 80)
    assert(not legacy.has("explored"))
    var legacy_raw: String = Codec.encode(legacy)
    assert(not legacy_raw.contains("fog_enabled"))
    assert(Codec.decode(legacy_raw) == legacy)

    var hidden: Dictionary = Session.start(troops, map, 0, true)
    var intact: Dictionary = hidden.duplicate(true)
    assert(Vision.enabled(hidden))
    assert(hidden["explored"].has("0") and hidden["explored"].has("1"))
    var seen0: Dictionary = Vision.visible_cells(hidden, 0)
    var seen1: Dictionary = Vision.visible_cells(hidden, 1)
    assert(seen0.has(Vector2i(4,2)))
    assert(not seen0.has(Vector2i(8,2)))
    assert(seen1.has(Vector2i(8,2)))
    assert(not seen1.has(Vector2i(1,2)))
    assert(Vision.is_unit_visible(hidden, 0, "A"))
    assert(not Vision.is_unit_visible(hidden, 0, "X"))
    assert(not Vision.is_unit_visible(hidden, 1, "A"))
    var observed: Dictionary = Vision.observed_state(hidden, 0)
    assert(observed["units"].size() == 2)
    assert(not observed.has("explored")) # AI never sees enemy exploration.
    observed["units"][0]["hp"] = 1
    assert(hidden == intact) # Sanitized observation is an immutable copy.

    var far_move: Dictionary = Session.move(hidden, "A", Vector2i(5,2))
    assert(not far_move["valid"]) # Within move range? No: distance 4.
    var visible_move: Dictionary = Session.move(hidden, "A", Vector2i(3,2))
    assert(visible_move["valid"])
    var next: Dictionary = visible_move["state"]
    assert(next["units"][0]["pos"] == Vector2i(3,2))
    assert(Vision.visible_cells(next, 0).has(Vector2i(6,2)))
    assert(Vision.explored_cells(next, 0).has(Vector2i(0,2)))
    assert(Vision.explored_cells(next, 0).has(Vector2i(6,2)))
    assert(not Vision.visible_cells(next, 0).has(Vector2i(8,2)))
    assert(intact == hidden)

    var encoded: String = Codec.encode(next)
    assert(encoded.contains("fog_enabled"))
    var restored: Dictionary = Codec.decode(encoded)
    assert(restored == next)
    assert(Vision.explored_cells(restored, 1) == Vision.explored_cells(next, 1))
    var p := "user://tarvoka_fog_ci.json"
    for suffix in ["", ".bak", ".tmp"]:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(p + suffix))
    assert(SaveStore.save(next, p))
    assert(SaveStore.load(p) == next)
    for suffix in ["", ".bak", ".tmp"]:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(p + suffix))

    var tampered: Dictionary = JSON.parse_string(encoded)
    tampered["explored"]["0"].append([99, 1])
    assert(Codec.decode(JSON.stringify(tampered)).is_empty())
    tampered = JSON.parse_string(encoded)
    tampered["explored"]["0"] = []
    assert(Codec.decode(JSON.stringify(tampered)).is_empty())
    tampered = JSON.parse_string(encoded)
    tampered["fog_enabled"] = false
    assert(Codec.decode(JSON.stringify(tampered)).is_empty())
    tampered = JSON.parse_string(encoded)
    tampered["units"][0]["vision"] = -1
    assert(Codec.decode(JSON.stringify(tampered)).is_empty())

    # Recon is a rule, not a cheat: its extended radius is symmetric.
    var scout_units: Array = troops.duplicate(true)
    scout_units[0]["vision"] = 5
    scout_units[2]["vision"] = 5
    var scout_match: Dictionary = Session.start(scout_units, map, 0, true)
    assert(Vision.visible_cells(scout_match, 0).has(Vector2i(6,2)))
    assert(Vision.visible_cells(scout_match, 1).has(Vector2i(3,2)))
    print("PASS fog engine: faction visibility, exploration, safe legacy/v1 saves, no hidden observations")
    _check_owned_capture_intel()
    quit(0)

# Previous phase orchestration: the three public copies remain independent.
func _reference_capture_phase(state: Dictionary, camp_service_policy: Dictionary = {}) -> Dictionary:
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
    var next: Dictionary = Logistics.apply_turn_upkeep(state)
    if next.has("camps") and CampServices.valid_policy(camp_service_policy):
        next=CampServices.apply_end_turn(next,camp_service_policy)
    # Fuel attrition can destroy the last platform of a faction.
    next["winner"] = Turns.winner(next["units"])
    if int(next["winner"]) != -1:
        next.erase("opening")
        if Vision.enabled(next):
            next = Vision.update_exploration(next)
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
    # The first upkeep transition detached the full state. Every later
    # transition here either returns that owned state or a fresh copy.
    next = Weather.advance_after_turn_owned(next)
    # Continue with the post-upkeep army, never restore the pre-consumption array.
    next["units"] = Turns.begin_turn_owned(next["units"], next["faction"])
    if next.has("economy"):
        next = Economy.begin_turn_owned(next)
    if Vision.enabled(next):
        next = Vision.update_exploration(next)
    return {"valid": true, "state": next}

func _check_owned_capture_intel() -> void:
    var checked := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var terrain: Array = []
        for y in range(dims.y):
            var row: Array = []
            row.resize(dims.x)
            row.fill("plain")
            terrain.append(row)
        var baseline: Array[float] = []
        var optimized: Array[float] = []
        for side in [0,1]:
            for fog in [false,true]:
                var army: Array = []
                var desired: int = 48 if dims.x == 10 else (128 if dims.x == 24 else 256)
                for y in range(dims.y):
                    for x in range(dims.x):
                        if army.size() >= desired:
                            continue
                        var id: int = army.size()
                        var role: String = ["line","scout","artillery"][id%3]
                        army.append(Roles.make_unit("V%d"%id,id%2,Vector2i(x,y),role))
                assert(army.size() == desired)
                for economy_mode in [false,true]:
                    for relay in [false,true]:
                        for dynamic in [false,true]:
                            var state: Dictionary = Session.start(army,terrain,side,fog,relay,economy_mode,false,false,"rain",dynamic)
                            if dynamic:
                                state["weather_cycle"]["remaining"] = 1
                            for phase in range(2):
                                var frozen: Dictionary = state.duplicate(true)
                                var expected: Dictionary = {}
                                var actual: Dictionary = {}
                                var ticks := [0,0]
                                for arm in ([0,1,1,0] if checked%2 == 0 else [1,0,0,1]):
                                    var started: int = Time.get_ticks_usec()
                                    if arm == 0:
                                        expected = _reference_capture_phase(state)
                                    else:
                                        actual = Session.end_turn(state)
                                    ticks[arm] += Time.get_ticks_usec()-started
                                baseline.append(ticks[0]/2.0)
                                optimized.append(ticks[1]/2.0)
                                assert(actual == expected and actual["valid"] and state == frozen)
                                assert(Codec.decode(Codec.encode(actual["state"])) == actual["state"])
                                var next: Dictionary = actual["state"].duplicate(true)
                                actual["state"]["units"][0]["hp"] = 9999
                                actual["state"]["terrain"][0][0] = "water"
                                if economy_mode:
                                    actual["state"]["economy"]["sites"][0]["owner"] = 99
                                if relay:
                                    actual["state"]["control"]["scores"][0] = 99
                                if fog:
                                    actual["state"]["explored"]["0"].clear()
                                    actual["state"]["contacts"]["1"].clear()
                                # Each public helper must still return a detached
                                # snapshot even when its objective is disabled.
                                for detached in [Economy.finish_turn(state),Relays.finish_turn(state),Vision.update_exploration(state)]:
                                    detached["terrain"][0][0] = "water"
                                    detached["units"][0]["hp"] = 7777
                                    if detached.has("economy"):
                                        detached["economy"]["credits"][0] = -99
                                    if detached.has("control"):
                                        detached["control"]["nodes"][0]["owner"] = 99
                                    if detached.has("explored"):
                                        detached["explored"]["0"].clear()
                                assert(state == frozen and expected["state"] == next)
                                state = next
                                checked += 1
        assert(baseline.size() == 64 and optimized.size() == 64)
        baseline.sort()
        optimized.sort()
        print("OWNED_CAPTURE_INTEL_AB " + JSON.stringify({"map":"%dx%d"%[dims.x,dims.y],"samples":64,
            "baseline_median_us":(baseline[31]+baseline[32])/2.0,"owned_median_us":(optimized[31]+optimized[32])/2.0,
            "baseline_p95_us":baseline[60],"owned_p95_us":optimized[60]}))
    assert(checked == 192)
    # Early exits: attrition victory and classic relay-score victory, with
    # and without fog. Neither may switch the winning phase or alias input.
    var terminal := 0
    for side in [0,1]:
        for fog in [false,true]:
            for mode in ["attrition","relay"]:
                var terrain: Array = []
                for y in range(8):
                    var row: Array = []
                    row.resize(10)
                    row.fill("plain")
                    terrain.append(row)
                var army: Array = [Roles.make_unit("A",side,Vector2i(4,2),"attack_heli" if mode == "attrition" else "line"),
                    Roles.make_unit("B",1-side,Vector2i(8,5),"line")]
                # No economy in this terminal fixture: equip explicitly
                # so the attrition case has both authoritative stock fields.
                if mode == "attrition":
                    army = Logistics.equip_army(army)
                var state: Dictionary = Session.start(army,terrain,side,fog,mode == "relay",false,false)
                if mode == "attrition":
                    state["units"][0]["fuel"] = 0
                    state["units"][0]["hp"] = 1
                else:
                    state["control"]["scores"][side] = 4
                    state["control"]["nodes"][0]["owner"] = side
                var frozen: Dictionary = state.duplicate(true)
                var expected: Dictionary = _reference_capture_phase(state)
                var actual: Dictionary = Session.end_turn(state)
                assert(actual == expected and actual["valid"])
                assert(actual["state"]["winner"] == (1-side if mode == "attrition" else side))
                assert(actual["state"]["faction"] == side and state == frozen)
                assert(Codec.decode(Codec.encode(actual["state"])) == actual["state"])
                actual["state"]["units"][0]["hp"] = 9999
                assert(state == frozen and expected["state"]["units"][0]["hp"] != 9999)
                terminal += 1
    assert(terminal == 8)
    print("PASS owned capture and intel: 192 exact phases, 8 terminal paths, public snapshot and save isolation")
