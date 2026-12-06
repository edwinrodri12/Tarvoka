extends SceneTree
const Session = preload("res://scripts/core/BattleSession.gd")
const Camps = preload("res://scripts/core/CampTactics.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Actions = preload("res://scripts/core/BattleActions.gd")
const Terrain = preload("res://scripts/core/TerrainTactics.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")

func _initialize() -> void:
    var map: Array = []
    for y in range(8):
        var row: Array = []
        row.resize(10)
        row.fill("plain")
        map.append(row)
    var eng: Dictionary = Roles.make_unit("eng", 0, Vector2i(3, 2), "engineer")
    var foe: Dictionary = Roles.make_unit("foe", 1, Vector2i(4, 2), "tank")
    var guard: Dictionary = Roles.make_unit("guard", 0, Vector2i(1, 6), "line")
    var state: Dictionary = Session.start([eng, foe, guard], map, 0, true, false, true, true)
    var old: Dictionary = state.duplicate(true)
    # These are explicit QA fixture values ONLY; no production prices/HP
    # or recon radius have been approved for standard skirmish.
    var profile := {"cost": 80, "hp": 5}
    assert(not Session.deploy_camp(state, "eng", "medico", profile)["valid"])
    assert(not Session.deploy_camp(state, "guard", "defensivo", profile)["valid"])
    assert(not Session.deploy_camp(state, "eng", "defensivo", {})["valid"])
    assert(not Session.deploy_camp(state, "eng", "defensivo", {"cost": 99999, "hp": 5})["valid"])
    assert(state == old and not state.has("camps"))
    var deployed: Dictionary = Session.deploy_camp(state, "eng", "defensivo", profile)
    assert(deployed["valid"])
    var next: Dictionary = deployed["state"]
    assert(next["camps"].size() == 1 and Camps.valid(next))
    assert(next["units"][0]["acted"] and next["units"][0]["hp"] == eng["hp"])
    assert(next["economy"]["credits"][0] == state["economy"]["credits"][0] - 80)
    assert(next["economy"]["sites"] == state["economy"]["sites"])
    assert(Economy.income_for(next["economy"], 0) == Economy.income_for(state["economy"], 0))
    assert(not Session.deploy_camp(next, "eng", "defensivo", profile)["valid"])
    assert(not Session.move(next, "eng", Vector2i(3, 3))["valid"])
    assert(state == old)
    assert(Codec.decode(Codec.encode(next)) == next)
    var bad: Dictionary = next.duplicate(true)
    bad["camps"].append(bad["camps"][0].duplicate(true))
    assert(not Camps.valid(bad) and Codec.encode(bad).is_empty())
    bad = next.duplicate(true)
    bad["camps"][0]["hp"] = 99
    assert(Codec.encode(bad).is_empty())
    assert(Codec.decode(Codec.encode(state)) == state)
    # Occupancy and ownership are decisive; no bonus from nearby camps.
    assert(Camps.defensive_cover(foe, eng, next["camps"]) == 2)
    var off: Dictionary = eng.duplicate(true)
    off["pos"] = Vector2i(3, 3)
    assert(Camps.defensive_cover(foe, off, next["camps"]) == 0)
    off = eng.duplicate(true)
    off["faction"] = 1
    assert(Camps.defensive_cover(foe, off, next["camps"]) == 0)
    var air: Dictionary = foe.duplicate(true)
    air["domain"] = "air"
    assert(Camps.defensive_cover(air, eng, next["camps"]) == 0)
    var reply: Dictionary = Session.end_turn(next)["state"]
    var attack: Dictionary = Session.attack(reply, "foe", "eng")
    assert(attack["valid"] and attack["terrain_defense_cover"] == 2)
    var bare: Dictionary = reply.duplicate(true)
    bare.erase("camps")
    var normal: Dictionary = Session.attack(bare, "foe", "eng")
    assert(normal["valid"] and normal["terrain_defense_cover"] == 0)
    assert(attack["damage"] <= normal["damage"])
    var public_view: Dictionary = Actions.public_preview_exchange(reply["units"][1], reply["units"][0], map, reply["economy"], reply["units"], reply["camps"])
    assert(public_view["valid"] and public_view["terrain_defense_cover"] == 2)
    # A reconnaissance structure alone reveals a tile outside own unit sight.
    # Fixture uses explicit radius; the actual sniper's unit profile is pending.
    var recon: Dictionary = next.duplicate(true)
    var p := Vector2i(7, 6)
    assert(not Visibility.visible_cells(next, 0).has(p))
    recon["camps"].append({"kind": "reconocimiento", "owner": 0, "pos": p,
        "hp": 4, "max_hp": 4, "vision": 2})
    assert(Camps.valid(recon))
    assert(Visibility.visible_cells(recon, 0).has(Vector2i(8, 6)))
    assert(not Visibility.observed_state(recon, 1)["camps"].has(recon["camps"][1]))
    recon = Visibility.update_exploration(recon)
    assert(Codec.decode(Codec.encode(recon)) == recon)
    # The cap is per faction, not global; legal positions must not overlap
    # urban sites, relay objectives, impassable terrain or another camp.
    _check_placement_limits(map, profile)
    _check_local_deployment_slots(map,profile)
    _check_recon_contact_lifecycle(map)
    _check_invalid_recon_sources(map)
    _check_configured_recon_profiles(map)
    _check_defensive_cover_authority()
    _check_unit_combat_camp_authority(map)
    _check_invalid_public_terrain(map)
    print("PASS camps tactical core: specialist action, paid deployment, save, defensive combat, fog")
    quit(0)


# Recon is a living, faction-private source of sight. A destroyed camp
# leaves only explored terrain and last-seen intelligence, not a target.
# Mirror the fixture for both factions; the mountain must block the
# intermediate ray, but never its own tile.
func _check_recon_contact_lifecycle(flat_map:Array)->void:
    for side in [0,1]:
        var map:Array=flat_map.duplicate(true)
        var center:=Vector2i(7 if side==0 else 2,5)
        var mountain:=center+Vector2i(-1 if side==0 else 1,0)
        var blocked:=center+Vector2i(-2 if side==0 else 2,0)
        var boundary:=center+Vector2i(0,2)
        var outside:=center+Vector2i(0,-3)
        var attacker_cell:=center+Vector2i(0,-1)
        var guard_cell:=Vector2i(1 if side==0 else 8,1)
        map[mountain.y][mountain.x]="mountain"
        var bare:Dictionary=Session.start([
            Roles.make_unit("watch",side,guard_cell,"line"),
            Roles.make_unit("raider",1-side,attacker_cell,"line")
        ],map,1-side,true)
        assert(not Visibility.visible_cells(bare,side).has(center))
        assert(not Visibility.is_unit_visible(bare,side,"raider"))
        var enemy_sight:Dictionary=Visibility.visible_cells(bare,1-side)
        var recon:Dictionary=bare.duplicate(true)
        recon["camps"]=[{"kind":"reconocimiento","owner":side,"pos":center,
            "hp":1,"max_hp":1,"vision":2}]
        assert(Camps.valid(recon))
        recon=Visibility.update_exploration(recon)
        var seen:Dictionary=Visibility.visible_cells(recon,side)
        assert(seen.has(center) and seen.has(mountain) and seen.has(boundary))
        assert(not seen.has(blocked) and not seen.has(outside))
        assert(Visibility.visible_cells(recon,1-side)==enemy_sight)
        assert(Visibility.is_unit_visible(recon,side,"raider"))
        assert(Visibility.last_known_contacts(recon,side).is_empty())
        assert(Visibility.observed_state(recon,side)["units"].size()==2)
        assert(recon["contacts"][str(side)]["raider"]==attacker_cell)
        assert(Codec.decode(Codec.encode(recon))==recon)
        var before:Dictionary=recon.duplicate(true)
        var shot:Dictionary=Session.attack_camp(recon,"raider",center)
        assert(shot["valid"] and shot["destroyed"] and recon==before)
        var after:Dictionary=shot["state"]
        assert(after["camps"].is_empty())
        assert(Visibility.visible_cells(after,side)==Visibility.visible_cells(bare,side))
        assert(Visibility.explored_cells(after,side).has(boundary))
        assert(Visibility.explored_cells(after,side).has(attacker_cell))
        assert(not Visibility.is_unit_visible(after,side,"raider"))
        assert(Visibility.last_known_contacts(after,side)=={"raider":attacker_cell})
        var observed:Dictionary=Visibility.observed_state(after,side)
        assert(observed["units"].size()==1 and observed["units"][0]["id"]=="watch")
        assert(not observed.has("contacts") and not observed.has("explored"))
        assert(observed["terrain"][mountain.y][mountain.x]=="mountain")
        assert(observed["terrain"][blocked.y][blocked.x]=="water")
        var restored:Dictionary=Codec.decode(Codec.encode(after))
        assert(restored==after)
        assert(Visibility.last_known_contacts(restored,side)=={"raider":attacker_cell})
        var reply:Dictionary=Session.end_turn(restored)
        assert(reply["valid"] and reply["state"]["faction"]==side)
        assert(not Session.attack(reply["state"],"watch","raider")["valid"])
        assert(Visibility.last_known_contacts(reply["state"],side)=={"raider":attacker_cell})
    print("PASS camp recon lifecycle: mirrored sight, mountain occlusion, stale contact and save privacy")


# A bad optional recon entry must never extend a faction's sight or
# break the valid unit footprint. Check both sides and preserve inputs.
func _check_invalid_recon_sources(map:Array)->void:
    for side in [0,1]:
        var cell:=Vector2i(7 if side==0 else 2,5)
        var base:Dictionary=Session.start([
            Roles.make_unit("watch",side,Vector2i(1 if side==0 else 8,1),"line"),
            Roles.make_unit("enemy",1-side,cell+Vector2i(0,1),"line")
        ],map,side,true)
        var baseline:Dictionary=Visibility.visible_cells(base,side)
        assert(not baseline.has(cell) and not Visibility.is_unit_visible(base,side,"enemy"))
        var valid:Dictionary=base.duplicate(true)
        valid["camps"]=[{"kind":"reconocimiento","owner":side,"pos":cell,
            "hp":5,"max_hp":5,"vision":2}]
        assert(Camps.valid(valid))
        assert(Visibility.visible_cells(valid,side).has(cell))
        assert(Visibility.is_unit_visible(valid,side,"enemy"))
        assert(Visibility.visible_cells(valid,1-side)==Visibility.visible_cells(base,1-side))
        assert(Visibility.observed_state(valid,side)["camps"]==valid["camps"])
        assert(Visibility.observed_state(valid,side)["units"].size()==2)
        for reason in ["owner_string","owner_array","kind_int","hp_string","hp_array",
            "hp_zero","hp_exceeds_max","missing_max","max_excessive","vision_string",
            "vision_float","vision_zero","vision_excessive","vision_array","position_type",
            "outside","water","not_array"]:
            var bad:Dictionary=valid.duplicate(true)
            var camp:Dictionary=bad["camps"][0]
            match reason:
                "owner_string":
                    camp["owner"]=str(side)
                "owner_array":
                    camp["owner"]=[side]
                "kind_int":
                    camp["kind"]=1
                "hp_string":
                    camp["hp"]="5"
                "hp_array":
                    camp["hp"]=[5]
                "hp_zero":
                    camp["hp"]=0
                "hp_exceeds_max":
                    camp["hp"]=6
                "missing_max":
                    camp.erase("max_hp")
                "max_excessive":
                    camp["max_hp"]=10001
                "vision_string":
                    camp["vision"]="2"
                "vision_float":
                    camp["vision"]=2.5
                "vision_zero":
                    camp["vision"]=0
                "vision_excessive":
                    camp["vision"]=9
                "vision_array":
                    camp["vision"]=[2]
                "position_type":
                    camp["pos"]=Vector2(cell)
                "outside":
                    camp["pos"]=Vector2i(-1,5)
                "water":
                    bad["terrain"][cell.y][cell.x]="water"
                "not_array":
                    bad["camps"]=42
            var before:Dictionary=bad.duplicate(true)
            var without:Dictionary=bad.duplicate(true)
            without.erase("camps")
            assert(Visibility.visible_cells(bad,side)==Visibility.visible_cells(without,side))
            assert(not Visibility.is_unit_visible(bad,side,"enemy"))
            var observed:Dictionary=Visibility.observed_state(bad,side)
            assert(observed["camps"].is_empty())
            assert(observed["units"].size()==1 and observed["units"][0]["id"]=="watch")
            assert(bad==before)
        var no_fog:Dictionary=valid.duplicate(true)
        no_fog["camps"]=null
        no_fog.erase("fog_enabled")
        assert(Visibility.visible_cells(no_fog,side).size()==80)
        assert(Codec.decode(Codec.encode(Visibility.update_exploration(valid)))==Visibility.update_exploration(valid))
    print("PASS camp recon invalid sources: 36 cases, unchanged unit sight and legacy visibility")


# Individually legal-looking HP/radius values are not necessarily legal
# for a configured scenario. They must not grant hidden intelligence.
func _check_configured_recon_profiles(map:Array)->void:
    var rules:Dictionary={"construction":{"defensivo":{"cost":80,"hp":7},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":6},"medico":{"cost":60,"hp":5}},
        "medical":{"medical_hp":2,"medical_cost":40}}
    for side in [0,1]:
        var cell:=Vector2i(7 if side==0 else 2,5)
        var base:Dictionary=Session.start([
            Roles.make_unit("watch",side,Vector2i(1 if side==0 else 8,1),"line"),
            Roles.make_unit("enemy",1-side,cell+Vector2i(0,1),"line")
        ],map,side,true,false,true)
        var configured:Dictionary=Session.configure_camps(base,rules)
        assert(configured["valid"])
        base=configured["state"]
        var baseline:Dictionary=Visibility.visible_cells(base,side)
        var valid:Dictionary=base.duplicate(true)
        valid["camps"]=[{"kind":"reconocimiento","owner":side,"pos":cell,
            "hp":3,"max_hp":5,"vision":2}]
        assert(Camps.valid(valid))
        assert(Visibility.is_unit_visible(valid,side,"enemy"))
        assert(Visibility.observed_state(valid,side)["camps"]==valid["camps"])
        assert(Visibility.observed_state(valid,1-side)["camps"]==valid["camps"])
        for reason in ["radius_larger","radius_smaller","max_hp","bad_policy","null_policy"]:
            var bad:Dictionary=valid.duplicate(true)
            match reason:
                "radius_larger":
                    bad["camps"][0]["vision"]=8
                "radius_smaller":
                    bad["camps"][0]["vision"]=1
                "max_hp":
                    bad["camps"][0]["max_hp"]=6
                "bad_policy":
                    bad[Camps.RULES_FIELD]["construction"].erase("medico")
                "null_policy":
                    bad[Camps.RULES_FIELD]=null
            var before:Dictionary=bad.duplicate(true)
            assert(not Camps.valid(bad))
            assert(Visibility.visible_cells(bad,side)==baseline)
            assert(not Visibility.is_unit_visible(bad,side,"enemy"))
            assert(Visibility.observed_state(bad,side)["camps"].is_empty())
            assert(Visibility.observed_state(bad,1-side)["camps"].is_empty())
            assert(Visibility.observed_state(bad,side)["units"].size()==1)
            assert(bad==before)
        # Keep another valid source even when one camp is malformed.
        var extra:Dictionary=valid.duplicate(true)
        extra["camps"].append({"kind":"reconocimiento","owner":side,
            "pos":Vector2i(5,1),"hp":5,"max_hp":5,"vision":8})
        assert(Visibility.visible_cells(extra,side)==Visibility.visible_cells(valid,side))
        assert(Visibility.observed_state(extra,side)["camps"]==valid["camps"])
        # Legacy explicit camps and fog-disabled maps retain their contracts.
        var legacy:Dictionary=valid.duplicate(true)
        legacy.erase(Camps.RULES_FIELD)
        assert(Visibility.visible_cells(legacy,side)==Visibility.visible_cells(valid,side))
        assert(Visibility.observed_state(legacy,side)["camps"]==valid["camps"])
        var unfogged:Dictionary=valid.duplicate(true)
        unfogged["fog_enabled"]=false
        assert(Visibility.visible_cells(unfogged,side).size()==80)
        var saved:Dictionary=Visibility.update_exploration(valid)
        assert(Codec.decode(Codec.encode(saved))==saved)
    print("PASS camp recon profile authority: both factions, ten invalid profiles, independent valid source and legacy parity")


func _check_placement_limits(map: Array, profile: Dictionary) -> void:
    var roster: Array = []
    var cells: Array = [
        [Vector2i(1,1),Vector2i(2,2),Vector2i(3,2),Vector2i(1,3)],
        [Vector2i(8,1),Vector2i(7,2),Vector2i(6,2),Vector2i(8,3)]
    ]
    for side in [0,1]:
        for index in range(4):
            roster.append(Roles.make_unit("eng%d_%d" % [side,index],side,cells[side][index],"engineer"))
    var state: Dictionary = Session.start(roster,map,0,false,true,true,true)
    assert(state.has("control") and state.has("economy"))
    # Explicit surplus for both factions: the fourth build must fail on
    # the structural cap, never because the fixture runs out of money.
    state["economy"]["credits"]=[1000,1000]
    var original: Dictionary = state.duplicate(true)
    # The builder may legally stand on a city or relay but cannot build over it.
    for blocked_cell in [Vector2i(2,1),Vector2i(4,2)]:
        var blocked: Dictionary = state.duplicate(true)
        blocked["units"][0]["pos"] = blocked_cell
        var before: Dictionary = blocked.duplicate(true)
        assert(not Camps.deployment_quote(blocked,"eng0_0","defensivo",profile)["valid"])
        assert(not Session.deploy_camp(blocked,"eng0_0","defensivo",profile)["valid"])
        assert(blocked == before)
    var flooded: Dictionary = state.duplicate(true)
    flooded["terrain"][1][1] = "water"
    assert(not Camps.deployment_quote(flooded,"eng0_0","defensivo",profile)["valid"])
    assert(not Session.deploy_camp(flooded,"eng0_0","defensivo",profile)["valid"])
    assert(state == original)
    for side in [0,1]:
        assert(state["faction"] == side)
        var credits: int = state["economy"]["credits"][side]
        var opposing_credits: int = state["economy"]["credits"][1-side]
        for index in range(Camps.MAX_PER_SIDE):
            var id: String = "eng%d_%d" % [side,index]
            var quote: Dictionary = Camps.deployment_quote(state,id,"defensivo",profile)
            assert(quote["valid"] and quote["owner"] == side)
            var built: Dictionary = Session.deploy_camp(state,id,"defensivo",profile)
            assert(built["valid"])
            state = built["state"]
            assert(Camps.valid(state))
        var before_cap: Dictionary = state.duplicate(true)
        var fourth: String = "eng%d_3" % side
        assert(state["economy"]["credits"][side]>=int(profile["cost"]))
        # Identical turn, roster, terrain and funds; remove only one own
        # structure and the previously denied fourth builder becomes legal.
        var freed:Dictionary=state.duplicate(true)
        for index in range(freed["camps"].size()):
            if freed["camps"][index]["owner"]==side:
                freed["camps"].remove_at(index)
                break
        assert(Camps.deployment_quote(freed,fourth,"defensivo",profile)["valid"])
        var funded_build:Dictionary=Session.deploy_camp(freed,fourth,"defensivo",profile)
        assert(funded_build["valid"] and funded_build["state"]["camps"].size()==state["camps"].size())
        assert(funded_build["state"]["economy"]["credits"][side]==state["economy"]["credits"][side]-int(profile["cost"]))
        assert(Codec.decode(Codec.encode(funded_build["state"]))==funded_build["state"])
        assert(not Camps.deployment_quote(state,fourth,"defensivo",profile)["valid"])
        assert(not Session.deploy_camp(state,fourth,"defensivo",profile)["valid"])
        assert(state == before_cap and not state["units"][side*4+3]["acted"])
        assert(state["economy"]["credits"][side] == credits-Camps.MAX_PER_SIDE*int(profile["cost"]))
        assert(state["economy"]["credits"][1-side] == opposing_credits)
        assert(Codec.decode(Codec.encode(state)) == state)
        if side == 0:
            state = Session.end_turn(state)["state"]
    assert(state["camps"].size() == Camps.MAX_PER_SIDE*2)
    # Removing a structure frees only its owner's slot. The other side
    # remains capped even when there is space in the overall camp array.
    state["camps"].remove_at(0)
    assert(Camps.valid(state))
    assert(not Camps.deployment_quote(state,"eng1_3","defensivo",profile)["valid"])
    state = Session.end_turn(state)["state"]
    assert(state["faction"] == 0)
    assert(Camps.deployment_quote(state,"eng0_3","defensivo",profile)["valid"])
    var rebuilt: Dictionary = Session.deploy_camp(state,"eng0_3","defensivo",profile)
    assert(rebuilt["valid"] and rebuilt["state"]["camps"].size() == Camps.MAX_PER_SIDE*2)
    assert(Codec.decode(Codec.encode(rebuilt["state"])) == rebuilt["state"])
    print("PASS camp placement: reserved cells, terrain, three per faction, independent freed slot")


# Coverage must be derived only from a live, correctly typed defensive
# structure on the occupied square, including in masked AI observations.
func _check_defensive_cover_authority()->void:
    for side in [0,1]:
        var pos:=Vector2i(3 if side==0 else 6,2)
        var defender:Dictionary=Roles.make_unit("guard",side,pos,"line")
        var attacker:Dictionary=Roles.make_unit("foe",1-side,pos+Vector2i(0,1),"line")
        var camp:Dictionary={"kind":"defensivo","owner":side,"pos":pos,"hp":3,"max_hp":7,"vision":0}
        assert(Camps.defensive_cover(attacker,defender,[camp])==2)
        var invalid:Array=[
            ["kind",7],["kind","medico"],["owner",str(side)],["owner",1-side],
            ["pos","invalid"],["pos",pos+Vector2i(1,0)],["hp","3"],
            ["hp",0],["hp",8],["max_hp","7"],["max_hp",10001],
            ["vision",1],["vision","0"]]
        for spec in invalid:
            var bad:Dictionary=camp.duplicate(true)
            bad[spec[0]]=spec[1]
            var before:Dictionary=bad.duplicate(true)
            assert(Camps.defensive_cover(attacker,defender,[bad])==0)
            # Ignore a malformed unrelated marker, never hide a legal one.
            assert(Camps.defensive_cover(attacker,defender,[bad,camp])==2)
            assert(bad==before)
        var absent:Dictionary=camp.duplicate(true)
        absent.erase("max_hp")
        assert(Camps.defensive_cover(attacker,defender,[absent])==0)
        var extra:Dictionary=camp.duplicate(true)
        extra["invalid"]=true
        assert(Camps.defensive_cover(attacker,defender,[extra])==0)
        for spec in [["hp","3"],["hp",0],["faction",str(side)],["pos","invalid"],["domain","air"]]:
            var invalid_defender:Dictionary=defender.duplicate(true)
            invalid_defender[spec[0]]=spec[1]
            assert(Camps.defensive_cover(attacker,invalid_defender,[camp])==0)
        var aircraft:Dictionary=attacker.duplicate(true)
        aircraft["domain"]="air"
        assert(Camps.defensive_cover(aircraft,defender,[camp])==0)
        assert(Camps.defensive_cover(attacker,defender,[camp,camp])==2)
        assert(Camps.defensive_cover(attacker,defender,[null,7,camp])==2)
    print("PASS camp defensive cover authority: both factions, malformed entries, no stacking and air exclusion")

# The defender standing on a structure is still an ordinary unit target.
# Its cover must agree with the configured roster, preview and save codec.
func _check_unit_combat_camp_authority(map:Array)->void:
    var rules:Dictionary={"construction":{
        "defensivo":{"cost":80,"hp":5},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":5},
        "medico":{"cost":60,"hp":5}},
        "medical":{"medical_hp":2,"medical_cost":40}}
    for side in [0,1]:
        for fog in [false,true]:
            var cell:=Vector2i(4,2)
            var state:Dictionary=Session.start([
                Roles.make_unit("attacker",side,Vector2i(3,2),"line"),
                Roles.make_unit("defender",1-side,cell,"line"),
                Roles.make_unit("reserve",1-side,Vector2i(8,6),"line")
            ],map,side,fog,false,true,true)
            var configured:Dictionary=Session.configure_camps(state,rules)
            assert(configured["valid"])
            state=configured["state"]
            state["camps"]=[{"kind":"defensivo","owner":1-side,"pos":cell,"hp":3,"max_hp":5,"vision":0}]
            assert(Camps.valid(state))
            var snapshot:Dictionary=state.duplicate(true)
            var valid:Dictionary=Session.attack(state,"attacker","defender")
            var hints:Dictionary=Hints.for_unit(state,"attacker")
            assert(valid["valid"] and valid["terrain_defense_cover"]==2)
            assert(hints["attacks"][cell]["damage"]==valid["damage"])
            assert(hints["attacks"][cell]["terrain_defense_cover"]==valid["terrain_defense_cover"])
            assert(Codec.decode(Codec.encode(valid["state"]))==valid["state"] and state==snapshot)
            var cases:Array=[]
            for field in [["max_hp",6],["vision",1],["hp","3"],["owner",str(1-side)],["kind","invalid"]]:
                var bad:Dictionary=state.duplicate(true)
                bad["camps"][0][field[0]]=field[1]
                cases.append(bad)
            var duplicate:Dictionary=state.duplicate(true)
            duplicate["camps"].append(duplicate["camps"][0].duplicate(true))
            cases.append(duplicate)
            var missing:Dictionary=state.duplicate(true)
            missing["camps"]=null
            cases.append(missing)
            var invalid_policy:Dictionary=state.duplicate(true)
            invalid_policy[Camps.RULES_FIELD]=null
            cases.append(invalid_policy)
            for bad in cases:
                var before:Dictionary=bad.duplicate(true)
                assert(not Camps.valid(bad) and Codec.encode(bad).is_empty())
                var denied:Dictionary=Session.attack(bad,"attacker","defender")
                assert(not denied["valid"] and denied["state"]==before and bad==before)
                var preview:Dictionary=Hints.for_unit(bad,"attacker")
                assert(preview["attacks"].is_empty() and preview["moves"]==hints["moves"])
                denied["state"]["units"][0]["hp"]=0
                assert(bad==before)
            var legacy:Dictionary=state.duplicate(true)
            legacy.erase(Camps.RULES_FIELD)
            assert(Session.attack(legacy,"attacker","defender")["damage"]==valid["damage"])
            var bare:Dictionary=state.duplicate(true)
            bare["camps"].clear()
            var uncovered:Dictionary=Session.attack(bare,"attacker","defender")
            assert(uncovered["valid"] and uncovered["terrain_defense_cover"]==0)
            assert(Hints.for_unit(bare,"attacker")["attacks"][cell]["damage"]==uncovered["damage"])
    print("PASS camp ordinary combat authority: 32 malformed states, both sides, fog parity and legal legacy cover")

# The public roster and fog projection must not treat malformed boards as
# playable or read stale explored terrain. Keep the valid zero-sight case.
func _check_invalid_public_terrain(map:Array)->void:
    for side in [0,1]:
        var own_cell:=Vector2i(1,1) if side==0 else Vector2i(8,6)
        var enemy_cell:=Vector2i(8,6) if side==0 else Vector2i(1,1)
        var state:Dictionary=Session.start([
            Roles.make_unit("own",side,own_cell,"line"),
            Roles.make_unit("enemy",1-side,enemy_cell,"line")],map,side,true)
        state["camps"]=[{"kind":"reconocimiento","owner":side,"pos":Vector2i(2,2),"hp":5,"max_hp":5,"vision":2}]
        assert(Camps.valid(state))
        state["explored"]={str(side):[own_cell,enemy_cell]}
        state["contacts"]={str(side):{"enemy":enemy_cell}}
        var short_row:Array=map.duplicate(true)
        short_row[3].resize(1)
        var scalar_row:Array=map.duplicate(true)
        scalar_row[3]=42
        var invalid_tile:Array=map.duplicate(true)
        invalid_tile[3][3]=42
        var narrow:Array=map.duplicate(true)
        for row in narrow:
            row.resize(9)
        var boards:Array=[null,42,[],short_row,scalar_row,invalid_tile,narrow]
        for board in boards:
            var bad:Dictionary=state.duplicate(true)
            bad["terrain"]=board
            var before:Dictionary=bad.duplicate(true)
            assert(Visibility.visible_cells(bad,side).is_empty())
            assert(Visibility.explored_cells(bad,side).is_empty())
            assert(Visibility.last_known_contacts(bad,side).is_empty())
            var refreshed:Dictionary=Visibility.update_exploration(bad)
            assert(refreshed["explored"]=={"0":[],"1":[]} and refreshed["contacts"]=={"0":{},"1":{}})
            var observation:Dictionary=Visibility.observed_state(bad,side)
            assert(observation["terrain"].is_empty() and observation["camps"].is_empty())
            assert(observation["units"].size()==1 and observation["units"][0]["id"]=="own")
            assert(not observation.has("explored") and not observation.has("contacts") and bad==before)
        var missing:Dictionary=state.duplicate(true)
        missing.erase("terrain")
        assert(Visibility.observed_state(missing,side)["terrain"].is_empty())
        assert(Visibility.explored_cells(missing,side).is_empty() and Visibility.last_known_contacts(missing,side).is_empty())
        var cleared:Dictionary=Visibility.update_exploration(missing)
        assert(cleared["explored"]=={"0":[],"1":[]} and cleared["contacts"]=={"0":{},"1":{}})
        var unsupported:Dictionary=state.duplicate(true)
        unsupported["terrain"]=narrow
        unsupported["fog_enabled"]=false
        assert(Camps.public_entries(unsupported).is_empty())
        assert(Visibility.observed_state(unsupported,side)["camps"].is_empty())
        var zero:Dictionary=state.duplicate(true)
        zero["units"][0]["hp"]=0
        zero["camps"]=[]
        assert(Visibility.visible_cells(zero,side).is_empty())
        assert(Visibility.explored_cells(zero,side).has(own_cell))
        assert(Visibility.last_known_contacts(zero,side)=={"enemy":enemy_cell})
        var retained:Dictionary=Visibility.update_exploration(zero)
        assert(retained["explored"][str(side)].has(own_cell) and retained["contacts"][str(side)]=={"enemy":enemy_cell})
        var known:Dictionary=Visibility.observed_state(zero,side)
        assert(known["terrain"].size()==8 and known["terrain"][own_cell.y][own_cell.x]=="plain")
        assert(known["terrain"][0][0]=="water" and known["units"].size()==1)
    print("PASS camp invalid public terrain: 16 malformed fog boards, stale intel rejection, unsupported dimensions and legal zero sight")

# The former deployment quote appended a hypothetical structure and
# called the complete validator again. Retain that reference in the test
# and compare every combination of faction limits and occupied cells.
func _check_local_deployment_slots(map:Array,profile:Dictionary)->void:
    var cells:Array=[
        [Vector2i(1,1),Vector2i(2,2),Vector2i(3,2),Vector2i(1,3)],
        [Vector2i(8,1),Vector2i(7,2),Vector2i(6,2),Vector2i(8,3)]]
    var rules:Dictionary={"construction":{
        "defensivo":profile.duplicate(true),
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":5},
        "medico":{"cost":60,"hp":5}},
        "medical":{"medical_hp":2,"medical_cost":40}}
    var checked:=0
    var accepted:=0
    for side in [0,1]:
        for fog in [false,true]:
            for configured in [false,true]:
                var state:Dictionary=Session.start([
                    Roles.make_unit("builder",side,cells[side][3],"engineer"),
                    Roles.make_unit("opponent",1-side,Vector2i(8 if side==0 else 1,6),"line")
                ],map,side,fog,true,true,true)
                if configured:
                    var setup:Dictionary=Session.configure_camps(state,rules)
                    assert(setup["valid"])
                    state=setup["state"]
                state["economy"]["credits"][side]=1000
                for own_count in range(4):
                    for enemy_count in range(4):
                        var roster:Dictionary=state.duplicate(true)
                        roster["camps"]=[]
                        for owner in [side,1-side]:
                            for index in range(own_count if owner==side else enemy_count):
                                roster["camps"].append({"kind":"defensivo","owner":owner,
                                    "pos":cells[owner][index],"hp":profile["hp"],"max_hp":profile["hp"],"vision":0})
                        assert(Camps.valid(roster))
                        for location in [cells[side][3],cells[side][0],cells[1-side][0],
                            Vector2i(2 if side==0 else 7,1)]:
                            var trial:Dictionary=roster.duplicate(true)
                            trial["units"][0]["pos"]=location
                            if fog:
                                trial=Visibility.update_exploration(trial)
                            var frozen:Dictionary=trial.duplicate(true)
                            var projected:Dictionary=trial.duplicate(false)
                            var proposed:Array=trial["camps"].duplicate(false)
                            proposed.append({"kind":"defensivo","owner":side,"pos":location,
                                "hp":profile["hp"],"max_hp":profile["hp"],"vision":0})
                            projected["camps"]=proposed
                            var expected:bool=Camps.valid(projected)
                            var actual:Dictionary=Camps.deployment_quote(trial,"builder","defensivo",profile)
                            assert(actual["valid"]==expected)
                            var order:Dictionary=Session.deploy_camp(trial,"builder","defensivo",profile)
                            assert(order["valid"]==expected and trial==frozen)
                            if expected:
                                assert(order["state"]["camps"]==proposed and Camps.valid(order["state"]))
                                assert(order["state"]["economy"]["credits"][side]==1000-profile["cost"])
                                assert(order["state"]["units"][0]["acted"])
                                assert(Codec.decode(Codec.encode(order["state"]))==order["state"])
                                accepted+=1
                            else:
                                assert(actual=={"valid":false} and order["state"]==frozen)
                            checked+=1
    assert(checked==512 and accepted>0 and accepted<checked)
    print("PASS camp local deployment slot: 512 exact projected-valid comparisons, mirrored caps, occupied/reserved cells and save parity")
