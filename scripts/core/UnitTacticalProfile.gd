extends RefCounted
class_name TarvokaUnitTacticalProfile

# U1 #1857: ONE read-only source for purchase, comparison and dossier text.
# Every field is derived from the engine's own rule tables and functions
# (UnitRoles / ModernArsenal stats, Domains.can_attack, Rules terrain costs,
# Weather traction, Logistics capacities, UrbanEconomy capture/price/producer,
# BattleActions one-way roles and CombatDoctrine reaction). Nothing is
# inferred from art or historical notes: there is no area damage, cargo or
# hidden vulnerability unless a rule implements it.
#
# The base profile depends only on the role (public information for any
# visible unit). Current situation (HP, ammo, fuel, acted flags) is NOT here;
# callers add it separately and only for their own units.

const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Actions = preload("res://scripts/core/BattleActions.gd")
const Doctrine = preload("res://scripts/core/CombatDoctrine.gd")

const DOMAIN_LABELS := {"ground":"Tierra","air":"Aire","naval":"Mar"}
const TERRAIN_LABELS := {"plain":"llanura","road":"carretera","forest":"bosque","mountain":"montaña","water":"agua"}
const TERRAIN_ORDER := ["plain","road","forest","mountain","water"]
const TRACTION_LABELS := {"foot":"a pie","wheeled":"ruedas","tracked":"orugas","air":"vuelo","naval":"navegación"}

static func all_roles() -> Array:
    var roles: Array = Roles.ORDER.duplicate()
    roles.append_array(Arsenal.ORDER)
    return roles

# modern: whether the battle uses the modern economy (fuel/ammo, producers).
static func for_role(role: String, modern: bool = true) -> Dictionary:
    var unit: Dictionary = Roles.make_unit("PROFILE", 0, Vector2i.ZERO, role)
    if unit.is_empty():
        return {}
    var domain: String = Domains.domain(unit)
    var attack: int = int(unit.get("attack", 0))
    var target_domains: Array = Domains.targets(unit)
    var armed: bool = attack > 0 and not target_domains.is_empty()
    var targets: Array = []
    var allowed_labels: Array = []
    for candidate in Domains.TYPES:
        var allowed: bool = armed and Domains.can_attack(unit, {"domain":candidate})
        targets.append({"domain":candidate, "label":str(DOMAIN_LABELS[candidate]), "allowed":allowed})
        if allowed:
            allowed_labels.append(str(DOMAIN_LABELS[candidate]))
    var traction: String = Weather.traction(unit)
    var road_fast: bool = modern and Logistics.road_fast(unit)
    var passable: Dictionary = {}
    for kind in TERRAIN_ORDER:
        passable[kind] = Rules.movement_cost_for(kind, domain)
    var range_min: int = int(unit.get("attack_min_range", 1))
    var range_max: int = int(unit.get("attack_range", 1))
    var one_way: bool = role in Actions.ONE_WAY_ROLES
    var reaction: int = Doctrine.reaction_percent(role) if Doctrine.valid(role) else Actions.RESPONSE_PERCENT
    var doctrine: Dictionary = Doctrine.profile(role)
    var profile := {
        "role":role, "code":Arsenal.code(role), "name":Roles.label(role),
        "function":Roles.counter_description(role),
        "hp":int(unit.get("hp", 0)), "attack":attack,
        "defense":int(unit.get("defense", 0)), "move":int(unit.get("move_points", 0)),
        "vision":int(unit.get("vision", 3)),
        "domain":domain, "domain_label":str(DOMAIN_LABELS.get(domain, "?")),
        "traction":traction, "traction_label":str(TRACTION_LABELS.get(traction, traction)),
        "passable":passable, "road_fast":road_fast,
        "armed":armed, "targets":targets,
        "range_min":range_min, "range_max":range_max,
        "blind_zone":maxi(0, range_min - 1) if armed else 0,
        # No rule applies splash damage: every attack hits exactly one target.
        "area_damage":false,
        "one_way":one_way,
        "reaction_pct":reaction if armed and not one_way else 0,
        "can_capture":Economy.can_capture(unit),
        "ammo_capacity":Logistics.ammo_capacity(role) if modern else 0,
        "fuel_capacity":Logistics.fuel_capacity(role) if modern else 0,
        "price":Economy.cost(role), "producer":Economy.producer_for(role, modern),
        "bonuses":_bonuses(role),
        "threatened_by":_threats(unit, modern),
        "countered_by":_counters(role),
        "catalog_size":(Arsenal.ORDER if modern else Roles.ORDER).size(),
        "strength":str(doctrine.get("strength", "")),
        "weakness":str(doctrine.get("weakness", "")),
    }
    profile["moves_text"] = moves_text(profile)
    profile["attack_text"] = attack_text(profile)
    profile["range_text"] = range_text(profile)
    profile["summary_lines"] = summary_lines(profile)
    profile["compact_text"] = compact_text(profile)
    var review: Dictionary = assessment(profile)
    profile["strengths"] = review["strengths"]
    profile["weaknesses"] = review["weaknesses"]
    return profile

