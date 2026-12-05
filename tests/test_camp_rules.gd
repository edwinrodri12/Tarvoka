extends SceneTree
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Camps=preload("res://scripts/core/CampTactics.gd")
const Codec=preload("res://scripts/core/SaveCodec.gd")
const Services=preload("res://scripts/core/CampServices.gd")
const Hints=preload("res://scripts/core/TacticalHints.gd")
const Relays=preload("res://scripts/core/RelayControl.gd")

# Compare the negative HUD path against the full authoritative quote on
# a large legal map. Timing is evidence, never a flaky speed assertion.
func _test_service_summary_fast_path(rules:Dictionary)->void:
    var map:Array=[]
    for y in range(30):
        var row:Array=[]
        row.resize(40)
        row.fill("plain")
        map.append(row)
    for side in [0,1]:
        var state:Dictionary=Session.start([
            Roles.make_unit("off",side,Vector2i(14,12),"line"),
            Roles.make_unit("patient",side,Vector2i(15,12),"line"),
            Roles.make_unit("air",side,Vector2i(15,12),"fighter"),
            Roles.make_unit("enemy",1-side,Vector2i(32,25),"line")
        ],map,side,false,false,true,true)
        state=Session.configure_camps(state,rules)["state"]
        state["units"][0]["hp"]-=2
        state["units"][1]["hp"]-=2
        state["economy"]["credits"][side]=100
        assert(Hints.camp_service_summary(state,"patient",side).is_empty())
        state["camps"]=[{"kind":"medico","owner":side,"pos":Vector2i(15,12),"hp":5,"max_hp":5,"vision":0}]
        assert(Camps.valid(state) and Codec.decode(Codec.encode(state))==state)
        var before:Dictionary=state.duplicate(true)
        var plan:Dictionary=Services.authoritative_plan(state,side,rules["medical"])
        assert(plan["quotes"].size()==1 and plan["quotes"].has("patient"))
        assert(Hints.camp_service_summary(state,"patient",side)=="Fin de turno: +2 PV · 40 cr.")
        for id in ["off","air","enemy","missing",""]:
            assert(not plan["quotes"].has(id))
            assert(Hints.camp_service_summary(state,id,side).is_empty())
        assert(Hints.camp_service_summary(state,"patient",1-side).is_empty())
        var dead:Dictionary=state.duplicate(true)
        dead["units"][1]["hp"]=0
        assert(Hints.camp_service_summary(dead,"patient",side).is_empty())
        var enemy_camp:Dictionary=state.duplicate(true)
        enemy_camp["camps"][0]["owner"]=1-side
        assert(Hints.camp_service_summary(enemy_camp,"patient",side).is_empty())
        var invalid:Dictionary=state.duplicate(true)
        invalid["economy"]["credits"][side]=-1
        assert(Hints.camp_service_summary(invalid,"patient",side).is_empty())
        # The fast negative path must be type-safe even before authority
        # validation. These malformed values used to raise script errors.
        var malformed_fields:Array=[
            ["state","faction",str(side)],
            ["camp","owner",str(side)],
            ["camp","kind",7],
            ["camp","pos","bad"],
            ["unit","id",7],
            ["unit","faction",str(side)],
            ["unit","hp","7"],
            ["unit","pos","bad"]]
        for spec in malformed_fields:
            var malformed:Dictionary=state.duplicate(true)
            match spec[0]:
                "state": malformed[spec[1]]=spec[2]
                "camp": malformed["camps"][0][spec[1]]=spec[2]
                "unit": malformed["units"][1][spec[1]]=spec[2]
            var original:Dictionary=malformed.duplicate(true)
            assert(Hints.camp_service_summary(malformed,"patient",side).is_empty())
            assert(malformed==original)
        if side==0:
            var baseline_samples:Array[int]=[]
            var filtered_samples:Array[int]=[]
            for sample in range(3):
                var began:int=Time.get_ticks_usec()
                for repeat in range(200):
                    assert(not Services.authoritative_plan(state,side,rules["medical"])["quotes"].has("off"))
                baseline_samples.append(Time.get_ticks_usec()-began)
                began=Time.get_ticks_usec()
                for repeat in range(200):
                    assert(Hints.camp_service_summary(state,"off",side).is_empty())
                filtered_samples.append(Time.get_ticks_usec()-began)
            baseline_samples.sort()
            filtered_samples.sort()
            print("CAMP_HUD_PREFLIGHT map=40x30 calls=200 full_us=%d filtered_us=%d" % [baseline_samples[1],filtered_samples[1]])
        assert(state==before)
    print("PASS camp HUD prefilter: both factions, exact quote, negative paths and immutable large map")

