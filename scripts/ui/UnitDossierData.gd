extends RefCounted
class_name TarvokaUnitDossierData

const Inspect = preload("res://scripts/ui/InspectionData.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Terrain = preload("res://scripts/core/TerrainTactics.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const SiteOverlay = preload("res://scripts/ui/SiteOverlayData.gd")
const Tactics = preload("res://scripts/core/UnitTacticalProfile.gd")

# Extra, structured fields for visual battle fichas. A prior Inspector.inspect
# must approve visibility before any enemy or building fields are considered.
# Never expose hostile ammunition, fuel, reaction flags or private turns.
static func inspect(state: Dictionary, friendly_id: String, enemy_id: String,
        selected_site: Vector2i, selected_cell: Vector2i, viewer: int = 0) -> Dictionary:
    var public_site: Dictionary={}
    var base: Dictionary = Inspect.inspect_with_site(state,friendly_id,enemy_id,selected_site,selected_cell,viewer,public_site)
    var kind: String = str(base.get("kind","none"))
    if kind == "friendly":
        var unit: Dictionary=Inspect.confirmed_unit(state,friendly_id,viewer,true)
        if not unit.is_empty():
            return _unit_data(unit,state,true)
    if kind == "enemy":
        var observed: Dictionary = Visibility.observed_state(state,viewer)
        var unit: Dictionary=Inspect.confirmed_unit(observed,enemy_id,1-viewer,false)
        if not unit.is_empty():
            return _unit_data(unit,observed,false)
    if kind == "building":
        var cell: Vector2i = selected_site if Rules.inside(selected_site,state["terrain"]) else selected_cell
        var overlay: Dictionary=public_site.get("marker",{})
        if overlay.is_empty() or overlay["pos"]!=cell:
            return {}
        var known_owner: bool=overlay["owner_known"]
        var owner: int=overlay["owner"]
        var owner_label: String = "Sin confirmar"
        if known_owner:
            owner_label = "Neutral" if owner == -1 else ("Aliado" if owner == viewer else "Rival")
        var kind_name: String=overlay["kind"]
        var data := {
            "kind":"building","name":str(base.get("title","")),
            "owner":owner_label,"position":cell,"site_kind":kind_name,
            "stats":[],"note":str(base.get("body",""))
        }
        if known_owner and owner in [0,1]:
            data["faction"] = owner
        var phase: String=overlay["action_phase"]
        if phase != "active":
            var closed: String = "Cerrada" if phase == "review" else "No disponible"
            if kind_name == "city":
                var base_revenue: int=overlay["income"]
                data["stats"] = [
                    {"name":"INGRESO BASE","value":"+%d/turno" % base_revenue},
                    {"name":"CAPTURA","value":closed}
                ]
            else:
                data["stats"] = [{"name":"PRODUCCIÓN","value":closed}]
            return data
        if kind_name == "city":
            var revenue: int=overlay["income"]
            var pending: bool = bool(overlay.get("capture_pending",false))
            data["stats"] = [
                {"name":"INGRESO","value":"+%d/turno" % revenue},
                {"name":"CAPTURA","value":"%d/%d puntos" % [Economy.CAPTURE_POINTS-overlay["capture_left"],Economy.CAPTURE_POINTS] if pending else "Infantería"}
            ]
            if pending:
                data["note"] = "%s. Mantén la posición con la misma unidad." % overlay["caption"]
        elif bool(overlay.get("capture_pending",false)):
            data["stats"] = [{"name":"CAPTURA","value":"%d/%d puntos" % [Economy.CAPTURE_POINTS-overlay["capture_left"],Economy.CAPTURE_POINTS]}]
            data["note"] = "%s. Podrás producir cuando completes la conquista." % overlay["caption"]
        elif known_owner and owner == viewer:
            var production_state: String = str(overlay.get("status","unknown"))
            var status_text := {
                "ready":"Lista","used":"Usada","wait":"Otro turno",
                "funds":"Sin créditos","blocked":"Bloqueada"
            }
            data["stats"] = [{"name":"PRODUCCIÓN","value":str(status_text.get(production_state,"No disponible"))}]
            data["note"] = str(overlay.get("caption","")) + " · Centro de mando > Producción."
        else:
            data["stats"] = [{"name":"PRODUCCIÓN","value":"Propietario"}]
        return data
    return {} # Unknown terrain is shown by the existing safe text presenter.

static func _unit_data(unit: Dictionary, observed: Dictionary, friendly: bool) -> Dictionary:
    var role: String = str(unit.get("role",""))
    var profile: Dictionary = Roles.PROFILES.get(role,Arsenal.profile(role))
    var position: Vector2i = unit.get("pos",Vector2i(-1,-1))
    var domain: String = Domains.domain(unit)
    var terrain_name: String = Terrain.tile_at(observed.get("terrain",[]),position)
    var cover: int = 0
    if domain == Domains.GROUND:
        cover = int(Terrain.COVER.get(terrain_name,0))
        if Terrain.city_at(observed.get("economy",{}),position):
            cover += Terrain.CITY_COVER
    var current_hp: int = int(unit.get("hp",0))
    var max_hp: int = maxi(current_hp,int(profile.get("hp",current_hp)))
    var result := {
        "kind":"friendly" if friendly else "enemy",
        "name":Roles.label(role),"role":role,"unit_id":str(unit.get("id","")),
        "faction":int(unit.get("faction",-1)),
        "hp":current_hp,"max_hp":max_hp,
        "stats":[
            {"name":"ATQ","value":str(unit.get("attack",0))},
            {"name":"DEF","value":str(unit.get("defense",0))},
            {"name":"MOV","value":str(unit.get("move_points",0))},
            {"name":"VIS","value":str(unit.get("vision",3))},
            {"name":"ARMA","value":"%d-%d" % [int(unit.get("attack_min_range",1)),int(unit.get("attack_range",1))]},
            {"name":"COB","value":"+%d" % cover}
        ],
        "note":Roles.counter_description(role),
        "domain":domain
    }
    if observed.get("economy",{}).get("facility_progression",false):
        result.note = preload("res://scripts/core/UnitEvolution.gd").label(unit)+" · "+result.note
    # U1: role-based public profile (same source as purchase/comparison).
    # It never reads the unit's private supplies, flags or orders.
    var economy: Variant = observed.get("economy")
    var tactical: Dictionary = Tactics.for_role(role,economy is Dictionary and bool(economy.get("modern",false)))
    if not tactical.is_empty():
        result["tactics"] = [str(tactical["attack_text"]),str(tactical["range_text"]),str(tactical["moves_text"])]
    if friendly:
        var phase: String = Inspect.own_action_phase(observed,unit)
        result["status"] = phase if phase != "active" else ("Turno completado" if bool(unit.get("acted",false)) else ("Movimiento agotado" if bool(unit.get("moved",false)) else "Lista"))
        if unit.has("ammo"):
            result["ammo"] = int(unit.get("ammo",0))
            result["ammo_max"] = Logistics.ammo_capacity(role)
            if Logistics.fuel_capacity(role) > 0:
                result["fuel"] = int(unit.get("fuel",0))
                result["fuel_max"] = Logistics.fuel_capacity(role)
    else:
        result["status"] = "Alcance y cobertura conocidos · suministros desconocidos"
    return result
