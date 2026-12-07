extends RefCounted
class_name TarvokaSiteInteractionData

const SiteOverlays = preload("res://scripts/ui/SiteOverlayData.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const ReviewVisibility = preload("res://scripts/ui/BattleReviewVisibility.gd")

# This is an intelligence-limited, read-only view of a selected site.
# It only lists friendly capturers; never schedules movement or spends money.
# Manhattan distance is a sorting heuristic, NOT a travel-time estimate.
const MAX_VISIBLE_CAPTURERS := 8

static func describe(state: Dictionary, cell: Vector2i, viewer: int = 0) -> Dictionary:
    if viewer not in [0,1] or not state.get("terrain") is Array or not Rules.inside(cell,state["terrain"]):
        return {}
    var marker: Dictionary = SiteOverlays.snapshot_at(state,cell,viewer)
    if marker.is_empty():
        return {} # Undiscovered site, even if the underlying state contains it.
    var site_kind: String = str(marker.get("kind",""))
    var owner: int = int(marker.get("owner",-2))
    var names := {
        "city":"Ciudad","factory":"Taller","armor_plant":"Taller de Blindados",
        "artillery_depot":"Taller de Blindados","drone_center":"Centro de drones",
        "airbase":"Aeródromo","shipyard":"Astillero"
    }
    var owner_label := "sin confirmar"
    match owner:
        0:
            owner_label = "aliado" if viewer == 0 else "enemigo"
        1:
            owner_label = "aliado" if viewer == 1 else "enemigo"
        -1:
            owner_label = "neutral"
    var winner: Variant = state.get("winner",-1)
    var faction: Variant = state.get("faction",-1)
    var active: bool = winner is int and winner == -1 and faction is int and faction in [0,1] and state.get("units") is Array
    var phase: String = "active" if active else ("review" if ReviewVisibility.finished(state) else "unavailable")
    var detail: String = "Propietario %s." % owner_label
    if site_kind == "city":
        if active:
            detail += " +%d créditos para su propietario al iniciar turno." % int(marker.get("income",0))
        else:
            detail += " Valor de ingresos: +%d créditos/turno." % int(marker.get("income",0))
    elif owner == viewer:
        detail += " %s." % (str(marker.get("caption","Base propia")) if active else "Instalación propia")
    else:
        detail += " Instalación militar."
    if active and bool(marker.get("capture_pending",false)):
        detail += " Captura pendiente: se resuelve al terminar turno."
    if phase == "review":
        detail += " Partida terminada · Solo revisión."
    elif not active:
        detail += " Acciones no disponibles."
    var cap_units: Array = []
    for unit in (state.get("units",[]) if active else []):
        if not unit is Dictionary or int(unit.get("faction",-1)) != viewer:
            continue
        if not Economy.can_capture(unit):
            continue
        var position = unit.get("pos",null)
        if not position is Vector2i:
            continue
        cap_units.append({
            "id":str(unit.get("id","")),
            "role":str(unit.get("role","")),
            "label":Roles.label(str(unit.get("role",""))),
            "pos":position,
            "distance":absi(position.x-cell.x)+absi(position.y-cell.y),
            "at_site":position == cell,
            "reachable_now":false,
            "ready":int(state.get("faction",-1)) == viewer and not bool(unit.get("moved",false)) and not bool(unit.get("acted",false))
        })
    cap_units.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
        if int(a["distance"]) != int(b["distance"]):
            return int(a["distance"]) < int(b["distance"])
        return str(a["id"]) < str(b["id"])
    )
    var total: int = cap_units.size()
    if total > MAX_VISIBLE_CAPTURERS:
        cap_units.resize(MAX_VISIBLE_CAPTURERS)
    # The authoritative tactical hints validate terrain, road discounts,
    # occupancy, fog, remaining movement and turn ownership.
    if active and int(state.get("faction",-1)) == viewer:
        var ready_ids: Array[String] = []
        for unit in cap_units:
            # Spent and occupying capturers need no movement projection.
            if not bool(unit["at_site"]) and bool(unit["ready"]):
                ready_ids.append(str(unit["id"]))
        var movement: Dictionary = Hints.movement_for_units(state,ready_ids)
        for unit in cap_units:
            if not bool(unit["at_site"]) and bool(unit["ready"]):
                unit["reachable_now"] = movement.get(str(unit["id"]),{}).has(cell)
    return {
        "valid":true,"pos":cell,"kind":site_kind,"action_phase":phase,
        "title":str(names.get(site_kind,"Instalación")),
        "owner":owner, "owner_known":bool(marker.get("owner_known",false)),
        "friendly":owner == viewer,
        "owner_name":Identity.name_for(state,owner) if owner in [0,1] else "",
        "owner_emblem":Identity.index_for(Identity.key_for(state,owner)) if owner in [0,1] else -1,
        "detail":detail,"income":int(marker.get("income",0)),
        "status":str(marker.get("status","unknown")) if active else ("city" if site_kind=="city" else "wait"),
        "capture_pending":active and bool(marker.get("capture_pending",false)),
        "production":active and site_kind != "city" and owner == viewer,
        "capturers":cap_units,"capturer_count":total
    }
