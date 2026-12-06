extends SceneTree

const Codec = preload("res://scripts/core/SaveCodec.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roster = preload("res://scripts/core/UnitRosterContract.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Relays = preload("res://scripts/core/RelayControl.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Winter = preload("res://scripts/ui/WinterBattleBiome.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Camps = preload("res://scripts/core/CampTactics.gd")

func _initialize() -> void:
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    var units := [
        {"id":"a","faction":0,"hp":10,"pos":Vector2i(1,2),"move_points":3,"attack":5,"defense":0,"cover":0,"acted":false},
        {"id":"b","faction":1,"hp":8,"pos":Vector2i(8,5),"move_points":3,"attack":4,"defense":0,"cover":0,"acted":false}
    ]
    var state: Dictionary = Session.start(units, terrain)
    var raw: String = Codec.encode(state)
    assert(not raw.is_empty())
    var restored: Dictionary = Codec.decode(raw)
    assert(restored == state)
    assert(restored["units"][0]["pos"] is Vector2i)
    restored["units"][0]["hp"] = 1
    assert(state["units"][0]["hp"] == 10)
    assert(Codec.decode("not json").is_empty())
    assert(Codec.decode("").is_empty())
    assert(Codec.decode("{\"version\":").is_empty())
    assert(Codec.decode("null").is_empty())
    assert(Codec.decode("[]").is_empty())
    assert(Codec.decode(raw) == state) # failed imports never poison valid saves
    assert(Codec.decode('{"version":999}').is_empty())
    var corrupted: Dictionary = JSON.parse_string(raw)
    corrupted["units"][0]["pos"] = [10, 0]
    assert(Codec.decode(JSON.stringify(corrupted)).is_empty())
    corrupted = JSON.parse_string(raw)
    corrupted["units"][1]["id"] = "a"
    assert(Codec.decode(JSON.stringify(corrupted)).is_empty())
    assert(Codec.encode({}).is_empty())
    # Reject states that deserialize into unplayable or incoherent battles.
    corrupted = JSON.parse_string(raw)
    corrupted["terrain"][0][0] = "lava" # Unknown to movement rules.
    assert(Codec.decode(JSON.stringify(corrupted)).is_empty())
    corrupted = JSON.parse_string(raw)
    corrupted["units"][0]["attack"] = -4
    assert(Codec.decode(JSON.stringify(corrupted)).is_empty())
    corrupted = JSON.parse_string(raw)
    corrupted["units"][0]["move_points"] = 20001
    assert(Codec.decode(JSON.stringify(corrupted)).is_empty())
    corrupted = JSON.parse_string(raw)
    corrupted["winner"] = 0 # Enemy is still alive.
    assert(Codec.decode(JSON.stringify(corrupted)).is_empty())
    corrupted = JSON.parse_string(raw)
    corrupted["units"][0]["id"] = "x".repeat(70)
    assert(Codec.decode(JSON.stringify(corrupted)).is_empty())
    var invalid_state: Dictionary = state.duplicate(true)
    invalid_state["units"][0]["hp"] = -1
    assert(Codec.encode(invalid_state).is_empty())
    # A legitimate terminal state remains fully portable in version 1.
    var terminal: Dictionary = state.duplicate(true)
    terminal["units"][1]["hp"] = 0
    terminal["winner"] = 0
    assert(Codec.decode(Codec.encode(terminal)) == terminal)
    if not _check_coordinate_bounds(terrain,units):
        quit(1)
        return
    _check_structural_corruption(state,raw)
    _check_integer_and_collection_bounds(terrain,units)
    _check_shared_unit_contract(terrain)
    _check_board_roster_contract(terrain)
    _check_indexed_save_contacts()
    _check_owned_json_decode()
    _check_shallow_save_projection()
    print("PASS save codec: roundtrip, immutability, version, invalid JSON, bounds, IDs")
    quit(0)

# All six serialized coordinate fields must reject values that would
# otherwise alias a valid Vector2i after narrowing to signed 32 bits.
func _check_coordinate_bounds(terrain: Array, units: Array) -> bool:
    var army: Array = units.duplicate(true)
    army[1]["pos"] = Vector2i(3,2)
    var state: Dictionary = Session.start(army,terrain,0,true,true,true)
    state["camps"] = [{"kind":"defensivo","owner":0,"pos":Vector2i(2,6),
        "hp":5,"max_hp":5,"vision":0}]
    var encoded: String = Codec.encode(state)
    assert(not encoded.is_empty() and Codec.decode(encoded) == state)
    assert(state["contacts"]["0"].has("b"))
    var snapshot: Dictionary = state.duplicate(true)
    var checked := 0
    for field in ["unit","relay","site","camp","explored","contact"]:
        for axis in [0,1]:
            # The +/- 2^32 values alias the original cell on a narrowing
            # conversion. Also exercise range, fractional, boolean and
            # huge floating-point rejection without an unsafe int cast.
            for kind in ["wrap_positive","wrap_negative","negative","boundary","fraction","boolean","huge"]:
                var damaged: Dictionary = JSON.parse_string(encoded)
                var coordinate: Array = []
                match field:
                    "unit": coordinate = damaged["units"][0]["pos"]
                    "relay": coordinate = damaged["control"]["nodes"][0]["pos"]
                    "site": coordinate = damaged["economy"]["sites"][0]["pos"]
                    "camp": coordinate = damaged["camps"][0]["pos"]
                    "explored": coordinate = damaged["explored"]["0"][0]
                    "contact": coordinate = damaged["contacts"]["0"]["b"]
                var old: float = float(coordinate[axis])
                match kind:
                    "wrap_positive": coordinate[axis] = old + 4294967296.0
                    "wrap_negative": coordinate[axis] = old - 4294967296.0
                    "negative": coordinate[axis] = -1
                    "boundary": coordinate[axis] = 10 if axis == 0 else 8
                    "fraction": coordinate[axis] = old + 0.25
                    "boolean": coordinate[axis] = true
                    "huge": coordinate[axis] = 1.0e100
                if not Codec.decode(JSON.stringify(damaged)).is_empty():
                    push_error("Invalid saved coordinate accepted: %s axis %d %s" % [field,axis,kind])
                    return false
                assert(Codec.decode(encoded) == snapshot and state == snapshot)
                checked += 1
    assert(checked == 84)
    print("PASS save coordinates: 84 malformed fields rejected before narrowing")
    return true

# Consolidated historical #252/#410/#416 cases. Keep the same suite and
# quiet parser rather than expecting deliberate parser errors in CI logs.
func _check_structural_corruption(state: Dictionary, raw: String) -> void:
    var frozen: Dictionary = state.duplicate(true)
    var checked := 0
    for key in ["version","units","terrain","faction","winner"]:
        var bad: Dictionary = JSON.parse_string(raw)
        bad.erase(key)
        assert(Codec.decode(JSON.stringify(bad)).is_empty())
        checked += 1
    for kind in ["units_type","terrain_type","null_unit","missing_position","short_position","long_position","object_position","short_row","null_row","extra_row","unknown_tile","null_tile","extra_column","duplicate_unit","fractional_hp","boolean_attack","fractional_faction"]:
        var bad: Dictionary = JSON.parse_string(raw)
        match kind:
            "units_type":
                bad["units"] = {}
            "terrain_type":
                bad["terrain"] = "plain"
            "null_unit":
                bad["units"][0] = null
            "missing_position":
                bad["units"][0].erase("pos")
            "short_position":
                bad["units"][0]["pos"] = [1]
            "long_position":
                bad["units"][0]["pos"] = [1,2,3]
            "object_position":
                bad["units"][0]["pos"] = {"x":1,"y":2}
            "short_row":
                bad["terrain"][0].pop_back()
            "null_row":
                bad["terrain"][0] = null
            "extra_row":
                bad["terrain"].append(bad["terrain"][0].duplicate(true))
            "unknown_tile":
                bad["terrain"][3][4] = "unknown_untrusted_tile"
            "null_tile":
                bad["terrain"][2][3] = null
            "extra_column":
                bad["terrain"][1].append("plain")
            "duplicate_unit":
                bad["units"].append(bad["units"][0].duplicate(true))
            "fractional_hp":
                bad["units"][0]["hp"] = 7.5
            "boolean_attack":
                bad["units"][0]["attack"] = true
            "fractional_faction":
                bad["faction"] = 0.5
        assert(Codec.decode(JSON.stringify(bad)).is_empty(),kind)
        assert(state == frozen and Codec.decode(raw) == frozen)
        checked += 1
    for payload in ["","null","[]","{}","{","{\"version\":1}","{\"version\":2,\"terrain\":[],\"units\":[]}","{\"version\":1,\"terrain\":[],\"units\":[]}","{\"version\":1,\"terrain\":\"bad\",\"units\":[]}","{\"version\":1,\"terrain\":[],\"units\":\"bad\"}","{\"version\":1,\"terrain\":[],\"units\":[null]}","[1,2,3]","true","42","\"not a save\"","{\"version\":1,","{\"version\":1} trailing"]:
        assert(Codec.decode(payload).is_empty())
        assert(state == frozen and Codec.decode(raw) == frozen)
        checked += 1
    assert(checked == 39 and state == frozen and Codec.decode(raw) == frozen)
    print("PASS save structural consolidation: 39 malformed inputs rejected; valid snapshot unchanged")

# Before converting JSON doubles to int64, reject non-integral or
# out-of-range values. Keep ordinary integer/whole-double v1 compatibility.
func _check_integer_and_collection_bounds(terrain: Array, units: Array) -> void:
    var state: Dictionary = Session.start(units,terrain,0,true,true,true,false,true,"rain",true)
    var raw: String = Codec.encode(state)
    assert(not raw.is_empty() and Codec.decode(raw) == state)
    var frozen: Dictionary = state.duplicate(true)
    var checked := 0
    for field in ["hp","attack","faction","winner","opening","relay","score","credit","serial","site_owner","weather_clock","version"]:
        for value in [1.0e100,-1.0e100,9223372036854775808.0,-9223372036854777856.0,true,0.25]:
            var bad: Dictionary = JSON.parse_string(raw)
            match field:
                "hp": bad["units"][0]["hp"] = value
                "attack": bad["units"][0]["attack"] = value
                "faction": bad["faction"] = value
                "winner": bad["winner"] = value
                "opening": bad["opening"]["used"] = value
                "relay": bad["control"]["turns"] = value
                "score": bad["control"]["scores"][0] = value
                "credit": bad["economy"]["credits"][0] = value
                "serial": bad["economy"]["next_unit"] = value
                "site_owner": bad["economy"]["sites"][0]["owner"] = value
                "weather_clock": bad["weather_cycle"]["remaining"] = value
                "version": bad["version"] = value
            assert(Codec.decode(JSON.stringify(bad)).is_empty(),field)
            assert(state == frozen and Codec.decode(raw) == frozen)
            checked += 1
    for kind in ["units","nodes","sites","credits","fog_numeric","fog_string"]:
        var bad: Dictionary = JSON.parse_string(raw)
        match kind:
            "units":
                bad["units"].resize(257)
            "nodes":
                bad["control"]["nodes"].resize(9)
            "sites":
                bad["economy"]["sites"].resize(17)
            "credits":
                bad["economy"]["credits"].append(0)
            "fog_numeric":
                bad["fog_enabled"] = 1
            "fog_string":
                bad["fog_enabled"] = "true"
        assert(Codec.decode(JSON.stringify(bad)).is_empty(),kind)
        assert(state == frozen and Codec.decode(raw) == frozen)
        checked += 1
    for value in [-1,0,1,10000,999999,1.0,-1.0,-9223372036854775808.0]:
        assert(Codec._whole(value))
    for value in [true,false,null,"1",0.25,1.0e100,-1.0e100,9223372036854775808.0,INF,NAN]:
        assert(not Codec._whole(value))
    assert(checked == 78)
    print("PASS save integer bounds: 78 malformed inputs rejected before conversion; valid snapshot unchanged")

# Matrix over every registered role, both sides and equipped/legacy stock.
# The scalar contract and portable encoder agree; map rules remain separate.
func _check_shared_unit_contract(terrain:Array)->void:
    var legal:=0
    var rejected:=0
    var roster:Array=Roles.ORDER+Arsenal.ORDER
    var specs:Array=[["id",null],["faction",2],["hp",10001],
        ["role","unknown"],["domain","invalid"],["target_domains",["ground","ground"]],
        ["acted",0],["moved",1],["reacted",1],["move_points",-1],
        ["attack_range",9],["attack_min_range",0],["attack",-1],
        ["defense","1"],["cover",null],["vision",0],["fuel",-1],["ammo",-1]]
    for role in roster:
        for side in [0,1]:
            for stocked in [false,true]:
                var map:Array=terrain.duplicate(true)
                var unit:Dictionary=Roles.make_unit("unit",side,Vector2i(3,2),role)
                if Domains.domain(unit)==Domains.NAVAL:
                    map[2][3]="water"
                if stocked:
                    Logistics.equip(unit)
                var state:Dictionary=Session.start([
                    unit,Roles.make_unit("opponent",1-side,Vector2i(8,6),"line")
                ],map,side)
                assert(Roster.valid_fields(state["units"][0]))
                var raw:String=Codec.encode(state)
                assert(not raw.is_empty() and Codec.decode(raw)==state)
                legal+=1
                for spec in specs:
                    var invalid:Dictionary=state.duplicate(true)
                    invalid["units"][0][spec[0]]=spec[1]
                    var before:Dictionary=invalid.duplicate(true)
                    assert(not Roster.valid_fields(invalid["units"][0]))
                    assert(Codec.encode(invalid).is_empty() and invalid==before)
                    rejected+=1
                var legacy:Dictionary=state.duplicate(true)
                for key in ["vision","attack_range","attack_min_range","moved","reacted"]:
                    legacy["units"][0].erase(key)
                assert(Roster.valid_fields(legacy["units"][0]))
                assert(Codec.decode(Codec.encode(legacy))==legacy)
                legal+=1
    assert(legal==roster.size()*8 and rejected==roster.size()*4*specs.size())
    print("PASS shared roster codec parity: %d legal roundtrips, %d invalid field cases, %d registered roles" % [legal,rejected,roster.size()])

# Shared authoritative occupancy: air may share a surface cell, a dead
# unit may share a cell but not an ID, and exactly 256 entries are legal.
func _check_board_roster_contract(terrain:Array)->void:
    for side in [0,1]:
        var map:Array=terrain.duplicate(true)
        map[2][6]="water"
        var state:Dictionary=Session.start([
            Roles.make_unit("ground",side,Vector2i(3,2),"line"),
            Roles.make_unit("air",side,Vector2i(3,2),"fighter"),
            Roles.make_unit("ship",1-side,Vector2i(6,2),"patrol"),
            Roles.make_unit("enemy_air",1-side,Vector2i(6,2),"fighter")
        ],map,side)
        var dead:Dictionary=Roles.make_unit("dead",side,Vector2i(3,2),"line")
        dead["hp"]=0
        state["units"].append(dead)
        assert(Roster.valid_army_on_board(state["units"],map))
        assert(Roster.find_unit_on_board(state["units"],map,"ground")==state["units"][0])
        assert(Roster.find_unit_on_board(state["units"],map,"dead")==dead)
        assert(Roster.find_unit_on_board(state["units"],map,"missing").is_empty())
        assert(Roster.find_unit_on_board(state["units"],map,"").is_empty())
        assert(Codec.decode(Codec.encode(state))==state)
        var cases:Array=[]
        for spec in [[1,"domain","ground"],[2,"pos",Vector2i(5,2)],
            [3,"pos",Vector2i(3,2)],[4,"id","ground"],
            [4,"pos",Vector2i(-1,0)],[4,"hp",1],
            [4,"defense",null],[2,"pos",Vector2i(10,2)]]:
            var bad:Dictionary=state.duplicate(true)
            bad["units"][spec[0]][spec[1]]=spec[2]
            cases.append(bad)
        var full:Dictionary=state.duplicate(true)
        for i in range(251):
            var corpse:Dictionary=dead.duplicate(true)
            corpse["id"]="dead_%d"%i
            full["units"].append(corpse)
        assert(full["units"].size()==256 and Roster.valid_army_on_board(full["units"],map))
        assert(Codec.decode(Codec.encode(full))==full)
        var excess:Dictionary=full.duplicate(true)
        var extra:Dictionary=dead.duplicate(true)
        extra["id"]="extra"
        excess["units"].append(extra)
        cases.append(excess)
        for bad in cases:
            var before:Dictionary=bad.duplicate(true)
            assert(not Roster.valid_army_on_board(bad["units"],map))
            # Lookup must not return the early legal actor if a later
            # unit violates the persistent army contract.
            assert(Roster.find_unit_on_board(bad["units"],map,"ground").is_empty())
            assert(Codec.encode(bad).is_empty() and bad==before)
    print("PASS shared board roster: 18 invalid armies, 256-unit limit, layered occupancy and full-scan lookup")

# Frozen pre-index validation, including complete contact identity scan.
func _reference_save_valid(state: Dictionary) -> bool:
    if state.has("weather") and not Weather.valid(state["weather"]):
        return false
    if state.has("weather_cycle") and (
            not state.has("weather") or not Weather.valid_cycle(state["weather_cycle"])):
        return false
    if state.has(Identity.STATE_FIELD) and not Identity.is_valid(state[Identity.STATE_FIELD]):
        return false
    if not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]):
        return false
    var dimensions: Vector2i = Rules.map_size(state["terrain"])
    # A seeded map stores its own terrain exactly as before; this
    # optional integer is a reproducibility checksum, not an untrusted
    # instruction to rewrite terrain when the save loads.
    # Optional V19 art-only setting; old v1 saves have no biome field.
    # Disallow invalid or unrecognized values from untrusted JSON.
    if state.has(Winter.FIELD) and not Winter.valid(state[Winter.FIELD]):
        return false
    if state.has("map_seed"):
        if not state["map_seed"] is int or not Scenarios.valid_seed(int(state["map_seed"])):
            return false
        if state["terrain"] != Scenarios.seeded_terrain(int(state["map_seed"]),dimensions):
            return false
    if not state.get("units") is Array or state["units"].size() > Roster.MAX_UNITS:
        return false
    if not state.get("faction") is int or state["faction"] not in [0, 1]:
        return false
    if state.has("opening"):
        if not state["opening"] is Dictionary or not Opening.valid(state["opening"]):
            return false
        if int(state["opening"]["starter"]) != int(state["faction"]):
            return false
    if not state.get("winner") is int or state["winner"] not in [-1, 0, 1]:
        return false
    if not Roster.valid_army_on_board(state["units"],state["terrain"]):
        return false
    if state.has("economy"):
        if not state["economy"] is Dictionary or not Economy.valid(state["economy"], state["terrain"]):
            return false
    if not Camps.valid(state):
        return false
    # Fog saves must include coherent, bounded exploration for both factions.
    if state.has("fog_enabled"):
        if not state["fog_enabled"] is bool or not state["fog_enabled"] or not state.get("explored") is Dictionary:
            return false
        for faction in [0, 1]:
            var cells = state["explored"].get(str(faction), null)
            if not cells is Array or cells.size() > dimensions.x * dimensions.y:
                return false
            var unique: Dictionary = {}
            for cell in cells:
                if not cell is Vector2i or not Rules.inside(cell,state["terrain"]) or unique.has(cell):
                    return false
                unique[cell] = true
            for currently_visible in Visibility.visible_cells(state, faction):
                if not unique.has(currently_visible):
                    return false
        if state.has("contacts"):
            if not state["contacts"] is Dictionary:
                return false
            for faction in [0, 1]:
                var side = state["contacts"].get(str(faction), null)
                if not side is Dictionary or side.size() > Roster.MAX_UNITS:
                    return false
                var explored: Dictionary = Visibility.explored_cells(state, faction)
                for enemy_id in side:
                    if not enemy_id is String or enemy_id.is_empty() or enemy_id.length() > 64:
                        return false
                    var old_cell = side[enemy_id]
                    if not old_cell is Vector2i or not Rules.inside(old_cell,state["terrain"]) or not explored.has(old_cell):
                        return false
                    var has_enemy := false
                    for enemy in state["units"]:
                        if str(enemy.get("id", "")) == enemy_id:
                            if int(enemy.get("faction", -1)) == faction:
                                return false
                            has_enemy = true
                            break
                    if not has_enemy:
                        return false
    elif state.has("explored") or state.has("contacts"):
        return false
    # Relay victories may end a match with living armies; they are valid
    # only when a real scoreboard meets its documented target.
    var expected_winner: int = Turns.winner(state["units"])
    if state.has("control"):
        if not state["control"] is Dictionary or not Relays.valid(state["control"], state["terrain"]):
            return false
        var scoreboard: Dictionary = state["control"]
        # Legacy relays could not both finish at target because the first
        # threshold crossing immediately ended the match. Modern fair rounds
        # deliberately allow 2:2 ties (and continued over-target scoring).
        if not bool(scoreboard.get("fair_round",false)) and scoreboard["scores"][0] >= scoreboard["target"] and scoreboard["scores"][1] >= scoreboard["target"]:
            return false
        if expected_winner == -1:
            expected_winner = Relays.score_winner(scoreboard)
    if state["winner"] != expected_winner:
        return false
    return true

