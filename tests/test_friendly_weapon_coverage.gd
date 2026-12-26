extends SceneTree

const Hints = preload("res://scripts/core/TacticalHints.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Camps = preload("res://scripts/core/CampTactics.gd")
const BattleActions = preload("res://scripts/core/BattleActions.gd")
const Roster = preload("res://scripts/core/UnitRosterContract.gd")
const TerrainTactics = preload("res://scripts/core/TerrainTactics.gd")
const FogMovement = preload("res://scripts/core/FogMovement.gd")

func _initialize() -> void:
    # Artillery attacks from 2 to 4 cells, not adjacent cells. Movement and
    # fire areas are different calculations, both read-only.
    var battery: Dictionary = Roles.make_unit("A",0,Vector2i(1,2),"spg")
    var target: Dictionary = Roles.make_unit("X",1,Vector2i(4,2),"scout")
    var battle: Dictionary = Session.start([battery,target],Scenarios.terrain(0),0,false,false,false,false)
    var baseline: Dictionary = battle.duplicate(true)
    var possible: Dictionary = Hints.friendly_weapon_coverage(battle,"A")
    var legal: Dictionary = Hints.for_unit(battle,"A")
    assert(possible.has(Vector2i(4,2)))
    assert(possible.has(Vector2i(5,2)))
    assert(possible.has(Vector2i(2,2))) # Can reposition to fire from >=2 cells away.
    assert(possible.has(Vector2i(6,2))) # Move 1 then fire 4, beyond static range.
    assert(legal["attacks"].has(Vector2i(4,2)))
    assert(not legal["attacks"].has(Vector2i(5,2))) # empty coverage != legal attack.
    assert(legal["moves"].has(Vector2i(2,2)))
    assert(battle == baseline)

    # Domain restrictions matter. A surface-only weapon cannot attack open
    # water without naval/air targeting; naval-only weapons cannot hit land.
    var basin: Dictionary = Session.start([
        Roles.make_unit("A",0,Vector2i(1,3),"spg"),
        Roles.make_unit("X",1,Vector2i(8,3),"scout")
    ],Scenarios.terrain(2),0,false,false,false,false)
    var dry_weapon: Dictionary = Hints.friendly_weapon_coverage(basin,"A")
    assert(dry_weapon.has(Vector2i(4,2))) # bridge tile.
    assert(not dry_weapon.has(Vector2i(4,3))) # water, only ground targets.
    var anti_air: Dictionary = Session.start([
        Roles.make_unit("A",0,Vector2i(1,3),"mobile_aa"),
        Roles.make_unit("X",1,Vector2i(8,3),"scout")
    ],Scenarios.terrain(2),0,false,false,false,false)
    var aa_weapon: Dictionary = Hints.friendly_weapon_coverage(anti_air,"A")
    assert(aa_weapon.has(Vector2i(4,3))) # aircraft over water can be hit.
    var sea: Dictionary = Session.start([
        Roles.make_unit("A",0,Vector2i(0,0),"missile_boat"),
        Roles.make_unit("X",1,Vector2i(9,0),"patrol")
    ],Scenarios.terrain(3),0,false,false,false,false)
    var boat: Dictionary = Hints.friendly_weapon_coverage(sea,"A")
    assert(boat.has(Vector2i(1,0)))
    assert(not boat.has(Vector2i(0,2)))

    # No theoretical warning for non-combat units, spent weapons or a
    # completed turn. Moving does not remove the ability to attack.
    var unarmed: Dictionary = Session.start([
        Roles.make_unit("A",0,Vector2i(1,2),"uav_recon"),
        Roles.make_unit("X",1,Vector2i(8,2),"scout")
    ],Scenarios.terrain(0),0,false,false,false,false)
    assert(Hints.friendly_weapon_coverage(unarmed,"A").is_empty())
    var depleted: Dictionary = battle.duplicate(true)
    depleted["units"][0]["ammo"] = 0
    depleted["units"][0]["fuel"] = Logistics.fuel_capacity("spg")
    assert(Hints.friendly_weapon_coverage(depleted,"A").is_empty())
    depleted = battle.duplicate(true)
    depleted["units"][0]["acted"] = true
    assert(Hints.friendly_weapon_coverage(depleted,"A").is_empty())
    depleted = battle.duplicate(true)
    depleted["units"][0]["moved"] = true
    assert(not Hints.friendly_weapon_coverage(depleted,"A").is_empty())
    depleted = battle.duplicate(true)
    depleted["winner"] = 0
    assert(Hints.friendly_weapon_coverage(depleted,"A").is_empty())
    assert(Hints.friendly_weapon_coverage(battle,"X").is_empty())
    assert(Hints.friendly_weapon_coverage(battle,"not-a-unit").is_empty())

    # Fog: only terrain already visible to the owner is displayed. Unknown
    # enemy units, even on otherwise reachable tiles, are never exposed.
    var fog: Dictionary = Session.start([
        battery, Roles.make_unit("Y",1,Vector2i(8,2),"scout")
    ],Scenarios.terrain(0),0,true,false,false,false)
    var hidden: Dictionary = Hints.friendly_weapon_coverage(fog,"A")
    assert(hidden.has(Vector2i(4,2)))
    assert(not hidden.has(Vector2i(5,2))) # out of unit vision 3.
    for cell in hidden:
        assert(Visibility.visible_cells(fog,0).has(cell))
    assert(fog["units"][1]["pos"] == Vector2i(8,2))
    _check_public_phase_authority()
    _check_movement_only_coverage()
    _check_layer_occupancy_index()
    _check_layered_attack_options()
    _check_lazy_combat_observation()
    _check_weapon_footprint_order_and_benchmark()
    _check_summary_coverage_witness()
    _check_shared_summary_sight_benchmark()
    print("PASS own weapon ranges: min/max artillery, blue movement, red legal attacks, land/naval/air, ammo and fog")
    quit(0)

# Do not advertise blue/red/orange orders when the public phase or board
# cannot be played. No hidden stock or enemy position is used for denial.
func _check_public_phase_authority()->void:
    var terrain:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    var checks:=0
    for side in [0,1]:
        for fog in [false,true]:
            var state:Dictionary=Session.start([
                Roles.make_unit("own",side,Vector2i(3,2),"line"),
                Roles.make_unit("enemy",1-side,Vector2i(4,2),"line")
            ],terrain,side,fog)
            var expected:Dictionary=Hints.for_unit(state,"own")
            var footprint:Dictionary=Hints.friendly_weapon_coverage(state,"own")
            assert(not expected["moves"].is_empty() and expected["attacks"].has(Vector2i(4,2)))
            assert(footprint.has(Vector2i(4,2)))
            var cases:Array=[]
            for spec in [["faction",str(side)],["faction",float(side)],["faction",null],["faction",2],
                ["winner","-1"],["winner",-1.0],["winner",null],["opening",null]]:
                var bad:Dictionary=state.duplicate(true)
                bad[spec[0]]=spec[1]
                cases.append(bad)
            var ragged:Array=terrain.duplicate(true)
            ragged[2].resize(3)
            var bad_tile:Array=terrain.duplicate(true)
            bad_tile[2][3]="invalid"
            var unsupported:Array=terrain.duplicate(true)
            unsupported.resize(7)
            for board in [null,42,[],ragged,bad_tile,unsupported]:
                var bad:Dictionary=state.duplicate(true)
                bad["terrain"]=board
                cases.append(bad)
            for field in ["faction","terrain"]:
                var bad:Dictionary=state.duplicate(true)
                bad.erase(field)
                cases.append(bad)
            assert(cases.size()==16)
            for bad in cases:
                var before:Dictionary=bad.duplicate(true)
                assert(Hints.for_unit(bad,"own")=={"moves":{},"attacks":{}})
                assert(Hints.friendly_weapon_coverage(bad,"own").is_empty())
                assert(Hints.friendly_ranges(bad, "own") == {"moves": {}, "attacks": {}, "coverage": {}})
                for viewer in [side,1-side]:
                    assert(Hints.unit_summary(bad,"own",viewer)==_summary_separate_sight_reference(bad,"own",viewer))
                assert(not Session.move(bad,"own",Vector2i(3,3))["valid"])
                assert(not Session.attack(bad,"own","enemy")["valid"])
                assert(bad==before)
                checks+=1
            assert(Hints.for_unit(state,"own")==expected)
            assert(Hints.friendly_weapon_coverage(state,"own")==footprint)
    assert(checks==64)
    print("PASS public HUD phase authority: 64 malformed phases/boards, mirrored fog and action parity")

# Independent reference: the previous public flow always requested full
# move+exchange hints before building the weapon footprint. Iterate every
# map tile for each endpoint rather than the optimized diamond helper.
func _coverage_reference(state:Dictionary,unit:Dictionary)->Dictionary:
    var origins:Array[Vector2i]=[unit["pos"]]
    if Turns.can_move(unit,state["faction"]):
        for cell in Hints.for_unit(state,unit["id"])["moves"]:
            origins.append(cell)
    var fogged:bool=Visibility.enabled(state)
    var visible:Dictionary=Visibility.visible_cells(state,state["faction"]) if fogged else {}
    var terrain:Array=state["terrain"]
    var size:Vector2i=Rules.map_size(terrain)
    var targets:Array=Domains.targets(unit)
    var result:Dictionary={}
    for y in range(size.y):
        for x in range(size.x):
            var cell:=Vector2i(x,y)
            if fogged and not visible.has(cell):
                continue
            if Domains.AIR not in targets and (Domains.NAVAL not in targets or terrain[y][x]!="water") and (Domains.GROUND not in targets or terrain[y][x]=="water"):
                continue
            for origin in origins:
                var distance:int=absi(origin.x-x)+absi(origin.y-y)
                if distance>=unit["attack_min_range"] and distance<=unit["attack_range"]:
                    result[cell]=true
                    break
    return result

func _check_movement_only_coverage()->void:
    var checked:=0
    for side in [0,1]:
        var direction:=1 if side==0 else -1
        for fogged in [false,true]:
            for modern in [false,true]:
                for scenario in [0,1,2,3]:
                    for role in ["line","spg","mobile_aa","attack_heli","missile_boat"]:
                        if role=="missile_boat" and scenario!=3:
                            continue
                        var origin:=Vector2i(1 if side==0 else 8,0 if role=="missile_boat" else 3)
                        var friend_pos:=origin+Vector2i(direction,0)
                        var enemy_pos:=origin+Vector2i(direction*2,0)
                        var enemy_role:="patrol" if role=="missile_boat" else ("uav_recon" if role=="mobile_aa" else "line")
                        var friend_role:="patrol" if role=="missile_boat" else "line"
                        var map:Array=Scenarios.terrain(scenario)
                        var state:Dictionary=Session.start([
                            Roles.make_unit("own",side,origin,role),
                            Roles.make_unit("friend",side,friend_pos,friend_role),
                            Roles.make_unit("enemy",1-side,enemy_pos,enemy_role)
                        ],map,side,fogged,false,true,modern)
                        for moved in [false,true]:
                            var trial:Dictionary=state.duplicate(true)
                            trial["units"][0]["moved"]=moved
                            var unit:Dictionary=trial["units"][0]
                            var before:Dictionary=trial.duplicate(true)
                            var legal:Dictionary=Hints.for_unit(trial,"own")
                            var visible:Dictionary=Visibility.visible_cells(trial,side) if fogged else {}
                            var projection:Dictionary=Hints._unit_hints(trial,"own",side,fogged,visible,false)
                            assert(projection["moves"]==legal["moves"] and projection["moves"].keys()==legal["moves"].keys())
                            assert(projection["attacks"].is_empty())
                            var expected:Dictionary=_coverage_reference(trial,unit)
                            var actual:Dictionary=Hints.friendly_weapon_coverage(trial,"own")
                            assert(actual==expected and not actual.is_empty())
                            assert(Hints.for_unit(trial,"own")==legal and trial==before)
                            actual.clear()
                            assert(Hints.friendly_weapon_coverage(trial,"own")==expected)
                            checked+=1
    assert(checked==272)
    print("PASS HUD movement-only coverage: 272 exact projections, separate combat hints, layered domains and fog parity")

# Frozen pre-index HUD validation. Preserve the entire preview and order.
func _old_unit_hints(state:Dictionary,unit_id:String,faction:int,fogged:bool,visible:Dictionary,include_attacks:bool) -> Dictionary:
    var empty:Dictionary={"moves":{},"attacks":{}}
    var units:Array=state["units"]
    # Nonempty sight proves the board valid. Otherwise validate explicitly,
    # including the legal no-fog and zero-sight paths, before any preview.
    if visible.is_empty() and not Rules.valid_terrain(state["terrain"]):
        return empty
    var unit: Dictionary = {}
    var occupied_by_layer: Dictionary = {}
    var ids := {}
    for candidate in units:
        if not (candidate is Dictionary):
            return empty
        var candidate_id = candidate.get("id", null)
        if not (candidate_id is String) or candidate_id.is_empty() or ids.has(candidate_id):
            return empty
        ids[candidate_id] = true
        if int(candidate.get("hp", 0)) <= 0:
            continue
        var location = candidate.get("pos", null)
        if not (location is Vector2i) or not Rules.inside(location,state.get("terrain",[])):
            return empty
        if Domains.domain(candidate).is_empty():
            return empty
        if not fogged or int(candidate.get("faction", -1)) == faction or visible.has(location):
            var layer: String = Domains.layer(candidate)
            if not occupied_by_layer.has(layer):
                occupied_by_layer[layer] = []
            if location in occupied_by_layer[layer]:
                return empty
            occupied_by_layer[layer].append(location)
        if candidate_id == unit_id:
            unit = candidate
    if unit.is_empty() or not Turns.can_act(unit, faction):
        return empty
    var origin: Vector2i = unit["pos"]
    var blockers: Array[Vector2i] = []
    var transit_only: Array[Vector2i] = []
    for candidate in units:
        if int(candidate.get("hp", 0)) <= 0 or str(candidate.get("id", "")) == unit_id or Domains.layer(candidate) != Domains.layer(unit):
            continue
        if fogged and int(candidate.get("faction", -1)) != faction and not visible.has(candidate["pos"]):
            continue
        if int(candidate.get("faction", -1)) == faction:
            transit_only.append(candidate["pos"])
        else:
            blockers.append(candidate["pos"])
    var moves: Dictionary = {}
    if Turns.can_move(unit, faction):
        moves = Rules.reachable(origin, Logistics.movement_budget(unit), state["terrain"], blockers, Domains.domain(unit), Logistics.road_fast(unit), transit_only, Weather.from_state(state), Weather.traction(unit))
        moves.erase(origin)
    if fogged:
        for cell in moves.keys():
            if not visible.has(cell):
                moves.erase(cell)
    var attacks: Dictionary = {}
    if not include_attacks or not Logistics.can_fire(unit):
        return {"moves": moves, "attacks": attacks}
    # Match Session.attack on malformed camp authority; keep legal movement
    # hints and the no-camp fast path unchanged.
    if (state.has("camps") or state.has(Camps.RULES_FIELD)) and not Camps.valid(state):
        return {"moves": moves, "attacks": attacks}
    var observed: Dictionary=Visibility.observed_state(state,faction)
    # A malformed objective collection cannot supply combat previews.
    if observed.is_empty():
        return {"moves":moves,"attacks":attacks}
    for enemy in units:
        if int(enemy.get("hp", 0)) <= 0 or int(enemy.get("faction", -1)) == faction:
            continue
        var enemy_pos: Vector2i = enemy["pos"]
        if fogged and not visible.has(enemy_pos):
            continue
        if not Turns.in_attack_range(unit, enemy):
            continue
        var result: Dictionary = BattleActions.public_preview_exchange(unit, enemy, state["terrain"],state.get("economy",{}),observed["units"],observed.get("camps",[]))
        if result.get("valid", false):
            attacks[enemy_pos] = {
                "id": str(enemy["id"]), "damage": int(result["damage"]),
                "counter_damage": int(result["counter_damage"]),
                "terrain_attack_bonus":int(result["terrain_attack_bonus"]),
                "terrain_defense_cover":int(result["terrain_defense_cover"]),
                "flanked":bool(result["flanked"]),
                "defeated": bool(result["defeated"])
            }
    return {"moves": moves, "attacks": attacks}

func _check_layer_occupancy_index()->void:
    var checked:=0
    var measured:=0
    for spec in [[Vector2i(10,8),48],[Vector2i(24,18),128],[Vector2i(40,30),256]]:
        var size:Vector2i=spec[0]
        var count:int=spec[1]
        var map:Array=Scenarios.terrain(0,size)
        var old_samples:Array[float]=[]
        var new_samples:Array[float]=[]
        for side in [0,1]:
            var origin:=Vector2i(2 if side==0 else size.x-3,2)
            var neighbor:=origin+Vector2i(1 if side==0 else -1,0)
            var hidden:=Vector2i(size.x-1 if side==0 else 0,size.y-1)
            var army:Array=[
                Roles.make_unit("own",side,origin,"tank"),
                Roles.make_unit("air",side,origin,"fighter"),
                Roles.make_unit("enemy",1-side,neighbor,"line"),
                Roles.make_unit("remote",1-side,hidden,"line")]
            for y in range(size.y):
                for x in range(size.x):
                    var cell:=Vector2i(x,y)
                    if cell in [origin,neighbor,hidden]:
                        continue
                    if army.size()>=count:
                        break
                    army.append(Roles.make_unit("filler-%d" % army.size(),1-side,cell,"line"))
                if army.size()>=count:
                    break
            assert(army.size()==count)
            for fogged in [false,true]:
                var base:Dictionary=Session.start(army,map,side,fogged,false,false,true)
                assert(not fogged or not Visibility.visible_cells(base,side).has(hidden))
                for variant in range(7):
                    var state:Dictionary=base.duplicate(true)
                    match variant:
                        1: state["units"][1]["domain"]="ground"
                        2: state["units"][2]["pos"]=origin
                        3:
                            state["units"][3]["pos"]=neighbor
                            state["units"][3]["hp"]=0
                        4:
                            state["units"][3]["pos"]=neighbor
                        5:
                            state["units"][3]["id"]="enemy"
                        6:
                            state["units"][4]["pos"]=hidden
                    for reverse in [false,true]:
                        var trial:Dictionary=state.duplicate(true)
                        if reverse:
                            trial["units"].reverse()
                        var frozen:Dictionary=trial.duplicate(true)
                        var visible:Dictionary=Visibility.visible_cells(trial,side) if fogged else {}
                        for include_attacks in [false,true]:
                            var expected:Dictionary=_old_unit_hints(trial,"own",side,fogged,visible,include_attacks)
                            var actual:Dictionary=Hints._unit_hints(trial,"own",side,fogged,visible,include_attacks)
                            assert(actual==expected and actual["moves"].keys()==expected["moves"].keys() and actual["attacks"].keys()==expected["attacks"].keys())
                            assert(trial==frozen)
                            checked+=1
                var sight:Dictionary=Visibility.visible_cells(base,side) if fogged else {}
                var baseline:Dictionary=base.duplicate(true)
                var bill:Dictionary=_old_unit_hints(base,"own",side,fogged,sight,false)
                for sample in range(18):
                    var old_total:=0
                    var new_total:=0
                    var order:Array=[false,true,true,false] if sample%2==0 else [true,false,false,true]
                    for indexed in order:
                        var began:int=Time.get_ticks_usec()
                        var result:Dictionary=Hints._unit_hints(base,"own",side,fogged,sight,false) if indexed else _old_unit_hints(base,"own",side,fogged,sight,false)
                        var elapsed:int=Time.get_ticks_usec()-began
                        assert(result==bill and result["moves"].keys()==bill["moves"].keys())
                        if indexed:
                            new_total+=elapsed
                        else:
                            old_total+=elapsed
                    old_samples.append(float(old_total)/2.0)
                    new_samples.append(float(new_total)/2.0)
                    measured+=1
                assert(base==baseline)
        old_samples.sort()
        new_samples.sort()
        assert(old_samples.size()==72 and new_samples.size()==72)
        print("HUD_LAYER_AB "+JSON.stringify({"map":"%dx%d" % [size.x,size.y],
            "units":count,"samples":72,"order":"ABBA/BAAB",
            "reference_median_us":(old_samples[35]+old_samples[36])/2.0,
            "indexed_median_us":(new_samples[35]+new_samples[36])/2.0,
            "reference_p95_us":old_samples[68],"indexed_p95_us":new_samples[68]}))
    assert(checked==336 and measured==216)
    print("PASS HUD indexed layer occupancy: 336 exact ordered projections, 216 paired samples, dense rosters and fog parity")

# Both occupants are independently legitimate targets, not substitute
# profiles. Preserve the legacy cell preview while exposing the other ID.
func _check_layered_attack_options()->void:
    var checked:=0
    var legal_shots:=0
    for side in [0,1]:
        var dx:int=1 if side==0 else -1
        for role in ["fighter","mobile_aa","tank","patrol","corvette","frigate","destroyer"]:
            var naval:bool=role in ["patrol","corvette","frigate","destroyer"]
            var origin:=Vector2i(3 if side==0 else 6,0 if naval else 3)
            var cell:=origin+Vector2i(dx*(2 if role=="destroyer" else 1),0)
            var surface_role:="patrol" if naval else "line"
            var map:Array=Scenarios.terrain(3 if naval else 0)
            for fog in [false,true]:
                for reverse in [false,true]:
                    var state:Dictionary=Session.start([
                        Roles.make_unit("attacker",side,origin,role),
                        Roles.make_unit("surface",1-side,cell,surface_role),
                        Roles.make_unit("air",1-side,cell,"fighter")
                    ],map,side,fog,false,false,true)
                    if reverse:
                        state["units"].reverse()
                    var original:Dictionary=state.duplicate(true)
                    var expected:Dictionary={}
                    for uid in ["air","surface"]:
                        var hit:Dictionary=Session.attack(state,"attacker",uid)
                        if hit.get("valid",false):
                            expected[uid]=true
                            legal_shots+=1
                    var options:Dictionary=Hints.attack_options(state,"attacker",cell)
                    var expected_count:int=1 if role in ["mobile_aa","tank"] else 2
                    assert(options.keys()==expected.keys() and options.size()==expected_count)
                    var legacy:Dictionary=Hints.for_unit(state,"attacker")
                    assert(options[legacy["attacks"][cell]["id"]]==legacy["attacks"][cell])
                    for uid in options:
                        assert(options[uid]["id"]==uid and options[uid]["damage"]>0)
                        var alternate:Dictionary=state.duplicate(true)
                        # Freeze private opponent resources in the projected
                        # preview: ammunition must not change public options.
                        for unit in alternate["units"]:
                            if unit["faction"]!=side and unit.has("ammo"):
                                unit["ammo"]=0
                        assert(Hints.attack_options(alternate,"attacker",cell)==options)
                    var reordered:Dictionary=state.duplicate(true)
                    reordered["units"].reverse()
                    var other:Dictionary=Hints.attack_options(reordered,"attacker",cell)
                    assert(other==options and other.keys()==options.keys())
                    var detached:Dictionary=Hints.attack_options(state,"attacker",cell)
                    detached[detached.keys()[0]]["damage"]=-999
                    assert(Hints.attack_options(state,"attacker",cell)==options and state==original)
                    assert(Hints.attack_options(state,"missing",cell).is_empty())
                    assert(Hints.attack_options(state,"attacker",Vector2i(-1,-1)).is_empty())
                    assert(Hints.attack_options(state,"attacker",origin).is_empty())
                    var stale:Dictionary=state.duplicate(true)
                    for unit in stale["units"]:
                        if unit["id"]=="attacker":
                            unit["acted"]=true
                    assert(Hints.attack_options(stale,"attacker",cell).is_empty())
                    stale=state.duplicate(true)
                    stale["winner"]=side
                    assert(Hints.attack_options(stale,"attacker",cell).is_empty())
                    stale=state.duplicate(true)
                    for unit in stale["units"]:
                        if unit["id"]=="air":
                            unit["hp"]=0
                    var remaining:Dictionary=Hints.attack_options(stale,"attacker",cell)
                    assert(not remaining.has("air"))
                    assert(remaining.has("surface")==expected.has("surface"))
                    checked+=1
    assert(checked==56 and legal_shots==96)
    print("PASS layered enemy attack options: 56 ordered public projections, 96 legal attacks, private stock and stale target denial")

# Frozen exact pre-optimization implementation, including all authority guards.
func _eager_observation_reference(state:Dictionary,unit_id:String,faction:int,fogged:bool,visible:Dictionary,include_attacks:bool,target_cell:Variant=null) -> Dictionary:
    var empty:Dictionary={"moves":{},"attacks":{}}
    var units:Array=state["units"]
    # Nonempty sight proves the board valid. Otherwise validate explicitly,
    # including the legal no-fog and zero-sight paths, before any preview.
    if visible.is_empty() and not Rules.valid_terrain(state["terrain"]):
        return empty
    var unit: Dictionary = {}
    var occupied_by_layer: Dictionary = {}
    var ids := {}
    for candidate in units:
        if not (candidate is Dictionary):
            return empty
        var candidate_id = candidate.get("id", null)
        if not (candidate_id is String) or candidate_id.is_empty() or ids.has(candidate_id):
            return empty
        ids[candidate_id] = true
        if int(candidate.get("hp", 0)) <= 0:
            continue
        var location = candidate.get("pos", null)
        if not (location is Vector2i) or not Rules.inside(location,state.get("terrain",[])):
            return empty
        if Domains.domain(candidate).is_empty():
            return empty
        if not fogged or int(candidate.get("faction", -1)) == faction or visible.has(location):
            # One key per visible physical layer and cell. Never add
            # hidden hostile positions to the public occupancy index.
            var key:=Vector3i(location.x,location.y,1 if Domains.layer(candidate)==Domains.AIR else 0)
            if occupied_by_layer.has(key):
                return empty
            occupied_by_layer[key]=true
        if candidate_id == unit_id:
            unit = candidate
    if unit.is_empty() or not Turns.can_act(unit, faction):
        return empty
    var origin: Vector2i = unit["pos"]
    var moves: Dictionary = {}
    # A request for one attack cell never needs a movement projection.
    if target_cell==null:
        var blockers: Array[Vector2i] = []
        var transit_only: Array[Vector2i] = []
        for candidate in units:
            if int(candidate.get("hp", 0)) <= 0 or str(candidate.get("id", "")) == unit_id or Domains.layer(candidate) != Domains.layer(unit):
                continue
            if fogged and int(candidate.get("faction", -1)) != faction and not visible.has(candidate["pos"]):
                continue
            if int(candidate.get("faction", -1)) == faction:
                transit_only.append(candidate["pos"])
            else:
                blockers.append(candidate["pos"])
        if Turns.can_move(unit, faction):
            if fogged:
                # F1 (#1857): in fog the movement hint is the same public
                # projection BattleSession.move accepts (visible plus explored
                # terrain, hidden units never shape it).
                moves = FogMovement.public_moves(state, unit, faction, visible, Visibility.explored_from(state, faction, visible))
            else:
                moves = Rules.reachable(origin, Logistics.movement_budget(unit), state["terrain"], blockers, Domains.domain(unit), Logistics.road_fast(unit), transit_only, Weather.from_state(state), Weather.traction(unit))
                moves.erase(origin)
    elif not Rules.inside(target_cell,state["terrain"]) or (fogged and not visible.has(target_cell)):
        return empty
    var attacks: Dictionary = {}
    if not include_attacks or not Logistics.can_fire(unit):
        return {"moves": moves, "attacks": attacks}
    # Match Session.attack on malformed camp authority; keep legal movement
    # hints and the no-camp fast path unchanged.
    if (state.has("camps") or state.has(Camps.RULES_FIELD)) and not Camps.valid(state):
        return {"moves": moves, "attacks": attacks}
    var observed: Dictionary=Visibility.observed_state(state,faction)
    # A malformed objective collection cannot supply combat previews.
    if observed.is_empty():
        return {"moves":moves,"attacks":attacks}
    for enemy in units:
        if int(enemy.get("hp", 0)) <= 0 or int(enemy.get("faction", -1)) == faction:
            continue
        var enemy_pos: Vector2i = enemy["pos"]
        if target_cell!=null and enemy_pos!=target_cell:
            continue
        if fogged and not visible.has(enemy_pos):
            continue
        if not Turns.in_attack_range(unit, enemy):
            continue
        var result: Dictionary = BattleActions.public_preview_exchange(unit, enemy, state["terrain"],state.get("economy",{}),observed["units"],observed.get("camps",[]))
        if result.get("valid", false):
            var key:Variant=enemy_pos if target_cell==null else enemy["id"]
            attacks[key] = {
                "id": str(enemy["id"]), "damage": int(result["damage"]),
                "counter_damage": int(result["counter_damage"]),
                "terrain_attack_bonus":int(result["terrain_attack_bonus"]),
                "terrain_defense_cover":int(result["terrain_defense_cover"]),
                "flanked":bool(result["flanked"]),
                "defeated": bool(result["defeated"])
            }
    return {"moves": moves, "attacks": attacks}

func _check_lazy_combat_observation()->void:
    var checked:=0
    var measured:=0
    for spec in [[Vector2i(10,8),48],[Vector2i(24,18),128],[Vector2i(40,30),256]]:
        var size:Vector2i=spec[0]
        var count:int=spec[1]
        var map:Array=[]
        for y in range(size.y):
            var row:Array=[]
            row.resize(size.x)
            row.fill("plain")
            map.append(row)
        var old_empty:Array[float]=[]
        var new_empty:Array[float]=[]
        var old_hit:Array[float]=[]
        var new_hit:Array[float]=[]
        for side in [0,1]:
            var origin:=Vector2i(2 if side==0 else size.x-3,2)
            var cell:=origin+Vector2i(1 if side==0 else -1,0)
            var remote:=Vector2i(size.x-1 if side==0 else 0,size.y-1)
            var remote_air:=remote+Vector2i(0,-1)
            var army:Array=[Roles.make_unit("own",side,origin,"fighter"),
                Roles.make_unit("surface",1-side,remote,"line"),
                Roles.make_unit("air",1-side,remote_air,"fighter")]
            for y in range(size.y):
                for x in range(size.x):
                    var pos:=Vector2i(x,y)
                    if pos in [remote,remote_air] or absi(pos.x-origin.x)+absi(pos.y-origin.y)<=2:
                        continue
                    if army.size()>=count:
                        break
                    army.append(Roles.make_unit("filler-%d"%army.size(),1-side,pos,"line"))
                if army.size()>=count:
                    break
            assert(army.size()==count)
            for fogged in [false,true]:
                var base:Dictionary=Session.start(army,map,side,fogged,false,false,true)
                assert(base["units"].size()==count)
                for variant in ["empty","both","dead","domain","malformed","reverse"]:
                    var state:Dictionary=base.duplicate(true)
                    for unit in state["units"]:
                        if unit["id"]=="surface" and variant!="empty":
                            unit["pos"]=cell
                            if variant=="dead":
                                unit["hp"]=0
                        if unit["id"]=="air" and variant in ["both","dead","malformed","reverse"]:
                            unit["pos"]=cell
                            if variant=="dead":
                                unit["hp"]=0
                    if variant=="domain":
                        for i in range(state["units"].size()):
                            if state["units"][i]["id"]=="own":
                                state["units"][i]=Roles.make_unit("own",side,origin,"mobile_aa")
                                break
                    if variant=="malformed":
                        state["control"]={"nodes":"invalid"}
                    if variant=="reverse":
                        state["units"].reverse()
                    var frozen:Dictionary=state.duplicate(true)
                    var sight:Dictionary=Visibility.visible_cells(state,side) if fogged else {}
                    for target in [null,cell,remote,Vector2i(-1,-1)]:
                        var expected:Dictionary=_eager_observation_reference(state,"own",side,fogged,sight,true,target)
                        var actual:Dictionary=Hints._unit_hints(state,"own",side,fogged,sight,true,target)
                        assert(actual==expected and actual["moves"].keys()==expected["moves"].keys() and actual["attacks"].keys()==expected["attacks"].keys())
                        if target==null:
                            assert(Hints.for_unit(state,"own")==expected)
                            if variant=="empty":
                                assert(expected["attacks"].is_empty())
                        else:
                            var options:Dictionary=Hints.attack_options(state,"own",target)
                            var keys:Array=expected["attacks"].keys()
                            keys.sort()
                            assert(options==expected["attacks"] and options.keys()==keys)
                        assert(state==frozen)
                        checked+=1
                    if variant in ["empty","both"]:
                        var expected:Dictionary=_eager_observation_reference(state,"own",side,fogged,sight,true,cell)
                        assert(expected["attacks"].size()==(2 if variant=="both" else 0))
                        for sample in range(6):
                            var old_total:=0
                            var new_total:=0
                            var order:Array=[false,true,true,false] if sample%2==0 else [true,false,false,true]
                            for lazy in order:
                                var began:int=Time.get_ticks_usec()
                                var result:Dictionary=Hints._unit_hints(state,"own",side,fogged,sight,true,cell) if lazy else _eager_observation_reference(state,"own",side,fogged,sight,true,cell)
                                var elapsed:int=Time.get_ticks_usec()-began
                                assert(result==expected)
                                if lazy:
                                    new_total+=elapsed
                                else:
                                    old_total+=elapsed
                            if variant=="empty":
                                old_empty.append(float(old_total)/2.0)
                                new_empty.append(float(new_total)/2.0)
                            else:
                                old_hit.append(float(old_total)/2.0)
                                new_hit.append(float(new_total)/2.0)
                            measured+=1
                        assert(state==frozen)
        for mode in ["empty","both"]:
            var old_samples:Array[float]=old_empty if mode=="empty" else old_hit
            var new_samples:Array[float]=new_empty if mode=="empty" else new_hit
            old_samples.sort()
            new_samples.sort()
            assert(old_samples.size()==24 and new_samples.size()==24)
            print("HUD_OBSERVATION_AB "+JSON.stringify({"map":"%dx%d"%[size.x,size.y],"units":count,
                "mode":mode,"samples":24,"order":"ABBA/BAAB",
                "reference_median_us":(old_samples[11]+old_samples[12])/2.0,
                "lazy_median_us":(new_samples[11]+new_samples[12])/2.0,
                "reference_p95_us":old_samples[22],"lazy_p95_us":new_samples[22]}))
    assert(checked==288 and measured==144)
    print("PASS HUD lazy combat observation: 288 exact ordered projections, 144 paired samples, no-target and layered parity")

# Frozen pre-1382 implementation, only function name differs.
func _weapon_footprint_reference(terrain: Array, origins: Array[Vector2i], low: int, high: int, targets: Array, fogged: bool, visible: Dictionary) -> Dictionary:
    var coverage: Dictionary = {}
    var dimensions: Vector2i = Rules.map_size(terrain)
    for origin in origins:
        for dx in range(-high,high+1):
            var vertical: int = high - absi(dx)
            for dy in range(-vertical,vertical+1):
                var distance: int = absi(dx) + absi(dy)
                if distance < low:
                    continue
                var cell: Vector2i = origin + Vector2i(dx,dy)
                if cell.x < 0 or cell.x >= dimensions.x or cell.y < 0 or cell.y >= dimensions.y:
                    continue
                if fogged and not visible.has(cell):
                    continue
                var tile: String = str(terrain[cell.y][cell.x])
                var valid_domain: bool = Domains.AIR in targets
                valid_domain = valid_domain or (Domains.NAVAL in targets and tile == "water")
                valid_domain = valid_domain or (Domains.GROUND in targets and tile != "water")
                if valid_domain:
                    coverage[cell] = true
    return coverage

func _check_weapon_footprint_order_and_benchmark()->void:
    var checked:=0
    var measured:=0
    var target_sets:Array=[[],[Domains.GROUND],[Domains.NAVAL],[Domains.AIR],
        [Domains.GROUND,Domains.NAVAL],[Domains.GROUND,Domains.AIR],
        [Domains.NAVAL,Domains.AIR],[Domains.GROUND,Domains.NAVAL,Domains.AIR]]
    for dimensions in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var map:Array=[]
        var sight:Dictionary={}
        var center:Vector2i=Vector2i(dimensions.x/2,dimensions.y/2)
        for y in range(dimensions.y):
            var row:Array=[]
            for x in range(dimensions.x):
                row.append(["water","plain","forest","road","mountain"][(x*7+y*3)%5])
                if (x*11+y*5)%4!=0:
                    sight[Vector2i(x,y)]=true
            map.append(row)
        var single:Array[Vector2i]=[center]
        var corner:Array[Vector2i]=[Vector2i.ZERO]
        var dense:Array[Vector2i]=[]
        for y in range(maxi(0,center.y-3),mini(dimensions.y,center.y+4)):
            for x in range(maxi(0,center.x-3),mini(dimensions.x,center.x+4)):
                dense.append(Vector2i(x,y))
        var mixed:Array[Vector2i]=[Vector2i.ZERO,center,Vector2i(dimensions.x-1,dimensions.y-1),
            Vector2i(0,dimensions.y-1),center,Vector2i.ZERO]
        var frozen_map:Array=map.duplicate(true)
        var frozen_sight:Dictionary=sight.duplicate(true)
        for group in [single,corner,dense,mixed]:
            var origins:Array[Vector2i]=[]
            origins.assign(group)
            var frozen_origins:Array[Vector2i]=origins.duplicate()
            for targets in target_sets:
                var frozen_targets:Array=targets.duplicate()
                for fogged in [false,true]:
                    for bounds in [[1,1],[2,4],[1,8],[8,8]]:
                        var expected:Dictionary=_weapon_footprint_reference(map,origins,bounds[0],bounds[1],targets,fogged,sight)
                        var actual:Dictionary=Hints._weapon_footprint(map,origins,bounds[0],bounds[1],targets,fogged,sight)
                        assert(actual==expected and actual.keys()==expected.keys())
                        assert(map==frozen_map and sight==frozen_sight and origins==frozen_origins and targets==frozen_targets)
                        checked+=1
        for mode in ["corner","dense_ground","dense_all_fog"]:
            var origins:Array[Vector2i]=corner if mode=="corner" else dense
            var targets:Array=[Domains.GROUND] if mode!="dense_all_fog" else [Domains.GROUND,Domains.AIR]
            var fogged:bool=mode=="dense_all_fog"
            var high:int=8 if mode=="dense_all_fog" else 4
            var expected:Dictionary=_weapon_footprint_reference(map,origins,2,high,targets,fogged,sight)
            var reference:Array[float]=[]
            var clipped:Array[float]=[]
            for sample in range(12):
                var old_total:=0
                var new_total:=0
                var order:Array=[false,true,true,false] if sample%2==0 else [true,false,false,true]
                for optimized in order:
                    var began:int=Time.get_ticks_usec()
                    var result:Dictionary=Hints._weapon_footprint(map,origins,2,high,targets,fogged,sight) if optimized else _weapon_footprint_reference(map,origins,2,high,targets,fogged,sight)
                    var elapsed:int=Time.get_ticks_usec()-began
                    assert(result==expected and result.keys()==expected.keys())
                    if optimized:
                        new_total+=elapsed
                    else:
                        old_total+=elapsed
                reference.append(float(old_total)/2.0)
                clipped.append(float(new_total)/2.0)
                measured+=1
            reference.sort()
            clipped.sort()
            assert(reference.size()==12 and clipped.size()==12)
            print("HUD_FOOTPRINT_AB "+JSON.stringify({"map":"%dx%d"%[dimensions.x,dimensions.y],
                "mode":mode,"origins":origins.size(),"samples":12,"order":"ABBA/BAAB",
                "reference_median_us":(reference[5]+reference[6])/2.0,
                "clipped_median_us":(clipped[5]+clipped[6])/2.0,
                "reference_p95_us":reference[11],"clipped_p95_us":clipped[11]}))
            assert(map==frozen_map and sight==frozen_sight)
    assert(checked==768 and measured==108)
    print("PASS HUD clipped weapon footprint: 768 exact ordered coverage maps, 108 paired samples, domain and fog parity")

# Frozen full-coverage unit_summary from 8a991068; only the function name
# and qualifications of calls to existing Hints helpers have changed.
func _summary_full_reference(state: Dictionary, unit_id: String, viewer:int=-1) -> String:
    if unit_id.is_empty() or not state.get("units") is Array:
        return "Toca una de tus unidades para ver su alcance."
    if not state.get("faction") is int or state["faction"] not in [0,1]:
        return "Unidad no disponible."
    if viewer==-1:
        viewer=state["faction"]
    if viewer not in [0,1] or not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]):
        return "Unidad no disponible."
    # Selection can outlive the active phase. The presentation viewer,
    # not the side currently taking orders, owns the private stock view.
    var selected:Dictionary={}
    for candidate in state["units"]:
        if not candidate is Dictionary or candidate.get("id")!=unit_id:
            continue
        if not selected.is_empty():
            return "Unidad no disponible."
        selected=candidate
    if selected.is_empty() or not selected.get("faction") is int or selected["faction"] not in [0,1]:
        return "Unidad no disponible."
    if selected["faction"]!=viewer:
        var intel:Dictionary=Hints.inspect_enemy(state,unit_id,viewer)
        return intel["summary"] if intel["valid"] else "Unidad no disponible."
    if not Roster.valid_fields(selected):
        return "Unidad no disponible."
    for unit in [selected]:
        var hints: Dictionary = Hints.for_unit(state, unit_id)
        var availability: String = "Actuó" if bool(unit.get("acted", false)) else ("Movió; puede atacar" if bool(unit.get("moved", false)) else "Disponible")
        var text: String = "%s | Vida %d | Ataque %d | Defensa %d | Movimiento %d | %s | %d destinos / %d objetivos" % [
            unit_id, int(unit.get("hp", 0)), int(unit.get("attack", 0)),
            int(unit.get("defense", 0)), int(unit.get("move_points", 0)),
            availability, hints["moves"].size(), hints["attacks"].size()
        ]
        text += " | Alcance ataque %d-%d" % [int(unit.get("attack_min_range", 1)), int(unit.get("attack_range", 1))]
        text += " | Clima: %s" % Weather.label(Weather.from_state(state))
        var weapon_area: Dictionary = Hints.friendly_weapon_coverage(state,unit_id)
        if not weapon_area.is_empty():
            text += "\nAzul: movimiento legal | Naranja: cobertura del arma tras mover o desde esta casilla | Rojo: objetivo atacable ahora."
        elif int(unit.get("attack",0)) <= 0 or Domains.targets(unit).is_empty():
            text += "\nSin armamento ofensivo."
        elif not Logistics.can_fire(unit):
            text += "\nArma sin munición: no puede disparar."
        elif bool(unit.get("acted",false)):
            text += "\nYa actuó: no puede volver a disparar este turno."
        if unit.has("ammo"):
            var role_key: String = str(unit.get("role", ""))
            text += " | Munición %d/%d" % [int(unit["ammo"]), Logistics.ammo_capacity(role_key)]
            if Logistics.fuel_capacity(role_key) > 0:
                text += " | Combustible %d/%d" % [int(unit["fuel"]), Logistics.fuel_capacity(role_key)]
            else:
                text += " | A pie: no necesita combustible"
            if role_key == "logistics":
                text += " | Carga del camión: munición %d/%d, combustible %d/%d" % [
                    int(unit.get("supply_ammo", Logistics.TRUCK_AMMO_CAP)), Logistics.TRUCK_AMMO_CAP,
                    int(unit.get("supply_fuel", Logistics.TRUCK_FUEL_CAP)), Logistics.TRUCK_FUEL_CAP
                ]
            var warning: String = Logistics.alert(unit)
            if not warning.is_empty():
                text += "\nATENCIÓN: " + warning
            var supply_order: Dictionary = Logistics.quote(state, unit_id)
            if not supply_order.get("valid", false) and (Logistics.ammo_capacity(role_key) > 0 or Logistics.fuel_capacity(role_key) > 0):
                if Logistics.field_air_service_allowed(state, unit):
                    text += "\nRecarga: base aérea o camión logístico cercano sobre terreno plano/carretera."
                elif Domains.domain(unit) == Domains.GROUND:
                    text += "\nRecarga: instalación aliada compatible o camión logístico adyacente."
                else:
                    text += "\nRecarga: instalación aérea o naval compatible."
            if supply_order.get("valid", false):
                var additions: String = "+%d munición" % int(supply_order["ammo"])
                if Logistics.fuel_capacity(role_key) > 0:
                    additions += ", +%d combustible" % int(supply_order["fuel"])
                text += "\nRecarga desde %s: %s (%s)" % [
                    "camión" if str(supply_order["source_kind"]) == "truck" else "base",
                    additions,
                    "sin costo" if int(supply_order["cost"]) == 0 else "-%d créditos" % int(supply_order["cost"])
                ]
                if int(supply_order["cargo_ammo"]) + int(supply_order["cargo_fuel"]) > 0:
                    text += " | Carga camión: +%d munición, +%d combustible" % [
                        int(supply_order["cargo_ammo"]), int(supply_order["cargo_fuel"])
                    ]
        if unit.has("domain") or unit.has("target_domains"):
            text += " | Dominio: %s | Objetivos: %s" % [Domains.names([Domains.domain(unit)]), Domains.names(Domains.targets(unit))]
        if Visibility.enabled(state):
            text += " | Visión %d" % int(unit.get("vision", Visibility.DEFAULT_VISION))
        # The selected own unit is necessarily in the player's sight.
        # In fog we never reveal terrain from another unrevealed coordinate.
        var location = unit.get("pos", null)
        if location is Vector2i and Rules.inside(location,state.get("terrain",[])) and state.get("terrain") is Array:
            var own_faction: int = viewer
            var is_friendly: bool = int(unit.get("faction", -1)) == own_faction
            var visible: bool = not Visibility.enabled(state) or Visibility.visible_cells(state, own_faction).has(location)
            if is_friendly or visible:
                var terrain: Array = state["terrain"]
                if Rules.valid_terrain(terrain):
                    var kind: String = str(terrain[location.y][location.x])
                    var entry_half: int = Rules.entry_cost_half(kind, Domains.domain(unit),
                        Logistics.road_fast(unit),Weather.from_state(state),Weather.traction(unit))
                    if entry_half >= 0:
                        var role: String = Roles.label(str(unit.get("role", ""))) if unit.has("role") else ("Explorador" if int(unit.get("vision", Visibility.DEFAULT_VISION)) >= 5 else "Soldado")
                        var cost_label: String = str(entry_half / 2) if entry_half % 2 == 0 else "%.1f" % (float(entry_half) / 2.0)
                        text += "\nRol: %s | Terreno: %s (entrar cuesta %s) | Cobertura unidad: %d" % [
                            role, Hints.terrain_name(kind), cost_label, int(unit.get("cover", 0))
                        ]
                        if kind == "road" and Logistics.road_fast(unit) and Weather.penalty(Weather.from_state(state),kind,Weather.traction(unit)) == 0:
                            text += " | Vehículo motorizado: 2 casillas por punto en carretera despejada"
                        text += "\n" + TerrainTactics.defensive_description(unit,terrain,state.get("economy",{}))
        if Roles.valid(str(unit.get("role", ""))):
            text += "\n" + Roles.counter_description(str(unit["role"]))
        if not hints["attacks"].is_empty():
            var damages: PackedStringArray = []
            for target in hints["attacks"].values():
                var retaliates: int = int(target.get("counter_damage",0))
                damages.append("%s: -%d%s" % [str(target["id"]), int(target["damage"]),
                    " (posible respuesta hasta -%d propia)" % retaliates if retaliates > 0 else " (sin respuesta prevista)"])
            text += " | Daño estimado " + ", ".join(damages)
        var camp_service:String=Hints.camp_service_summary(state,unit_id,viewer)
        if not camp_service.is_empty():
            text += "\n" + camp_service
        return text
    return "Unidad no disponible."


