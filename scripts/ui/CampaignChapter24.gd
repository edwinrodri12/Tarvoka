extends "res://scripts/ui/CampaignTransportFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignRearGuardMission.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")

func _ready() -> void:
    mission_rules = Mission
    store = ScenarioStore.new(24)
    checkpoint_path = store.current_path()
    completion_path = store.archive_path()
    briefing = {
        "title":"24 · EL RELEVO NO LLEGÓ","faction":0,
        "opening":"RADIO: El relevo no cruzó la frontera. Podemos abandonar el puesto, pero aún hay personal en la retaguardia.",
        "objective":"Escolta a la retaguardia hasta SALIDA y ordena el repliegue. Si no puedes rescatarla, desde la tercera ronda puedes retirarte con una escuadra cerca de la salida.",
        "optional":"La batería antiaérea solo ataca objetivos aéreos entre dos y cinco casillas. Usa APOYO para escoltar al grupo o, cuando estés cerca de SALIDA, para replegar la columna.",
        "locked":"Completa el capítulo 23 para intentar el rescate.",
        "victory":"VICTORIA · RETAGUARDIA RESCATADA",
        "events":Mission.EVENTS,
        "choices":{},"campaign_resolved":Mission.completed,
        "markers":{Mission.EXIT:"SALIDA"},"dynamic_markers":Mission.markers,
        "failures":{"deadline":"Venció el plazo. La campaña continúa.","withdrawn":"La columna se reagrupa al oeste. La campaña continúa.","rearguard":"Se perdió la escolta. La campaña continúa."}
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_scenario(24,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_scenario(24,mission,completion_path)

func _special_order(cell: Vector2i) -> String:
    if not selected in Mission.REAR:
        return ""
    var escort: String = Mission.escort_order(selected,cell)
    if cell == Maps.at(mission,Mission.EXIT) and not Mission.act(mission,escort)["valid"] and Mission.act(mission,"withdraw:"+selected)["valid"]:
        return "withdraw:"+selected
    return escort
