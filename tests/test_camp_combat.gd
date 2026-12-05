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
    _check_platform_domains(map)
    _check_combat_authority(state,target,map)
    _check_roster_authority(state,target)
    _check_complete_roster_profiles(map)
    _check_session_attack_authority(map)
    print("PASS camp combat: legal structural target, ammo, damage, destruction, fog and save")
    quit(0)


# Existing disposable platforms must be consumed even when a camp survives.
# A reusable aircraft must remain alive; a naval-only weapon cannot target
# a ground structure. All use the actual roster and logistics contracts.
func _check_platform_domains(map:Array) -> void:
    var cell:=Vector2i(4,2)
    for side in [0,1]:
        for role in ["fpv","loitering"]:
            for structure_hp in [1,50]:
                var state:Dictionary=Session.start([
                    Roles.make_unit("projectile",side,Vector2i(3,2),role),
                    Roles.make_unit("opponent",1-side,cell,"line")
                ],map,side,true,false,true,true,true)
                state["camps"]=[_camp("defensivo",cell,1-side,structure_hp)]
                state=Visibility.update_exploration(state)
                assert(Camps.valid(state))
                var before:Dictionary=state.duplicate(true)
                var quote:Dictionary=Combat.quote(state,"projectile",cell)
                assert(quote["valid"] and quote["destroyed"]==(structure_hp==1))
                assert(Combat.quotes(state,"projectile")[cell]==quote)
                var shot:Dictionary=Session.attack_camp(state,"projectile",cell)
                assert(shot["valid"] and shot["counter_damage"]==0)
                assert(shot["consumed_unit_id"]=="projectile")
                var after:Dictionary=shot["state"]
                assert(after["units"][0]["hp"]==0 and after["units"][0]["ammo"]==0)
                assert(after["units"][0]["acted"] and after["units"][1]==before["units"][1])
                assert(after["winner"]==1-side and state==before)
                assert(after["camps"].is_empty()==quote["destroyed"])
                if not quote["destroyed"]:
                    assert(after["camps"][0]["hp"]==quote["remaining_hp"])
                assert(Codec.decode(Codec.encode(after))==after)
                assert(Combat.quotes(after,"projectile").is_empty())
                assert(not Session.attack_camp(after,"projectile",cell)["valid"])
                assert(not Session.end_turn(after)["valid"])
    var reusable:Dictionary=Session.start([
        Roles.make_unit("aircraft",0,Vector2i(3,2),"ucav"),
        Roles.make_unit("opponent",1,cell,"line")
    ],map,0,false,false,true,true)
    reusable["camps"]=[_camp("medico",cell,1,50)]
    var result:Dictionary=Session.attack_camp(reusable,"aircraft",cell)
    assert(result["valid"] and not result.has("consumed_unit_id"))
    assert(result["state"]["units"][0]["hp"]==reusable["units"][0]["hp"])
    assert(result["state"]["units"][0]["ammo"]==reusable["units"][0]["ammo"]-1)
    assert(result["state"]["winner"]==-1)
    var sea:Array=map.duplicate(true)
    sea[2][3]="water"
    var naval:Dictionary=Session.start([
        Roles.make_unit("boat",0,Vector2i(3,2),"usv"),
        Roles.make_unit("opponent",1,cell,"line")
    ],sea,0,false,false,true,true)
    naval["camps"]=[_camp("defensivo",cell,1,1)]
    var before_naval:Dictionary=naval.duplicate(true)
    assert(Camps.valid(naval))
    assert(not Combat.quote(naval,"boat",cell)["valid"])
    assert(Combat.quotes(naval,"boat").is_empty())
    assert(not Session.attack_camp(naval,"boat",cell)["valid"])
    assert(naval==before_naval)
    # Modern profiles must not acquire an invented ground-target ability.
    # The naval fixture has a valid sea origin and sufficient ammunition,
    # so the unregistered targeting capability is the only new defect.
    for side in [0,1]:
        var fleet:Dictionary=Session.start([
            Roles.make_unit("boat",side,Vector2i(3,2),"usv"),
            Roles.make_unit("opponent",1-side,cell,"line")
        ],sea,side,false,false,true,true)
        fleet["camps"]=[_camp("defensivo",cell,1-side,1)]
        var forged:Dictionary=fleet.duplicate(true)
        forged["units"][0]["target_domains"]=["ground"]
        assert(Camps.valid(forged))
        assert(Codec.encode(forged).is_empty())
        var snapshot:Dictionary=forged.duplicate(true)
        assert(not Combat.quote(forged,"boat",cell)["valid"])
        assert(Combat.quotes(forged,"boat").is_empty())
        assert(Hints.camp_targets(forged,"boat").is_empty())
        assert(not Session.attack_camp(forged,"boat",cell)["valid"])
        assert(forged==snapshot)
        var drone:Dictionary=Session.start([
            Roles.make_unit("drone",side,Vector2i(3,2),"fpv"),
            Roles.make_unit("opponent",1-side,cell,"line")
        ],map,side,false,false,true,true)
        drone["camps"]=[_camp("defensivo",cell,1-side,1)]
        assert(Combat.quote(drone,"drone",cell)["valid"])
        for spec in [["domain","ground"],["role",12],["role","unregistered"],["target_domains",["ground","air","naval"]],["target_domains","ground"],["target_domains",["ground","ground"]],["target_domains",[7]]]:
            var altered:Dictionary=drone.duplicate(true)
            altered["units"][0][spec[0]]=spec[1]
            var before:Dictionary=altered.duplicate(true)
            assert(Codec.encode(altered).is_empty())
            assert(not Combat.quote(altered,"drone",cell)["valid"])
            assert(Combat.quotes(altered,"drone").is_empty())
            var denied:Dictionary=Session.attack_camp(altered,"drone",cell)
            assert(not denied["valid"] and denied["state"]==before and altered==before)
        var actual:Dictionary=Session.attack_camp(drone,"drone",cell)
        assert(actual["valid"] and actual["consumed_unit_id"]=="drone")
        assert(Codec.decode(Codec.encode(actual["state"]))==actual["state"])
    print("PASS camp platform authority: sixteen forged profiles rejected, both factions, real one-way consumption preserved")
    print("PASS camp platforms: disposable consumption, terminal save, reusable aircraft and naval domain")