func _summary_fixture(dimensions:Vector2i,role:String,side:int,fogged:bool,count:int)->Dictionary:
    var naval:bool=role=="missile_boat"
    var map:Array=[]
    for y in range(dimensions.y):
        var row:Array=[]
        row.resize(dimensions.x)
        row.fill("water" if naval else "plain")
        map.append(row)
    var origin:=Vector2i(2 if side==0 else dimensions.x-3,2)
    var army:Array=[Roles.make_unit("own",side,origin,role)]
    var other:Vector2i=Vector2i(dimensions.x-1 if side==0 else 0,dimensions.y-1)
    army.append(Roles.make_unit("enemy",1-side,other,"patrol" if naval else "line"))
    for y in range(dimensions.y):
        for x in range(dimensions.x):
            var cell:=Vector2i(x,y)
            if cell==other or absi(x-origin.x)+absi(y-origin.y)<=2:
                continue
            if army.size()>=count:
                break
            army.append(Roles.make_unit("filler-%d"%army.size(),1-side,cell,"patrol" if naval else "line"))
        if army.size()>=count:
            break
    assert(army.size()==count)
    var result:Dictionary=Session.start(army,map,side,fogged,false,false,true)
    assert(result["units"].size()==count)
    return result

func _check_summary_coverage_witness()->void:
    var checked:=0
    var samples:=0
    for dimensions in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        for side in [0,1]:
            for fogged in [false,true]:
                for role in ["tank","spg","missile_boat","fighter","uav_recon","logistics"]:
                    var base:Dictionary=_summary_fixture(dimensions,role,side,fogged,8)
                    for variant in ["normal","moved","acted","empty_ammo","terminal","inactive"]:
                        var state:Dictionary=base.duplicate(true)
                        var unit:Dictionary=state["units"][0]
                        if variant=="moved":
                            unit["moved"]=true
                        elif variant=="acted":
                            unit["acted"]=true
                        elif variant=="empty_ammo":
                            unit["ammo"]=0
                        elif variant=="terminal":
                            state["winner"]=side
                        elif variant=="inactive":
                            state["faction"]=1-side
                        var baseline:Dictionary=state.duplicate(true)
                        var full:Dictionary=Hints.friendly_weapon_coverage(state,"own")
                        var witness:Dictionary=Hints._friendly_weapon_coverage(state,"own",true)
                        assert(full.is_empty()==witness.is_empty())
                        if not full.is_empty():
                            assert(witness.size()==1 and witness.keys()[0]==full.keys()[0] and witness.values()[0]==true)
                        for viewer in [side,1-side]:
                            assert(Hints.unit_summary(state,"own",viewer)==_summary_full_reference(state,"own",viewer))
                            assert(Hints.unit_summary(state,"own",viewer)==_summary_separate_sight_reference(state,"own",viewer))
                        assert(state==baseline)
                        checked+=1
        # Both plain and fogged dense states; actual summary comparisons,
        # not just the internal first-cell helper.
        var count:int=48 if dimensions.x==10 else (128 if dimensions.x==24 else 256)
        for fogged in [false,true]:
            var state:Dictionary=_summary_fixture(dimensions,"fighter",0,fogged,count)
            var baseline:Dictionary=state.duplicate(true)
            var expected:String=_summary_full_reference(state,"own",0)
            assert(expected.contains("Naranja: cobertura"))
            var old_times:Array[float]=[]
            var new_times:Array[float]=[]
            for sample in range(8):
                var old_total:=0
                var new_total:=0
                var order:Array=[false,true,true,false] if sample%2==0 else [true,false,false,true]
                for optimized in order:
                    var start:int=Time.get_ticks_usec()
                    var actual:String=Hints.unit_summary(state,"own",0) if optimized else _summary_full_reference(state,"own",0)
                    var elapsed:int=Time.get_ticks_usec()-start
                    assert(actual==expected)
                    if optimized:
                        new_total+=elapsed
                    else:
                        old_total+=elapsed
                old_times.append(float(old_total)/2.0)
                new_times.append(float(new_total)/2.0)
                samples+=1
            old_times.sort()
            new_times.sort()
            assert(state==baseline)
            print("HUD_SUMMARY_AB "+JSON.stringify({"map":"%dx%d"%[dimensions.x,dimensions.y],"units":count,
                "fog":fogged,"samples":8,"order":"ABBA/BAAB",
                "reference_median_us":(old_times[3]+old_times[4])/2.0,
                "witness_median_us":(new_times[3]+new_times[4])/2.0,
                "reference_p95_us":old_times[7],"witness_p95_us":new_times[7]}))
    assert(checked==432 and samples==48)
    # A ground-targeting helicopter above open water has no origin
    # witness; moving toward a visible shore can create coverage.
    var fallback_cases:=0
    for side in [0,1]:
        var origin:=Vector2i(2 if side==0 else 7,3)
        var shore:int=6 if side==0 else 3
        var map:Array=[]
        for y in range(8):
            var row:Array=[]
            for x in range(10):
                row.append("plain" if x==shore else "water")
            map.append(row)
        for fogged in [false,true]:
            var base:Dictionary=Session.start([Roles.make_unit("own",side,origin,"attack_heli"),
                Roles.make_unit("enemy",1-side,Vector2i(shore,7),"line")],
                map,side,fogged,false,false,true)
            assert(base["units"].size()==2)
            for moved in [false,true]:
                var state:Dictionary=base.duplicate(true)
                state["units"][0]["moved"]=moved
                var baseline:Dictionary=state.duplicate(true)
                var origins:Array[Vector2i]=[origin]
                var sight:Dictionary=Visibility.visible_cells(state,side) if fogged else {}
                assert(Hints._weapon_footprint(map,origins,1,2,[Domains.GROUND],fogged,sight).is_empty())
                var full:Dictionary=Hints.friendly_weapon_coverage(state,"own")
                var witness:Dictionary=Hints._friendly_weapon_coverage(state,"own",true)
                assert(full.is_empty()==moved and witness.is_empty()==moved)
                if not moved:
                    assert(witness.size()==1 and witness.keys()[0]==full.keys()[0])
                assert(Hints.unit_summary(state,"own",side)==_summary_full_reference(state,"own",side))
                assert(Hints.unit_summary(state,"own",side)==_summary_separate_sight_reference(state,"own",side))
                assert(state==baseline)
                fallback_cases+=1
    assert(fallback_cases==8)
    print("PASS HUD summary coverage witness: 432 exact coverage decisions, 864 identical viewer texts, 48 paired samples")
    print("PASS HUD summary movement fallback: eight mirrored shore cases without origin witness")