func _check_indexed_save_contacts() -> void:
    var checked := 0
    var rejected := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var terrain: Array = []
        var all_cells: Array[Vector2i] = []
        for y in range(dims.y):
            var row: Array = []
            row.resize(dims.x)
            row.fill("plain")
            terrain.append(row)
            for x in range(dims.x):
                all_cells.append(Vector2i(x,y))
        var baseline: Array[float] = []
        var indexed: Array[float] = []
        for side in [0,1]:
            for modern in [false,true]:
                var army: Array = []
                var desired: int = 48 if dims.x == 10 else (128 if dims.x == 24 else 256)
                for y in range(dims.y):
                    for x in range(dims.x):
                        if army.size() >= desired:
                            continue
                        var id: int = army.size()
                        var role: String = ["line","scout","tank","attack_heli","logistics"][id%5] if modern else ["line","scout","artillery"][id%3]
                        army.append(Roles.make_unit("Q%d"%id,id%2,Vector2i(x,y),role))
                assert(army.size() == desired)
                for reverse in [false,true]:
                    for mode in ["legacy","visible","no_contacts","remembered"]:
                        var state: Dictionary = Session.start(army,terrain,side,mode != "legacy",true,true,modern,false,"snow",true)
                        if reverse:
                            state["units"].reverse()
                        if mode == "no_contacts":
                            state.erase("contacts")
                        elif mode == "remembered":
                            state["explored"] = {"0":all_cells.duplicate(),"1":all_cells.duplicate()}
                            state["contacts"] = {"0":{},"1":{}}
                            for unit in state["units"]:
                                state["contacts"][str(1-unit["faction"])][unit["id"]] = unit["pos"]
                            # A dead enemy can remain remembered. Keep both
                            # factions alive and preserve that legacy rule.
                            state["units"][0]["hp"] = 0
                        var frozen: Dictionary = state.duplicate(true)
                        var ticks := [0,0]
                        for arm in ([0,1,1,0] if checked%2 == 0 else [1,0,0,1]):
                            var started: int = Time.get_ticks_usec()
                            var valid: bool = _reference_save_valid(state) if arm == 0 else Codec._valid_state(state)
                            ticks[arm] += Time.get_ticks_usec()-started
                            assert(valid)
                        if mode == "visible" or mode == "remembered":
                            baseline.append(ticks[0]/2.0)
                            indexed.append(ticks[1]/2.0)
                        var raw: String = Codec.encode(state)
                        assert(not raw.is_empty() and Codec.decode(raw) == state and state == frozen)
                        var restored: Dictionary = Codec.decode(raw)
                        restored["units"][0]["hp"] = 9999
                        assert(state == frozen)
                        # These corruptions exercise the same authority in
                        # both directions without narrowing invalid numbers.
                        for defect in ["unknown","own","outside","missing_side","duplicate_id","winner"]:
                            var bad: Dictionary = state.duplicate(true)
                            var forged: Dictionary = JSON.parse_string(raw)
                            var own_id: String = ""
                            for unit in state["units"]:
                                if unit["faction"] == side:
                                    own_id = unit["id"]
                                    break
                            if defect in ["unknown","own","outside","missing_side"]:
                                if not bad.has("contacts"):
                                    bad["contacts"] = {"0":{},"1":{}}
                                    forged["contacts"] = {"0":{},"1":{}}
                                if defect == "missing_side":
                                    bad["contacts"].erase(str(side))
                                    forged["contacts"].erase(str(side))
                                else:
                                    var enemy_id: String = own_id if defect == "own" else "nonexistent"
                                    if defect == "outside":
                                        for unit in state["units"]:
                                            if unit["faction"] != side:
                                                enemy_id = unit["id"]
                                                break
                                    var pos: Vector2i = Vector2i(dims.x,0) if defect == "outside" else Vector2i.ZERO
                                    bad["contacts"][str(side)][enemy_id] = pos
                                    forged["contacts"][str(side)][enemy_id] = [pos.x,pos.y]
                            elif defect == "duplicate_id":
                                bad["units"][1]["id"] = bad["units"][0]["id"]
                                forged["units"][1]["id"] = forged["units"][0]["id"]
                            else:
                                bad["winner"] = side
                                forged["winner"] = side
                            assert(not _reference_save_valid(bad) and not Codec._valid_state(bad))
                            assert(Codec.encode(bad).is_empty() and Codec.decode(JSON.stringify(forged)).is_empty())
                            rejected += 1
                        checked += 1
        assert(baseline.size() == 16 and indexed.size() == 16)
        baseline.sort()
        indexed.sort()
        print("SAVE_CONTACT_AB " + JSON.stringify({"map":"%dx%d"%[dims.x,dims.y],"samples":16,
            "baseline_median_us":(baseline[7]+baseline[8])/2.0,"indexed_median_us":(indexed[7]+indexed[8])/2.0,
            "baseline_p95_us":baseline[15],"indexed_p95_us":indexed[15]}))
    assert(checked == 96 and rejected == 576)
    print("PASS indexed save contacts: 96 exact roundtrips, 576 forged snapshots denied, fog and legacy parity")

