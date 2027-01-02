extends RefCounted
class_name TarvokaObjectivesRadarData

const Rules = preload("res://scripts/core/Rules.gd")
const Navigation = preload("res://scripts/ui/QuickUnitNavigation.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const SiteOverlays = preload("res://scripts/ui/SiteOverlayData.gd")
const ReviewVisibility = preload("res://scripts/ui/BattleReviewVisibility.gd")

const MAX_ALERT_ROWS := 12

# Read-only operational radar. No fictitious victory conditions, invisible
# enemies, live enemy property changes, fuel/ammo guesses or hidden routes.
# "Main mission" is derived from the active mode's actual win condition.
static func build(state: Dictionary, viewer: int = 0) -> Dictionary:
    return _build(state,viewer,null)

# Internal path used only by the combined drawer builder. The public
# entrypoint never accepts external vision or roster overrides.
static func _build(state: Dictionary, viewer: int, context: Variant) -> Dictionary:
    var empty := {"valid":false,"heading":"","summary":"","objective":"","details":"",
        "sites":[],"relays":[],"alerts":[],"income":0,"owned_cities":0,
        "owned_bases":0,"alert_count":0}
    if viewer not in [0,1] or not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]) or not state.get("units") is Array:
        return empty
    var data: Dictionary = empty.duplicate(true)
    data["valid"] = true
    data["heading"] = "RADAR DE OBJETIVOS"
    var game_finished: bool = ReviewVisibility.finished(state)
    var economy: Dictionary = state["economy"] if state.get("economy") is Dictionary else {}
    # Sites and relay owners use exactly the same internally derived sight.
    var projection: Dictionary = context["strategic"] if context is Dictionary else SiteOverlays.strategic_projection(state,viewer)
    var funds: Variant = economy.get("credits")
    var credits: String = "—"
    if funds is Array and funds.size() == 2 and funds[viewer] is int and funds[viewer] >= 0:
        credits = str(funds[viewer])
    var friendly: Array[Dictionary] = context["friendly"] if context is Dictionary else Navigation.public_friendly_rows(state,viewer)
    data["summary"] = "Unidades: %d · Créditos: %s" % [friendly.size(),credits]
    if state.get("control") is Dictionary:
        var control: Dictionary = state["control"]
        var scores: Variant = control.get("scores")
        var target_value: Variant = control.get("target")
        if (scores is Array and scores.size() == 2 and scores[0] is int and scores[0] >= 0
                and scores[1] is int and scores[1] >= 0 and target_value is int and target_value > 0):
            var my_signal: int = scores[viewer]
            var target: int = target_value
            data["objective"] = "Señal táctica · %d / %d · Rival %d" % [my_signal,target,scores[1-viewer]]
            var timing := "al terminar tu turno"
            if control.get("round_scoring") == true:
                timing = "al cerrar la ronda"
            data["details"] = "Termina el turno con una unidad terrestre sobre un relé para capturarlo. Cada relé propio suma 1 punto %s." % timing
            if control.get("fair_round") == true:
                data["details"] += " En caso de empate, la partida continúa."
            data["details"] += " También ganas si el rival se queda sin unidades."
        else:
            data["objective"] = "Control de relés"
            data["details"] = "Asegura los objetivos del mapa."
        var fog: bool = ReviewVisibility.fog_active(state)
        var visible: Dictionary = projection["visible"]
        var nodes: Variant = control.get("nodes")
        for node in (nodes if nodes is Array else []):
            if not node is Dictionary or not node.get("pos") is Vector2i or not Rules.inside(node["pos"],state["terrain"]):
                continue
            var position: Vector2i = node["pos"]
            # Relay positions are public objectives; owner is observable only
            # under current line of sight in active fog. Only an authoritative
            # terminal winner permits the same read-only review as the map.
            var owner_known: bool = not fog or visible.has(position)
            var raw_owner: Variant = node.get("owner")
            var owner: int = raw_owner if owner_known and raw_owner is int and raw_owner in [-1,0,1] else -2
            data["relays"].append({"pos":position,"owner":owner,
                "label":"Relé (%d,%d)" % [position.x+1,position.y+1],
                "status":_owner_label(owner,viewer)})
    else:
        data["objective"] = "Neutralizar el ejército rival"
        data["details"] = "Objetivo principal: derrotar las fuerzas enemigas. La conquista de ciudades no sustituye la condición de victoria."
    if game_finished:
        data["details"] = ("Victoria conseguida." if int(state["winner"]) == viewer else "Batalla terminada.") + " " + data["details"]

    # All owned cities are public even under fog. Reuse the typed marker
    # income instead of rescanning raw/coerced ownership records.
    var sites: Array = projection["sites"] if economy.get("modern",false) is bool else []
    for site in sites:
        if not site is Dictionary:
            continue
        var kind: String = str(site.get("kind",""))
        var pos: Vector2i = site.get("pos",Vector2i(-1,-1))
        var owner: int = int(site.get("owner",-2))
        var category: String = "Ciudad" if kind == "city" else _site_name(kind)
        var status: String = _owner_label(owner,viewer)
        if kind == "city" and owner == viewer:
            data["owned_cities"] += 1
            data["income"] += int(site.get("income",0))
        elif kind != "city" and owner == viewer:
            data["owned_bases"] += 1
        if bool(site.get("capture_pending",false)):
            status = site["caption"]
        elif owner == viewer and kind != "city":
            status = _factory_status(str(site.get("status","")))
        var row := {
            "pos":pos, "kind":kind,"label":"%s (%d,%d)" % [category,pos.x+1,pos.y+1],
            "status":status,"owner":owner,
            "income":int(site.get("income",0)) if kind == "city" else 0,
            "capture_pending":bool(site.get("capture_pending",false)),
            "priority":0 if bool(site.get("capture_pending",false)) else (
                1 if owner in [-1,1-viewer] else (2 if owner == -2 else 3))
        }
        data["sites"].append(row)
    data["sites"].sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
        if int(a["priority"]) != int(b["priority"]):
            return int(a["priority"]) < int(b["priority"])
        if str(a["kind"]) == "city" and str(b["kind"]) != "city":
            return true
        if str(a["kind"]) != "city" and str(b["kind"]) == "city":
            return false
        return int(a["pos"].y*10000+a["pos"].x) < int(b["pos"].y*10000+b["pos"].x))
    if not economy.is_empty():
        data["summary"] += " · %d %s (+%d/turno)" % [int(data["owned_cities"]),"ciudad" if int(data["owned_cities"]) == 1 else "ciudades",int(data["income"])]
    # Read only friendly unit supplies; never infer enemy ammo, HP or fuel from
    # unseen combatants. Alerts are symptoms, not fictitious danger predictions.
    for unit in friendly:
        var hp: int = unit["hp"]
        var role: String = str(unit.get("role",""))
        var condition := ""
        var urgency := 3
        var wounds: int = Navigation.wounds(unit)
        if wounds == 0:
            condition = "Vida crítica (%d PV)" % hp
            urgency = 0
        elif wounds == 1:
            condition = "Unidad dañada (%d PV)" % hp
            urgency = 2
        var supplies: String = Logistics.alert(unit)
        if not supplies.is_empty():
            if not condition.is_empty():
                condition += " · "
            condition += supplies
            if supplies.contains("AGOTADA") or supplies.contains("SIN COMBUSTIBLE"):
                urgency = 0
            else:
                urgency = mini(urgency,1)
        if condition.is_empty():
            continue
        var position = unit.get("pos",null)
        if not position is Vector2i:
            continue
        data["alerts"].append({
            "id":str(unit.get("id","")),"pos":position,"role":role,
            "label":"%s · %s" % [str(unit.get("id","")),Roles.label(role)],
            "status":condition,"urgency":urgency
        })
    data["alerts"].sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
        if int(a["urgency"]) != int(b["urgency"]):
            return int(a["urgency"]) < int(b["urgency"])
        return str(a["id"]) < str(b["id"]))
    data["alert_count"] = data["alerts"].size()
    if data["alerts"].size() > MAX_ALERT_ROWS:
        data["alerts"].resize(MAX_ALERT_ROWS)
    return data

static func _owner_label(owner: int, viewer: int) -> String:
    if owner == viewer:
        return "Aliada"
    if owner == 1-viewer:
        return "Enemiga"
    if owner == -1:
        return "Neutral"
    return "Control sin confirmar"

static func _site_name(kind: String) -> String:
    return preload("res://scripts/ui/SiteNames.gd").of(kind)

static func _factory_status(value: String) -> String:
    return str({
        "ready":"Producción disponible","used":"Ya produjo este turno",
        "wait":"Esperando turno","funds":"Fondos insuficientes",
        "blocked":"Producción bloqueada"
    }.get(value,"Instalación aliada"))