# Frozen unit_summary from a1ef6fd1, with only function name and Hints qualifications changed.
func _summary_separate_sight_reference(state: Dictionary, unit_id: String, viewer:int=-1) -> String:
    if unit_id.is_empty() or not state.get("units") is Array:
        return "Toca una de tus unidades para ver su alcance."
    if not state.get("faction") is int or state["faction"] not in [0,1]:
        return "Unidad no disponible."
    if viewer==-1:
        viewer=state["faction"]
    if viewer not in [0,1] or not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]):
        return "Unidad no disponible."
    # Selection can outlive the active phase. The presentation viewer,
    # not the side currently taking orders, owns the private stock view.
    var selected:Dictionary={}
    for candidate in state["units"]:
        if not candidate is Dictionary or candidate.get("id")!=unit_id:
            continue
        if not selected.is_empty():
            return "Unidad no disponible."
        selected=candidate
    if selected.is_empty() or not selected.get("faction") is int or selected["faction"] not in [0,1]:
        return "Unidad no disponible."
    if selected["faction"]!=viewer:
        var intel:Dictionary=Hints.inspect_enemy(state,unit_id,viewer)
        return intel["summary"] if intel["valid"] else "Unidad no disponible."
    if not Roster.valid_fields(selected):
        return "Unidad no disponible."
    for unit in [selected]:
        var hints: Dictionary = Hints.for_unit(state, unit_id)
        var availability: String = "Actuó" if bool(unit.get("acted", false)) else ("Movió; puede atacar" if bool(unit.get("moved", false)) else "Disponible")
        var text: String = "%s | Vida %d | Ataque %d | Defensa %d | Movimiento %d | %s | %d destinos / %d objetivos" % [
            unit_id, int(unit.get("hp", 0)), int(unit.get("attack", 0)),
            int(unit.get("defense", 0)), int(unit.get("move_points", 0)),
            availability, hints["moves"].size(), hints["attacks"].size()
        ]
        text += " | Alcance ataque %d-%d" % [int(unit.get("attack_min_range", 1)), int(unit.get("attack_range", 1))]
        text += " | Clima: %s" % Weather.label(Weather.from_state(state))
        var weapon_area: Dictionary = Hints._friendly_weapon_coverage(state,unit_id,true)
        if not weapon_area.is_empty():
            text += "\nAzul: movimiento legal | Naranja: cobertura del arma tras mover o desde esta casilla | Rojo: objetivo atacable ahora."
        elif int(unit.get("attack",0)) <= 0 or Domains.targets(unit).is_empty():
            text += "\nSin armamento ofensivo."
        elif not Logistics.can_fire(unit):
            text += "\nArma sin munición: no puede disparar."
        elif bool(unit.get("acted",false)):
            text += "\nYa actuó: no puede volver a disparar este turno."
        if unit.has("ammo"):
            var role_key: String = str(unit.get("role", ""))
            text += " | Munición %d/%d" % [int(unit["ammo"]), Logistics.ammo_capacity(role_key)]
            if Logistics.fuel_capacity(role_key) > 0:
                text += " | Combustible %d/%d" % [int(unit["fuel"]), Logistics.fuel_capacity(role_key)]
            else:
                text += " | A pie: no necesita combustible"
            if role_key == "logistics":
                text += " | Carga del camión: munición %d/%d, combustible %d/%d" % [
                    int(unit.get("supply_ammo", Logistics.TRUCK_AMMO_CAP)), Logistics.TRUCK_AMMO_CAP,
                    int(unit.get("supply_fuel", Logistics.TRUCK_FUEL_CAP)), Logistics.TRUCK_FUEL_CAP
                ]
            var warning: String = Logistics.alert(unit)
            if not warning.is_empty():
                text += "\nATENCIÓN: " + warning
            var supply_order: Dictionary = Logistics.quote(state, unit_id)
            if not supply_order.get("valid", false) and (Logistics.ammo_capacity(role_key) > 0 or Logistics.fuel_capacity(role_key) > 0):
                if Logistics.field_air_service_allowed(state, unit):
                    text += "\nRecarga: base aérea o camión logístico cercano sobre terreno plano/carretera."
                elif Domains.domain(unit) == Domains.GROUND:
                    text += "\nRecarga: instalación aliada compatible o camión logístico adyacente."
                else:
                    text += "\nRecarga: instalación aérea o naval compatible."
            if supply_order.get("valid", false):
                var additions: String = "+%d munición" % int(supply_order["ammo"])
                if Logistics.fuel_capacity(role_key) > 0:
                    additions += ", +%d combustible" % int(supply_order["fuel"])
                text += "\nRecarga desde %s: %s (%s)" % [
                    "camión" if str(supply_order["source_kind"]) == "truck" else "base",
                    additions,
                    "sin costo" if int(supply_order["cost"]) == 0 else "-%d créditos" % int(supply_order["cost"])
                ]
                if int(supply_order["cargo_ammo"]) + int(supply_order["cargo_fuel"]) > 0:
                    text += " | Carga camión: +%d munición, +%d combustible" % [
                        int(supply_order["cargo_ammo"]), int(supply_order["cargo_fuel"])
                    ]
        if unit.has("domain") or unit.has("target_domains"):
            text += " | Dominio: %s | Objetivos: %s" % [Domains.names([Domains.domain(unit)]), Domains.names(Domains.targets(unit))]
        if Visibility.enabled(state):
            text += " | Visión %d" % int(unit.get("vision", Visibility.DEFAULT_VISION))
        # The selected own unit is necessarily in the player's sight.
        # In fog we never reveal terrain from another unrevealed coordinate.
        var location = unit.get("pos", null)
        if location is Vector2i and Rules.inside(location,state.get("terrain",[])) and state.get("terrain") is Array:
            var own_faction: int = viewer
            var is_friendly: bool = int(unit.get("faction", -1)) == own_faction
            var visible: bool = not Visibility.enabled(state) or Visibility.visible_cells(state, own_faction).has(location)
            if is_friendly or visible:
                var terrain: Array = state["terrain"]
                if Rules.valid_terrain(terrain):
                    var kind: String = str(terrain[location.y][location.x])
                    var entry_half: int = Rules.entry_cost_half(kind, Domains.domain(unit),
                        Logistics.road_fast(unit),Weather.from_state(state),Weather.traction(unit))
                    if entry_half >= 0:
                        var role: String = Roles.label(str(unit.get("role", ""))) if unit.has("role") else ("Explorador" if int(unit.get("vision", Visibility.DEFAULT_VISION)) >= 5 else "Soldado")
                        var cost_label: String = str(entry_half / 2) if entry_half % 2 == 0 else "%.1f" % (float(entry_half) / 2.0)
                        text += "\nRol: %s | Terreno: %s (entrar cuesta %s) | Cobertura unidad: %d" % [
                            role, Hints.terrain_name(kind), cost_label, int(unit.get("cover", 0))
                        ]
                        if kind == "road" and Logistics.road_fast(unit) and Weather.penalty(Weather.from_state(state),kind,Weather.traction(unit)) == 0:
                            text += " | Vehículo motorizado: 2 casillas por punto en carretera despejada"
                        text += "\n" + TerrainTactics.defensive_description(unit,terrain,state.get("economy",{}))
        if Roles.valid(str(unit.get("role", ""))):
            text += "\n" + Roles.counter_description(str(unit["role"]))
        if not hints["attacks"].is_empty():
            var damages: PackedStringArray = []
            for target in hints["attacks"].values():
                var retaliates: int = int(target.get("counter_damage",0))
                damages.append("%s: -%d%s" % [str(target["id"]), int(target["damage"]),
                    " (posible respuesta hasta -%d propia)" % retaliates if retaliates > 0 else " (sin respuesta prevista)"])
            text += " | Daño estimado " + ", ".join(damages)
        var camp_service:String=Hints.camp_service_summary(state,unit_id,viewer)
        if not camp_service.is_empty():
            text += "\n" + camp_service
        return text
    return "Unidad no disponible."