# Who this unit beats and who beats it, measured with the real damage rule:
# the share of its health a full-strength unit loses to one attack on open
# ground. No opinions and no doctrine text. A pair counts when one side
# clearly takes more than the other; an attack the target cannot answer at
# all counts from a smaller blow.
const EDGE_MIN := 0.15
const FREE_HIT_MIN := 0.30

static func blow(attacker_role: String, target_role: String) -> float:
    var attacker: Dictionary = Roles.make_unit("A", 0, Vector2i.ZERO, attacker_role)
    var target: Dictionary = Roles.make_unit("B", 1, Vector2i.ONE, target_role)
    if attacker.is_empty() or target.is_empty() or int(attacker.get("attack", 0)) <= 0 or not Domains.can_attack(attacker, target):
        return 0.0
    return float(Roles.resolve(attacker, target)["damage"]) / float(maxi(1, int(target["hp"])))

static func matchups(role: String, modern: bool = true) -> Dictionary:
    var strong: Array = []
    var weak: Array = []
    for other in all_roles():
        if other == role or Economy.producer_for(other, modern).is_empty() or (modern and other in Roles.RETIRED):
            continue
        var dealt: float = blow(role, other)
        var taken: float = blow(other, role)
        var row := {"role":str(other), "label":Roles.label(str(other)), "dealt":dealt, "taken":taken,
            "domain":Domains.domain(Roles.make_unit("X", 0, Vector2i.ZERO, other))}
        var armed: bool = int(Roles.make_unit("X", 0, Vector2i.ZERO, other).get("attack", 0)) > 0
        # Unarmed targets are easy for everybody: they say little, so they
        # only fill the list when there is room.
        row["score"] = absf(dealt - taken) - (0.0 if armed else 1.0)
        if dealt - taken >= EDGE_MIN and (taken > 0.0 or dealt >= FREE_HIT_MIN):
            strong.append(row)
        elif taken - dealt >= EDGE_MIN and (dealt > 0.0 or taken >= FREE_HIT_MIN):
            weak.append(row)
    var best := func(a: Dictionary, b: Dictionary) -> bool:
        return a["score"] > b["score"] if a["score"] != b["score"] else str(a["role"]) < str(b["role"])
    strong.sort_custom(best)
    weak.sort_custom(best)
    return {"strong":strong, "weak":weak}

# The clearest rows, with room for every domain: a rifleman should read
# "tank" among the threats and not only five kinds of aircraft.
static func spread(rows: Array, count: int, per_domain: int = 2) -> Array:
    var chosen: Array = []
    var used: Dictionary = {}
    for row in rows:
        if int(used.get(row["domain"], 0)) < per_domain and chosen.size() < count:
            used[row["domain"]] = int(used.get(row["domain"], 0)) + 1
            chosen.append(row)
    for row in rows:
        if chosen.size() < count and row not in chosen:
            chosen.append(row)
    chosen.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return rows.find(a) < rows.find(b))
    return chosen

# Sight radius every unit has unless its profile says otherwise.
const BASE_VISION := 3

