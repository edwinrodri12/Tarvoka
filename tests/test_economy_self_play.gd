extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Relays = preload("res://scripts/core/RelayControl.gd")

func _initialize() -> void:
    var finished := 0
    var purchases := 0
    var captured := 0
    var credits_spent := 0
    var turns_total := 0
    var first_wins := 0
    var replayed := 0
    var restored := 0
    var symmetric_results := [0,0]
    var training_results := [0,0]
    var start: int = Time.get_ticks_msec()
    for map_id in range(3):
        for first in [0,1]:
            for fog in [false,true]:
                for symmetric in [false,true]:
                    var played: Dictionary = _battle(map_id,first,fog,symmetric)
                    assert(played["winner"] in [0,1])
                    assert(played["purchases"] >= 1)
                    finished += 1
                    purchases += int(played["purchases"])
                    captured += int(played["captured"])
                    credits_spent += int(played["spent"])
                    replayed += int(played["replayed"])
                    restored += int(played["restored"])
                    turns_total += int(played["turns"])
                    if int(played["winner"]) == first:
                        first_wins += 1
                    var counts: Array = symmetric_results if symmetric else training_results
                    counts[int(played["winner"])] += 1
                    print("ECONOMY SELFPLAY map=%d fog=%s symmetric=%s first=%d winner=%d turns=%d buys=%d captures=%d spent=%d" % [
                        map_id,str(fog),str(symmetric),first,int(played["winner"]),int(played["turns"]),
                        int(played["purchases"]),int(played["captured"]),int(played["spent"])
                    ])
    assert(finished == 24 and purchases >= 24 and credits_spent > 0)
    print("ECONOMY BALANCE matches=%d first_wins=%d second_wins=%d produced=%d captures=%d spent=%d avg_turns=%.2f elapsed_ms=%d" % [
        finished,first_wins,finished-first_wins,purchases,captured,credits_spent,
        float(turns_total)/float(finished),Time.get_ticks_msec()-start
    ])
    print("ECONOMY MATRIX training_wins=%s symmetric_wins=%s" % [str(training_results),str(symmetric_results)])
    assert(replayed >= purchases and restored == 24)
    print("ECONOMY REPLAY actions=%d live_purchase_restores=%d" % [replayed,restored])
    print("PASS economy AI self-play: 24 full games, legal city capture and budgeted reinforcement, fair fog")
    quit(0)

