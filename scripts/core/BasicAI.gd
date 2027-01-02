extends RefCounted
class_name TarvokaBasicAI

const Evolution = preload("res://scripts/core/UnitEvolution.gd")
const Powers = preload("res://scripts/core/CommanderPowers.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const SupplyNavigation = preload("res://scripts/core/SupplyNavigation.gd")
const BattleActions = preload("res://scripts/core/BattleActions.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const SupplyStrategy = preload("res://scripts/core/SupplyStrategy.gd")
const Influence = preload("res://scripts/core/AIInfluence.gd")
const CampPlanner = preload("res://scripts/core/CampPlanner.gd")
const Roster = preload("res://scripts/core/UnitRosterContract.gd")
const Strike = preload("res://scripts/core/AIStrike.gd")
const Strategist = preload("res://scripts/core/AIStrategist.gd")
# How well the computer plays, never what it is given: the optional field of
# a match. Without it, the usual one.
const LEVEL := "ai_level"
const RECRUIT := "recluta"
const VETERAN := "veterano"
const STRATEGIST := "estratega"
# Kept back for the army before improving anything. With 400 the computer
# bought workshops instead of soldiers and lost 9 of 12 duels, winning none,
# to one that waited (24-dic); a recruit still makes that mistake.
const INVESTMENT_RESERVE := 1500
const HASTY_RESERVE := 400
const TransportPlanner = preload("res://scripts/core/TransportPlanner.gd")

# Tactical AI v2: bounded, deterministic, scene-independent and rule-compliant.
# Never changes the input state. One legal action at most per call.
# Fog decisions use only currently visible units and previously explored terrain.
static func step(state: Dictionary, options: Dictionary = {}) -> Dictionary:
    # Everybody against everybody: it plans and acts on the board as its own
    # command sees it, then the person watching gets the board back.
    if not Session.Commands.everyone_alone(state.get("economy")) or Session.Commands.focus(state["economy"]) == Session.Commands.active(state["economy"]):
        return _last_order(state,options)
    var result: Dictionary = _last_order(Session.Commands.look(state,Session.Commands.active(state["economy"])),options)
    if result.get("valid",false):
        Session.come_home_owned(result["state"])
    else:
        result["state"] = state.duplicate(true)
    return result

# A second move is worth most once the whole army has made the first one: it
# comes when there is nothing else left to order.
static func _last_order(state: Dictionary, options: Dictionary) -> Dictionary:
    options = options.duplicate()
    var memory: Dictionary = options.get("memory",{})
    options["memory"] = memory
    memory["sound"] = false # _step says whether the board is a proper one.
    var order: Dictionary = _step(state,options)
    if order.get("valid",false) or not memory["sound"] or options.get("no_power",false):
        return order
    var changes: Dictionary = {}
    var quote: Dictionary = Powers._quote(state,changes)
    if quote.key != "dominio_turquesa" or not quote.ready or str(options.get(LEVEL,_level(state))) == RECRUIT:
        return order
    var healed := 0
    for index in changes:
        healed += int(changes[index].get("hp",state["units"][index]["hp"]))-int(state["units"][index]["hp"])
    return Session.activate_power(state) if changes.size() >= 3 or healed >= 3 else order

# A power recharges in four turns: it is kept until it does something worth
# the wait, instead of being spent on the first scratch.
static func _power_pays(state: Dictionary, friends: Array, enemies: Array) -> bool:
    var changes: Dictionary = {}
    var quote: Dictionary = Powers._quote(state,changes)
    if not quote.ready:
        return false
    match quote.key:
        "alianza_norte":
            var dry := 0
            var mended := 0
            for index in changes:
                var unit: Dictionary = state["units"][index]
                mended += int(changes[index].get("hp",unit["hp"]))-int(unit["hp"])
                var role: String = str(unit.get("role",""))
                if (unit.has("ammo") and unit["ammo"]*3 <= Logistics.ammo_capacity(role)) or (unit.has("fuel") and unit["fuel"]*3 <= Logistics.fuel_capacity(role)):
                    dry += 1
            return dry >= 2 or mended >= 8
        "pacto_escarlata":
            # Another volley is worth nothing without somebody left in range.
            var again := 0
            var healed := 0
            for index in changes:
                var unit: Dictionary = state["units"][index]
                healed += int(changes[index].get("hp",unit["hp"]))-int(unit["hp"])
                if changes[index].has("acted") and enemies.any(func(enemy): return Turns.in_attack_range(unit,enemy)):
                    again += 1
            return again >= 2 or (again > 0 and (friends.is_empty() or healed >= 4))
        "union_verde","legion_ambar","orden_onix":
            var total := 0
            for index in changes:
                total += absi(int(changes[index]["hp"])-int(state["units"][index]["hp"]))
            return total >= int({"orden_onix":4,"legion_ambar":5}.get(quote.key,8))
        "dominio_turquesa":
            return false # _last_order keeps it for the end of the turn.
        "sindicato_violeta":
            var shots := 0
            for unit in friends:
                if Logistics.can_fire(unit) and enemies.any(func(enemy): return Turns.in_attack_range(unit,enemy)):
                    shots += 1
            return shots >= 2 or changes.size() >= 6
    return true

# The level is for the rivals: the allies of the player always play as usual.
static func _level(state: Dictionary) -> String:
    var rival: bool = state["faction"] == 1 or Session.Commands.everyone_alone(state.get("economy"))
    return str(state.get(LEVEL,"")) if rival else ""

static func _step(state: Dictionary, options: Dictionary) -> Dictionary:
    if not state.get("units") is Array or not state.get("terrain") is Array:
        return _idle_snapshot(state)
    if not state.get("winner",-1) is int or state.get("winner",-1)!=-1:
        return _idle_snapshot(state)
    if not state.get("faction") is int or state["faction"] not in [0,1] or not Opening.can_order(state):
        return _idle_snapshot(state)
    var faction:int=state["faction"]
    # Fog observation already validates the board while obtaining sight and
    # returns an empty terrain on malformed input. Without fog, observation
    # does not scan the board, so validate it once here before planning.
    if not Visibility.enabled(state) and not Rules.valid_terrain(state["terrain"]):
        return _idle_snapshot(state)
    # Decide from the currently observable units; do not inspect hidden targets.
    var observation := Observation.snapshot(state, faction)
    var sight: Dictionary = observation["sight"]
    var knowledge: Dictionary = observation["knowledge"]
    if not knowledge.get("terrain") is Array or knowledge["terrain"].is_empty():
        return _idle_snapshot(state)
    # Distance fields are pure functions of their key and of this terrain. Who
    # asks for a whole turn keeps them from one order to the next one.
    var memory: Dictionary = options.get("memory",{})
    if not memory.has("terrain") or memory["terrain"] != knowledge["terrain"]:
        memory["terrain"] = knowledge["terrain"]
        memory["approach"] = {}
        memory["routes"] = {}
        memory["reach"] = {}
        memory.erase("pieces")
    knowledge[REACH] = memory["reach"]
    var friends: Array = []
    var living_allies := 0
    var enemies: Array = []
    var occupied: Array[Vector2i] = []
    # Validate public fields and own stock only AFTER projection. Unknown
    # terrain is represented by water; never apply real passability here.
    # Reuse this partition pass for ID and layered occupancy checks.
    if knowledge["units"].size()>Roster.MAX_UNITS:
        return _idle_snapshot(state)
    var ids:Dictionary={}
    var layers:Dictionary={}
    for unit in knowledge["units"]:
        if not unit is Dictionary or not Roster.valid_fields(unit) or ids.has(unit["id"]) or not Rules.inside(unit["pos"],knowledge["terrain"]):
            return _idle_snapshot(state)
        ids[unit["id"]]=true
        if unit["hp"]<=0:
            continue
        var pos:Vector2i=unit["pos"]
        var key:=Vector3i(pos.x,pos.y,1 if Domains.layer(unit)==Domains.AIR else 0)
        if layers.has(key):
            return _idle_snapshot(state)
        layers[key]=unit
        occupied.append(pos)
        if unit["faction"]==faction:
            living_allies += 1
            if not unit["acted"]:
                friends.append(unit)
        else:
            enemies.append(unit)
    var level: String = str(options.get(LEVEL,_level(state)))
    _plans = level != RECRUIT
    memory["sound"] = true
    # A recruit spends on workshops too soon, keeps no power ready, does not
    # withdraw its wounded nor look for the finishing blow.
    var recruit: bool = level == RECRUIT
    var strategist: bool = level == STRATEGIST
    # The two highest levels follow their own shopping plan.
    var figures: Dictionary = {}
    if state.get("economy") is Dictionary and bool(state["economy"].get("modern",false)):
        figures = options.get("figures",Strategist.STRATEGIST if strategist else (Strategist.VETERAN if level == VETERAN else {}))
    if state.get("economy") is Dictionary and state.economy.get("facility_progression",false) and Session._valid_action_authority(state):
        if not recruit and not options.get("no_power",false) and _power_pays(state,friends,enemies):
            return Session.activate_power(state)
        if friends.is_empty():
            var specialist:Dictionary=_plan_specialist(state,knowledge,enemies)
            if specialist.get("valid",false):
                return specialist
        var counter:Dictionary = _cover_domain(state,knowledge,enemies)
        if counter.get("valid",false):
            return counter
        var investment:Dictionary = _invest(state,friends,enemies,HASTY_RESERVE if recruit else INVESTMENT_RESERVE)
        if investment.get("valid",false):
            return investment
    if not figures.is_empty() and (friends.is_empty() or state.has("opening")):
        var early: Dictionary = Strategist.recruit(state,knowledge,enemies,figures,memory)
        if early.get("valid",false):
            return early
    if friends.is_empty():
        var only_recruits: Dictionary = _produce_reinforcements(state, knowledge, enemies) if figures.is_empty() else {}
        return only_recruits if only_recruits.get("valid",false) else _idle_snapshot(state)
    # Compare equivalent unit roles and side-normalized positions, not the
    # artificial A..F vs U..Z names assigned to mirrored starting rosters.
    friends.sort_custom(func(a, b): return _unit_before(a, b))
    enemies.sort_custom(func(a, b): return _unit_before(a, b))

    # Focus fire deliberately: a lethal strike is more valuable than simply
    # attacking the lexicographically first enemy. Use the same damage engine.
    var best_hit: Dictionary = {}
    var hit_score := -999999
    var best_lethal := false
    for unit in friends:
        for enemy in enemies:
            if not Logistics.can_fire(unit) or not Turns.in_attack_range(unit, enemy):
                continue
            # Use the same exchange model as the combat action, but assume
            # the visible enemy MAY still have ammo/reaction. Never inspect
            # its private stock or readiness to make a planning decision.
            var preview: Dictionary = BattleActions.public_preview_exchange(unit, enemy, knowledge["terrain"],knowledge.get("economy",{}),knowledge["units"],knowledge.get("camps",[]))
            # A legal zero-damage strike is not a useful tactical order.
            # Keep the action and ammunition for movement, supply or a real hit.
            if not preview.get("valid", false) or int(preview["damage"]) <= 0:
                continue
            var damage := int(preview["damage"])
            var score := damage * 12 - int(preview["counter_damage"]) * 9
            if int(preview["attacker_hp"]) <= 0 and not bool(preview["defeated"]):
                score -= 250
            var lethal := bool(preview["defeated"])
            # Prefer the more dangerous enemy when damage/kill is otherwise equal.
            score += int(enemy.get("attack", 0)) * 2
            # A recruit fires at the first thing in range.
            if best_hit.is_empty() or (not recruit and ((lethal and not best_lethal) or (lethal == best_lethal and score > hit_score))):
                hit_score = score
                best_lethal = lethal
                best_hit = {"unit_id": str(unit["id"]), "enemy_id": str(enemy["id"])}
    # An expendable attack consumes its platform even on a lethal hit.
    # Recruit first when that platform is our only survivor. A recruit that
    # has already acted still keeps the faction alive on the next decision.
    if living_allies == 1 and not best_hit.is_empty() and friends[0].get("role","") in BattleActions.ONE_WAY_ROLES:
        var reserve: Dictionary = _produce_reinforcements(state,knowledge,enemies)
        if reserve.get("valid",false):
            return reserve
        # Mutual elimination has no winner. Never inspect the hidden roster
        # to distinguish a final opponent from the only opponent in sight.
        if best_lethal and enemies.size() == 1:
            return _idle_snapshot(state)
    var tiles := Callable()
    if level == VETERAN or strategist:
        var strike_sight: Dictionary = _current_cells(state,faction,sight) if Visibility.enabled(state) else {}
        tiles = func(unit):
            return _reachable_for(knowledge,unit).keys().filter(func(cell):
                return cell != unit["pos"] and (not Visibility.enabled(state) or strike_sight.has(cell)) and not layers.has(Vector3i(cell.x,cell.y,1 if Domains.layer(unit) == Domains.AIR else 0)))
        var chosen: Dictionary = Strategist.plan(knowledge,friends,enemies,tiles) if strategist else Strike.plan(knowledge,friends,enemies,tiles)
        var strike: Dictionary = Strike.order(state,chosen)
        if strike.get("valid",false):
            return strike
        # Whatever else is in range is not worth the return fire.
        best_hit = {}
        best_lethal = false
    # Guaranteed eliminations always take precedence. Otherwise preserve a
    # critically wounded soldier if a visible enemy can defeat it next turn
    # and a genuinely safe, currently visible destination exists.
    if best_lethal:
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
            # Match the actual strike, including cover and terrain. A one-use
            # platform cannot afford to rank targets using bare base stats.
            var impact: Dictionary = BattleActions.public_preview_exchange(ally,enemy,knowledge["terrain"],knowledge.get("economy",{}),knowledge["units"],knowledge.get("camps",[]))
            # A one-use platform must never consume itself for zero damage.
            if not impact.get("valid", false) or int(impact["damage"]) <= 0:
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

    var withdrawal: Dictionary = {} if recruit else _defensive_retreat(state, knowledge, friends, enemies, occupied, sight)
    if withdrawal.get("valid", false):
        return withdrawal

    # Moving no longer spends an attack. Set up a guaranteed elimination
    # *this turn* before wasting that opportunity on a nonlethal hit or relay
    # race. Use only observed enemies and terrain known to this faction.
    var finish_setup: Dictionary = {} if recruit or strategist else _advance_finishing_hit(state, knowledge, friends, enemies, occupied, sight)
    if finish_setup.get("valid", false):
        return finish_setup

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

    # Commit relay occupants before discretionary moves, after critical
    # combat and supply. Ownership still changes only at end_turn.
    var relay_claims := {}
    if knowledge.get("control") is Dictionary:
        relay_claims = _commit_captures(knowledge["control"]["nodes"],layers,faction,false)

    # Safeguard one already-owned, empty relay when an *observed* enemy can
    # legally take that tile on its next turn. This comes after lethal attacks
    # and danger-aware retreat, before chasing further objectives.
    var defense: Dictionary = _defend_relay(state, knowledge, friends, enemies, occupied, sight)
    if defense.get("valid", false):
        return defense

    # Signal victory can be more urgent than another purchase or city.
    # Only public scores trigger the policy; observed ownership and legal
    # visible endpoints determine the actual move.
    if bool(options.get("relay_urgency",false)) and _relay_urgent(knowledge):
        var urgent: Dictionary = _urgent_relay_capture(state, knowledge, friends, sight)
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

    # With few deployment orders and no immediate target, contest the
    # scoring objective before committing the whole opening to cities.
    if knowledge.has("control") and Session.Progression.enabled(state.get("economy",{})) and state.economy.turn<2:
        var opening:Dictionary=_advance_relay(state,knowledge,friends,occupied,sight,relay_claims,memory["routes"])
        if opening.get("valid",false):
            return opening

    # Urban commitments come after urgent relay defense. A second unit
    # can now pursue a different objective instead of chasing the first.
    var urban_claims := {}
    if knowledge.has("economy"):
        var piers:Dictionary=Economy.coastal_capture_cells(knowledge,faction)
        urban_claims = _commit_captures(knowledge["economy"]["sites"],layers,faction,true,piers)
    var fields: Dictionary = memory["routes"]
    var ride: Dictionary = TransportPlanner.step(state,knowledge,friends,urban_claims,
        _current_cells(state,faction,sight) if Visibility.enabled(state) else {},
        func(site,soldier): return _cached_objective_route(fields,knowledge["terrain"],site["pos"],_blocked_for(knowledge,soldier),
            Weather.from_state(knowledge),Weather.traction(soldier),false,site["kind"] == "shipyard"))
    if ride.get("valid",false):
        return ride
    var jamming: Dictionary = TransportPlanner.shield(state,knowledge,friends,enemies,
        _current_cells(state,faction,sight) if Visibility.enabled(state) else {})
    if jamming.get("valid",false):
        return jamming
    var urban_action: Dictionary = _capture_urban_site(state, knowledge, friends, occupied, sight, urban_claims, memory["routes"])
    if urban_action.get("valid", false):
        return urban_action
    if state.has("camp_rules"):
        var camp_order:Dictionary=CampPlanner.step(state,knowledge,friends,enemies)
        if camp_order.get("valid",false):
            return camp_order
        CampPlanner.hold_service_occupants(knowledge,friends,faction)
    var reinforcement: Dictionary = _produce_reinforcements(state, knowledge, enemies) if figures.is_empty() else Strategist.recruit(state,knowledge,enemies,figures,memory)
    if reinforcement.get("valid", false):
        return reinforcement

    # A signal-relay match offers an alternative strategic objective.
    # Prioritize reaching a neutral or opposing relay after immediate combat.
    var objective_action: Dictionary = _advance_relay(state, knowledge, friends, occupied, sight, relay_claims, memory["routes"])
    if objective_action.get("valid", false):
        return objective_action
    if enemies.is_empty():
        return _reconnoiter(state, knowledge, friends, occupied, sight) if Visibility.enabled(state) else _idle_snapshot(state)

    var hold: float = figures.get("hold",0.0)
    # Few buildings left that belong to nobody: from here on the army decides.
    if hold > 0.0 and knowledge["economy"]["sites"].filter(func(site): return int(site.get("owner",-1)) == -1).size()*4 <= knowledge["economy"]["sites"].size():
        var careful := func(unit): return not Domains.targets(unit).is_empty() and Strike.value(unit) > float(figures["dear"])
        var armed: Array = friends.filter(careful)
        var position: Dictionary = Strategist.settle(state,knowledge,armed,enemies,tiles,func(unit):
            return _cached_approach_field(memory["approach"],knowledge["terrain"],enemies.filter(func(enemy): return Domains.can_attack(unit,enemy)),_blocked_for(knowledge,unit),unit,Weather.from_state(knowledge)),hold)
        if position.get("valid",false):
            return position
        friends = friends.filter(func(unit): return not careful.call(unit))
    var approach: Dictionary = _tactical_approach(state, knowledge, friends, enemies, sight, memory["approach"])
    return approach if approach.get("valid",false) else _idle_snapshot(state)

# Successful orders already return a fresh authoritative state. Only
# the no-order response needs its own detached snapshot of the input.
static func _idle_snapshot(state: Dictionary) -> Dictionary:
    return {"valid": false, "state": state.duplicate(true), "action": "none"}

# Only share a projection within one synchronous decision. Independent
# selector calls compute their own sight. Session always validates the
# actual order again, including any change of sight after movement.
static func _current_cells(state: Dictionary, side: int, sight: Dictionary) -> Dictionary:
    if sight.has("visible"):
        return sight["visible"]
    return Visibility.visible_cells(state, side)

static func _tactical_approach(state: Dictionary, knowledge: Dictionary, friends: Array, enemies: Array, sight: Dictionary = {}, approach_cache: Dictionary = {}) -> Dictionary:
    var idle := {"valid":false}
    var faction: int = int(state["faction"])
    # Pick the destination that meaningfully reduces route cost toward a
    # firing cell within this specific unit's attack range. Reverse Dijkstra
    # accounts for water and terrain
    # costs, unlike Manhattan pursuit that runs into impassable walls.
    # A remembered tile is usable for routing, but Session.move requires
    # its endpoint to be in current sight. Do not score impossible orders.
    var fog: bool = Visibility.enabled(state)
    var visible: Dictionary = _current_cells(state, faction, sight) if fog else {}
    var best_score := -99999999
    var best_id := ""
    var best_cell := Vector2i(-1, -1)
    var weather: String = Weather.from_state(knowledge)
    for unit in friends:
        if bool(unit.get("moved", false)):
            continue
        # Keep established support/recon movement: an unarmed observer is
        # allowed to approach the front to reveal it. Armed units, however,
        # should never chase an incompatible combat domain.
        var targets: Array = []
        if Domains.targets(unit).is_empty():
            targets = enemies
        else:
            for enemy in enemies:
                if Domains.can_attack(unit,enemy):
                    targets.append(enemy)
        if targets.is_empty():
            continue
        var blocked: Array[Vector2i] = _blocked_for(knowledge, unit)
        var reachable: Dictionary = _reachable_for(knowledge, unit)
        var candidates: Array[Vector2i] = []
        for destination in reachable:
            var cell: Vector2i = destination
            if cell != unit["pos"] and (not fog or visible.has(cell)):
                candidates.append(cell)
        if candidates.is_empty():
            continue
        var route: Dictionary = _cached_approach_field(approach_cache,knowledge["terrain"],targets,blocked,unit,weather)
        var from_route := int(route.get(unit["pos"], 999999))
        var from_direct := _closest_enemy_distance(unit["pos"], targets)
        # Preserve exact row-major scoring and ties, without scanning every
        # map tile for a unit that can reach only a small local area.
        candidates.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
            return left.y < right.y or (left.y == right.y and left.x < right.x))
        for cell in candidates:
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
                var direct := _closest_enemy_distance(cell, targets)
                if direct >= from_direct:
                    continue
                score = 0 - direct * 100 - travel
            if score > best_score or (score == best_score and _prefer_cell(cell,best_cell,faction)):
                best_score = score
                best_id = str(unit["id"])
                best_cell = cell
    if not best_id.is_empty():
        var moved: Dictionary = Session.move(state, best_id, best_cell)
        if moved.get("valid", false):
            moved["action"] = "move"
            moved["unit_id"] = best_id
            moved["destination"] = best_cell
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

# Reaches already worked out, in the private projection of this decision.
const REACH := "known_reach"
const KEPT_REACHES := 400

static func _reachable_for(knowledge: Dictionary, mover: Dictionary) -> Dictionary:
    var points: int = Logistics.movement_budget(mover)
    var blocked: Array[Vector2i] = _blocked_for(knowledge, mover)
    var transit: Array[Vector2i] = _transit_for(knowledge, mover)
    var motorized: bool = Logistics.road_fast(mover)
    var weather: String = Weather.from_state(knowledge)
    var kept: Variant = knowledge.get(REACH)
    if not kept is Dictionary:
        return Rules.reachable(mover["pos"], points, knowledge["terrain"],
            blocked, Domains.domain(mover), motorized, transit, weather, Weather.traction(mover))
    # Every step costs a point, or half on a road: whoever stands further
    # away changes nothing, and need not make this another question.
    var origin: Vector2i = mover["pos"]
    var radius: int = points*2 if motorized else points
    var near := func(cell: Vector2i) -> bool: return absi(cell.x-origin.x)+absi(cell.y-origin.y) <= radius
    blocked = blocked.filter(near)
    transit = transit.filter(near)
    var key: Array = [origin,points,Domains.domain(mover),motorized,weather,Weather.traction(mover),blocked,transit]
    if kept.has(key):
        return kept[key]
    var reach: Dictionary = Rules.reachable(origin, points, knowledge["terrain"],
        blocked, Domains.domain(mover), motorized, transit, weather, Weather.traction(mover))
    reach.make_read_only()
    if kept.size() >= KEPT_REACHES:
        kept.clear()
    kept[key] = reach
    return reach

static func _ground_occupied(knowledge: Dictionary, cell: Vector2i) -> bool:
    for occupant in knowledge.get("units", []):
        if occupant is Dictionary and int(occupant.get("hp", 0)) > 0 and Domains.domain(occupant) == Domains.GROUND and occupant.get("pos") == cell:
            return true
    return false

# Economic strategy with only side-owned credits, observed enemies and
# explored urban locations. Decisions are deterministic and bounded.
static func _produce_reinforcements(state: Dictionary, knowledge: Dictionary, enemies: Array) -> Dictionary:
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
    # Identical rejected purchases cannot become legal until state changes.
    var reserved:int=int(CampPlanner.service_reservation(knowledge,faction)["cost"])
    var unique_priorities: Array[String] = []
    for role in priorities:
        if not unique_priorities.has(role):
            unique_priorities.append(role)
    for site in knowledge["economy"]["sites"]:
        if site["kind"] != "factory" or int(site.get("owner",-1)) != faction:
            continue
        var factory: Vector2i = site["pos"]
        for role in unique_priorities:
            if reserved>0 and int(knowledge["economy"]["credits"][faction])-Economy.cost(role)<reserved:
                continue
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
        observed_armor = observed_armor or str(enemy.get("role","")) in ["tank","ifv","apc"]
    var strategy: Dictionary = SupplyStrategy.assess(knowledge, faction)
    var reserved:int=int(CampPlanner.service_reservation(knowledge,faction)["cost"])
    var priorities := {
        "factory":["line","infantry_commando","engineer","infantry_sniper","bulwark","infantry_medic","infantry_logistic"],
        "armor_plant":["tank","ifv","apc","logistics"],
        "artillery_depot":["mobile_aa","spg","sam","artillery","mlrs","ew"],
        "drone_center":["uav_recon","fpv","loitering"],
        "airbase":["attack_heli","fighter","ucav","bomber","transport_heli"],
        "shipyard":["patrol","missile_boat","corvette","frigate","submarine","destroyer","usv","landing_ship"]
    }
    # Use known logistical demand, not hidden enemy state, when deciding
    # whether to invest in the first supply truck.
    var sites: Array = knowledge["economy"]["sites"]
    if bool(strategy.get("need_truck", false)):
        priorities["armor_plant"] = ["logistics","tank","ifv","apc"]
        # The truck comes before any other purchase of the turn.
        sites = sites.filter(func(site): return site["kind"] == "armor_plant")+sites.filter(func(site): return site["kind"] != "armor_plant")
    if observed_air:
        priorities["artillery_depot"] = ["mobile_aa","sam","spg","artillery","mlrs","ew"]
        priorities["airbase"] = ["fighter","attack_heli","ucav","bomber","transport_heli"]
    if observed_armor:
        priorities["factory"] = ["infantry_commando","line","engineer","infantry_sniper","bulwark","infantry_medic","infantry_logistic"]
        priorities["drone_center"] = ["fpv","loitering","uav_recon"]
    var saving := 0
    if _plans and not bool(strategy.get("need_truck", false)):
        var wish: Dictionary = _heavy_wish(knowledge,faction,counts,observed_air)
        var bank: int = int(knowledge["economy"]["credits"][faction])
        if not wish.is_empty():
            var price: int = Economy.cost(wish["role"])
            if bank-price >= reserved and SupplyStrategy.can_spend_on_recruitment(state,faction,wish["role"],price,strategy):
                var heavy: Dictionary = Session.purchase(state,wish["site"],wish["role"])
                if heavy.get("valid",false):
                    heavy["action"] = "produce"
                    heavy["factory"] = wish["site"]
                    heavy["reason"] = "modern_reinforce"
                    return heavy
            # Out of reach by one income: nothing else may eat into it.
            saving = maxi(0,price-Economy.income_for(knowledge["economy"],faction))
    for site in sites:
        if int(site.get("owner",-1)) != faction:
            continue
        var kind: String = str(site["kind"])
        if not priorities.has(kind):
            continue
        var candidates: Array = []
        for role in priorities[kind]:
            # Guards take the buildings that pay for everything else.
            if int(counts.get(role,0)) < (3 if role == "line" else 1):
                candidates.append(role)
        for role in priorities[kind]:
            if not candidates.has(role):
                candidates.append(role)
        for role in candidates:
            if reserved>0 and int(knowledge["economy"]["credits"][faction])-Economy.cost(role)<reserved:
                continue
            if not SupplyStrategy.can_spend_on_recruitment(state, faction, role, Economy.cost(role), strategy):
                continue
            if not Economy.can_purchase(state, site["pos"], role):
                continue
            if saving > 0 and int(knowledge["economy"]["credits"][faction])-Economy.cost(role) < saving:
                continue
            if role == "ew" and (int(counts.get("ew",0)) > 0 or not enemies.any(func(enemy): return enemy.get("role","") in TransportPlanner.Electronic.LINKED)):
                continue # Only drones justify a jammer.
            if role == "landing_ship" and not TransportPlanner.needs_ship(knowledge,faction):
                continue
            var order: Dictionary = Session.purchase(state,site["pos"],role)
            if order.get("valid",false):
                order["action"] = "produce"
                order["factory"] = site["pos"]
                order["reason"] = "modern_reinforce"
                return order
    return none

# Once there are enough guards to take buildings, the next heavy unit worth
# having: the one it has fewest of, among those its own installations make.
static var HEAVY := {"armor_plant":["tank","ifv"],"artillery_depot":["artillery","mobile_aa"],"airbase":["attack_heli","fighter"]}
const ENOUGH_GUARDS := 3
# Money left when the armour workshop is improved, before anything else. In
# 40 duels with fog and 40 without (24-dic), saving for tanks and opening
# their workshop sooner won; improving the towns sooner lost, and was dropped.
const PLANT_RESERVE := 500
# Set at every step: a recruit buys whatever it can afford at the moment.
static var _plans := true

static func _heavy_wish(knowledge: Dictionary, faction: int, counts: Dictionary, air: bool) -> Dictionary:
    if int(counts.get("line",0))+int(counts.get("infantry_commando",0)) < ENOUGH_GUARDS:
        return {}
    var economy: Dictionary = knowledge["economy"]
    var reach: int = int(economy["credits"][faction])+Economy.income_for(economy,faction)
    var best: Dictionary = {}
    var least := 999
    for site in economy["sites"]:
        if int(site.get("owner",-1)) != faction or not HEAVY.has(site["kind"]) or int(site["produced_turn"]) == int(economy["turn"]) or not Session.Commands.same(economy,site,Session.Commands.active(economy)):
            continue
        for role in HEAVY[site["kind"]]:
            if Economy.cost(role) > reach or not Session.Progression.allows(economy,site,role) or (role == "fighter" and not air):
                continue
            # Two tanks for every other machine.
            var owned: int = int(counts.get(role,0))*(1 if role == "tank" else 2)+(0 if role == "tank" or (role == "mobile_aa" and air) else 1)
            if owned < least:
                least = owned
                best = {"role":role,"site":site["pos"]}
    return best

# Use the same eligibility as UrbanEconomy and RelayControl. The index
# includes living allies that already acted, unlike the mobile candidates.
# Units are references into this decision's private observation only.
static func _commit_captures(targets: Array, layers: Dictionary, side: int, urban: bool, piers:Dictionary={}) -> Dictionary:
    var claims := {}
    for target in targets:
        if target.get("owner",-1) == side:
            continue
        var cell: Vector2i = target["pos"]
        var access:Vector2i=piers.get(cell,cell)
        var occupant: Dictionary = layers.get(Vector3i(access.x,access.y,0),{})
        if occupant.get("faction",-1) != side or Domains.domain(occupant) != Domains.GROUND:
            continue
        if urban and not Economy.can_capture(occupant):
            continue
        claims[cell] = true
        if Turns.can_move(occupant,side):
            occupant["moved"] = true
    return claims

static func _capture_urban_site(state: Dictionary, knowledge: Dictionary, friends: Array, occupied: Array[Vector2i], sight: Dictionary = {}, claims: Dictionary = {}, route_cache: Dictionary = {}) -> Dictionary:
    var idle := {"valid":false}
    if not knowledge.has("economy") or not knowledge.get("economy") is Dictionary:
        return idle
    var faction: int = int(state.get("faction",-1))
    var fog: bool = Visibility.enabled(state)
    var visible: Dictionary = _current_cells(state, faction, sight) if fog else {}
    var explored: Dictionary = Visibility.explored_cells(state,faction) if fog else {}
    var best_score := -99999999
    var best_id := ""
    var best_cell := Vector2i(-1,-1)
    var best_kind := ""
    var weather: String = Weather.from_state(knowledge)
    var parties: Array = []
    # What somebody can already get: a site too far away to equal it is not
    # worth measuring. On the largest maps that is nearly all of them.
    var assured := -99999999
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
        # Filter once, retaining reachable insertion order for objective ties.
        var candidates: Array[Vector2i] = []
        for destination in reachable:
            var cell: Vector2i = destination
            if cell != unit["pos"] and (not fog or visible.has(cell)):
                candidates.append(cell)
        if candidates.is_empty():
            continue
        var stride := 0
        for cell in candidates:
            stride = maxi(stride,_straight(unit["pos"],cell))
        var cheapest := 99
        for cost in _terrain_cost_lookup("ground",Logistics.road_fast(unit),weather,Weather.traction(unit)).values():
            if int(cost) >= 0:
                cheapest = mini(cheapest,int(cost))
        var party := {"unit":unit,"blockers":blockers,"reachable":reachable,"cells":candidates,"goals":[]}
        var nearest: Dictionary = {}
        for site in knowledge["economy"]["sites"]:
            if int(site.get("owner",-1)) == faction:
                continue
            var target: Vector2i = site["pos"]
            # Neither the player's board nor the AI knows unexplored
            # installations under fog. Explored but unseen = valid lead.
            if fog and not explored.has(target):
                continue
            if claims.has(target) or target in blockers:
                continue
            # The most it could be worth: straight there, by the best ground.
            var steps: int = maxi(0,_straight(unit["pos"],target)-stride-int(site["kind"] == "shipyard"))
            var least: int = ceili(steps*cheapest/2.0)
            var goal := {"site":site,"steps":steps,"most":100000-least*100+(15000 if site["kind"] == "city" else 10000)+(50000 if least == 0 else 0)}
            party["goals"].append(goal)
            if nearest.is_empty() or steps < nearest["steps"]:
                nearest = goal
        if not nearest.is_empty():
            parties.append(party)
            assured = maxi(assured,_best_advance(party,nearest["site"],knowledge["terrain"],weather,route_cache,-99999999,Vector2i(-1,-1),faction)["score"])
    for party in parties:
        for goal in party["goals"]:
            if goal["most"] < maxi(best_score,assured):
                continue
            var advance: Dictionary = _best_advance(party,goal["site"],knowledge["terrain"],weather,route_cache,best_score,best_cell,faction)
            if advance["found"]:
                best_score = advance["score"]
                best_cell = advance["cell"]
                best_id = str(party["unit"]["id"])
                best_kind = str(goal["site"]["kind"])
    if best_id.is_empty():
        return idle
    var order: Dictionary = Session.move(state,best_id,best_cell)
    if not order.get("valid",false):
        return idle
    order["action"] = "move"
    order["reason"] = "capture_city" if best_kind == "city" else "capture_factory"
    order["unit_id"] = best_id
    order["destination"] = best_cell
    return order

static func _straight(from: Vector2i, to: Vector2i) -> int:
    return absi(from.x-to.x)+absi(from.y-to.y)

# The best stop of a unit on its way to a site, if it beats the one given.
static func _best_advance(party: Dictionary, site: Dictionary, terrain: Array, weather: String, route_cache: Dictionary, best_score: int, best_cell: Vector2i, faction: int) -> Dictionary:
    var unit: Dictionary = party["unit"]
    var result := {"found":false,"score":best_score,"cell":best_cell}
    var route: Dictionary = _cached_objective_route(route_cache,terrain,site["pos"],party["blockers"],weather,Weather.traction(unit),Logistics.road_fast(unit),site["kind"] == "shipyard")
    var current_cost: int = int(route.get(unit["pos"],999999))
    if current_cost == 0 or current_cost >= 999999:
        return result
    var reachable: Dictionary = party["reachable"]
    var bonus: int = 115000 if site["kind"] == "city" else 110000
    for destination in party["cells"]:
        var left: int = int(route.get(destination,999999))
        if left >= current_cost:
            continue
        var score: int = bonus-left*100-int(reachable[destination])*3+(50000 if left == 0 else 0)
        if score > result["score"] or (score == result["score"] and _prefer_cell(destination,result["cell"],faction)):
            result = {"found":true,"score":score,"cell":destination}
    return result

# Tactical one-step lookahead for a guaranteed elimination:
# use the legitimate move action and then check if the already observed
# target remains visible and attackable. Planning never reads a hidden
# opponent's position, attributes or map terrain.
static func _advance_finishing_hit(state: Dictionary, knowledge: Dictionary, friends: Array, enemies: Array, occupied: Array[Vector2i], sight: Dictionary = {}) -> Dictionary:
    var none := {"valid": false}
    # A move plus the promised finishing attack needs two orders. Do not
    # spend the last limited opening order on an impossible same-phase kill.
    if Opening.remaining(state) == 1 or enemies.is_empty():
        return none
    var faction: int = int(state["faction"])
    var fog: bool = Visibility.enabled(state)
    var visible: Dictionary = _current_cells(state, faction, sight) if fog else {}
    var best_score := -999999
    var best_cell := Vector2i(-1,-1)
    var best_order: Dictionary = {}
    for ally in friends:
        if not Turns.can_move(ally, faction) or not Logistics.can_fire(ally):
            continue
        # Domain compatibility does not depend on the candidate position.
        # Avoid routing units that cannot strike any observed opponent.
        var compatible: Array = []
        for enemy in enemies:
            if Domains.can_attack(ally,enemy):
                compatible.append(enemy)
        if compatible.is_empty():
            continue
        var reachable: Dictionary = _reachable_for(knowledge, ally)
        # Search only legal endpoints. Preserve the exact row-major order
        # of the former full-grid scan (including equal-score tie behavior).
        var candidates: Array[Vector2i] = []
        for destination in reachable:
            var cell: Vector2i = destination
            if cell != ally["pos"] and (not fog or visible.has(cell)):
                candidates.append(cell)
        candidates.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
            return left.y < right.y or (left.y == right.y and left.x < right.x))
        # Reuse a private projection; preview and range checks are pure.
        # Only its position changes, never the observed or real unit.
        var attacker: Dictionary = ally.duplicate(true)
        for enemy in compatible:
            for cell in candidates:
                attacker["pos"] = cell
                if not Turns.in_attack_range(attacker, enemy):
                    continue
                var simulated: Dictionary = BattleActions.public_preview_exchange(attacker,enemy,knowledge["terrain"],knowledge.get("economy",{}),knowledge["units"],knowledge.get("camps",[]))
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
static func _defensive_retreat(state: Dictionary, knowledge: Dictionary, friends: Array, enemies: Array, occupied: Array[Vector2i], sight: Dictionary = {}) -> Dictionary:
    var idle := {"valid": false}
    var faction: int = int(state.get("faction", -1))
    var fog: bool = Visibility.enabled(state)
    var visible: Dictionary = _current_cells(state, faction, sight) if fog else {}
    var best_id := ""
    var best_cell := Vector2i(-1, -1)
    var best_score := -999999
    for ally in friends:
        if bool(ally.get("moved", false)):
            continue
        var hp: int = int(ally.get("hp", 0))
        if hp <= 0 or hp > 3:
            continue
        var threatened := false
        for enemy in enemies:
            if not Turns.in_attack_range(enemy, ally):
                continue
            # A hostile attacker is assumed armed; its actual stock is private.
            var threat: Dictionary = enemy.duplicate(true)
            if threat.has("ammo"):
                threat["ammo"] = 1
            var incoming: Dictionary = BattleActions.public_preview_exchange(threat,ally,knowledge["terrain"],knowledge.get("economy",{}),knowledge["units"],knowledge.get("camps",[]))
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
                if not Turns.in_attack_range(enemy, hypothetical):
                    continue
                # Range alone is not a threat. Check actual public damage
                # (including terrain/flanks) without private enemy stock.
                var threat: Dictionary = enemy.duplicate(true)
                threat.erase("ammo")
                var forecast: Dictionary = BattleActions.public_preview_exchange(threat,hypothetical,knowledge["terrain"],knowledge.get("economy",{}),knowledge["units"],knowledge.get("camps",[]))
                if forecast.get("valid",false) and int(forecast["damage"]) > 0:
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
static func _reconnoiter(state: Dictionary, knowledge: Dictionary, friends: Array, occupied: Array[Vector2i], sight: Dictionary = {}) -> Dictionary:
    var idle := {"valid": false, "state": state.duplicate(true), "action": "none"}
    var faction := int(state.get("faction", -1))
    var visible: Dictionary = _current_cells(state, faction, sight)
    var explored: Dictionary = Visibility.explored_cells(state, faction)
    var best_score := 0
    var best_id := ""
    var best_cell := Vector2i(-1, -1)
    var best_reason := "scout"
    # A remembered sighting is a search lead, NOT a live target or location
    # feed. Never consult the current hidden enemy position or HP.
    var sightings: Dictionary = Visibility.last_known_contacts(state, faction)
    var dims: Vector2i = Rules.map_size(knowledge["terrain"])
    # Coverage only depends on the current snapshot, endpoint and radius.
    # Share it between overlapping friendly scouts within this one call.
    var coverage: Dictionary = {}
    for unit in friends:
        if bool(unit.get("moved", false)):
            continue
        var reachable: Dictionary = _reachable_for(knowledge, unit)
        var radius: int = clampi(int(unit.get("vision", Visibility.DEFAULT_VISION)), 1, Visibility.MAX_VISION)
        var candidates: Array[Vector2i] = []
        for destination in reachable:
            var cell: Vector2i = destination
            if cell != unit["pos"] and visible.has(cell):
                candidates.append(cell)
        candidates.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
            return left.y < right.y or (left.y == right.y and left.x < right.x))
        for cell in candidates:
            var key := Vector3i(cell.x,cell.y,radius)
            if not coverage.has(key):
                var discovered := 0
                var swept := 0
                for dy in range(maxi(0,cell.y-radius),mini(dims.y-1,cell.y+radius)+1):
                    var span: int = radius-absi(dy-cell.y)
                    for dx in range(maxi(0,cell.x-span),mini(dims.x-1,cell.x+span)+1):
                        var unveiled := Vector2i(dx,dy)
                        if not explored.has(unveiled):
                            discovered += 1
                        elif not visible.has(unveiled):
                            swept += 1
                coverage[key] = Vector2i(discovered,swept)
            var counts: Vector2i = coverage[key]
            var discovery: int = counts.x
            var sweep: int = counts.y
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
static func _defend_relay(state: Dictionary, knowledge: Dictionary, friends: Array, enemies: Array, occupied: Array[Vector2i], sight: Dictionary = {}) -> Dictionary:
    var idle := {"valid": false}
    if not knowledge.get("control") is Dictionary or enemies.is_empty():
        return idle
    var faction: int = int(state["faction"])
    var fog: bool = Visibility.enabled(state)
    var visible: Dictionary = _current_cells(state, faction, sight) if fog else {}
    var best_id := ""
    var best_cell := Vector2i(-1, -1)
    var best_score := -999999
    # Reachability is identical for every relay in this immutable decision.
    # Cache by unique unit ID only for this call; never across state changes.
    var enemy_reach: Dictionary = {}
    var friendly_reach: Dictionary = {}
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
            # Assume a visible hostile platform can use its public movement
            # allowance, not its private remaining fuel. No new action is made.
            var enemy_id: String = str(enemy["id"])
            if not enemy_reach.has(enemy_id):
                var threat: Dictionary = enemy.duplicate(true)
                threat.erase("fuel")
                enemy_reach[enemy_id] = _reachable_for(knowledge,threat)
            var approach: Dictionary = enemy_reach[enemy_id]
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
            var ally_id: String = str(ally["id"])
            if not friendly_reach.has(ally_id):
                friendly_reach[ally_id] = _reachable_for(knowledge,ally)
            var reachable: Dictionary = friendly_reach[ally_id]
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
static func _urgent_relay_capture(state: Dictionary, knowledge: Dictionary, friends: Array, sight: Dictionary = {}) -> Dictionary:
    var idle := {"valid":false}
    if not _relay_urgent(knowledge):
        return idle
    var side: int = int(knowledge.get("faction",-1))
    if side not in [0,1]:
        return idle
    var fog: bool = Visibility.enabled(state)
    var visible: Dictionary = _current_cells(state, side, sight) if fog else {}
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