# Same parse, header and normalization path; the only intentional
# difference from the public decoder is the historical deep clone.
func _reference_copied_json_decode(raw: String) -> Dictionary:
    var parser := JSON.new()
    if parser.parse(raw) != OK:
        return {}
    var data: Variant = parser.data
    if not data is Dictionary or not Codec._whole(data.get("version")) or data["version"] != Codec.VERSION:
        return {}
    if not data.get("units") is Array or data["units"].size() > Roster.MAX_UNITS or not data.get("terrain") is Array:
        return {}
    if not Rules.valid_terrain(data["terrain"]):
        return {}
    return Codec._decode_owned_data(data.duplicate(true),Rules.map_size(data["terrain"]))

func _check_owned_json_decode() -> void:
    var checked := 0
    var rejected := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var terrain: Array = []
        for y in range(dims.y):
            var row: Array = []
            row.resize(dims.x)
            row.fill("plain")
            terrain.append(row)
        var copied: Array[float] = []
        var owned: Array[float] = []
        for side in [0,1]:
            for modern in [false,true]:
                var army: Array = []
                var desired: int = 48 if dims.x == 10 else (128 if dims.x == 24 else 256)
                for y in range(dims.y):
                    for x in range(dims.x):
                        if army.size() >= desired:
                            continue
                        var id: int = army.size()
                        var role: String = ["line","scout","tank","attack_heli","logistics"][id%5] if modern else ["line","scout","artillery"][id%3]
                        army.append(Roles.make_unit("D%d"%id,id%2,Vector2i(x,y),role))
                for fog in [false,true]:
                    for reverse in [false,true]:
                        var state: Dictionary = Session.start(army,terrain,side,fog,true,true,modern,false,"rain",true)
                        if reverse:
                            state["units"].reverse()
                        var raw: String = Codec.encode(state)
                        assert(not raw.is_empty() and state["units"].size() == desired)
                        var expected: Dictionary = {}
                        var actual: Dictionary = {}
                        var ticks := [0,0]
                        for arm in ([0,1,1,0] if checked%2 == 0 else [1,0,0,1]):
                            var started: int = Time.get_ticks_usec()
                            if arm == 0:
                                expected = _reference_copied_json_decode(raw)
                            else:
                                actual = Codec.decode(raw)
                            ticks[arm] += Time.get_ticks_usec()-started
                        copied.append(ticks[0]/2.0)
                        owned.append(ticks[1]/2.0)
                        assert(actual == expected and actual == state and Codec.encode(actual) == raw)
                        actual["units"][0]["hp"] = 9999
                        actual["terrain"][0][0] = "water"
                        actual["economy"]["credits"][0] = -1
                        if fog:
                            actual["explored"]["0"].clear()
                        assert(expected == state and Codec.decode(raw) == state)
                        # Reject mutations after the parser owns its graph.
                        # Each denial must leave subsequent reads independent.
                        for defect in ["position","unit_hp","credits","winner"]:
                            var forged: Dictionary = JSON.parse_string(raw)
                            match defect:
                                "position":
                                    forged["units"][0]["pos"] = [dims.x,0]
                                "unit_hp":
                                    forged["units"][0]["hp"] = -1
                                "credits":
                                    forged["economy"]["credits"][0] = -1
                                "winner":
                                    forged["winner"] = side
                            var bad: String = JSON.stringify(forged)
                            assert(_reference_copied_json_decode(bad).is_empty() and Codec.decode(bad).is_empty())
                            rejected += 1
                        assert(Codec.decode(raw) == state)
                        checked += 1
        assert(copied.size() == 16 and owned.size() == 16)
        copied.sort()
        owned.sort()
        print("OWNED_JSON_DECODE_AB " + JSON.stringify({"map":"%dx%d"%[dims.x,dims.y],"samples":16,
            "baseline_median_us":(copied[7]+copied[8])/2.0,"owned_median_us":(owned[7]+owned[8])/2.0,
            "baseline_p95_us":copied[15],"owned_p95_us":owned[15]}))
    assert(checked == 48 and rejected == 192)
    print("PASS owned JSON decode: 48 exact portable snapshots, 192 malformed denials and independent reads")

