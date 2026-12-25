extends RefCounted
class_name TarvokaCombatDoctrine

# Design/catalogue v0.1. Weapon damage, ranges, domains and prices remain
# owned by UnitRoles / ModernArsenal. This table ONLY sets realistic relative
# reaction capacity and describes the role; not an unseen attack bonus.
# Tier is the CAMPAIGN INTRODUCTION act (1-4), NOT extra combat power.
# 36 roles: five original plus 31 modern. Three of them are only kept for
# saved matches and the campaign (UnitRoles.RETIRED).
const PROFILES := {
    "line":{"weapon":"fusil","style":"direct","reaction_pct":55,"armor":"ligera","tier":1,"strength":"Infantería flexible, control de territorio","weakness":"Vulnerable a blindados y fuego de apoyo"},
    "scout":{"weapon":"carabina","style":"direct","reaction_pct":40,"armor":"ligera","tier":1,"strength":"Reconocimiento y visión amplia","weakness":"Bajo daño y pocos puntos de vida"},
    "bulwark":{"weapon":"ametralladora protegida","style":"direct","reaction_pct":55,"armor":"blindada","tier":1,"strength":"Defensa frontal y resistencia","weakness":"Lento; no captura"},
    "piercer":{"weapon":"arma antiblindaje","style":"direct","reaction_pct":35,"armor":"ligera","tier":1,"strength":"Contra blindados y baluartes","weakness":"Expuesto ante infantería y bombardeo"},
    "artillery":{"weapon":"lanzador indirecto","style":"indirect","reaction_pct":0,"armor":"ligera","tier":1,"strength":"Fuego desde distancia de dos casillas","weakness":"Sin respuesta inmediata; punto ciego cercano"},
    "assault":{"weapon":"fusil de asalto","style":"direct","reaction_pct":55,"armor":"ligera","tier":1,"strength":"Presión y captura en zonas urbanas","weakness":"Muy vulnerable a tanques y artillería"},
    "engineer":{"weapon":"arma de autodefensa","style":"direct","reaction_pct":25,"armor":"ligera","tier":1,"strength":"Captura y apoyo a infraestructura","weakness":"Combate deficiente y movimiento limitado"},
    "apc":{"weapon":"ametralladora montada","style":"direct","reaction_pct":35,"armor":"blindada","tier":2,"strength":"Transporta dos escuadras de infantería","weakness":"Ataque bajo frente a blindados; si cae, pierde su carga"},
    "ifv":{"weapon":"cañón automático","style":"direct","reaction_pct":55,"armor":"blindada","tier":2,"strength":"Apoyo mecanizado y cobertura de escuadras","weakness":"Pierde frente a tanque y armas pesadas"},
    "tank":{"weapon":"cañón de carro","style":"direct","reaction_pct":60,"armor":"pesada","tier":2,"strength":"Duelo contra vehículos terrestres blindados","weakness":"Sin ataque aéreo; flancos, apoyo artillero"},
    "spg":{"weapon":"cañón autopropulsado","style":"indirect","reaction_pct":0,"armor":"blindada","tier":2,"strength":"Bombardeo terrestre a distancia","weakness":"No responde; mínimo de dos casillas"},
    "mlrs":{"weapon":"salva de cohetes","style":"saturation","reaction_pct":0,"armor":"ligera","tier":2,"strength":"Máximo alcance terrestre","weakness":"Punto ciego de tres casillas; recarga cara"},
    "mobile_aa":{"weapon":"cañón antiaéreo","style":"direct","reaction_pct":65,"armor":"blindada","tier":2,"strength":"Intercepción de aviones y drones cercanos","weakness":"No puede atacar unidades terrestres"},
    "sam":{"weapon":"misiles antiaéreos","style":"guided","reaction_pct":35,"armor":"ligera","tier":3,"strength":"Área antiaérea lejana","weakness":"Punto ciego cercano y ataque no terrestre"},
    "ew":{"weapon":"interferencia electrónica","style":"support","reaction_pct":0,"armor":"ligera","tier":3,"strength":"Impide atacar a los drones enemigos a 3 casillas","weakness":"Sin armas y con blindaje ligero"},
    "logistics":{"weapon":"reabastecimiento","style":"support","reaction_pct":0,"armor":"ligera","tier":1,"strength":"Suministro de combustible y municiones","weakness":"Sin armas; proteger y escoltar"},
    "uav_recon":{"weapon":"sensores ópticos","style":"support","reaction_pct":0,"armor":"aerea","tier":2,"strength":"Visión y reconocimiento de área","weakness":"Sin armas, vulnerable a antiaéreo"},
    "fpv":{"weapon":"carga explosiva dirigida","style":"consumable","reaction_pct":0,"armor":"aerea","tier":3,"strength":"Impacto terrestre económico de un uso","weakness":"Se destruye al disparar; no antiaéreo"},
    "loitering":{"weapon":"munición merodeadora","style":"consumable","reaction_pct":0,"armor":"aerea","tier":3,"strength":"Ataque remoto limitado a objetivo terrestre","weakness":"Consumible; no puede interceptar aviones"},
    "ucav":{"weapon":"misil aire-superficie","style":"guided","reaction_pct":25,"armor":"aerea","tier":3,"strength":"Golpes repetibles a tierra y mar","weakness":"Vulnerable a defensas aéreas y recargas"},
    "attack_heli":{"weapon":"cohetes antitanque","style":"guided","reaction_pct":35,"armor":"aerea","tier":3,"strength":"Ataque terrestre móvil","weakness":"Vulnerable al antiaéreo; no combate aire-aire"},
    "transport_heli":{"weapon":"transporte aéreo","style":"support","reaction_pct":0,"armor":"aerea","tier":3,"strength":"Lleva dos escuadras sobre cualquier terreno","weakness":"Sin armas; si cae, pierde su carga"},
    "fighter":{"weapon":"misiles aire-aire","style":"guided","reaction_pct":55,"armor":"aerea","tier":4,"strength":"Superioridad aérea y ataque limitado terrestre","weakness":"Alto coste y dependencia de combustible"},
    "bomber":{"weapon":"bombas guiadas","style":"guided","reaction_pct":15,"armor":"aerea","tier":4,"strength":"Gran golpe contra tierra y buques","weakness":"Sin armas aire-aire; caro y expuesto"},
    "patrol":{"weapon":"cañón naval ligero","style":"direct","reaction_pct":55,"armor":"naval","tier":1,"strength":"Defensa costera y antidrones","weakness":"Poco poder ante fragatas/destructores"},
    "missile_boat":{"weapon":"misil antibuque","style":"guided","reaction_pct":30,"armor":"naval","tier":2,"strength":"Golpe naval rápido a distancia","weakness":"Poca resistencia y sin defensa antiaérea"},
    "corvette":{"weapon":"cañón naval mixto","style":"direct","reaction_pct":55,"armor":"naval","tier":3,"strength":"Escolta y defensa antiaérea","weakness":"Menor alcance y blindaje que fragata"},
    "frigate":{"weapon":"misiles de escolta","style":"guided","reaction_pct":50,"armor":"naval","tier":4,"strength":"Escolta buques, protege contra aire y detecta submarinos","weakness":"Alto coste"},
    "destroyer":{"weapon":"misiles de largo alcance","style":"guided","reaction_pct":45,"armor":"naval","tier":4,"strength":"Apoyo costero de largo alcance","weakness":"Punto ciego corto y coste muy alto"},
    "submarine":{"weapon":"torpedo","style":"guided","reaction_pct":35,"armor":"naval","tier":4,"strength":"Con niebla se acerca sin ser visto","weakness":"No ataca costa ni aire; el sonar lo descubre"},
    "landing_ship":{"weapon":"transporte anfibio","style":"support","reaction_pct":0,"armor":"naval","tier":2,"strength":"Desembarca infantería y vehículos","weakness":"Sin armas; si se hunde, pierde su carga"},
    "usv":{"weapon":"carga antibuque de un solo uso","style":"consumable","reaction_pct":0,"armor":"naval","tier":4,"strength":"Golpe naval consumible y económico","weakness":"Se consume al impactar; no tierra/aire"},
    "infantry_commando":{"weapon":"fusil silenciado y cargas","style":"direct","reaction_pct":55,"armor":"ligera","tier":2,"strength":"Móvil, captura y golpea blindados","weakness":"Caro y sin blindaje"},
    "infantry_sniper":{"weapon":"rifle de precisión","style":"direct","reaction_pct":25,"armor":"ligera","tier":2,"strength":"Visión amplia y disparo a dos casillas","weakness":"Pocos puntos de vida; casi nulo contra vehículos"},
    "infantry_logistic":{"weapon":"arma de autodefensa","style":"direct","reaction_pct":25,"armor":"ligera","tier":1,"strength":"Campamento de suministros","weakness":"Combate deficiente"},
    "infantry_medic":{"weapon":"arma de autodefensa","style":"direct","reaction_pct":25,"armor":"ligera","tier":2,"strength":"Campamento médico para la infantería","weakness":"Combate deficiente"}
}

static var STYLES := ["direct","guided","indirect","saturation","consumable","support"]
static var ARMOR_CLASSES := ["ligera","blindada","pesada","aerea","naval"]

# Shared rank thresholds. Standard rules keep neutral modifiers.
# UnitEvolution applies role-specific benefits only in enabled matches.
static var VETERANCY := [
    {"level":0,"name":"Recluta","xp":0,"attack_bonus":0,"defense_bonus":0},
    {"level":1,"name":"Regular","xp":15,"attack_bonus":0,"defense_bonus":0},
    {"level":2,"name":"Veterano","xp":40,"attack_bonus":0,"defense_bonus":0},
    {"level":3,"name":"Elite","xp":80,"attack_bonus":0,"defense_bonus":0}
]

static func valid(role: String) -> bool:
    return PROFILES.has(role)

static func profile(role: String) -> Dictionary:
    return PROFILES.get(role, {}).duplicate(true)

static func reaction_percent(role: String) -> int:
    return int(PROFILES.get(role, {}).get("reaction_pct", 0))

static func tier(role: String) -> int:
    return int(PROFILES.get(role, {}).get("tier", 0))