# Construction, HUD and real session must agree even when malformed unit
# data would otherwise spend credits before the subsequent fog refresh.
func _test_construction_roster(map:Array,rules:Dictionary)->void:
    for side in [0,1]:
        var cell:=Vector2i(3 if side==0 else 6,2)
        var state:Dictionary=Session.start([
            Roles.make_unit("eng",side,cell,"engineer"),
            Roles.make_unit("ally",side,cell+Vector2i(0,1),"line"),
            Roles.make_unit("foe",1-side,Vector2i(8 if side==0 else 1,6),"tank"),
            Roles.make_unit("air",side,cell,"fighter")
        ],map,side,true,false,true,true)
        state=Session.configure_camps(state,rules)["state"]
        state["economy"]["credits"][side]=80
        var dead:Dictionary=Roles.make_unit("dead",side,cell,"line")
        dead["hp"]=0
        state["units"].append(dead)
        var before:Dictionary=state.duplicate(true)
        assert(Camps.deployment_quote(state,"eng","defensivo")["valid"])
        assert(Hints.camp_intent(state,"eng",cell)["kind"]=="deploy_camp")
        for reason in ["id_missing","id_int","id_duplicate","other_duplicate","hp_string",
            "hp_excessive","faction_array","acted_string","role_array","stock",
            "other_invalid_vision","other_invalid_domain","other_invalid_position",
            "surface_overlap","other_not_unit","winner_array","side_string",
            "id_empty","faction_range","faction_string","acted_int","vision_zero","other_string"]:
            var bad:Dictionary=state.duplicate(true)
            match reason:
                "id_missing":
                    bad["units"][0].erase("id")
                "id_int":
                    bad["units"][0]["id"]=7
                "id_duplicate":
                    bad["units"][1]["id"]="eng"
                "other_duplicate":
                    bad["units"][2]["id"]="ally"
                "hp_string":
                    bad["units"][0]["hp"]="10"
                "hp_excessive":
                    bad["units"][0]["hp"]=10001
                "faction_array":
                    bad["units"][0]["faction"]=[side]
                "acted_string":
                    bad["units"][0]["acted"]="false"
                "role_array":
                    bad["units"][0]["role"]=["engineer"]
                "stock":
                    bad["units"][0]["ammo"]=-1
                "other_invalid_vision":
                    bad["units"][1]["vision"]="3"
                "other_invalid_domain":
                    bad["units"][2]["domain"]="invalid"
                "other_invalid_position":
                    bad["units"][1]["pos"]=Vector2i(-1,0)
                "surface_overlap":
                    bad["units"][1]["pos"]=cell
                "other_not_unit":
                    bad["units"].append(null)
                "winner_array":
                    bad["winner"]=[-1]
                "side_string":
                    bad["faction"]=str(side)
                "id_empty":
                    bad["units"][1]["id"]=""
                "faction_range":
                    bad["units"][2]["faction"]=2
                "faction_string":
                    bad["units"][0]["faction"]=str(side)
                "acted_int":
                    bad["units"][0]["acted"]=0
                "vision_zero":
                    bad["units"][1]["vision"]=0
                "other_string":
                    bad["units"].append("invalid")
            var unchanged:Dictionary=bad.duplicate(true)
            assert(not Camps.deployment_quote(bad,"eng","defensivo")["valid"])
            assert(Hints.camp_intent(bad,"eng",cell).is_empty())
            var refused:Dictionary=Session.deploy_camp(bad,"eng","defensivo")
            assert(not refused["valid"] and refused["state"]==unchanged)
            refused["state"]["economy"]["credits"][side]=0
            assert(bad==unchanged)
        var built:Dictionary=Session.deploy_camp(state,"eng","defensivo")
        assert(built["valid"] and built["state"]["economy"]["credits"][side]==0)
        assert(built["state"]["units"][0]["acted"] and built["state"]["units"][3]==state["units"][3])
        assert(built["state"]["camps"][0]["owner"]==side and built["state"]["camps"][0]["pos"]==cell)
        assert(Codec.decode(Codec.encode(built["state"]))==built["state"])
        assert(state==before)
        # Preserve the other front's legacy aircraft case, which has no
        # optional stock fields. The quote and paid state must agree.
        var legacy:Dictionary=state.duplicate(true)
        legacy["units"][3]=Roles.make_unit("air",side,cell,"fighter")
        assert(not legacy["units"][3].has("fuel"))
        assert(Camps.deployment_quote(legacy,"eng","defensivo")["valid"])
        var legacy_built:Dictionary=Session.deploy_camp(legacy,"eng","defensivo")
        assert(legacy_built["valid"] and legacy_built["state"]["units"][3]==legacy["units"][3])
        assert(legacy_built["state"]["economy"]["credits"][side]==0)
        assert(Codec.decode(Codec.encode(legacy_built["state"]))==legacy_built["state"])
    print("PASS camp construction roster: 46 malformed cases, exact spend, legacy air layer and fog refresh")
    _test_construction_platform_authority(map,rules)

