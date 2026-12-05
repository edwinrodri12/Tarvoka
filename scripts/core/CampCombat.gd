extends RefCounted
class_name TarvokaCampCombat

# Experimental explicit structural target. Reuses legal range, target domain,
# ammunition, existing terrain modifiers and combat damage; no new unit stats.
const Camps=preload("res://scripts/core/CampTactics.gd")
const Combat=preload("res://scripts/core/Combat.gd")
const Terrain=preload("res://scripts/core/TerrainTactics.gd")
const Actions=preload("res://scripts/core/BattleActions.gd")
const Turns=preload("res://scripts/core/Turns.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
const Opening=preload("res://scripts/core/OpeningBalance.gd")
const Logistics=preload("res://scripts/core/Logistics.gd")
const Rules=preload("res://scripts/core/Rules.gd")
const Economy=preload("res://scripts/core/UrbanEconomy.gd")
const Domains=preload("res://scripts/core/Domains.gd")
const Relays=preload("res://scripts/core/RelayControl.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Arsenal=preload("res://scripts/core/ModernArsenal.gd")

# Internal read-only context: validation and unit lookup occur once per
# query, regardless of how many camps are being evaluated. No shared
# reference escapes through the public scalar quote dictionaries.
static func _attacker_context(state:Dictionary,attacker_id:String) -> Dictionary:
    if not state.has("camps") or not Camps.valid(state) or not state.get("units") is Array:
        return {}
    if not state.get("faction") is int or state["faction"] not in [0,1] or not state.get("winner",-1) is int or state.get("winner",-1)!=-1:
        return {}
    # Legacy battles omit economy; a present economy must be authoritative.
    if state.has("economy") and (not state["economy"] is Dictionary or not Economy.valid(state["economy"],state["terrain"])):
        return {}
    if not Opening.can_order(state):
        return {}
    if state.has("control") and (not state["control"] is Dictionary or not Relays.valid(state["control"],state["terrain"])):
        return {}
    if state["units"].size()>256:
        return {}
    var side:int=state["faction"]
    var attacker:Dictionary={}
    # All entries feed winner calculation and fog refresh after a shot.
    # Reject ambiguous identities and surface/air collisions before either.
    var ids:Dictionary={}
    var occupied:Dictionary={}
    for unit in state["units"]:
        if not unit is Dictionary or not unit.get("id") is String or unit["id"].is_empty() or unit["id"].length()>64 or ids.has(unit["id"]):
            return {}
        ids[unit["id"]]=true
        if not unit.get("hp") is int or unit["hp"]<0 or unit["hp"]>10000 or not unit.get("faction") is int or unit["faction"] not in [0,1]:
            return {}
        if not unit.get("pos") is Vector2i or not Rules.inside(unit["pos"],state["terrain"]) or Domains.domain(unit).is_empty():
            return {}
        # Every roster entry survives into the saved result, not only
        # the selected attacker. Match the portable unit contract before
        # any structural shot may spend ammunition or refresh visibility.
        if not unit.get("acted") is bool or (unit.has("moved") and not unit["moved"] is bool) or (unit.has("reacted") and not unit["reacted"] is bool):
            return {}
        if unit.has("role") and (not unit["role"] is String or not Roles.valid(unit["role"])):
            return {}
        if unit.has("target_domains") and not Domains.valid_targets(unit["target_domains"]):
            return {}
        if not Logistics.valid_unit(unit):
            return {}
        var role:String=str(unit.get("role",""))
        if Arsenal.valid(role):
            var profile:Dictionary=Arsenal.profile(role)
            if unit.get("domain")!=profile["domain"] or unit.get("target_domains")!=profile["target_domains"]:
                return {}
        if unit.has("attack_range") and (not unit["attack_range"] is int or unit["attack_range"]<1 or unit["attack_range"]>8):
            return {}
        if unit.has("attack_min_range") and (not unit["attack_min_range"] is int or unit["attack_min_range"]<1 or unit["attack_min_range"]>int(unit.get("attack_range",1))):
            return {}
        for stat in ["move_points","attack","defense","cover"]:
            if not unit.get(stat) is int or unit[stat]<0 or unit[stat]>10000:
                return {}
        if unit.has("vision") and (not unit["vision"] is int or unit["vision"]<1 or unit["vision"]>Visibility.MAX_VISION):
            return {}
        if unit["hp"]>0:
            var pos:Vector2i=unit["pos"]
            var key:=Vector3i(pos.x,pos.y,1 if Domains.layer(unit)==Domains.AIR else 0)
            if occupied.has(key) or Rules.movement_cost_for(str(state["terrain"][pos.y][pos.x]),Domains.domain(unit))<0:
                return {}
            occupied[key]=true
        if unit["id"]==attacker_id:
            attacker=unit
    # Roster validation already established scalar/profile/stock authority.
    if attacker.is_empty() or attacker["attack"]<=0 or not Turns.can_act(attacker,side) or not Logistics.can_fire(attacker):
        return {}
    var fog:bool=Visibility.enabled(state)
    return {"attacker":attacker,"side":side,"fog":fog,
        "visible":Visibility.visible_cells(state,side) if fog else {}}

static func _quote_target(state:Dictionary,context:Dictionary,camp:Dictionary) -> Dictionary:
    var denied:Dictionary={"valid":false}
    var cell:Vector2i=camp["pos"]
    if int(camp["owner"])==int(context["side"]) or (context["fog"] and not context["visible"].has(cell)):
        return denied
    var attacker:Dictionary=context["attacker"]
    # Camp is a structure, not a combat unit. No retaliation or flank.
    var target:Dictionary={"pos":cell,"domain":"ground","faction":camp["owner"],"hp":camp["hp"]}
    if not Turns.in_attack_range(attacker,target):
        return denied
    var effects:Dictionary=Terrain.modifiers(attacker,target,state["terrain"],state.get("economy",{}))
    var damage:int=mini(int(camp["hp"]),Combat.damage(
        maxi(0,int(attacker["attack"])+int(effects["attack_bonus"])),0,int(effects["defense_cover"])))
    if damage<=0:
        return denied
    return {"valid":true,"damage":damage,"camp_kind":camp["kind"],
        "camp_pos":cell,"remaining_hp":int(camp["hp"])-damage,
        "destroyed":damage==int(camp["hp"]),"counter_damage":0}

static func quote(state:Dictionary,attacker_id:String,cell:Vector2i) -> Dictionary:
    var context:Dictionary=_attacker_context(state,attacker_id)
    if context.is_empty():
        return {"valid":false}
    for camp in state["camps"]:
        if camp["pos"]==cell:
            return _quote_target(state,context,camp)
    return {"valid":false}

# Batch public legal targets, preserving authoritative camp order and
# applying exactly the same visibility and damage rules as single quote.
static func quotes(state:Dictionary,attacker_id:String) -> Dictionary:
    var targets:Dictionary={}
    if not state.get("camps",[]) is Array or state.get("camps",[]).is_empty():
        return targets
    var context:Dictionary=_attacker_context(state,attacker_id)
    if context.is_empty():
        return targets
    for camp in state["camps"]:
        var result:Dictionary=_quote_target(state,context,camp)
        if result.get("valid",false):
            targets[camp["pos"]]=result
    return targets

static func attack(state:Dictionary,attacker_id:String,cell:Vector2i) -> Dictionary:
    var result: Dictionary=quote(state,attacker_id,cell)
    if not result.get("valid",false):
        return {"valid":false,"state":state.duplicate(true)}
    var next: Dictionary=state.duplicate(true)
    for index in range(next["camps"].size()):
        var camp: Dictionary=next["camps"][index]
        if camp["pos"]!=cell:
            continue
        if result["destroyed"]:
            next["camps"].remove_at(index)
        else:
            camp["hp"]=result["remaining_hp"]
        break
    for unit in next["units"]:
        if unit.get("id","")!=attacker_id:
            continue
        Logistics.consume_attack(unit)
        unit["acted"]=true
        if str(unit.get("role","")) in Actions.ONE_WAY_ROLES:
            unit["hp"]=0
            result["consumed_unit_id"]=attacker_id
        break
    next["winner"]=Turns.winner(next["units"])
    Opening.record(next)
    if Visibility.enabled(next):
        next=Visibility.update_exploration(next)
    result["attacker_id"]=attacker_id
    result["state"]=next
    return result
