extends RefCounted
# Authored content only. Unlike a SaveCodec snapshot, this contains no mutable
# combat statistics, scripts, paths, custom assets or server-owned identity.
# The historical MapScenarioManifest lab (#370) remains a separate generator.
const Rules = preload("res://scripts/core/Rules.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Fields = preload("res://scripts/core/DocumentFields.gd")
const VERSION := 1
const MAX_BYTES := 65536
const MAX_UNITS := 128

static func blank(size: Vector2i) -> Dictionary:
    if size not in Rules.CLASSIC_SIZES: # The shared format knows these three.
        return {}
    var terrain: Array = []
    for y in range(size.y):
        var row: Array = []
        row.resize(size.x)
        row.fill("plain")
        terrain.append(row)
    return {"schema_version": VERSION, "title": "Nuevo mapa", "player_count": 2,
        "terrain": terrain, "units": [{"seat": 0, "role": "line", "x": 0, "y": 0},
        {"seat": 1, "role": "line", "x": size.x-1, "y": size.y-1}], "fog": true}

static func validate(data: Dictionary) -> bool:
    if not Fields.exact_keys(data, ["schema_version","title","player_count","terrain","units","fog"]):
        return false
    if not Fields.whole(data["schema_version"], VERSION, VERSION) or not Fields.whole(data["player_count"], 2, 2):
        return false
    if not data["title"] is String or data["title"].strip_edges().is_empty() or data["title"].length() > 80 or not data["fog"] is bool:
        return false
    if not data["terrain"] is Array or not Rules.valid_terrain(data["terrain"]):
        return false
    if not data["units"] is Array or data["units"].size() < 2 or data["units"].size() > MAX_UNITS:
        return false
    var size := Rules.map_size(data["terrain"])
    var occupied: Dictionary = {}
    var counts := [0, 0]
    for item in data["units"]:
        if not item is Dictionary or not Fields.exact_keys(item, ["seat","role","x","y"]):
            return false
        if not Fields.whole(item["seat"], 0, 1) or not Fields.token(item["role"]) or not Roles.valid(item["role"]):
            return false
        if not Fields.whole(item["x"], 0, size.x-1) or not Fields.whole(item["y"], 0, size.y-1):
            return false
        var pos := Vector2i(int(item["x"]), int(item["y"]))
        var seat := int(item["seat"])
        var unit := Roles.make_unit("check", seat, pos, item["role"])
        if unit.is_empty() or Rules.movement_cost_for(data["terrain"][pos.y][pos.x], Domains.domain(unit)) <= 0:
            return false
        var key := "%d:%d:%s" % [pos.x, pos.y, Domains.layer(unit)]
        if occupied.has(key):
            return false
        occupied[key] = true
        counts[seat] += 1
    return counts[0] > 0 and counts[1] > 0

static func encode(data: Dictionary) -> String:
    if not validate(data):
        return ""
    var raw := JSON.stringify(data, "", true)
    return raw if raw.to_utf8_buffer().size() <= MAX_BYTES else ""

static func decode(raw: String) -> Dictionary:
    if raw.to_utf8_buffer().size() > MAX_BYTES:
        return {}
    var parser := JSON.new()
    if parser.parse(raw) != OK:
        return {}
    var data: Variant = parser.data
    if not data is Dictionary or not validate(data):
        return {}
    # Normalize whole JSON numbers without coercing invalid source values.
    data["schema_version"] = VERSION
    data["player_count"] = 2
    for item in data["units"]:
        for k in ["seat","x","y"]:
            item[k] = int(item[k])
    return data

static func paint(data: Dictionary, cell: Vector2i, kind: String) -> Dictionary:
    if not validate(data) or not Rules.TERRAIN_COST.has(kind) or not Rules.inside(cell, data["terrain"]):
        return {}
    var edited := data.duplicate(true)
    edited["terrain"][cell.y][cell.x] = kind
    return edited if validate(edited) else {}

static func start_battle(data: Dictionary, starter: int = 0) -> Dictionary:
    if not validate(data) or starter not in [0,1]:
        return {}
    var army: Array = []
    for i in range(data["units"].size()):
        var item: Dictionary = data["units"][i]
        army.append(Roles.make_unit("map_%d" % i, int(item["seat"]),
            Vector2i(int(item["x"]), int(item["y"])), item["role"]))
    # V1 supports elimination with official unit stats only. Economy, camp
    # rules, relays and multi-seat formats require separate acceptance.
    var state := Session.start(army, data["terrain"], starter, data["fog"])
    return state if not Codec.encode(state).is_empty() else {}
