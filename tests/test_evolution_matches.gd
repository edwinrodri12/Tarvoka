extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

func _initialize()->void:
    var baseline:bool="--baseline" in OS.get_cmdline_user_args()
    var elimination:bool="--elimination" in OS.get_cmdline_user_args()
    var sweep:bool="--sweep" in OS.get_cmdline_user_args()
    var follow:bool=elimination and "--follow-through" in OS.get_cmdline_user_args()
    var pending_at_50:=0
    var runs:int=32 if sweep else 4
    var wins_first:=0
    var finished:=0
    var counts:Dictionary={}
    var keys:Array=Session.Powers.POWERS.keys()
    for trial in range(runs):
        var pair:=trial%4
        var map:int=(pair+(trial >> 3))%4
        var reverse:int=(trial >> 2)%2
        for opener in [0,1]:
            var state:Dictionary=Session.start(Roles.modern_armies(true),Scenarios.terrain(map),opener,map%2==1,not elimination,true,true,true,"clear",false,not baseline)
            state.visual_factions={"0":keys[pair*2+reverse],"1":keys[pair*2+1-reverse]}
            var actions:=0
            for phase in range(100 if follow else (50 if elimination else 80)):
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
                if elimination and phase==49 and state.winner==-1:
                    pending_at_50+=1
                    print("PENDING50 map=",map," first=",opener," credits=",state.economy.credits," orders=",actions)
                if state.winner!=-1:
                    break
            print("MATCH ",trial," map=",map," first=",opener," winner=",state.winner," turns=",state.economy.turn," orders=",actions," total=",counts)
            if state.winner!=-1:
                finished+=1
                wins_first+=int(state.winner==opener)
    print("RESULT baseline=",baseline," elimination=",elimination," finished=",finished,"/",runs*2," starter=",wins_first," responder=",finished-wins_first," actions=",counts)
    if elimination:
        print("PENDING at 50 phases: ",pending_at_50)
    if not elimination or follow:
        assert(finished==runs*2)
    if not baseline:
        assert(counts.get("upgrade",0)>0 and counts.get("power",0)>0)
    else:
        assert(not counts.has("power") and not counts.has("upgrade"))
    print("PASS phase limits, save/reload and order checks")
    quit()
