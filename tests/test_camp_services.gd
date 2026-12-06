extends SceneTree
const Session=preload("res://scripts/core/BattleSession.gd")
const Services=preload("res://scripts/core/CampServices.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Logistics=preload("res://scripts/core/Logistics.gd")
const Codec=preload("res://scripts/core/SaveCodec.gd")
const Camps=preload("res://scripts/core/CampTactics.gd")
const Hints=preload("res://scripts/core/TacticalHints.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
const Economy=preload("res://scripts/core/UrbanEconomy.gd")
const Roster=preload("res://scripts/core/UnitRosterContract.gd")
const Observation=preload("res://scripts/core/AIObservation.gd")

func _camp(kind:String,cell:Vector2i,side:int=0) -> Dictionary:
    return {"kind":kind,"pos":cell,"owner":side,"hp":5,"max_hp":5,"vision":0}

# Mirror the same valid fixture for both owners. Check every budget
# boundary rather than only a full payment, and keep aerial occupants
# ahead of their ground counterparts in the unit list.
func _test_symmetric_forecast(map:Array,policy:Dictionary)->void:
    var budgets:Array[int]=[0,1,19,20,21,29,30,39,40,41,59,60,61,79,80,81,100,120]
    var by_budget:Dictionary={}
    for side in [0,1]:
        var other:int=1-side
        var state:Dictionary=Session.start([
            Roles.make_unit("air_supply",side,Vector2i(3,2),"fighter"),
            Roles.make_unit("air_medical",side,Vector2i(6,2),"fighter"),
            Roles.make_unit("ground_supply",side,Vector2i(3,2),"tank"),
            Roles.make_unit("ground_medical",side,Vector2i(6,2),"line"),
            Roles.make_unit("enemy_occupant",other,Vector2i(3,3),"line"),
            Roles.make_unit("near",side,Vector2i(4,3),"line")
        ],map,side,true,false,true,true)
        state["camps"]=[_camp("suministros",Vector2i(3,2),side),
            _camp("medico",Vector2i(6,2),side),_camp("medico",Vector2i(3,3),side)]
        assert(Camps.valid(state))
        state["units"][0]["ammo"]-=1
        state["units"][0]["fuel"]-=2
        state["units"][1]["hp"]-=2
        state["units"][2]["ammo"]-=2
        state["units"][2]["fuel"]-=4
        state["units"][3]["hp"]-=3
        state["units"][3]["acted"]=true
        state["units"][4]["hp"]-=2
        state["units"][5]["hp"]-=2
        for budget in budgets:
            state["economy"]["credits"][side]=budget
            var before:Dictionary=state.duplicate(true)
            var forecast:Dictionary=Services.plan_services(state,side,policy)
            var next:Dictionary=Services.apply_end_turn(state,policy)
            assert(state==before)
            assert(forecast["cost"]<=budget)
            assert(next["economy"]["credits"][side]==budget-forecast["cost"])
            assert(next["economy"]["credits"][other]==before["economy"]["credits"][other])
            assert(next["camps"]==before["camps"])
            for index in range(before["units"].size()):
                var unit:Dictionary=before["units"][index]
                var expected:Dictionary=unit.duplicate(true)
                var service:Dictionary=forecast["quotes"].get(unit["id"],{})
                if not service.is_empty():
                    assert(unit["id"] in ["ground_supply","ground_medical"])
                    assert(forecast["occupants"].has(unit["id"]))
                    expected["hp"]+=int(service["hp"])
                    if expected.has("ammo"):
                        expected["ammo"]+=int(service["ammo"])
                    if expected.has("fuel"):
                        expected["fuel"]+=int(service["fuel"])
                    else:
                        assert(int(service["fuel"])==0)
                assert(next["units"][index]==expected)
            assert(forecast["quotes"].size()==forecast["occupants"].size())
            assert(Codec.decode(Codec.encode(next))==next)
            if side==0:
                by_budget[budget]=forecast.duplicate(true)
            else:
                assert(forecast==by_budget[budget],"Camp forecast must be identical for both factions")
            # Forecast is detached, even when caller edits a returned quote.
            if forecast["quotes"].has("ground_supply"):
                forecast["quotes"]["ground_supply"]["cost"]=9999
                assert(Services.plan_services(state,side,policy)==by_budget[budget])
    print("PASS camp services symmetric forecast: 36 budgets, air layers, hostile occupancy and exact spend")

# The HUD must use an actual payable forecast, whereas the AI may
# legitimately plan from a filtered view with a masked opposing treasury.
func _test_authoritative_forecast(map:Array,policy:Dictionary)->void:
    var rules:Dictionary={"construction":{
        "defensivo":{"cost":80,"hp":5},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":5},
        "medico":{"cost":60,"hp":5}},"medical":policy}
    for side in [0,1]:
        var state:Dictionary=Session.start([
            Roles.make_unit("patient",side,Vector2i(3,2),"line"),
            Roles.make_unit("enemy",1-side,Vector2i(8,6),"line")
        ],map,side,true,false,true,true)
        state=Session.configure_camps(state,rules)["state"]
        state["camps"]=[_camp("medico",Vector2i(3,2),side)]
        state["units"][0]["hp"]-=2
        state["economy"]["credits"][side]=40
        var before:Dictionary=state.duplicate(true)
        var plan:Dictionary=Services.authoritative_plan(state,side,policy)
        assert(plan["cost"]==40 and plan==Services.plan_services(state,side,policy))
        assert(Hints.camp_service_summary(state,"patient",side)=="Fin de turno: +2 PV · 40 cr.")
        assert(Hints.camp_service_summary(state,"patient",1-side).is_empty())
        var applied:Dictionary=Services.apply_end_turn(state,policy)
        assert(applied["economy"]["credits"][side]==0 and applied["units"][0]["hp"]==10)
        assert(state==before)
        var observed:Dictionary=Visibility.observed_state(state,side)
        assert(observed["economy"]["credits"][1-side]==-1)
        assert(Services.plan_services(observed,side,policy)==plan)
        assert(Services.authoritative_plan(observed,side,policy)["quotes"].is_empty())
        assert(Hints.camp_service_summary(observed,"patient",side).is_empty())
        var invalid_cases:Array=[state.duplicate(true),state.duplicate(true),
            state.duplicate(true),state.duplicate(true),state.duplicate(true)]
        invalid_cases[0]["economy"].erase("sites")
        invalid_cases[1]["economy"]["credits"][1-side]=-1
        invalid_cases[2]["economy"]["credits"][side]=100001
        invalid_cases[3]["economy"]["sites"].append(invalid_cases[3]["economy"]["sites"][0].duplicate(true))
        invalid_cases[4]["winner"]=side
        for invalid_state in invalid_cases:
            var snapshot:Dictionary=invalid_state.duplicate(true)
            assert(Services.authoritative_plan(invalid_state,side,policy)["quotes"].is_empty())
            assert(Hints.camp_service_summary(invalid_state,"patient",side).is_empty())
            assert(not Services.quote(invalid_state,invalid_state["camps"][0],invalid_state["units"][0],policy)["valid"])
            assert(Services.apply_end_turn(invalid_state,policy)==snapshot)
            assert(invalid_state==snapshot)
        var malformed:Dictionary=state.duplicate(true)
        malformed[Camps.RULES_FIELD]["medical"]=null
        assert(Hints.camp_service_summary(malformed,"patient",side).is_empty())
        var forged:Dictionary={"medical_hp":9,"medical_cost":1}
        assert(Services.authoritative_plan(state,side,forged)["quotes"].is_empty())
        assert(Services.authoritative_plan(state,1-side,policy)["quotes"].is_empty())
        assert(state==before)
    print("PASS camp service authority: payable HUD, masked AI view and malformed economies")

# Verify the complete Session transition, not only the isolated service
# operation: own bill precedes opposing income, aircraft upkeep is separate,
# and a restored mid-match save must produce the identical second turn.
func _test_full_turn_ledger(map:Array,policy:Dictionary)->void:
    var rules:Dictionary={"construction":{
        "defensivo":{"cost":80,"hp":5},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":5},
        "medico":{"cost":60,"hp":5}},"medical":policy}
    var state:Dictionary=Session.start([
        Roles.make_unit("blue_patient",0,Vector2i(3,2),"line"),
        Roles.make_unit("red_patient",1,Vector2i(6,2),"line"),
        Roles.make_unit("blue_air",0,Vector2i(3,2),"fighter"),
        Roles.make_unit("red_air",1,Vector2i(6,2),"fighter")
    ],map,0,true,false,true,true)
    state=Session.configure_camps(state,rules)["state"]
    state["camps"]=[_camp("medico",Vector2i(3,2),0),_camp("medico",Vector2i(6,2),1)]
    state["units"][0]["hp"]-=3
    state["units"][1]["hp"]-=3
    state["units"][2]["fuel"]=0
    state["units"][3]["fuel"]=1
    state["economy"]["credits"]=[40,0]
    assert(Codec.decode(Codec.encode(state))==state)
    var blue_income:int=Economy.income_for(state["economy"],0)
    var red_income:int=Economy.income_for(state["economy"],1)
    assert(blue_income>0 and red_income>=40)
    var original:Dictionary=state.duplicate(true)
    var blue_plan:Dictionary=Services.authoritative_plan(state,0,policy)
    assert(blue_plan["cost"]==40 and blue_plan["quotes"].has("blue_patient"))
    assert(Hints.camp_service_summary(state,"red_patient",1).is_empty())
    var blue_end:Dictionary=Session.end_turn(state)
    assert(blue_end["valid"] and state==original)
    var red:Dictionary=blue_end["state"]
    assert(red["faction"]==1 and red["winner"]==-1)
    assert(red["economy"]["credits"]==[0,red_income])
    assert(red["units"][0]["hp"]==9 and red["units"][1]["hp"]==7)
    assert(red["units"][2]["hp"]==state["units"][2]["hp"]-Logistics.STRANDING_DAMAGE)
    assert(red["units"][3]["fuel"]==1)
    assert(red["economy"]["turn"]==state["economy"]["turn"]+1)
    var restored:Dictionary=Codec.decode(Codec.encode(red))
    assert(restored==red)
    var red_plan:Dictionary=Services.authoritative_plan(restored,1,policy)
    assert(red_plan["cost"]==40 and red_plan["quotes"].has("red_patient"))
    assert(Hints.camp_service_summary(restored,"red_patient",1)=="Fin de turno: +2 PV · 40 cr.")
    var red_end:Dictionary=Session.end_turn(restored)
    assert(red_end["valid"] and red_end==Session.end_turn(red))
    var blue:Dictionary=red_end["state"]
    assert(blue["faction"]==0 and blue["winner"]==-1)
    assert(blue["economy"]["credits"]==[blue_income,red_income-40])
    assert(blue["units"][0]["hp"]==9 and blue["units"][1]["hp"]==9)
    assert(blue["units"][2]["hp"]==red["units"][2]["hp"])
    assert(blue["units"][3]["fuel"]==0 and blue["units"][3]["hp"]==red["units"][3]["hp"])
    assert(blue["economy"]["turn"]==state["economy"]["turn"]+2)
    assert(blue["camps"]==state["camps"])
    assert(Codec.decode(Codec.encode(blue))==blue)
    assert(state==original and restored==red)
    print("PASS camp full turn ledger: exact bills, opposing income, air upkeep and deterministic resume")

# Invalid IDs and overlapping ground occupants can make an ID-keyed
# forecast disagree with payment. Reject the whole bill before charging,
# while allowing legal air layers, dead units and masked enemy stocks.
func _test_service_roster_integrity(map:Array,policy:Dictionary)->void:
    var rules:Dictionary={"construction":{
        "defensivo":{"cost":80,"hp":5},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":5},
        "medico":{"cost":60,"hp":5}},"medical":policy}
    for side in [0,1]:
        var state:Dictionary=Session.start([
            Roles.make_unit("patient",side,Vector2i(3,2),"line"),
            Roles.make_unit("tank",side,Vector2i(6,2),"tank"),
            Roles.make_unit("air",side,Vector2i(3,2),"fighter"),
            Roles.make_unit("enemy",1-side,Vector2i(8,6),"line")
        ],map,side,true,false,true,true)
        state=Session.configure_camps(state,rules)["state"]
        state["camps"]=[_camp("medico",Vector2i(3,2),side),_camp("suministros",Vector2i(6,2),side)]
        state["units"][0]["hp"]-=2
        state["units"][1]["ammo"]-=1
        state["economy"]["credits"][side]=100
        var before:Dictionary=state.duplicate(true)
        var forecast:Dictionary=Services.authoritative_plan(state,side,policy)
        assert(forecast["quotes"].size()==2 and forecast["cost"]==60)
        var observed:Dictionary=Visibility.observed_state(state,side)
        assert(Services.plan_services(observed,side,policy)==forecast)
        var invalid_cases:Array=[]
        for reason in ["missing_id","empty_id","duplicate_id","duplicate_surface","invalid_hp",
            "invalid_faction","out_of_bounds","invalid_stock","not_unit","invalid_domain","excessive_hp","ragged_row"]:
            var bad:Dictionary=state.duplicate(true)
            match reason:
                "missing_id":
                    bad["units"][0].erase("id")
                "empty_id":
                    bad["units"][0]["id"]=""
                "duplicate_id":
                    bad["units"][1]["id"]="patient"
                "duplicate_surface":
                    bad["units"][1]["pos"]=Vector2i(3,2)
                "invalid_hp":
                    bad["units"][0]["hp"]="8"
                "invalid_faction":
                    bad["units"][0]["faction"]=str(side)
                "out_of_bounds":
                    bad["units"][3]["pos"]=Vector2i(-1,0)
                "invalid_stock":
                    bad["units"][0]["ammo"]=-1
                "not_unit":
                    bad["units"].append(null)
                "invalid_domain":
                    bad["units"][0]["domain"]="invalid"
                "excessive_hp":
                    bad["units"][3]["hp"]=10001
                "ragged_row":
                    bad["terrain"][6].resize(8)
            invalid_cases.append(bad)
        for bad in invalid_cases:
            var unchanged:Dictionary=bad.duplicate(true)
            assert(Codec.encode(bad).is_empty())
            assert(Services.plan_services(bad,side,policy)["quotes"].is_empty())
            assert(Services.authoritative_plan(bad,side,policy)["quotes"].is_empty())
            assert(Hints.camp_service_summary(bad,"patient",side).is_empty())
            assert(not Services.quote(bad,bad["camps"][0],bad["units"][0],policy)["valid"])
            assert(Services.apply_end_turn(bad,policy)==unchanged)
            assert(bad==unchanged)
        # A bad vision radius in any roster entry cannot generate a bill
        # or reach a subsequent exploration refresh.
        for value in [-1,0,9,"3",[],null,1.5]:
            var bad:Dictionary=state.duplicate(true)
            bad["units"][3]["vision"]=value
            var unchanged:Dictionary=bad.duplicate(true)
            assert(Codec.encode(bad).is_empty())
            assert(Services.plan_services(bad,side,policy)["quotes"].is_empty())
            assert(Services.authoritative_plan(bad,side,policy)["quotes"].is_empty())
            assert(Hints.camp_service_summary(bad,"patient",side).is_empty())
            assert(not Services.quote(bad,bad["camps"][0],bad["units"][0],policy)["valid"])
            assert(Services.apply_end_turn(bad,policy)==unchanged and bad==unchanged)
        var omitted:Dictionary=state.duplicate(true)
        omitted["units"][3].erase("vision")
        assert(Services.authoritative_plan(omitted,side,policy)==forecast)
        assert(Services.plan_services(omitted,side,policy)==forecast)
        # The actual map must reject living ground units on water, even
        # away from the camp. The masked planner intentionally does not
        # infer terrain passability from its observation.
        var impassable:Dictionary=state.duplicate(true)
        impassable["terrain"][6][8]="water"
        assert(Camps.valid(impassable) and Economy.valid(impassable["economy"],impassable["terrain"]))
        var unchanged:Dictionary=impassable.duplicate(true)
        assert(Codec.encode(impassable).is_empty())
        assert(Services.plan_services(impassable,side,policy)==forecast)
        assert(Services.authoritative_plan(impassable,side,policy)["quotes"].is_empty())
        assert(Hints.camp_service_summary(impassable,"patient",side).is_empty())
        assert(not Services.quote(impassable,impassable["camps"][0],impassable["units"][0],policy)["valid"])
        assert(Services.apply_end_turn(impassable,policy)==unchanged and impassable==unchanged)
        # Air over water is legal, and a defeated ground unit retained
        # on water does not block services or become a living occupant.
        var air_water:Dictionary=impassable.duplicate(true)
        air_water["units"][3]["pos"]=Vector2i(8,5)
        var dead_water:Dictionary=impassable["units"][3].duplicate(true)
        dead_water["id"]="dead-water"
        dead_water["hp"]=0
        air_water["units"].append(dead_water)
        air_water["units"][2]["pos"]=Vector2i(8,6)
        air_water=Visibility.update_exploration(air_water)
        assert(Services.authoritative_plan(air_water,side,policy)==forecast)
        assert(Codec.decode(Codec.encode(air_water))==air_water)
        assert(Services.apply_end_turn(air_water,policy)["economy"]["credits"][side]==40)
        # A dead unit on the same surface does not block a living occupant.
        var corpse:Dictionary=state.duplicate(true)
        var dead:Dictionary=Roles.make_unit("dead",side,Vector2i(3,2),"line")
        dead["hp"]=0
        Logistics.equip(dead)
        corpse["units"].append(dead)
        assert(Services.authoritative_plan(corpse,side,policy)==forecast)
        assert(Codec.decode(Codec.encode(corpse))==corpse)
        assert(state==before)
    print("PASS camp service terrain authority: both sides, living ground on water rejected, air/dead allowed and masked bill preserved")
    print("PASS camp service roster: 24 malformed cases, unique IDs, air layers and dead occupants")
    print("PASS camp service vision authority: 14 malformed radii, quotes and masked planner, legacy omission")

func _initialize() -> void:
    var map: Array=[]
    for y in range(8):
        var row: Array=[]
        row.resize(10)
        row.fill("plain")
        map.append(row)
    var units: Array=[
        Roles.make_unit("tank",0,Vector2i(3,2),"tank"),
        Roles.make_unit("guard",0,Vector2i(6,2),"line"),
        Roles.make_unit("near",0,Vector2i(3,3),"line"),
        Roles.make_unit("foe",1,Vector2i(7,5),"tank")
    ]
    var state: Dictionary=Session.start(units,map,0,false,false,true,true)
    assert(state.has("economy"))
    state["camps"]=[_camp("suministros",Vector2i(3,2)),_camp("medico",Vector2i(6,2))]
    assert(Camps.valid(state))
    state["units"][0]["ammo"]-=2
    state["units"][0]["fuel"]-=4
    state["units"][1]["hp"]-=3
    state["units"][2]["ammo"]-=2
    state["units"][2]["hp"]-=3
    state["units"][1]["acted"]=true
    var original: Dictionary=state.duplicate(true)
    var policy: Dictionary={"medical_hp":2,"medical_cost":40}
    assert(Services.valid_policy(policy))
    assert(not Services.valid_policy({"medical_hp":0,"medical_cost":0}))
    assert(not Services.quote(state,state["camps"][0],state["units"][2],policy)["valid"])
    assert(not Services.quote(state,state["camps"][1],state["units"][0],policy)["valid"])
    var result: Dictionary=Services.apply_end_turn(state,policy)
    assert(state==original)
    assert(result["units"][0]["ammo"]==Logistics.ammo_capacity("tank"))
    assert(result["units"][0]["fuel"]==Logistics.fuel_capacity("tank"))
    assert(result["units"][1]["hp"]==9)
    assert(result["units"][2]==original["units"][2])
    assert(result["economy"]["credits"][0]==original["economy"]["credits"][0]-80)
    assert(result["economy"]["credits"][1]==original["economy"]["credits"][1])
    assert(result["economy"]["sites"]==original["economy"]["sites"])
    assert(Codec.decode(Codec.encode(result))==result)
    var end: Dictionary=Session.end_turn(state,policy)
    assert(end["valid"] and end["state"]["units"][1]["hp"]==9)
    var legacy: Dictionary=Session.end_turn(state)
    assert(legacy["state"]["units"][1]["hp"]==7)
    assert(legacy["state"]["units"][0]["ammo"]==original["units"][0]["ammo"])
    var poor: Dictionary=state.duplicate(true)
    poor["economy"]["credits"][0]=20
    var limited: Dictionary=Services.apply_end_turn(poor,policy)
    assert(limited["economy"]["credits"][0]==0)
    assert(limited["units"][0]["ammo"]==poor["units"][0]["ammo"]+1)
    assert(limited["units"][0]["fuel"]==poor["units"][0]["fuel"]+2)
    assert(limited["units"][1]["hp"]==7)
    var enemy: Dictionary=state.duplicate(true)
    enemy["camps"][0]["owner"]=1
    assert(not Services.quote(enemy,enemy["camps"][0],enemy["units"][0],policy)["valid"])
    var vehicle: Dictionary=state.duplicate(true)
    vehicle["units"][0]["pos"]=Vector2i(6,2)
    vehicle["units"][1]["pos"]=Vector2i(3,2)
    vehicle["units"][0]["hp"]-=3
    assert(not Services.quote(vehicle,vehicle["camps"][1],vehicle["units"][0],policy)["valid"])
    var invalid: Dictionary=Services.apply_end_turn(state,{})
    assert(invalid==original)
    _test_symmetric_forecast(map,policy)
    _test_authoritative_forecast(map,policy)
    _test_full_turn_ledger(map,policy)
    _test_service_roster_integrity(map,policy)
    _test_service_platform_authority(map,policy)
    _test_service_field_contract(map,policy)
    _test_observed_service_authority(map,policy)
    _test_indexed_service_parity(map,policy)
    _check_adaptive_service_selection(policy)
    _benchmark_service_index(policy)
    print("PASS camp services: exact occupancy, paid supply, infantry medicine, budget, save and explicit turn policy")
    quit(0)


# A masked projection may reserve an own service bill, never count one
# camp twice or infer an opposing treasury. Preserve the full-state bill.
func _test_observed_service_authority(map:Array,policy:Dictionary)->void:
    var rules:Dictionary={"construction":{
        "defensivo":{"cost":80,"hp":5},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":5},
        "medico":{"cost":60,"hp":5}},"medical":policy}
    for side in [0,1]:
        var cell:=Vector2i(3,2)
        var state:Dictionary=Session.start([
            Roles.make_unit("patient",side,cell,"line"),
            Roles.make_unit("enemy",1-side,Vector2i(8,6),"line")
        ],map,side,true,false,true,true)
        var configured:Dictionary=Session.configure_camps(state,rules)
        assert(configured["valid"])
        state=configured["state"]
        state["camps"]=[_camp("medico",cell,side)]
        state["units"][0]["hp"]-=2
        state["economy"]["credits"][side]=100
        var expected:Dictionary=Services.authoritative_plan(state,side,policy)
        assert(expected["cost"]==40 and expected["quotes"].size()==1)
        var observed:Dictionary=Visibility.observed_state(state,side)
        assert(observed["economy"]["credits"][1-side]==-1)
        assert(Services.plan_services(observed,side,policy)==expected)
        var original:Dictionary=observed.duplicate(true)
        var cases:Array=[]
        for spec in [["owner",str(side)],["kind",7],["hp","5"],["hp",0],
            ["hp",6],["max_hp",6],["vision",1],["pos",Vector2i(-1,0)],
            ["pos","invalid"]]:
            var bad:Dictionary=observed.duplicate(true)
            bad["camps"][0][spec[0]]=spec[1]
            cases.append(bad)
        var duplicate:Dictionary=observed.duplicate(true)
        duplicate["camps"].append(duplicate["camps"][0].duplicate(true))
        cases.append(duplicate)
        var missing:Dictionary=observed.duplicate(true)
        missing["camps"][0].erase("max_hp")
        cases.append(missing)
        var wrong_winner:Dictionary=observed.duplicate(true)
        wrong_winner["winner"]=[]
        cases.append(wrong_winner)
        var wrong_credit:Dictionary=observed.duplicate(true)
        wrong_credit["economy"]["credits"][side]=100001
        cases.append(wrong_credit)
        var wrong_mode:Dictionary=observed.duplicate(true)
        wrong_mode["economy"]["modern"]="true"
        cases.append(wrong_mode)
        for bad in cases:
            var before:Dictionary=bad.duplicate(true)
            assert(Services.plan_services(bad,side,policy)=={"cost":0,"occupants":{},"quotes":{}})
            assert(bad==before)
        # Enemy treasury is not consulted. Terrain masked as water is
        # allowed by this projection-only contract, not by authority.
        var masked:Dictionary=observed.duplicate(true)
        masked["terrain"][cell.y][cell.x]="water"
        masked["economy"]["credits"][1-side]=-999
        assert(Services.plan_services(masked,side,policy)==expected)
        assert(Services.authoritative_plan(masked,side,policy)["quotes"].is_empty())
        assert(observed==original)
    print("PASS camp observed service authority: 28 invalid projections, exact private bill and no mutation")

# A valid domain label alone does not make a platform a ground unit.
# Reflect the full-state, forecast, HUD and atomic turn contracts.
func _test_service_platform_authority(map:Array,policy:Dictionary)->void:
    var rules:Dictionary={"construction":{
        "defensivo":{"cost":80,"hp":5},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":5},
        "medico":{"cost":60,"hp":5}},"medical":policy}
    for side in [0,1]:
        var state:Dictionary=Session.start([
            Roles.make_unit("patient",side,Vector2i(3,2),"line"),
            Roles.make_unit("tank",side,Vector2i(6,2),"tank"),
            Roles.make_unit("air",side,Vector2i(5,2),"fighter"),
            Roles.make_unit("enemy",1-side,Vector2i(8,6),"line")
        ],map,side,true,false,true,true)
        var configured:Dictionary=Session.configure_camps(state,rules)
        assert(configured["valid"])
        state=configured["state"]
        state["camps"]=[_camp("medico",Vector2i(3,2),side),_camp("suministros",Vector2i(6,2),side)]
        state["units"][0]["hp"]-=2
        state["units"][1]["ammo"]-=1
        state["units"][2]["ammo"]-=1
        state["economy"]["credits"][side]=100
        var forecast:Dictionary=Services.authoritative_plan(state,side,policy)
        assert(forecast["cost"]==60 and forecast["quotes"].size()==2)
        assert(Services.plan_services(Visibility.observed_state(state,side),side,policy)==forecast)
        assert(Codec.decode(Codec.encode(state))==state)
        for reason in ["unknown_role","non_string_role","legacy_bad_targets","air_as_ground",
            "air_missing_domain","air_bad_targets","air_missing_targets","duplicate_targets"]:
            var bad:Dictionary=state.duplicate(true)
            var air:Dictionary=bad["units"][2]
            var other:Dictionary=bad["units"][3]
            match reason:
                "unknown_role","non_string_role":
                    other.erase("ammo")
                    other.erase("fuel")
                    if reason=="unknown_role":
                        other["role"]="unknown"
                    else:
                        other["role"]=7
                "legacy_bad_targets":
                    bad["units"][0]["target_domains"]=[42]
                "air_as_ground":
                    bad["units"][1]["pos"]=Vector2i(6,3)
                    air["pos"]=Vector2i(6,2)
                    air["domain"]="ground"
                    assert(not Services.quote_unit("suministros",air,true,100,policy)["valid"])
                "air_missing_domain":
                    air.erase("domain")
                    assert(not Services.quote_unit("suministros",air,true,100,policy)["valid"])
                "air_bad_targets":
                    air["target_domains"]=["ground"]
                "air_missing_targets":
                    air.erase("target_domains")
                "duplicate_targets":
                    bad["units"][1]["target_domains"]=["ground","ground"]
                    assert(not Services.quote_unit("suministros",bad["units"][1],true,100,policy)["valid"])
            var before:Dictionary=bad.duplicate(true)
            assert(Codec.encode(bad).is_empty())
            assert(Services.plan_services(bad,side,policy)["quotes"].is_empty())
            assert(Services.authoritative_plan(bad,side,policy)["quotes"].is_empty())
            assert(Hints.camp_service_summary(bad,"patient",side).is_empty())
            assert(not Services.quote(bad,bad["camps"][0],bad["units"][0],policy)["valid"])
            assert(Services.apply_end_turn(bad,policy)==before)
            var ended:Dictionary=Session.end_turn(bad)
            assert(not ended["valid"] and ended["state"]==before and bad==before)
        # A role-less old unit may lack modern stock and targeting fields.
        var legacy:Dictionary=state.duplicate(true)
        legacy["units"][3].erase("role")
        legacy["units"][3].erase("ammo")
        legacy["units"][3].erase("fuel")
        assert(Services.authoritative_plan(legacy,side,policy)==forecast)
        assert(Services.plan_services(legacy,side,policy)==forecast)
    print("PASS camp service platform authority: 16 malformed roles/domains/targets, atomic turn and legacy compatibility")

# Reject invalid public combat/turn fields before upkeep even after the
# last camp is destroyed. The AI still receives the same masked bill.
func _test_service_field_contract(map:Array,policy:Dictionary)->void:
    var rules:Dictionary={"construction":{
        "defensivo":{"cost":80,"hp":5},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":5},
        "medico":{"cost":60,"hp":5}},"medical":policy}
    for side in [0,1]:
        var state:Dictionary=Session.start([
            Roles.make_unit("patient",side,Vector2i(3,2),"line"),
            Roles.make_unit("plane",side,Vector2i(5,2),"fighter"),
            Roles.make_unit("enemy",1-side,Vector2i(4,2),"line")
        ],map,side,true,false,true,true)
        state=Session.configure_camps(state,rules)["state"]
        state["camps"]=[_camp("medico",Vector2i(3,2),side)]
        state["units"][0]["hp"]-=2
        state["economy"]["credits"][side]=100
        var expected:Dictionary=Services.authoritative_plan(state,side,policy)
        assert(expected["cost"]==40)
        var observed:Dictionary=Observation.for_faction(state,side)
        assert(observed["units"].size()==3 and not observed["units"][2].has("ammo"))
        assert(Services.plan_services(observed,side,policy)==expected)
        for unit in observed["units"]:
            assert(Roster.valid_fields(unit))
        var specs:Array=[["acted",0],["moved",1],["reacted","false"],
            ["attack_range",9],["attack_min_range",0],["move_points",-1],
            ["attack",10001],["defense","1"],["cover",null]]
        for empty_camps in [false,true]:
            for spec in specs:
                var bad:Dictionary=state.duplicate(true)
                if empty_camps:
                    bad["camps"].clear()
                bad["units"][1][spec[0]]=spec[1]
                var before:Dictionary=bad.duplicate(true)
                assert(not Roster.valid_fields(bad["units"][1]))
                assert(Codec.encode(bad).is_empty())
                assert(not Services.valid_turn_authority(bad,policy))
                assert(Services.authoritative_plan(bad,side,policy)["quotes"].is_empty())
                assert(Services.plan_services(bad,side,policy)["quotes"].is_empty())
                var ended:Dictionary=Session.end_turn(bad)
                assert(not ended["valid"] and ended["state"]==before and bad==before)
                ended["state"]["units"][0]["hp"]=0
                assert(bad==before)
        var legacy:Dictionary=state.duplicate(true)
        for key in ["role","ammo","fuel","vision","attack_range","attack_min_range","moved","reacted"]:
            legacy["units"][2].erase(key)
        assert(Roster.valid_fields(legacy["units"][2]))
        assert(Codec.decode(Codec.encode(legacy))==legacy)
        assert(Services.authoritative_plan(legacy,side,policy)==expected)
        assert(Session.end_turn(legacy)["valid"])
    print("PASS camp shared unit fields: 36 malformed turn phases, empty camps, masked stock and legacy parity")

# Frozen reference of the former nested scan: every friendly camp checks
# all units in roster order, and the bill follows the original camp order.
func _scan_reference(state:Dictionary,side:int,policy:Dictionary) -> Dictionary:
    var result:Dictionary={"cost":0,"occupants":{},"quotes":{}}
    var economy:Dictionary=state["economy"]
    var credits:Variant=economy.get("credits",[])
    if not credits is Array or credits.size()!=2 or not credits[side] is int or credits[side]<0 or credits[side]>Economy.MAX_CREDITS or not economy.get("modern",false) is bool:
        return result
    var remaining:int=int(credits[side])
    for camp in state.get("camps",[]):
        if not camp is Dictionary or int(camp.get("owner",-1))!=side or int(camp.get("hp",0))<=0:
            continue
        for unit in state["units"]:
            if not unit is Dictionary or int(unit.get("faction",-1))!=side or unit.get("pos")!=camp.get("pos"):
                continue
            var service:Dictionary=Services.quote_unit(str(camp["kind"]),unit,bool(economy.get("modern",false)),remaining,policy)
            if not service.get("valid",false):
                continue
            var cost:int=int(service["cost"])
            var uid:String=str(unit["id"])
            remaining-=cost
            result["cost"]+=cost
            result["occupants"][uid]=true
            service["kind"]=str(camp["kind"])
            result["quotes"][uid]=service
            break
    return result

func _scan_reference_apply(state:Dictionary,side:int,policy:Dictionary)->Dictionary:
    var next:Dictionary=state.duplicate(true)
    for camp in next["camps"]:
        if camp["owner"]!=side:
            continue
        for unit in next["units"]:
            if unit["faction"]!=side or unit["pos"]!=camp["pos"]:
                continue
            var service:Dictionary=Services.quote_unit(camp["kind"],unit,bool(next["economy"].get("modern",false)),next["economy"]["credits"][side],policy)
            if not service.get("valid",false):
                continue
            next["economy"]["credits"][side]-=service["cost"]
            unit["hp"]+=service["hp"]
            if unit.has("ammo"):
                unit["ammo"]+=service["ammo"]
            if unit.has("fuel"):
                unit["fuel"]+=service["fuel"]
            break
    return next

func _test_indexed_service_parity(map:Array,policy:Dictionary)->void:
    var rules:Dictionary={"construction":{
        "defensivo":{"cost":80,"hp":5},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":5},
        "medico":{"cost":60,"hp":5}},"medical":policy}
    var checks:=0
    for side in [0,1]:
        for fog in [false,true]:
            for modern in [false,true]:
                var a:=Vector2i(3,2) if side==0 else Vector2i(6,2)
                var b:=Vector2i(6,2) if side==0 else Vector2i(3,2)
                var c:=Vector2i(4,5) if side==0 else Vector2i(5,5)
                var d:=Vector2i(5,5) if side==0 else Vector2i(4,5)
                var state:Dictionary=Session.start([
                    Roles.make_unit("air",side,a,"fighter"),
                    Roles.make_unit("dead",side,a,"line"),
                    Roles.make_unit("supply",side,a,"tank"),
                    Roles.make_unit("patient",side,b,"line"),
                    Roles.make_unit("hostile",1-side,c,"line"),
                    Roles.make_unit("opponent",1-side,d,"line")
                ],map,side,fog,false,true,modern)
                var configured:Dictionary=Session.configure_camps(state,rules)
                assert(configured["valid"])
                state=configured["state"]
                state["units"][1]["hp"]=0
                state["units"][3]["hp"]-=3
                state["units"][4]["hp"]-=2
                state["units"][5]["hp"]-=2
                if modern:
                    state["units"][0]["ammo"]-=1
                    state["units"][2]["ammo"]-=2
                    state["units"][2]["fuel"]-=4
                state["camps"]=[_camp("suministros",a,side),_camp("medico",b,side),
                    _camp("medico",c,side),_camp("medico",d,1-side)]
                assert(Camps.valid(state))
                for reverse_units in [false,true]:
                    for reverse_camps in [false,true]:
                        for budget in [0,19,20,39,40,100]:
                            var trial:Dictionary=state.duplicate(true)
                            if reverse_units:
                                trial["units"].reverse()
                            if reverse_camps:
                                trial["camps"].reverse()
                            trial["economy"]["credits"][side]=budget
                            trial=Visibility.update_exploration(trial)
                            var frozen:Dictionary=trial.duplicate(true)
                            assert(Roster.valid_army_on_board(trial["units"],trial["terrain"]))
                            var expected:Dictionary=_scan_reference(trial,side,policy)
                            var actual:Dictionary=Services.authoritative_plan(trial,side,policy)
                            assert(actual==expected and actual["quotes"].keys()==expected["quotes"].keys())
                            assert(actual["occupants"].keys()==expected["occupants"].keys())
                            var observed:Dictionary=Observation.for_faction(trial,side)
                            var observed_before:Dictionary=observed.duplicate(true)
                            assert(Services.plan_services(observed,side,policy)==_scan_reference(observed,side,policy))
                            var applied:Dictionary=Services.apply_end_turn(trial,policy)
                            assert(applied==_scan_reference_apply(trial,side,policy))
                            assert(Codec.decode(Codec.encode(applied))==applied)
                            assert(trial==frozen and observed==observed_before)
                            assert(not actual["quotes"].has("air") and not actual["quotes"].has("dead"))
                            assert(not actual["quotes"].has("hostile") and not actual["quotes"].has("opponent"))
                            checks+=1
    assert(checks==192)
    print("PASS camp indexed service parity: 192 exact forecasts and applications, layered occupants, sequential billing and save parity")

# Measure the exact collection kernel on the same validated state. The
# reference and indexed arms exclude shared authority validation and
# return identical detached bills. Timings are evidence, never thresholds.
func _service_benchmark_state(size:Vector2i,count:int,side:int,pattern:int)->Dictionary:
    var terrain:Array=[]
    for y in range(size.y):
        var row:Array=[]
        row.resize(size.x)
        row.fill("plain")
        terrain.append(row)
    var economy:Dictionary=Economy.create(terrain,true)
    var reserved:Dictionary={}
    for site in economy["sites"]:
        reserved[site["pos"]]=true
    var cells:Array[Vector2i]=[]
    for y in range(1,size.y-1):
        for x in range(1,size.x-1):
            var cell:=Vector2i(x,y)
            if not reserved.has(cell):
                cells.append(cell)
            if cells.size()==3:
                break
        if cells.size()==3:
            break
    assert(cells.size()==3)
    var services:Array=[]
    if pattern!=2:
        services.append(Roles.make_unit("service-a",side,cells[0],"tank"))
        services.append(Roles.make_unit("service-b",side,cells[1],"line"))
        services.append(Roles.make_unit("service-c",side,cells[2],"tank"))
    var fillers:Array=[]
    for y in range(size.y):
        for x in range(size.x):
            var cell:=Vector2i(x,y)
            if cell in cells:
                continue
            var index:int=fillers.size()
            fillers.append(Roles.make_unit("filler-%d" % index,index%2,cell,"line"))
            if fillers.size()==count-services.size():
                break
        if fillers.size()==count-services.size():
            break
    assert(fillers.size()+services.size()==count)
    var army:Array=services+fillers if pattern==0 else fillers+services
    var state:Dictionary=Session.start(army,terrain,side,false,false,true,true)
    state["camps"]=[_camp("suministros",cells[0],side),_camp("medico",cells[1],side),
        _camp("suministros",cells[2],side)]
    state["economy"]["credits"][side]=100
    for unit in state["units"]:
        if unit["id"] in ["service-a","service-c"]:
            unit["ammo"]-=2
            unit["fuel"]-=3
        elif unit["id"]=="service-b":
            unit["hp"]-=2
    assert(Camps.valid(state) and Roster.valid_army_on_board(state["units"],terrain))
    return state

func _measure_service_arm(state:Dictionary,side:int,policy:Dictionary,indexed:bool,expected:Dictionary)->int:
    var start:int=Time.get_ticks_usec()
    var actual:Dictionary=Services._collect_plan(state,side,policy) if indexed else _scan_reference(state,side,policy)
    var elapsed:int=Time.get_ticks_usec()-start
    assert(actual==expected)
    return elapsed

func _benchmark_service_index(policy:Dictionary)->void:
    var total:=0
    for spec in [[Vector2i(10,8),48],[Vector2i(24,18),128],[Vector2i(40,30),256]]:
        var size:Vector2i=spec[0]
        var count:int=spec[1]
        var reference_samples:Array[float]=[]
        var indexed_samples:Array[float]=[]
        for side in [0,1]:
            for pattern in range(3):
                var state:Dictionary=_service_benchmark_state(size,count,side,pattern)
                var before:Dictionary=state.duplicate(true)
                var expected:Dictionary=_scan_reference(state,side,policy)
                assert(Services.authoritative_plan(state,side,policy)==expected)
                for sample in range(12):
                    var order:Array=[false,true,true,false] if sample%2==0 else [true,false,false,true]
                    var reference_total:=0
                    var indexed_total:=0
                    for indexed in order:
                        var elapsed:int=_measure_service_arm(state,side,policy,indexed,expected)
                        if indexed:
                            indexed_total+=elapsed
                        else:
                            reference_total+=elapsed
                    reference_samples.append(float(reference_total)/2.0)
                    indexed_samples.append(float(indexed_total)/2.0)
                    total+=1
                assert(state==before)
        reference_samples.sort()
        indexed_samples.sort()
        assert(reference_samples.size()==72 and indexed_samples.size()==72)
        print("CAMP_SERVICE_AB "+JSON.stringify({
            "map":"%dx%d" % [size.x,size.y],"units":count,"samples":72,"order":"ABBA/BAAB","reference":"pre-1295-full-collection",
            "reference_median_us":(reference_samples[35]+reference_samples[36])/2.0,
            "adaptive_median_us":(indexed_samples[35]+indexed_samples[36])/2.0,
            "reference_p95_us":reference_samples[68],"adaptive_p95_us":indexed_samples[68]}))
    assert(total==216)
    print("PASS camp service index benchmark: 216 paired samples, three maps, exact bills and detached state")

# Explicitly exercise both selection strategies near the crossover and
# for sparse/empty service layouts. Reference billing remains independent.
func _check_adaptive_service_selection(policy:Dictionary)->void:
    var checked:=0
    for spec in [[Vector2i(10,8),47],[Vector2i(10,8),48],[Vector2i(10,8),49],
        [Vector2i(24,18),64],[Vector2i(24,18),128],[Vector2i(40,30),256]]:
        var size:Vector2i=spec[0]
        var count:int=spec[1]
        for side in [0,1]:
            for pattern in range(3):
                var original:Dictionary=_service_benchmark_state(size,count,side,pattern)
                for camps_count in range(4):
                    var state:Dictionary=original.duplicate(true)
                    state["camps"].resize(camps_count)
                    var before:Dictionary=state.duplicate(true)
                    var wanted:Dictionary={}
                    for camp in state["camps"]:
                        wanted[camp["pos"]]=true
                    var scanned:Dictionary={}
                    for cell in wanted:
                        for unit in state["units"]:
                            if unit["pos"]==cell and unit["faction"]==side and unit["hp"]>0 and unit.get("domain","ground")=="ground":
                                scanned[cell]=unit
                                break
                    var indexed:Dictionary=Services._index_service_occupants(state["units"],wanted,side)
                    assert(scanned==indexed and Services._service_occupants(state,side)==scanned)
                    assert(Services.authoritative_plan(state,side,policy)==_scan_reference(state,side,policy))
                    var applied:Dictionary=Services.apply_end_turn(state,policy)
                    assert(applied==_scan_reference_apply(state,side,policy))
                    assert(Codec.decode(Codec.encode(applied))==applied and state==before)
                    checked+=1
    assert(checked==144)
    print("PASS camp adaptive service selection: 144 exact strategies and bills, sparse layouts and crossover boundaries")
