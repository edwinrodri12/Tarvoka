extends RefCounted
class_name TarvokaTileContextData

# Read-only terrain/site facts for the battle HUD. A coordinate never grants
# permission to act. Hidden land and site owners are filtered before any
# economy or tactical detail is exposed.
const Rules = preload("res://scripts/core/Rules.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Terrain = preload("res://scripts/core/TerrainTactics.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const SiteOverlays = preload("res://scripts/ui/SiteOverlayData.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Inspect = preload("res://scripts/ui/InspectionData.gd")

static func _cost(kind: String, domain: String, climate: String, chassis: String = "foot", motorized: bool = false) -> String:
    var half: int = Rules.entry_cost_half(kind,domain,motorized,climate,chassis)
    if half < 0:
        return "—"
    return str(half / 2) if half % 2 == 0 else "%.1f" % (float(half) / 2.0)

static func snapshot(state: Dictionary, cell: Vector2i, viewer: int = 0) -> Dictionary:
    var empty := {"kind":"none"}
    if viewer not in [0,1] or not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]) or not Rules.inside(cell,state["terrain"]):
        return empty
    var projection: Dictionary
    if SiteOverlays.action_phase(state)=="review":
        # Preserve the existing review ribbon: historical exploration gates
        # the tile, but the final owner comes from the terminal public map.
        var explored: bool=not Visibility.enabled(state) or Visibility.explored_cells(state,viewer).has(cell)
        projection={"explored":explored,"marker":SiteOverlays.snapshot_at(state,cell,viewer) if explored else {}}
    else:
        # One LOS traversal serves both exploration and public ownership.
        projection=SiteOverlays.inspection_at(state,cell,viewer)
    return _present(state,cell,viewer,projection["explored"],projection["marker"])

static func _present(state: Dictionary, cell: Vector2i, viewer: int, explored: bool, marker: Dictionary) -> Dictionary:
    if not explored:
        return {
            "kind":"unknown","title":"ZONA SIN EXPLORAR",
            "location":"%d,%d" % [cell.x+1,cell.y+1],
            "movement":"Movimiento: sin datos","defense":"Cobertura: sin datos",
            "status":"El terreno permanece oculto. Envia una unidad exploradora.",
            "owner":"Sin confirmar","production":false,"capture_pending":false
        }
    var kind: String = Terrain.tile_at(state["terrain"],cell)
    var climate: String = Weather.from_state(state)
    var movement: String = "INF %s  ·  VEH %s  ·  ORU %s  ·  AIR %s  ·  MAR %s" % [
        _cost(kind,Domains.GROUND,climate,Weather.FOOT),
        _cost(kind,Domains.GROUND,climate,Weather.WHEELED,true),
        _cost(kind,Domains.GROUND,climate,Weather.TRACKED,true),
        _cost(kind,Domains.AIR,climate,Weather.AIR),
        _cost(kind,Domains.NAVAL,climate,Weather.NAVAL)]
    var cover: int = int(Terrain.COVER.get(kind,0))
    if str(marker.get("kind","")) == "city":
        cover += Terrain.CITY_COVER
    var altitude: int = Terrain.height_of(kind)
    var defense: String = "Cobertura terrestre +%d  ·  Altura %d" % [cover,altitude]
    if altitude > 0:
        defense += "  ·  ATQ +/-1 por desnivel"
    var title: String = Hints.terrain_name(kind).to_upper()
    var status: String = "Clima %s · costes de entrada por casilla, carretera más rápida para motor." % Weather.label(climate)
    var owner := ""
    var production := false
    var capture_pending := false
    var category := "terrain"
    if not marker.is_empty():
        category = "building"
        title = str(Inspect.SITE_NAMES.get(str(marker.get("kind","")),"Instalacion")).to_upper()
        var known: bool = bool(marker.get("owner_known",false))
        var side: int = int(marker.get("owner",-2))
        owner = "Sin confirmar"
        if known:
            owner = "Neutral" if side == -1 else ("Aliado" if side == viewer else "Rival")
        # Use the very same action phase as the public marker and site menu.
        # A malformed turn/roster is not an active production opportunity.
        var phase: String=marker.get("action_phase","unavailable")
        var active: bool=phase=="active"
        capture_pending = active and bool(marker.get("capture_pending",false))
        var finished: bool=phase=="review"
        var site_type: String = str(marker.get("kind",""))
        var own_producer: bool = known and side == viewer and site_type != "city"
        production = own_producer and active
        if site_type == "city":
            var income: int=int(marker.get("income",0))
            if active:
                status="Ingresos: +%d creditos por turno del propietario." % income
            elif finished:
                status="Ingreso base: +%d creditos por turno (partida finalizada)." % income
            else:
                status="Ingreso base: +%d creditos por turno (solo consulta · acciones no disponibles)." % income
        elif own_producer and not active:
            status = "Partida finalizada · instalación de producción (solo consulta)." if finished else "Instalación de producción · acciones no disponibles."
        elif production:
            var producer_text: Dictionary = {
                "ready":"Produccion disponible","used":"Ya produjo este turno",
                "wait":"Espera tu turno","funds":"Creditos insuficientes",
                "blocked":"Produccion bloqueada"
            }
            status = str(producer_text.get(str(marker.get("status","")),"Sin produccion disponible"))
        else:
            status = "Instalacion militar. Propiedad %s." % owner.to_lower()
        if capture_pending:
            status += " Captura pendiente al finalizar turno."
    return {
        "kind":category,"title":title,
        "location":"%d,%d" % [cell.x+1,cell.y+1],
        "movement":movement,"defense":defense,
        "status":status,"owner":owner,
        "production":production,"capture_pending":capture_pending
    }