# Exact former serialization path; same current validation, frozen copying.
func _reference_deep_encode(state: Dictionary) -> String:
    if not Codec._valid_state(state):
        return ""
    var units: Array = []
    for unit in state["units"]:
        var copy: Dictionary = unit.duplicate(true)
        var pos: Vector2i = unit["pos"]
        copy["pos"] = [pos.x, pos.y]
        units.append(copy)
    var snapshot: Dictionary = {
        "version": Codec.VERSION,
        "faction": state["faction"],
        "winner": state["winner"],
        "terrain": state["terrain"],
        "units": units
    }
    if state.has("weather"):
        snapshot["weather"] = state["weather"]
    if state.has(Winter.FIELD):
        snapshot[Winter.FIELD] = state[Winter.FIELD]
    if state.has("weather_cycle"):
        snapshot["weather_cycle"] = state["weather_cycle"].duplicate(true)
    if state.has(Identity.STATE_FIELD):
        snapshot[Identity.STATE_FIELD] = state[Identity.STATE_FIELD].duplicate(true)
    if state.has("map_seed"):
        snapshot["map_seed"] = int(state["map_seed"])
    if state.has("opening"):
        snapshot["opening"] = state["opening"].duplicate(true)
    if state.has("control"):
        var control: Dictionary = state["control"].duplicate(true)
        for node in control["nodes"]:
            var pos: Vector2i = node["pos"]
            node["pos"] = [pos.x, pos.y]
        snapshot["control"] = control
    if state.has("economy"):
        var urban: Dictionary = state["economy"].duplicate(true)
        for site in urban["sites"]:
            var position: Vector2i = site["pos"]
            site["pos"] = [position.x, position.y]
        snapshot["economy"] = urban
    if state.has(Camps.RULES_FIELD):
        snapshot[Camps.RULES_FIELD]=state[Camps.RULES_FIELD].duplicate(true)
    if state.has("camps"):
        var camps: Array = state["camps"].duplicate(true)
        for camp in camps:
            var camp_pos: Vector2i = camp["pos"]
            camp["pos"] = [camp_pos.x, camp_pos.y]
        snapshot["camps"] = camps
    if Visibility.enabled(state):
        snapshot["fog_enabled"] = true
        var explored: Dictionary = {}
        for faction in [0, 1]:
            var cells: Array = []
            for cell in state["explored"][str(faction)]:
                cells.append([cell.x, cell.y])
            explored[str(faction)] = cells
        snapshot["explored"] = explored
        if state.has("contacts"):
            var stored: Dictionary = {}
            for faction in [0, 1]:
                var side: Dictionary = {}
                for enemy_id in state["contacts"][str(faction)]:
                    var cell: Vector2i = state["contacts"][str(faction)][enemy_id]
                    side[str(enemy_id)] = [cell.x, cell.y]
                stored[str(faction)] = side
            snapshot["contacts"] = stored
    return JSON.stringify(snapshot)

