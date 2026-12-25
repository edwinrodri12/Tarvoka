extends RefCounted

const Roles = preload("res://scripts/core/UnitRoles.gd")
# Opt-in modern economy. Levels are zero-based internally. Level I is
# implicit on disk, including immediately after a change of ownership.
const ENABLED := "facility_progression"
const TIER := "facility_tier"
const DEPOT := "artillery_depot"
static var LEVELS := ["I","II","III"]
static var CITY_INCOME := [250,375,550]
# Conquest pays 80 per city: the same proportions, and prices that take the
# same turns to pay for themselves (24-dic).
static var TOWN_INCOME := [80,120,176]
static var TOWN_PRICES := [160,280]
const Commands = preload("res://scripts/core/MatchCommands.gd")
static var PRICES := {
    "city":[500,875], "factory":[250,400], "armor_plant":[450,750],
    DEPOT:[550,950], "drone_center":[200,350],
    "airbase":[600,1000], "shipyard":[650,1050]
}
# Only newly unlocked units. Basic capture, supply and anti-air must be
# available immediately, even to a side without enough credits to invest.
static var UNLOCKS := {
    "factory":[["line","bulwark","infantry_logistic"],["engineer","infantry_commando","infantry_medic"],["infantry_sniper"]],
    "armor_plant":[["logistics","apc"],["ifv"],["tank"]],
    DEPOT:[["artillery","mobile_aa","ew"],["spg","sam"],["mlrs"]],
    "drone_center":[["uav_recon"],["fpv"],["loitering"]],
    "airbase":[["transport_heli","attack_heli"],["ucav","fighter"],["bomber"]],
    "shipyard":[["patrol","landing_ship","usv"],["missile_boat","corvette","frigate"],["destroyer","submarine"]]
}

static func enabled(economy: Dictionary) -> bool:
    var setting: Variant = economy.get(ENABLED,false)
    return setting is bool and setting

static func tier(site: Dictionary) -> int:
    return LEVELS.find(site.get(TIER,"I"))

static func valid_site(economy: Dictionary, site: Dictionary) -> bool:
    if not site.has(TIER):
        return true
    var value: Variant = site[TIER]
    return enabled(economy) and PRICES.has(site.get("kind")) and site.get("owner") in [0,1] and value is String and value in ["II","III"]

static func minimum(role: String) -> int:
    for kind in UNLOCKS:
        for level in range(LEVELS.size()):
            if role in UNLOCKS[kind][level]:
                return level
    return -1

# Evolution and leader powers for a ledger that has not been played yet.
static func enable(economy: Dictionary) -> void:
    economy[ENABLED] = true
    if Commands.present(economy):
        Commands.charge_powers(economy)

static func prices(economy: Dictionary, kind: String) -> Array:
    return TOWN_PRICES if kind == "city" and economy.has("conquest_opening") else PRICES[kind]

static func benefit(kind: String, level: int, economy: Dictionary = {}) -> String:
    if level < 0 or level >= LEVELS.size():
        return ""
    if kind == "city":
        return "%d créditos por turno" % (TOWN_INCOME if economy.has("conquest_opening") else CITY_INCOME)[level]
    if not UNLOCKS.has(kind):
        return ""
    var labels := PackedStringArray()
    for role in UNLOCKS[kind][level]:
        labels.append(Roles.label(role))
    return " · ".join(labels)

static func allows(economy: Dictionary, site: Dictionary, role: String) -> bool:
    if not enabled(economy):
        return true
    var kind: String = site.get("kind","")
    if not UNLOCKS.has(kind):
        return false
    for level in range(tier(site)+1):
        if role in UNLOCKS[kind][level]:
            return true
    return false

static func next_upgrade(economy: Dictionary, site: Dictionary, faction: int) -> Dictionary:
    var kind: String = site.get("kind","")
    if not enabled(economy) or not PRICES.has(kind) or faction not in [0,1] or site.get("owner",-1) != faction:
        return {}
    if not Commands.same(economy,site,Commands.active(economy)):
        return {} # Allies improve their own installations.
    if site.get("produced_turn",-1) == economy["turn"]:
        return {}
    var current: int = tier(site)
    if current not in [0,1]:
        return {}
    return {"tier":LEVELS[current+1],"cost":prices(economy,kind)[current]}
