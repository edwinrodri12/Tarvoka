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

# An order may only cancel a capture in progress (its infantry left or fell);
# owners, money and everything else in the ledger must stay the same.
static func _only_drops_captures(before: Dictionary, after: Dictionary) -> bool:
    var expected: Dictionary = before.duplicate(true)
    for i in range(expected["sites"].size()):
        if not after["sites"][i].has("capture"):
            expected["sites"][i].erase("capture")
    return expected == after

static func _battle(map_id: int, first: int, fog: bool, symmetric: bool, controls: Dictionary = {}) -> Dictionary:
    var relay_mode: bool = bool(controls.get("relay",true))
    var opening: bool = bool(controls.get("opening",false))
    var seed_value := int(controls.get("seed",0))
    var terrain := Scenarios.seeded_terrain(seed_value) if seed_value else Scenarios.terrain(map_id)
    var state: Dictionary = Session.start(Roles.experimental_armies(symmetric),terrain,first,fog,relay_mode,true,false,opening)
    if seed_value:
        assert(Scenarios.seeded_template(seed_value)==map_id)
        state["map_seed"] = seed_value
        assert(Codec.decode(Codec.encode(state))==state)
    # Test-only intervention: same two legacy nodes, only scoring changes.
    # Do not use modern mode (which also changes the number of objectives).
    if bool(controls.get("round_scoring",false)):
        assert(relay_mode)
        state["control"]["fair_round"] = true
        state["control"]["first_faction"] = first
        state["control"]["round_scoring"] = true
        assert(Relays.valid(state["control"],state["terrain"]))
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
            var result: Dictionary = AI.step(state)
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
            match str(result.get("action","")):
                "move":
                    replay = Session.move(old,str(result["unit_id"]),result["destination"])
                    assert(_only_drops_captures(old["economy"],next["economy"]))
                    if fog:
                        assert(seen.has(result["destination"]))
                    assert(next["units"].size() == old["units"].size())
                "attack":
                    replay = Session.attack(old,str(result["attacker_id"]),str(result["defender_id"]))
                    assert(_only_drops_captures(old["economy"],next["economy"]))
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
                assert(AI.step(loaded) == AI.step(state))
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
            # Capture by points (Edwin, 21-dic): the holder removes its
            # strength from what its own progress left; owner at zero.
            for unit in state["units"]:
                if owner != phase_side and int(unit["faction"]) == phase_side and unit["pos"] == old_site["pos"] and Economy.can_capture(unit):
                    var left: int = Economy.CAPTURE_POINTS
                    if old_site.has("capture") and str(old_site["capture"]["unit"]) == str(unit["id"]):
                        left = int(old_site["capture"]["left"])
                    if left - Economy.capture_strength(unit) <= 0:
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
    if int(state["winner"]) == -1:
        print("ECONOMY UNFINISHED map=%d first=%d fog=%s turns=%d buys=%d captures=%d state=%s" % [
            map_id,first,str(fog),turns,total_purchases,total_captures,str(state["economy"])
        ])
    var encoded_final: String = Codec.encode(state)
    assert(Codec.decode(encoded_final) == state)
    var winner: int = int(state["winner"])
    if winner in [0,1]:
        stop = "relay" if state.has("control") and Relays.score_winner(state["control"]) == winner else "elimination"
    return {"winner":winner,"turns":turns,"purchases":total_purchases,"captured":total_captures,"spent":credits_spent,"replayed":replayed,"restored":restored,"stop":stop,"first_orders":first_orders,"scores":state.get("control",{}).get("scores",[]),"initial_sha256":initial_sha,"final_sha256":encoded_final.sha256_text()}
