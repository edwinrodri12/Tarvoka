extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

func _initialize()->void:
    var counts:Dictionary={}
    var keys:Array=Session.Powers.POWERS.keys()
    for pair in range(4):
        for opener in [0,1]:
            var state:Dictionary=Session.start(Roles.modern_armies(true),Scenarios.terrain(pair),opener,pair%2==1,true,true,true,true,"clear",false,true)
            state.visual_factions={"0":keys[pair*2],"1":keys[pair*2+1]}
            var actions:=0
            for phase in range(80):
                var limit:int=state.units.size()*2+state.economy.sites.size()+5
                for step in range(limit):
                    var order:Dictionary=AI.step(state)
                    if not order.valid:
                        break
                    assert(step<limit-1)
                    counts[order.action]=counts.get(order.action,0)+1
                    state=order.state
                    actions+=1
                    if state.winner!=-1:
                        break
                if state.winner==-1:
                    var end:Dictionary=Session.end_turn(state)
                    assert(end.valid)
                    state=end.state
                var decoded:Dictionary=Codec.decode(Codec.encode(state))
                assert(decoded==state)
                state=decoded
                if state.winner!=-1:
                    break
            print("EVOLUTION ",pair," first=",opener," winner=",state.winner," turns=",state.economy.turn," orders=",actions," total=",counts)
            assert(state.winner!=-1)
    assert(counts.get("upgrade",0)>0 and counts.get("power",0)>0)
    print("PASS 8 evolution matches with save/reload after each phase")
    quit()