func _initialize() -> void:
    var map: Array=[]
    for y in range(8):
        var row: Array=[]
        row.resize(10)
        row.fill("plain")
        map.append(row)
    var state: Dictionary=Session.start([
        Roles.make_unit("eng",0,Vector2i(3,2),"engineer"),
        Roles.make_unit("guard",0,Vector2i(4,2),"line"),
        Roles.make_unit("foe",1,Vector2i(8,6),"tank")
    ],map,0,true,false,true,true,false,"rain",true)
    var original: Dictionary=state.duplicate(true)
    # Fixture only; no commercial construction/service values selected.
    var rules: Dictionary={"construction":{
        "defensivo":{"cost":80,"hp":7},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":6},
        "medico":{"cost":60,"hp":5}},
        "medical":{"medical_hp":2,"medical_cost":40}}
    assert(Camps.valid_rules(rules))
    _test_construction_roster(map,rules)
    assert(not Session.configure_camps(state,{})["valid"])
    var configured: Dictionary=Session.configure_camps(state,rules)
    assert(configured["valid"] and state==original)
    var next: Dictionary=configured["state"]
    assert(Codec.decode(Codec.encode(next))==next)
    var changed: Dictionary=rules.duplicate(true)
    changed["construction"]["defensivo"]["cost"]=1
    assert(not Session.configure_camps(next,changed)["valid"])
    assert(not Session.deploy_camp(next,"eng","defensivo",changed["construction"]["defensivo"])["valid"])
    # Read-only construction quote must agree with the real deployment and
    # never hand the HUD a mutable reference into the battle.
    var before_quote: Dictionary=next.duplicate(true)
    var quote: Dictionary=Camps.deployment_quote(next,"eng","defensivo")
    assert(quote["valid"] and quote["cost"]==80 and quote["hp"]==7)
    assert(quote["camp_pos"]==Vector2i(3,2) and quote["owner"]==0 and quote["vision"]==0)
    assert(not quote.has("state"))
    assert(Hints.camp_intent(next,"eng",Vector2i(3,2))["details"]["cost"]==80)
    quote["cost"]=1
    quote["hp"]=999
    assert(next==before_quote)
    var cases: Array=[next.duplicate(true),next.duplicate(true),next.duplicate(true),
        next.duplicate(true),next.duplicate(true),next.duplicate(true)]
    cases[0]["economy"]["credits"][0]=79
    cases[1]["units"][0]["acted"]=true
    cases[2]["faction"]=1
    cases[3]["camps"]=[{"kind":"defensivo","owner":0,"pos":Vector2i(3,2),"hp":7,"max_hp":7,"vision":0}]
    cases[4]["units"].append(cases[4]["units"][0].duplicate(true))
    cases[5]["winner"]=1
    for candidate in cases:
        var snapshot: Dictionary=candidate.duplicate(true)
        var rejected_quote: Dictionary=Camps.deployment_quote(candidate,"eng","defensivo")
        var rejected_action: Dictionary=Camps.deploy(candidate,"eng","defensivo")
        assert(not rejected_quote["valid"] and not rejected_quote.has("state"))
        assert(not rejected_action["valid"] and rejected_action["state"]==snapshot)
        assert(candidate==snapshot)
        rejected_action["state"]["economy"]["credits"][0]=123456
        assert(candidate==snapshot)
    assert(not Camps.deployment_quote(next,"eng","defensivo",changed["construction"]["defensivo"])["valid"])
    assert(next==before_quote)
    # The direct quote, real action and HUD must reject malformed economic
    # snapshots even when the active faction has more than enough credits.
    var invalid_economies:Array=[]
    invalid_economies.append({"credits":[2500,2500]})
    for field in ["sites","turn","next_unit"]:
        var missing_field:Dictionary=next["economy"].duplicate(true)
        missing_field.erase(field)
        invalid_economies.append(missing_field)
    var bad_owner:Dictionary=next["economy"].duplicate(true)
    bad_owner["sites"][0]["owner"]=9
    invalid_economies.append(bad_owner)
    var bad_credit:Dictionary=next["economy"].duplicate(true)
    bad_credit["credits"][1]=-1
    invalid_economies.append(bad_credit)
    var excessive:Dictionary=next["economy"].duplicate(true)
    excessive["credits"][0]=100001
    invalid_economies.append(excessive)
    var duplicate_site:Dictionary=next["economy"].duplicate(true)
    duplicate_site["sites"].append(duplicate_site["sites"][0].duplicate(true))
    invalid_economies.append(duplicate_site)
    for invalid_economy in invalid_economies:
        var invalid_state:Dictionary=next.duplicate(true)
        invalid_state["economy"]=invalid_economy
        var unchanged:Dictionary=invalid_state.duplicate(true)
        assert(Codec.encode(invalid_state).is_empty())
        assert(not Camps.deployment_quote(invalid_state,"eng","defensivo")["valid"])
        assert(Hints.camp_intent(invalid_state,"eng",Vector2i(3,2)).is_empty())
        var rejected:Dictionary=Session.deploy_camp(invalid_state,"eng","defensivo")
        assert(not rejected["valid"] and rejected["state"]==unchanged)
        rejected["state"]["economy"]["credits"][0]=0
        assert(invalid_state==unchanged)
    # An exact, legal balance still authorizes the same construction.
    var exact:Dictionary=next.duplicate(true)
    exact["economy"]["credits"][0]=80
    assert(Camps.deployment_quote(exact,"eng","defensivo")["valid"])
    var exact_build:Dictionary=Session.deploy_camp(exact,"eng","defensivo")
    assert(exact_build["valid"] and exact_build["state"]["economy"]["credits"][0]==0)
    assert(Codec.decode(Codec.encode(exact_build["state"]))==exact_build["state"])
    print("PASS camp economy authority: eight malformed snapshots rejected, exact payment preserved")
    _check_relay_authority(next)
    # Opening budget is authoritative for quotes as well as the action.
    # Two initial friendly units permit two opening orders.
    var opening_state:Dictionary=next.duplicate(true)
    opening_state["opening"]={"starter":0,"limit":2,"used":1}
    var opening_before:Dictionary=opening_state.duplicate(true)
    assert(Camps.deployment_quote(opening_state,"eng","defensivo")["valid"])
    assert(not Hints.camp_intent(opening_state,"eng",Vector2i(3,2)).is_empty())
    var last_order:Dictionary=Session.deploy_camp(opening_state,"eng","defensivo")
    assert(last_order["valid"] and last_order["state"]["opening"]["used"]==2)
    assert(opening_state==opening_before)
    for opening in [{"starter":0,"limit":2,"used":2},{"starter":1,"limit":2,"used":0},{"starter":0,"limit":0,"used":0}]:
        var closed:Dictionary=next.duplicate(true)
        closed["opening"]=opening
        var closed_before:Dictionary=closed.duplicate(true)
        assert(not Camps.deployment_quote(closed,"eng","defensivo")["valid"])
        assert(not Camps.deploy(closed,"eng","defensivo")["valid"])
        assert(not Session.deploy_camp(closed,"eng","defensivo")["valid"])
        assert(Hints.camp_intent(closed,"eng",Vector2i(3,2)).is_empty())
        assert(closed==closed_before)
    var result: Dictionary=Session.deploy_camp(next,"eng","defensivo")
    assert(result["valid"] and next==before_quote)
    next=result["state"]
    assert(next["camps"][0]["hp"]==7)
    assert(next["economy"]["credits"][0]==state["economy"]["credits"][0]-80)
    # A configured scenario restores services automatically after save/load.
    next["camps"].append({"kind":"medico","owner":0,"pos":Vector2i(4,2),"hp":5,"max_hp":5,"vision":0})
    next["units"][1]["hp"]=7
    assert(Camps.valid(next))
    var saved: Dictionary=Codec.decode(Codec.encode(next))
    assert(saved==next)
    assert(not Session.end_turn(saved,{"medical_hp":9,"medical_cost":1})["valid"])
    var forged:Dictionary={"medical_hp":9,"medical_cost":1}
    assert(not Services.quote(saved,saved["camps"][1],saved["units"][1],forged)["valid"])
    assert(Services.apply_end_turn(saved,forged)==saved)
    var expected:Dictionary=Services.quote(saved,saved["camps"][1],saved["units"][1],rules["medical"])
    assert(expected["valid"] and expected["cost"]==40 and expected["hp"]==2)
    var forecast_before:Dictionary=saved.duplicate(true)
    var plan:Dictionary=Services.plan_services(saved,0,rules["medical"])
    assert(plan["cost"]==40 and plan["quotes"]["guard"]["hp"]==2)
    assert(Hints.camp_service_summary(saved,"guard",0)=="Fin de turno: +2 PV · 40 cr.")
    assert(Hints.camp_service_summary(saved,"guard",1).is_empty())
    assert(Hints.camp_service_summary(saved,"foe",0).is_empty())
    assert(Hints.camp_service_summary(saved,"eng",0).is_empty())
    assert(Hints.camp_service_summary(original,"guard",0).is_empty())
    assert(saved==forecast_before)
    var ended: Dictionary=Session.end_turn(saved)
    assert(ended["valid"] and ended["state"]["units"][1]["hp"]==9)
    assert(ended["state"]["economy"]["credits"][0]==saved["economy"]["credits"][0]-40)
    assert(ended["state"]["weather_cycle"]["remaining"]==saved["weather_cycle"]["remaining"]-1)
    var corrupted: Dictionary=next.duplicate(true)
    corrupted["camps"][0]["max_hp"]=9
    assert(Codec.encode(corrupted).is_empty())
    corrupted=next.duplicate(true)
    corrupted[Camps.RULES_FIELD]["construction"]["medico"]["cost"]=0
    assert(Codec.encode(corrupted).is_empty())
    var raw: Dictionary=JSON.parse_string(Codec.encode(next))
    raw[Camps.RULES_FIELD]["medical"]["medical_hp"]=1.5
    assert(Codec.decode(JSON.stringify(raw)).is_empty())
    assert(Codec.decode(Codec.encode(original))==original)
    _test_service_summary_fast_path(rules)
    _check_destroyed_service(map,rules)
    _check_atomic_service_turn(map,rules)
    print("PASS camp rules: scenario authority, immutable profiles, paid deployment, saved services and legacy weather")
    quit(0)


