extends SceneTree
const Session = preload("res://scripts/core/BattleSession.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")

func _initialize()->void:
    for side in [0,1]:
        for fog in [false,true]:
            var x:int=9 if side==0 else 0
            var pier:=Vector2i(x,1)
            var dock:=Vector2i(x,0)
            var army:Array=[Roles.make_unit("A",side,Vector2i(8 if side==0 else 1,1),"line"),
                Roles.make_unit("B",1-side,Vector2i(9-x,6),"tank")]
            var start:Dictionary=Session.start(army,Scenarios.terrain(3),side,fog,false,true,true)
            for site in start.economy.sites:
                if site.pos!=dock:
                    site.owner=side
            start.economy.credits=[0,0]
            if fog:
                start=Session.Visibility.update_exploration(start)
            var frozen:Dictionary=start.duplicate(true)
            var order:Dictionary=AI.step(start)
            assert(start==frozen and order.valid and order.action=="move")
            assert(order.destination==pier and order.reason=="capture_factory")
            var progress:Dictionary=Session.end_turn(order.state).state
            assert(Session.Economy.site_at(progress.economy,dock).capture.left==10)
            var reply:Dictionary=Session.end_turn(Codec.decode(Codec.encode(progress))).state
            for step in range(10):
                var next:Dictionary=AI.step(reply)
                if not next.valid:
                    break
                reply=next.state
                assert(reply.units[0].pos==pier)
            var result:Dictionary=Session.end_turn(reply).state
            assert(Session.Economy.site_at(result.economy,dock).owner==side)
            assert(Codec.decode(Codec.encode(result))==result)
    print("PASS coastal AI: both shores with and without fog, land approach, hold, save and transfer")
    quit()
