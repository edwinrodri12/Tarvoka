extends RefCounted
class_name TarvokaUnitComparisonData

const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Tactics = preload("res://scripts/core/UnitTacticalProfile.gd")

# Price and numbers come from the actual production catalog. Previewing a
# candidate is read-only; Purchase still requires Economy.can_purchase.
static func candidate(state: Dictionary, site_pos: Vector2i, role: String, viewer: int = 0) -> Dictionary:
    if viewer not in [0,1] or not Roles.valid(role):
        return {}
    if not state.get("economy") is Dictionary:
        return {}
    var economy: Dictionary = state["economy"]
    if not economy.get("sites") is Array or not economy.get("credits") is Array or economy["credits"].size() != 2:
        return {}
    if economy.has("modern") and not economy["modern"] is bool:
        return {}
    var site: Dictionary = Economy.site_at(economy,site_pos)
    if site.is_empty() or not site.get("owner") is int or site["owner"] != viewer or not site.get("kind") is String:
        return {}
    var modern: bool = bool(economy.get("modern",false))
    if Economy.producer_for(role,modern) != str(site.get("kind","")):
        return {}
    var unit: Dictionary = Roles.make_unit("PREVIEW",viewer,site_pos,role)
    if unit.is_empty():
        return {}
    var price: int = Economy.cost(role)
    var funds: Array = economy["credits"]
    if not funds[viewer] is int or funds[viewer] < 0 or funds[viewer] > Economy.MAX_CREDITS:
        return {}
    var credits: int = funds[viewer]
    var winner: Variant = state.get("winner")
    var faction: Variant = state.get("faction")
    var phase_valid: bool = winner is int and winner in [-1,0,1] and faction is int and faction in [0,1]
    var allowed: bool = phase_valid and faction == viewer and Economy.can_purchase(state,site_pos,role)
    var explanation := "Disponible para producir" if allowed else "Producción no disponible"
    if not allowed:
        if not phase_valid:
            explanation = "Estado de turno no válido"
        elif winner != -1:
            explanation = "La batalla terminó"
        elif faction != viewer:
            explanation = "No es tu turno"
        elif not site.get("produced_turn") is int or not economy.get("turn") is int or economy["turn"] < 0 or site["produced_turn"] < -1 or site["produced_turn"] > economy["turn"]:
            explanation = "Estado de producción no válido"
        elif Economy.Progression.enabled(economy) and not Economy.Progression.allows(economy,site,role):
            explanation = "Requiere instalación %s · Mando → Evolución" % Economy.Progression.LEVELS[Economy.Progression.minimum(role)]
        elif site["produced_turn"] == economy["turn"]:
            explanation = "La instalación ya produjo este turno"
        elif credits < price:
            explanation = "Faltan %d créditos" % (price - credits)
        else:
            explanation = "Instalación ocupada o destino bloqueado"
    var target_domains: Array = Domains.targets(unit)
    var targets: String = "Sin ataque" if int(unit.get("attack",0)) <= 0 or target_domains.is_empty() else "/".join(target_domains)
    var fuel_capacity: int = Logistics.fuel_capacity(role) if modern else 0
    var ammo_capacity: int = Logistics.ammo_capacity(role) if modern else 0
    var tactical: Dictionary = Tactics.for_role(role,modern)
    return {
        "role":role,"name":Roles.label(role),"price":price,
        "available":allowed,"reason":explanation,"funds":credits,
        "hp":int(unit.get("hp",0)),"attack":int(unit.get("attack",0)),
        "defense":int(unit.get("defense",0)),"move":int(unit.get("move_points",0)),
        "vision":int(unit.get("vision",3)),
        "range_min":int(unit.get("attack_min_range",1)),
        "range_max":int(unit.get("attack_range",1)),
        "domain":Domains.domain(unit),"targets":targets,
        "can_capture":Economy.can_capture(unit),
        "ammo_capacity":ammo_capacity,"fuel_capacity":fuel_capacity,
        "note":Roles.counter_description(role),
        "road_fast":modern and Logistics.road_fast(unit),
        # U1: movement, target permission and range text come from the one
        # shared rule-derived profile (same text as dossier and army sheet).
        "armed":tactical["armed"],"one_way":tactical["one_way"],
        "moves_text":tactical["moves_text"],"attack_text":tactical["attack_text"],
        "range_text":tactical["range_text"],"tactical_lines":tactical["summary_lines"]
    }

static func compare(state: Dictionary, site_pos: Vector2i, left_role: String, right_role: String, viewer: int = 0) -> Dictionary:
    var left: Dictionary = candidate(state,site_pos,left_role,viewer)
    var right: Dictionary = candidate(state,site_pos,right_role,viewer) if not right_role.is_empty() else {}
    if left.is_empty():
        return {}
    var rows: Array = []
    for entry in [
        ["hp","VIDA"],["attack","ATAQUE"],["defense","DEFENSA"],
        ["move","MOVIMIENTO"],["vision","VISIÓN"],
        ["range_min","ALCANCE MÍN."],["range_max","ALCANCE MÁX."],
        ["price","PRECIO"]
    ]:
        var key: String = str(entry[0])
        rows.append({
            "metric":str(entry[1]),"left":int(left[key]),
            "right":int(right.get(key,0)) if not right.is_empty() else -1,
            "difference":int(left[key]) - int(right.get(key,0)) if not right.is_empty() else 0
        })
    return {"left":left,"right":right,"rows":rows}
