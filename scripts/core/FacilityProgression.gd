extends RefCounted

# Opt-in test scenario. Prices and unlocks are candidates, not campaign values.
const ENABLED := "facility_progression"
const TIER := "facility_tier"
const DEPOT := "artillery_depot"
const LEVELS := ["I","II","III"]
const PRICES := {"II":550,"III":950}
const MINIMUM := {"spg":1,"sam":1,"mlrs":2}

static func enabled(economy: Dictionary) -> bool:
    var setting: Variant = economy.get(ENABLED,false)
    return setting is bool and setting

static func tier(site: Dictionary) -> int:
    return LEVELS.find(site.get(TIER,"I"))

static func valid_site(economy: Dictionary, site: Dictionary) -> bool:
    if not site.has(TIER):
        return true
    var value: Variant = site[TIER]
    return enabled(economy) and site["kind"] == DEPOT and site["owner"] in [0,1] and value is String and value in ["II","III"]

static func allows(economy: Dictionary, site: Dictionary, role: String) -> bool:
    return not enabled(economy) or site["kind"] != DEPOT or tier(site) >= int(MINIMUM.get(role,0))

static func next_upgrade(economy: Dictionary, site: Dictionary, faction: int) -> Dictionary:
    if not enabled(economy) or site.get("kind","") != DEPOT or site.get("owner",-1) != faction:
        return {}
    if site.get("produced_turn",-1) == economy["turn"]:
        return {}
    var current: int = tier(site)
    if current not in [0,1]:
        return {}
    var next: String = LEVELS[current+1]
    return {"tier":next,"cost":PRICES[next]}
