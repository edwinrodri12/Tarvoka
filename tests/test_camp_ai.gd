extends SceneTree
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const AI=preload("res://scripts/core/BasicAI.gd")
const Planner=preload("res://scripts/core/CampPlanner.gd")
const Observe=preload("res://scripts/core/AIObservation.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
const Camps=preload("res://scripts/core/CampTactics.gd")
const Logistics=preload("res://scripts/core/Logistics.gd")
const Services=preload("res://scripts/core/CampServices.gd")
const Economy=preload("res://scripts/core/UrbanEconomy.gd")
const Codec=preload("res://scripts/core/SaveCodec.gd")
const Rules=preload("res://scripts/core/Rules.gd")
const Turns=preload("res://scripts/core/Turns.gd")
const Domains=preload("res://scripts/core/Domains.gd")
const Actions=preload("res://scripts/core/BattleActions.gd")
const Weather=preload("res://scripts/core/Weather.gd")

func _rules()->Dictionary:
    return {"construction":{"defensivo":{"cost":80,"hp":7},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":6},"medico":{"cost":60,"hp":5}},
        "medical":{"medical_hp":2,"medical_cost":40}}

func _map()->Array:
    var terrain:Array=[]
    for y in range(8):
        var row:Array=[]
        row.resize(10)
        row.fill("plain")
        terrain.append(row)
    return terrain

func _own_sites(state:Dictionary)->void:
    for site in state["economy"]["sites"]:
        site["owner"]=0

func _initialize()->void:
    var state:Dictionary=Session.start([
        Roles.make_unit("guard",0,Vector2i(3,2),"line"),
        Roles.make_unit("foe",1,Vector2i(8,6),"tank")
    ],_map(),0,true,false,true,true)
    _own_sites(state)
    state=Session.configure_camps(state,_rules())["state"]
    state["camps"]=[{"kind":"reconocimiento","owner":1,"pos":Vector2i(4,2),"hp":5,"max_hp":5,"vision":2}]
    state=Visibility.update_exploration(state)
    var baseline:Dictionary=state.duplicate(true)
    var act:Dictionary=AI.step(state)
    assert(act["valid"] and act["action"]=="attack_camp" and act["destroyed"])
    assert(act["state"]["camps"].is_empty() and state==baseline)
    assert(act["state"]["units"][0]["acted"])
    # A visible but unreachable structure listed first must not mask a
    # legal structure attack. This also exercises the public range filter.
    var ranged:Dictionary=state.duplicate(true)
    ranged["fog_enabled"]=false
    ranged["camps"].push_front({"kind":"defensivo","owner":1,"pos":Vector2i(7,6),"hp":7,"max_hp":7,"vision":0})
    assert(Camps.valid(ranged))
    var ranged_before:Dictionary=ranged.duplicate(true)
    var ranged_view:Dictionary=Observe.for_faction(ranged,0)
    var ranged_action:Dictionary=Planner.step(ranged,ranged_view,[ranged_view["units"][0]],[ranged_view["units"][1]])
    assert(ranged_action["valid"] and ranged_action["action"]=="attack_camp")
    assert(ranged_action["camp_pos"]==Vector2i(4,2) and ranged_action["destroyed"])
    assert(ranged_action["state"]["camps"].size()==1 and ranged==ranged_before)
    # No visible camp means no structure attack; hidden camp placement is
    # indistinguishable in the AI observation.
    var hidden:Dictionary=state.duplicate(true)
    hidden["camps"][0]["pos"]=Vector2i(7,6)
    hidden=Visibility.update_exploration(hidden)
    assert(Observe.for_faction(hidden,0)["camps"].is_empty())
    var empty:Dictionary=hidden.duplicate(true)
    empty["camps"]=[]
    var observed:Dictionary=Observe.for_faction(hidden,0)
    assert(observed==Observe.for_faction(empty,0))
    assert(not Planner.step(hidden,observed,[observed["units"][0]],[])["valid"])
    assert(AI.step(hidden).get("action","")!="attack_camp")
    # Engineer facing a visible longer-ranged threat can use defensive camp.
    var defense:Dictionary=Session.start([
        Roles.make_unit("eng",0,Vector2i(3,2),"engineer"),
        Roles.make_unit("enemy",1,Vector2i(3,4),"artillery")
    ],_map(),0,false,false,true,true)
    _own_sites(defense)
    defense=Session.configure_camps(defense,_rules())["state"]
    var info:Dictionary=Observe.for_faction(defense,0)
    var deployment:Dictionary=Planner.step(defense,info,[info["units"][0]],[info["units"][1]])
    assert(deployment["valid"] and deployment["action"]=="deploy_camp")
    assert(deployment["state"]["camps"][0]["kind"]=="defensivo")
    assert(deployment["state"]["economy"]["credits"][0]==defense["economy"]["credits"][0]-80)
    assert(not defense.has("camps"))
    # Reject a useful but occupied builder without blocking a second legal
    # builder; the real state and camp occupancy remain authoritative.
    var multiple:Dictionary=defense.duplicate(true)
    multiple["units"].append(Roles.make_unit("eng2",0,Vector2i(4,3),"engineer"))
    multiple["camps"]=[{"kind":"defensivo","owner":0,"pos":Vector2i(3,2),"hp":7,"max_hp":7,"vision":0}]
    assert(Camps.valid(multiple))
    var multiple_before:Dictionary=multiple.duplicate(true)
    var multiple_view:Dictionary=Observe.for_faction(multiple,0)
    var fallback:Dictionary=Planner.step(multiple,multiple_view,[multiple_view["units"][0],multiple_view["units"][2]],[multiple_view["units"][1]])
    assert(fallback["valid"] and fallback["action"]=="deploy_camp" and fallback["unit_id"]=="eng2")
    assert(fallback["state"]["camps"].size()==2 and multiple==multiple_before)
    var no_policy:Dictionary=defense.duplicate(true)
    no_policy.erase(Camps.RULES_FIELD)
    assert(not Planner.step(no_policy,info,[info["units"][0]],[info["units"][1]])["valid"])
    # Service usefulness must match the real paid service contract.
    # The fixture invokes the planning predicate directly; no new playable
    # specialist profile or balance value is introduced.
    var support:Dictionary=Session.start([
        Roles.make_unit("builder",0,Vector2i(3,2),"engineer"),
        Roles.make_unit("tank",0,Vector2i(4,2),"tank"),
        Roles.make_unit("guard",0,Vector2i(3,3),"line"),
        Roles.make_unit("enemy",1,Vector2i(8,6),"tank")
    ],_map(),0,false,false,true,true)
    support=Session.configure_camps(support,_rules())["state"]
    support["units"][1]["ammo"]-=2
    support["units"][2]["hp"]-=2
    var builder:Dictionary=support["units"][0]
    var build_price:int=int(_rules()["construction"]["suministros"]["cost"])
    support["economy"]["credits"][0]=build_price
    assert(not Planner._useful("suministros",builder,support,[],0))
    support["economy"]["credits"][0]=build_price+Logistics.MIN_SERVICE_PRICE-1
    assert(not Planner._useful("suministros",builder,support,[],0))
    support["economy"]["credits"][0]=build_price+Logistics.MIN_SERVICE_PRICE
    assert(Planner._useful("suministros",builder,support,[],0))
    assert(Planner._useful("suministros",builder,support,[],0,build_price+Logistics.MIN_SERVICE_PRICE))
    assert(not Planner._useful("suministros",builder,support,[],0,build_price+Logistics.MIN_SERVICE_PRICE-1))
    # At the minimum fee only one of two missing rounds is affordable.
    var partial:Dictionary=Logistics._calculate_quote(support["units"][1],Logistics.MIN_SERVICE_PRICE,"camp","",1000,1000)
    assert(partial["valid"] and partial["ammo"]==1 and partial["cost"]==Logistics.MIN_SERVICE_PRICE)
    support["economy"]["credits"][0]=200
    assert(Planner._useful("suministros",builder,support,[],0))
    var baseline_support:Dictionary=support.duplicate(true)
    assert(Planner._useful("suministros",builder,support,[],0))
    assert(support==baseline_support)
    support["economy"]["modern"]=false
    assert(not Planner._useful("suministros",builder,support,[],0))
    support["economy"]["modern"]=true
    support["economy"]["credits"][0]=99
    assert(not Planner._useful("medico",builder,support,[],0))
    support["economy"]["credits"][0]=100
    assert(Planner._useful("medico",builder,support,[],0))
    support["units"][2]["hp"]+=2
    assert(not Planner._useful("medico",builder,support,[],0))
    # Real movement into an existing service site, then paid service at
    # the end of the turn. No placement or stock is fabricated by the AI.
    var recovery:Dictionary=Session.start([
        Roles.make_unit("tank",0,Vector2i(3,3),"tank"),
        Roles.make_unit("foe",1,Vector2i(8,6),"tank")
    ],_map(),0,false,false,true,true)
    _own_sites(recovery)
    recovery=Session.configure_camps(recovery,_rules())["state"]
    recovery["camps"]=[{"kind":"suministros","owner":0,"pos":Vector2i(3,2),"hp":6,"max_hp":6,"vision":0}]
    recovery["units"][0]["ammo"]-=2
    recovery["economy"]["credits"][0]=200
    assert(Camps.valid(recovery))
    var snapshot:Dictionary=recovery.duplicate(true)
    var view:Dictionary=Observe.for_faction(recovery,0)
    var travel:Dictionary=Planner.step(recovery,view,[view["units"][0]],[view["units"][1]])
    assert(travel["valid"] and travel["action"]=="move" and travel["reason"]=="camp_service")
    assert(travel["destination"]==Vector2i(3,2) and travel["state"]["units"][0]["moved"])
    assert(recovery==snapshot and travel["state"]["economy"]["credits"][0]==200)
    var serviced:Dictionary=Session.end_turn(travel["state"])
    assert(serviced["valid"] and serviced["state"]["units"][0]["ammo"]==Logistics.ammo_capacity("tank"))
    assert(serviced["state"]["units"][0]["fuel"]==Logistics.fuel_capacity("tank"))
    var occupied:Dictionary=travel["state"].duplicate(true)
    occupied["units"][0]["moved"]=false
    var holding:Dictionary=Observe.for_faction(occupied,0)
    Planner.hold_service_occupants(holding,[holding["units"][0]],0)
    assert(holding["units"][0]["moved"] and not occupied["units"][0]["moved"])
    var poor_recovery:Dictionary=recovery.duplicate(true)
    poor_recovery["economy"]["credits"][0]=0
    view=Observe.for_faction(poor_recovery,0)
    assert(not Planner.step(poor_recovery,view,[view["units"][0]],[view["units"][1]])["valid"])
    var threat:Dictionary=recovery.duplicate(true)
    threat["units"][1]["pos"]=Vector2i(4,2)
    view=Observe.for_faction(threat,0)
    assert(not Planner.step(threat,view,[view["units"][0]],[view["units"][1]])["valid"])
    var full:Dictionary=recovery.duplicate(true)
    full["units"][0]["ammo"]=Logistics.ammo_capacity("tank")
    view=Observe.for_faction(full,0)
    assert(not Planner.step(full,view,[view["units"][0]],[view["units"][1]])["valid"])
    var blocked:Dictionary=recovery.duplicate(true)
    blocked["units"][1]["pos"]=Vector2i(3,2)
    view=Observe.for_faction(blocked,0)
    assert(not Planner.step(blocked,view,[view["units"][0]],[view["units"][1]])["valid"])
    # Two occupied camps cannot both reserve the same credits. Match the
    # real end-turn ordering, including already-acted occupants.
    var budget:Dictionary=Session.start([
        Roles.make_unit("supply",0,Vector2i(3,2),"tank"),
        Roles.make_unit("wounded",0,Vector2i(6,2),"line"),
        Roles.make_unit("foe",1,Vector2i(8,6),"tank")
    ],_map(),0,false,false,true,true)
    _own_sites(budget)
    budget=Session.configure_camps(budget,_rules())["state"]
    budget["camps"]=[
        {"kind":"suministros","owner":0,"pos":Vector2i(3,2),"hp":6,"max_hp":6,"vision":0},
        {"kind":"medico","owner":0,"pos":Vector2i(6,2),"hp":5,"max_hp":5,"vision":0}]
    budget["units"][0]["ammo"]-=2
    budget["units"][1]["hp"]-=2
    budget["units"][0]["acted"]=true
    budget["economy"]["credits"][0]=40
    assert(Camps.valid(budget))
    var before_budget:Dictionary=budget.duplicate(true)
    view=Observe.for_faction(budget,0)
    var reserved:Dictionary=Planner.service_reservation(view,0)
    assert(reserved["cost"]==24 and reserved["occupants"].has("supply"))
    assert(not reserved["occupants"].has("wounded"))
    assert(budget==before_budget)
    var completed:Dictionary=Services.apply_end_turn(budget,_rules()["medical"])
    assert(completed["economy"]["credits"][0]==16 and completed["units"][1]["hp"]==budget["units"][1]["hp"])
    budget["economy"]["credits"][0]=64
    view=Observe.for_faction(budget,0)
    reserved=Planner.service_reservation(view,0)
    assert(reserved["cost"]==64 and reserved["occupants"].size()==2)
    completed=Services.apply_end_turn(budget,_rules()["medical"])
    assert(completed["economy"]["credits"][0]==0)
    assert(completed["units"][1]["hp"]==budget["units"][1]["hp"]+2)
    # A new occupant in an earlier supply camp must not take the 40 credits
    # already reserved for the wounded unit in a later medical camp.
    # The former capped quote incorrectly allowed this move with 60 credits:
    # the real supply bill (two rounds plus fuel from travel) exceeds 20.
    var priority:Dictionary=budget.duplicate(true)
    priority["units"][0]["pos"]=Vector2i(3,3)
    priority["units"][0]["acted"]=false
    priority["economy"]["credits"][0]=60
    assert(Camps.valid(priority))
    var priority_before:Dictionary=priority.duplicate(true)
    view=Observe.for_faction(priority,0)
    reserved=Planner.service_reservation(view,0)
    assert(reserved["cost"]==40 and reserved["occupants"].has("wounded"))
    var forced:Dictionary=Session.move(priority,"supply",Vector2i(3,2))
    assert(forced["valid"])
    var forced_plan:Dictionary=Services.plan_services(forced["state"],0,_rules()["medical"])
    assert(not forced_plan["quotes"].has("wounded"))
    assert(not Planner.step(priority,view,[view["units"][0],view["units"][1]],[view["units"][2]])["valid"])
    assert(priority==priority_before)
    # With the medical camp first, the same move is legal: the tank can
    # receive a partial refill without reducing the earlier commitment.
    var reversed:Dictionary=priority.duplicate(true)
    reversed["camps"].reverse()
    view=Observe.for_faction(reversed,0)
    var reversed_before:Dictionary=view.duplicate(true)
    var safe_travel:Dictionary=Planner.step(reversed,view,[view["units"][0],view["units"][1]],[view["units"][2]])
    assert(safe_travel["valid"] and safe_travel["reason"]=="camp_service")
    assert(safe_travel["destination"]==Vector2i(3,2))
    var safe_plan:Dictionary=Services.plan_services(safe_travel["state"],0,_rules()["medical"])
    assert(safe_plan["quotes"]["wounded"]==reserved["quotes"]["wounded"])
    assert(safe_plan["quotes"]["supply"]["cost"]==20)
    assert(view==reversed_before)
    # More credits also allow the original camp order with a full service.
    var funded:Dictionary=priority.duplicate(true)
    funded["economy"]["credits"][0]=100
    view=Observe.for_faction(funded,0)
    safe_travel=Planner.step(funded,view,[view["units"][0],view["units"][1]],[view["units"][2]])
    assert(safe_travel["valid"] and safe_travel["reason"]=="camp_service")
    safe_plan=Services.plan_services(safe_travel["state"],0,_rules()["medical"])
    assert(safe_plan["quotes"]["wounded"]==reserved["quotes"]["wounded"])
    assert(safe_plan["quotes"]["supply"]["ammo"]==2)
    var paid:Dictionary=Services.apply_end_turn(safe_travel["state"],_rules()["medical"])
    assert(paid["units"][1]["hp"]==funded["units"][1]["hp"]+2)
    assert(paid["economy"]["credits"][0]==100-safe_plan["cost"])
    print("PASS camp AI reservation: earlier refill cannot displace committed later service")
    # A legacy recruitment with exactly its cost must be refused when
    # the medical bill would otherwise be lost.
    var recruit:Dictionary=Session.start([
        Roles.make_unit("guard",0,Vector2i(3,2),"line"),
        Roles.make_unit("enemy",1,Vector2i(8,6),"line")
    ],_map(),0,false,false,true,false)
    _own_sites(recruit)
    recruit=Session.configure_camps(recruit,_rules())["state"]
    recruit["camps"]=[{"kind":"medico","owner":0,"pos":Vector2i(3,2),"hp":5,"max_hp":5,"vision":0}]
    recruit["units"][0]["hp"]-=2
    recruit["units"][0]["acted"]=true
    var cheapest:int=1000000
    for role in ["line","scout","piercer","bulwark","artillery"]:
        cheapest=mini(cheapest,Economy.cost(role))
    recruit["economy"]["credits"][0]=cheapest
    assert(not AI.step(recruit)["valid"])
    recruit["economy"]["credits"][0]=cheapest+40
    var purchased:Dictionary=AI.step(recruit)
    assert(purchased["valid"] and purchased["action"]=="produce")
    assert(purchased["state"]["economy"]["credits"][0]>=40)
    _check_last_platform()
    _check_recruitment_reservation()
    _check_camp_destination_ties()
    _check_local_service_context()
    _check_shared_surface_paths()
    print("PASS camp AI: observed structural target, hidden camp isolation, useful defensive construction and opt-in policy")
    quit(0)


# The real combat engine allows manual sacrifice. Only the autonomous
# structural planner avoids spending the last living unit on a building.
func _check_last_platform()->void:
    for side in [0,1]:
        for role in ["fpv","loitering"]:
            var state:Dictionary=Session.start([
                Roles.make_unit("drone",side,Vector2i(3,2),role),
                Roles.make_unit("foe",1-side,Vector2i(8,6),"tank")
            ],_map(),side,true,false,true,true)
            state=Session.configure_camps(state,_rules())["state"]
            var target:=Vector2i(4,2)
            state["camps"]=[{"kind":"medico","owner":1-side,"pos":target,"hp":1,"max_hp":5,"vision":0}]
            state=Visibility.update_exploration(state)
            assert(Camps.valid(state))
            var before:Dictionary=state.duplicate(true)
            var observed:Dictionary=Observe.for_faction(state,side)
            var projected:Dictionary=observed.duplicate(true)
            var manual:Dictionary=Session.attack_camp(state,"drone",target)
            assert(manual["valid"] and manual["destroyed"] and manual["state"]["winner"]==1-side)
            assert(not Planner.step(state,observed,[observed["units"][0]],[])["valid"])
            assert(state==before and observed==projected)
            # An already-acted friendly survivor still counts; do not use
            # the list of actionable units as the count of living units.
            var backed:Dictionary=state.duplicate(true)
            backed["units"].append(Roles.make_unit("survivor",side,Vector2i(1,1),"line"))
            backed["units"][2]["acted"]=true
            backed=Visibility.update_exploration(backed)
            var info:Dictionary=Observe.for_faction(backed,side)
            var attack:Dictionary=Planner.step(backed,info,[info["units"][0]],[])
            assert(attack["valid"] and attack["action"]=="attack_camp")
            assert(attack["destroyed"] and attack["state"]["winner"]==-1)
            assert(attack["state"]["units"][2]["hp"]>0)
            # A dead ally in the observation is not a living survivor.
            backed["units"][2]["hp"]=0
            info=Observe.for_faction(backed,side)
            assert(not Planner.step(backed,info,[info["units"][0]],[])["valid"])
    print("PASS camp AI last platform: avoids immediate defeat, counts acted living allies")


# Recruitment must leave an already committed medical bill affordable,
# even when every ally has acted and the AI uses its recruitment-only path.
func _check_recruitment_reservation()->void:
    for side in [0,1]:
        for modern in [false,true]:
            var state:Dictionary=Session.start([
                Roles.make_unit("patient",side,Vector2i(3 if side==0 else 6,2),"line"),
                Roles.make_unit("enemy",1-side,Vector2i(8 if side==0 else 1,6),"line")
            ],_map(),side,true,false,true,modern)
            var configured:Dictionary=Session.configure_camps(state,_rules())
            assert(configured["valid"])
            state=configured["state"]
            state["units"][0]["hp"]-=2
            state["units"][0]["acted"]=true
            state["camps"]=[{"kind":"medico","owner":side,"pos":state["units"][0]["pos"],"hp":5,"max_hp":5,"vision":0}]
            state=Visibility.update_exploration(state)
            state["economy"]["credits"][side]=Economy.MAX_CREDITS
            var cheapest:int=Economy.MAX_CREDITS
            var candidates:Array=["line","scout","piercer","bulwark","artillery"]
            if modern:
                candidates.append_array(["assault","engineer","logistics","tank","ifv","apc","mobile_aa","spg","sam","mlrs","ew","uav_recon","fpv","loitering","attack_heli","fighter","ucav","bomber"])
            for site in state["economy"]["sites"]:
                for role in candidates:
                    if Economy.can_purchase(state,site["pos"],role):
                        cheapest=mini(cheapest,Economy.cost(role))
            assert(cheapest<Economy.MAX_CREDITS)
            for budget in [cheapest,cheapest+39,cheapest+40]:
                var trial:Dictionary=state.duplicate(true)
                trial["economy"]["credits"][side]=budget
                var before:Dictionary=trial.duplicate(true)
                var view:Dictionary=Observe.for_faction(trial,side)
                assert(view["economy"]["credits"][1-side]==-1)
                var reserved:Dictionary=Planner.service_reservation(view,side)
                assert(reserved["cost"]==40 and reserved["quotes"].has("patient"))
                var order:Dictionary=AI.step(trial)
                if budget<cheapest+40:
                    assert(not order["valid"])
                    assert(order["state"]==trial)
                else:
                    assert(order["valid"] and order["action"]=="produce")
                    assert(order["state"]["economy"]["credits"][side]==40)
                    assert(order["state"]["units"].size()==trial["units"].size()+1)
                    assert(Services.authoritative_plan(order["state"],side,_rules()["medical"])==reserved)
                    var finished:Dictionary=Session.end_turn(order["state"])
                    assert(finished["valid"] and finished["state"]["economy"]["credits"][side]==0)
                    assert(finished["state"]["units"][0]["hp"]==trial["units"][0]["hp"]+2)
                    assert(Codec.decode(Codec.encode(finished["state"]))==finished["state"])
                assert(trial==before)
    print("PASS camp AI recruitment reserve: both factions and economies, twelve exact budget cases")

# Camp storage order remains authoritative for service bills. Only the
# choice between equally useful, legal destinations for one actor is
# independent of that order. Test horizontal symmetry in real actions.
func _check_camp_destination_ties()->void:
    var checks:=0
    for side in [0,1]:
        for fog in [false,true]:
            for service in [false,true]:
                var origin:=Vector2i(4 if side==0 else 5,3)
                var forward:Vector2i=origin+Vector2i(1 if side==0 else -1,0)
                var rear:Vector2i=origin+Vector2i(-1 if side==0 else 1,0)
                var state:Dictionary=Session.start([
                    Roles.make_unit("actor",side,origin,"tank" if service else "line"),
                    Roles.make_unit("foe",1-side,Vector2i(8 if side==0 else 1,6),"tank")
                ],_map(),side,fog,false,true,true)
                state=Session.configure_camps(state,_rules())["state"]
                var expected:Vector2i=rear if service else forward
                var kind:String="suministros" if service else "medico"
                var owner:int=side if service else 1-side
                var hp:int=6 if service else 1
                var max_hp:int=6 if service else 5
                state["camps"]=[
                    {"kind":kind,"owner":owner,"pos":forward,"hp":hp,"max_hp":max_hp,"vision":0},
                    {"kind":kind,"owner":owner,"pos":rear,"hp":hp,"max_hp":max_hp,"vision":0}
                ]
                state["economy"]["credits"][side]=200
                if service:
                    state["units"][0]["ammo"]-=2
                for reverse in [false,true]:
                    var trial:Dictionary=state.duplicate(true)
                    if reverse:
                        trial["camps"].reverse()
                    trial=Visibility.update_exploration(trial)
                    assert(Camps.valid(trial))
                    var before:Dictionary=trial.duplicate(true)
                    var observed:Dictionary=Observe.for_faction(trial,side)
                    var observed_before:Dictionary=observed.duplicate(true)
                    var friends:Array=[]
                    var enemies:Array=[]
                    for unit in observed["units"]:
                        if unit["faction"]==side:
                            friends.append(unit)
                        else:
                            enemies.append(unit)
                    assert(observed["camps"].size()==2)
                    var order:Dictionary=Planner.step(trial,observed,friends,enemies)
                    assert(order["valid"])
                    assert(order["unit_id"]=="actor")
                    if service:
                        assert(order["action"]=="move" and order["reason"]=="camp_service")
                        assert(order["destination"]==expected)
                        var plan:Dictionary=Services.authoritative_plan(order["state"],side,_rules()["medical"])
                        assert(plan["quotes"].has("actor"))
                        assert(plan["quotes"]["actor"]["ammo"]==2)
                        var paid:Dictionary=Session.end_turn(order["state"])
                        assert(paid["valid"])
                        assert(paid["state"]["units"][0]["ammo"]==Logistics.ammo_capacity("tank"))
                    else:
                        assert(order["action"]=="attack_camp" and order["destroyed"])
                        assert(order["camp_pos"]==expected)
                    assert(Codec.decode(Codec.encode(order["state"]))==order["state"])
                    assert(trial==before and observed==observed_before)
                    checks+=1
                # A strictly better target/cost must still take precedence
                # over the tie preference; no change to tactical scoring.
                var unequal:Dictionary=state.duplicate(true)
                if service:
                    unequal["camps"][1]["pos"]=rear+Vector2i(0,-1)
                else:
                    unequal["camps"][1]["hp"]=2
                unequal=Visibility.update_exploration(unequal)
                assert(Camps.valid(unequal))
                var view:Dictionary=Observe.for_faction(unequal,side)
                var chosen:Dictionary=Planner.step(unequal,view,[view["units"][0]],[])
                assert(chosen["valid"])
                assert(chosen.get("destination",chosen.get("camp_pos"))==(forward if service else rear))
                checks+=1
    assert(checks==24)
    print("PASS camp AI destination ties: 16 mirrored order invariances and 8 strict-priority actions")

# Compare the cached eligibility with the former per-camp predicate and
# the shared-bill planner with a fresh forecast and explicit fallback
# construction. No artificial specialist roles or new prices are needed.
func _check_local_service_context()->void:
    var decisions:=0
    var filters:=0
    for side in [0,1]:
        var mirror:=1 if side==0 else -1
        var x:=3 if side==0 else 6
        var origin:=Vector2i(x,3)
        var supply:=origin+Vector2i(0,-1)
        var alternative:=origin+Vector2i(-mirror,0)
        var engineer:=origin+Vector2i(mirror,0)
        var patient:=Vector2i(6 if side==0 else 3,2)
        var foe:=engineer+Vector2i(0,2)
        for fog in [false,true]:
            var base:Dictionary=Session.start([
                Roles.make_unit("tank",side,origin,"tank"),
                Roles.make_unit("eng",side,engineer,"engineer"),
                Roles.make_unit("patient",side,patient,"line"),
                Roles.make_unit("foe",1-side,foe,"artillery")
            ],_map(),side,fog,false,true,true)
            base=Session.configure_camps(base,_rules())["state"]
            base["units"][0]["ammo"]-=2
            base["units"][2]["hp"]-=2
            base["units"][2]["acted"]=true
            for duplicate_kind in [false,true]:
                var prepared:Dictionary=base.duplicate(true)
                prepared["camps"]=[
                    {"kind":"suministros","owner":side,"pos":supply,"hp":6,"max_hp":6,"vision":0},
                    {"kind":"medico","owner":side,"pos":patient,"hp":5,"max_hp":5,"vision":0}]
                if duplicate_kind:
                    prepared["camps"].append({"kind":"suministros","owner":side,"pos":alternative,"hp":6,"max_hp":6,"vision":0})
                assert(Camps.valid(prepared))
                for reverse in [false,true]:
                    for budget in [0,39,40,60,100,119,120,200]:
                        var trial:Dictionary=prepared.duplicate(true)
                        if reverse:
                            trial["camps"].reverse()
                        trial["economy"]["credits"][side]=budget
                        trial=Visibility.update_exploration(trial)
                        var before:Dictionary=trial.duplicate(true)
                        var observed:Dictionary=Observe.for_faction(trial,side)
                        var observed_before:Dictionary=observed.duplicate(true)
                        var friends:Array=[]
                        var enemies:Array=[]
                        for unit in observed["units"]:
                            if unit["faction"]==side:
                                friends.append(unit)
                            else:
                                enemies.append(unit)
                        var bill:Dictionary=Planner.service_reservation(observed,side)
                        var bill_before:Dictionary=bill.duplicate(true)
                        var available:int=budget-int(bill["cost"])
                        for unit in friends:
                            var old_filter:Array=[]
                            for camp in observed["camps"]:
                                if Planner._service_available(str(camp["kind"]),unit,observed,available):
                                    old_filter.append(camp)
                            var new_filter:Array=Planner._eligible_service_camps(observed["camps"],unit,observed,available)
                            assert(new_filter==old_filter)
                            filters+=1
                        var fresh:Dictionary=Planner._move_to_service(trial,observed,friends,enemies,side)
                        assert(Planner._move_to_service(trial,observed,friends,enemies,side,bill)==fresh)
                        var expected:Dictionary=fresh
                        if not expected.get("valid",false):
                            var builder:Dictionary=friends[1]
                            if available>=80 and Planner._useful("defensivo",builder,observed,enemies,side,available):
                                var built:Dictionary=Session.deploy_camp(trial,"eng","defensivo")
                                if built.get("valid",false):
                                    built["action"]="deploy_camp"
                                    built["unit_id"]="eng"
                                    expected=built
                        var actual:Dictionary=Planner.step(trial,observed,friends,enemies)
                        assert(actual==expected)
                        if actual.get("valid",false):
                            assert(Codec.decode(Codec.encode(actual["state"]))==actual["state"])
                        assert(bill==bill_before and observed==observed_before and trial==before)
                        decisions+=1
    assert(decisions==128 and filters==384)
    print("PASS camp local service context: 128 exact decisions, 384 ordered eligibility comparisons and detached bills")

# Frozen per-actor surface scan; all service and movement rules shared.
func _old_move_to_service(state:Dictionary,knowledge:Dictionary,friends:Array,enemies:Array,side:int,reservation:Dictionary={}) -> Dictionary:
    var idle:Dictionary={"valid":false}
    var credits:Array=knowledge.get("economy",{}).get("credits",[])
    if credits.size()!=2 or knowledge.get("camps",[]).is_empty():
        return idle
    if reservation.is_empty():
        reservation=Planner.service_reservation(knowledge,side)
    var available:int=int(credits[side])-int(reservation["cost"])
    if available<=0:
        return idle
    var fog:bool=Visibility.enabled(state)
    var visible:Dictionary=Visibility.visible_cells(state,side) if fog else {}
    var service_camps:Array=[]
    for camp in knowledge["camps"]:
        if int(camp.get("owner",-1))==side and str(camp.get("kind","")) in ["medico","suministros"]:
            if not fog or visible.has(camp["pos"]):
                service_camps.append(camp)
    if service_camps.is_empty():
        return idle
    var best:Dictionary={}
    var best_cost:int=1000000
    for unit in friends:
        if not Turns.can_move(unit,side) or Domains.domain(unit)!=Domains.GROUND or str(unit.get("role","")) in Actions.ONE_WAY_ROLES or reservation["occupants"].has(str(unit["id"])):
            continue
        # Skip pathfinding when none of the available service types can
        # benefit this unit at the current affordable tariff.
        var eligible:Array=Planner._eligible_service_camps(service_camps,unit,knowledge,available)
        if eligible.is_empty():
            continue
        var blocked:Array[Vector2i]=[]
        var transit:Array[Vector2i]=[]
        for other in knowledge.get("units",[]):
            if int(other.get("hp",0))<=0 or other.get("id")==unit.get("id") or Domains.layer(other)!=Domains.layer(unit):
                continue
            if int(other.get("faction",-1))==side:
                transit.append(other["pos"])
            else:
                blocked.append(other["pos"])
        var reachable:Dictionary=Rules.reachable(unit["pos"],Logistics.movement_budget(unit),knowledge["terrain"],blocked,Domains.GROUND,Logistics.road_fast(unit),transit,Weather.from_state(knowledge),Weather.traction(unit))
        for camp in eligible:
            var cell:Vector2i=camp["pos"]
            if cell==unit["pos"] or not reachable.has(cell) or cell in blocked or cell in transit or (fog and not visible.has(cell)):
                continue
            var candidate:Dictionary=unit.duplicate()
            candidate["pos"]=cell
            var cost:int=int(reachable[cell])
            Logistics.consume_move(candidate,cost)
            if not Planner._service_available(str(camp["kind"]),candidate,knowledge,available):
                continue
            var threatened:bool=false
            for enemy in enemies:
                if int(enemy.get("attack",0))>0 and Turns.in_attack_range(enemy,candidate):
                    threatened=true
                    break
            # Equal travel cost: stable rearward service destination
            # for the same actor, matching mirrored logistics ordering.
            # Never reorder the real camp array or its sequential bill.
            if threatened or cost>best_cost:
                continue
            if cost==best_cost and (best.get("unit_id")!=unit["id"] or not Planner._prefer_camp_cell(cell,best["destination"],side,false)):
                continue
            if not Planner._preserves_service_reservation(knowledge,side,candidate,reservation):
                continue
            best_cost=cost
            best={"unit_id":str(unit["id"]),"destination":cell}
    if best.is_empty():
        return idle
    var moved:Dictionary=Session.move(state,best["unit_id"],best["destination"])
    if not moved.get("valid",false):
        return idle
    moved["action"]="move"
    moved["reason"]="camp_service"
    moved["unit_id"]=best["unit_id"]
    moved["destination"]=best["destination"]
    return moved

func _check_shared_surface_paths()->void:
    var decisions:=0
    var paths:=0
    for side in [0,1]:
        var dx:int=1 if side==0 else -1
        var origin:=Vector2i(3 if side==0 else 6,3)
        var rear:=origin+Vector2i(-dx,0)
        var forward:=origin+Vector2i(dx,0)
        var patient:=origin+Vector2i(0,2)
        var foe:=Vector2i(8 if side==0 else 1,6)
        for fog in [false,true]:
            for threat in [false,true]:
                var state:Dictionary=Session.start([
                    Roles.make_unit("tank",side,origin,"tank"),
                    Roles.make_unit("air",side,origin,"fighter"),
                    Roles.make_unit("patient",side,patient,"line"),
                    Roles.make_unit("enemy",1-side,foe if not threat else origin+Vector2i(0,1),"tank")
                ],_map(),side,fog,false,true,true)
                state=Session.configure_camps(state,_rules())["state"]
                state["units"][0]["ammo"]-=2
                state["units"][2]["hp"]-=2
                state["camps"]=[
                    {"kind":"suministros","owner":side,"pos":rear,"hp":6,"max_hp":6,"vision":0},
                    {"kind":"suministros","owner":side,"pos":forward,"hp":6,"max_hp":6,"vision":0},
                    {"kind":"medico","owner":side,"pos":patient+Vector2i(dx,0),"hp":5,"max_hp":5,"vision":0}]
                assert(Camps.valid(state))
                for reverse_units in [false,true]:
                    for reverse_camps in [false,true]:
                        for budget in [0,40,100,200]:
                            var trial:Dictionary=state.duplicate(true)
                            if reverse_units:
                                trial["units"].reverse()
                            if reverse_camps:
                                trial["camps"].reverse()
                            trial["economy"]["credits"][side]=budget
                            trial=Visibility.update_exploration(trial)
                            var frozen:Dictionary=trial.duplicate(true)
                            var observed:Dictionary=Observe.for_faction(trial,side)
                            var observed_before:Dictionary=observed.duplicate(true)
                            var friends:Array=[]
                            var enemies:Array=[]
                            for unit in observed["units"]:
                                if unit["faction"]==side:
                                    friends.append(unit)
                                else:
                                    enemies.append(unit)
                            var context:Dictionary=Planner._surface_path_context(observed,side)
                            for unit in friends:
                                if Domains.domain(unit)!=Domains.GROUND:
                                    continue
                                var old_blocked:Array[Vector2i]=[]
                                var old_transit:Array[Vector2i]=[]
                                for other in observed["units"]:
                                    if other["hp"]<=0 or other["id"]==unit["id"] or Domains.layer(other)!=Domains.layer(unit):
                                        continue
                                    if other["faction"]==side:
                                        old_transit.append(other["pos"])
                                    else:
                                        old_blocked.append(other["pos"])
                                var shared_blocked:Array[Vector2i]=context["blocked"]
                                var shared_transit:Array[Vector2i]=context["transit"]
                                var filtered:Array[Vector2i]=shared_transit.duplicate()
                                filtered.erase(unit["pos"])
                                assert(shared_blocked==old_blocked and filtered==old_transit)
                                var old_route:Dictionary=Rules.reachable(unit["pos"],Logistics.movement_budget(unit),observed["terrain"],old_blocked,Domains.GROUND,Logistics.road_fast(unit),old_transit,Weather.from_state(observed),Weather.traction(unit))
                                var new_route:Dictionary=Rules.reachable(unit["pos"],Logistics.movement_budget(unit),observed["terrain"],shared_blocked,Domains.GROUND,Logistics.road_fast(unit),shared_transit,Weather.from_state(observed),Weather.traction(unit))
                                assert(new_route==old_route and new_route.keys()==old_route.keys())
                                paths+=1
                            var bill:Dictionary=Planner.service_reservation(observed,side)
                            var bill_before:Dictionary=bill.duplicate(true)
                            var expected:Dictionary=_old_move_to_service(trial,observed,friends,enemies,side,bill)
                            var actual:Dictionary=Planner._move_to_service(trial,observed,friends,enemies,side,bill)
                            assert(actual==expected and observed==observed_before and trial==frozen and bill==bill_before)
                            if actual.get("valid",false):
                                assert(Codec.decode(Codec.encode(actual["state"]))==actual["state"])
                            decisions+=1
    assert(decisions==128 and paths==256)
    print("PASS camp AI shared surface paths: 128 exact decisions, 256 ordered routes, layered occupancy and reservation parity")
