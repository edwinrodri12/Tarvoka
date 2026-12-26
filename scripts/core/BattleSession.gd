extends RefCounted
class_name TarvokaBattleSession

const Evolution = preload("res://scripts/core/UnitEvolution.gd")
const Powers = preload("res://scripts/core/CommanderPowers.gd")
const MoveActions = preload("res://scripts/core/MoveActions.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const BattleActions = preload("res://scripts/core/BattleActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Relays = preload("res://scripts/core/RelayControl.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const RoundLimit = preload("res://scripts/core/RoundLimit.gd")
const Progression = preload("res://scripts/core/FacilityProgression.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Camps = preload("res://scripts/core/CampTactics.gd")
const CampServices = preload("res://scripts/core/CampServices.gd")
const CampCombat = preload("res://scripts/core/CampCombat.gd")
const Roster = preload("res://scripts/core/UnitRosterContract.gd")
const Transport = preload("res://scripts/core/TroopTransport.gd")
const FogMovement = preload("res://scripts/core/FogMovement.gd")

# Scene-independent two-faction battle state. All operations return fresh dictionaries.
static func start(units: Array, terrain: Array, first_faction: int = 0, fog_enabled: bool = false, relay_mode: bool = false, economy_mode: bool = false, modern_mode: bool = false, balanced_opening: bool = false, weather: String = "clear", dynamic_weather: bool = false, facility_progression: bool = false, signal_target: int = Relays.DEFAULT_TARGET, moved: Dictionary = {}) -> Dictionary:
    # A malformed faction must never create an unplayable session.
    var faction: int = first_faction if first_faction in [0, 1] else 0
    var state: Dictionary = {"units": Turns.begin_turn(units, faction), "terrain": terrain.duplicate(true), "faction": faction, "winner": Turns.winner(units)}
    # Clear weather omits the field to preserve byte-for-byte compatibility
    # with legacy v1 battle states and existing no-climate tests.
    if Weather.valid(weather) and weather != Weather.CLEAR:
        state["weather"] = weather
    if dynamic_weather:
        # An explicit 'clear' field distinguishes dynamic clear from legacy
        # static clear without affecting legacy saved game serialization.
        state["weather"] = weather if Weather.valid(weather) else Weather.CLEAR
        state["weather_cycle"] = {"remaining":Weather.CYCLE_INTERVAL}
    if relay_mode:
        # Invalid setup input must not silently switch a match to elimination.
        if signal_target < 2 or signal_target > Relays.MAX_TARGET:
            signal_target = Relays.DEFAULT_TARGET
        var control: Dictionary = Relays.create(state["terrain"], signal_target, modern_mode, faction, moved)
        if not control.is_empty():
            state["control"] = control
    if economy_mode:
        var urban: Dictionary = Economy.create(state["terrain"], modern_mode, moved)
        if not urban.is_empty():
            if modern_mode and facility_progression:
                urban[Progression.ENABLED] = true
            state["economy"] = urban
    if modern_mode and economy_mode and state.has("economy"):
        state["units"] = Logistics.equip_army(state["units"])
    if balanced_opening and int(state["winner"]) == -1:
        var deployment: Dictionary = Opening.create(state["units"],faction)
        if not deployment.is_empty():
            state["opening"] = deployment
    if fog_enabled:
        state["fog_enabled"] = true
        return Visibility.update_exploration_owned(state)
    return state

# Replaces the opening ledger (home cities, several commands). The army on
# duty, its opening orders and what each side has seen follow from it.
static func adopt_economy(state: Dictionary, economy: Dictionary) -> void:
    state["economy"] = economy
    if Commands.present(economy):
        state["faction"] = Commands.side_of(economy,Commands.active(economy))
        Turns.begin_turn_owned(state["units"],state["faction"],Commands.active(economy))
        if state.has("opening"):
            state["opening"] = Opening.create(Commands.own_units(state),state["faction"])
    if Visibility.enabled(state):
        state.erase("contacts")
        state.erase("explored")
        Visibility.update_exploration_owned(state)

static func move(state: Dictionary, unit_id: String, destination: Vector2i) -> Dictionary:
    if not _valid_action_authority(state) or not Opening.can_order(state):
        return {"valid": false, "state": state.duplicate(true)}
    if Visibility.enabled(state):
        # F1: fog limits information, never physical mobility. The order is
        # checked against public knowledge only, then resolved once with the
        # real board. Hidden contact follows FogMovement.CONTACT_POLICY.
        if not Rules.inside(destination, state["terrain"]):
            return {"valid": false, "state": state.duplicate(true)}
        var sight: Dictionary = Visibility.sight_snapshot(state, int(state["faction"]))
        var fog_action: Dictionary = FogMovement.resolve(state, unit_id, destination, sight["visible"], sight["explored"])
        var applied: Dictionary = _apply(state, fog_action)
        if applied.get("valid",false) and fog_action.has("move_route"):
            applied["move_route"] = fog_action["move_route"]
        if applied.get("valid", false) and fog_action.get("interrupted", false):
            applied["interrupted"] = true
            applied["requested"] = destination
        return applied
    var action: Dictionary = MoveActions.move(state["units"], unit_id, destination, state["faction"], state["terrain"], Weather.from_state(state))
    return _apply(state, action)

static func attack(state: Dictionary, attacker_id: String, defender_id: String) -> Dictionary:
    # Both movement and combat persist units and refresh exploration.
    # Reject malformed army/objective authority before changing either.
    if not _valid_action_authority(state) or not Opening.can_order(state):
        return {"valid": false, "state": state.duplicate(true)}
    if Visibility.enabled(state) and not Visibility.is_unit_visible(state, int(state["faction"]), defender_id):
        return {"valid": false, "state": state.duplicate(true)}
    # A defender cannot magically shoot an attacker outside its own faction
    # sight. The shot may reveal combat effects, but never unlocks omniscience.
    var defender_side: int = 1 - int(state["faction"])
    var counter_visible: bool = not Visibility.enabled(state) or Visibility.is_unit_visible(_eyes_of(state,defender_id),defender_side,attacker_id)
    var action: Dictionary = BattleActions.attack(state["units"], attacker_id, defender_id, state["faction"],counter_visible,Rules.map_size(state["terrain"]),state["terrain"],state.get("economy",{}),state.get("camps",[]))
    var applied: Dictionary = _apply(state, action)
    if applied.get("valid", false):
        applied["attacker_id"] = attacker_id
        applied["defender_id"] = defender_id
        Evolution.award(applied)
    return applied

# Everybody against everybody: only what the defender itself sees counts, not
# what its other enemies see. "defender_side" is where those eyes must be.
static func _eyes_of(state: Dictionary, unit_id: String) -> Dictionary:
    if not Commands.everyone_alone(state.get("economy")):
        return state
    for unit in state["units"]:
        if unit["id"] == unit_id:
            var own: Dictionary = state.duplicate(false)
            own["units"] = state["units"].filter(func(other): return other["faction"] == state["faction"] or Commands.of(other) == Commands.of(unit))
            own["economy"] = state["economy"].duplicate(false)
            own["economy"]["sites"] = state["economy"]["sites"].filter(func(site): return Commands.of(site) == Commands.of(unit))
            return own
    return state

# After an order of the computer the board goes back to the person watching.
static func come_home_owned(state: Dictionary) -> void:
    Commands.look_owned(state,Commands.viewer(state))
    if Visibility.enabled(state):
        Visibility.update_exploration_owned(state)

# The four camps of the specialists, in every match with money and lasting
# sides. Everybody against everybody has none: a camp belongs to a side.
static func open_camps(state: Dictionary) -> Dictionary:
    if not state.get("economy",{}).get("modern",false) or Commands.everyone_alone(state["economy"]):
        return state
    var opened: Dictionary = configure_camps(state,Camps.SKIRMISH_RULES)
    return opened["state"] if opened["valid"] else state

# Explicit scenario data, attached once.
static func configure_camps(state:Dictionary,rules:Dictionary) -> Dictionary:
    if not _active(state) or not state.get("economy") is Dictionary or not Economy.valid(state["economy"],state["terrain"]):
        return {"valid":false,"state":state.duplicate(true)}
    return Camps.configure(state,rules)

static func deploy_camp(state: Dictionary, builder_id: String, kind: String, profile: Dictionary = {}) -> Dictionary:
    # CampTactics validates the active faction, terrain, winner, opening
    # and complete construction roster before returning a paid action.
    var action: Dictionary = Camps.deploy(state, builder_id, kind, profile)
    if action.get("valid", false):
        Opening.record(action["state"])
        if Visibility.enabled(action["state"]):
            action["state"] = Visibility.update_exploration_owned(action["state"])
    return action

# Explicit structure target: never confuse a camp with the unit occupying it.
static func attack_camp(state: Dictionary, attacker_id: String, cell: Vector2i) -> Dictionary:
    # CampCombat already validates terrain, active faction, winner, opening
    # and roster before any shot. Do not coerce untrusted winner/faction
    # variants or repeat a full terrain scan in this entry point.
    return CampCombat.attack(state,attacker_id,cell)

# Explicit opt-in, same authority and opening allowance as recruitment.
static func activate_power(state:Dictionary)->Dictionary:
    if not _valid_action_authority(state) or not Opening.can_order(state):
        return {"valid":false,"state":state.duplicate(true)}
    var result:Dictionary = Powers.activate(state)
    if result.valid:
        Opening.record(result.state)
        result.action="power"
    return result

static func refit_unit(state:Dictionary,id:String,kit:String)->Dictionary:
    if not _valid_action_authority(state) or not Opening.can_order(state):
        return {"valid":false,"state":state.duplicate(true)}
    var result:Dictionary = Evolution.apply(state,id,kit)
    if result.valid:
        Opening.record(result.state)
        result.action="refit"
        result.unit_id=id
    return result

static func upgrade_facility(state: Dictionary, cell: Vector2i) -> Dictionary:
    if not _valid_action_authority(state) or not state.has("economy") or not Opening.can_order(state):
        return {"valid":false,"state":state.duplicate(true)}
    var economy: Dictionary = state["economy"]
    var faction: int = state["faction"]
    var offer: Dictionary = Progression.next_upgrade(economy,Economy.site_at(economy,cell),faction)
    if offer.is_empty() or economy["credits"][faction] < offer["cost"]:
        return {"valid":false,"state":state.duplicate(true)}
    var next: Dictionary = state.duplicate(true)
    var site: Dictionary = Economy.site_at(next["economy"],cell)
    site[Progression.TIER] = offer["tier"]
    site["produced_turn"] = economy["turn"]
    next["economy"]["credits"][faction] -= offer["cost"]
    Opening.record(next)
    return {"valid":true,"state":next,"cost":offer["cost"],"tier":offer["tier"],"action":"upgrade","cell":cell}

static func purchase(state: Dictionary, factory_pos: Vector2i, role: String) -> Dictionary:
    if not _valid_action_authority(state) or not Opening.can_order(state):
        return {"valid":false, "state":state.duplicate(true)}
    var order: Dictionary = Economy.purchase(state, factory_pos, role)
    if order.get("valid", false):
        Opening.record(order["state"])
        if Visibility.enabled(order["state"]):
            order["state"] = Visibility.update_exploration_owned(order["state"])
    return order

static func embark(state: Dictionary, unit_id: String, carrier_id: String) -> Dictionary:
    if not _valid_action_authority(state) or not Opening.can_order(state):
        return {"valid":false,"state":state.duplicate(true)}
    return _apply(state,Transport.embark(state,unit_id,carrier_id))

static func unload(state: Dictionary, carrier_id: String, passenger_id: String, cell: Vector2i) -> Dictionary:
    if not _valid_action_authority(state) or not Opening.can_order(state):
        return {"valid":false,"state":state.duplicate(true)}
    return _apply(state,Transport.unload(state,carrier_id,passenger_id,cell))

# Whoever is on duty gives the battle up. The armies stay as they were and
# the save keeps why it ended, so no one reads it as an elimination.
static func surrender(state: Dictionary) -> Dictionary:
    if not _valid_action_authority(state):
        return {"valid":false,"state":state.duplicate(true)}
    var next: Dictionary = state.duplicate(true)
    next["surrendered"] = next["faction"]
    next["winner"] = 1-int(next["faction"])
    return {"valid":true,"state":next,"action":"surrender"}

static func resupply(state: Dictionary, unit_id: String) -> Dictionary:
    if not _valid_action_authority(state) or not Opening.can_order(state):
        return {"valid":false, "state":state.duplicate(true)}
    var action: Dictionary = Logistics.resupply(state, unit_id)
    if action.get("valid",false):
        Evolution.supply_credit(action)
        Opening.record(action["state"])
    return action

static func end_turn(state: Dictionary, camp_service_policy: Dictionary = {}) -> Dictionary:
    if not Commands.everyone_alone(state.get("economy")):
        return _end_turn(state,camp_service_policy)
    if not _valid_action_authority(state):
        return {"valid":false,"state":state.duplicate(true)}
    var result: Dictionary = _end_turn(Commands.look(state,Commands.active(state["economy"])),camp_service_policy)
    if result["valid"]:
        come_home_owned(result["state"])
    else:
        result["state"] = state.duplicate(true)
    return result

static func _end_turn(state: Dictionary, camp_service_policy: Dictionary) -> Dictionary:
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
    elif not _valid_action_authority(state):
        return {"valid":false,"state":state.duplicate(true)}
    var next: Dictionary = Logistics.apply_turn_upkeep(state)
    if next.has("camps") and CampServices.valid_policy(camp_service_policy):
        next=CampServices.apply_end_turn(next,camp_service_policy)
    # Fuel attrition can destroy the last platform of a faction.
    next["winner"] = Commands.winner(next)
    if int(next["winner"]) != -1:
        next.erase("opening")
        if Visibility.enabled(next):
            next = Visibility.update_exploration_owned(next)
        return {"valid": true, "state": next}
    if next.has("economy"):
        var completed:Dictionary={}
        next = Economy.finish_turn_owned(next,completed)
        if Progression.enabled(next.economy):
            Evolution.capture_credit(completed)
    if next.has("control"):
        next = Relays.finish_turn_owned(next)
        # A relay-score victory stops the match at the end of the scoring
        # faction's turn; never grant the loser a bonus reply turn.
        if int(next.get("winner", -1)) != -1:
            if Visibility.enabled(next):
                next = Visibility.update_exploration_owned(next)
            return {"valid": true, "state": next}
    # Mirror a balanced Evolution deployment once. Explicitly unrestricted
    # starts and pre-Evolution matches keep their existing turn sequence.
    var mirror_opening := state.has("opening") and Progression.enabled(next.get("economy",{}))
    next.erase("opening")
    var several: bool = Commands.present(next.get("economy"))
    var finished: int = Commands.active(next.get("economy"))
    if several:
        Commands.pass_turn_owned(next)
    else:
        next["faction"] = 1 - int(state["faction"])
    var on_duty: int = Commands.active(next.get("economy"))
    # One deterministic half-turn elapsed; both factions see exactly the
    # same forecast and new climate before their first action.
    # The first upkeep transition detached the full state. Every later
    # transition here either returns that owned state or a fresh copy.
    # Two changes per round, however many commands take part in it.
    if not several or finished == 0 or on_duty <= finished:
        next = Weather.advance_after_turn_owned(next)
    # Continue with the post-upkeep army, never restore the pre-consumption array.
    next["units"] = Turns.begin_turn_owned(next["units"], next["faction"],on_duty)
    if next.has("economy"):
        if next["economy"]["turn"] < Commands.count(next["economy"]) and (mirror_opening or Economy.is_district_economy(next["economy"])):
            # Both first turns draw only on the starting bank. From the
            # second turn onward, city income posts at start of turn.
            var reply_budget: Dictionary = Opening.create(Commands.own_units(next),next["faction"])
            if not reply_budget.is_empty():
                next["opening"] = reply_budget
        else:
            next = Economy.begin_turn_owned(next)
    RoundLimit.close_owned(next)
    if Visibility.enabled(next):
        next = Visibility.update_exploration_owned(next)
    return {"valid": true, "state": next}

static func _active(state: Dictionary) -> bool:
    return state.get("units") is Array and state.get("terrain") is Array and state.get("faction") is int and state["faction"] in [0,1] and state.get("winner",-1) is int and state.get("winner",-1)==-1 and Rules.valid_terrain(state["terrain"])

# Real movement, ordinary combat and ordinary upkeep share the same
# authoritative persistent army/objective contract. Never use this on
# a masked planning projection or the lightweight legacy pure APIs.
static func _valid_action_authority(state:Dictionary)->bool:
    if not _active(state) or not Roster.valid_army_on_board(state["units"],state["terrain"]):
        return false
    if state.has("economy") and (not state["economy"] is Dictionary or not Economy.valid(state["economy"],state["terrain"])):
        return false
    if not Powers.valid(state.get("economy",{})) or not Evolution.valid(state) or not Commands.valid_state(state):
        return false
    if state.has("control") and (not state["control"] is Dictionary or not Relays.valid(state["control"],state["terrain"])):
        return false
    if (state.has("camps") or state.has(Camps.RULES_FIELD)) and not Camps.valid(state):
        return false
    return true

static func _apply(state: Dictionary, action: Dictionary) -> Dictionary:
    if not action.get("valid", false):
        return {"valid": false, "state": state.duplicate(true)}
    # MoveActions, BattleActions and FogMovement already return a detached
    # army. Copy the rest of the snapshot without cloning the old army only
    # to discard it. Keep the original key order for deterministic saves.
    var shell: Dictionary = state.duplicate(false)
    shell["units"] = null
    var next: Dictionary = shell.duplicate(true)
    next["units"] = action["units"]
    if next.has("economy"):
        Economy.prune_captures_owned(next)
    next["winner"] = Commands.winner(next)
    Opening.record(next)
    if Visibility.enabled(next):
        next = Visibility.update_exploration_owned(next)
    var response := {"valid": true, "state": next}
    # Preserve public exchange facts for combat feedback and tactical hints.
    # The live battle state itself stores only persistent HP/ammo, not events.
    for key in ["damage", "counter_damage", "counter_spent", "terrain_attack_bonus", "terrain_defense_cover", "flanked"]:
        if action.has(key):
            response[key] = action[key]
    if not str(action.get("consumed_unit_id", "")).is_empty():
        response["consumed_unit_id"] = str(action["consumed_unit_id"])
    return response