static func _advance_relay(state: Dictionary, knowledge: Dictionary, friends: Array, occupied: Array[Vector2i], sight: Dictionary = {}, claims: Dictionary = {}, route_cache: Dictionary = {}) -> Dictionary:
    var idle := {"valid": false}
    if not knowledge.get("control") is Dictionary:
        return idle
    var faction: int = int(state["faction"])
    var visible: Dictionary = _current_cells(state, faction, sight) if Visibility.enabled(state) else {}
    var best_score := -999999
    var best_id := ""
    var best_cell := Vector2i(-1, -1)
    var weather: String = Weather.from_state(knowledge)
    for unit in friends:
        if bool(unit.get("moved", false)) or Domains.domain(unit) != Domains.GROUND:
            continue
        var blocked: Array[Vector2i] = _blocked_for(knowledge, unit)
        var reachable: Dictionary = _reachable_for(knowledge, unit)
        # Filter once, retaining reachable insertion order for objective ties.
        var candidates: Array[Vector2i] = []
        for destination in reachable:
            var cell: Vector2i = destination
            if cell != unit["pos"] and (not Visibility.enabled(state) or visible.has(cell)):
                candidates.append(cell)
        if candidates.is_empty():
            continue
        for relay in knowledge["control"]["nodes"]:
            if int(relay["owner"]) == faction:
                continue
            var target: Vector2i = relay["pos"]
            if claims.has(target) or target in blocked:
                continue # No teleporting onto an occupied relay.
            var route: Dictionary = _cached_objective_route(route_cache,knowledge["terrain"],target,blocked,weather,Weather.traction(unit),Logistics.road_fast(unit))
            var current_cost: int = int(route.get(unit["pos"], 999999))
            if current_cost >= 999999 or current_cost == 0:
                continue
            for cell in candidates:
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
# Identical target/blocker/weather/chassis inputs produce the same reverse
# distance field. Cache only within one immutable selector call; reachability
# remains unit-specific (fuel, movement budget, allied transit). Bound retained
# fields to avoid unbounded memory on large modern economy maps.
const KEPT_ROUTES := 16
const KEPT_APPROACHES := 8

