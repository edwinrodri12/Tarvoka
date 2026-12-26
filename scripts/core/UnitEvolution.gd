extends RefCounted

# Technical refits and combat experience are independent. Keep the actual
# stats on the unit so previews, AI scoring and counterfire agree.
const Progress = preload("res://scripts/core/FacilityProgression.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")

const Doctrine = preload("res://scripts/core/CombatDoctrine.gd")
const Transport = preload("res://scripts/core/TroopTransport.gd")
static var EXPENDABLE := ["fpv","loitering","usv"]
const KITS := {
    "II":{"name":"Refuerzo","defense":1},
    "fire":{"name":"Ruptura","attack":2,"defense":-1},
    "swift":{"name":"Despliegue","move_points":2,"defense":-1},
    "guard":{"name":"Bastión","defense":2,"move_points":-1}
}
const STATS := {"attack":"ATQ","defense":"DEF","move_points":"MOV"}

static func level(unit:Dictionary)->int:
    return 0 if not unit.has("kit") else (1 if unit.kit=="II" else 2)

static func label(unit:Dictionary)->String:
    var text:String = "Tec. " + Progress.LEVELS[level(unit)]
    if level(unit)==2:
        text += " · "+KITS[unit.kit].name
    if unit.get("role","") in EXPENDABLE:
        return text+" · Consumible"
    var merit:int=unit.get("merit",0)
    var rank:int=_rank(merit)
    if unit.attack>0:
        text += " · Ataque "+Progress.LEVELS[mini(2,rank)]
    return text+" · %s  %d/%d EXP" % [Doctrine.VETERANCY[rank].name,merit,Doctrine.VETERANCY[mini(3,rank+1)].xp]

static func _rank(xp:int)->int:
    for i in [3,2,1]:
        if xp>=Doctrine.VETERANCY[i].xp:
            return i
    return 0

static func _bonus(stat:String,rank:int,armed:bool)->int:
    if stat=="attack" and armed:
        return mini(rank,2)
    if stat=="defense":
        return int(rank==3)+int(not armed and rank>=1)
    return int(stat=="move_points" and not armed and rank>=2)

static func valid(state:Dictionary)->bool:
    var enabled:bool = Progress.enabled(state.get("economy",{}))
    var roster:Dictionary={}
    if enabled:
        for unit in state.units:
            roster[unit.id]=unit
            # Somebody hit earlier may travel in a transport now.
            for index in range(Transport.aboard(unit).size()):
                roster[unit.cargo[index].id]=Transport.landed(unit,index,unit.pos)
    for unit in state.units:
        if unit.has("xp_sources"):
            if not enabled or not unit.xp_sources is Dictionary or unit.xp_sources.size()>80 or not unit.has("merit"):
                return false
            var earned:int=0
            for source in unit.xp_sources:
                var value:Variant=unit.xp_sources[source]
                if not source is String or not value is int or value<=0:
                    return false
                if source.begins_with("hit/"):
                    if not _rivals(state.economy,unit,roster.get(source.substr(4),{})) or value>18 or unit.attack<=0:
                        return false
                elif source.begins_with("capture/"):
                    if value!=6 or unit.get("role","") not in Roles.CAPTURERS:
                        return false
                    if not state.economy.sites.any(func(site): return source=="capture/"+str(site.pos)):
                        return false
                elif source!="supply" or unit.get("role")!="logistics" or value>80 or value%4!=0:
                    return false
                earned+=value
            if unit.merit!=mini(80,earned):
                return false
        if unit.has("volley_spent") and (not enabled or not unit.volley_spent is bool or not unit.volley_spent or unit.attack<=0):
            return false
        if not unit.has("merit") and not unit.has("kit"):
            continue
        if not enabled or not Roles.valid(unit.get("role","")):
            return false
        var base:Dictionary = Roles.make_unit(unit.id,unit.faction,unit.pos,unit.role)
        var armed:bool = base.attack>0
        if unit.has("merit") and (unit.role in EXPENDABLE or not unit.has("xp_sources") or not unit.merit is int or unit.merit<1 or unit.merit>80):
            return false
        if unit.has("kit") and unit.kit not in ["II","guard","fire" if armed else "swift"]:
            return false
        for stat in STATS:
            var expected:int = base[stat]
            if unit.has("kit"):
                expected += KITS.II.get(stat,0)
                if level(unit)==2:
                    expected += KITS[unit.kit].get(stat,0)
            expected+=_bonus(stat,_rank(unit.get("merit",0)),armed)
            if stat=="attack":
                # The optional asymmetric roster starts side 1 one point down.
                if unit.faction==1 and unit.attack==expected-1 and armed:
                    continue
            if unit[stat]!=expected:
                return false
    return true

