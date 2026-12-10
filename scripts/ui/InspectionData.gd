extends RefCounted
class_name TarvokaInspectionData

const Rules = preload("res://scripts/core/Rules.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Terrain = preload("res://scripts/core/TerrainTactics.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const SiteOverlays = preload("res://scripts/ui/SiteOverlayData.gd")
const ReviewVisibility = preload("res://scripts/ui/BattleReviewVisibility.gd")

# A read-only view model for both the full sidebar and the Android battle HUD.
# It must never change the game state or reveal hidden enemies/sites.
const SITE_NAMES := {
    "city":"Ciudad", "factory":"Taller", "armor_plant":"Fabrica de blindados",
    "artillery_depot":"Centro de artilleria", "drone_center":"Centro de drones",
    "airbase":"Aerodromo", "shipyard":"Astillero"
}

static func _card(kind: String, title: String, body: String) -> Dictionary:
    return {"kind":kind, "title":title, "body":body}

# Presentation only: never advertise an available action after a win,
# on another faction's turn, or with malformed authority fields.
static func battle_action_phase(state: Dictionary) -> String:
    return SiteOverlays.action_phase(state)

static func own_action_phase(state: Dictionary, unit: Dictionary) -> String:
    var phase: String = battle_action_phase(state)
    if phase == "review":
        return "Partida finalizada · solo consulta"
    var turn_side: Variant = state.get("faction",-1)
    var owner: Variant = unit.get("faction",-1)
    if phase != "active" or not (owner is int and owner in [0,1]):
        return "Acciones no disponibles"
    if turn_side != owner:
        return "Esperando turno"
    # Match turn readout and navigation: optional legacy moved, required
    # bool acted, and an available opening order before promising actions.
    if not unit.get("acted") is bool or not unit.get("moved",false) is bool or not Opening.can_order(state):
        return "Acciones no disponibles"
    return "active"

# Shared identity boundary for textual and structured cards. Reject a
# selected ID that also belongs to a dead or opposing row. Callers may
# only render hostile records from a separately authorized observation.
# Enemy validation never reads private supply or order flags.
static func confirmed_unit(state: Dictionary, uid: String, owner: int, friendly: bool) -> Dictionary:
    if uid.is_empty() or uid.length()>64 or owner not in [0,1] or not state.get("units") is Array or not state.get("terrain") is Array:
        return {}
    if state.has("economy") and not state["economy"] is Dictionary:
        return {}
    var selected: Dictionary={}
    for candidate in state["units"]:
        if not candidate is Dictionary or not candidate.get("id") is String or candidate["id"]!=uid:
            continue
        if not selected.is_empty():
            return {}
        selected=candidate
    if selected.is_empty() or not selected.get("faction") is int or selected["faction"]!=owner or not selected.get("hp") is int or selected["hp"]<=0 or selected["hp"]>10000:
        return {}
    if not selected.get("pos") is Vector2i or not Rules.inside(selected["pos"],state["terrain"]):
        return {}
    if not selected.get("role","") is String or Domains.domain(selected).is_empty() or not Domains.valid_targets(selected.get("target_domains",[])):
        return {}
    for field in ["attack","defense","move_points","vision","attack_min_range","attack_range"]:
        if selected.has(field) and not selected[field] is int:
            return {}
    if friendly:
        for field in ["ammo","fuel"]:
            if selected.has(field) and not selected[field] is int:
                return {}
        if selected.has("ammo") and Logistics.fuel_capacity(selected.get("role",""))>0 and not selected.has("fuel"):
            return {}
    return selected

static func _own_unit(state: Dictionary, unit: Dictionary) -> Dictionary:
    var role: String = str(unit.get("role",""))
    var title: String = "%s · %s" % [Roles.label(role),str(unit.get("id",""))]
    var location: Vector2i = unit.get("pos",Vector2i(-1,-1))
    var kind: String = Terrain.tile_at(state["terrain"],location)
    var economy: Dictionary = state.get("economy",{})
    var cover: int = int(Terrain.COVER.get(kind,0))
    if Terrain.city_at(economy,location) and Domains.domain(unit) == Domains.GROUND:
        cover += Terrain.CITY_COVER
    if Domains.domain(unit) != Domains.GROUND:
        cover = 0
    var body: String = "Vida %d  ·  ATQ %d  ·  DEF %d  ·  MOV %d  ·  Arma %d–%d" % [
        int(unit.get("hp",0)),int(unit.get("attack",0)),int(unit.get("defense",0)),
        int(unit.get("move_points",0)),int(unit.get("attack_min_range",1)),int(unit.get("attack_range",1))
    ]
    body += "\n%s · cobertura +%d" % [Hints.terrain_name(kind),cover]
    if kind == "mountain" and Domains.domain(unit) == Domains.GROUND:
        body += " · altura: +1 ATQ contra tierra baja"
    elif kind == "road" and Logistics.road_fast(unit):
        body += " · carretera: 2 casillas por punto"
    if unit.has("ammo"):
        body += "\nMunicion %d/%d" % [int(unit["ammo"]),Logistics.ammo_capacity(role)]
        if Logistics.fuel_capacity(role) > 0:
            body += "  ·  Combustible %d/%d" % [int(unit["fuel"]),Logistics.fuel_capacity(role)]
    var phase: String = own_action_phase(state,unit)
    if phase != "active":
        body += "\n" + phase
    elif bool(unit.get("acted",false)):
        body += "\nTurno completado"
    elif bool(unit.get("moved",false)):
        body += "\nMovimiento usado; ataque disponible si el arma lo permite"
    return _card("friendly",title,body)

static func _enemy_unit(state: Dictionary, enemy_id: String, viewer: int) -> Dictionary:
    # Validate identity before any hint helper can coerce its fields.
    if confirmed_unit(state,enemy_id,1-viewer,false).is_empty():
        return _card("none","","")
    var intel: Dictionary = Hints.inspect_enemy(state,enemy_id,viewer)
    if not bool(intel.get("valid",false)):
        return _card("none","","")
    # The observed copy is filtered by fog. Never use private enemy ammo,
    # fuel, reactions or remaining movement to fill an intelligence panel.
    var observed: Dictionary = Visibility.observed_state(state,viewer)
    var unit: Dictionary=confirmed_unit(observed,enemy_id,1-viewer,false)
    if not unit.is_empty():
        var role: String = str(unit.get("role",""))
        var title: String = "ENEMIGO · %s · %s" % [Roles.label(role),enemy_id]
        var body: String = "Vida %d  ·  ATQ %d  ·  DEF %d  ·  MOV base %d" % [
            int(unit.get("hp",0)),int(unit.get("attack",0)),int(unit.get("defense",0)),int(unit.get("move_points",0))
        ]
        var threat_cells: Dictionary = intel.get("attacks",{})
        body += "\nAlcance %d–%d  ·  Amenaza teorica %d casillas" % [
            int(unit.get("attack_min_range",1)),int(unit.get("attack_range",1)),threat_cells.size()
        ]
        body += "\n" + Terrain.defensive_description(unit,observed["terrain"],observed.get("economy",{}))
        return _card("enemy",title,body)
    return _card("none","","")

static func _installation(state: Dictionary, site: Dictionary, position: Vector2i, owner_known: bool, viewer: int) -> Dictionary:
    var type: String = str(site.get("kind",""))
    var raw_owner: Variant=site.get("owner")
    owner_known=owner_known and raw_owner is int and raw_owner in [-1,0,1]
    var owner: int=raw_owner if owner_known else -2
    var owned_by_viewer: bool=owner_known and owner==viewer
    var owner_text := "sin confirmar"
    if owner_known:
        owner_text = "Neutral" if owner == -1 else ("Aliada" if owned_by_viewer else "Enemiga")
    var title: String = "%s · %s" % [str(SITE_NAMES.get(type,"Instalacion")),owner_text]
    var urban_cover := "Cobertura urbana +1 para tropas terrestres" if type == "city" else "Cobertura según terreno; sin bonificación urbana adicional"
    var body: String = "Casilla %d,%d  ·  %s" % [position.x+1,position.y+1,urban_cover]
    var phase: String = battle_action_phase(state)
    if type == "city":
        # Production uses the public marker; legacy reference tests may still
        # supply a valid original site, whose income is the same base value.
        var income: int = int(site.get("income",Economy.MODERN_CITY_INCOME if bool(state.get("economy",{}).get("modern",false)) else Economy.CITY_INCOME))
        if phase == "active":
            body += "\nIngreso: +%d creditos por turno de su propietario" % income
            body += "\nCaptura: infanteria al finalizar el turno"
        else:
            body += "\nIngreso base: +%d creditos por turno (solo consulta)" % income
            body += "\nCaptura cerrada" if phase == "review" else "\nCaptura no disponible"
    elif phase != "active":
        body += "\nPartida terminada · Producción cerrada" if phase == "review" else "\nProducción no disponible"
    elif owned_by_viewer:
        var status: String = site["status"] if site.has("status") else SiteOverlays.owned_factory_status(state,position,viewer)
        var descriptions := {"ready":"Lista para producir · elige unidad en Opciones",
            "used":"Ya produjo este turno","wait":"Esperando turno",
            "funds":"Fondos insuficientes","blocked":"Producción bloqueada"}
        body += "\n" + str(descriptions.get(status,"Producción no disponible"))
    else:
        body += "\nProduce unidades para su propietario"
    if type == "city" and phase != "active":
        body += "\nPartida terminada · solo consulta" if phase == "review" else "\nAcciones no disponibles"
    return _card("building",title,body)

static func _land(kind: String, cell: Vector2i) -> Dictionary:
    var movement: int = Rules.movement_cost_for(kind,Domains.GROUND)
    var body: String = "Casilla %d,%d  ·  Movimiento terrestre: %s" % [
        cell.x+1,cell.y+1,"intransitable" if movement < 0 else str(movement)
    ]
    body += "\nCobertura terrestre +%d" % int(Terrain.COVER.get(kind,0))
    if kind == "mountain":
        body += "  ·  Atacar desde arriba: +1 ATQ / desde abajo: -1"
        body += "\nAscenso directo: las unidades lentas gastan todo su movimiento"
    elif kind == "forest":
        body += "\nEl bosque reduce el dano recibido; entrar cuesta 2"
    elif kind == "road":
        body += "\nVehiculos motorizados: 2 casillas por punto (0.5 cada una)"
        body += "\nInfanteria: 1 punto por casilla · Sin cobertura adicional"
    elif kind == "water":
        body += "\nSolo unidades navales y aereas"
    return _card("terrain",Hints.terrain_name(kind),body)

static func inspect(state: Dictionary, friendly_id: String, enemy_id: String,
        selected_site: Vector2i, inspected_cell: Vector2i, viewer: int = 0) -> Dictionary:
    return inspect_with_site(state,friendly_id,enemy_id,selected_site,inspected_cell,viewer,{})

# Share the exact public marker with the structured dossier without another
# LOS traversal or raw economy lookup. The returned card schema is unchanged.
static func inspect_with_site(state: Dictionary, friendly_id: String, enemy_id: String,
        selected_site: Vector2i, inspected_cell: Vector2i, viewer: int, public_site: Dictionary) -> Dictionary:
    public_site.clear()
    var empty: Dictionary = _card("none","","")
    if viewer not in [0,1] or not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]):
        return empty
    if not friendly_id.is_empty():
        var unit: Dictionary=confirmed_unit(state,friendly_id,viewer,true)
        if not unit.is_empty():
            return _own_unit(state,unit)
    if not enemy_id.is_empty():
        var result: Dictionary = _enemy_unit(state,enemy_id,viewer)
        if result["kind"] != "none":
            return result
    var cell: Vector2i = selected_site if Rules.inside(selected_site,state["terrain"]) else inspected_cell
    if not Rules.inside(cell,state["terrain"]):
        return empty
    var projection: Dictionary=SiteOverlays.inspection_at(state,cell,viewer)
    if not projection["explored"]:
        var phase: String = battle_action_phase(state)
        var message: String = "Envia un explorador para descubrir esta casilla." if phase == "active" else ("Casilla no explorada durante la partida." if phase == "review" else "Casilla no explorada · acciones no disponibles.")
        return _card("unknown","Area sin explorar",message)
    var site: Dictionary=projection["marker"]
    if not site.is_empty():
        public_site["marker"]=site
        return _installation(state,site,cell,site["owner_known"],viewer)
    return _land(Terrain.tile_at(state["terrain"],cell),cell)