static func _battle(map_id: int, first: int, fog: bool, symmetric: bool, controls: Dictionary = {}) -> Dictionary:
    var relay_mode: bool = bool(controls.get("relay",true))
    var opening: bool = bool(controls.get("opening",false))
    var seed: int = int(controls.get("seed",0))
    var terrain: Array = Scenarios.seeded_terrain(seed) if seed > 0 else Scenarios.terrain(map_id)
    var state: Dictionary = Session.start(Roles.experimental_armies(symmetric),terrain,first,fog,relay_mode,true,false,opening)
    assert(not state.get("economy",{}).is_empty())
    assert(not relay_mode or state.has("control"))
    # Experimental initial-state interventions only. No production rules,
    # income cadence, authority, UI, or save format are modified.
    var opening_limit: int = int(controls.get("opening_limit",3))
    if opening:
        assert(opening_limit >= 1 and opening_limit <= 3)
        state["opening"]["limit"] = opening_limit
    var reply_credit: int = int(controls.get("reply_credit",0))
    assert(reply_credit >= 0 and reply_credit <= 300)
    state["economy"]["credits"][1-first] += reply_credit
    assert(Economy.valid(state["economy"],terrain))
    var policy: String = str(controls.get("policy","baseline"))
    assert(policy in ["baseline","both","first","second"])
    var first_round: Dictionary = {}
    var action_counts := {"move":0,"attack":0,"produce":0}
    var decision_us: Array[int] = []
    # Test-only intervention: same two legacy nodes, only scoring changes.
    # Do not use modern mode (which also changes the number of objectives).
    if bool(controls.get("round_scoring",false)):
        assert(relay_mode)
        state["control"]["fair_round"] = true
        state["control"]["first_faction"] = first
        state["control"]["round_scoring"] = true
        assert(Relays.valid(state["control"],state["terrain"]))
    # Isolate classic geometry from scoring and target. Never edit the
    # actual map generator or standard RelayControl.create implementation.
    var layout: String = str(controls.get("relay_layout","diagonal"))
    var target_score: int = int(controls.get("relay_target",Relays.DEFAULT_TARGET))
    assert(layout in ["diagonal","top","bottom","four"])
    if layout != "diagonal":
        assert(relay_mode and opening)
        var locations: Array = []
        match layout:
            "top":
                locations = [Vector2i(4,2),Vector2i(5,2)]
            "bottom":
                locations = [Vector2i(4,5),Vector2i(5,5)]
            "four":
                locations = [Vector2i(4,2),Vector2i(5,2),Vector2i(4,5),Vector2i(5,5)]
        var nodes: Array = []
        for cell in locations:
            nodes.append({"pos":cell,"owner":-1})
        state["control"]["nodes"] = nodes
        assert(target_score in [5,10] and (layout=="four" or target_score==5))
        state["control"]["target"] = target_score
        assert(Relays.valid(state["control"],terrain))
        assert(Codec.decode(Codec.encode(state)) == state)
    var initial_sha: String = Codec.encode(state).sha256_text()
    var first_orders := 0
    var stop := "phase_cap"
    var total_purchases := 0
    var total_captures := 0
    var credits_spent := 0
    var turns := 0
    var idle_turns := 0
    var replayed := 0
    var restored := 0
    for phase in range(int(controls.get("phase_limit",90))):
        if int(state["winner"]) != -1:
            break
        var phase_side: int = int(state["faction"])
        var phase_actions := 0
        var used_producers: Dictionary = {}
        var budget: int = state["units"].size()*2 + state["economy"]["sites"].size()
        for action_index in range(budget+1):
            var old: Dictionary = state.duplicate(true)
            var seen: Dictionary = Visibility.visible_cells(state,phase_side) if fog else {}
            var urgency: bool = policy == "both" or (policy == "first" and phase_side == first) or (policy == "second" and phase_side != first)
            var options: Dictionary = {"relay_urgency":true} if urgency else {}
            var started_us: int = Time.get_ticks_usec()
            var result: Dictionary = AI.step(state,options)
            decision_us.append(Time.get_ticks_usec()-started_us)
            assert(old == state)
            if not result.get("valid",false):
                break
            var next: Dictionary = result["state"]
            assert(int(next["winner"]) in [-1,0,1])
            assert(next["economy"]["turn"] == old["economy"]["turn"])
            assert(Economy.valid(next["economy"],next["terrain"]))
            assert(not Codec.encode(next).is_empty())
            var replay: Dictionary = {}
            var next_credits: Array = next["economy"]["credits"]
            assert(int(next_credits[0]) >= 0 and int(next_credits[1]) >= 0)
            assert(next_credits[1-phase_side] == old["economy"]["credits"][1-phase_side])
            for i in range(old["economy"]["sites"].size()):
                assert(next["economy"]["sites"][i]["owner"] == old["economy"]["sites"][i]["owner"])
            var action_name: String = str(result.get("action",""))
            assert(action_counts.has(action_name))
            action_counts[action_name] += 1
            match action_name:
                "move":
                    replay = Session.move(old,str(result["unit_id"]),result["destination"])
                    assert(next["economy"] == old["economy"])
                    if fog:
                        assert(seen.has(result["destination"]))
                    assert(next["units"].size() == old["units"].size())
                "attack":
                    replay = Session.attack(old,str(result["attacker_id"]),str(result["defender_id"]))
                    assert(next["economy"] == old["economy"])
                    # A normal shot can now damage TWO units: defender
                    # and attacking platform struck by a legal single counter.
                    var damaged_ids: Array[String] = []
                    for i in range(old["units"].size()):
                        if int(next["units"][i]["hp"]) < int(old["units"][i]["hp"]):
                            damaged_ids.append(str(old["units"][i]["id"]))
                            if fog:
                                assert(seen.has(old["units"][i]["pos"]))
                    var answer_damage: int = int(result.get("counter_damage",0))
                    assert(damaged_ids.size() == (2 if answer_damage > 0 else 1))
                    assert(str(result.get("defender_id","")) in damaged_ids)
                    if answer_damage > 0:
                        assert(str(result.get("attacker_id","")) in damaged_ids)
                        for i in range(old["units"].size()):
                            if str(old["units"][i]["id"]) == str(result["attacker_id"]):
                                assert(int(old["units"][i]["hp"])-int(next["units"][i]["hp"]) == answer_damage)
                "produce":
                    var price: int = int(result["cost"])
                    var factory: Vector2i = result["factory"]
                    assert(not used_producers.has(factory))
                    used_producers[factory] = true
                    assert(Economy.site_at(old["economy"],factory)["owner"] == phase_side)
                    assert(Economy.site_at(next["economy"],factory)["produced_turn"] == old["economy"]["turn"])
                    replay = Session.purchase(old,factory,str(result["role"]))
                    assert(next["units"].size() == old["units"].size()+1)
                    assert(price == Economy.cost(str(result["role"])))
                    assert(int(next["economy"]["credits"][phase_side]) == int(old["economy"]["credits"][phase_side])-price)
                    var recruit: Dictionary = next["units"].back()
                    assert(recruit["role"] == result["role"] and recruit["acted"] and recruit["moved"])
                    assert(recruit["faction"] == phase_side and recruit["pos"] == result["factory"])
                    credits_spent += price
                    total_purchases += 1
                _:
                    assert(false)
            assert(replay.get("valid",false) and replay["state"] == next)
            replayed += 1
            state = next
            # Restore immediately after the first purchase: produced_turn,
            # acted/moved flags and treasury must survive within a live phase.
            if restored == 0 and result.get("action","") == "produce" and int(state["winner"]) == -1:
                var encoded: String = Codec.encode(state)
                var loaded: Dictionary = Codec.decode(encoded)
                assert(loaded == state)
                assert(AI.step(loaded,options) == AI.step(state,options))
                state = loaded
                restored += 1
            phase_actions += 1
            if phase == 0:
                first_orders += 1
            assert(phase_actions <= budget)
            if int(state["winner"]) != -1:
                break
        if int(state["winner"]) != -1:
            break
        idle_turns = idle_turns+1 if phase_actions == 0 else 0
        if idle_turns >= 5:
            stop = "idle"
            print("ECONOMY STALEMATE map=%d first=%d fog=%s phase=%d units=%s money=%s" % [
                map_id,first,str(fog),phase,str(state["units"]),str(state["economy"]["credits"])
            ])
            break
        var old_credits: Array = state["economy"]["credits"].duplicate()
        var old_sites: Array = state["economy"]["sites"].duplicate(true)
        var ended: Dictionary = Session.end_turn(state)
        assert(ended["valid"])
        var next: Dictionary = ended["state"]
        assert(Economy.valid(next["economy"],next["terrain"]))
        assert(next["economy"]["turn"] == state["economy"]["turn"]+1)
        for i in range(old_sites.size()):
            var old_site: Dictionary = old_sites[i]
            var new_site: Dictionary = next["economy"]["sites"][i]
            var owner: int = int(old_site["owner"])
            for unit in state["units"]:
                if int(unit["faction"]) == phase_side and unit["pos"] == old_site["pos"] and Economy.can_capture(unit):
                    owner = phase_side
                    break
            assert(int(new_site["owner"]) == owner)
            # Cities intentionally have no production cadence field.
            assert(new_site.has("produced_turn") == old_site.has("produced_turn"))
            assert(new_site.get("produced_turn",-1) == old_site.get("produced_turn",-1))
            if int(old_site["owner"]) != owner:
                total_captures += 1
        if int(next["winner"]) == -1:
            var new_side: int = 1-phase_side
            assert(int(next["faction"]) == new_side)
            assert(int(next["economy"]["credits"][phase_side]) == int(old_credits[phase_side]))
            assert(int(next["economy"]["credits"][new_side]) == mini(Economy.MAX_CREDITS,int(old_credits[new_side])+Economy.income_for(next["economy"],new_side)))
        assert(not Codec.encode(next).is_empty())
        state = next
        turns += 1
        if phase == 1:
            first_round = _initiative_snapshot(state)
    if int(state["winner"]) == -1:
        print("ECONOMY UNFINISHED map=%d first=%d fog=%s turns=%d buys=%d captures=%d state=%s" % [
            map_id,first,str(fog),turns,total_purchases,total_captures,str(state["economy"])
        ])
    var encoded_final: String = Codec.encode(state)
    assert(Codec.decode(encoded_final) == state)
    var winner: int = int(state["winner"])
    if winner in [0,1]:
        stop = "relay" if state.has("control") and Relays.score_winner(state["control"]) == winner else "elimination"
    decision_us.sort()
    var p95: int = decision_us[clampi(ceili(decision_us.size()*0.95)-1,0,decision_us.size()-1)] if not decision_us.is_empty() else 0
    return {"relay_layout":layout,"relay_target":target_score if relay_mode else 0,"relay_count":state.get("control",{}).get("nodes",[]).size(),"first_round":first_round,"final_snapshot":_initiative_snapshot(state),"action_counts":action_counts,"decision_count":decision_us.size(),"decision_p95_us":p95,"winner":winner,"turns":turns,"purchases":total_purchases,"captured":total_captures,"spent":credits_spent,"replayed":replayed,"restored":restored,"stop":stop,"first_orders":first_orders,"scores":state.get("control",{}).get("scores",[]),"initial_sha256":initial_sha,"final_sha256":encoded_final.sha256_text()}

# Full-state instrumentation is strictly offline QA; never passed to AI.
static func _initiative_snapshot(state: Dictionary) -> Dictionary:
    var alive := [0,0]
    var hp := [0,0]
    var cities := [0,0]
    var relays := [0,0]
    for unit in state["units"]:
        if int(unit["hp"]) > 0:
            var side: int = int(unit["faction"])
            alive[side] += 1
            hp[side] += int(unit["hp"])
    for site in state["economy"]["sites"]:
        if site["kind"] == "city" and int(site["owner"]) in [0,1]:
            cities[int(site["owner"])] += 1
    for node in state.get("control",{}).get("nodes",[]):
        if int(node["owner"]) in [0,1]:
            relays[int(node["owner"])] += 1
    return {"alive":alive,"hp":hp,"cities":cities,"relays":relays,"credits":state["economy"]["credits"].duplicate(),"scores":state.get("control",{}).get("scores",[]).duplicate()}