# An invalid optional relay objective must not bypass reserved map cells.
# Use the same state and same builder for valid and malformed controls.
func _check_relay_authority(state:Dictionary) -> void:
    var valid_state:Dictionary=state.duplicate(true)
    valid_state["control"]=Relays.create(valid_state["terrain"])
    assert(Relays.valid(valid_state["control"],valid_state["terrain"]))
    assert(Camps.deployment_quote(valid_state,"eng","defensivo")["valid"])
    var legal:Dictionary=Session.deploy_camp(valid_state,"eng","defensivo")
    assert(legal["valid"] and legal["state"]["control"]==valid_state["control"])
    assert(Codec.decode(Codec.encode(legal["state"]))==legal["state"])
    var reserved:Dictionary=valid_state.duplicate(true)
    reserved["units"][0]["pos"]=reserved["control"]["nodes"][0]["pos"]
    assert(not Camps.deployment_quote(reserved,"eng","defensivo")["valid"])
    var cases:Array=[]
    var malformed:Dictionary=valid_state.duplicate(true)
    malformed["control"]="invalid"
    cases.append(malformed)
    malformed=valid_state.duplicate(true)
    malformed["control"]={}
    cases.append(malformed)
    malformed=valid_state.duplicate(true)
    malformed["control"]["nodes"]=[]
    cases.append(malformed)
    malformed=valid_state.duplicate(true)
    malformed["control"]["nodes"].append(malformed["control"]["nodes"][0].duplicate(true))
    cases.append(malformed)
    malformed=valid_state.duplicate(true)
    malformed["control"]["nodes"][0]["owner"]=-2
    cases.append(malformed)
    malformed=valid_state.duplicate(true)
    malformed["control"]["scores"][1]=-1
    cases.append(malformed)
    malformed=valid_state.duplicate(true)
    malformed["control"]["target"]=0
    cases.append(malformed)
    malformed=valid_state.duplicate(true)
    malformed["control"]["turns"]=-1
    cases.append(malformed)
    malformed=valid_state.duplicate(true)
    malformed["winner"]=-1.0
    cases.append(malformed)
    for candidate in cases:
        var before:Dictionary=candidate.duplicate(true)
        assert(not Camps.deployment_quote(candidate,"eng","defensivo")["valid"])
        assert(Hints.camp_intent(candidate,"eng",candidate["units"][0]["pos"]).is_empty())
        var denied:Dictionary=Session.deploy_camp(candidate,"eng","defensivo")
        assert(not denied["valid"] and denied["state"]==before)
        assert(candidate==before)
        denied["state"]["economy"]["credits"][0]=0
        assert(candidate==before)
    print("PASS camp relay authority: reserved cells, nine invalid states, valid relay deployment")


