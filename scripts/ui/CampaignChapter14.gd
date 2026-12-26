extends "res://scripts/ui/CampaignTransportFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignNightShiftMission.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const RefineryStore = preload("res://scripts/core/CampaignRefineryStore.gd")

var c13_path: String = RefineryStore.DEFAULT_PATH
var c13_archive: String = Access.C13_ARCHIVE

func _ready() -> void:
    mission_rules = Mission
    store = ScenarioStore.new(14)
    checkpoint_path = store.current_path()
    completion_path = store.archive_path()
    briefing = {
        "title":"14 · TURNO DE NOCHE","faction":4,
        "opening":"SUPERVISIÓN: La nave seguirá encendida durante tres lotes. Después apagamos y salimos todos.",
        "objective":"Sindicato Violeta. Defiende la nave, fabrica la artillería autopropulsada después del segundo lote y conduce a la cuadrilla a SALIDA. Nueve rondas.",
        "optional":"Tras el segundo lote, acerca G o R a la cuadrilla. Pulsa APOYO y señala una casilla próxima hacia la salida libre.",
        "locked":"Completa el capítulo 13 para abrir el turno de noche.",
        "victory":"VICTORIA · ARTILLERÍA AUTOPROPULSADA DESBLOQUEADA",
        "events":Mission.EVENTS,
        "choices":{},"night":true,"support_actions":{"fabricate":"FABRICAR ARTILLERÍA"},
        "markers":{Mission.DEPOT:"NAVE",Mission.EXIT:"SALIDA"},
        "dynamic_markers":_crew_marker,
        "failures":{"depot":"El rival tomó la nave.","crew":"La escolta quedó fuera de servicio.","deadline":"La operación no terminó antes del cierre."}
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_scenario(14,checkpoint_path,completion_path,c13_path,c13_archive)

func _archive() -> bool:
    return Access.remember_scenario(14,mission,completion_path)

func _special_order(cell: Vector2i) -> String:
    return "fabricate" if cell == Maps.at(mission,Mission.DEPOT) else Mission.escort_order(selected,cell)

func _crew_marker(state: Dictionary) -> Dictionary:
    var crew: Dictionary = state["crew"]
    return {} if crew["arrived"] else {crew["pos"]:"CUADRILLA"}