static func _cached_objective_route(cache: Dictionary, terrain: Array, target: Vector2i, blocked: Array[Vector2i], weather: String, traction: String, motorized: bool, shore:bool=false) -> Dictionary:
    var key: String = str([target,blocked,weather,traction,motorized,shore])
    if cache.has(key):
        return cache[key]
    var route: Dictionary = _route_to_relay(terrain,target,blocked,weather,traction,motorized,shore)
    if cache.size() >= KEPT_ROUTES:
        cache.erase(cache.keys()[0]) # The oldest one.
    cache[key] = route
    return route

static func _route_to_relay(terrain: Array, target: Vector2i, blocked: Array[Vector2i], weather: String = "clear", traction: String = "foot", motorized: bool = false, shore:bool=false) -> Dictionary:
    var distances: Dictionary = {}
    if not Rules.valid_terrain(terrain) or not Rules.inside(target,terrain) or target in blocked:
        return distances
    var costs: Dictionary = _terrain_cost_lookup("ground",motorized,weather,traction)
    var dims: Vector2i = Rules.map_size(terrain)
    var bounds := Rect2i(Vector2i.ZERO,dims)
    var blocked_set: Dictionary = _blocked_lookup(blocked)
    # One reverse field for all passable piers. Never order a ground
    # unit into water or infer unseen shore terrain from the live board.
    var queue: Array[Vector2i] = []
    for offset in (Rules.DIRECTIONS if shore else [Vector2i.ZERO]):
        var goal:Vector2i=target+offset
        if bounds.has_point(goal) and not blocked_set.has(goal) and int(costs[terrain[goal.y][goal.x]])>=0:
            distances[goal]=0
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