# A real structural strike must remove the subsequent service quote and
# bill, without changing the patient or either faction's relay objectives.
func _check_destroyed_service(map:Array,rules:Dictionary)->void:
    for side in [0,1]:
        var cell:=Vector2i(3,2)
        var state:Dictionary=Session.start([
            Roles.make_unit("patient",side,cell,"line"),
            Roles.make_unit("raider",1-side,Vector2i(3,3),"line")
        ],map,1-side,true,true,true,false)
        state=Session.configure_camps(state,rules)["state"]
        state["units"][0]["hp"]-=2
        state["economy"]["credits"][side]=100
        state["camps"]=[{"kind":"medico","owner":side,"pos":cell,"hp":1,"max_hp":5,"vision":0}]
        assert(Camps.valid(state))
        assert(Codec.decode(Codec.encode(state))==state)
        var before:Dictionary=state.duplicate(true)
        var baseline:Dictionary=Session.end_turn(state)
        assert(baseline["valid"] and baseline["state"]["faction"]==side)
        assert(Hints.camp_service_summary(baseline["state"],"patient",side)=="Fin de turno: +2 PV · 40 cr.")
        var shot:Dictionary=Session.attack_camp(state,"raider",cell)
        assert(shot["valid"] and shot["destroyed"] and state==before)
        assert(shot["state"]["units"][0]==state["units"][0])
        assert(shot["state"]["control"]==state["control"])
        var reply:Dictionary=Session.end_turn(shot["state"])
        assert(reply["valid"] and reply["state"]["faction"]==side)
        var restored:Dictionary=Codec.decode(Codec.encode(reply["state"]))
        assert(restored==reply["state"] and restored["camps"].is_empty())
        assert(Hints.camp_service_summary(restored,"patient",side).is_empty())
        assert(Services.authoritative_plan(restored,side,rules["medical"])["quotes"].is_empty())
        var paid:Dictionary=Session.end_turn(baseline["state"])
        var unpaid:Dictionary=Session.end_turn(restored)
        assert(paid["valid"] and unpaid["valid"])
        assert(paid["state"]["units"][0]["hp"]==unpaid["state"]["units"][0]["hp"]+2)
        assert(paid["state"]["economy"]["credits"][side]==unpaid["state"]["economy"]["credits"][side]-40)
        assert(paid["state"]["control"]==unpaid["state"]["control"])
        assert(Codec.decode(Codec.encode(unpaid["state"]))==unpaid["state"])
    print("PASS camp service destruction: mirrored combat, saved forecast removal and exact billing")


