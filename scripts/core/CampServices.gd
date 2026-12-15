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
const Roster = preload("res://scripts/core/UnitRosterContract.gd")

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
# Masked AI terrain/stock is allowed: validate bounds but only require
# terrain passability for full authoritative states. Legacy stock stays valid.
static func _valid_service_units(units:Array,terrain:Array,authority:bool=false) -> bool:
    if authority:
        return Roster.valid_army_on_board(units,terrain)
    # Observed water can stand for unknown terrain: validate shape and
    # occupancy, not authoritative movement cost, in a planner snapshot.
    var ids:Dictionary={}
    var occupied:Dictionary={}
    if terrain.is_empty() or units.size()>Roster.MAX_UNITS:
        return false
    for unit in units:
        if not unit is Dictionary or not Roster.valid_fields(unit):
            return false
        var uid:String=unit["id"]
        if ids.has(uid):
            return false
        ids[uid]=true
        var pos:Vector2i=unit["pos"]
        if not Rules.inside(pos,terrain) or not terrain[pos.y] is Array or pos.x>=terrain[pos.y].size():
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
    return state.get("camps",[]).is_empty() or _valid_service_units(state["units"],state["terrain"],true)

# Unlike a quote, an end-turn request must validate the whole army even
# when the last camp was destroyed. A rejected phase cannot spend fuel,
# change the treasury, advance weather, or pass control to the opponent.
static func valid_turn_authority(state:Dictionary,policy:Dictionary)->bool:
    if not _valid_authority(state,policy):
        return false
    return not state.get("camps",[]).is_empty() or _valid_service_units(state["units"],state["terrain"],true)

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
    if not valid_policy(policy) or credits<0 or not unit.get("hp") is int or unit["hp"]<=0 or Domains.domain(unit)!=Domains.GROUND or not Logistics.valid_unit(unit) or not Roster.valid_profile(unit):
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
    if side not in [0,1] or not valid_policy(policy) or not state.get("winner",-1) is int or state.get("winner",-1)!=-1:
        return result
    if state.has(Camps.RULES_FIELD) and (not Camps.valid_rules(state[Camps.RULES_FIELD]) or policy!=state[Camps.RULES_FIELD]["medical"]):
        return result
    if not state.get("economy") is Dictionary or not state.get("units") is Array or not state.get("camps",[]) is Array or not state.get("terrain") is Array:
        return result
    if state.get("camps",[]).is_empty() or not _valid_service_units(state["units"],state["terrain"]):
        return result
    # Validate only the locally available contract. A friendly camp may
    # stand on a fog-masked tile, and enemy ownership/treasury are private.
    if not _valid_observed_camps(state):
        return result
    return _collect_plan(state,side,policy)

static func _valid_observed_camps(state:Dictionary)->bool:
    var cells:Dictionary={}
    var counts:Array[int]=[0,0]
    var terrain:Array=state["terrain"]
    if not Rules.supported_size(Rules.map_size(terrain)):
        return false
    for camp in state["camps"]:
        if not camp is Dictionary or camp.size()!=6 or not camp.get("kind") is String or camp["kind"] not in Camps.KINDS:
            return false
        if not camp.get("owner") is int or camp["owner"] not in [0,1] or not camp.get("pos") is Vector2i:
            return false
        var cell:Vector2i=camp["pos"]
        if not Rules.inside(cell,terrain) or not terrain[cell.y] is Array or cell.x>=terrain[cell.y].size() or cells.has(cell):
            return false
        if not camp.get("hp") is int or not camp.get("max_hp") is int or camp["hp"]<=0 or camp["hp"]>camp["max_hp"] or camp["max_hp"]>Camps.MAX_HP:
            return false
        if not camp.get("vision") is int:
            return false
        if camp["kind"]=="reconocimiento":
            if camp["vision"]<1 or camp["vision"]>Camps.MAX_VISION:
                return false
        elif camp["vision"]!=0:
            return false
        if state.has(Camps.RULES_FIELD):
            var profile:Dictionary=state[Camps.RULES_FIELD]["construction"][camp["kind"]]
            if camp["max_hp"]!=profile["hp"] or camp["vision"]!=profile.get("vision",0):
                return false
        cells[cell]=true
        counts[camp["owner"]]+=1
        if counts[camp["owner"]]>Camps.MAX_PER_SIDE:
            return false
    return true

# The validated roster guarantees at most one living surface occupant
# at a cell. Index only own living ground units on actual service camps.
# No private enemy stock, dead units or aircraft can enter the bill.
# References stay inside the current snapshot and are never returned to UI.
static func _service_occupants(state:Dictionary,side:int) -> Dictionary:
    var wanted:Dictionary={}
    for camp in state.get("camps",[]):
        if camp["owner"]==side and camp["kind"] in ["suministros","medico"]:
            wanted[camp["pos"]]=true
    if wanted.is_empty():
        return {}
    return _index_service_occupants(state["units"],wanted,side)

static func _index_service_occupants(units:Array,wanted:Dictionary,side:int)->Dictionary:
    var occupants:Dictionary={}
    for unit in units:
        if unit["faction"]!=side or unit["hp"]<=0 or not wanted.has(unit["pos"]) or Domains.domain(unit)!=Domains.GROUND:
            continue
        occupants[unit["pos"]]=unit
        if occupants.size()==wanted.size():
            break
    return occupants