# The reverse field depends on firing geometry and public terrain, not
# the unit's origin, fuel, HP or individual movement allowance.
# Preserve target order and layer-specific blockers. This cache is local
# to one tactical selector invocation, or to the turn that asked for it.
static func _cached_approach_field(cache: Dictionary, terrain: Array, enemies: Array, blocked: Array[Vector2i], attacker: Dictionary, weather: String) -> Dictionary:
    var goals: Array[Vector2i] = []
    for enemy in enemies:
        if Domains.can_attack(attacker,enemy):
            goals.append(enemy["pos"])
    var key: String = str([goals,blocked,Domains.domain(attacker),Logistics.road_fast(attacker),
        Weather.traction(attacker),int(attacker.get("attack_min_range",1)),int(attacker.get("attack_range",1)),weather])
    if cache.has(key):
        return cache[key]
    var field: Dictionary = _approach_costs(terrain,enemies,blocked,attacker,weather)
    if cache.size() >= KEPT_APPROACHES:
        cache.erase(cache.keys()[0])
    cache[key] = field
    return field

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

# Once the field force has acted, fund the missing specialist before a
# discretionary refit. Infer need from observed units and our own roster.
# An armed aircraft needs an immediate response, not a two-phase SAM plan.
static func _plan_specialist(state:Dictionary, knowledge:Dictionary, enemies:Array)->Dictionary:
    if state.has("opening"):
        return {}
    var side:int=state.faction
    var economy:Dictionary=knowledge.economy
    if SupplyStrategy.produced_this_phase(knowledge,side)>0:
        return {}
    var armor:=false
    var recon:=false
    for enemy in enemies:
        if Domains.domain(enemy)==Domains.AIR and enemy.attack>0:
            return {}
        armor=armor or enemy.get("role","") in ["tank","ifv","apc"]
        recon=recon or enemy.get("role","")=="uav_recon"
    var engineer:bool=state.has("camp_rules")
    if not (armor or recon or engineer):
        return {}
    for unit in knowledge.units:
        if unit.faction!=side or unit.hp<=0:
            continue
        if unit.get("role","") in ["tank","piercer","infantry_commando"]:
            armor=false
        if unit.get("role","")=="engineer":
            engineer=false
        if Domains.AIR in Domains.targets(unit) and Logistics.can_fire(unit):
            recon=false
    var strategy:Dictionary=SupplyStrategy.assess(knowledge,side)
    var reserve:int=maxi(int(strategy.reserve),int(CampPlanner.service_reservation(knowledge,side).cost))
    for role in ["infantry_commando","sam","engineer"]:
        if (role=="infantry_commando" and not armor) or (role=="sam" and not recon) or (role=="engineer" and not engineer):
            continue
        var price:int=Economy.cost(role)
        if economy.credits[side]-price<reserve or not SupplyStrategy.can_spend_on_recruitment(state,side,role,price,strategy):
            continue
        for site in economy.sites:
            if site.owner!=side or site.kind!=Economy.producer_for(role,true) or site.produced_turn==economy.turn:
                continue
            if not Session.Progression.allows(economy,site,role):
                var offer:Dictionary=Session.Progression.next_upgrade(economy,site,side)
                if offer.is_empty() or economy.credits[side]-offer.cost-price<reserve:
                    continue
                return Session.upgrade_facility(state,site.pos)
            if Economy.can_purchase(state,site.pos,role):
                var order:Dictionary=Session.purchase(state,site.pos,role)
                if order.valid:
                    order.action="produce"
                    order.factory=site.pos
                    order.reason="specialist_"+role
                    return order
    return {}

