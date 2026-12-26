extends RefCounted
class_name TarvokaUnitRosterContract

# Shared public unit field contract. This deliberately does not validate
# map occupancy, turn ownership or private treasury; callers own those.
# Missing optional stock and reaction fields remain valid on legacy saves
# and masked AI observations. Never infer or reconstruct private fields.
const Domains=preload("res://scripts/core/Domains.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Arsenal=preload("res://scripts/core/ModernArsenal.gd")
const Logistics=preload("res://scripts/core/Logistics.gd")
const Rules=preload("res://scripts/core/Rules.gd")
const Transport=preload("res://scripts/core/TroopTransport.gd")
const MAX_UNITS:=256
const MAX_STAT:=10000
const MAX_VISION:=8
const MAX_RANGE:=8

static func valid_profile(unit:Dictionary)->bool:
    if unit.has("role") and (not unit["role"] is String or not Roles.valid(unit["role"])):
        return false
    if unit.has("domain") and not Domains.valid_domain(unit["domain"]):
        return false
    if unit.has("target_domains") and not Domains.valid_targets(unit["target_domains"]):
        return false
    var role:String=str(unit.get("role",""))
    if Arsenal.valid(role):
        var profile:Dictionary=Arsenal.profile(role)
        return unit.get("domain")==profile["domain"] and unit.get("target_domains")==profile["target_domains"]
    return true

# Mirrors the portable field checks, without needing a full state or map.
static func valid_fields(unit:Dictionary)->bool:
    if not unit.get("id") is String or unit["id"].is_empty() or unit["id"].length()>64:
        return false
    if not unit.get("pos") is Vector2i or not unit.get("faction") is int or unit["faction"] not in [0,1]:
        return false
    if not unit.get("hp") is int or unit["hp"]<0 or unit["hp"]>MAX_STAT:
        return false
    if not unit.get("acted") is bool or (unit.has("moved") and not unit["moved"] is bool) or (unit.has("reacted") and not unit["reacted"] is bool):
        return false
    if not valid_profile(unit) or not Logistics.valid_unit(unit):
        return false
    if unit.has("attack_range") and (not unit["attack_range"] is int or unit["attack_range"]<1 or unit["attack_range"]>MAX_RANGE):
        return false
    if unit.has("attack_min_range") and (not unit["attack_min_range"] is int or unit["attack_min_range"]<1 or unit["attack_min_range"]>int(unit.get("attack_range",1))):
        return false
    for stat in ["move_points","attack","defense","cover"]:
        if not unit.get(stat) is int or unit[stat]<0 or unit[stat]>MAX_STAT:
            return false
    if unit.has(Transport.CARGO) and not _valid_cargo(unit):
        return false
    return not unit.has("vision") or (unit["vision"] is int and unit["vision"]>=1 and unit["vision"]<=MAX_VISION)

# Passengers are complete units without a place, a side or a turn.
static func _valid_cargo(carrier:Dictionary)->bool:
    var cargo:Variant=carrier[Transport.CARGO]
    var role:String=str(carrier.get("role",""))
    if not cargo is Array or cargo.is_empty() or cargo.size()>Transport.capacity(role):
        return false
    for index in range(cargo.size()):
        if not cargo[index] is Dictionary or Transport.LEFT_BEHIND.any(func(key): return cargo[index].has(key)):
            return false
        var unit:Dictionary=Transport.landed(carrier,index,carrier["pos"])
        if not valid_fields(unit) or unit["hp"]<=0 or not Transport.fits(role,unit):
            return false
    return true

# Authoritative board only. Callers validate terrain first; never apply
# real passability to a fog-masked planning projection.
static func valid_army_on_board(units:Array,terrain:Array)->bool:
    return _scan_board(units,terrain,"").get("valid",false)

# Read-only lookup: no reference escapes to public action receipts.
# Validate the entire army even after locating the selected unit.
static func find_unit_on_board(units:Array,terrain:Array,unit_id:String)->Dictionary:
    if unit_id.is_empty():
        return {}
    return _scan_board(units,terrain,unit_id).get("unit",{})

static func _scan_board(units:Array,terrain:Array,unit_id:String)->Dictionary:
    if units.size()>MAX_UNITS or terrain.is_empty():
        return {}
    # The board is read-only throughout this authoritative scan.
    var dimensions:Vector2i=Rules.map_size(terrain)
    var selected:Dictionary={}
    var ids:Dictionary={}
    var occupied:Dictionary={}
    for unit in units:
        if not unit is Dictionary or not valid_fields(unit) or ids.has(unit["id"]):
            return {}
        ids[unit["id"]]=true
        for passenger in Transport.aboard(unit):
            if ids.has(passenger["id"]):
                return {}
            ids[passenger["id"]]=true
        var pos:Vector2i=unit["pos"]
        if pos.x<0 or pos.y<0 or pos.x>=dimensions.x or pos.y>=dimensions.y or not terrain[pos.y] is Array or pos.x>=terrain[pos.y].size():
            return {}
        if unit["hp"]>0:
            # Field authority already guarantees a registered explicit
            # domain; a missing legacy field still means ground.
            var domain:String=unit.get("domain",Domains.GROUND)
            var key:=Vector3i(pos.x,pos.y,1 if domain==Domains.AIR else 0)
            if occupied.has(key) or not terrain[pos.y][pos.x] is String or Rules.movement_cost_for(terrain[pos.y][pos.x],domain)<0:
                return {}
            occupied[key]=true
        if unit["id"]==unit_id:
            selected=unit
    return {"valid":true,"unit":selected}