# Reject malformed authoritative inputs before computing any combat quote.
# Legacy battles without economy or stock remain fully supported.
func _check_combat_authority(state:Dictionary,target:Vector2i,map:Array) -> void:
    var cases:Array=[]
    var bad:Dictionary=state.duplicate(true)
    bad["economy"]="invalid"
    cases.append(bad)
    bad=state.duplicate(true)
    bad["economy"]={}
    cases.append(bad)
    bad=state.duplicate(true)
    bad["economy"]["credits"][0]=-1
    cases.append(bad)
    bad=state.duplicate(true)
    bad["economy"]["credits"][1]=-1
    cases.append(bad)
    bad=state.duplicate(true)
    bad["faction"]=0.0
    cases.append(bad)
    bad=state.duplicate(true)
    bad["winner"]="-1"
    cases.append(bad)
    bad=state.duplicate(true)
    bad["units"].push_front("invalid")
    cases.append(bad)
    bad=state.duplicate(true)
    bad["units"][0]["ammo"]=99999
    cases.append(bad)
    bad=state.duplicate(true)
    bad["units"][0]["ammo"]="1"
    cases.append(bad)
    bad=state.duplicate(true)
    bad["units"][0]["fuel"]=-1
    cases.append(bad)
    for candidate in cases:
        var snapshot:Dictionary=candidate.duplicate(true)
        assert(not Combat.quote(candidate,"guard",target)["valid"])
        assert(Combat.quotes(candidate,"guard").is_empty())
        assert(Hints.camp_targets(candidate,"guard").is_empty())
        var rejected:Dictionary=Session.attack_camp(candidate,"guard",target)
        assert(not rejected["valid"] and rejected["state"]==snapshot)
        assert(candidate==snapshot)
        rejected["state"]["terrain"][0][0]="forest"
        assert(candidate==snapshot)
    var legacy:Dictionary=Session.start([
        Roles.make_unit("guard",0,Vector2i(3,2),"line"),
        Roles.make_unit("foe",1,target,"line")
    ],map,0,false,false,false,false)
    legacy["camps"]=[_camp("defensivo",target,1,7)]
    assert(not legacy.has("economy") and not legacy["units"][0].has("ammo"))
    assert(Combat.quote(legacy,"guard",target)["valid"])
    var legal:Dictionary=Session.attack_camp(legacy,"guard",target)
    assert(legal["valid"] and legal["state"]["camps"][0]["hp"]==2)
    assert(not legal["state"].has("economy"))
    assert(Codec.decode(Codec.encode(legal["state"]))==legal["state"])
    print("PASS camp combat authority: ten malformed inputs rejected, legacy attack preserved")