# In elimination, do not spend the only recruitment slot on a factory
# when none of our live weapons can hit an observed domain. A UCAV can
# cross disconnected water basins where a patrol boat cannot give chase.
static func _cover_domain(state:Dictionary, knowledge:Dictionary, enemies:Array) -> Dictionary:
    if enemies.is_empty() or state.has("control") or state.has("opening"):
        return {}
    var side:int=state.faction
    var missing:Dictionary={}
    for enemy in enemies:
        missing[Domains.domain(enemy)]=true
    for ally in knowledge.units:
        if ally.faction!=side or ally.hp<=0 or not Logistics.can_fire(ally):
            continue
        for domain in Domains.targets(ally):
            missing.erase(domain)
    if missing.is_empty():
        return {}
    var strategy:Dictionary=SupplyStrategy.assess(knowledge,side)
    if SupplyStrategy.produced_this_phase(knowledge,side)>=SupplyStrategy.recruitment_limit(strategy):
        return {}
    var reserve:int=int(CampPlanner.service_reservation(knowledge,side).cost)
    var counters:Dictionary={
        Domains.NAVAL:["ucav","bomber","patrol","corvette","missile_boat"],
        Domains.AIR:["mobile_aa","fighter","sam","patrol"],
        Domains.GROUND:["line","infantry_commando","attack_heli","artillery"]
    }
    var unlock:Dictionary={}
    for domain in counters:
        if not missing.has(domain):
            continue
        for role in counters[domain]:
            var price:int=Economy.cost(role)
            if knowledge.economy.credits[side]-price<reserve or not SupplyStrategy.can_spend_on_recruitment(state,side,role,price,strategy):
                continue
            for site in knowledge.economy.sites:
                if site.owner!=side or site.kind!=Economy.producer_for(role,true) or site.produced_turn==knowledge.economy.turn:
                    continue
                if not Session.Progression.allows(knowledge.economy,site,role):
                    var offer:Dictionary=Session.Progression.next_upgrade(knowledge.economy,site,side)
                    if unlock.is_empty() and not offer.is_empty() and knowledge.economy.credits[side]-price-offer.cost>=reserve:
                        unlock=site
                    continue
                if Economy.can_purchase(state,site.pos,role):
                    var order:Dictionary=Session.purchase(state,site.pos,role)
                    if order.valid:
                        order.action="produce"
                        order.factory=site.pos
                        order.reason="cover_"+domain
                        return order
    if not unlock.is_empty():
        return Session.upgrade_facility(state,unlock.pos)
    return {}

