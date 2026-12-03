extends SceneTree
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Camps=preload("res://scripts/core/CampTactics.gd")
const Combat=preload("res://scripts/core/CampCombat.gd")
const Hints=preload("res://scripts/core/TacticalHints.gd")
const Codec=preload("res://scripts/core/SaveCodec.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")

func _camp(kind:String,pos:Vector2i,owner:int,hp:int,vision:int=0) -> Dictionary:
    return {"kind":kind,"pos":pos,"owner":owner,"hp":hp,"max_hp":hp,"vision":vision}

func _initialize() -> void:
    var map: Array=[]
    for y in range(8):
        var row: Array=[]
        row.resize(10)
        row.fill("plain")
        map.append(row)
    var state: Dictionary=Session.start([
        Roles.make_unit("guard",0,Vector2i(3,2),"line"),
        Roles.make_unit("foe",1,Vector2i(4,2),"engineer"),
        Roles.make_unit("other",1,Vector2i(8,7),"line")
    ],map,0,true,false,true,true)
    var target:=Vector2i(4,2)
    var distant:=Vector2i(7,6)
    state["camps"]=[_camp("defensivo",target,1,7),
        _camp("reconocimiento",distant,1,2,2),
        _camp("medico",Vector2i(3,3),0,5)]
    assert(Camps.valid(state))
    state=Visibility.update_exploration(state)
    var original: Dictionary=state.duplicate(true)
    assert(not Session.attack_camp(state,"guard",Vector2i(3,3))["valid"])
    assert(not Session.attack_camp(state,"guard",distant)["valid"])
    assert(not Session.attack_camp(state,"foe",Vector2i(3,3))["valid"])
    assert(not Session.attack_camp(state,"missing",target)["valid"])
    var targets: Dictionary=Hints.camp_targets(state,"guard")
    assert(targets.size()==1 and targets.has(target))
    # Batch and single-target quotes must agree across all actual cells,
    # including friendly, hidden and out-of-range camps.
    assert(targets==Combat.quotes(state,"guard"))
    for y in range(8):
        for x in range(10):
            var cell:=Vector2i(x,y)
            var single:Dictionary=Combat.quote(state,"guard",cell)
            assert(targets.has(cell)==bool(single.get("valid",false)))
            if targets.has(cell):
                assert(targets[cell]==single)
    var altered:Dictionary=Combat.quotes(state,"guard")
    altered[target]["damage"]=999
    assert(Combat.quotes(state,"guard")==targets and state==original)
    assert(Combat.quotes(state,"missing").is_empty())
    assert(Combat.quotes(state,"foe").is_empty())
    var duplicate:Dictionary=state.duplicate(true)
    duplicate["units"].append(duplicate["units"][0].duplicate(true))
    assert(Combat.quotes(duplicate,"guard").is_empty())
    var malformed:Dictionary=state.duplicate(true)
    malformed["camps"][0]["hp"]=999
    assert(Combat.quotes(malformed,"guard").is_empty())
    var no_camps:Dictionary=state.duplicate(true)
    no_camps["camps"]=[]
    assert(Combat.quotes(no_camps,"guard").is_empty())
    # Two legal targets in a single call preserve camp order and damage.
    var two:Dictionary=state.duplicate(true)
    two["camps"].append(_camp("medico",Vector2i(2,2),1,4))
    assert(Camps.valid(two))
    var both:Dictionary=Combat.quotes(two,"guard")
    assert(both.size()==2 and both.keys()==[target,Vector2i(2,2)])
    assert(both[target]==Combat.quote(two,"guard",target))
    assert(both[Vector2i(2,2)]==Combat.quote(two,"guard",Vector2i(2,2)))
    var terminal:Dictionary=state.duplicate(true)
    terminal["winner"]=0
    assert(Combat.quotes(terminal,"guard").is_empty())
    var quote: Dictionary=Combat.quote(state,"guard",target)
    assert(quote["valid"] and quote["damage"]==5 and quote["remaining_hp"]==2)
    # A restored state must derive quotes anew, preserving ordering and
    # scalar values without sharing mutable results with the original.
    var restored_two:Dictionary=Codec.decode(Codec.encode(two))
    assert(restored_two==two)
    var restored_quotes:Dictionary=Combat.quotes(restored_two,"guard")
    assert(restored_quotes==both and restored_quotes.keys()==both.keys())
    restored_quotes[target]["damage"]=-1
    assert(Combat.quotes(restored_two,"guard")==both and restored_two==two)
    var shot: Dictionary=Session.attack_camp(state,"guard",target)
    assert(shot["valid"] and not shot["destroyed"])
    var next: Dictionary=shot["state"]
    assert(next["units"][0]["ammo"]==state["units"][0]["ammo"]-1)
    assert(next["units"][0]["acted"])
    assert(next["units"][1]==state["units"][1])
    assert(next["camps"][0]["hp"]==2)
    assert(next["economy"]==state["economy"] and state==original)
    assert(not Session.attack_camp(next,"guard",target)["valid"])
    assert(Codec.decode(Codec.encode(next))==next)
    # New friendly turn permits one more shot; no structural counterattack.
    next=Session.end_turn(next)["state"]
    next=Session.end_turn(next)["state"]
    # A previously exhausted attacker becomes eligible after a full
    # turn cycle. Persistence must preserve the reduced structure HP.
    var restored_next:Dictionary=Codec.decode(Codec.encode(next))
    assert(restored_next==next)
    var renewed:Dictionary=Combat.quotes(restored_next,"guard")
    assert(renewed.has(target) and renewed[target]==Combat.quote(restored_next,"guard",target))
    assert(renewed[target]["remaining_hp"]==0)
    assert(Combat.quotes(restored_next,"foe").is_empty())
    var dead: Dictionary=Session.attack_camp(next,"guard",target)
    assert(dead["valid"] and dead["destroyed"] and dead["counter_damage"]==0)
    assert(dead["state"]["camps"].size()==2 and Camps.valid(dead["state"]))
    assert(Camps.defensive_cover(dead["state"]["units"][0],dead["state"]["units"][1],dead["state"]["camps"])==0)
    assert(dead["state"]["units"][1]["hp"]==state["units"][1]["hp"])
    assert(Codec.decode(Codec.encode(dead["state"]))==dead["state"])
    # Destruction cannot leave an actionable cached quote after loading.
    var restored_dead:Dictionary=Codec.decode(Codec.encode(dead["state"]))
    assert(restored_dead==dead["state"])
    assert(not Combat.quotes(restored_dead,"guard").has(target))
    assert(not Combat.quote(restored_dead,"guard",target)["valid"])
    var enemy_turn:Dictionary=Session.end_turn(restored_dead)["state"]
    assert(enemy_turn["faction"]==1)
    assert(Combat.quotes(enemy_turn,"guard").is_empty())
    assert(not Combat.quote(enemy_turn,"guard",target)["valid"])
    assert(state==original)
    var empty_ammo: Dictionary=state.duplicate(true)
    empty_ammo["units"][0]["ammo"]=0
    assert(Hints.camp_targets(empty_ammo,"guard").is_empty())
    # Destruction of a recon camp removes current vision, but not legitimately
    # explored cells. The attack itself does not create a new unit or income.
    var recon: Dictionary=Session.start([
        Roles.make_unit("guard",0,Vector2i(4,5),"line"),
        Roles.make_unit("other",1,Vector2i(9,7),"line")
    ],map,0,true,false,true,true)
    recon["camps"]=[_camp("reconocimiento",Vector2i(5,5),1,2,2)]
    recon=Visibility.update_exploration(recon)
    var seen:=Vector2i(3,5)
    assert(Visibility.visible_cells(recon,1).has(seen))
    var recon_hit: Dictionary=Session.attack_camp(recon,"guard",Vector2i(5,5))
    assert(recon_hit["valid"] and recon_hit["destroyed"])
    assert(not Visibility.visible_cells(recon_hit["state"],1).has(seen))
    assert(Visibility.explored_cells(recon_hit["state"],1).has(seen))
    print("PASS camp combat: legal structural target, ammo, damage, destruction, fog and save")
    quit(0)
