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
const Identity = preload("res://scripts/ui/FactionIdentity.gd")

# Read-only snapshot for classic/isometric map badges. Only confirmed sight
# can disclose an enemy or neutral site's CURRENT owner. Previously explored
# sites remain visible with an unknown owner, never a stale "enemy" flag.
# No production details belonging to the enemy are included in the snapshot.

static func snapshots(state: Dictionary, viewer: int = 0) -> Array:
    return _snapshots(state,viewer)

# Alert projection derives sight internally for this exact state/viewer.
# Never accept externally supplied visibility, and keep terminal inspection
# (historical fog) separate from the active/terminal map projection.
static func strategic_projection(state: Dictionary, viewer: int = 0) -> Dictionary:
    var result: Dictionary = {"sites":[],"visible":{}}
    if viewer not in [0,1] or not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]):
        return result
    var economy: Variant = state.get("economy")
    var control: Variant = state.get("control")
    var has_sites: bool = economy is Dictionary and economy.get("sites") is Array and not economy["sites"].is_empty()
    var has_relays: bool = control is Dictionary and control.get("nodes") is Array and not control["nodes"].is_empty()
    if not has_sites and not has_relays:
        return result
    var sight: Variant = null
    if ReviewVisibility.fog_active(state):
        sight = Visibility.sight_snapshot(state,viewer)
        result["visible"] = sight["visible"]
    if has_sites:
        result["sites"] = _snapshots(state,viewer,null,sight)
    return result

# Selection needs exactly one public marker, not the production/capture
# projections of every other facility on the map.
static func snapshot_at(state: Dictionary, cell: Vector2i, viewer: int = 0) -> Dictionary:
    var matching: Array = _snapshots(state,viewer,cell)
    return matching[0] if not matching.is_empty() else {}

# Text inspection retains historical fog even in the postgame review.
# Compute that exact sight once, then reuse it for the public site marker.
# No external caller may supply a synthetic sight dictionary.
static func inspection_at(state: Dictionary, cell: Vector2i, viewer: int = 0) -> Dictionary:
    if viewer not in [0,1] or not state.get("terrain") is Array or not Rules.inside(cell,state["terrain"]):
        return {"explored":false,"marker":{}}
    var sight: Variant=null
    if Visibility.enabled(state):
        sight=Visibility.sight_snapshot(state,viewer)
        if not sight["explored"].has(cell):
            return {"explored":false,"marker":{}}
    var rows: Array=_snapshots(state,viewer,cell,sight)
    return {"explored":true,"marker":rows[0] if not rows.is_empty() else {}}

static func _snapshots(state: Dictionary, viewer: int, only_cell: Variant = null, inspection_sight: Variant = null) -> Array:
    var result: Array = []
    if viewer not in [0,1] or not state.get("economy") is Dictionary or not state.get("terrain") is Array:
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
    var fog: bool = inspection_sight is Dictionary or ReviewVisibility.fog_active(state)
    var sight: Dictionary = inspection_sight if inspection_sight is Dictionary else (Visibility.sight_snapshot(state,viewer) if fog else {})
    var visible: Dictionary = sight.get("visible",{})
    var explored: Dictionary = sight.get("explored",{})
    var mode: Variant = economy.get("modern",false)
    if not mode is bool:
        return result # No confirmed production mode or city income.
    var modern: bool = mode
    var grid_size: Vector2i = Rules.map_size(state["terrain"])
    var bounds := Rect2i(Vector2i.ZERO,grid_size)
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
        if not bounds.has_point(cell) or not _valid_kind(site,modern):
            continue
        var real_owner: int = _typed_owner(site)
        if fog and not explored.has(cell) and real_owner != viewer:
            continue
        var owner_known: bool = real_owner != -2 and (not fog or visible.has(cell) or real_owner == viewer)
        var public_owner: int = real_owner if owner_known else -2
        var kind: String = site["kind"]
        var item: Dictionary = {
            "pos":cell, "kind":kind, "owner":public_owner, "action_phase":phase,
            "owner_known":owner_known,"income":Economy.city_income(economy,site if owner_known else {}) if kind == "city" else 0,
            "status":"city" if kind == "city" else "unknown",
            "caption":"", "capture_pending":false,
            "visual_command_city":CommandArt.is_headquarters(economy,kind,cell,grid_size),
            "visual_infantry_barracks":kind=="factory",
            "visual_level":clampi(site["visual_level"],1,3) if site.get("visual_level") is int else 1
        }
        if Economy.Progression.enabled(economy):
            item["visual_level"] = Economy.Progression.tier(site)+1 if owner_known and Economy.Progression.valid_site(economy,site) else 1
        var allied: bool = false
        if Identity.Commands.present(economy):
            item["seat"] = Identity.seat_of(state,site,public_owner)
            allied = real_owner == viewer and Identity.Commands.of(site) != Identity.Commands.in_hand(economy,viewer)
            item["allied"] = allied
        if not active:
            item["status"] = "city" if kind == "city" else "wait"
            result.append(item)
            if only_cell is Vector2i:
                return result
            continue
        # Progress is public only while the site is visible. Use the
        # authoritative shore assignment, including hostile blockades.
        if owner_known and real_owner != viewer:
            var holder: Dictionary = {}
            if only_cell is Vector2i:
                holder = _capturer_at(state,viewer,cell)
            else:
                if not capture_index_built:
                    capture_cells = _capturer_cells(state,viewer,candidates)
                    capture_index_built = true
                holder = capture_cells.get(cell,{})
            if holder.is_empty() and kind=="shipyard":
                var pier: Variant = Economy.coastal_capture_cells(state,viewer).get(cell)
                if pier is Vector2i:
                    holder = _capturer_at(state,viewer,pier)
            if not holder.is_empty():
                var left: int = Economy.capture_left(site,viewer,holder["id"])
                var strength: int = Economy.capture_strength(holder)
                var turns: int = ceili(float(left)/strength)
                item["capture_pending"] = true
                item["capture_cell"] = holder["pos"]
                item["capture_left"] = left
                item["capture_strength"] = strength
                item["caption"] = "Captura %d/%d · %s" % [Economy.CAPTURE_POINTS-left,Economy.CAPTURE_POINTS,
                    "Falta 1 turno" if turns==1 else "Faltan %d turnos" % turns]
                item["status"] = "capture"
        elif allied:
            if kind != "city":
                item["status"] = "wait"
                item["caption"] = "Base de tu aliado"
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

