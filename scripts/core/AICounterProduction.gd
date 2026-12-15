extends RefCounted

const Domains = preload("res://scripts/core/Domains.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")

# Research-only force-composition heuristic. Input MUST be the planner's
# observation, never the authoritative opposing roster. Count visible armed
# aircraft/vessels and own living units that can shoot their domain. A unit
# capable of two domains counts in both; this is NOT a deployment or range
# guarantee. Ignore enemy stock entirely, even when a raw fixture supplies it.
static func deficits(knowledge: Dictionary, side: int) -> Dictionary:
    var threat := {Domains.AIR:0,Domains.NAVAL:0}
    var coverage := {Domains.AIR:0,Domains.NAVAL:0}
    if side not in [0,1]:
        return threat
    for unit in knowledge.get("units",[]):
        if not unit is Dictionary or int(unit.get("hp",0)) <= 0 or int(unit.get("attack",0)) <= 0:
            continue
        if int(unit.get("faction",-1)) == side:
            if Logistics.can_fire(unit):
                for domain in coverage:
                    if domain in Domains.targets(unit):
                        coverage[domain] += 1
        elif int(unit.get("faction",-1)) == 1-side:
            var domain: String = Domains.domain(unit)
            if threat.has(domain) and not Domains.targets(unit).is_empty():
                threat[domain] += 1
    for domain in threat:
        threat[domain] = maxi(0,int(threat[domain])-int(coverage[domain]))
    return threat

# No new combat modifiers. Prefer coverage of the missing domains, then
# attack per cost, with existing producer traversal breaking exact ties.
# A reusable counter outranks an expendable platform at identical coverage.
static func score(role: String, missing: Dictionary) -> int:
    var profile: Dictionary = Roles.make_unit("PROBE",0,Vector2i.ZERO,role)
    var price: int = Economy.cost(role)
    if profile.is_empty() or price <= 0 or int(profile["attack"]) <= 0:
        return 0
    var need := 0
    for domain in [Domains.AIR,Domains.NAVAL]:
        if domain in Domains.targets(profile):
            need += maxi(0,int(missing.get(domain,0)))
    if need == 0:
        return 0
    var efficient: int = roundi(float(profile["attack"])*1000.0/float(price))
    if role in ["fpv","loitering","usv"]:
        efficient = 0
    return need*1000 + clampi(efficient,0,999)
