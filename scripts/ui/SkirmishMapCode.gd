extends RefCounted

# TV1 identifies a map, never a battle or a set of orders. The check covers
# regenerated tiles too, so changes to the generator fail closed on import.
# It detects typos and version drift, not identity or competitive fairness.
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Preview = preload("res://scripts/ui/BattlefieldPreview.gd")
const Biome = preload("res://scripts/ui/WinterBattleBiome.gd")

const VERSION := "TV1"
const MAX_INPUT := 64

static func encode(scenario: int, size_id: int, biome_id: int, map_seed: int) -> String:
    if size_id < 0 or size_id >= Preview.SIZES.size() or biome_id < 0 or biome_id >= Biome.CHOICES.size():
        return ""
    var grid: Vector2i = Preview.SIZES[size_id]
    var tiles: Array
    if Scenarios.uses_seed(scenario):
        if not Scenarios.valid_seed(map_seed):
            return ""
        tiles = Scenarios.selected_terrain(scenario,grid,map_seed,Biome.from_index(biome_id))
    elif scenario >= 0 and scenario < Scenarios.LABELS.size():
        # Ignore a previous random seed left in the disabled SpinBox.
        map_seed = 0
        tiles = Scenarios.terrain(scenario,grid)
    else:
        return ""
    if tiles.is_empty():
        return ""
    var header := "%s-%d%d%d-%06d" % [VERSION,scenario,size_id,biome_id,map_seed]
    var check := (header + "|" + Biome.from_index(biome_id) + "|" + JSON.stringify(tiles)).sha256_text()
    return header + "-" + check.left(8).to_upper()

static func decode(raw: String) -> Dictionary:
    if raw.length() > MAX_INPUT:
        return {}
    var code := raw.strip_edges().to_upper()
    var parts := code.split("-")
    if parts.size() != 4 or parts[0] != VERSION or parts[1].length() != 3 or parts[2].length() != 6 or parts[3].length() != 8:
        return {}
    if not parts[1].is_valid_int() or not parts[2].is_valid_int():
        return {}
    var scenario := parts[1][0].to_int()
    var size_id := parts[1][1].to_int()
    var biome_id := parts[1][2].to_int()
    var map_seed := parts[2].to_int()
    # Canonical comparison rejects non-digits, invalid indices, bad seeds,
    # stray data on fixed maps and mismatched checks in a single path.
    if code != encode(scenario,size_id,biome_id,map_seed):
        return {}
    var result := {"scenario":scenario,"size":size_id,"biome":biome_id}
    if Scenarios.uses_seed(scenario):
        result["seed"] = map_seed
    return result
