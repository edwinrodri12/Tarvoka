extends RefCounted

# Opt-in test scenario. Prices and unlocks are candidates, not campaign values.
const ENABLED := "facility_progression"
const TIER := "facility_tier"
const DEPOT := "artillery_depot"
const BARRACKS := "factory"
const LEVELS := ["I","II","III"]
const PRICES := {DEPOT:{"II":550,"III":950},BARRACKS:{"II":400}}
const MINIMUM := {DEPOT:{"spg":1,"sam":1,"mlrs":2},BARRACKS:{"engineer":1}}

static func enabled(economy: Dictionary) -> bool:
    var setting: Variant = economy.get(ENABLED,false)
    return setting is bool and setting

static func tier(site: Dictionary) -> int:
    return LEVELS.find(site.get(TIER,"I"))

static func valid_site(economy: Dictionary, site: Dictionary) -> bool:
    if not site.has(TIER):
        return true
    var value: Variant = site[TIER]
    return enabled(economy) and site["owner"] in [0,1] and value is String and PRICES.get(site["kind"],{}).has(value)

static func allows(economy: Dictionary, site: Dictionary, role: String) -> bool:
    return not enabled(economy) or tier(site) >= int(MINIMUM.get(site["kind"],{}).get(role,0))

static func producer_override(economy: Dictionary, role: String) -> String:
    return BARRACKS if enabled(economy) and role == "piercer" else ""

static func next_upgrade(economy: Dictionary, site: Dictionary, faction: int) -> Dictionary:
    if not enabled(economy) or not PRICES.has(site.get("kind","")) or site.get("owner",-1) != faction:
        return {}
    if site.get("produced_turn",-1) == economy["turn"]:
        return {}
    var current: int = tier(site)
    if current not in [0,1]:
        return {}
    var next: String = LEVELS[current+1]
    var costs: Dictionary = PRICES[site["kind"]]
    return {"tier":next,"cost":costs[next]} if costs.has(next) else {}