# Shield the recruitment budget and invest at most once per side/turn.
# Skip front-line refits when a visible enemy can be engaged immediately.
static func _invest(state:Dictionary,friends:Array,enemies:Array,reserve:int)->Dictionary:
    var eco:Dictionary = state.economy
    var purse:int = eco.credits[state.faction]
    var budget:int = purse-reserve
    if budget<75 or Opening.remaining(state)>=0 or eco.turn<2:
        return {}
    for site in eco.sites:
        if site.owner==state.faction and site.get("produced_turn",-1)==eco.turn:
            return {}
    for ally in friends:
        var offers:Array = Evolution.offers(state,ally)
        if offers.is_empty() or offers[0].cost>budget:
            continue
        if enemies.any(func(target): return Turns.in_attack_range(ally,target)):
            continue
        var offer:Dictionary = offers.back() if ally.hp<=5 else offers.front()
        return Session.refit_unit(state,ally.id,offer.kit)
    var best:Dictionary = {}
    var score:int = -1
    for site in eco.sites:
        var offer:Dictionary = Session.Progression.next_upgrade(eco,site,state.faction)
        if offer.is_empty():
            continue
        if offer.cost>purse-(PLANT_RESERVE if _plans and site.kind=="armor_plant" else reserve):
            continue
        var value:int = 2 if site.kind=="city" else 1
        for ally in friends:
            if Economy.producer_for(ally.get("role",""),true)==site.kind and ally.pos.distance_squared_to(site.pos)<=1:
                value+=2
        if value>score:
            score=value
            best=site
    return Session.upgrade_facility(state,best.pos) if score>=0 else {}
