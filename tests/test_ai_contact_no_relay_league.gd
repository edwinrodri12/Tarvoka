extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Save = preload("res://scripts/core/SaveCodec.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")

func _initialize() -> void:
    call_deferred("_run")

func _army(dims: Vector2i, terrain: Array, formation: int) -> Array:
    var result: Array = []
    var center := Vector2i(dims.x/2,dims.y/2)
    var formations: Array = [
        [["line",-2,-2],["tank",-2,0],["scout",-2,2],["spg",-3,-1],["ifv",-3,1]],
        [["assault",-2,-2],["ifv",-2,0],["engineer",-2,2],["artillery",-3,-1],["piercer",-3,1]],
        [["line",-2,-2],["tank",-2,0],["scout",-2,2],["mobile_aa",-3,-1],["fighter",-3,1]]]
    for side in [0,1]:
        for spec in formations[formation]:
            var cell := center+Vector2i(int(spec[1]),int(spec[2]))
            if side == 1:
                cell.x = dims.x-1-cell.x
            # Starting platforms are always legal. Only the formation tiles
            # are normalized; the surrounding generated topology remains.
            if terrain[cell.y][cell.x] == "water":
                terrain[cell.y][cell.x] = "plain"
            result.append(Roles.make_unit("%d_%s" % [side,spec[0]],side,cell,str(spec[0])))
    return result

func _replay(before: Dictionary, action: Dictionary) -> void:
    var expected: Dictionary = {}
    match str(action["action"]):
        "move":
            expected = Session.move(before,str(action["unit_id"]),action["destination"])
        "attack":
            assert(not Visibility.enabled(before) or Visibility.is_unit_visible(before,int(before["faction"]),str(action["defender_id"])))
            expected = Session.attack(before,str(action["attacker_id"]),str(action["defender_id"]))
        "produce":
            expected = Session.purchase(before,action["factory"],str(action["role"]))
        "resupply":
            expected = Session.resupply(before,str(action["unit_id"]))
        _:
            assert(false,"Unrecognized order")
    assert(expected.get("valid",false))
    assert(expected["state"] == action["state"],"AI order differs from authoritative engine")

func _play(map_id: int, fog: bool, first: int, adapted: int, controls: Dictionary = {}) -> Dictionary:
    # Identical initial resources and army in each policy-swapped pair.
    var dims: Vector2i = controls.get("dims",Vector2i(10,8))
    var seed: int = int(controls.get("seed",0))
    var weather: String = str(controls.get("weather","clear"))
    var terrain: Array = Scenarios.seeded_terrain(seed,dims) if seed > 0 else Scenarios.terrain(map_id,dims)
    assert(Rules.valid_terrain(terrain))
    var army: Array = _army(dims,terrain,int(controls["formation"]))
    var state: Dictionary = Session.start(army,terrain,first,fog,false,true,true,bool(controls.get("balanced",false)),weather)
    assert(state.has("economy") and not state.has("control"))
    if seed > 0:
        state["map_seed"] = seed
    var initial: String = Save.encode(state)
    assert(not initial.is_empty())
    var opening_trace: Array = []
    var phases := 0
    var actions := 0
    var retreats := [0,0]
    var attacks := [0,0]
    var idle_phases := 0
    var cpu_us := [0,0]
    var stop := "phase_cap"
    var max_step_us := [0,0]
    var purchases := [0,0]
    var spend := [0,0]
    var focus_orders := [0,0]
    var capture_redirects := [0,0]
    var urban_orders := [0,0]
    var city_captures := [0,0]
    var producer_captures := [0,0]
    var kills := [0,0]
    var damage := [0,0]
    for phase in range(int(controls.get("phase_limit",40))):
        if int(state["winner"]) != -1:
            break
        var side: int = int(state["faction"])
        var budget: int = state["units"].size()*2 + state.get("economy",{}).get("sites",[]).size()
        var count := 0
        for step in range(budget):
            var immutable: Dictionary = state.duplicate(true)
            var started: int = Time.get_ticks_usec()
            var action: Dictionary = AI.step(state,{"coordinate_fire":controls["policy"] == "focus" and side == adapted,"protect_capturers":controls["policy"] == "capture" and side == adapted})
            var duration: int = Time.get_ticks_usec()-started
            cpu_us[side] += duration
            max_step_us[side] = maxi(max_step_us[side],duration)
            assert(state == immutable)
            if not action.get("valid",false):
                break
            _replay(state,action)
            if action.get("reason","") in ["capture_city","capture_factory"]:
                urban_orders[side] += 1
                if controls["policy"] == "capture" and side == adapted:
                    var ordinary: Dictionary = AI.step(state)
                    assert(state == immutable)
                    if not ordinary.get("valid",false) or ordinary.get("unit_id","") != action["unit_id"] or ordinary.get("destination") != action["destination"]:
                        capture_redirects[side] += 1
            if action.get("reason","") == "coordinated_fire":
                assert(side == adapted and controls["policy"] == "focus")
                focus_orders[side] += 1
            if action["action"] == "attack":
                for before_unit in state["units"]:
                    if before_unit["id"] != action["defender_id"]:
                        continue
                    for after_unit in action["state"]["units"]:
                        if after_unit["id"] == before_unit["id"]:
                            damage[side] += maxi(0,int(before_unit["hp"])-int(after_unit["hp"]))
                            kills[side] += int(int(before_unit["hp"]) > 0 and int(after_unit["hp"]) == 0)
            if action["action"] == "produce":
                purchases[side] += 1
                spend[side] += int(action["cost"])
            state = action["state"]
            count += 1
            actions += 1
            if action.get("reason","") == "retreat":
                retreats[side] += 1
            if action["action"] == "attack":
                attacks[side] += 1
            if int(state["winner"]) != -1:
                break
        phases += 1
        if int(state["winner"]) != -1:
            break
        idle_phases = idle_phases+1 if count == 0 else 0
        if idle_phases >= 4:
            stop = "idle"
            break
        var previous_owners: Dictionary = {}
        for site in state["economy"]["sites"]:
            previous_owners[site["pos"]] = int(site["owner"])
        var ended: Dictionary = Session.end_turn(state)
        assert(ended.get("valid",false))
        state = ended["state"]
        for site in state["economy"]["sites"]:
            var owner: int = int(site["owner"])
            if owner in [0,1] and previous_owners[site["pos"]] != owner:
                if site["kind"] == "city":
                    city_captures[owner] += 1
                else:
                    producer_captures[owner] += 1
        if phases <= 4:
            var hp := [0,0]
            var live := [0,0]
            var cities := [0,0]
            var producers := [0,0]
            for unit in state["units"]:
                if int(unit["hp"]) > 0:
                    hp[int(unit["faction"])] += int(unit["hp"])
                    live[int(unit["faction"])] += 1
            for site in state["economy"]["sites"]:
                var owner: int = site["owner"]
                if owner in [0,1]:
                    if site["kind"] == "city":
                        cities[owner] += 1
                    else:
                        producers[owner] += 1
            opening_trace.append({"phase":phases,"side":side,"orders":count,"hp":hp,"live":live,"cities":cities,"producers":producers,"credits":state["economy"]["credits"].duplicate(),"purchases":purchases.duplicate()})
    var winner: int = int(state["winner"])
    if winner != -1:
        stop = "victory"
    var saved: String = Save.encode(state)
    assert(not saved.is_empty() and Save.decode(saved) == state)
    return {"map":map_id,"dims":"%dx%d" % [dims.x,dims.y],"seed":seed,"weather":weather,"fog":fog,"first":first,"adapted_side":adapted,
        "initial_sha256":initial.sha256_text(),"final_sha256":saved.sha256_text(),
        "winner":winner,"outcome":"censored" if winner == -1 else ("adapted_win" if winner == adapted else "baseline_win"),
        "stop":stop,"phases":phases,"actions":actions,"retreats":retreats,
        "attacks":attacks,"cpu_us":cpu_us,"max_step_us":max_step_us,"purchases":purchases,"spend":spend,"policy":controls["policy"],"focus_orders":focus_orders,"capture_redirects":capture_redirects,"urban_orders":urban_orders,"city_captures":city_captures,"producer_captures":producer_captures,"kills":kills,"damage":damage,"opening_trace":opening_trace}

