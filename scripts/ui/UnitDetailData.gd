extends RefCounted
class_name TarvokaUnitDetailData

# Read-only, visibility-safe breakdown for the existing battle HUD card.
# Never use a raw enemy roster: UnitDossierData inspects via Visibility.
const Dossier = preload("res://scripts/ui/UnitDossierData.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Transport = preload("res://scripts/core/TroopTransport.gd")
const Electronic = preload("res://scripts/core/ElectronicWarfare.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Camps = preload("res://scripts/core/CampTactics.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Tactics = preload("res://scripts/core/UnitTacticalProfile.gd")

static func inspect(state: Dictionary, unit_id: String, viewer: int = 0) -> Dictionary:
    if unit_id.is_empty() or unit_id.length()>64 or viewer not in [0,1] or not state.get("units") is Array or not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]):
        return {}
    # Resolve exactly one typed identity before asking the dossier. A second
    # coercing scan could otherwise attach a different unit's private stats
    # to an approved friendly dossier. Reject ambiguous roster identities.
    var selected: Dictionary={}
    for item in state["units"]:
        if not item is Dictionary or not item.get("id") is String or item["id"].is_empty():
            return {}
        if item["id"]!=unit_id:
            continue
        if not selected.is_empty():
            return {}
        selected=item
    if selected.is_empty() or not selected.get("faction") is int or selected["faction"]!=viewer or not selected.get("hp") is int or selected["hp"]<=0 or selected["hp"]>10000:
        return {}
    if not selected.get("pos") is Vector2i or not Rules.inside(selected["pos"],state["terrain"]):
        return {}
    if not selected.get("role","") is String or Domains.domain(selected).is_empty() or not Domains.valid_targets(selected.get("target_domains",[])):
        return {}
    # Only validate fields that the two detail presenters actually read.
    # Missing optional legacy fields keep their documented defaults.
    for field in ["attack","defense","move_points","vision","attack_min_range","attack_range","ammo","fuel"]:
        if selected.has(field) and not selected[field] is int:
            return {}
    if not selected.get("acted") is bool or not selected.get("moved",false) is bool:
        return {}
    if state.has("economy") and not state["economy"] is Dictionary:
        return {}
    if selected.has("ammo") and Logistics.fuel_capacity(selected.get("role",""))>0 and not selected.has("fuel"):
        return {}
    var data: Dictionary = Dossier.inspect(state,unit_id,"",
        Vector2i(-1,-1),Vector2i(-1,-1),viewer)
    if data.get("kind")!="friendly" or data.get("unit_id")!=unit_id or data.get("faction")!=viewer or data.get("hp")!=selected["hp"]:
        return {}
    var role: String = str(selected.get("role",""))
    var profile: Dictionary = (
        Roles.PROFILES[role] if Roles.PROFILES.has(role) else Arsenal.profile(role))
    var targets: Array = selected.get("target_domains",[])
    if targets.is_empty() and int(selected.get("attack",0)) > 0 and not Arsenal.valid(role):
        targets=["ground"]
    var target_words: PackedStringArray = []
    for target in targets:
        match str(target):
            "ground": target_words.append("Tierra")
            "air": target_words.append("Aire")
            "naval": target_words.append("Mar")
    var domain: String = str(data.get("domain","ground"))
    var domain_name: String=(
        "Aérea" if domain=="air" else "Naval" if domain=="naval" else "Terrestre")
    var attack_min: int = int(selected.get("attack_min_range",1))
    var attack_max: int = int(selected.get("attack_range",1))
    var ammo_value: String = (
        "%d / %d" % [int(data["ammo"]),int(data.get("ammo_max",0))]
        if data.has("ammo") else "No utiliza")
    var fuel_value: String = (
        "%d / %d" % [int(data["fuel"]),int(data.get("fuel_max",0))]
        if data.has("fuel") else "No utiliza")
    var level_value: String = str(selected.get("level","")) if selected.has("level") else ""
    if state.get("economy",{}).get("facility_progression",false):
        level_value=preload("res://scripts/core/UnitEvolution.gd").label(selected)
    var features: PackedStringArray = []
    if Economy.can_capture(selected):
        features.append("Puede capturar instalaciones")
    if role=="logistics":
        features.append("Abastecimiento logístico")
    var camp_kind: String = Camps.kind_for(role)
    if not camp_kind.is_empty():
        # A capability is not an executable order. The live construction
        # controls still use the authoritative deployment quote.
        var configured: bool = Camps.valid_rules(state.get(Camps.RULES_FIELD,{})) and state.get("economy") is Dictionary
        var camp_name: String = {"defensivo":"defensivo","reconocimiento":"de reconocimiento","suministros":"de suministros","medico":"médico"}.get(camp_kind,camp_kind)
        features.append("Campamento %s: %s" % [camp_name,
            "construcción según turno y recursos" if configured else "requiere reglas de escenario y economía"])
    var seats: int = Transport.capacity(role)
    if seats > 0:
        var riders: Array = Transport.aboard(selected).map(func(rider): return Roles.label(rider["role"]))
        features.append("Transporta %d %s" % [seats,"unidades terrestres" if role == "landing_ship" else ("escuadra de infantería" if seats == 1 else "escuadras de infantería")])
        if not riders.is_empty():
            features.append("A bordo: "+", ".join(riders))
    if role == "ew":
        features.append("Impide atacar a los drones enemigos a %d casillas" % Electronic.RADIUS)
    elif role in Electronic.LINKED:
        features.append("Pierde el enlace cerca de una unidad enemiga de guerra electrónica")
    if role == "submarine":
        features.append("Con niebla solo lo descubren el sonar o una unidad contigua")
    elif Visibility.SONAR.has(role):
        features.append("Sonar: descubre submarinos a %d casillas" % Visibility.SONAR[role])
    if features.is_empty():
        features.append("Sin habilidades adicionales activas registradas")
    # U1: lead with the shared rule-derived profile so the full card says
    # exactly what purchase, comparison and the compact dossier say.
    var economy_state: Variant = state.get("economy")
    var tactical: Dictionary = Tactics.for_role(role,economy_state is Dictionary and bool(economy_state.get("modern",false)))
    var reaction_text: String = "Depende de rango, PV y munición"
    if not tactical.is_empty():
        var lead: PackedStringArray = [str(tactical["attack_text"]),str(tactical["range_text"]),str(tactical["moves_text"])]
        lead.append_array(features)
        features = lead
        if not bool(tactical["armed"]):
            reaction_text = "No responde: sin armas"
        elif bool(tactical["one_way"]):
            reaction_text = "No responde: se consume al impactar"
        elif int(tactical["reaction_pct"]) <= 0:
            reaction_text = "No responde a ataques"
        else:
            reaction_text = "%d %% del daño si sobrevive, alcanza al atacante y le queda munición" % int(tactical["reaction_pct"])
    var movement: int = int(selected.get("move_points",0))
    var price: int = Economy.cost(role) if Roles.valid(role) else -1
    var result: Dictionary = data.duplicate(true)
    result["code"] = Arsenal.code(role) if Arsenal.valid(role) else role.to_upper()
    result["faction_color"] = Identity.color_for(state,viewer)
    result["faction_name"] = Identity.name_for(state,viewer)
    result["domain_label"] = domain_name
    result["target_label"] = ", ".join(target_words) if not target_words.is_empty() else "No ataca"
    result["range_label"] = (
        "%d–%d casillas" % [attack_min,attack_max]
        if int(selected.get("attack",0)) > 0 else "Sin armas")
    result["price_label"] = "%d créditos" % price if price >= 0 else "No disponible"
    result["ammo_label"] = ammo_value
    result["fuel_label"] = fuel_value
    result["level_label"] = level_value
    result["features"] = features
    # U1 second view: rule-derived strengths/weaknesses and the exact range
    # diagram from this unit's live movement and attack range.
    result["strengths"] = tactical.get("strengths",[]).duplicate() if not tactical.is_empty() else []
    result["weaknesses"] = tactical.get("weaknesses",[]).duplicate() if not tactical.is_empty() else []
    result["range_diagram"] = {
        "move":movement, "min":attack_min, "max":attack_max,
        "armed":int(selected.get("attack",0)) > 0 and not targets.is_empty(),
        "one_way":not tactical.is_empty() and bool(tactical["one_way"]),
        "surface":"cualquier terreno" if domain=="air" else "agua" if domain=="naval" else "llanura"}
    result["status"] = str(data.get("status",""))
    result["stat_pairs"] = [
        {"name":"VIDA","value":"%d / %d" % [int(data.get("hp",0)),int(data.get("max_hp",1))]},
        {"name":"ATAQUE","value":str(selected.get("attack",0))},
        {"name":"DEFENSA","value":str(selected.get("defense",0))},
        {"name":"MOVIMIENTO","value":str(movement)},
        {"name":"VISIÓN","value":str(selected.get("vision",3))},
        {"name":"ALCANCE","value":str(result["range_label"])},
        {"name":"OBJETIVOS","value":str(result["target_label"])},
        {"name":"TIPO","value":domain_name},
        {"name":"MUNICIÓN","value":ammo_value},
        {"name":"COMBUSTIBLE","value":fuel_value},
        {"name":"COSTE","value":str(result["price_label"])},
        {"name":"CONTRAATAQUE","value":reaction_text}
    ]
    return result
