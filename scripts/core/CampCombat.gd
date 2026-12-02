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

static func quote(state:Dictionary,attacker_id:String,cell:Vector2i) -> Dictionary:
    var denied: Dictionary={"valid":false}
    if not state.has("camps") or not Camps.valid(state) or not state.get("units") is Array or not Opening.can_order(state):
        return denied
    var side: int=int(state.get("faction",-1))
    if side not in [0,1] or int(state.get("winner",-1))!=-1 or not Rules.inside(cell,state["terrain"]):
        return denied
    if Visibility.enabled(state) and not Visibility.visible_cells(state,side).has(cell):
        return denied
    var attacker: Dictionary={}
    var matching: int=0
    for unit in state["units"]:
        if unit is Dictionary and unit.get("id","")==attacker_id:
            attacker=unit
            matching+=1
    if matching!=1 or attacker_id.is_empty() or not Turns.can_act(attacker,side) or not Logistics.can_fire(attacker) or int(attacker.get("attack",0))<=0:
        return denied
    if not attacker.get("pos") is Vector2i or not Rules.inside(attacker["pos"],state["terrain"]):
        return denied
    for camp in state["camps"]:
        if camp["pos"]!=cell or int(camp["owner"])==side:
            continue
        # Camp is a structure, not a temporary combat unit. It cannot
        # retaliate, receive a defensive-occupant bonus or generate a flank.
        var target: Dictionary={"pos":cell,"domain":"ground","faction":camp["owner"],"hp":camp["hp"]}
        if not Turns.in_attack_range(attacker,target):
            return denied
        var effects: Dictionary=Terrain.modifiers(attacker,target,state["terrain"],state.get("economy",{}))
        var damage: int=mini(int(camp["hp"]),Combat.damage(
            maxi(0,int(attacker["attack"])+int(effects["attack_bonus"])),0,int(effects["defense_cover"])))
        if damage<=0:
            return denied
        return {"valid":true,"damage":damage,"camp_kind":camp["kind"],
            "camp_pos":cell,"remaining_hp":int(camp["hp"])-damage,
            "destroyed":damage==int(camp["hp"]),"counter_damage":0}
    return denied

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
