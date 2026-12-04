extends RefCounted
class_name TarvokaCampServices

# Explicit scenario policy, never supplied by a client/UI order.
# No production defaults for medical rates; the normal skirmish does not
# activate camps until profiles and HUD are approved. Supply rates reuse
# the existing paid logistics tariff, including its affordable partial fill.
const Camps = preload("res://scripts/core/CampTactics.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Rules = preload("res://scripts/core/Rules.gd")

# Explicit infantry roster; zero fuel alone is NOT sufficient (e.g. legacy
# artillery). Engineer and assault are the current playable identities.
const INFANTRY := ["line","assault","engineer","infantry_commando",
    "infantry_sniper","infantry_engineer","infantry_logistic","infantry_medic"]

static func valid_policy(policy: Dictionary) -> bool:
    return policy.size()==2 and policy.get("medical_hp") is int and policy.get("medical_cost") is int and int(policy["medical_hp"])>0 and int(policy["medical_hp"])<=Camps.MAX_HP and int(policy["medical_cost"])>0 and int(policy["medical_cost"])<=Camps.MAX_CREDITS

static func _maximum_hp(unit: Dictionary) -> int:
    var role: String=str(unit.get("role",""))
    if Roles.PROFILES.has(role):
        return int(Roles.PROFILES[role]["hp"])
    if Arsenal.valid(role):
        return int(Arsenal.profile(role)["hp"])
    return 0

# A service bill is keyed by unique unit ID. Reject ambiguous rosters
# before collecting any payment, including duplicate living occupants.
# Masked AI terrain/stock is allowed: only bounds, not hidden terrain
# passability, are checked here; omitted legacy stock stays valid.
static func _valid_service_units(units:Array,terrain:Array) -> bool:
    var ids:Dictionary={}
    var occupied:Dictionary={}
    if terrain.is_empty():
        return false
    for unit in units:
        if not unit is Dictionary or not unit.get("id") is String:
            return false
        var uid:String=unit["id"]
        if uid.is_empty() or uid.length()>64 or ids.has(uid):
            return false
        ids[uid]=true
        if not unit.get("faction") is int or unit["faction"] not in [0,1]:
            return false
        if not unit.get("hp") is int or unit["hp"]<0 or not unit.get("pos") is Vector2i:
            return false
        var pos:Vector2i=unit["pos"]
        if not Rules.inside(pos,terrain) or Domains.domain(unit).is_empty() or not Logistics.valid_unit(unit):
            return false
        if unit["hp"]>0:
            var key:=Vector3i(pos.x,pos.y,1 if Domains.layer(unit)==Domains.AIR else 0)
            if occupied.has(key):
                return false
            occupied[key]=true
    return true

# UI and real service application receive the full authoritative state.
# An AI observation is intentionally different (masked opposing treasury,
# ownership and terrain); only the pure planner may accept that projection.
static func _valid_authority(state:Dictionary,policy:Dictionary) -> bool:
    if not valid_policy(policy) or not state.get("terrain") is Array or not state.get("units") is Array:
        return false
    if not state.get("faction") is int or state["faction"] not in [0,1] or not state.get("winner") is int or state["winner"]!=-1:
        return false
    if not Camps.valid(state) or not state.get("economy") is Dictionary or not Economy.valid(state["economy"],state["terrain"]):
        return false
    if state.has(Camps.RULES_FIELD) and policy!=state[Camps.RULES_FIELD]["medical"]:
        return false
    return state.get("camps",[]).is_empty() or _valid_service_units(state["units"],state["terrain"])

static func authoritative_plan(state:Dictionary,side:int,policy:Dictionary) -> Dictionary:
    if not _valid_authority(state,policy) or side!=state["faction"]:
        return {"cost":0,"occupants":{},"quotes":{}}
    return _collect_plan(state,side,policy)

static func quote(state: Dictionary, camp: Dictionary, unit: Dictionary, policy: Dictionary) -> Dictionary:
    var invalid := {"valid":false}
    if not _valid_authority(state,policy):
        return invalid
    if not camp in state.get("camps",[]) or not unit in state.get("units",[]):
        return invalid
    var side: int=int(state.get("faction",-1))
    if side not in [0,1] or int(state.get("winner",-1))!=-1:
        return invalid
    if int(camp.get("owner",-1))!=side or int(unit.get("faction",-1))!=side or int(unit.get("hp",0))<=0:
        return invalid
    if camp.get("pos")!=unit.get("pos") or Domains.domain(unit)!=Domains.GROUND:
        return invalid
    return quote_unit(str(camp["kind"]),unit,bool(state["economy"].get("modern",false)),int(state["economy"]["credits"][side]),policy)

# Pure eligibility and pricing shared with planning. Callers of quote()
# still must pass authoritative ownership, occupancy and state validation.
static func quote_unit(kind:String,unit:Dictionary,modern:bool,credits:int,policy:Dictionary) -> Dictionary:
    var invalid:Dictionary={"valid":false}
    if not valid_policy(policy) or credits<0 or not unit.get("hp") is int or unit["hp"]<=0 or Domains.domain(unit)!=Domains.GROUND or not Logistics.valid_unit(unit):
        return invalid
    match kind:
        "suministros":
            if not modern or not unit.has("ammo"):
                return invalid
            var supply: Dictionary=Logistics._calculate_quote(unit,credits,"camp","",1000,1000)
            if not supply.get("valid",false):
                return invalid
            return {"valid":true,"cost":int(supply["cost"]),"ammo":int(supply["ammo"]),"fuel":int(supply["fuel"]),"hp":0}
        "medico":
            if str(unit.get("role","")) not in INFANTRY or credits<int(policy["medical_cost"]):
                return invalid
            var healed: int=mini(int(policy["medical_hp"]),_maximum_hp(unit)-int(unit["hp"]))
            if healed<=0:
                return invalid
            return {"valid":true,"cost":int(policy["medical_cost"]),"ammo":0,"fuel":0,"hp":healed}
    return invalid

# Pure sequential service forecast. It also accepts the AI's own observation:
# the opposing treasury/hidden ownership are never read. Actual application
# separately validates the full authoritative economy and scenario policy.
static func plan_services(state:Dictionary,side:int,policy:Dictionary) -> Dictionary:
    var result:Dictionary={"cost":0,"occupants":{},"quotes":{}}
    if side not in [0,1] or not valid_policy(policy) or int(state.get("winner",-1))!=-1:
        return result
    if state.has(Camps.RULES_FIELD) and (not Camps.valid_rules(state[Camps.RULES_FIELD]) or policy!=state[Camps.RULES_FIELD]["medical"]):
        return result
    if not state.get("economy") is Dictionary or not state.get("units") is Array or not state.get("camps",[]) is Array or not state.get("terrain") is Array:
        return result
    if state.get("camps",[]).is_empty() or not _valid_service_units(state["units"],state["terrain"]):
        return result
    return _collect_plan(state,side,policy)

# All quotes are detached; authority and observation use the same bill.
static func _collect_plan(state:Dictionary,side:int,policy:Dictionary) -> Dictionary:
    var result:Dictionary={"cost":0,"occupants":{},"quotes":{}}
    var economy:Dictionary=state["economy"]
    var credits:Variant=economy.get("credits",[])
    if not credits is Array or credits.size()!=2 or not credits[side] is int:
        return result
    var remaining:int=int(credits[side])
    for camp in state.get("camps",[]):
        if not camp is Dictionary or int(camp.get("owner",-1))!=side or int(camp.get("hp",0))<=0:
            continue
        for unit in state["units"]:
            if not unit is Dictionary or int(unit.get("faction",-1))!=side or unit.get("pos")!=camp.get("pos"):
                continue
            var service:Dictionary=quote_unit(str(camp["kind"]),unit,bool(economy.get("modern",false)),remaining,policy)
            if not service.get("valid",false):
                continue
            var cost:int=int(service["cost"])
            var uid:String=str(unit["id"])
            remaining-=cost
            result["cost"]+=cost
            result["occupants"][uid]=true
            service["kind"]=str(camp["kind"])
            result["quotes"][uid]=service
            break
    return result

# Exactly one service per friendly occupied camp per completed turn.
# Apply against the evolving detached state so credits cannot be overspent.
# No surrounding units, aircraft overhead, enemies, income or production.
static func apply_end_turn(state: Dictionary, policy: Dictionary) -> Dictionary:
    if not state.has("camps") or not _valid_authority(state,policy):
        return state
    var side:int=int(state.get("faction",-1))
    if side not in [0,1] or int(state.get("winner",-1))!=-1:
        return state
    # Validate the state once, then preserve the exact original camp order.
    # The only evolving fields are own credits and the occupying unit stock.
    var next: Dictionary=state.duplicate(true)
    var modern:bool=bool(next["economy"].get("modern",false))
    for camp in next["camps"]:
        if int(camp["owner"])!=side:
            continue
        for unit in next.get("units",[]):
            if not unit is Dictionary or int(unit.get("faction",-1))!=side or unit.get("pos")!=camp["pos"]:
                continue
            var service: Dictionary=quote_unit(str(camp["kind"]),unit,modern,int(next["economy"]["credits"][side]),policy)
            if not service.get("valid",false):
                continue
            next["economy"]["credits"][side]-=int(service["cost"])
            unit["hp"]=int(unit["hp"])+int(service["hp"])
            if unit.has("ammo"):
                unit["ammo"]=int(unit["ammo"])+int(service["ammo"])
            if unit.has("fuel"):
                unit["fuel"]=int(unit["fuel"])+int(service["fuel"])
            break
    return next