# Strengths and weaknesses for the second view. Each line names the rule it
# comes from (bonus table, range, domains, terrain costs, reaction, capture,
# catalogue threats); the hand-written doctrine text is NOT used here.
static func assessment(profile: Dictionary) -> Dictionary:
    var strengths: Array = []
    var weaknesses: Array = []
    var armed: bool = bool(profile.get("armed", false))
    var one_way: bool = bool(profile.get("one_way", false))
    var low: int = int(profile.get("range_min", 1))
    var high: int = int(profile.get("range_max", 1))
    for bonus in profile.get("bonuses", []):
        strengths.append("+%d ATQ contra %s (bonificación de combate)" % [int(bonus["amount"]), str(bonus["label"])])
    var yes: Array = []
    var no: Array = []
    for entry in profile.get("targets", []):
        if bool(entry["allowed"]):
            yes.append(str(entry["label"]))
        else:
            no.append(str(entry["label"]))
    if armed and yes.size() >= 2:
        strengths.append("Puede atacar %s (dominios permitidos)" % " y ".join(yes))
    if armed and not one_way and high >= 2:
        strengths.append("Ataca hasta %d casillas: solo responde quien también alcance esa distancia" % high)
    if int(profile.get("vision", BASE_VISION)) > BASE_VISION:
        strengths.append("Visión %d casillas (la base es %d)" % [int(profile["vision"]), BASE_VISION])
    if str(profile.get("domain", "")) == Domains.AIR:
        strengths.append("Vuela: cualquier terreno cuesta 1 movimiento")
    if bool(profile.get("road_fast", false)):
        strengths.append("Carretera a medio coste de movimiento")
    if bool(profile.get("can_capture", false)):
        strengths.append("Captura instalaciones")
    if not armed:
        weaknesses.append("Sin armas: no puede atacar ni responder")
    elif one_way:
        weaknesses.append("Se consume al atacar: un solo uso")
    elif int(profile.get("reaction_pct", 0)) <= 0:
        weaknesses.append("No responde cuando le atacan")
    if armed and int(profile.get("blind_zone", 0)) > 0:
        var blind: int = int(profile["blind_zone"])
        weaknesses.append("No dispara a %d casilla%s o menos: vulnerable de cerca" % [blind, "" if blind == 1 else "s"])
    if armed and not no.is_empty():
        weaknesses.append("No puede atacar %s" % ", ".join(no))
    var blocked: Array = []
    var costs: Dictionary = profile.get("passable", {})
    for kind in TERRAIN_ORDER:
        if int(costs.get(kind, -1)) < 0:
            blocked.append(str(TERRAIN_LABELS[kind]))
    if not blocked.is_empty() and str(profile.get("domain", "")) != Domains.NAVAL:
        weaknesses.append("No entra en %s" % ", ".join(blocked))
    elif str(profile.get("domain", "")) == Domains.NAVAL:
        weaknesses.append("Solo navega por agua")
    for counter in profile.get("countered_by", []):
        weaknesses.append("%s tiene +%d ATQ contra esta unidad" % [str(counter["label"]), int(counter["amount"])])
    var threats: int = profile.get("threatened_by", []).size()
    if threats > 0:
        weaknesses.append("La pueden atacar %d de %d tipos del catálogo" % [threats, int(profile.get("catalog_size", threats))])
    if strengths.is_empty():
        strengths.append("Sin ventajas especiales en las reglas")
    return {"strengths":strengths, "weaknesses":weaknesses}

# Public base profile of any unit the viewer is allowed to see. Uses only
# its role; never its private supplies or flags.
static func for_unit(unit: Dictionary, modern: bool = true) -> Dictionary:
    return for_role(str(unit.get("role", "")), modern)

static func moves_text(profile: Dictionary) -> String:
    var domain: String = str(profile.get("domain", ""))
    if domain == Domains.AIR:
        return "Se mueve por: aire, sobre cualquier terreno (1 por casilla)"
    if domain == Domains.NAVAL:
        return "Se mueve por: mar, solo casillas de agua (1 por casilla)"
    var parts: Array = []
    var blocked: Array = []
    var costs: Dictionary = profile.get("passable", {})
    for kind in TERRAIN_ORDER:
        var cost: int = int(costs.get(kind, -1))
        if cost < 0:
            blocked.append(str(TERRAIN_LABELS[kind]))
        elif kind == "road" and bool(profile.get("road_fast", false)):
            parts.append("carretera ½")
        else:
            parts.append("%s %d" % [TERRAIN_LABELS[kind], cost])
    var text := "Se mueve por: tierra, %s (%s)" % [str(profile.get("traction_label", "")), ", ".join(parts)]
    if not blocked.is_empty():
        text += "; no entra en " + ", ".join(blocked)
    return text

