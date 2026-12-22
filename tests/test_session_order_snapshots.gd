extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Vision = preload("res://scripts/core/Visibility.gd")

func _initialize() -> void:
    for side in [0,1]:
        for fog in [false,true]:
            var dx:=1 if side==0 else -1
            var pos:=Vector2i(2 if side==0 else 7,2)
            var units:Array=[Roles.make_unit("A",side,pos,"line"),
                Roles.make_unit("B",1-side,pos+Vector2i(2*dx,0),"line"),
                Roles.make_unit("C",side,Vector2i(1,4),"scout")]
            var map:Array=Scenarios.terrain(0)
            map[2][pos.x+dx]="plain"
            var baseline:Dictionary=Session.start(units,map,side,fog,true,true,true,true,"clear",false,true)
            var moved:Dictionary=Session.move(baseline,"A",pos+Vector2i(dx,0))
            assert(moved.valid and moved.state.units[0].pos!=pos)
            _detached(baseline,Session.move(baseline,"B",pos))
            _detached(baseline,Session.move(baseline,"A",pos+Vector2i(dx,0)))
            var fight:Dictionary=Session.attack(moved.state,"A","B")
            assert(fight.valid and fight.damage>0)
            _detached(moved.state,fight)
            var factory:=Vector2i(0 if side==0 else 9,3)
            var bought:Dictionary=Session.purchase(baseline,factory,"scout")
            assert(bought.valid)
            _detached(baseline,bought)
            assert(units[0].pos==pos and baseline.units[0].pos==pos)
            assert(not baseline.units[0].get("moved",false) and baseline.opening.used==0)
    print("PASS order snapshots: 16 independent moves, denials, attacks and purchases, mirrored fog, save parity")
    quit()

func _detached(before:Dictionary, result:Dictionary)->void:
    var frozen:Dictionary=before.duplicate(true)
    var state:Dictionary=result.state
    assert(Codec.decode(Codec.encode(state))==state)
    if not result.valid:
        assert(state==before)
    if Vision.enabled(state):
        assert(state==Vision.update_exploration(state))
        state.explored["0"].clear()
        state.contacts.clear()
    state.units[2].hp=0
    state.terrain[2][1]="water"
    state.economy.sites[0].owner=9
    state.economy.credits[1]=0
    state.control.scores[0]=99
    state.opening.used=99
    assert(before==frozen)
