extends RefCounted

const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Supply = preload("res://scripts/core/SupplyStrategy.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")

# Experimental purchase priorities only. No new costs, effects or unlocked
# abilities. All inputs are the observed state and own supply demand.
static func rank(knowledge: Dictionary, side: int, strategy: Dictionary) -> Array:
    var result: Array = []
    if side not in [0,1] or not knowledge.get("economy") is Dictionary:
        return result
    if not bool(knowledge["economy"].get("modern",false)):
        return result
    var counts: Dictionary = {}
    var threats := {"ground":0,"air":0,"naval":0}
    var coverage := {"ground":0,"air":0,"naval":0}
    var enemies: Array = []
    var capturers := 0
    for unit in knowledge.get("units",[]):
        if not unit is Dictionary or int(unit.get("hp",0)) <= 0:
            continue
        var role: String = str(unit.get("role",""))
        if int(unit.get("faction",-1)) == side:
            counts[role] = int(counts.get(role,0))+1
            if Economy.can_capture(unit):
                capturers += 1
            if int(unit.get("attack",0)) > 0 and Logistics.can_fire(unit):
                for domain in Domains.targets(unit):
                    coverage[domain] = int(coverage.get(domain,0))+1
        elif int(unit.get("faction",-1)) == 1-side and int(unit.get("attack",0)) > 0:
            var domain: String = Domains.domain(unit)
            if threats.has(domain):
                threats[domain] += 1
                enemies.append(unit)
    var open_cities := 0
    for site in knowledge["economy"].get("sites",[]):
        if site.get("kind") != "city" or int(site.get("owner",-1)) == side:
            continue
        var cell: Vector2i = site["pos"]
        # Unexplored ground terrain is masked as water by Visibility.
        if knowledge["terrain"][cell.y][cell.x] != "water":
            open_cities += 1
    var catalog: Array = Roles.ORDER.duplicate()
    catalog.append_array(Arsenal.ORDER)
    for site in knowledge["economy"].get("sites",[]):
        if int(site.get("owner",-1)) != side or site.get("kind") == "city":
            continue
        if int(site.get("produced_turn",-2)) == int(knowledge["economy"]["turn"]):
            continue
        for role in catalog:
            if Economy.producer_for(role,true) != site.get("kind"):
                continue
            var price: int = Economy.cost(role)
            if price <= 0 or price > int(knowledge["economy"]["credits"][side]):
                continue
            var unit: Dictionary = Roles.make_unit("PROBE",side,site["pos"],role)
            if unit.is_empty():
                continue
            # Do not invest in fictional transport/EW actions. Recon and
            # supply are real implemented capabilities with explicit demand.
            var score: int = 75 + int(unit["attack"])*9 + int(unit["hp"])*3 + int(unit["move_points"])*4 - int(price/10)
            score -= int(counts.get(role,0))*48
            var reason := "balanced_composition"
            if int(unit["attack"]) <= 0:
                if role == "logistics" and bool(strategy.get("need_truck",false)):
                    score += 300
                    reason = "supply_demand"
                elif role == "uav_recon" and bool(knowledge.get("fog_enabled",false)) and int(counts.get(role,0)) == 0:
                    score += 110
                    reason = "recon_demand"
                else:
                    continue
            else:
                for domain in Domains.targets(unit):
                    var missing: int = maxi(0,int(threats.get(domain,0))-int(coverage.get(domain,0)))
                    var weight: int = 115 if domain in ["air","naval"] else 28
                    score += mini(3,missing)*weight
                    if missing > 0 and domain in ["air","naval"]:
                        reason = "domain_counter"
                if Economy.can_capture(unit) and capturers < mini(3,open_cities+1):
                    score += 100
                    reason = "capture_demand"
                var bonus := 0
                for enemy in enemies:
                    bonus = maxi(bonus,Roles.role_bonus(unit,enemy))
                score += bonus*15
                if bonus > 0:
                    reason = "role_counter"
            if score <= 0:
                continue
            result.append({"role":role,"factory":site["pos"],"score":score,"reason":reason})
    result.sort_custom(func(a,b):
        if a["score"] != b["score"]:
            return a["score"] > b["score"]
        var ax: int = a["factory"].x if side == 0 else -a["factory"].x
        var bx: int = b["factory"].x if side == 0 else -b["factory"].x
        if ax != bx:
            return ax < bx
        if a["factory"].y != b["factory"].y:
            return a["factory"].y < b["factory"].y
        return str(a["role"]) < str(b["role"]))
    return result