# The non-attacking roster also feeds fog and victory resolution.
# Reject malformed combat snapshots without mutating either army.
func _check_roster_authority(state:Dictionary,target:Vector2i)->void:
    var cases:Array=[]
    var bad:Dictionary=state.duplicate(true)
    bad["units"][2]["id"]=bad["units"][1]["id"]
    cases.append(bad)
    bad=state.duplicate(true)
    bad["units"][2]["pos"]=bad["units"][1]["pos"]
    cases.append(bad)
    bad=state.duplicate(true)
    bad["units"][2]["id"]=""
    cases.append(bad)
    bad=state.duplicate(true)
    bad["units"][1]["hp"]="7"
    cases.append(bad)
    bad=state.duplicate(true)
    bad["units"][1]["faction"]=2
    cases.append(bad)
    bad=state.duplicate(true)
    bad["units"][1]["vision"]=0
    cases.append(bad)
    bad=state.duplicate(true)
    bad["units"][2]["pos"]=Vector2i(-1,0)
    cases.append(bad)
    bad=state.duplicate(true)
    bad["units"][2]["domain"]="invalid"
    cases.append(bad)
    bad=state.duplicate(true)
    bad["units"][0]["acted"]=0
    cases.append(bad)
    bad=state.duplicate(true)
    bad["units"][0]["attack"]="5"
    cases.append(bad)
    bad=state.duplicate(true)
    bad["units"][0]["attack_range"]=1.0
    cases.append(bad)
    bad=state.duplicate(true)
    bad["control"]={}
    cases.append(bad)
    for candidate in cases:
        var before:Dictionary=candidate.duplicate(true)
        assert(not Combat.quote(candidate,"guard",target)["valid"])
        assert(Combat.quotes(candidate,"guard").is_empty())
        assert(Hints.camp_targets(candidate,"guard").is_empty())
        var denied:Dictionary=Session.attack_camp(candidate,"guard",target)
        assert(not denied["valid"] and denied["state"]==before and candidate==before)
        denied["state"]["units"][0]["hp"]=0
        assert(candidate==before)
    # Dead surface occupants are not collisions. An aircraft can also
    # share the living surface unit's cell without affecting the shot.
    var layered:Dictionary=state.duplicate(true)
    layered["units"][2]["pos"]=layered["units"][1]["pos"]
    layered["units"][2]["hp"]=0
    layered["units"].append(Roles.make_unit("air",1,target,"fighter"))
    layered=Visibility.update_exploration(layered)
    assert(Codec.decode(Codec.encode(layered))==layered)
    assert(Combat.quote(layered,"guard",target)==Combat.quote(state,"guard",target))
    var attack:Dictionary=Session.attack_camp(layered,"guard",target)
    assert(attack["valid"] and attack["state"]["units"][3]==layered["units"][3])
    assert(Codec.decode(Codec.encode(attack["state"]))==attack["state"])
    print("PASS camp combat roster: twelve malformed inputs, layered occupancy and dead units")