func _check_shallow_save_projection() -> void:
    var checked := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var terrain: Array = []
        for y in range(dims.y):
            var row: Array = []
            row.resize(dims.x)
            row.fill("plain")
            terrain.append(row)
        var deep: Array[float] = []
        var shallow: Array[float] = []
        for side in [0,1]:
            for modern in [false,true]:
                var army: Array = []
                var desired: int = 48 if dims.x == 10 else (128 if dims.x == 24 else 256)
                for y in range(dims.y):
                    for x in range(dims.x):
                        if army.size() >= desired:
                            continue
                        var id: int = army.size()
                        var role: String = ["line","scout","tank","attack_heli","logistics"][id%5] if modern else ["line","scout","artillery"][id%3]
                        army.append(Roles.make_unit("P%d"%id,id%2,Vector2i(x,y),role))
                for fog in [false,true]:
                    for camp in [false,true]:
                        var state: Dictionary = Session.start(army,terrain,side,fog,true,true,modern,false,"rain",true)
                        if camp:
                            var camp_pos := Vector2i(dims.x-1,dims.y-1)
                            assert(not Camps._reserved(state,camp_pos))
                            state["camps"] = [{"kind":"defensivo","owner":side,"pos":camp_pos,
                                "hp":5,"max_hp":5,"vision":0}]
                            if fog:
                                state = Visibility.update_exploration(state)
                        var frozen: Dictionary = state.duplicate(true)
                        var expected: String = ""
                        var actual: String = ""
                        var ticks := [0,0]
                        for arm in ([0,1,1,0] if checked%2 == 0 else [1,0,0,1]):
                            var started: int = Time.get_ticks_usec()
                            if arm == 0:
                                expected = _reference_deep_encode(state)
                            else:
                                actual = Codec.encode(state)
                            ticks[arm] += Time.get_ticks_usec()-started
                        deep.append(ticks[0]/2.0)
                        shallow.append(ticks[1]/2.0)
                        assert(not actual.is_empty() and actual == expected and state == frozen)
                        assert(Codec.decode(actual) == frozen)
                        var restored: Dictionary = Codec.decode(actual)
                        # Legacy infantry deliberately omit target_domains.
                        # Mutate the nested array on a modern unit if present.
                        for unit in restored["units"]:
                            if unit.has("target_domains"):
                                unit["target_domains"].clear()
                                break
                        restored["units"][0]["hp"] = 9999
                        restored["control"]["nodes"][0]["owner"] = 99
                        restored["economy"]["credits"][0] = -1
                        if camp:
                            restored["camps"][0]["hp"] = 0
                        if fog:
                            restored["contacts"]["0"].clear()
                        assert(state == frozen and Codec.encode(state) == expected)
                        checked += 1
        assert(deep.size() == 16 and shallow.size() == 16)
        deep.sort()
        shallow.sort()
        print("SHALLOW_SAVE_AB " + JSON.stringify({"map":"%dx%d"%[dims.x,dims.y],"samples":16,
            "baseline_median_us":(deep[7]+deep[8])/2.0,"projection_median_us":(shallow[7]+shallow[8])/2.0,
            "baseline_p95_us":deep[15],"projection_p95_us":shallow[15]}))
    assert(checked == 48)
    print("PASS shallow save projection: 48 byte-exact snapshots, detached reads and unchanged input")
