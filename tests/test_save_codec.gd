extends SceneTree

const Codec = preload("res://scripts/core/SaveCodec.gd")
const Session = preload("res://scripts/core/BattleSession.gd")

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
