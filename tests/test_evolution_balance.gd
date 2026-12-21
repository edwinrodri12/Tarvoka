extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

func _initialize()->void:
    var sea:Array=Scenarios.terrain(3)
    for side in [0,1]:
        for fog in [false,true]:
            var start:Dictionary=Session.start(Roles.modern_armies(),sea,side,fog,true,true,true,true,"clear",false,true)
            var reply:Dictionary=Session.end_turn(start).state
            assert(reply.faction==1-side and reply.opening.limit==start.opening.limit)
            assert(reply.economy.credits==start.economy.credits and reply.opening.used==0)
            assert(Codec.decode(Codec.encode(reply))==reply)
            var spent:Dictionary=reply.duplicate(true)
            spent.opening.used=spent.opening.limit
            assert(not AI.step(spent).valid)
            var next:Dictionary=Session.end_turn(reply).state
            assert(not next.has("opening") and next.economy.credits[side]==2750)
            var round_two:Dictionary=Session.end_turn(next).state
            assert(not round_two.has("opening") and round_two.economy.credits==[2750,2750])
    for legacy in [false,true]:
        var unrestricted:Dictionary=Session.start(Roles.modern_armies(),sea,0,false,false,true,true,legacy,"clear",false,not legacy)
        var regular:Dictionary=Session.end_turn(unrestricted).state
        assert(not regular.has("opening") and regular.economy.credits==[2500,2750])
    var land:=Vector2i(9,1)
    var dock:=Vector2i(9,0)
    var troops:Array=[Roles.make_unit("A",0,land,"line"),Roles.make_unit("B",1,Vector2i(7,4),"tank")]
    var coast:Dictionary=Session.start(troops,sea,0,true,false,true,true,false,"clear",false,true)
    # Leave an already friendly installation underfoot. It is the pier,
    # not a second capture or a source of farmable experience.
    Session.Economy.site_at(coast.economy,land).owner=0
    var partial:Dictionary=Session.end_turn(coast).state
    assert(not partial.units[0].has("merit"))
    assert(Session.Economy.site_at(partial.economy,dock).capture.left==10)
    var loaded:Dictionary=Codec.decode(Codec.encode(partial))
    assert(loaded==partial)
    var captured:Dictionary=Session.end_turn(Session.end_turn(loaded).state).state
    assert(Session.Economy.site_at(captured.economy,dock).owner==0)
    assert(captured.units[0].merit==6 and captured.units[0].xp_sources.has("capture/"+str(dock)))
    assert(Codec.decode(Codec.encode(captured))==captured)
    assert(Session.end_turn(Session.end_turn(captured).state).state.units[0].merit==6)
    troops.append(Roles.make_unit("C",1,dock,"patrol"))
    var guarded:Dictionary=Session.start(troops,sea,0,false,false,true,true,false,"clear",false,true)
    Session.Economy.site_at(guarded.economy,land).owner=0
    assert(not Session.end_turn(guarded).state.units[0].has("merit"))
    for threat in ["usv","attack_heli"]:
        var force:Array=[Roles.make_unit("A",0,Vector2i(2,3),"tank"),Roles.make_unit("B",1,Vector2i(8,0),threat)]
        var battle:Dictionary=Session.start(force,sea,0,false,false,true,true,false,"clear",false,true)
        var order:Dictionary=AI.step(battle)
        assert(order.valid and order.action=="produce" and order.reason=="cover_"+AI.Domains.domain(force[1]))
        assert(AI.Domains.can_attack(order.state.units.back(),force[1]))
        assert(Codec.decode(Codec.encode(order.state))==order.state)
        var masked:Dictionary=Session.start(force,sea,0,true,false,true,true,false,"clear",false,true)
        var blind:Dictionary=AI.step(masked)
        assert(not str(blind.get("reason","")).begins_with("cover_"))
    print("PASS balanced Evolution opening, legacy income, coastal XP, visible naval and air counters")
    quit()
