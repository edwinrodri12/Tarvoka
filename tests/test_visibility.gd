extends SceneTree

const Vision = preload("res://scripts/core/Visibility.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const SaveStore = preload("res://scripts/core/SaveStore.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Rules = preload("res://scripts/core/Rules.gd")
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
    _check_contact_refresh_parity()
    _check_observation_copy_parity()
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

# Frozen dual-observer contact refresh, with previous sight predicate.
func _reference_contact_refresh(result: Dictionary) -> Dictionary:
    if not Vision.enabled(result):
        return result
    # Collect both already-validated sight snapshots before reading any
    # saved coordinates. A malformed board cannot acquire or keep intel.
    var visibility_by_side:Dictionary={0:Vision.visible_cells(result,0),1:Vision.visible_cells(result,1)}
    if not Vision._usable_sight_board(result,visibility_by_side[0]) and not Vision._usable_sight_board(result,visibility_by_side[1]):
        result["explored"]={"0":[],"1":[]}
        result["contacts"]={"0":{},"1":{}}
        return result
    var explored = result.get("explored", {})
    if not explored is Dictionary:
        explored = {}
    var next_explored: Dictionary = {}
    for faction in [0, 1]:
        var existing: Dictionary = {}
        var old = explored.get(str(faction), [])
        if old is Array:
            for cell in old:
                if cell is Vector2i and Rules.inside(cell,result.get("terrain",[])):
                    existing[cell] = true
        var currently: Dictionary = visibility_by_side[faction]
        for cell in currently:
            existing[cell] = true
        var ordered: Array[Vector2i] = []
        var dimensions: Vector2i = Rules.map_size(result.get("terrain",[]))
        for y in range(dimensions.y):
            for x in range(dimensions.x):
                var cell := Vector2i(x, y)
                if existing.has(cell):
                    ordered.append(cell)
        next_explored[str(faction)] = ordered
    result["explored"] = next_explored

    # Last-seen intelligence is faction-private. The record is ONLY the last
    # observed position, never a live pointer, HP or a targetable unit.
    var previous_contacts = result.get("contacts", {})
    var next_contacts: Dictionary = {}
    for faction in [0, 1]:
        # Exploration did not change units or terrain, so sight is unchanged.
        var currently: Dictionary = visibility_by_side[faction]
        var remembered: Dictionary = {}
        var old_side = previous_contacts.get(str(faction), {}) if previous_contacts is Dictionary else {}
        if old_side is Dictionary:
            for enemy_id in old_side:
                var old_pos = old_side[enemy_id]
                # If the old location is now visible and empty, the sighting
                # has been disproven; otherwise preserve it as uncertain.
                if old_pos is Vector2i and Rules.inside(old_pos,result.get("terrain",[])) and not currently.has(old_pos):
                    remembered[str(enemy_id)] = old_pos
        for unit in result.get("units", []):
            if not Vision._valid_sight_record(unit) or unit["hp"]<=0 or unit["faction"]==faction:
                continue
            var position:Vector2i=unit["pos"]
            if currently.has(position):
                remembered[unit["id"]]=position
        next_contacts[str(faction)] = remembered
    result["contacts"] = next_contacts
    return result

func _check_contact_refresh_parity() -> void:
    var checked := 0
    var malformed := 0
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
            for reverse in [false,true]:
                var army: Array = []
                var desired: int = 48 if dims.x == 10 else (128 if dims.x == 24 else 256)
                for y in range(dims.y):
                    for x in range(dims.x):
                        if army.size() >= desired:
                            continue
                        var id: int = army.size()
                        army.append(Roles.make_unit("I%d"%id,(id+side)%2,Vector2i(x,y),["line","scout","attack_heli"][id%3]))
                if reverse:
                    army.reverse()
                for fog in [false,true]:
                    for history in ["empty","full","stale","malformed"]:
                        var state: Dictionary = Session.start(army,terrain,side,fog)
                        if fog and history != "empty":
                            for observer in [0,1]:
                                var remembered: Dictionary = {}
                                var explored: Array = []
                                for y in range(dims.y):
                                    for x in range(dims.x):
                                        var pos := Vector2i(x,y)
                                        if history == "full" or (x+y)%2 == observer:
                                            explored.append(pos)
                                for unit in army:
                                    if unit["faction"] != observer:
                                        remembered[unit["id"]] = unit["pos"] if history == "full" else Vector2i(dims.x-1,dims.y-1)
                                state["explored"][str(observer)] = explored
                                state["contacts"][str(observer)] = remembered
                            if history == "malformed":
                                state["explored"]["0"].append("bad")
                                state["explored"]["1"].append(Vector2i(-1,0))
                                state["contacts"]["0"]["bad"] = Vector2i(dims.x,0)
                                state["contacts"]["1"]["bad"] = null
                                state["units"].append({"id":"bad"})
                                malformed += 1
                        var frozen: Dictionary = state.duplicate(true)
                        var expected: Dictionary = {}
                        var actual: Dictionary = {}
                        var ticks := [0,0]
                        for arm in ([0,1,1,0] if checked%2 == 0 else [1,0,0,1]):
                            var owned: Dictionary = state.duplicate(true)
                            var started: int = Time.get_ticks_usec()
                            if arm == 0:
                                expected = _reference_contact_refresh(owned)
                            else:
                                actual = Vision.update_exploration_owned(owned)
                            ticks[arm] += Time.get_ticks_usec()-started
                        if fog:
                            before.append(ticks[0]/2.0)
                            after.append(ticks[1]/2.0)
                        assert(actual == expected and state == frozen)
                        assert(Vision.update_exploration(state) == expected)
                        # Dictionary equality alone would miss a changed
                        # contact insertion order or serialized key order.
                        if fog:
                            for observer in ["0","1"]:
                                assert(actual["contacts"][observer].keys() == expected["contacts"][observer].keys())
                            actual["contacts"]["0"].clear()
                            actual["explored"]["1"].clear()
                        actual["units"][0]["hp"] = 9999
                        assert(state == frozen)
                        checked += 1
        assert(before.size() == 16 and after.size() == 16)
        before.sort()
        after.sort()
        print("CONTACT_REFRESH_AB " + JSON.stringify({"map":"%dx%d"%[dims.x,dims.y],"samples":16,
            "baseline_median_us":(before[7]+before[8])/2.0,"indexed_median_us":(after[7]+after[8])/2.0,
            "baseline_p95_us":before[15],"indexed_p95_us":after[15]}))
    # Malformed terrain must discard stale intelligence, never expose it.
    var invalid: Dictionary = {"fog_enabled":true,"terrain":[null],"units":[],"explored":{"0":[Vector2i.ZERO]},"contacts":{"1":{"x":Vector2i.ZERO}}}
    assert(Vision.update_exploration(invalid) == _reference_contact_refresh(invalid.duplicate(true)))
    assert(checked == 96 and malformed == 12)
    print("PASS contact refresh single scan: 96 exact snapshots, 12 malformed histories, insertion order and input isolation")

# Frozen pre-filter deep-copy projection; only function name and helper qualifications changed.
func _observed_full_copy_reference(state: Dictionary, faction: int) -> Dictionary:
    if faction not in [0, 1] or not state.get("units") is Array or not Vision._projectable_collections(state):
        return {}
    var observed: Dictionary = state.duplicate(true)
    if observed.has("camps"):
        observed["camps"]=Camps.public_entries(observed)
    if not Vision.enabled(state):
        return observed
    var visible := Vision.visible_cells(state, faction)
    var units: Array = []
    # The projection already owns a deep copy of the entire unit array.
    # Retain only allowed entries from that copy, not live source units.
    for unit in observed["units"]:
        if not Vision._valid_sight_record(unit):
            continue
        if unit["faction"]==faction or (unit["hp"]>0 and visible.has(unit["pos"])):
            units.append(unit)
    observed["units"] = units
    if observed.has("camps"):
        var known_camps: Array=[]
        for camp in observed["camps"]:
            if camp["owner"]==faction or visible.has(camp["pos"]):
                known_camps.append(camp)
        observed["camps"]=known_camps
    # Relay locations are public mission objectives, but the CURRENT owner
    # of a relay outside sight is not. Mask it in the AI observation just
    # as the visible board renders it neutral when unseen.
    if observed.has("control"):
        for relay in observed["control"].get("nodes", []):
            if relay is Dictionary and not visible.has(relay.get("pos", null)):
                relay["owner"] = -2 # Observer-only sentinel; never saved.
    # Economy site locations are public objectives, but ownership changes
    # and the enemy treasury outside sight are NOT a source of omniscience.
    # Own sites/credits remain fully available to the AI for legal production.
    if observed.has("economy"):
        observed["economy"]["credits"][1-faction] = -1
        for site in observed["economy"].get("sites", []):
            if site is Dictionary and not visible.has(site.get("pos", null)):
                # A faction always knows the facilities it currently owns,
                # but cannot know remote enemy captures or installations
                # it has never observed. Don't mask one's own workshops.
                if int(site.get("owner", -1)) != faction:
                    site["owner"] = -2
                    # Every producer (including specialist plants and docks)
                    # carries private production cadence, not only factories.
                    if site.has("produced_turn"):
                        site["produced_turn"] = -1
    # Unexplored topology is not public knowledge in fog mode. Present it to
    # the planner as unknown/impassable, never as its actual forest/road/water.
    # The authoritative state still owns true movement validation.
    # A malformed board grants no sight. Do not index its irregular rows
    # or preserve stale explored tiles; return a non-playable projection.
    # A nonempty sight result already proves the authoritative map valid.
    if not Vision._usable_sight_board(observed,visible):
        observed["terrain"]=[]
        if observed.has("camps"):
            observed["camps"]=[]
        observed.erase("explored")
        observed.erase("contacts")
        return observed
    var known: Dictionary = Vision._merge_explored(state,faction,visible.duplicate())
    # observed is already a deep copy of the authoritative terrain.
    var terrain: Array = observed["terrain"]
    var dimensions: Vector2i = Rules.map_size(terrain)
    for y in range(dimensions.y):
        for x in range(dimensions.x):
            if not known.has(Vector2i(x, y)):
                terrain[y][x] = "water"
    observed["terrain"] = terrain
    # Never send either side's exact contact history to the AI planner.
    # Planned P1 scouting may use *own* stale sightings only after tests.
    observed.erase("explored")
    observed.erase("contacts")
    return observed

func _ordered_equal(a:Variant,b:Variant)->bool:
    if typeof(a)!=typeof(b):
        return false
    if a is Dictionary:
        if a.keys()!=b.keys():
            return false
        for key in a:
            if not _ordered_equal(a[key],b[key]):
                return false
        return true
    if a is Array:
        if a.size()!=b.size():
            return false
        for index in range(a.size()):
            if not _ordered_equal(a[index],b[index]):
                return false
        return true
    return a==b

func _observation_fixture(dims:Vector2i,side:int,fog:bool,layout:String)->Dictionary:
    var terrain:Array=[]
    for y in range(dims.y):
        var row:Array=[]
        row.resize(dims.x)
        row.fill("plain")
        terrain.append(row)
    var count:int=48 if dims.x==10 else (128 if dims.x==24 else 256)
    var army:Array=[]
    if layout!="dense":
        var own:Dictionary=Roles.make_unit("own",side,Vector2i(0 if side==0 else dims.x-1,0),"line")
        own["vision"]=1
        army.append(own)
    for y in range(dims.y):
        for x in range(dims.x):
            if army.size()>=count:
                break
            if layout!="dense" and x<4:
                continue
            var id:int=army.size()
            var cell:=Vector2i(x if side==0 else dims.x-1-x,y)
            var owner:int=(id+side)%2 if layout=="dense" else 1-side
            army.append(Roles.make_unit("unit-%d"%id,owner,cell,["line","scout","artillery"][id%3]))
        if army.size()>=count:
            break
    assert(army.size()==count)
    var state:Dictionary=Session.start(army,terrain,side,fog,true,true,false,false,"rain",true)
    assert(state.has("economy") and state.has("control"))
    if layout=="zero_sight":
        state["units"][0]["hp"]=0
    for unit in state["units"]:
        unit["extension"]={"array":[{"value":unit["id"]},[1,2,3]]}
    state["extension"]={"items":[{"values":[1,2,3]}]}
    return state

func _enemies_near_owned_sites(state:Dictionary,side:int)->int:
    var seen:=0
    for unit in state["units"]:
        if unit["faction"]==side:
            continue
        for site in state["economy"]["sites"]:
            if site.get("owner",-1)==side:
                var d:Vector2i=unit["pos"]-site["pos"]
                if absi(d.x)+absi(d.y)<=Vision.SITE_VISION_RADIUS:
                    seen+=1
                    break
    return seen

func _assert_observation_isolated(state:Dictionary,actual:Dictionary,expected:Dictionary)->void:
    var frozen:Dictionary=state.duplicate(true)
    assert(_ordered_equal(actual,expected))
    if actual.is_empty():
        return
    var expected_frozen:Dictionary=expected.duplicate(true)
    if not actual["units"].is_empty() and actual["units"][0] is Dictionary:
        actual["units"][0]["extension"]["array"][0]["value"]="changed"
    if not actual["terrain"].is_empty() and actual["terrain"][0] is Array and not actual["terrain"][0].is_empty():
        actual["terrain"][0][0]="water"
    actual["economy"]["credits"][0]=98765
    actual["control"]["nodes"][0]["owner"]=99
    actual["extension"]["items"][0]["values"].append(99)
    if actual.has("camps") and not actual["camps"].is_empty():
        actual["camps"][0]["hp"]=0
    if actual.has("explored"):
        actual["explored"].clear()
    if actual.has("contacts"):
        actual["contacts"].clear()
    assert(state==frozen and expected==expected_frozen)

func _check_observation_copy_parity()->void:
    var checked:=0
    var rejected:=0
    var measured:=0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        for side in [0,1]:
            for fog in [false,true]:
                for layout in ["dense","sparse","zero_sight"]:
                    var base:Dictionary=_observation_fixture(dims,side,fog,layout)
                    for variant in ["normal","histories","malformed","invalid_board"]:
                        var state:Dictionary=base.duplicate(true)
                        if variant=="histories":
                            state["explored"]={"0":[],"1":[]}
                            state["contacts"]={"0":{},"1":{}}
                            for y in range(dims.y):
                                for x in range(dims.x):
                                    state["explored"][str((x+y)%2)].append(Vector2i(x,y))
                            for unit in state["units"]:
                                state["contacts"][str(1-unit["faction"])][unit["id"]]=unit["pos"]
                            state["camps"]=[
                                {"kind":"reconocimiento","owner":side,"hp":3,"max_hp":3,"vision":2,"pos":Vector2i(1 if side==0 else dims.x-2,dims.y-1)},
                                {"kind":"reconocimiento","owner":1-side,"hp":3,"max_hp":3,"vision":2,"pos":Vector2i(dims.x-2 if side==0 else 1,dims.y-1)}]
                        elif variant=="malformed":
                            state["explored"]={"0":[Vector2i(-1,0),null],"1":"bad"}
                            state["contacts"]={"0":{"bad":null},"1":[]}
                            state["units"].append({"id":"invalid","faction":"1","hp":99,"pos":Vector2i.ZERO})
                            state["camps"]=[null,{"kind":"reconocimiento","pos":Vector2i.ZERO}]
                        elif variant=="invalid_board":
                            state["terrain"][0].resize(1)
                        var before:Dictionary=state.duplicate(true)
                        var expected:Dictionary=_observed_full_copy_reference(state,side)
                        var actual:Dictionary=Vision.observed_state(state,side)
                        assert(state==before)
                        if fog:
                            assert(not actual.has("explored") and not actual.has("contacts"))
                        if fog and layout=="sparse" and variant=="normal":
                            # The vision-1 corner unit sees no enemy; since
                            # #1857 F2 owned economy sites also give sight
                            # (open plain, so only distance matters).
                            assert(actual["units"].size()==1+_enemies_near_owned_sites(state,side))
                        if fog and layout=="zero_sight" and variant=="normal":
                            # A dead unit gives no sight; owned sites still do.
                            assert(actual["units"].size()==1+_enemies_near_owned_sites(state,side) and actual["units"][0]["hp"]==0)
                        _assert_observation_isolated(state,actual,expected)
                        assert(state==before)
                        checked+=1
                var bad_base:Dictionary=_observation_fixture(dims,side,fog,"sparse")
                for key in ["units","economy","control"]:
                    var bad:Dictionary=bad_base.duplicate(true)
                    bad[key]=null
                    assert(Vision.observed_state(bad,side)==_observed_full_copy_reference(bad,side))
                    assert(Vision.observed_state(bad,side).is_empty())
                    rejected+=1
        for layout in ["dense","sparse"]:
            var state:Dictionary=_observation_fixture(dims,0,true,layout)
            var before:Dictionary=state.duplicate(true)
            var expected:Dictionary=_observed_full_copy_reference(state,0)
            var reference:Array[float]=[]
            var filtered:Array[float]=[]
            for sample in range(8):
                var ticks:=[0,0]
                for arm in ([0,1,1,0] if sample%2==0 else [1,0,0,1]):
                    var began:int=Time.get_ticks_usec()
                    var actual:Dictionary=Vision.observed_state(state,0) if arm==1 else _observed_full_copy_reference(state,0)
                    ticks[arm]+=Time.get_ticks_usec()-began
                    assert(_ordered_equal(actual,expected))
                reference.append(ticks[0]/2.0)
                filtered.append(ticks[1]/2.0)
                measured+=1
            reference.sort()
            filtered.sort()
            assert(state==before)
            print("OBSERVATION_COPY_AB "+JSON.stringify({"map":"%dx%d"%[dims.x,dims.y],"layout":layout,
                "units":state["units"].size(),"retained":expected["units"].size(),"samples":8,"order":"ABBA/BAAB",
                "reference_median_us":(reference[3]+reference[4])/2.0,
                "filtered_median_us":(filtered[3]+filtered[4])/2.0,
                "reference_p95_us":reference[7],"filtered_p95_us":filtered[7]}))
    assert(checked==144 and rejected==36 and measured==48)
    print("PASS fog filtered observation copy: 144 exact ordered projections, 36 malformed collection denials, deep isolation and 48 paired samples")