# In a free match the sides are dealt again every turn: two commands that
# fought may be on the same one now.
static func _rivals(economy:Dictionary,unit:Dictionary,other:Dictionary)->bool:
    if other.is_empty():
        return false
    if Commands.everyone_alone(economy):
        return Commands.of(unit)!=Commands.of(other)
    return other.faction==1-unit.faction

static func award(exchange:Dictionary)->void:
    var state:Dictionary = exchange.state
    if not Progress.enabled(state.get("economy",{})):
        return
    var a:Dictionary = {}
    var d:Dictionary = {}
    for unit in state.units:
        if unit.id==exchange.attacker_id:
            a=unit
        elif unit.id==exchange.defender_id:
            d=unit
    if a.is_empty() or d.is_empty():
        return
    if a.hp>0 and a.attack>0:
        a.volley_spent=true
    if exchange.damage>0:
        _hit(a,d,exchange.damage,d.hp==0)
    if exchange.counter_damage>0:
        _hit(d,a,exchange.counter_damage,a.hp==0 and not exchange.has("consumed_unit_id"))

static func _hit(unit:Dictionary,target:Dictionary,damage:int,kill:bool)->void:
    var key:String="hit/"+target.id
    var previous:int=unit.get("xp_sources",{}).get(key,0)
    _earn(unit,key,mini(damage,10-previous)+(8 if kill else 0))

static func _earn(unit:Dictionary,source:String,points:int)->void:
    if unit.hp<=0 or points<=0 or not Roles.valid(unit.get("role","")) or unit.role in EXPENDABLE:
        return
    var old:int=unit.get("merit",0)
    if old>=80:
        return
    if not unit.has("xp_sources"):
        unit.xp_sources={}
    unit.xp_sources[source]=unit.xp_sources.get(source,0)+points
    unit.merit=mini(80,old+points)
    var armed:bool=unit.attack>0
    for stat in STATS:
        unit[stat]+=_bonus(stat,_rank(unit.merit),armed)-_bonus(stat,_rank(old),armed)

# Award only after the authoritative transfer, once per unit and site.
static func capture_credit(completed:Dictionary)->void:
    for target in completed:
        var unit:Dictionary=completed[target]
        var key:String="capture/"+str(target)
        if not unit.get("xp_sources",{}).has(key):
            _earn(unit,key,6)

static func supply_credit(action:Dictionary)->void:
    if action.source_kind=="truck" and Progress.enabled(action.state.economy):
        for unit in action.state.units:
            if unit.id==action.source_id:
                _earn(unit,"supply",4)
                return

static func offers(state:Dictionary,unit:Dictionary)->Array:
    var eco:Dictionary = state.get("economy",{})
    if not Progress.enabled(eco) or not Turns.can_move(unit,state.faction) or level(unit)>=2:
        return []
    if not Commands.same(eco,unit,Commands.active(eco)):
        return []
    var kind:String = Economy.producer_for(unit.get("role",""),true)
    for site in eco.sites:
        if site.owner!=state.faction or site.kind!=kind or site.get("produced_turn",-1)==eco.turn or not Commands.same(eco,site,Commands.active(eco)):
            continue
        if Progress.tier(site)<=level(unit) or unit.pos.distance_squared_to(site.pos)>1:
            continue
        var options:Array = []
        var choices:Array = ["II"] if level(unit)==0 else ["fire" if unit.attack>0 else "swift","guard"]
        var price:int = maxi(75,ceili(Economy.cost(unit.role)*(0.4 if level(unit)==0 else 0.65)))
        for kit in choices:
            var effects := PackedStringArray()
            for stat in STATS:
                if KITS[kit].has(stat):
                    effects.append("%+d %s" % [KITS[kit][stat],STATS[stat]])
            options.append({"id":unit.id,"kit":kit,"cell":site.pos,"cost":price,
                "title":"%s · %s" % [KITS[kit].name,"  ".join(effects)]})
        return options
    return []

static func apply(state:Dictionary,id:String,kit:String)->Dictionary:
    var next:Dictionary = state.duplicate(true)
    for unit in next.units:
        if unit.id!=id:
            continue
        for offer in offers(next,unit):
            if offer.kit!=kit or next.economy.credits[next.faction]<offer.cost:
                continue
            for stat in STATS:
                unit[stat]+=KITS[kit].get(stat,0)
            unit.kit=kit
            unit.acted=true
            unit.moved=true
            next.economy.credits[next.faction]-=offer.cost
            Economy.site_at(next.economy,offer.cell).produced_turn=next.economy.turn
            return {"valid":true,"state":next,"cost":offer.cost,"summary":Roles.label(unit.role)+" · "+offer.title}
    return {"valid":false,"state":next}
