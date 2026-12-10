extends RefCounted
class_name TarvokaTacticalAlertsData

# Battlefield attention queue, never a tactical oracle. Every row is sourced
# from a friendly unit or a publicly observable site/relay. Navigation is
# advisory only; no move, capture, production or end-turn action is issued.
const Rules = preload("res://scripts/core/Rules.gd")
const Navigation = preload("res://scripts/ui/QuickUnitNavigation.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const SiteOverlays = preload("res://scripts/ui/SiteOverlayData.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const ReviewVisibility = preload("res://scripts/ui/BattleReviewVisibility.gd")
const Radar = preload("res://scripts/ui/ObjectivesRadarData.gd")

const MAX_ROWS := 24
const MAX_OBJECTIVES := 6
const MAX_MAP_MARKERS := 80

# Markers are a compact presentation-only subset of the same alerts displayed
# in the drawer. Never generate them from enemy units or private site state.
static func _map_markers(rows: Array[Dictionary]) -> Array[Dictionary]:
    var markers: Array[Dictionary] = []
    var visited: Dictionary = {}
    for row in rows:
        var urgency: int = int(row.get("urgency",5))
        if urgency > 3:
            continue # Objective pins are already rendered separately.
        var kind: String = str(row.get("kind",""))
        var pos: Vector2i = row.get("pos",Vector2i(-1,-1))
        var uid: String = str(row.get("id",""))
        var key: String = ("unit:"+uid) if kind == "unit" else (
            "site:%d:%d" % [pos.x,pos.y])
        if visited.has(key):
            continue # Critical supply always wins over idle on the same unit.
        visited[key] = true
        var tone := "idle"
        if urgency == 0:
            tone = "critical"
        elif kind == "site" and urgency == 1:
            tone = "production"
        elif kind == "site" and urgency == 2:
            tone = "capture"
        elif urgency == 1:
            tone = "warning"
        markers.append({"kind":kind,"pos":pos,"id":uid,"tone":tone})
        if markers.size() == MAX_MAP_MARKERS:
            break
    return markers

static func _add(rows: Array[Dictionary], category: String, id: String,
        pos: Vector2i, title: String, description: String, priority: int) -> void:
    rows.append({
        "kind":category,"id":id,"pos":pos,"label":title,
        "status":description,"urgency":priority
    })

# Only this entrypoint creates the context for both native drawer tabs.
# Sight and confirmed friendly rows are derived internally from the exact
# state/viewer. The individual public projections remain independent.
static func build_drawer(state: Dictionary, viewer: int = 0, vs_ai: bool = false) -> Dictionary:
    if viewer not in [0,1] or not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]) or not state.get("units") is Array:
        return {"overview":Radar.build(state,viewer),"priorities":build(state,viewer,vs_ai)}
    var context: Dictionary = {"strategic":SiteOverlays.strategic_projection(state,viewer),
        "friendly":Navigation.public_friendly_rows(state,viewer)}
    return {"overview":Radar._build(state,viewer,context),
        "priorities":_build(state,viewer,vs_ai,context)}

# Compose only fog-safe marker records. No caller-supplied sight and no
# raw enemy rows leave this boundary, even in an active hidden battle.
static func build_minimap_context(state: Dictionary, viewer: int, vs_ai: bool = false) -> Dictionary:
    var result: Dictionary = {"fog":false,"visible":{},"explored":{},"units":[],"markers":[]}
    if viewer not in [0,1] or not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]):
        return result
    var fog: bool = ReviewVisibility.fog_active(state)
    var sight: Dictionary = Visibility.sight_snapshot(state,viewer) if fog else {}
    result["fog"] = fog
    result["visible"] = sight.get("visible",{})
    result["explored"] = sight.get("explored",{})
    var friendly: Array[Dictionary] = []
    for unit in Navigation.confirmed_living_rows(state):
        var cell: Vector2i = unit["pos"]
        var side: int = unit["faction"]
        if side == viewer:
            friendly.append(unit)
        elif fog and not result["visible"].has(cell):
            continue
        result["units"].append({"pos":cell,"faction":side})
    var context: Dictionary = {"friendly":friendly,"sight":sight if fog else null}
    result["markers"] = _build(state,viewer,vs_ai,context)["markers"]
    return result

static func build(state: Dictionary, viewer: int = 0, vs_ai: bool = false) -> Dictionary:
    return _build(state,viewer,vs_ai,null)

