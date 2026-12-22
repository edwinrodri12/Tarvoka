extends SceneTree

# Evidence only: same AI and formation with/without optional camps, swapping
# the opening side. No proposed or official gameplay parameters are changed.
const Session = preload("res://scripts/core/BattleSession.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Planner = preload("res://scripts/core/CampPlanner.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")
const Camps = preload("res://scripts/core/CampTactics.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")

const QA_RULES := {"construction":{
    "defensivo":{"cost":80,"hp":7},
    "reconocimiento":{"cost":70,"hp":5,"vision":2},
    "suministros":{"cost":90,"hp":6},
    "medico":{"cost":60,"hp":5}},
    "medical":{"medical_hp":2,"medical_cost":40}}
const HALF_TURNS := 10

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    assert(Camps.kind_for("engineer")=="defensivo" and Roles.valid("engineer"))
    var rollup := {"off":[0,0,0,0,0,0,0,0,0],"on":[0,0,0,0,0,0,0,0,0]}
    for map_id in [0,3]:
        for fog in [false,true]:
            for weather in ["clear","snow"]:
                for first in [0,1]:
                    for with_camps in [false,true]:
                        var r: Dictionary = _match(map_id,fog,weather,first,with_camps)
                        if r.is_empty():
                            quit(1)
                            return
                        var key: String = "on" if with_camps else "off"
                        var totals: Array = rollup[key]
                        totals[0]+=1
                        totals[1]+=r["actions"]
                        totals[2]+=r["first_wins"]
                        totals[3]+=r["second_wins"]
                        totals[4]+=r["unfinished"]
                        totals[5]+=r["builds"]
                        totals[6]+=r["attacks_on_camps"]
                        totals[7]+=r["opening_material_delta"]
                        totals[8]+=r["buys"]
                        print("CAMP_BALANCE_MATCH "+JSON.stringify(r))
    for key in rollup:
        var totals: Array=rollup[key]
        assert(totals[0]==16 and totals[1]>0 and totals[8]>0)
        assert(totals[2]+totals[3]+totals[4]==16)
    assert(rollup["off"][5]==0 and rollup["off"][6]==0)
    _forced_defense_opportunity()
    print("CAMP_BALANCE_TOTAL groups = "+JSON.stringify(rollup))
    print("PASS camp balance 32 games: paired openings, costs, structural orders and valid saves")
    quit(0)

func _match(map_id: int,fog: bool,weather: String,first: int,with_camps: bool) -> Dictionary:
    var terrain: Array = Scenarios.terrain(map_id)
    var army: Array = []
    var roles: Array[String] = ["engineer","line","artillery","scout","tank","mobile_aa"]
    for side in [0,1]:
        for i in range(roles.size()):
            var cell := Vector2i(1 if side==0 else 8,i+1)
            army.append(Roles.make_unit("%d_%d" % [side,i],side,cell,roles[i]))
    var state: Dictionary = Session.start(army,terrain,first,fog,false,true,true,true,weather)
    assert(not state.is_empty())
    if with_camps:
        var setup: Dictionary = Session.configure_camps(state,QA_RULES)
        assert(setup["valid"])
        state=setup["state"]
    assert(Codec.decode(Codec.encode(state))==state)
    var builds := 0
    var structural_attacks := 0
    var actions := 0
    var buys := 0
    var construction_by_kind: Dictionary = {}
    for half in range(HALF_TURNS):
        if state["winner"]!=-1:
            break
        var side: int = state["faction"]
        for n in range(mini(24,state["units"].size()*2)):
            var old_funds: Array = state["economy"]["credits"].duplicate()
            var step: Dictionary = AI.step(state)
            if not step.get("valid",false):
                break
            var kind: String = step["action"]
            var next: Dictionary = step["state"]
            assert(next["faction"]==side and Economy.valid(next["economy"],terrain))
            assert(next["economy"]["credits"][1-side]==old_funds[1-side])
            if kind=="deploy_camp":
                assert(with_camps and Camps.valid(next))
                var added: Dictionary=next["camps"].back()
                var category: String=added["kind"]
                assert(next["economy"]["credits"][side]==old_funds[side]-int(QA_RULES["construction"][category]["cost"]))
                assert(added["owner"]==side)
                construction_by_kind[category]=int(construction_by_kind.get(category,0))+1
                builds+=1
            elif kind=="attack_camp":
                assert(with_camps and Camps.valid(next))
                assert(next["economy"]["credits"][side]==old_funds[side])
                structural_attacks+=1
            elif kind=="produce":
                assert(next["economy"]["credits"][side]==old_funds[side]-int(step["cost"]))
                buys+=1
            state=next
            actions+=1
            if state["winner"]!=-1:
                break
        if state["winner"]==-1:
            var handoff: Dictionary = Session.end_turn(state)
            assert(handoff["valid"])
            state=handoff["state"]
    assert(Codec.decode(Codec.encode(state))==state)
    var winner: int = state["winner"]
    var value: Array = state["economy"]["credits"].duplicate()
    for unit in state["units"]:
        if unit["hp"]>0:
            value[unit["faction"]]+=Economy.cost(unit["role"])
    return {"map":map_id,"fog":fog,"weather":weather,"first":first,"camps":with_camps,
        "actions":actions,"first_wins":int(winner==first),"second_wins":int(winner==1-first),
        "unfinished":int(winner==-1),"builds":builds,"attacks_on_camps":structural_attacks,
        "opening_material_delta":int(value[first])-int(value[1-first]),"buys":buys,
        "by_kind":construction_by_kind}

# Deliberate construction opportunity, separate from organic games:
# incumbent engineer is threatened by an indirect unit 2 tiles away.
# It must cost the same for either faction and must not exist without policy.
func _forced_defense_opportunity() -> void:
    var count := 0
    for side in [0,1]:
        for weather in ["clear","snow"]:
            var x: int = 3 if side==0 else 6
            var army: Array = [
                Roles.make_unit("engineer",side,Vector2i(x,2),"engineer"),
                Roles.make_unit("threat",1-side,Vector2i(x,4),"artillery")
            ]
            var base: Dictionary=Session.start(army,Scenarios.terrain(0),side,false,false,true,true,false,weather)
            for site in base["economy"]["sites"]:
                site["owner"] = side
            var before: Dictionary=base.duplicate(true)
            for enabled in [false,true]:
                var chosen: Dictionary=Session.configure_camps(base,QA_RULES)["state"] if enabled else base
                var observation: Dictionary=Observation.for_faction(chosen,side)
                var friend: Array = []
                var enemy: Array = []
                for unit in observation["units"]:
                    if unit["faction"]==side:
                        friend.append(unit)
                    else:
                        enemy.append(unit)
                var order: Dictionary=Planner.step(chosen,observation,friend,enemy)
                if enabled:
                    assert(order["valid"] and order["action"]=="deploy_camp" and order["state"]["camps"].size()==1)
                    var camp: Dictionary=order["state"]["camps"][0]
                    assert(camp["kind"]=="defensivo" and camp["owner"]==side and camp["max_hp"]==7)
                    assert(order["state"]["economy"]["credits"][side]==chosen["economy"]["credits"][side]-80)
                    assert(Codec.decode(Codec.encode(order["state"]))==order["state"])
                else:
                    assert(not order["valid"])
                assert(base==before)
                count+=1
    assert(count==8)
    print("PASS camp opportunity: 8 matched defensive deployment choices; both factions, clear/snow and off/on")
