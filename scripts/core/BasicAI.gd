extends RefCounted
class_name TarvokaBasicAI

const Session = preload("res://scripts/core/BattleSession.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const SupplyNavigation = preload("res://scripts/core/SupplyNavigation.gd")
const BattleActions = preload("res://scripts/core/BattleActions.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const SupplyStrategy = preload("res://scripts/core/SupplyStrategy.gd")
const ObjectiveDirector = preload("res://scripts/core/AIObjectiveDirector.gd")
const Influence = preload("res://scripts/core/AIInfluence.gd")
const FocusFire = preload("res://scripts/core/AIFocusFire.gd")
const Composition = preload("res://scripts/core/AIComposition.gd")

# Tactical AI v2: bounded, deterministic, scene-independent and rule-compliant.
# Never changes the input state. One legal action at most per call.
# Fog decisions use only currently visible units and previously explored terrain.
static func step(state: Dictionary, options: Dictionary = {}) -> Dictionary:
    var idle := {"valid": false, "state": state.duplicate(true), "action": "none"}
    if not state.has("units") or not state["units"] is Array or not state.has("terrain"):
        return idle
    if int(state.get("winner", -1)) != -1 or not Opening.can_order(state):
        return idle
    var faction := int(state.get("faction", -1))
    if faction not in [0, 1]:
        return idle
    # Decide from the currently observable units; do not inspect hidden targets.
    var knowledge: Dictionary = Visibility.observed_state(state, faction)
    var friends: Array = []
    var enemies: Array = []
    var occupied: Array[Vector2i] = []
    for unit in knowledge["units"]:
        if not unit is Dictionary or not unit.get("pos") is Vector2i:
            return idle
        if int(unit.get("hp", 0)) <= 0:
            continue
        occupied.append(unit["pos"])
        if int(unit.get("faction", -1)) == faction:
            if not bool(unit.get("acted", true)):
                friends.append(unit)
        else:
            enemies.append(unit)
    if friends.is_empty():
        var only_recruits: Dictionary = _produce_reinforcements(state, knowledge, enemies, options)
        return only_recruits if only_recruits.get("valid",false) else idle
    # Compare equivalent unit roles and side-normalized positions, not the
    # artificial A..F vs U..Z names assigned to mirrored starting rosters.
    friends.sort_custom(func(a, b): return _unit_before(a, b))
    enemies.sort_custom(func(a, b): return _unit_before(a, b))

    # Focus fire deliberately: a lethal strike is more valuable than simply
    # attacking the lexicographically first enemy. Use the same damage engine.
    var best_hit: Dictionary = {}
    var hit_score := -999999
    for unit in friends:
        for enemy in enemies:
            if not Logistics.can_fire(unit) or not Turns.in_attack_range(unit, enemy):
                continue
            # Use the same exchange model as the combat action, but assume
            # the visible enemy MAY still have ammo/reaction. Never inspect
            # its private stock or readiness to make a planning decision.
            var preview: Dictionary = BattleActions.public_preview_exchange(unit, enemy, knowledge["terrain"],knowledge.get("economy",{}),knowledge["units"])
            if not preview.get("valid", false):
                continue
            var damage := int(preview["damage"])
            var score := damage * 12 - int(preview["counter_damage"]) * 9
            if int(preview["attacker_hp"]) <= 0 and not bool(preview["defeated"]):
                score -= 250
            if preview["defeated"]:
                score += 1000
            # Prefer the more dangerous enemy when damage/kill is otherwise equal.
            score += int(enemy.get("attack", 0)) * 2
            if score > hit_score:
                hit_score = score
                best_hit = {"unit_id": str(unit["id"]), "enemy_id": str(enemy["id"])}
    # Guaranteed eliminations always take precedence. Otherwise preserve a
    # critically wounded soldier if a visible enemy can defeat it next turn
    # and a genuinely safe, currently visible destination exists.
    if not best_hit.is_empty() and hit_score >= 1000:
        var finishing_hit: Dictionary = Session.attack(state, best_hit["unit_id"], best_hit["enemy_id"])
        if finishing_hit.get("valid", false):
            finishing_hit["action"] = "attack"
            return finishing_hit
    # Expendable missiles must not retreat to save their own HP when a legal
    # target is currently visible. They are deliberately spent on impact.
    var expendable_choice: Dictionary = {}
    var expendable_score := -999999
    for ally in friends:
        if str(ally.get("role", "")) not in BattleActions.ONE_WAY_ROLES or not Logistics.can_fire(ally):
            continue
        for enemy in enemies:
            if not Turns.in_attack_range(ally, enemy):
                continue
            var impact: Dictionary = Roles.resolve(ally, enemy)
            if not impact.get("valid", false):
                continue
            var score: int = int(impact["damage"]) * 10 + int(enemy.get("attack", 0))
            if score > expendable_score:
                expendable_score = score
                expendable_choice = {"unit_id":str(ally["id"]), "enemy_id":str(enemy["id"])}
    if not expendable_choice.is_empty():
        var spent: Dictionary = Session.attack(state, expendable_choice["unit_id"], expendable_choice["enemy_id"])
        if spent.get("valid", false):
            spent["action"] = "attack"
            return spent

    var withdrawal: Dictionary = _defensive_retreat(state, knowledge, friends, enemies, occupied, options)
    if withdrawal.get("valid", false):
        return withdrawal

    # Moving no longer spends an attack. Set up a guaranteed elimination
    # *this turn* before wasting that opportunity on a nonlethal hit or relay
    # race. Use only observed enemies and terrain known to this faction.
    var finish_setup: Dictionary = _advance_finishing_hit(state, knowledge, friends, enemies, occupied)
    if finish_setup.get("valid", false):
        return finish_setup

    # A two-shot plan can eliminate a dangerous target without an invented
    # combined attack. Replan after the first actual order resolves.
    if bool(options.get("coordinate_fire",false)):
        var focus: Dictionary = FocusFire.choose(knowledge,friends,enemies)
        if not focus.is_empty():
            var opening_hit: Dictionary = Session.attack(state,focus["unit_id"],focus["enemy_id"])
            if opening_hit.get("valid",false):
                opening_hit["action"] = "attack"
                opening_hit["reason"] = "coordinated_fire"
                opening_hit["followup_id"] = focus["followup_id"]
                return opening_hit

    if not best_hit.is_empty():
        var hit: Dictionary = Session.attack(state, best_hit["unit_id"], best_hit["enemy_id"])
        if hit.get("valid", false):
            hit["action"] = "attack"
            return hit

    # Compare actual legal recovery orders against replacing those units.
    # Prioritize stranded or disarmed veterans, then affordable efficient
    # partial refills. Field cargo is prepaid; no duplicate charge.
    var rearm: Dictionary = SupplyStrategy.best_resupply(state, knowledge, faction)
    if rearm.get("valid",false):
        var supply: Dictionary = Session.resupply(state, str(rearm["unit_id"]))
        if supply.get("valid",false):
            supply["action"] = "resupply"
            supply["reason"] = str(rearm["reason"])
            return supply

    # A nearby fuel-and-ammunition truck can move toward a stranded ally.
    # Its destination and route are computed on observed terrain only.
    for unit in friends:
        if str(unit.get("role", "")) != "logistics":
            continue
        var truck_plan: Dictionary = SupplyNavigation.plan_truck_delivery(state, knowledge, unit)
        if not truck_plan.get("valid",false):
            continue
        var truck_move: Dictionary = Session.move(state, str(unit["id"]), truck_plan["destination"])
        if truck_move.get("valid", false):
            truck_move["action"] = "move"
            truck_move["reason"] = "field_supply"
            truck_move["unit_id"] = str(unit["id"])
            truck_move["recipient_id"] = str(truck_plan["recipient_id"])
            truck_move["destination"] = truck_plan["destination"]
            return truck_move

    # When resources become critical, preserve the platform instead of
    # marching toward another enemy. Only known, friendly, reachable depots
    # qualify; the authoritative move still rechecks fog and occupancy.
    for unit in friends:
        var return_plan: Dictionary = SupplyNavigation.plan(state, knowledge, unit)
        if not return_plan.get("valid", false):
            continue
        var back: Dictionary = Session.move(state, str(unit["id"]), return_plan["destination"])
        if back.get("valid", false):
            back["action"] = "move"
            back["reason"] = "resupply_return"
            back["unit_id"] = str(unit["id"])
            back["destination"] = return_plan["destination"]
            back["supply_site"] = return_plan["site"]
            return back

    # Safeguard one already-owned, empty relay when an *observed* enemy can
    # legally take that tile on its next turn. This comes after lethal attacks
    # and danger-aware retreat, before chasing further objectives.
    var defense: Dictionary = _defend_relay(state, knowledge, friends, enemies, occupied)
    if defense.get("valid", false):
        return defense

    # Signal victory can be more urgent than another purchase or city.
    # Only public scores trigger the policy; observed ownership and legal
    # visible endpoints determine the actual move.
    if bool(options.get("relay_urgency",false)) and _relay_urgent(knowledge):
        var urgent: Dictionary = _urgent_relay_capture(state,knowledge,friends)
        if urgent.get("valid",false):
            return urgent
        # Commit a living ground occupant until end_turn awards its relay.
        # Higher-priority survival/combat/supply orders already ran.
        for ally in friends:
            if Domains.domain(ally) != Domains.GROUND:
                continue
            for node in knowledge["control"]["nodes"]:
                if node["pos"] == ally["pos"]:
                    ally["moved"] = true
                    break

    # Preserve a guard/scout that is ALREADY occupying an unclaimed site:
    # it will capture at phase end. This is a planner-only 'moved' marker
    # in the observed copy; the authoritative state remains unchanged.
    # Lethal attacks, survival retreats and urgent relay defense above
    # retain their normal priority before garrison commitment.
    if knowledge.has("economy"):
        for ally in friends:
            if not Economy.can_capture(ally) or not Turns.can_move(ally, faction):
                continue
            for site in knowledge["economy"]["sites"]:
                if site["pos"] == ally["pos"] and int(site.get("owner",-1)) != faction:
                    ally["moved"] = true
                    break

    # Cities are a longer-term source of reinforcements. Only guards/scouts
    # may occupy and capture an urban site; never infer unseen defenders.
    var urban_action: Dictionary = _capture_urban_site(state, knowledge, friends, occupied, options)
    if urban_action.get("valid", false):
        return urban_action
    var reinforcement: Dictionary = _produce_reinforcements(state, knowledge, enemies, options)
    if reinforcement.get("valid", false):
        return reinforcement

    # A blocked, affordable producer can be opened for a real purchase on
    # the next decision. Keep this experimental and below urgent combat,
    # supply, capture and already available production.
    if bool(options.get("clear_production",false)):
        var clearance: Dictionary = _clear_production_site(state,knowledge,friends)
        if clearance.get("valid",false):
            return clearance

    # A signal-relay match offers an alternative strategic objective.
    # Prioritize reaching a neutral or opposing relay after immediate combat.
    var objective_action: Dictionary = _advance_relay(state, knowledge, friends, occupied)
    if objective_action.get("valid", false):
        return objective_action
    if enemies.is_empty():
        return _reconnoiter(state, knowledge, friends, occupied) if Visibility.enabled(state) else idle

    # Pick the destination that meaningfully reduces route cost toward a
    # firing cell within this specific unit's attack range. Reverse Dijkstra
    # accounts for water and terrain
    # costs, unlike Manhattan pursuit that runs into impassable walls.
    var influence_enabled: bool = bool(options.get("tactical_influence",false))
    var best_risk: Dictionary = {}
    var best_score := -99999999
    var best_id := ""
    var best_cell := Vector2i(-1, -1)
    for unit in friends:
        if bool(unit.get("moved", false)):
            continue
        var blocked: Array[Vector2i] = _blocked_for(knowledge, unit)
        var reachable: Dictionary = _reachable_for(knowledge, unit)
        var route: Dictionary = _approach_costs(knowledge["terrain"], enemies, blocked, unit, Weather.from_state(knowledge))
        var from_route := int(route.get(unit["pos"], 999999))
        var from_direct := _closest_enemy_distance(unit["pos"], enemies)
        for y in range(Rules.map_size(knowledge["terrain"]).y):
            for x in range(Rules.map_size(knowledge["terrain"]).x):
                var cell := Vector2i(x, y)
                if cell == unit["pos"] or not reachable.has(cell):
                    continue
                var travel := int(reachable[cell])
                var score := -99999999
                if from_route < 999999 and route.has(cell):
                    var remaining := int(route[cell])
                    if remaining >= from_route:
                        continue
                    score = 100000 - remaining * 100 - travel
                elif from_route >= 999999:
                    # Fallback for disconnected battles. Approach the blockade,
                    # then hold instead of oscillating endlessly behind the wall.
                    var direct := _closest_enemy_distance(cell, enemies)
                    if direct >= from_direct:
                        continue
                    score = 0 - direct * 100 - travel
                if influence_enabled and score == -99999999:
                    continue
                var risk: Dictionary = Influence.assess(knowledge,unit,cell) if influence_enabled else {}
                score -= int(risk.get("penalty",0))
                if score > best_score or (score == best_score and _prefer_cell(cell,best_cell,faction)):
                    best_score = score
                    best_risk = risk
                    best_id = str(unit["id"])
                    best_cell = cell
    if not best_id.is_empty():
        var moved: Dictionary = Session.move(state, best_id, best_cell)
        if moved.get("valid", false):
            moved["action"] = "move"
            moved["unit_id"] = best_id
            moved["destination"] = best_cell
            if influence_enabled:
                moved["tactical_risk"] = best_risk
            return moved
    return idle

# Deterministic tie decisions must be invariant under horizontal
# reflection. Global 'lowest x' and insertion order previously meant that
# a path toward the center was favored on the left, but not on the right.
static func _side_x(pos: Vector2i, side: int) -> int:
    return pos.x if side == 0 else Rules.WIDTH - 1 - pos.x

static func _prefer_cell(candidate: Vector2i, previous: Vector2i, side: int) -> bool:
    if previous.x < 0:
        return true
    var forward: int = _side_x(candidate,side)
    var prior: int = _side_x(previous,side)
    if forward != prior:
        return forward > prior
    return candidate.y < previous.y

static func _unit_before(a: Dictionary, b: Dictionary) -> bool:
    var ar: String = str(a.get("role",""))
    var br: String = str(b.get("role",""))
    if ar != br:
        return ar < br
    var ax: int = _side_x(a["pos"], int(a["faction"]))
    var bx: int = _side_x(b["pos"], int(b["faction"]))
    if ax != bx:
        return ax < bx
    if a["pos"].y != b["pos"].y:
        return a["pos"].y < b["pos"].y
    return str(a["id"]) < str(b["id"])

# The AI uses only observed positions. Enemy units block transit, while
# friendlies allow transit but cannot be the movement endpoint.
static func _blocked_for(knowledge: Dictionary, mover: Dictionary) -> Array[Vector2i]:
    var blocked: Array[Vector2i] = []
    for occupant in knowledge.get("units", []):
        if not occupant is Dictionary or int(occupant.get("hp", 0)) <= 0:
            continue
        if str(occupant.get("id", "")) == str(mover.get("id", "")):
            continue
        if Domains.layer(occupant) == Domains.layer(mover) and int(occupant.get("faction", -1)) != int(mover.get("faction", -1)):
            blocked.append(occupant["pos"])
    return blocked

static func _transit_for(knowledge: Dictionary, mover: Dictionary) -> Array[Vector2i]:
    var allied: Array[Vector2i] = []
    for occupant in knowledge.get("units", []):
        if not occupant is Dictionary or int(occupant.get("hp", 0)) <= 0:
            continue
        if str(occupant.get("id", "")) == str(mover.get("id", "")):
            continue
        if Domains.layer(occupant) == Domains.layer(mover) and int(occupant.get("faction", -1)) == int(mover.get("faction", -1)):
            allied.append(occupant["pos"])
    return allied

static func _reachable_for(knowledge: Dictionary, mover: Dictionary) -> Dictionary:
    return Rules.reachable(mover["pos"], Logistics.movement_budget(mover), knowledge["terrain"],
        _blocked_for(knowledge, mover), Domains.domain(mover), Logistics.road_fast(mover), _transit_for(knowledge, mover), Weather.from_state(knowledge), Weather.traction(mover))

static func _ground_occupied(knowledge: Dictionary, cell: Vector2i) -> bool:
    for occupant in knowledge.get("units", []):
        if occupant is Dictionary and int(occupant.get("hp", 0)) > 0 and Domains.domain(occupant) == Domains.GROUND and occupant.get("pos") == cell:
            return true
    return false

# Economic strategy with only side-owned credits, observed enemies and
# explored urban locations. Decisions are deterministic and bounded.
# Only a friendly blocker on the correct production layer may move.
# A speculative relocation is never committed as a second action.
static func _clear_production_site(state: Dictionary, knowledge: Dictionary, friends: Array) -> Dictionary:
    var idle := {"valid":false}
    # Never spend the final deployment order opening a factory that cannot
    # produce until the next phase.
    if Opening.remaining(state) == 1:
        return idle
    if not knowledge.get("economy") is Dictionary or not bool(knowledge["economy"].get("modern",false)):
        return idle
    var side: int = int(knowledge.get("faction",-1))
    if side not in [0,1]:
        return idle
    var strategy: Dictionary = SupplyStrategy.assess(knowledge,side)
    var forbidden: Dictionary = {}
    for site in knowledge["economy"]["sites"]:
        forbidden[site["pos"]] = true
    for relay in knowledge.get("control",{}).get("nodes",[]):
        forbidden[relay["pos"]] = true
    var visible: Dictionary = Visibility.visible_cells(state,side) if Visibility.enabled(state) else {}
    var best: Dictionary = {}
    var best_score := -999999
    var evaluations: Dictionary = {}
    for candidate in Composition.rank(knowledge,side,strategy):
        var role: String = candidate["role"]
        var factory: Vector2i = candidate["factory"]
        if not SupplyStrategy.can_spend_on_recruitment(state,side,role,Economy.cost(role),strategy):
            continue
        if Economy.can_purchase(state,factory,role):
            continue
        var probe: Dictionary = Roles.make_unit("PROBE",side,factory,role)
        if probe.is_empty():
            continue
        # A relay guard must not abandon its objective to open production.
        var guarding := false
        for relay in knowledge.get("control",{}).get("nodes",[]):
            if relay["pos"] == factory:
                guarding = true
                break
        if guarding:
            continue
        for ally in friends:
            if not Turns.can_move(ally,side) or ally["pos"] != factory or Domains.layer(ally) != Domains.layer(probe):
                continue
            var uid: String = str(ally["id"])
            if not evaluations.has(uid):
                evaluations[uid] = {"current":Influence.assess(knowledge,ally,factory),"reachable":_reachable_for(knowledge,ally),"risks":{}}
            var current: Dictionary = evaluations[uid]["current"]
            var reachable: Dictionary = evaluations[uid]["reachable"]
            for destination in reachable:
                var cell: Vector2i = destination
                if cell == factory or forbidden.has(cell) or (Visibility.enabled(state) and not visible.has(cell)):
                    continue
                if not evaluations[uid]["risks"].has(cell):
                    evaluations[uid]["risks"][cell] = Influence.assess(knowledge,ally,cell)
                var risk: Dictionary = evaluations[uid]["risks"][cell]
                if risk["combined_lethal"] or int(risk["potential_damage"]) > int(current["potential_damage"]):
                    continue
                var score: int = int(candidate["score"])*100 - int(risk["penalty"]) - int(reachable[cell])*10
                # Prefer advancing toward the opponent rather than shuffling
                # behind the factory. Side-relative tie ordering is stable.
                score += (_side_x(cell,side)-_side_x(factory,side))*20
                if score > best_score or (score == best_score and _prefer_cell(cell,best.get("destination",Vector2i(-1,-1)),side)):
                    best_score = score
                    best = {"unit_id":str(ally["id"]),"destination":cell,"factory":factory,"role":role}
    if best.is_empty():
        return idle
    var order: Dictionary = Session.move(state,best["unit_id"],best["destination"])
    if not order.get("valid",false):
        return idle
    # No clairvoyant second action: use the actual legal movement result to
    # verify the intended producer now accepts the purchase. Do not buy yet.
    if not Economy.can_purchase(order["state"],best["factory"],best["role"]):
        return idle
    order["action"] = "move"
    order["reason"] = "production_clearance"
    order["unit_id"] = best["unit_id"]
    order["destination"] = best["destination"]
    order["cleared_factory"] = best["factory"]
    order["planned_role"] = best["role"]
    return order

static func _produce_reinforcements(state: Dictionary, knowledge: Dictionary, enemies: Array, options: Dictionary = {}) -> Dictionary:
    var idle := {"valid":false}
    if not knowledge.has("economy") or not knowledge.get("economy") is Dictionary:
        return idle
    var faction: int = int(state.get("faction",-1))
    var counts: Dictionary = {}
    for unit in knowledge.get("units", []):
        if int(unit.get("faction",-1)) != faction or int(unit.get("hp",0)) <= 0:
            continue
        var role: String = str(unit.get("role",""))
        counts[role] = int(counts.get(role,0)) + 1
    if bool(knowledge["economy"].get("modern", false)):
        if bool(options.get("adaptive_composition",false)):
            var strategy: Dictionary = SupplyStrategy.assess(knowledge,faction)
            for candidate in Composition.rank(knowledge,faction,strategy):
                var role: String = candidate["role"]
                var factory: Vector2i = candidate["factory"]
                if not SupplyStrategy.can_spend_on_recruitment(state,faction,role,Economy.cost(role),strategy):
                    continue
                if not Economy.can_purchase(state,factory,role):
                    continue
                var order: Dictionary = Session.purchase(state,factory,role)
                if order.get("valid",false):
                    order["action"] = "produce"
                    order["factory"] = factory
                    order["reason"] = str(candidate["reason"])
                    return order
            return idle
        return _produce_modern_reinforcements(state, knowledge, enemies, counts)
    var priorities: Array[String] = []
    var seen_enemy_artillery := false
    var seen_enemy_armor := false
    for enemy in enemies:
        seen_enemy_artillery = seen_enemy_artillery or str(enemy.get("role","")) == "artillery"
        seen_enemy_armor = seen_enemy_armor or str(enemy.get("role","")) == "bulwark"
    if seen_enemy_artillery:
        priorities.append("scout")
    if seen_enemy_armor:
        priorities.append("piercer")
    var cities_to_capture := false
    var explored: Dictionary = Visibility.explored_cells(state, faction) if Visibility.enabled(state) else {}
    for site in knowledge["economy"]["sites"]:
        if site["kind"] == "city" and int(site.get("owner",-1)) != faction and (not Visibility.enabled(state) or explored.has(site["pos"])):
            cities_to_capture = true
    if cities_to_capture and int(counts.get("scout",0)) < 2:
        priorities.append("scout")
    for role in ["line","piercer","bulwark","artillery","scout"]:
        if int(counts.get(role,0)) < 2:
            priorities.append(role)
    for role in ["line","scout","piercer","bulwark","artillery"]:
        priorities.append(role)
    for site in knowledge["economy"]["sites"]:
        if site["kind"] != "factory" or int(site.get("owner",-1)) != faction:
            continue
        var factory: Vector2i = site["pos"]
        for role in priorities:
            # Legality and actual funds are independently rechecked in the
            # authoritative state. No enemy treasury or hidden site owner read.
            if Economy.can_purchase(state, factory, role):
                var bought: Dictionary = Session.purchase(state, factory, role)
                if bought.get("valid",false):
                    bought["action"] = "produce"
                    bought["factory"] = factory
                    bought["reason"] = "reinforce"
                    return bought
    return idle

# Modern factions use ALL specialist installations; purchase actions are
# still checked by the identical budget, terrain, layer and ownership rules
# used for touchscreen purchases. Only OBSERVED air/naval threats affect
# counter-unit ordering, never hidden opponents or opponent money.
static func _produce_modern_reinforcements(state: Dictionary, knowledge: Dictionary, enemies: Array, counts: Dictionary) -> Dictionary:
    var none := {"valid":false}
    var faction: int = int(state.get("faction",-1))
    var observed_air := false
    var observed_armor := false
    for enemy in enemies:
        observed_air = observed_air or Domains.domain(enemy) == Domains.AIR
        observed_armor = observed_armor or str(enemy.get("role","")) in ["tank","bulwark","ifv"]
    var strategy: Dictionary = SupplyStrategy.assess(knowledge, faction)
    var priorities := {
        "factory":["scout","assault","engineer","line","logistics"],
        "armor_plant":["piercer","tank","bulwark","ifv","apc"],
        "artillery_depot":["mobile_aa","spg","sam","artillery","mlrs","ew"],
        "drone_center":["uav_recon","fpv","loitering"],
        "airbase":["attack_heli","fighter","ucav","bomber","transport_heli"],
        "shipyard":["patrol","missile_boat","corvette","frigate","submarine","destroyer","usv","landing_ship"]
    }
    # Use known logistical demand, not hidden enemy state, when deciding
    # whether to invest in the first supply truck.
    if bool(strategy.get("need_truck", false)):
        priorities["factory"] = ["logistics","scout","assault","engineer","line"]
    if observed_air:
        priorities["artillery_depot"] = ["mobile_aa","sam","spg","artillery","mlrs","ew"]
        priorities["airbase"] = ["fighter","attack_heli","ucav","bomber","transport_heli"]
    if observed_armor:
        priorities["armor_plant"] = ["piercer","tank","ifv","bulwark","apc"]
        priorities["drone_center"] = ["fpv","loitering","uav_recon"]
    for site in knowledge["economy"]["sites"]:
        if int(site.get("owner",-1)) != faction:
            continue
        var kind: String = str(site["kind"])
        if not priorities.has(kind):
            continue
        var candidates: Array = []
        for role in priorities[kind]:
            if int(counts.get(role,0)) < 1:
                candidates.append(role)
        for role in priorities[kind]:
            candidates.append(role)
        for role in candidates:
            if not SupplyStrategy.can_spend_on_recruitment(state, faction, role, Economy.cost(role), strategy):
                continue
            if not Economy.can_purchase(state, site["pos"], role):
                continue
            var order: Dictionary = Session.purchase(state,site["pos"],role)
            if order.get("valid",false):
                order["action"] = "produce"
                order["factory"] = site["pos"]
                order["reason"] = "modern_reinforce"
                return order
    return none

static func _capture_urban_site(state: Dictionary, knowledge: Dictionary, friends: Array, occupied: Array[Vector2i], options: Dictionary = {}) -> Dictionary:
    var idle := {"valid":false}
    if not knowledge.has("economy") or not knowledge.get("economy") is Dictionary:
        return idle
    var faction: int = int(state.get("faction",-1))
    var fog: bool = Visibility.enabled(state)
    var visible: Dictionary = Visibility.visible_cells(state,faction) if fog else {}
    var explored: Dictionary = Visibility.explored_cells(state,faction) if fog else {}
    var best_score := -99999999
    var best_id := ""
    var best_cell := Vector2i(-1,-1)
    var best_kind := ""
    var coordinated: bool = bool(options.get("coordinate_objectives",false))
    var influence_enabled: bool = bool(options.get("tactical_influence",false))
    var best_risk: Dictionary = {}
    var previous: Dictionary = options.get("objective_plan",{}) if options.get("objective_plan",{}) is Dictionary else {}
    var candidates: Array = []
    var locked: Dictionary = {}
    if coordinated:
        # Preserve a moving capturer’s commitment only while the target is
        # still a known non-owned site. Dead units and acquired sites expire.
        for ally in knowledge["units"]:
            var id: String = str(ally.get("id",""))
            if int(ally.get("faction",-1)) != faction or not Economy.can_capture(ally) or Turns.can_move(ally,faction):
                continue
            if not previous.has(id):
                continue
            for site in knowledge["economy"]["sites"]:
                if site["pos"] == previous[id] and int(site.get("owner",-1)) != faction and (not fog or explored.has(site["pos"])) and not site["pos"] in locked.values():
                    locked[id] = site["pos"]
                    break
    for unit in friends:
        if not Economy.can_capture(unit) or not Turns.can_move(unit,faction):
            continue
        var blockers: Array[Vector2i] = _blocked_for(knowledge, unit)
        # A unit already securing an installation must stay until end-turn
        # rather than abandoning the city immediately before capture.
        var already_holding := false
        for owned_site in knowledge["economy"]["sites"]:
            if owned_site["pos"] == unit["pos"] and int(owned_site.get("owner",-1)) != faction:
                already_holding = true
                break
        if already_holding:
            continue
        var reachable: Dictionary = _reachable_for(knowledge, unit)
        # Same candidate may advance toward several sites; compute exposure once.
        var risk_by_cell: Dictionary = {}
        for site in knowledge["economy"]["sites"]:
            if int(site.get("owner",-1)) == faction:
                continue
            var target: Vector2i = site["pos"]
            # Neither the player's board nor the AI knows unexplored
            # installations under fog. Explored but unseen = valid lead.
            if fog and not explored.has(target):
                continue
            if target in blockers:
                continue
            var route: Dictionary = _route_to_relay(knowledge["terrain"],target,blockers,Weather.from_state(knowledge),Weather.traction(unit),Logistics.road_fast(unit))
            var current_cost: int = int(route.get(unit["pos"],999999))
            if current_cost == 0 or current_cost >= 999999:
                continue
            var pair_best: Dictionary = {}
            for cell in reachable:
                var destination: Vector2i = cell
                if destination == unit["pos"] or (fog and not visible.has(destination)):
                    continue
                if not route.has(destination) or int(route[destination]) >= current_cost:
                    continue
                var score: int = 100000 - int(route[destination])*100 - int(reachable[destination])*3
                score += 15000 if site["kind"] == "city" else 10000
                if destination == target:
                    score += 50000
                var risk: Dictionary = {}
                if influence_enabled:
                    if not risk_by_cell.has(destination):
                        risk_by_cell[destination] = Influence.assess(knowledge,unit,destination)
                    risk = risk_by_cell[destination]
                    score -= int(risk["penalty"])
                if score > best_score or (score == best_score and _prefer_cell(destination,best_cell,faction)):
                    best_score = score
                    best_risk = risk
                    best_id = str(unit["id"])
                    best_cell = destination
                    best_kind = str(site["kind"])
                if coordinated and (pair_best.is_empty() or score > int(pair_best["score"]) or (score == int(pair_best["score"]) and _prefer_cell(destination,pair_best["destination"],faction))):
                    pair_best = {"unit_id":str(unit["id"]),"target":target,"destination":destination,"kind":str(site["kind"]),"score":score,"ordinal":candidates.size(),"risk":risk}
            if coordinated and not pair_best.is_empty():
                candidates.append(pair_best)
    var plan: Dictionary = {}
    if coordinated:
        var decision: Dictionary = ObjectiveDirector.choose(candidates,previous,locked,faction)
        var selected: Dictionary = decision["selected"]
        if selected.is_empty():
            return idle
        best_id = str(selected["unit_id"])
        best_cell = selected["destination"]
        best_kind = str(selected["kind"])
        best_risk = selected.get("risk",{})
        plan = decision["plan"]
    if best_id.is_empty():
        return idle
    var order: Dictionary = Session.move(state,best_id,best_cell)
    if not order.get("valid",false):
        return idle
    order["action"] = "move"
    order["reason"] = "capture_city" if best_kind == "city" else "capture_factory"
    if coordinated:
        order["objective_plan"] = plan
    if influence_enabled:
        order["tactical_risk"] = best_risk
    order["unit_id"] = best_id
    order["destination"] = best_cell
    return order

# Tactical one-step lookahead for a guaranteed elimination:
# use the legitimate move action and then check if the already observed
# target remains visible and attackable. Planning never reads a hidden
# opponent's position, attributes or map terrain.
static func _advance_finishing_hit(state: Dictionary, knowledge: Dictionary, friends: Array, enemies: Array, occupied: Array[Vector2i]) -> Dictionary:
    var none := {"valid": false}
    if enemies.is_empty():
        return none
    var faction: int = int(state["faction"])
    var fog: bool = Visibility.enabled(state)
    var visible: Dictionary = Visibility.visible_cells(state, faction) if fog else {}
    var best_score := -999999
    var best_cell := Vector2i(-1,-1)
    var best_order: Dictionary = {}
    for ally in friends:
        if not Turns.can_move(ally, faction):
            continue
        var blockers: Array[Vector2i] = _blocked_for(knowledge, ally)
        var reachable: Dictionary = _reachable_for(knowledge, ally)
        for enemy in enemies:
            if not Logistics.can_fire(ally):
                continue
            for y in range(Rules.map_size(knowledge["terrain"]).y):
                for x in range(Rules.map_size(knowledge["terrain"]).x):
                    var cell := Vector2i(x, y)
                    if cell == ally["pos"] or not reachable.has(cell) or (fog and not visible.has(cell)):
                        continue
                    var attacker: Dictionary = ally.duplicate(true)
                    attacker["pos"] = cell
                    if not Turns.in_attack_range(attacker, enemy):
                        continue
                    var simulated: Dictionary = BattleActions.public_preview_exchange(attacker,enemy,knowledge["terrain"],knowledge.get("economy",{}),knowledge["units"])
                    if not simulated.get("valid",false) or not simulated.get("defeated",false):
                        continue
                    var score: int = 100000 + int(enemy.get("attack", 0)) * 10 - int(reachable[cell])
                    if score < best_score or (score == best_score and not _prefer_cell(cell,best_cell,faction)):
                        continue
                    # State transition is authoritative; no simulated
                    # attack is applied, and no speculative discovery is
                    # returned to the caller or used on other candidates.
                    var proposed: Dictionary = Session.move(state, str(ally["id"]), cell)
                    if not proposed.get("valid", false):
                        continue
                    if fog and not Visibility.is_unit_visible(proposed["state"], faction, str(enemy["id"])):
                        continue
                    best_score = score
                    best_cell = cell
                    best_order = proposed
                    best_order["unit_id"] = str(ally["id"])
                    best_order["target_id"] = str(enemy["id"])
                    best_order["destination"] = cell
    if best_order.is_empty():
        return none
    best_order["action"] = "move"
    best_order["reason"] = "finish_setup"
    return best_order

# Defensive AI is intentionally limited: only a unit that a *visible*
# enemy can immediately kill is eligible, and only if it can retreat beyond
# all visible adjacent attack threats. This never reads hidden enemy data.
static func _defensive_retreat(state: Dictionary, knowledge: Dictionary, friends: Array, enemies: Array, occupied: Array[Vector2i], options: Dictionary = {}) -> Dictionary:
    var idle := {"valid": false}
    var faction: int = int(state.get("faction", -1))
    var fog: bool = Visibility.enabled(state)
    var visible: Dictionary = Visibility.visible_cells(state, faction) if fog else {}
    var best_id := ""
    var best_cell := Vector2i(-1, -1)
    var best_score := -999999
    for ally in friends:
        if bool(ally.get("moved", false)):
            continue
        var hp: int = int(ally.get("hp", 0))
        # Opt-in experiment from #527; default behavior remains unchanged.
        if hp <= 0 or (not bool(options.get("adaptive_lethal_retreat",false)) and hp > 3):
            continue
        var threatened := false
        for enemy in enemies:
            if not Turns.in_attack_range(enemy, ally):
                continue
            # In adaptive mode, estimate the visible enemy as armed rather
            # than relying on its private ammo when it is the attacker.
            var threat: Dictionary = enemy
            if bool(options.get("adaptive_lethal_retreat",false)):
                threat = enemy.duplicate(true)
                if threat.has("ammo"):
                    threat["ammo"] = 1
            var incoming: Dictionary = BattleActions.public_preview_exchange(threat,ally,knowledge["terrain"],knowledge.get("economy",{}),knowledge["units"])
            if incoming.get("valid", false) and incoming.get("defeated", false):
                threatened = true
                break
        if not threatened:
            continue
        # Withdraw only towards friendly support, never flee endlessly
        # across an empty battlefield.
        var support: Array = []
        for candidate in knowledge["units"]:
            if candidate is Dictionary and int(candidate.get("hp", 0)) > 0 and int(candidate.get("faction", -1)) == int(ally["faction"]) and str(candidate.get("id", "")) != str(ally["id"]):
                support.append(candidate)
        if support.is_empty():
            continue
        var support_before: int = _closest_enemy_distance(ally["pos"], support)
        var blocked: Array[Vector2i] = _blocked_for(knowledge, ally)
        var reachable: Dictionary = _reachable_for(knowledge, ally)
        for destination in reachable:
            var cell: Vector2i = destination
            if cell == ally["pos"] or (fog and not visible.has(cell)):
                continue
            var hypothetical: Dictionary = ally.duplicate(true)
            hypothetical["pos"] = cell
            var in_enemy_range := false
            for enemy in enemies:
                if Turns.in_attack_range(enemy, hypothetical):
                    in_enemy_range = true
                    break
            if in_enemy_range:
                continue
            var nearest: int = _closest_enemy_distance(cell, enemies)
            var support_after: int = _closest_enemy_distance(cell, support)
            # Strict improvement prevents indefinite retreat oscillation.
            if support_after >= support_before or support_after > 3:
                continue
            var score: int = nearest * 100 - support_after * 15 - int(reachable[cell]) * 3
            if score > best_score or (score == best_score and _prefer_cell(cell,best_cell,faction)):
                best_score = score
                best_id = str(ally["id"])
                best_cell = cell
    if best_id.is_empty():
        return idle
    var moved: Dictionary = Session.move(state, best_id, best_cell)
    if not moved.get("valid", false):
        return idle
    moved["action"] = "move"
    moved["reason"] = "retreat"
    moved["unit_id"] = best_id
    moved["destination"] = best_cell
    return moved

# Multi-goal reversed shortest path: from an arbitrary cell to any free
# orthogonal cell adjacent to a living enemy. Never step through units or water.
# Edges are charged for the *destination* terrain in forward motion, hence
# expanding backwards charges the cell from which we are expanding.
# Reconnaissance without omniscience: rank legal *currently visible* cells by
# how much never-explored terrain a unit would reveal from there. We use the
# same movement validation as the player and never inspect hidden opponents.
static func _reconnoiter(state: Dictionary, knowledge: Dictionary, friends: Array, occupied: Array[Vector2i]) -> Dictionary:
    var idle := {"valid": false, "state": state.duplicate(true), "action": "none"}
    var faction := int(state.get("faction", -1))
    var visible: Dictionary = Visibility.visible_cells(state, faction)
    var explored: Dictionary = Visibility.explored_cells(state, faction)
    var best_score := 0
    var best_id := ""
    var best_cell := Vector2i(-1, -1)
    var best_reason := "scout"
    # A remembered sighting is a search lead, NOT a live target or location
    # feed. Never consult the current hidden enemy position or HP.
    var sightings: Dictionary = Visibility.last_known_contacts(state, faction)
    for unit in friends:
        if bool(unit.get("moved", false)):
            continue
        var blocked: Array[Vector2i] = _blocked_for(knowledge, unit)
        var reachable: Dictionary = _reachable_for(knowledge, unit)
        var radius: int = clampi(int(unit.get("vision", Visibility.DEFAULT_VISION)), 1, Visibility.MAX_VISION)
        for y in range(Rules.map_size(knowledge["terrain"]).y):
            for x in range(Rules.map_size(knowledge["terrain"]).x):
                var cell := Vector2i(x, y)
                if cell == unit["pos"] or not reachable.has(cell) or not visible.has(cell):
                    continue
                var discovery := 0
                var sweep := 0
                for dy in range(maxi(0, cell.y - radius), mini(Rules.map_size(knowledge["terrain"]).y - 1, cell.y + radius) + 1):
                    for dx in range(maxi(0, cell.x - radius), mini(Rules.map_size(knowledge["terrain"]).x - 1, cell.x + radius) + 1):
                        var unveiled := Vector2i(dx, dy)
                        if absi(unveiled.x - cell.x) + absi(unveiled.y - cell.y) <= radius:
                            if not explored.has(unveiled):
                                discovery += 1
                            elif not visible.has(unveiled):
                                # No enemies, discovery or remembered lead?
                                # Sweep previously explored but currently unseen
                                # ground, rather than idle after scouts die.
                                sweep += 1
                var investigation := 0
                for enemy_id in sightings:
                    var last_seen: Vector2i = sightings[enemy_id]
                    var improvement: int = _distance(unit["pos"], last_seen) - _distance(cell, last_seen)
                    investigation = maxi(investigation, improvement)
                var score: int = discovery * 100 + investigation * 130 - int(reachable[cell])
                var reason := "investigate" if investigation * 130 >= discovery * 100 and investigation > 0 else "scout"
                if discovery > 0 or investigation > 0:
                    score += 100000 # True exploration/leads outrank patrol.
                elif sweep > 0:
                    score = sweep * 10 - int(reachable[cell])
                    reason = "sweep"
                else:
                    continue
                if score > best_score or (score == best_score and _prefer_cell(cell,best_cell,faction)):
                    best_score = score
                    best_id = str(unit["id"])
                    best_cell = cell
                    best_reason = reason
    if best_id.is_empty():
        return idle
    var moved: Dictionary = Session.move(state, best_id, best_cell)
    if not moved.get("valid", false):
        return idle
    moved["action"] = "move"
    moved["reason"] = best_reason
    moved["unit_id"] = best_id
    moved["destination"] = best_cell
    return moved

# One-action emergency relay garrison. Only ACTUALLY observed enemy units
# can trigger it, and threat must be demonstrated by a legal terrain path.
# Occupied friendly relays already have a garrison; occupied hostile relays
# cannot be entered. Restrict to a reachable defensive move this turn to avoid
# wandering back and forth or creating an endless defensive march.
static func _defend_relay(state: Dictionary, knowledge: Dictionary, friends: Array, enemies: Array, occupied: Array[Vector2i]) -> Dictionary:
    var idle := {"valid": false}
    if not knowledge.get("control") is Dictionary or enemies.is_empty():
        return idle
    var faction: int = int(state["faction"])
    var fog: bool = Visibility.enabled(state)
    var visible: Dictionary = Visibility.visible_cells(state, faction) if fog else {}
    var best_id := ""
    var best_cell := Vector2i(-1, -1)
    var best_score := -999999
    for relay in knowledge["control"]["nodes"]:
        if int(relay.get("owner", -1)) != faction:
            continue
        var cell: Vector2i = relay["pos"]
        if _ground_occupied(knowledge, cell) or (fog and not visible.has(cell)):
            continue
        var threatened := false
        for enemy in enemies:
            if Domains.domain(enemy) != Domains.GROUND:
                continue
            var blockers: Array[Vector2i] = _blocked_for(knowledge, enemy)
            var approach: Dictionary = _reachable_for(knowledge, enemy)
            if approach.has(cell):
                threatened = true
                break
        if not threatened:
            continue
        for ally in friends:
            if bool(ally.get("moved", false)) or Domains.domain(ally) != Domains.GROUND:
                continue
            # Do not desert a different relay to protect this one.
            var guard_needed_elsewhere := false
            for other in knowledge["control"]["nodes"]:
                if other["pos"] == ally["pos"] and int(other.get("owner", -1)) == faction:
                    guard_needed_elsewhere = true
                    break
            if guard_needed_elsewhere:
                continue
            var own_blockers: Array[Vector2i] = _blocked_for(knowledge, ally)
            var reachable: Dictionary = _reachable_for(knowledge, ally)
            if not reachable.has(cell) or cell == ally["pos"]:
                continue
            var score: int = 10000 - int(reachable[cell]) * 100 + int(ally.get("hp", 0))
            if score > best_score or (score == best_score and _prefer_cell(cell,best_cell,faction)):
                best_score = score
                best_id = str(ally["id"])
                best_cell = cell
    if best_id.is_empty():
        return idle
    var moved: Dictionary = Session.move(state, best_id, best_cell)
    if not moved.get("valid", false):
        return idle
    moved["action"] = "move"
    moved["reason"] = "defend_relay"
    moved["unit_id"] = best_id
    moved["destination"] = best_cell
    return moved

# Objective AI: non-omniscient weighted path to the exact relay tile.
# The world map outside explored vision is masked in `knowledge`, and
# enemy-held nodes outside line-of-sight carry owner=-2 (unknown).
# Public score pressure; no forecast of hidden enemy ownership.
static func _relay_urgent(knowledge: Dictionary) -> bool:
    if not knowledge.get("control") is Dictionary:
        return false
    var control: Dictionary = knowledge["control"]
    var scores: Array = control.get("scores",[])
    var nodes: Array = control.get("nodes",[])
    var target: int = int(control.get("target",0))
    if scores.size() != 2 or nodes.is_empty() or target <= 0:
        return false
    return target-maxi(int(scores[0]),int(scores[1])) <= nodes.size()

# One immediately reachable relay, never a predicted victory from hidden
# data. In fair-round mode the opponent may still respond before scoring.
static func _urgent_relay_capture(state: Dictionary, knowledge: Dictionary, friends: Array) -> Dictionary:
    var idle := {"valid":false}
    if not _relay_urgent(knowledge):
        return idle
    var side: int = int(knowledge.get("faction",-1))
    if side not in [0,1]:
        return idle
    var fog: bool = Visibility.enabled(state)
    var visible: Dictionary = Visibility.visible_cells(state,side) if fog else {}
    var control: Dictionary = knowledge["control"]
    var best: Dictionary = {}
    var best_score := -999999
    for ally in friends:
        if not Turns.can_move(ally,side) or Domains.domain(ally) != Domains.GROUND:
            continue
        var holding := false
        for node in control["nodes"]:
            if node["pos"] == ally["pos"]:
                holding = true
                break
        if holding:
            continue
        var reachable: Dictionary = _reachable_for(knowledge,ally)
        for node in control["nodes"]:
            var cell: Vector2i = node["pos"]
            var owner: int = int(node["owner"])
            if owner not in [-1,1-side] or (fog and not visible.has(cell)):
                continue
            if _ground_occupied(knowledge,cell) or not reachable.has(cell):
                continue
            var risk: Dictionary = Influence.assess(knowledge,ally,cell)
            # A visible enemy-owned relay both gains our score and denies
            # theirs. Otherwise prefer sturdy capturers and low exposure.
            var score: int = 10000 + (2500 if owner == 1-side else 0)
            score -= int(risk["penalty"])
            score += int(ally.get("hp",0))*60-int(reachable[cell])*20
            if score > best_score or (score == best_score and _prefer_cell(cell,best.get("destination",Vector2i(-1,-1)),side)):
                best_score = score
                best = {"unit_id":str(ally["id"]),"destination":cell}
    if best.is_empty():
        return idle
    var order: Dictionary = Session.move(state,best["unit_id"],best["destination"])
    if not order.get("valid",false):
        return idle
    order["action"] = "move"
    order["reason"] = "urgent_relay"
    order["unit_id"] = best["unit_id"]
    order["destination"] = best["destination"]
    return order

static func _advance_relay(state: Dictionary, knowledge: Dictionary, friends: Array, occupied: Array[Vector2i]) -> Dictionary:
    var idle := {"valid": false}
    if not knowledge.get("control") is Dictionary:
        return idle
    var faction: int = int(state["faction"])
    var visible: Dictionary = Visibility.visible_cells(state, faction) if Visibility.enabled(state) else {}
    var best_score := -999999
    var best_id := ""
    var best_cell := Vector2i(-1, -1)
    for unit in friends:
        if bool(unit.get("moved", false)) or Domains.domain(unit) != Domains.GROUND:
            continue
        var blocked: Array[Vector2i] = _blocked_for(knowledge, unit)
        var reachable: Dictionary = _reachable_for(knowledge, unit)
        for relay in knowledge["control"]["nodes"]:
            if int(relay["owner"]) == faction:
                continue
            var target: Vector2i = relay["pos"]
            if target in blocked:
                continue # No teleporting onto an occupied relay.
            var route: Dictionary = _route_to_relay(knowledge["terrain"], target, blocked,Weather.from_state(knowledge),Weather.traction(unit),Logistics.road_fast(unit))
            var current_cost: int = int(route.get(unit["pos"], 999999))
            if current_cost >= 999999 or current_cost == 0:
                continue
            for destination in reachable:
                var cell: Vector2i = destination
                if cell == unit["pos"] or (Visibility.enabled(state) and not visible.has(cell)):
                    continue
                if not route.has(cell) or int(route[cell]) >= current_cost:
                    continue
                var score: int = 100000 - int(route[cell]) * 110 - int(reachable[cell]) * 3
                if cell == target:
                    score += 50000
                if score > best_score or (score == best_score and _prefer_cell(cell,best_cell,faction)):
                    best_score = score
                    best_id = str(unit["id"])
                    best_cell = cell
    if best_id.is_empty():
        return idle
    var order: Dictionary = Session.move(state, best_id, best_cell)
    if not order.get("valid", false):
        return idle
    order["action"] = "move"
    order["reason"] = "relay"
    order["unit_id"] = best_id
    order["destination"] = best_cell
    return order

# Reverse Dijkstra: forward movement pays the cost of the entered tile.
# Bounded by board dimensions; no heuristic path through impassable unknowns.
static func _route_to_relay(terrain: Array, target: Vector2i, blocked: Array[Vector2i], weather: String = "clear", traction: String = "foot", motorized: bool = false) -> Dictionary:
    var distances: Dictionary = {}
    if not Rules.valid_terrain(terrain) or not Rules.inside(target,terrain) or target in blocked:
        return distances
    var costs: Dictionary = _terrain_cost_lookup("ground",motorized,weather,traction)
    if int(costs[terrain[target.y][target.x]]) < 0:
        return distances
    var dims: Vector2i = Rules.map_size(terrain)
    var bounds := Rect2i(Vector2i.ZERO,dims)
    var blocked_set: Dictionary = _blocked_lookup(blocked)
    distances[target] = 0
    var queue: Array[Vector2i] = [target]
    var cursor := 0
    while cursor < queue.size():
        var current: Vector2i = queue[cursor]
        cursor += 1
        var enter_cost: int = int(costs[terrain[current.y][current.x]])
        for direction in Rules.DIRECTIONS:
            var previous: Vector2i = current + direction
            if not bounds.has_point(previous) or blocked_set.has(previous):
                continue
            if int(costs[terrain[previous.y][previous.x]]) < 0:
                continue
            var proposed: int = int(distances[current]) + enter_cost
            if not distances.has(previous) or proposed < int(distances[previous]):
                distances[previous] = proposed
                queue.append(previous)
    # Expose whole-points, retaining the legacy scale while keeping exact
    # half-point path preferences for motorized road routing internally.
    for cell in distances:
        distances[cell] = ceili(float(distances[cell]) / 2.0)
    return distances

static func _approach_costs(terrain: Array, enemies: Array, blocked: Array[Vector2i], attacker: Dictionary, weather: String = "clear") -> Dictionary:
    var distances: Dictionary = {}
    if not Rules.valid_terrain(terrain):
        return distances
    var queue: Array[Vector2i] = []
    var melee: bool = int(attacker.get("attack_min_range", 1)) == 1 and int(attacker.get("attack_range", 1)) == 1
    var domain: String = Domains.domain(attacker)
    var road_fast: bool = Logistics.road_fast(attacker)
    var traction: String = Weather.traction(attacker)
    if domain.is_empty():
        return distances
    var dims: Vector2i = Rules.map_size(terrain)
    var bounds := Rect2i(Vector2i.ZERO,dims)
    var blocked_set: Dictionary = _blocked_lookup(blocked)
    var costs: Dictionary = _terrain_cost_lookup(domain,road_fast,weather,traction)
    for enemy in enemies:
        if not Domains.can_attack(attacker, enemy):
            continue
        var candidates: Array[Vector2i] = []
        if melee:
            # Preserve established melee tie-breaking and existing AI tests.
            var center: Vector2i = enemy["pos"]
            for direction in Rules.DIRECTIONS:
                candidates.append(center + direction)
        else:
            # Build actual ranged firing cells instead of trying to approach
            # an enemy until adjacent (illegal for min-range 2 artillery).
            var low: int = int(attacker.get("attack_min_range",1))
            var high: int = int(attacker.get("attack_range",1))
            var center = enemy.get("pos",null)
            if low < 1 or high < low or high > 8 or not center is Vector2i:
                continue
            # Same Manhattan ring and row-major ordering as the original
            # full-board scan; only inspect the bounding square of the range.
            for y in range(maxi(0,center.y-high),mini(dims.y,center.y+high+1)):
                for x in range(maxi(0,center.x-high),mini(dims.x,center.x+high+1)):
                    var distance: int = absi(x-center.x)+absi(y-center.y)
                    if distance >= low and distance <= high:
                        candidates.append(Vector2i(x,y))
        for goal in candidates:
            if not bounds.has_point(goal) or blocked_set.has(goal):
                continue
            if int(costs[terrain[goal.y][goal.x]]) < 0:
                continue
            if not distances.has(goal):
                distances[goal] = 0
                queue.append(goal)
    var cursor := 0
    while cursor < queue.size():
        var current: Vector2i = queue[cursor]
        cursor += 1
        var enter_cost: int = int(costs[terrain[current.y][current.x]])
        for direction in Rules.DIRECTIONS:
            var previous: Vector2i = current + direction
            if not bounds.has_point(previous) or blocked_set.has(previous):
                continue
            if int(costs[terrain[previous.y][previous.x]]) < 0:
                continue
            var proposed: int = int(distances[current]) + enter_cost
            if not distances.has(previous) or proposed < int(distances[previous]):
                distances[previous] = proposed
                queue.append(previous)
    # Expose whole-points, retaining the legacy scale while keeping exact
    # half-point path preferences for motorized road routing internally.
    for cell in distances:
        distances[cell] = ceili(float(distances[cell]) / 2.0)
    return distances

# Local lookup tables are scoped to a single validated route search. No
# shared mutable cache, stale fog or weather information can persist.
static func _terrain_cost_lookup(domain: String, motorized: bool, weather: String, traction: String) -> Dictionary:
    var costs: Dictionary = {}
    for kind in Rules.TERRAIN_COST:
        costs[kind] = Rules.entry_cost_half(kind,domain,motorized,weather,traction)
    return costs

static func _blocked_lookup(blocked: Array[Vector2i]) -> Dictionary:
    var cells: Dictionary = {}
    for cell in blocked:
        cells[cell] = true
    return cells

static func _closest_enemy_distance(cell: Vector2i, enemies: Array) -> int:
    var distance := 999999
    for enemy in enemies:
        distance = mini(distance, _distance(cell, enemy["pos"]))
    return distance

static func _distance(a: Vector2i, b: Vector2i) -> int:
    return absi(a.x - b.x) + absi(a.y - b.y)
