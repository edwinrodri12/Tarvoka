extends RefCounted
class_name TarvokaBattleActions

const Turns = preload("res://scripts/core/Turns.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Doctrine = preload("res://scripts/core/CombatDoctrine.gd")
const Electronic = preload("res://scripts/core/ElectronicWarfare.gd")
const Terrain = preload("res://scripts/core/TerrainTactics.gd")

# These guided munitions ARE the projectile, not reusable weapon platforms.
static var ONE_WAY_ROLES := ["fpv", "loitering", "usv"]

# One deterministic defense shot per assault, never a counter-counterattack.
# A damaged defender reacts only if alive, armed, able to reach the attacker
# and NOT a disposable one-way projectile. Reaction is independent of the
# defender's active-turn flag, but it spends one real round of ammunition.
# Its reduced damage accounts for the defender's POST-HIT strength.
# One reaction per opposing turn and one ammo round per successful reaction.
# The percentages live in the 32-role doctrine, not universal.
const RESPONSE_PERCENT := 50 # Fallback for unprofiled legacy soldier saves.

static func _maximum_hp(unit: Dictionary) -> int:
    var role: String = str(unit.get("role", ""))
    if Roles.PROFILES.has(role):
        return maxi(1,int(Roles.PROFILES[role]["hp"]))
    if Arsenal.valid(role):
        return maxi(1,int(Arsenal.profile(role)["hp"]))
    # Legacy soldiers have no HP template. Their live HP is the only
    # available reference; never add a new save-file field.
    return maxi(1,int(unit.get("hp",1)))

static func _strike(attacker: Dictionary, defender: Dictionary, terrain: Array, economy: Dictionary, units: Array, camps: Array = []) -> Dictionary:
    var effects: Dictionary = Terrain.modifiers(attacker,defender,terrain,economy,units,camps)
    # Temporary projections only replace scalar fields; the resolver
    # reads nested role metadata without mutating it or returning it.
    var shooting: Dictionary = attacker.duplicate()
    var exposed: Dictionary = defender.duplicate()
    shooting["attack"] = maxi(0,int(shooting.get("attack",0))+int(effects["attack_bonus"]))
    exposed["cover"] = maxi(0,int(exposed.get("cover",0))+int(effects["defense_cover"]))
    var outcome: Dictionary = Roles.resolve(shooting,exposed)
    outcome["terrain_attack_bonus"] = int(effects["attack_bonus"])
    outcome["terrain_defense_cover"] = int(effects["defense_cover"])
    outcome["height_delta"] = int(effects["height_delta"])
    outcome["flanked"] = bool(effects["flanked"])
    return outcome

static func preview_exchange(attacker: Dictionary, defender: Dictionary, allow_counter: bool = true, terrain: Array = [], economy: Dictionary = {}, units: Array = [], camps: Array = []) -> Dictionary:
    var empty := {"valid":false,"damage":0,"defender_hp":maxi(0,int(defender.get("hp",0))),"counter_damage":0,"attacker_hp":maxi(0,int(attacker.get("hp",0))),"counter_spent":false}
    if int(attacker.get("hp",0)) <= 0 or int(defender.get("hp",0)) <= 0:
        return empty
    if not Logistics.can_fire(attacker) or not Turns.in_attack_range(attacker,defender) or Electronic.jammed(attacker,units):
        return empty
    var forward: Dictionary = _strike(attacker,defender,terrain,economy,units,camps)
    if not bool(forward.get("valid",false)):
        return empty
    var dealt: int = int(forward["damage"])
    var remaining: int = int(forward["defender_hp"])
    var return_hit := 0
    var defender_role: String = str(defender.get("role",""))
    var response_percent: int = Doctrine.reaction_percent(defender_role) if Doctrine.valid(defender_role) else RESPONSE_PERCENT
    var can_answer: bool = allow_counter and response_percent > 0 and remaining > 0 and not bool(defender.get("reacted",false))
    can_answer = can_answer and str(attacker.get("role","")) not in ONE_WAY_ROLES
    can_answer = can_answer and defender_role not in ONE_WAY_ROLES
    can_answer = can_answer and int(defender.get("attack",0)) > 0 and Logistics.can_fire(defender) and not Electronic.jammed(defender,units)
    if can_answer:
        var surviving: Dictionary = defender.duplicate()
        surviving["hp"] = remaining
        if Turns.in_attack_range(surviving,attacker):
            var retaliation: Dictionary = _strike(surviving,attacker,terrain,economy,units,camps)
            if bool(retaliation.get("valid",false)) and int(retaliation.get("damage",0)) > 0:
                var original_max: int = _maximum_hp(defender)
                # Round up to keep a weak but armed defender dangerous,
                # while still giving the initiating strike a clear advantage.
                var scaled: int = ceili(float(int(retaliation["damage"]) * mini(remaining,original_max) * response_percent) / float(original_max * 100))
                return_hit = mini(int(attacker["hp"]),maxi(1,scaled))
    return {
        "valid":true,"damage":dealt,"defender_hp":remaining,
        "counter_damage":return_hit,
        "attacker_hp":maxi(0,int(attacker["hp"]) - return_hit),
        "counter_spent":return_hit > 0,
        "terrain_attack_bonus":int(forward["terrain_attack_bonus"]),
        "terrain_defense_cover":int(forward["terrain_defense_cover"]),
        "height_delta":int(forward["height_delta"]),
        "flanked":bool(forward["flanked"]),
        "defeated":remaining == 0
    }

# Fair preview for the human HUD and AI. Exact enemy ammo and reaction
# readiness are NOT public intelligence, even if the enemy is visible.
# Assume the defender can answer, so this number is an upper bound; actual
# Session.attack checks real ammo, available reaction and its own vision.
static func public_preview_exchange(attacker: Dictionary, defender: Dictionary, terrain: Array = [], economy: Dictionary = {}, units: Array = [], camps: Array = []) -> Dictionary:
    var public_defender: Dictionary = defender.duplicate()
    # Unknown stock already means available in the pure threat model.
    # Do not even convert the opponent's private ammo value: a malformed
    # or unobserved stock field must not change or crash a public preview.
    for field in ["ammo","fuel","supply_ammo","supply_fuel","supply_used","reacted"]:
        public_defender.erase(field)
    return preview_exchange(attacker,public_defender,true,terrain,economy,units,camps)

# Pure adjacent attack action; never mutates the supplied unit array.
static func attack(units: Array, attacker_id: String, defender_id: String, faction: int, allow_counter: bool = true, grid_size: Vector2i = Vector2i(10,8), terrain: Array = [], economy: Dictionary = {}, camps: Array = []) -> Dictionary:
    var result: Array = units.duplicate(true)
    # All invalid exits precede mutation, so the initial detached army
    # copy can be returned without copying the entire input a second time.
    # Reject ambiguous identifiers before resolving any combat action.
    var seen_ids := {}
    for unit in result:
        if not (unit is Dictionary):
            return {"valid": false, "units": result}
        var uid = unit.get("id", null)
        if not (uid is String) or uid.is_empty() or seen_ids.has(uid):
            return {"valid": false, "units": result}
        seen_ids[uid] = true
    var attacker_index := -1
    var defender_index := -1
    for i in range(result.size()):
        var unit = result[i]
        if not (unit is Dictionary):
            continue
        if str(unit.get("id", "")) == attacker_id:
            attacker_index = i
        if str(unit.get("id", "")) == defender_id:
            defender_index = i
    if attacker_index < 0 or defender_index < 0 or attacker_index == defender_index:
        return {"valid": false, "units": result}
    var attacker: Dictionary = result[attacker_index]
    var defender: Dictionary = result[defender_index]
    if not Turns.can_act(attacker, faction) or not Logistics.can_fire(attacker) or int(defender.get("hp", 0)) <= 0:
        return {"valid": false, "units": result}
    if int(defender.get("faction", -1)) == faction:
        return {"valid": false, "units": result}
    var a_pos = attacker.get("pos", Vector2i(-999, -999))
    var d_pos = defender.get("pos", Vector2i(-999, -999))
    if not (a_pos is Vector2i) or not (d_pos is Vector2i):
        return {"valid": false, "units": result}
    # Reject off-board combat even when two invalid coordinates are adjacent.
    if not _inside_board(a_pos,grid_size) or not _inside_board(d_pos,grid_size):
        return {"valid": false, "units": result}
    if not Turns.in_attack_range(attacker, defender):
        return {"valid": false, "units": result}
    var exchange: Dictionary = preview_exchange(attacker, defender, allow_counter, terrain, economy, result, camps)
    if not bool(exchange["valid"]):
        return {"valid": false, "units": result}
    defender["hp"] = int(exchange["defender_hp"])
    attacker["hp"] = int(exchange["attacker_hp"])
    Logistics.consume_attack(attacker)
    if bool(exchange["counter_spent"]):
        Logistics.consume_attack(defender)
        defender["reacted"] = true
    attacker["acted"] = true
    var consumed: bool = str(attacker.get("role", "")) in ONE_WAY_ROLES
    if consumed:
        # An executed one-way attack removes its own platform even if the
        # target survives. Dead units keep their ID for old save compatibility.
        attacker["hp"] = 0
    return {
        "valid": true, "units": result, "damage": int(exchange["damage"]),
        "counter_damage": int(exchange["counter_damage"]),
        "counter_spent": bool(exchange["counter_spent"]),
        "terrain_attack_bonus":int(exchange["terrain_attack_bonus"]),
        "terrain_defense_cover":int(exchange["terrain_defense_cover"]),
        "flanked":bool(exchange["flanked"]),
        "consumed_unit_id": attacker_id if consumed else "",
        "winner": Turns.winner(result)
    }

static func _inside_board(pos: Vector2i, grid_size: Vector2i = Vector2i(10,8)) -> bool:
    return pos.x >= 0 and pos.x < grid_size.x and pos.y >= 0 and pos.y < grid_size.y