# Session must use the same authoritative rejection as the quote API,
# without coercing arbitrary winner variants or performing a second scan.
func _check_session_attack_authority(map:Array)->void:
    for side in [0,1]:
        var target:=Vector2i(4 if side==0 else 5,2)
        var origin:=target+Vector2i(-1 if side==0 else 1,0)
        var state:Dictionary=Session.start([
            Roles.make_unit("guard",side,origin,"line"),
            Roles.make_unit("foe",1-side,target,"line")
        ],map,side,true,false,false,false,true)
        state["camps"]=[_camp("defensivo",target,1-side,7)]
        state=Visibility.update_exploration(state)
        assert(state.has("opening") and state["opening"]["limit"]==1)
        assert(Codec.decode(Codec.encode(state))==state)
        var cases:Array=[]
        for spec in [["winner",[-1]],["winner",{}],["winner",null],
            ["faction",[side]],["faction",str(side)],["faction",{}],
            ["terrain",[]],["units",null],["opening",[]],["opening",{}]]:
            var bad:Dictionary=state.duplicate(true)
            bad[spec[0]]=spec[1]
            cases.append(bad)
        var exhausted:Dictionary=state.duplicate(true)
        exhausted["opening"]["used"]=exhausted["opening"]["limit"]
        cases.append(exhausted)
        var wrong_starter:Dictionary=state.duplicate(true)
        wrong_starter["opening"]["starter"]=1-side
        cases.append(wrong_starter)
        for candidate in cases:
            var original:Dictionary=candidate.duplicate(true)
            assert(not Combat.quote(candidate,"guard",target)["valid"])
            assert(Combat.quotes(candidate,"guard").is_empty())
            var direct:Dictionary=Combat.attack(candidate,"guard",target)
            var session:Dictionary=Session.attack_camp(candidate,"guard",target)
            assert(not session["valid"] and session==direct and candidate==original)
            session["state"]["camps"].clear()
            assert(candidate==original)
        var original:Dictionary=state.duplicate(true)
        var direct:Dictionary=Combat.attack(state,"guard",target)
        var session:Dictionary=Session.attack_camp(state,"guard",target)
        assert(session["valid"] and session==direct and state==original)
        assert(session["state"]["opening"]["used"]==1)
        assert(not Session.attack_camp(session["state"],"guard",target)["valid"])
        assert(Codec.decode(Codec.encode(session["state"]))==session["state"])
    print("PASS camp attack session authority: 24 malformed or exhausted states, exact opening and legacy parity")

# An unrelated unit cannot poison an otherwise legal structural attack.
# Preserve the exact valid quote, both factions and legacy omission.
func _check_complete_roster_profiles(map:Array)->void:
    var cell:=Vector2i(4,2)
    for side in [0,1]:
        var state:Dictionary=Session.start([
            Roles.make_unit("guard",side,Vector2i(3,2),"line"),
            Roles.make_unit("foe",1-side,cell,"line"),
            Roles.make_unit("air",1-side,Vector2i(8,6),"fighter")
        ],map,side,true,false,true,true)
        state["camps"]=[_camp("defensivo",cell,1-side,7)]
        state=Visibility.update_exploration(state)
        var expected:Dictionary=Combat.quote(state,"guard",cell)
        assert(expected["valid"] and expected["damage"]==5)
        assert(Codec.decode(Codec.encode(state))==state)
        var cases:Array=[
            ["role","unknown"],["role",7],["domain","ground"],
            ["target_domains",["ground"]],["target_domains",["air","air"]],
            ["acted",0],["moved",1],["reacted","false"],
            ["ammo",-1],["fuel",10001],["attack_range",9],
            ["attack_min_range",0],["move_points",-1],["attack",10001],
            ["defense","1"],["cover",null]]
        for spec in cases:
            var bad:Dictionary=state.duplicate(true)
            bad["units"][2][spec[0]]=spec[1]
            var before:Dictionary=bad.duplicate(true)
            assert(Codec.encode(bad).is_empty())
            assert(not Combat.quote(bad,"guard",cell)["valid"])
            assert(Combat.quotes(bad,"guard").is_empty())
            assert(Hints.camp_targets(bad,"guard").is_empty())
            var denied:Dictionary=Session.attack_camp(bad,"guard",cell)
            assert(not denied["valid"] and denied["state"]==before and bad==before)
        var legacy:Dictionary=state.duplicate(true)
        for key in ["role","ammo","fuel","attack_range","attack_min_range","vision","moved","reacted"]:
            legacy["units"][1].erase(key)
        assert(Codec.decode(Codec.encode(legacy))==legacy)
        assert(Combat.quote(legacy,"guard",cell)==expected)
        var shot:Dictionary=Session.attack_camp(legacy,"guard",cell)
        assert(shot["valid"] and Codec.decode(Codec.encode(shot["state"]))==shot["state"])
    print("PASS camp complete roster authority: 32 malformed unrelated profiles, exact quote and legacy save parity")