func _run() -> void:
    var fixture: String = OS.get_environment("TARVOKA_CONTACT_NO_RELAY_FIXTURE")
    var policy: String = OS.get_environment("TARVOKA_CONTACT_NO_RELAY_POLICY")
    assert(policy in ["focus","capture"])
    var controls: Dictionary = {}
    var maps: Array = [0]
    match fixture:
        "compact_new":
            maps = [0]
            controls = {"dims":Vector2i(10,8),"seed":92841,"weather":"clear","balanced":true,"phase_limit":24,"formation":0}
        "medium_new":
            maps = [0]
            controls = {"dims":Vector2i(24,18),"seed":92842,"weather":"rain","balanced":true,"phase_limit":24,"formation":1}
        "large_new":
            maps = [0]
            controls = {"dims":Vector2i(40,30),"seed":92843,"weather":"snow","balanced":true,"phase_limit":24,"formation":2}
        _:
            assert(false,"Unknown fixture")
    controls["policy"] = policy
    var totals := {"adapted_win":0,"baseline_win":0,"censored":0}
    var pairs := {"sweep_adapted":0,"sweep_baseline":0,"split":0,"censored":0}
    var matches := 0
    for map_id in maps:
        for fog in [false,true]:
            for first in [0,1]:
                var pair: Array = []
                for adapted in [0,1]:
                    var result: Dictionary = _play(map_id,fog,first,adapted,controls)
                    result["fixture"] = fixture
                    totals[result["outcome"]] += 1
                    pair.append(result)
                    matches += 1
                    print("AI_CONTACT_NO_RELAY " + JSON.stringify(result))
                assert(pair[0]["initial_sha256"] == pair[1]["initial_sha256"])
                if pair[0]["outcome"] == "censored" or pair[1]["outcome"] == "censored":
                    pairs["censored"] += 1
                elif pair[0]["outcome"] == pair[1]["outcome"]:
                    pairs["sweep_adapted" if pair[0]["outcome"] == "adapted_win" else "sweep_baseline"] += 1
                else:
                    pairs["split"] += 1
    assert(matches == maps.size()*8)
    print("AI_CONTACT_NO_RELAY_TOTAL " + JSON.stringify({"fixture":fixture,"games":totals,"pairs":pairs}))
    print("PASS contact no-relay league: %d paired games, authoritative replay and save parity" % matches)
    quit(0)