static func attack_text(profile: Dictionary) -> String:
    if not bool(profile.get("armed", false)):
        return "Sin armas: no puede atacar"
    var yes: Array = []
    var no: Array = []
    for entry in profile.get("targets", []):
        if bool(entry["allowed"]):
            yes.append(str(entry["label"]))
        else:
            no.append(str(entry["label"]))
    var text := "Puede atacar: " + ", ".join(yes)
    if not no.is_empty():
        text += " · No puede atacar: " + ", ".join(no)
    return text

static func range_text(profile: Dictionary) -> String:
    if not bool(profile.get("armed", false)):
        return "Alcance: —"
    var low: int = int(profile.get("range_min", 1))
    var high: int = int(profile.get("range_max", 1))
    var text: String = "Alcance %d–%d casillas" % [low, high]
    if low == high:
        text = "Alcance %d casilla%s" % [high, "" if high == 1 else "s"]
    if int(profile.get("blind_zone", 0)) > 0:
        text += " · no dispara a %d o menos" % int(profile["blind_zone"])
    text += " · un solo objetivo"
    if bool(profile.get("one_way", false)):
        text += " · se consume al impactar"
    return text

# One short line for narrow mobile cards: allowed targets and range only.
# The full attack/range/movement lines stay in tooltips and full sheets.
static func compact_text(profile: Dictionary) -> String:
    if not bool(profile.get("armed", false)):
        return "Sin armas · no ataca"
    var yes: Array = []
    for entry in profile.get("targets", []):
        if bool(entry["allowed"]):
            yes.append(str(entry["label"]))
    var low: int = int(profile.get("range_min", 1))
    var high: int = int(profile.get("range_max", 1))
    var reach: String = "alc. %d" % high if low == high else "alc. %d–%d" % [low, high]
    var text: String = "Ataca %s · %s" % [", ".join(yes), reach]
    if bool(profile.get("one_way", false)):
        text += " · un uso"
    return text

static func summary_lines(profile: Dictionary) -> Array:
    var lines: Array = [moves_text(profile), attack_text(profile), range_text(profile)]
    if bool(profile.get("armed", false)) and not bool(profile.get("one_way", false)):
        var reaction: int = int(profile.get("reaction_pct", 0))
        lines.append("Respuesta al ser atacado: %d %%" % reaction if reaction > 0 else "No responde al ser atacado")
    if bool(profile.get("can_capture", false)):
        lines.append("Puede capturar instalaciones")
    for bonus in profile.get("bonuses", []):
        lines.append("+%d ATQ contra %s" % [int(bonus["amount"]), str(bonus["label"])])
    return lines

static func _bonuses(role: String) -> Array:
    var rows: Array = []
    var table: Dictionary = Roles.BONUSES.get(role, {})
    for target in table:
        rows.append({"role":str(target), "label":Roles.label(str(target)), "amount":int(table[target])})
    return rows

# Roles whose combat bonus table names this role as a target.
static func _counters(role: String) -> Array:
    var rows: Array = []
    for attacker in Roles.BONUSES:
        var table: Dictionary = Roles.BONUSES[attacker]
        if table.has(role):
            rows.append({"role":str(attacker), "label":Roles.label(str(attacker)), "amount":int(table[role])})
    return rows

# Roles of the same catalogue that the rules allow to attack this unit.
static func _threats(unit: Dictionary, modern: bool) -> Array:
    var roles: Array = Arsenal.ORDER if modern else Roles.ORDER
    var rows: Array = []
    for role in roles:
        var attacker: Dictionary = Roles.make_unit("THREAT", 1, Vector2i.ZERO, role)
        if int(attacker.get("attack", 0)) > 0 and Domains.can_attack(attacker, unit):
            rows.append(role)
    return rows
