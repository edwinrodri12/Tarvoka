extends RefCounted
class_name TarvokaSiteOverlayData

const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const ReviewVisibility = preload("res://scripts/ui/BattleReviewVisibility.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const CommandArt = preload("res://scripts/ui/CommandCityArtV14.gd")

# Read-only snapshot for classic/isometric map badges. Only confirmed sight
# can disclose an enemy or neutral site's CURRENT owner. Previously explored
# sites remain visible with an unknown owner, never a stale "enemy" flag.
# No production details belonging to the enemy are included in the snapshot.

static func snapshots(state: Dictionary, viewer: int = 0) -> Array:
    return _snapshots(state,viewer)

# Selection needs exactly one public marker, not the production/capture
# projections of every other facility on the map.
static func snapshot_at(state: Dictionary, cell: Vector2i, viewer: int = 0) -> Dictionary:
    var matching: Array = _snapshots(state,viewer,cell)
    return matching[0] if not matching.is_empty() else {}

static func _snapshots(state: Dictionary, viewer: int, only_cell: Variant = null) -> Array:
    var result: Array = []
    if viewer not in [0,1] or not state.get("economy") is Dictionary:
        return result
    var economy: Dictionary = state["economy"]
    var candidates: Variant = economy.get("sites",[])
    if not candidates is Array:
        return result
    if only_cell is Vector2i:
        var matching: Array = []
        for site in candidates:
            if site is Dictionary and site.get("pos") is Vector2i and site["pos"]==only_cell:
                matching.append(site)
        if matching.is_empty():
            return result
        candidates=matching
    var fog: bool = ReviewVisibility.fog_active(state)
    var sight: Dictionary = Visibility.sight_snapshot(state,viewer) if fog else {}
    var visible: Dictionary = sight.get("visible",{})
    var explored: Dictionary = sight.get("explored",{})
    var modern: bool = bool(economy.get("modern",false))
    var grid_size: Vector2i = Rules.map_size(state.get("terrain",[]))
    var revenue: int = Economy.MODERN_CITY_INCOME if modern else Economy.CITY_INCOME
    var phase: String = action_phase(state)
    var active: bool = phase=="active"
    # Only the all-site projection benefits from indexing the army. Delay
    # construction until the first publicly visible non-owned facility.
    var capture_cells: Dictionary = {}
    var capture_index_built: bool = false
    for site in candidates:
        if not site is Dictionary or not site.get("pos") is Vector2i:
            continue
        var cell: Vector2i = site["pos"]
        var real_owner: int = int(site.get("owner",-1))
        if fog and not explored.has(cell) and real_owner != viewer:
            continue
        var owner_known: bool = not fog or visible.has(cell) or real_owner == viewer
        var public_owner: int = real_owner if owner_known else -2
        var kind: String = str(site.get("kind",""))
        var item: Dictionary = {
            "pos":cell, "kind":kind, "owner":public_owner, "action_phase":phase,
            "owner_known":owner_known,"income":revenue if kind == "city" else 0,
            "status":"city" if kind == "city" else "unknown",
            "caption":"", "capture_pending":false,
            "visual_command_city":CommandArt.is_visual_command_city(kind,cell,grid_size),
            "visual_infantry_barracks":kind=="factory",
            "visual_level":clampi(int(site.get("visual_level",1)),1,3)
        }
        if not active:
            item["status"] = "city" if kind == "city" else "wait"
            result.append(item)
            if only_cell is Vector2i:
                return result
            continue
        # Only a friendly occupying capturer can create a capture hint. Capture
        # happens on end_turn, not gradually and not on the first tap.
        if real_owner != viewer:
            # Infantry captures both cities AND military production sites.
            var pending: bool = false
            if only_cell is Vector2i:
                pending = _has_capturer_at(state,viewer,cell)
            else:
                if not capture_index_built:
                    capture_cells = _capturer_cells(state,viewer,candidates)
                    capture_index_built = true
                pending = capture_cells.has(cell)
            if pending:
                item["capture_pending"] = true
                item["caption"] = "Captura al finalizar turno"
                item["status"] = "capture"
        elif kind != "city" and real_owner == viewer:
            item["status"] = _own_factory_status(state,site,viewer,modern)
            match str(item["status"]):
                "ready":
                    item["caption"] = "Producción disponible"
                "used":
                    item["caption"] = "Ya produjo este turno"
                "wait":
                    item["caption"] = "Esperando turno"
                "funds":
                    item["caption"] = "Fondos insuficientes"
                "blocked":
                    item["caption"] = "Producción bloqueada"
                _:
                    item["caption"] = "Instalación propia"
        result.append(item)
        if only_cell is Vector2i:
            return result
    return result

# Shared presentation phase for both map markers and selected-site actions.
# A terminal winner still permits review, even if the active faction is invalid.
static func action_phase(state: Dictionary) -> String:
    if ReviewVisibility.finished(state):
        return "review"
    var winner: Variant = state.get("winner",-1)
    var faction: Variant = state.get("faction",-1)
    if winner is int and winner == -1 and faction is int and faction in [0,1] and state.get("units") is Array:
        return "active"
    return "unavailable"

static func _friendly_capturer(unit: Variant,viewer: int) -> bool:
    return unit is Dictionary and unit.get("pos") is Vector2i and int(unit.get("faction",-1)) == viewer and Economy.can_capture(unit)

static func _has_capturer_at(state: Dictionary,viewer: int,cell: Vector2i) -> bool:
    var units: Variant = state.get("units",[])
    if not units is Array:
        return false
    for unit in units:
        if unit is Dictionary and unit.get("pos") == cell and _friendly_capturer(unit,viewer):
            return true
    return false

static func _capturer_cells(state: Dictionary,viewer: int,sites: Array) -> Dictionary:
    var result: Dictionary = {}
    var units: Variant = state.get("units",[])
    if not units is Array:
        return result
    # Only test capture capability for occupants of actual non-owned sites;
    # an army far from every facility incurs no role/domain queries.
    var targets: Dictionary = {}
    for site in sites:
        if site is Dictionary and site.get("pos") is Vector2i and int(site.get("owner",-1)) != viewer:
            targets[site["pos"]] = true
    for unit in units:
        if unit is Dictionary and targets.has(unit.get("pos")) and _friendly_capturer(unit,viewer):
            result[unit["pos"]] = true
    return result

# Read-only status for the actual owned facility, not a caller-provided site.
# This avoids recomputing map visibility in already authorized inspection.
static func owned_factory_status(state: Dictionary, cell: Vector2i, viewer: int) -> String:
    if viewer not in [0,1] or not state.get("economy") is Dictionary:
        return "unknown"
    var economy: Dictionary = state["economy"]
    if not economy.get("sites",[]) is Array:
        return "unknown"
    var site: Dictionary = Economy.site_at(economy,cell)
    if site.is_empty() or int(site.get("owner",-1)) != viewer or str(site.get("kind","")) == "city":
        return "unknown"
    if action_phase(state)!="active":
        return "wait"
    return _own_factory_status(state,site,viewer,bool(economy.get("modern",false)))

static func _own_factory_status(state: Dictionary, site: Dictionary, viewer: int, modern: bool) -> String:
    var economy: Dictionary = state["economy"]
    if int(site.get("produced_turn",-1)) == int(economy.get("turn",-2)):
        return "used"
    if int(state.get("winner",-1)) != -1:
        return "wait"
    if int(state.get("faction",-1)) != viewer:
        return "wait"
    var roles: Array = Roles.ORDER.duplicate()
    if modern:
        roles.append_array(Arsenal.ORDER)
    var min_cost := 9999999
    var candidates: Array = []
    for role_id in roles:
        var role: String = str(role_id)
        if Economy.producer_for(role,modern) != str(site.get("kind","")):
            continue
        candidates.append(role)
        min_cost = mini(min_cost,Economy.cost(role))
    if candidates.is_empty():
        return "blocked"
    if Economy.can_purchase_any(state,site["pos"],candidates):
        return "ready"
    var funds: Array = economy.get("credits",[])
    if funds.size() > viewer and int(funds[viewer]) < min_cost:
        return "funds"
    return "blocked"
