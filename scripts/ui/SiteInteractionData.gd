extends RefCounted
class_name TarvokaSiteInteractionData

const SiteOverlays = preload("res://scripts/ui/SiteOverlayData.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")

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
        "city":"Ciudad","factory":"Cuartel","armor_plant":"Taller de Blindados",
        "artillery_depot":"Taller de Blindados","drone_center":"Centro de drones",
        "airbase":"Base aérea","shipyard":"Astillero"
    }
    var owner_label := "sin confirmar"
    match owner:
        0:
            owner_label = "aliado" if viewer == 0 else "enemigo"
        1:
            owner_label = "aliado" if viewer == 1 else "enemigo"
        -1:
            owner_label = "neutral"
    var turn_side: Variant = state.get("faction",-1)
    var phase: String = SiteOverlays.action_phase(state)
    var active: bool = phase == "active"
    var detail: String = "Propietario %s." % owner_label
    if site_kind == "city":
        detail += (" +%d créditos para su propietario al iniciar turno." if active else " Ingreso base: +%d créditos por turno (solo consulta).") % int(marker.get("income",0))
    elif owner == viewer:
        detail += " %s." % (str(marker.get("caption","Base propia")) if active else "Instalación propia")
    else:
        detail += " Instalación militar."
    if active and bool(marker.get("capture_pending",false)):
        detail += " %s." % marker["caption"]
    if phase == "review":
        detail += " Partida terminada · Solo revisión."
    elif not active:
        detail += " Acciones no disponibles."
    # A shore party has already reached the assigned pier. SiteActionBar
    # requires distance zero for a unit that is holding the capture point.
    var objective: Vector2i = marker.get("capture_cell",cell)
    var cap_units: Array = []
    for unit in (state.get("units",[]) if active else []):
        if not SiteOverlays.is_friendly_capturer(unit,viewer):
            continue
        var position: Vector2i = unit["pos"]
        if not Rules.inside(position,state["terrain"]):
            continue
        # Readiness is stricter than capture eligibility. An occupying
        # infantry unit may still capture after moving, but malformed action
        # flags must never advertise movement or enter the pathfinder.
        # Legacy role saves intentionally omit moved; Turns.can_move uses
        # false for that absence. Explicit null or non-bool remains invalid.
        var moved: Variant=unit.get("moved",false)
        var acted: Variant=unit.get("acted")
        var ready: bool=turn_side==viewer and moved is bool and acted is bool and not moved and not acted
        cap_units.append({
            "id":str(unit.get("id","")),
            "role":str(unit.get("role","")),
            "label":Roles.label(str(unit.get("role",""))),
            "pos":position,
            "distance":absi(position.x-objective.x)+absi(position.y-objective.y),
            "at_site":position == objective,
            "reachable_now":false,
            "ready":ready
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
    if active and turn_side == viewer:
        var ready_ids: Array[String] = []
        for unit in cap_units:
            # Spent and occupying capturers need no movement projection.
            if not bool(unit["at_site"]) and bool(unit["ready"]):
                ready_ids.append(str(unit["id"]))
        var movement: Dictionary = Hints.movement_for_units(state,ready_ids)
        for unit in cap_units:
            if not bool(unit["at_site"]) and bool(unit["ready"]):
                unit["reachable_now"] = movement.get(str(unit["id"]),{}).has(objective)
    var response: Dictionary = {
        "valid":true,"pos":cell,"kind":site_kind,"action_phase":phase,
        "title":str(names.get(site_kind,"Instalación")),
        "owner":owner, "owner_known":bool(marker.get("owner_known",false)),
        "friendly":owner == viewer,
        "owner_name":Identity.name_for(state,int(marker.get("seat",owner))) if owner in [0,1] else "",
        "owner_emblem":Identity.index_for(Identity.key_for(state,int(marker.get("seat",owner)))) if owner in [0,1] else -1,
        "detail":detail,"income":int(marker.get("income",0)),
        "status":str(marker.get("status","unknown")) if active else ("city" if site_kind == "city" else "wait"),
        "capture_pending":active and bool(marker.get("capture_pending",false)),
        "production":active and site_kind != "city" and owner == viewer and not marker.get("allied",false),
        "capturers":cap_units,"capturer_count":total
    }
    if response["capture_pending"]:
        response["capture_left"] = marker["capture_left"]
        response["capture_strength"] = marker["capture_strength"]
    return response
