extends RefCounted

const Combat = preload("res://scripts/core/BattleActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")

const MAX_ATTACKERS := 8

# Conservative two-shot plan, not a new combat action. Only the first
# order is executed and the next call replans from the real battlefield.
# The defender is assumed able to react to BOTH shots, so its private ammo
# and reaction flag never improve this estimate.
static func choose(knowledge: Dictionary, friends: Array, enemies: Array) -> Dictionary:
    # One remaining order cannot realize a two-shot plan. An absent
    # opening limit is represented by -1 and does not restrict the plan.
    if Opening.remaining(knowledge) in [0,1]:
        return {}
    var best: Dictionary = {}
    var best_score := -999999
    var terrain: Array = knowledge.get("terrain",[])
    var economy: Dictionary = knowledge.get("economy",{})
    for enemy in enemies:
        var candidates: Array = []
        for ally in friends:
            if not Turns.can_act(ally,int(ally.get("faction",-1))) or not Logistics.can_fire(ally):
                continue
            if str(ally.get("role","")) in Combat.ONE_WAY_ROLES or not Turns.in_attack_range(ally,enemy):
                continue
            var preview: Dictionary = Combat.public_preview_exchange(ally,enemy,terrain,economy,knowledge["units"])
            if not preview.get("valid",false) or preview.get("defeated",false) or int(preview["damage"]) <= 0 or int(preview["attacker_hp"]) <= 0:
                continue
            candidates.append({"unit":ally,"preview":preview})
            if candidates.size() >= MAX_ATTACKERS:
                break
        for first in candidates:
            var first_unit: Dictionary = first["unit"]
            var first_hit: Dictionary = first["preview"]
            var wounded: Dictionary = enemy.duplicate(true)
            wounded["hp"] = first_hit["defender_hp"]
            var survivor: Dictionary = first_unit.duplicate(true)
            survivor["hp"] = first_hit["attacker_hp"]
            var projected: Array = []
            for entry in knowledge["units"]:
                if entry["id"] == enemy["id"]:
                    projected.append(wounded)
                elif entry["id"] == first_unit["id"]:
                    projected.append(survivor)
                else:
                    projected.append(entry)
            for second in candidates:
                var second_unit: Dictionary = second["unit"]
                if second_unit["id"] == first_unit["id"]:
                    continue
                var follow: Dictionary = Combat.public_preview_exchange(second_unit,wounded,terrain,economy,projected)
                if not follow.get("valid",false) or not follow.get("defeated",false) or int(follow["attacker_hp"]) <= 0:
                    continue
                var score: int = int(enemy.get("attack",0))*20 + int(enemy["hp"])*10 - int(first_hit["counter_damage"])*15 - int(follow["counter_damage"])*15
                if score > best_score:
                    best_score = score
                    best = {"unit_id":str(first_unit["id"]),"enemy_id":str(enemy["id"]),"followup_id":str(second_unit["id"]),"predicted_counter":int(first_hit["counter_damage"])+int(follow["counter_damage"])}
    return best