# Missing, string, bool or out-of-range owner values are unknown, not
# neutral or friendly. Never let integer coercion bypass fog.
static func _typed_owner(site: Dictionary) -> int:
    var value: Variant = site.get("owner")
    return value if value is int and value in [-1,0,1] else -2

static func _valid_kind(site: Dictionary,modern: bool) -> bool:
    var kind: Variant = site.get("kind")
    return kind is String and (kind in ["city","factory"] or (modern and kind in Economy.MODERN_PRODUCERS))

# Shared typed presentation boundary. Actual capture remains engine-owned.
static func is_friendly_capturer(unit: Variant,viewer: int) -> bool:
    if viewer not in [0,1] or not unit is Dictionary:
        return false
    var uid: Variant = unit.get("id")
    return uid is String and not uid.is_empty() and uid.length()<=64 and unit.get("pos") is Vector2i and unit.get("faction") is int and unit["faction"]==viewer and unit.get("hp") is int and unit["hp"]>0 and unit["hp"]<=10000 and unit.get("role") is String and Economy.can_capture(unit)

static func _capturer_at(state: Dictionary,viewer: int,cell: Vector2i) -> Dictionary:
    var units: Variant = state.get("units",[])
    if not units is Array:
        return {}
    for unit in units:
        if unit is Dictionary and unit.get("pos") == cell and is_friendly_capturer(unit,viewer):
            return unit
    return {}

static func _capturer_cells(state: Dictionary,viewer: int,sites: Array) -> Dictionary:
    var result: Dictionary = {}
    var units: Variant = state.get("units",[])
    if not units is Array:
        return result
    # Only test capture capability for occupants of actual non-owned sites;
    # an army far from every facility incurs no role/domain queries.
    var targets: Dictionary = {}
    for site in sites:
        if site is Dictionary and site.get("pos") is Vector2i:
            var owner: int = _typed_owner(site)
            if owner != -2 and owner != viewer:
                targets[site["pos"]] = true
    for unit in units:
        if unit is Dictionary and targets.has(unit.get("pos")) and is_friendly_capturer(unit,viewer):
            result[unit["pos"]] = unit
    return result

# Read-only status for the actual owned facility, not a caller-provided site.
# This avoids recomputing map visibility in already authorized inspection.
static func owned_factory_status(state: Dictionary, cell: Vector2i, viewer: int) -> String:
    if viewer not in [0,1] or not state.get("economy") is Dictionary or not state.get("terrain") is Array or not Rules.inside(cell,state["terrain"]):
        return "unknown"
    var economy: Dictionary = state["economy"]
    var mode: Variant = economy.get("modern",false)
    if not mode is bool or not economy.get("sites",[]) is Array:
        return "unknown"
    var site: Dictionary = Economy.site_at(economy,cell)
    if site.is_empty() or _typed_owner(site) != viewer or not _valid_kind(site,mode) or site["kind"] == "city":
        return "unknown"
    if action_phase(state)!="active":
        return "wait"
    return _own_factory_status(state,site,viewer,mode)

static func _own_factory_status(state: Dictionary, site: Dictionary, viewer: int, modern: bool) -> String:
    var economy: Dictionary = state["economy"]
    var produced: Variant = site.get("produced_turn")
    var turn: Variant = economy.get("turn")
    if not produced is int or not turn is int or produced < -1 or turn < 0 or produced > turn:
        return "blocked"
    if produced == turn:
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
    var funds: Variant = economy.get("credits",[])
    if funds is Array and funds.size()==2 and funds[viewer] is int and funds[viewer]>=0 and funds[viewer]<min_cost:
        return "funds"
    return "blocked"
