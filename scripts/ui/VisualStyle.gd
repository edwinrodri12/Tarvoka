extends RefCounted
class_name TarvokaVisualStyle

const Winter = preload("res://scripts/ui/WinterBattleBiome.gd")

# Visual-only catalog. Faction IDs and artwork are deliberately NOT battle-state
# values: no changes to rules, save format, initiative, or approved balance v0.1.
# Names, ordering, colors and approved icon motifs are fixed references.
static var FACTIONS = [
    {"key":"alianza_norte","name":"Alianza Norte","color":"#2375F3","motif":"Águila blanca y laureles"},
    {"key":"pacto_escarlata","name":"Pacto Escarlata","color":"#E52932","motif":"León blanco coronado"},
    {"key":"union_verde","name":"Unión Verde","color":"#34C742","motif":"Árbol blanco en engranaje"},
    {"key":"confederacion_solar","name":"Confederación Solar","color":"#F3BE26","motif":"Sol radiante"},
    {"key":"sindicato_violeta","name":"Sindicato Violeta","color":"#A34BEC","motif":"Tres hexágonos"},
    {"key":"legion_ambar","name":"Legión Ámbar","color":"#ED851D","motif":"Dragón blanco"},
    {"key":"dominio_turquesa","name":"Dominio Turquesa","color":"#19BDD3","motif":"Tridente y olas"},
    {"key":"orden_onix","name":"Orden Ónix","color":"#AEB5C2","motif":"Insignia alada plateada"}
]
# Eight approved crests + commander crops, in two small original-art atlases.
# Each contains four 160x160 shields above four 160x113 portraits.
# Both sources are the official, previously approved TARVOKA art sheets.
const FIRST_FOUR_ATLAS := "res://assets/factions/official_first_four_atlas.webp"
const LAST_FOUR_ATLAS := "res://assets/factions/official_last_four_atlas.webp"
const FIRST_FOUR_COUNT := 4
const CREST_SIZE := 160
const COMMANDER_HEIGHT := 113

const TERRAIN_COLORS = {
    "plain":"#3C5D46",
    "forest":"#1E4931",
    "road":"#76644B",
    "mountain":"#606D7A",
    "water":"#195476"
}
# Movement is blue and attack is red, independent of faction colors.
const MOVE_FILL = Color(0.17, 0.53, 0.98, 0.38)
const ATTACK_FILL = Color(0.94, 0.20, 0.16, 0.40)
# Outline for POTENTIAL weapon range; red remains reserved for an actual legal target.
const WEAPON_COVERAGE_FILL = Color(1.0, 0.62, 0.16, 0.14)
const WEAPON_COVERAGE_OUTLINE = Color(1.0, 0.70, 0.24, 0.86)

static func faction_info(index: int) -> Dictionary:
    if index < 0 or index >= FACTIONS.size():
        return {}
    return FACTIONS[index].duplicate()

static func faction_color(index: int) -> Color:
    if index < 0 or index >= FACTIONS.size():
        return Color.WHITE
    return Color.html(str(FACTIONS[index]["color"]))

static func emblem_path(index: int) -> String:
    if index < 0 or index >= FACTIONS.size():
        return ""
    return "res://assets/factions/%s.png" % str(FACTIONS[index]["key"])

# Kept: the battle asks for them at every touch.
static var _emblems := {}
static func emblem_texture(index: int) -> Texture2D:
    var path: String = emblem_path(index)
    if path.is_empty():
        return null
    if _emblems.get(index) == null:
        # Individual master assets override the compact Android atlas if added.
        _emblems[index] = ResourceLoader.load(path) as Texture2D if ResourceLoader.exists(path) else _approved_atlas_texture(index,false)
    return _emblems[index]

# The approved portraits, enlarged by tools/art/commander_portraits.gd.
# The missing asset is handled explicitly; no generated stand-ins masquerade
# as approved character artwork.
static func commander_path(index: int) -> String:
    if index < 0 or index >= FACTIONS.size():
        return ""
    return "res://assets/commanders/%s.png" % str(FACTIONS[index]["key"])

# "large" is for portraits that fill a good part of the screen.
static func commander_texture(index: int, large: bool = false) -> Texture2D:
    var path: String = commander_path(index)
    if path.is_empty():
        return null
    if not large and ResourceLoader.exists(path.replace(".png","_icon.png")):
        path = path.replace(".png","_icon.png")
    if ResourceLoader.exists(path):
        return ResourceLoader.load(path) as Texture2D
    return _raw_portrait(path if large else path.replace(".png","_icon.png"),index)

# Before the editor import there is only the picture file: read the same one.
static var _raw_portraits := {}
static func _raw_portrait(path: String, index: int) -> Texture2D:
    if not _raw_portraits.has(path):
        var raw := Image.new()
        if not FileAccess.file_exists(path) or raw.load(path) != OK:
            return _approved_atlas_texture(index,true)
        var portrait := ImageTexture.create_from_image(raw)
        portrait.take_over_path(path)
        _raw_portraits[path] = portrait
    return _raw_portraits[path]

# AtlasTexture exposes exact source regions without duplicating image memory
# for each faction. The raw-file fallback lets headless tests run before the
# editor import; Android production builds prefer the normal imported texture.
static func _approved_atlas_texture(index: int, commander: bool) -> Texture2D:
    if index < 0 or index >= FACTIONS.size():
        return null
    var path: String = FIRST_FOUR_ATLAS if index < FIRST_FOUR_COUNT else LAST_FOUR_ATLAS
    var local_index: int = index % FIRST_FOUR_COUNT
    var sheet: Texture2D = null
    if ResourceLoader.exists(path):
        sheet = ResourceLoader.load(path) as Texture2D
    if sheet == null:
        # Keep headless/editor tests reliable before Godot's importer runs.
        var raw := Image.new()
        if raw.load(path) != OK:
            return null
        sheet = ImageTexture.create_from_image(raw)
    if sheet.get_width() != CREST_SIZE * FIRST_FOUR_COUNT:
        return null
    if sheet.get_height() != CREST_SIZE + COMMANDER_HEIGHT:
        return null
    var cut := AtlasTexture.new()
    cut.atlas = sheet
    cut.region = Rect2(local_index * CREST_SIZE,
        CREST_SIZE if commander else 0,
        CREST_SIZE,
        COMMANDER_HEIGHT if commander else CREST_SIZE)
    cut.filter_clip = true
    return cut

static func terrain_color(kind: String, x: int, y: int,
        biome: String = Winter.TEMPERATE) -> Color:
    if biome != Winter.TEMPERATE:
        return Winter.tile_color(kind,x,y,biome)
    var base: Color = Color.html(str(TERRAIN_COLORS.get(kind, TERRAIN_COLORS["plain"])))
    # Inexpensive deterministic light variation; never affects movement cost.
    return base.lightened(0.055) if (x + y) % 2 == 0 else base.darkened(0.055)

static func movement_fill() -> Color:
    return MOVE_FILL

static func attack_fill() -> Color:
    return ATTACK_FILL

static func weapon_coverage_fill() -> Color:
    return WEAPON_COVERAGE_FILL

static func weapon_coverage_outline() -> Color:
    return WEAPON_COVERAGE_OUTLINE
