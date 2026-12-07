extends RefCounted
class_name TarvokaMoveRiskComparison

# Advisory-only BEFORE confirming a legal move. Reuse the existing visible-
# enemy threat inspector and real terrain cover; this is not a prediction of
# hidden enemy orders or guaranteed future damage.
const Rules = preload("res://scripts/core/Rules.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Threat = preload("res://scripts/ui/ThreatAwarenessData.gd")

static func evaluate(state: Dictionary, pending: Dictionary,
        viewer: int = 0, vs_ai: bool = false) -> Dictionary:
    var invalid: Dictionary = {"valid":false}
    if not pending.get("kind") is String or pending["kind"] != "move" or not Threat.active_view(state,viewer,vs_ai):
        return invalid
    if not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]) or not state.get("units") is Array:
        return invalid
    if not pending.get("unit_id") is String:
        return invalid
    var unit_id: String = pending["unit_id"]
    var destination = pending.get("cell",null)
    if unit_id.is_empty() or not destination is Vector2i or not Rules.inside(destination,state["terrain"]):
        return invalid
    # Check actor identity and position before invoking the core hints.
    var source: Vector2i = Vector2i(-1,-1)
    for unit in state["units"]:
        if unit is Dictionary and unit.get("id") is String and unit["id"] == unit_id and unit.get("faction") is int and unit["faction"] == viewer and unit.get("hp") is int and unit["hp"] > 0:
            if not unit.get("pos") is Vector2i:
                return invalid
            source = unit["pos"]
            break
    if not Rules.inside(source,state["terrain"]) or source == destination:
        return invalid
    # Confirmations can become stale after a restored save or another action.
    # Never describe an illegal destination as if it were reachable.
    var legal_moves: Dictionary = Hints.for_unit(state,unit_id).get("moves",{})
    if not legal_moves.has(destination):
        return invalid
    # This calculation intentionally works without enabling the optional
    # full-map "Riesgo" overlay. The panel is shown only for a pending move.
    var risk: Dictionary = Threat.preview(state,unit_id,viewer,vs_ai)
    var cells: Dictionary = risk.get("cells",{})
    if not bool(risk.get("valid",false)) or not cells.has(source) or not cells.has(destination):
        return invalid
    var current: Dictionary = cells[source]
    var target: Dictionary = cells[destination]
    var current_threats: int = int(current.get("threats",0))
    var next_threats: int = int(target.get("threats",0))
    var current_cover: int = int(current.get("cover",0))
    var next_cover: int = int(target.get("cover",0))
    var threat_delta: int = next_threats-current_threats
    var cover_delta: int = next_cover-current_cover
    var tier := "same"
    var headline := "EXPOSICIÓN CONOCIDA SIN CAMBIOS"
    if threat_delta > 0:
        tier = "higher"
        headline = "MAYOR EXPOSICIÓN A ENEMIGOS VISIBLES"
    elif threat_delta < 0:
        tier = "lower"
        headline = "MENOR EXPOSICIÓN CONOCIDA"
    elif cover_delta > 0:
        tier = "cover_up"
        headline = "COBERTURA DEFENSIVA MEJORADA"
    elif cover_delta < 0:
        tier = "cover_down"
        headline = "PIERDES COBERTURA DEFENSIVA"
    var caveat: String = ("Cálculo teórico: no se conoce la munición ni las órdenes del rival. "
        + ("La niebla puede ocultar otras amenazas." if bool(risk.get("fog",false))
            else "No garantiza que la casilla sea segura."))
    return {
        "valid":true,"unit_id":unit_id,"from":source,"to":destination,
        "move_cost":int(legal_moves[destination]),
        "threat_before":current_threats,"threat_after":next_threats,
        "threat_delta":threat_delta,"cover_before":current_cover,
        "cover_after":next_cover,"cover_delta":cover_delta,
        "tier":tier,"headline":headline,"caveat":caveat,
        "contacts":int(risk.get("contacts",0)),
        "fog":bool(risk.get("fog",false))
    }

# Validate the complete public quote before publishing a single metric.
# A contradictory/partial projection cannot retain a stale tactical warning.
static func valid_public_quote(value: Dictionary) -> bool:
    if not value.get("valid") is bool or not value["valid"] or not value.get("to") is Vector2i:
        return false
    var dest: Vector2i = value["to"]
    if dest.x < 0 or dest.y < 0:
        return false
    for field in ["threat_before","threat_after","threat_delta","cover_before","cover_after","cover_delta"]:
        if not value.get(field) is int:
            return false
    for field in ["threat_before","threat_after","cover_before","cover_after"]:
        if value[field] < 0:
            return false
    if value["threat_after"]-value["threat_before"] != value["threat_delta"] or value["cover_after"]-value["cover_before"] != value["cover_delta"]:
        return false
    var tier: String = "same"
    if value["threat_delta"] != 0:
        tier = "higher" if value["threat_delta"] > 0 else "lower"
    elif value["cover_delta"] != 0:
        tier = "cover_up" if value["cover_delta"] > 0 else "cover_down"
    return value.get("tier") is String and value["tier"] == tier and value.get("headline") is String and not value["headline"].is_empty() and value.get("caveat") is String and not value["caveat"].is_empty()