# Reject the entire configured phase before logistics, billing, relay
# scoring and climate progression. Empty camps are not an authority bypass.
func _check_atomic_service_turn(map:Array,rules:Dictionary)->void:
    for side in [0,1]:
        var cell:=Vector2i(3,2)
        var state:Dictionary=Session.start([
            Roles.make_unit("patient",side,cell,"line"),
            Roles.make_unit("ally",side,Vector2i(3,3),"line"),
            Roles.make_unit("enemy",1-side,Vector2i(8,6),"line"),
            Roles.make_unit("plane",side,cell,"fighter")
        ],map,side,true,true,true,true,false,"rain",true)
        var configured:Dictionary=Session.configure_camps(state,rules)
        assert(configured["valid"])
        state=configured["state"]
        state["units"][0]["hp"]-=2
        state["economy"]["credits"][side]=100
        state["camps"]=[{"kind":"medico","owner":side,"pos":cell,"hp":5,"max_hp":5,"vision":0}]
        assert(Codec.decode(Codec.encode(state))==state)
        var expected:Dictionary=Session.end_turn(state)
        assert(expected["valid"] and expected["state"]["faction"]==1-side)
        assert(expected["state"]["units"][0]["hp"]==state["units"][0]["hp"]+2)
        assert(expected["state"]["economy"]["credits"][side]==60)
        assert(expected["state"]["units"][3]["fuel"]==state["units"][3]["fuel"]-1)
        assert(Codec.decode(Codec.encode(expected["state"]))==expected["state"])
        var bad_states:Array=[]
        for spec in [["winner",[]],["winner",0.0],["faction",str(side)],
            ["units",{}],["economy",{}],["control",{}],["camps",null]]:
            var bad:Dictionary=state.duplicate(true)
            bad[spec[0]]=spec[1]
            bad_states.append(bad)
        for spec in [["id","patient"],["hp","7"],["hp",10001],
            ["faction",2],["pos",cell],["pos",Vector2i(-1,0)],["ammo",-1]]:
            var bad:Dictionary=state.duplicate(true)
            bad["units"][1][spec[0]]=spec[1]
            bad_states.append(bad)
        var water:Dictionary=state.duplicate(true)
        water["terrain"][3][3]="water"
        bad_states.append(water)
        for empty_camps in [false,true]:
            for bad in bad_states:
                var candidate:Dictionary=bad.duplicate(true)
                if empty_camps and candidate["camps"] is Array:
                    candidate["camps"].clear()
                var before:Dictionary=candidate.duplicate(true)
                var rejected:Dictionary=Session.end_turn(candidate)
                assert(not rejected["valid"] and rejected["state"]==before and candidate==before)
                rejected["state"]["terrain"][0][0]="water"
                assert(candidate==before)
        # Explicit malformed vision must fail before consumption or fog
        # recomputation, even for a distant unit and an empty camp roster.
        for empty_camps in [false,true]:
            for value in [-1,0,9,"3",[],null,1.5]:
                var candidate:Dictionary=state.duplicate(true)
                if empty_camps:
                    candidate["camps"].clear()
                candidate["units"][2]["vision"]=value
                var before:Dictionary=candidate.duplicate(true)
                var rejected:Dictionary=Session.end_turn(candidate)
                assert(not rejected["valid"] and rejected["state"]==before and candidate==before)
                assert(Codec.encode(candidate).is_empty())
                rejected["state"]["units"][0]["hp"]=0
                assert(candidate==before)
        # Legacy omission is not an invalid explicit radius.
        var legacy_vision:Dictionary=state.duplicate(true)
        legacy_vision["units"][2].erase("vision")
        assert(Session.end_turn(legacy_vision)["valid"])
        var no_camps:Dictionary=state.duplicate(true)
        no_camps["camps"].clear()
        var ended_empty:Dictionary=Session.end_turn(no_camps)
        assert(ended_empty["valid"] and ended_empty["state"]["units"][0]["hp"]==state["units"][0]["hp"])
        assert(ended_empty["state"]["economy"]["credits"][side]==100)
        var legacy:Dictionary=state.duplicate(true)
        legacy.erase(Camps.RULES_FIELD)
        assert(Session.end_turn(legacy,rules["medical"])["state"]==_without_camp_rules(expected["state"]))
        assert(Session.end_turn(legacy)["state"]["units"][0]["hp"]==state["units"][0]["hp"])
    print("PASS camp atomic service turn: 60 mirrored malformed phases, empty camps, legacy and exact ledger")
    print("PASS camp atomic vision authority: 28 malformed radii, empty camps and legacy omission")