static func _build(state: Dictionary, viewer: int, vs_ai: bool, context: Variant) -> Dictionary:
    var output := {
        "valid":false,"active":false,"total":0,"urgent":0,"supplies":0,
        "ready_units":0,"ready_bases":0,"objectives":0,"capture_pending":0,
        "rows":[],"overflow":0,"markers":[],"marker_count":0
    }
    if viewer not in [0,1] or not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]) or not state.get("units") is Array:
        return output
    var turn_side: Variant = state.get("faction")
    var winner: Variant = state.get("winner")
    if not turn_side is int or turn_side not in [0,1] or not winner is int or winner not in [-1,0,1] or (vs_ai and viewer != 0):
        return output
    output["valid"] = true
    # A solo player's screen must never display enemy logistics or actions,
    # including in the short period when the AI owns the active phase.
    if winner != -1 or (vs_ai and turn_side != viewer):
        return output
    output["active"] = true
    var rows: Array[Dictionary] = []
    var can_order: bool = turn_side == viewer and Opening.can_order(state)
    var friendly: Array[Dictionary] = context["friendly"] if context is Dictionary else Navigation.public_friendly_rows(state,viewer)
    for unit in friendly:
        var pos: Vector2i = unit["pos"]
        var uid: String = unit["id"]
        var role: String = str(unit.get("role",""))
        var title: String = "%s · %s" % [uid,Roles.label(role)]
        var supply: String = Logistics.alert(unit)
        var hp: int = int(unit.get("hp",0))
        if not supply.is_empty() or hp <= 5:
            var parts: Array[String] = []
            if hp <= 3:
                parts.append("VIDA CRÍTICA: %d HP" % hp)
            elif hp <= 5:
                parts.append("Vida baja: %d HP" % hp)
            if not supply.is_empty():
                parts.append(supply)
                output["supplies"] = int(output["supplies"]) + 1
            var critical: bool = hp <= 3 or supply.contains("AGOTADA") or supply.contains("SIN COMBUSTIBLE")
            _add(rows,"unit",uid,pos,title," · ".join(parts),0 if critical else 1)
            if critical:
                output["urgent"] = int(output["urgent"]) + 1
        # A legacy omission of moved is legal; explicit malformed flags
        # never create a ready alert. Genuine supply/HP warnings remain.
        var moved: Variant = unit.get("moved",false)
        var acted: Variant = unit.get("acted")
        if can_order and moved is bool and acted is bool and not acted and Turns.can_act(unit,viewer):
            output["ready_units"] = int(output["ready_units"]) + 1
            var note := "Movimiento ya usado; ataque posible si el arma lo permite" if moved else "Aún sin orden de este turno"
            _add(rows,"unit",uid,pos,title,note,3)

    var projection: Dictionary
    if context is Dictionary:
        projection = context["strategic"] if context.has("strategic") else SiteOverlays._strategic_projection(state,viewer,context.get("sight"))
    else:
        projection = SiteOverlays.strategic_projection(state,viewer)
    var site_rows: Array = projection["sites"]
    for site in site_rows:
        if not site is Dictionary:
            continue
        var pos = site.get("pos",null)
        if not pos is Vector2i:
            continue
        var kind: String = str(site.get("kind",""))
        var side: int = int(site.get("owner",-2))
        if bool(site.get("capture_pending",false)):
            output["capture_pending"] = int(output["capture_pending"]) + 1
            _add(rows,"site","",pos,
                "Captura pendiente (%d,%d)" % [pos.x+1,pos.y+1],
                "Se resolverá al finalizar el turno; no es una captura instantánea",2)
        if can_order and side == viewer and kind != "city" and str(site.get("status","")) == "ready":
            output["ready_bases"] = int(output["ready_bases"]) + 1
            _add(rows,"site","",pos,
                "%s (%d,%d)" % [Radar._site_name(kind),pos.x+1,pos.y+1],
                "Producción disponible; entra en Producción para elegir unidad",1)

    # Objective pins are filtered by CURRENT visibility. A remembered site
    # with an unknown owner is never labeled "enemy-controlled" or "neutral".
    var objective_count := 0
    for site in site_rows:
        if objective_count >= MAX_OBJECTIVES:
            break
        if not site is Dictionary:
            continue
        var side: int = int(site.get("owner",-2))
        if side == viewer or side == -2:
            continue
        var pos: Vector2i = site["pos"]
        var what: String = "Ciudad" if str(site.get("kind","")) == "city" else Radar._site_name(str(site.get("kind","")))
        _add(rows,"site","",pos,
            "%s (%d,%d)" % [what,pos.x+1,pos.y+1],
            "Instalación neutral por capturar" if side == -1 else "Instalación rival conocida",5)
        objective_count += 1
        output["objectives"] = int(output["objectives"]) + 1
    if state.get("control") is Dictionary and state["control"].get("nodes") is Array:
        var fogged: bool = Visibility.enabled(state)
        var visible: Dictionary = projection["visible"]
        for point in state["control"].get("nodes",[]):
            if objective_count >= MAX_OBJECTIVES:
                break
            if not point is Dictionary or not point.get("pos") is Vector2i or not point.get("owner") is int or point["owner"] not in [-1,0,1]:
                continue
            var pos: Vector2i = point["pos"]
            if not Rules.inside(pos,state["terrain"]) or (fogged and not visible.has(pos)):
                continue
            var owner: int = point["owner"]
            if owner == viewer:
                continue
            _add(rows,"relay","",pos,
                "Relé (%d,%d)" % [pos.x+1,pos.y+1],
                "Relé neutral visible" if owner == -1 else "Relé rival visible",4)
            objective_count += 1
            output["objectives"] = int(output["objectives"]) + 1

    # Tie-breaking by location then ID makes a 40x30 battle stable while
    # scrolling; crucial shortages always precede idle-unit reminders.
    rows.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
        if int(a["urgency"]) != int(b["urgency"]):
            return int(a["urgency"]) < int(b["urgency"])
        var pa: Vector2i = a["pos"]
        var pb: Vector2i = b["pos"]
        if pa.y != pb.y:
            return pa.y < pb.y
        if pa.x != pb.x:
            return pa.x < pb.x
        return str(a.get("id","")) < str(b.get("id",""))
    )
    output["total"] = rows.size()
    # Derive before truncating the drawer's rows: a 40x30 battle may have
    # dozens of ready units beyond the first 24 text entries.
    output["markers"] = _map_markers(rows)
    output["marker_count"] = output["markers"].size()
    output["overflow"] = maxi(0,rows.size()-MAX_ROWS)
    if rows.size() > MAX_ROWS:
        rows.resize(MAX_ROWS)
    output["rows"] = rows
    return output