# All quotes are detached; authority and observation use the same bill.
static func _collect_plan(state:Dictionary,side:int,policy:Dictionary) -> Dictionary:
    var result:Dictionary={"cost":0,"occupants":{},"quotes":{}}
    var economy:Dictionary=state["economy"]
    var credits:Variant=economy.get("credits",[])
    if not credits is Array or credits.size()!=2 or not credits[side] is int or credits[side]<0 or credits[side]>Economy.MAX_CREDITS or not economy.get("modern",false) is bool:
        return result
    var remaining:int=int(credits[side])
    var modern:bool=bool(economy.get("modern",false))
    # Small rosters: retain a direct nested scan, with no temporary maps
    # or per-camp lookup helper. The roster and camps were validated by
    # the public entry point. Quote itself still checks service eligibility.
    if state["units"].size()<=48:
        for camp in state.get("camps",[]):
            var kind:String=camp["kind"]
            if camp["owner"]!=side or (kind!="medico" and kind!="suministros"):
                continue
            for unit in state["units"]:
                if unit["pos"]!=camp["pos"] or unit["faction"]!=side:
                    continue
                var service:Dictionary=quote_unit(kind,unit,modern,remaining,policy)
                if not service.get("valid",false):
                    continue
                var cost:int=service["cost"]
                var uid:String=unit["id"]
                remaining-=cost
                result["cost"]+=cost
                result["occupants"][uid]=true
                service["kind"]=kind
                result["quotes"][uid]=service
                break
        return result
    var occupants:Dictionary=_service_occupants(state,side)
    for camp in state.get("camps",[]):
        if camp["owner"]!=side or not occupants.has(camp["pos"]):
            continue
        var unit:Dictionary=occupants[camp["pos"]]
        var service:Dictionary=quote_unit(str(camp["kind"]),unit,modern,remaining,policy)
        if not service.get("valid",false):
            continue
        var cost:int=int(service["cost"])
        var uid:String=str(unit["id"])
        remaining-=cost
        result["cost"]+=cost
        result["occupants"][uid]=true
        service["kind"]=str(camp["kind"])
        result["quotes"][uid]=service
    return result

# Exactly one service per friendly occupied camp per completed turn.
# Apply against the evolving detached state so credits cannot be overspent.
# No surrounding units, aircraft overhead, enemies, income or production.
# Optional presentation-only aggregate. No unit identities, cells or bills
# escape, and callers without a receipt take the identical gameplay path.
static func _record_paid_service(receipt: Variant,side: int,service: Dictionary) -> void:
    if not receipt is Dictionary:
        return
    receipt["side"]=side
    if int(service["ammo"])>0 or int(service["fuel"])>0:
        receipt["supplied"]=true
    if int(service["hp"])>0:
        receipt["treated"]=true

static func apply_end_turn(state: Dictionary, policy: Dictionary, service_receipt: Variant=null) -> Dictionary:
    if service_receipt is Dictionary:
        service_receipt.clear()
    if not state.has("camps") or not _valid_authority(state,policy):
        return state
    var side:int=int(state.get("faction",-1))
    if side not in [0,1] or int(state.get("winner",-1))!=-1:
        return state
    var next: Dictionary=state.duplicate(true)
    var modern:bool=bool(next["economy"].get("modern",false))
    if next["units"].size()<=48:
        for camp in next["camps"]:
            var kind:String=camp["kind"]
            if camp["owner"]!=side or (kind!="medico" and kind!="suministros"):
                continue
            for unit in next["units"]:
                if unit["pos"]!=camp["pos"] or unit["faction"]!=side:
                    continue
                var service:Dictionary=quote_unit(kind,unit,modern,next["economy"]["credits"][side],policy)
                if not service.get("valid",false):
                    continue
                next["economy"]["credits"][side]-=int(service["cost"])
                unit["hp"]=int(unit["hp"])+int(service["hp"])
                if unit.has("ammo"):
                    unit["ammo"]=int(unit["ammo"])+int(service["ammo"])
                if unit.has("fuel"):
                    unit["fuel"]=int(unit["fuel"])+int(service["fuel"])
                _record_paid_service(service_receipt,side,service)
                break
        return next
    # Preserve the proven indexed path for larger armies. Only the
    # detached unit dictionaries are updated, in the original camp order.
    var occupants:Dictionary=_service_occupants(next,side)
    for camp in next["camps"]:
        if camp["owner"]!=side or not occupants.has(camp["pos"]):
            continue
        var unit:Dictionary=occupants[camp["pos"]]
        var service:Dictionary=quote_unit(str(camp["kind"]),unit,modern,int(next["economy"]["credits"][side]),policy)
        if not service.get("valid",false):
            continue
        next["economy"]["credits"][side]-=int(service["cost"])
        unit["hp"]=int(unit["hp"])+int(service["hp"])
        if unit.has("ammo"):
            unit["ammo"]=int(unit["ammo"])+int(service["ammo"])
        if unit.has("fuel"):
            unit["fuel"]=int(unit["fuel"])+int(service["fuel"])
        _record_paid_service(service_receipt,side,service)
    return next