func _check_shared_summary_sight_benchmark()->void:
    var samples:=0
    for dimensions in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var count:int=48 if dimensions.x==10 else (128 if dimensions.x==24 else 256)
        for fogged in [false,true]:
            var state:Dictionary=_summary_fixture(dimensions,"fighter",0,fogged,count)
            var before:Dictionary=state.duplicate(true)
            var expected:String=_summary_separate_sight_reference(state,"own",0)
            assert(expected.contains("Naranja: cobertura"))
            var reference:Array[float]=[]
            var shared:Array[float]=[]
            for sample in range(8):
                var old_total:=0
                var new_total:=0
                var order:Array=[false,true,true,false] if sample%2==0 else [true,false,false,true]
                for optimized in order:
                    var began:int=Time.get_ticks_usec()
                    var actual:String=Hints.unit_summary(state,"own",0) if optimized else _summary_separate_sight_reference(state,"own",0)
                    var elapsed:int=Time.get_ticks_usec()-began
                    assert(actual==expected)
                    if optimized:
                        new_total+=elapsed
                    else:
                        old_total+=elapsed
                reference.append(float(old_total)/2.0)
                shared.append(float(new_total)/2.0)
                samples+=1
            reference.sort()
            shared.sort()
            assert(state==before)
            print("HUD_SHARED_SIGHT_AB "+JSON.stringify({"map":"%dx%d"%[dimensions.x,dimensions.y],
                "fog":fogged,"units":count,"samples":8,"order":"ABBA/BAAB",
                "reference_median_us":(reference[3]+reference[4])/2.0,
                "shared_median_us":(shared[3]+shared[4])/2.0,
                "reference_p95_us":reference[7],"shared_p95_us":shared[7]}))
    assert(samples==48)
    print("PASS HUD shared summary sight: 1000 exact viewer texts including malformed and shore fallback, 48 paired samples")
