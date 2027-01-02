extends RefCounted
class_name TarvokaSaveCodec

const Evolution = preload("res://scripts/core/UnitEvolution.gd")
const RoundLimit = preload("res://scripts/core/RoundLimit.gd")
const Powers = preload("res://scripts/core/CommanderPowers.gd")
const WIDTH := 10
const HEIGHT := 8
const VERSION := 1
const Rules = preload("res://scripts/core/Rules.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Relays = preload("res://scripts/core/RelayControl.gd")
const Roster = preload("res://scripts/core/UnitRosterContract.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Winter = preload("res://scripts/ui/WinterBattleBiome.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Camps = preload("res://scripts/core/CampTactics.gd")
const Difficulty = preload("res://scripts/core/Difficulty.gd")
const MAX_UNITS := Roster.MAX_UNITS
const MAX_STAT := Roster.MAX_STAT

# Portable JSON snapshot; never serialize Godot-specific Vector2i directly.
static func encode(state: Dictionary) -> String:
    if not _valid_state(state):
        return ""
    var units: Array = []
    for unit in state["units"]:
        var copy: Dictionary = unit.duplicate(true)
        var pos: Vector2i = unit["pos"]
        copy["pos"] = [pos.x, pos.y]
        units.append(copy)
    var snapshot: Dictionary = {
        "version": VERSION,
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
    if state.get("enemy_intel") == "basic":
        snapshot["enemy_intel"] = "basic"
    if state.has("ai_level"):
        snapshot["ai_level"] = state["ai_level"]
    for field in [RoundLimit.FIELD,RoundLimit.OVER]:
        if state.has(field):
            snapshot[field] = state[field]
    if state.has("surrendered"):
        snapshot["surrendered"] = state["surrendered"]
    if state.has(Scenarios.GEOGRAPHY_FIELD):
        snapshot[Scenarios.GEOGRAPHY_FIELD] = int(state[Scenarios.GEOGRAPHY_FIELD])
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

static func decode(raw: String) -> Dictionary:
    # Invalid external saves are expected input, not an engine error.
    # Keep diagnostics available through the parser without logging them.
    var parser := JSON.new()
    if parser.parse(raw) != OK:
        return {}
    var data: Variant = parser.data
    if not data is Dictionary or not _whole(data.get("version")) or data["version"] != VERSION:
        return {}
    if not data.get("units") is Array or data["units"].size() > MAX_UNITS or not data.get("terrain") is Array:
        return {}
    # Validate untrusted dimensions before converting positions. Existing
    # 10x8 saves retain version 1 and the same JSON layout.
    if not Rules.valid_terrain(data["terrain"]):
        return {}
    var dimensions: Vector2i = Rules.map_size(data["terrain"])
    # JSON.new() parsed this string into a fresh, private object graph.
    # No caller holds a reference to it, including on a failed import.
    return _decode_owned_data(data,dimensions)

# JSON numbers of one unit back to integers.
static func _restore_unit(unit: Dictionary, required: Array) -> bool:
    for key in required:
        if not _whole(unit.get(key)):
            return false
        unit[key] = int(unit[key])
    if unit.has("xp_sources"):
        if not unit.xp_sources is Dictionary or unit.xp_sources.size()>80:
            return false
        for source in unit.xp_sources:
            if not _whole(unit.xp_sources[source]):
                return false
            unit.xp_sources[source]=int(unit.xp_sources[source])
    if unit.has("vision"):
        if not _whole(unit["vision"]):
            return false
        unit["vision"] = int(unit["vision"])
    for key in ["ammo", "fuel", "supply_ammo", "supply_fuel", "merit"]:
        if unit.has(key):
            if not _whole(unit[key]):
                return false
            unit[key] = int(unit[key])
    for key in ["attack_range", "attack_min_range"]:
        if unit.has(key):
            if not _whole(unit[key]):
                return false
            unit[key] = int(unit[key])
    return true

# The caller owns the parsed graph and validated its version/map header.
# Normalize in place, then enforce the unchanged full-state authority.
static func _decode_owned_data(state: Dictionary, dimensions: Vector2i) -> Dictionary:
    state.erase("version")
    for unit in state["units"]:
        if not unit is Dictionary or not unit.get("pos") is Array:
            return {}
        var pos: Array = unit["pos"]
        if not _raw_cell_valid(pos,dimensions):
            return {}
        unit["pos"] = Vector2i(int(pos[0]), int(pos[1]))
        if not _restore_unit(unit,["faction", "hp", "move_points", "attack", "defense", "cover"]):
            return {}
        if unit.has("cargo"):
            if not unit["cargo"] is Array or unit["cargo"].size() > 4:
                return {}
            for passenger in unit["cargo"]:
                if not passenger is Dictionary or not _restore_unit(passenger,["hp", "move_points", "attack", "defense", "cover"]):
                    return {}
    if not _whole(state.get("faction")) or not _whole(state.get("winner")):
        return {}
    state["faction"] = int(state["faction"])
    state["winner"] = int(state["winner"])
    for field in ["surrendered",RoundLimit.FIELD,RoundLimit.OVER]:
        if state.has(field):
            if not _whole(state[field]):
                return {}
            state[field] = int(state[field])
    if state.has("opening"):
        if not state["opening"] is Dictionary:
            return {}
        for key in ["starter","limit","used"]:
            if not _whole(state["opening"].get(key,null)):
                return {}
            state["opening"][key] = int(state["opening"][key])
    if state.has("map_seed"):
        if not _whole(state["map_seed"]):
            return {}
        state["map_seed"] = int(state["map_seed"])
    if state.has(Scenarios.GEOGRAPHY_FIELD):
        var geography: Variant = state[Scenarios.GEOGRAPHY_FIELD]
        if not _whole(geography):
            return {}
        state[Scenarios.GEOGRAPHY_FIELD] = int(geography)
    if state.has("control"):
        var objective = state["control"]
        if not objective is Dictionary or not objective.get("nodes") is Array or objective["nodes"].size() > Relays.MAX_NODES:
            return {}
        for node in objective["nodes"]:
            if not node is Dictionary or not node.get("pos") is Array:
                return {}
            var raw_cell: Array = node["pos"]
            if not _raw_cell_valid(raw_cell,dimensions) or not _whole(node.get("owner")):
                return {}
            node["pos"] = Vector2i(int(raw_cell[0]), int(raw_cell[1]))
            node["owner"] = int(node["owner"])
        for key in ["target", "turns"]:
            if not _whole(objective.get(key)):
                return {}
            objective[key] = int(objective[key])
        if objective.has("first_faction"):
            if not _whole(objective["first_faction"]):
                return {}
            objective["first_faction"] = int(objective["first_faction"])
        if not objective.get("scores") is Array or objective["scores"].size() != 2:
            return {}
        for i in range(2):
            if not _whole(objective["scores"][i]):
                return {}
            objective["scores"][i] = int(objective["scores"][i])
    if state.has("economy"):
        var urban = state["economy"]
        if not urban is Dictionary or not urban.get("sites") is Array or urban["sites"].size() > Economy.site_limit(urban) or not urban.get("credits") is Array or urban["credits"].size() != 2:
            return {}
        if urban.has("command_ready"):
            if not urban.command_ready is Array or urban.command_ready.size()!=2:
                return {}
            for i in range(2):
                if not _whole(urban.command_ready[i]):
                    return {}
                urban.command_ready[i]=int(urban.command_ready[i])
        for key in ["turn", "next_unit"]:
            if not _whole(urban.get(key)):
                return {}
            urban[key] = int(urban[key])
        for i in range(urban["credits"].size()):
            if not _whole(urban["credits"][i]):
                return {}
            urban["credits"][i] = int(urban["credits"][i])
        for site in urban["sites"]:
            if not site is Dictionary or not site.get("pos") is Array or site["pos"].size() != 2:
                return {}
            var city_pos: Array = site["pos"]
            if not _raw_cell_valid(city_pos,dimensions) or not _whole(site.get("owner")):
                return {}
            site["pos"] = Vector2i(int(city_pos[0]), int(city_pos[1]))
            site["owner"] = int(site["owner"])
            if site.has("produced_turn"):
                if not _whole(site["produced_turn"]):
                    return {}
                site["produced_turn"] = int(site["produced_turn"])
            # Conquest in progress (21-dic): JSON numbers back to integers;
            # Economy.valid then checks the whole record.
            if site.has("capture"):
                var progress: Variant = site["capture"]
                if not progress is Dictionary or not _whole(progress.get("side")) or not _whole(progress.get("left")):
                    return {}
                progress["side"] = int(progress["side"])
                progress["left"] = int(progress["left"])
        if urban.has(Commands.FIELD) and not Commands.restore(state,_whole):
            return {}
    if state.has(Camps.RULES_FIELD):
        var rules: Variant=state[Camps.RULES_FIELD]
        if not rules is Dictionary or rules.size()!=2 or not rules.get("construction") is Dictionary or not rules.get("medical") is Dictionary:
            return {}
        for kind in rules["construction"]:
            var profile: Variant=rules["construction"][kind]
            if not profile is Dictionary:
                return {}
            for key in profile:
                if not _whole(profile[key]):
                    return {}
                profile[key]=int(profile[key])
        for key in rules["medical"]:
            if not _whole(rules["medical"][key]):
                return {}
            rules["medical"][key]=int(rules["medical"][key])
        if not Camps.valid_rules(rules):
            return {}
    if state.has("camps"):
        if not state["camps"] is Array or state["camps"].size() > Camps.MAX_PER_SIDE * 2:
            return {}
        for camp in state["camps"]:
            if not camp is Dictionary or not camp.get("pos") is Array or camp["pos"].size() != 2:
                return {}
            var coord: Array = camp["pos"]
            if not _raw_cell_valid(coord,dimensions):
                return {}
            camp["pos"] = Vector2i(int(coord[0]), int(coord[1]))
            for key in ["owner", "hp", "max_hp", "vision"]:
                if not _whole(camp.get(key)):
                    return {}
                camp[key] = int(camp[key])
    if state.has("fog_enabled"):
        if not state["fog_enabled"] is bool or not state["fog_enabled"] or not state.get("explored") is Dictionary:
            return {}
        var result_explored: Dictionary = {}
        for faction in [0, 1]:
            var cells = state["explored"].get(str(faction), null)
            if not cells is Array or cells.size() > dimensions.x * dimensions.y:
                return {}
            var restored: Array[Vector2i] = []
            var unique: Dictionary = {}
            for point in cells:
                if not _raw_cell_valid(point,dimensions):
                    return {}
                var cell := Vector2i(int(point[0]), int(point[1]))
                if not Rules.inside(cell,state["terrain"]) or unique.has(cell):
                    return {}
                unique[cell] = true
                restored.append(cell)
            result_explored[str(faction)] = restored
        state["explored"] = result_explored
        if state.has("contacts"):
            if not state["contacts"] is Dictionary:
                return {}
            var contacts: Dictionary = {}
            for faction in [0, 1]:
                var old_side = state["contacts"].get(str(faction), null)
                if not old_side is Dictionary or old_side.size() > MAX_UNITS:
                    return {}
                var next_side: Dictionary = {}
                for enemy_id in old_side:
                    if not enemy_id is String or enemy_id.is_empty() or enemy_id.length() > 64:
                        return {}
                    var raw_pos = old_side[enemy_id]
                    if not _raw_cell_valid(raw_pos,dimensions):
                        return {}
                    var position := Vector2i(int(raw_pos[0]), int(raw_pos[1]))
                    if not Rules.inside(position,state["terrain"]):
                        return {}
                    next_side[enemy_id] = position
                contacts[str(faction)] = next_side
            state["contacts"] = contacts
    if state.has("weather_cycle"):
        # JSON numbers are sometimes floats. Normalize only integral,
        # bounded clocks; reject incomplete or forged weather schedules.
        if not state["weather_cycle"] is Dictionary:
            return {}
        var cycle: Dictionary = state["weather_cycle"]
        if not _whole(cycle.get("remaining",null)) or (cycle.has("roll") and not _whole(cycle["roll"])):
            return {}
        cycle["remaining"] = int(cycle["remaining"])
        if cycle.has("roll"):
            cycle["roll"] = int(cycle["roll"])
    # Malformed/tampered weather data must not enter a match silently.
    if not _valid_state(state):
        return {}
    return state

static func _valid_state(state: Dictionary) -> bool:
    if state.has("weather") and not Weather.valid(state["weather"]):
        return false
    if state.has("weather_cycle") and (
            not state.has("weather") or not Weather.valid_cycle(state["weather_cycle"])):
        return false
    if state.has(Identity.STATE_FIELD) and not Identity.is_valid(state[Identity.STATE_FIELD]):
        return false
    # Optional match option; only the non-default value is ever stored.
    if state.has("enemy_intel") and state["enemy_intel"] != "basic":
        return false
    # How well the computer plays; the usual level is never stored.
    if state.has("ai_level") and not Difficulty.stored(state["ai_level"]):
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
    if state.has(Scenarios.GEOGRAPHY_FIELD):
        if not state.has("map_seed") or not state[Scenarios.GEOGRAPHY_FIELD] is int:
            return false
        if state[Scenarios.GEOGRAPHY_FIELD] < Scenarios.GEOGRAPHY_VERSION or state[Scenarios.GEOGRAPHY_FIELD] > Scenarios.WORLD_VERSION:
            return false
    if state.has("map_seed"):
        if not state["map_seed"] is int or not Scenarios.valid_seed(int(state["map_seed"])):
            return false
        var expected: Array = Scenarios.geographic_terrain(
            int(state["map_seed"]),dimensions,Winter.from_state(state),
            int(state[Scenarios.GEOGRAPHY_FIELD])) if state.has(Scenarios.GEOGRAPHY_FIELD) else (
                Scenarios.seeded_terrain(int(state["map_seed"]),dimensions))
        if state["terrain"] != expected:
            return false
    # Casualties keep their records. An empty roster cannot come from
    # battle play, yet Turns.winner([]) would otherwise look nonterminal.
    if not state.get("units") is Array or state["units"].is_empty() or state["units"].size() > MAX_UNITS:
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
    if not state.get("economy",{}) is Dictionary or not Powers.valid(state.get("economy",{})) or not Evolution.valid(state):
        return false
    if state.has("economy"):
        if not state["economy"] is Dictionary or not Economy.valid(state["economy"], state["terrain"]) or not Commands.valid_state(state):
            return false
    if not Camps.valid(state):
        return false
    # Fog saves must include coherent, bounded exploration for both factions.
    if state.has("fog_enabled"):
        if not state["fog_enabled"] is bool or not state["fog_enabled"] or not state.get("explored") is Dictionary:
            return false
        var explored_by_side: Dictionary = {}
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
            # The saved set now demonstrably contains all current sight.
            # Reuse it when validating last-seen coordinates below.
            explored_by_side[faction] = unique
        if state.has("contacts"):
            if not state["contacts"] is Dictionary:
                return false
            # The authoritative roster has already passed unique ID and
            # faction validation. Index it once, including dead units.
            var faction_by_id: Dictionary = {}
            for unit in state["units"]:
                faction_by_id[unit["id"]] = unit["faction"]
                # Somebody seen before may be aboard a transport by now: the
                # observer does not know, and keeps the last place.
                for passenger in unit.get("cargo",[]):
                    faction_by_id[passenger["id"]] = unit["faction"]
            for faction in [0, 1]:
                var side = state["contacts"].get(str(faction), null)
                if not side is Dictionary or side.size() > MAX_UNITS:
                    return false
                var explored: Dictionary = explored_by_side[faction]
                for enemy_id in side:
                    if not enemy_id is String or enemy_id.is_empty() or enemy_id.length() > 64:
                        return false
                    var old_cell = side[enemy_id]
                    if not old_cell is Vector2i or not Rules.inside(old_cell,state["terrain"]) or not explored.has(old_cell):
                        return false
                    if not faction_by_id.has(enemy_id) or faction_by_id[enemy_id] == faction:
                        return false
    elif state.has("explored") or state.has("contacts"):
        return false
    # Relay victories may end a match with living armies; they are valid
    # only when a real scoreboard meets its documented target.
    var expected_winner: int = Commands.winner(state)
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
    # Given up: only possible while nobody had won by the rules.
    if state.has("surrendered"):
        if not state["surrendered"] is int or state["surrendered"] not in [0,1] or expected_winner != -1:
            return false
        expected_winner = 1-int(state["surrendered"])
    if not RoundLimit.valid(state):
        return false
    if state.has(RoundLimit.OVER):
        # On points: only when the rules had not decided it before.
        if expected_winner != -1 or RoundLimit.decided(state) != state[RoundLimit.OVER]:
            return false
        expected_winner = state[RoundLimit.OVER]
    if state["winner"] != expected_winner:
        return false
    return true

# Vector2i stores signed 32-bit components. Bounds must be checked on
# the original JSON numbers, before integer/vector narrowing can wrap
# an invalid position into an otherwise legal cell.
static func _raw_cell_valid(value: Variant, dimensions: Vector2i) -> bool:
    return value is Array and value.size() == 2 and \
        _raw_coordinate_valid(value[0],dimensions.x) and \
        _raw_coordinate_valid(value[1],dimensions.y)

static func _raw_coordinate_valid(value: Variant, limit: int) -> bool:
    # Check the small map bounds before _whole casts the number to int.
    return (value is int or value is float) and value >= 0 and value < limit and _whole(value)

# Godot JSON parser can represent integral JSON numbers as float.
static func _whole(value: Variant) -> bool:
    if value is int:
        return true
    if not value is float or not is_finite(value):
        return false
    # JSON numerics arrive as doubles. Reject out-of-range values before
    # conversion to signed int64 (the upper endpoint 2^63 is exclusive).
    # Individual schema fields retain their much narrower domain bounds.
    return value >= -9223372036854775808.0 and value < 9223372036854775808.0 and floor(value) == value