func _without_camp_rules(state:Dictionary)->Dictionary:
    var copy:Dictionary=state.duplicate(true)
    copy.erase(Camps.RULES_FIELD)
    return copy

# Construction must not commit a roster that cannot be serialized.
func _test_construction_platform_authority(map:Array,rules:Dictionary)->void:
    for side in [0,1]:
        var cell:=Vector2i(3 if side==0 else 6,2)
        var state:Dictionary=Session.start([
            Roles.make_unit("eng",side,cell,"engineer"),
            Roles.make_unit("air",side,cell+Vector2i(0,1),"fighter"),
            Roles.make_unit("enemy",1-side,Vector2i(8 if side==0 else 1,6),"line")
        ],map,side,true,false,true,true)
        state=Session.configure_camps(state,rules)["state"]
        state["economy"]["credits"][side]=80
        var expected:Dictionary=Camps.deployment_quote(state,"eng","defensivo")
        assert(expected["valid"])
        assert(Codec.decode(Codec.encode(state))==state)
        for spec in [["role","unknown"],["role",7],["domain","ground"],
            ["target_domains",["ground"]],["target_domains",["air","air"]],
            ["acted",0],["moved",1],["reacted","false"],["ammo",-1],
            ["fuel",10001],["attack_range",9],["attack_min_range",0],
            ["move_points",-1],["attack",10001],["defense","1"],["cover",null]]:
            var bad:Dictionary=state.duplicate(true)
            bad["units"][1][spec[0]]=spec[1]
            var before:Dictionary=bad.duplicate(true)
            assert(Codec.encode(bad).is_empty())
            assert(not Camps.deployment_quote(bad,"eng","defensivo")["valid"])
            assert(Hints.camp_intent(bad,"eng",cell).is_empty())
            var rejected:Dictionary=Session.deploy_camp(bad,"eng","defensivo")
            assert(not rejected["valid"] and rejected["state"]==before and bad==before)
        var legacy:Dictionary=state.duplicate(true)
        for key in ["role","ammo","fuel","attack_range","attack_min_range","vision","moved","reacted"]:
            legacy["units"][2].erase(key)
        assert(Codec.decode(Codec.encode(legacy))==legacy)
        assert(Camps.deployment_quote(legacy,"eng","defensivo")==expected)
        var built:Dictionary=Session.deploy_camp(legacy,"eng","defensivo")
        assert(built["valid"] and built["state"]["economy"]["credits"][side]==0)
        assert(Codec.decode(Codec.encode(built["state"]))==built["state"])
    print("PASS camp construction platform authority: 32 malformed unrelated units, exact spend and legacy save parity")
