extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Vision = preload("res://scripts/core/Visibility.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")

func _initialize()->void:
    for side in [0,1]:
        var viewer:=1-int(side)
        var edge:int=9 if side==0 else 0
        var dx:int=-1 if side==0 else 1
        var dock:=Vector2i(edge,0)
        var pier:=Vector2i(edge,1)
        var observer:Dictionary=Roles.make_unit("watch",viewer,Vector2i(edge+dx*2,0),"patrol")
        observer.vision=2
        var army:Array=[Roles.make_unit("shore",side,pier,"line"),observer]
        var state:Dictionary=Session.start(army,Scenarios.terrain(3),side,true,false,true,true)
        for site in state.economy.sites:
            site.owner=-1 if site.pos==dock else side
        state=Session.end_turn(state).state
        var sight:Dictionary=Vision.visible_cells(state,viewer)
        assert(sight.has(dock) and not sight.has(pier))
        var masked:Dictionary=Vision.observed_state(state,viewer)
        assert(not Economy.site_at(masked.economy,dock).has("capture"),"Visible water must not identify a hidden shore party")
        var known:Dictionary=Vision.observed_state(state,side)
        assert(Economy.site_at(known.economy,dock).capture.left==10)
        var near:Dictionary=Session.move(state,"watch",Vector2i(edge+dx,0))
        assert(near.valid and Vision.visible_cells(near.state,viewer).has(pier))
        var revealed:Dictionary=Vision.observed_state(near.state,viewer)
        assert(Economy.site_at(revealed.economy,dock).capture.unit=="shore")
        var blocked:Dictionary=Session.move(state,"watch",dock)
        assert(blocked.valid and not Economy.site_at(blocked.state.economy,dock).has("capture"))
        var defending:Dictionary=state.duplicate(true)
        Economy.site_at(defending.economy,dock).owner=viewer
        var launched:Dictionary=Session.purchase(defending,dock,"patrol")
        assert(launched.valid and not Economy.site_at(launched.state.economy,dock).has("capture"))
        assert(Codec.decode(Codec.encode(launched.state))==launched.state)
        var turn:Dictionary=Session.end_turn(state).state
        var leave:Dictionary=Session.move(turn,"shore",Vector2i(edge+dx,1))
        assert(leave.valid and not Economy.site_at(leave.state.economy,dock).has("capture"))
        assert(Codec.decode(Codec.encode(leave.state))==leave.state)
        assert(Economy.site_at(state.economy,dock).capture.left==10)
    print("PASS capture privacy: both shores, hidden identity, sight recovery, immediate blockade and departure")
    quit()
